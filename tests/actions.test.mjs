// The job menu: scripts add lines for a job, a section or everyone, a player's game asks
// for them, and the server looks at everything again when one is picked. The page is in
// tests/ui_page.test.mjs, the game side in client_ui.luau.
import assert from 'node:assert/strict';
import { appendFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, test } from 'node:test';
import { root, sleep, uiProbe, withServer } from './harness.mjs';

// Test bots can't walk: `stand 2 104 100 30` tells the core where one is. `action cuff {..}`
// adds a line through the SDK and prints who picks it.
const change = to => {
  uiProbe(to);
  appendFileSync(join(to, 'onyx/server/commands.luau'), `
local real, stands = player, {}
player = function(id)
    local p = real(id)
    if p and stands[id] then
        p.pos, p.zone = stands[id], 0
    end
    return p
end
register_command("stand", function(_, args)
    stands[tonumber(args[1])] = { x = tonumber(args[2]), y = tonumber(args[3]), z = tonumber(args[4]) }
end)
`);
  appendFileSync(join(to, 'onyx_test/server.luau'), `
register_command("action", function(_, args, raw)
    local def = json.decode(string.match(raw, "^action %S+ (.+)$"))
    local fn = function(source, target, name, by)
        print(\`DID test {name} {source} {target} {by}\`)
        if name == "breaks" then
            error("oops")
        end
    end
    print("RESULT", json.encode({ Onyx.RegisterAction(args[1], def, def.nofn ~= true and fn or nil) }))
end)
`);
};
const two = { extra: [[join(root, 'tests/resources/place_two'), 'place_two']] };
const on = (fn, more = {}) => withServer({ change, ...more }, async s => {
  for (const n of ['Ann', 'Bob', 'Cid']) await s.join(n);
  // Bob stands 2 m from Ann, Cid 8 m.
  await s.run('stand 1 100 100 30'); await s.run('stand 2 102 100 30'); await s.run('stand 3 100 108 30');
  await fn(s);
});
const sdk = (s, name, ...args) => s.run(`sdk ${name} ${JSON.stringify(args)}`, /RESULT (.*)/).then(m => JSON.parse(m[1]));
const line = (s, name, def) => s.run(`action ${name} ${JSON.stringify(def)}`, /RESULT (.*)/).then(m => JSON.parse(m[1]));
const other = (s, name, def) => s.run(`twoact ${name} ${JSON.stringify(def)}`, /TWO (.*)/).then(m => JSON.parse(m[1]));
// The key: what the game of a player is sent, or nothing. A game may ask once a second.
const open = async (s, who = 1, wait = 1050) => {
  await sleep(wait);
  const from = s.lines.length;
  await s.run(`act ${who} wheel []`); await sleep(250);
  const l = s.lines.slice(from).find(x => x.includes(` SENT wheel ${who} `) || x.startsWith(`SENT wheel ${who} `));
  return l && JSON.parse(l.match(/SENT wheel \d+ (.*)/)[1])[0];
};
const keys = w => (w ? w.actions.map(a => a.key.replace('onyx_test/', '')) : []);
// A pick: what the script heard, or the notice the player got.
const pick = async (s, id, key, target, who = 1) => {
  const from = s.lines.length;
  await s.run(`act ${who} pick ${JSON.stringify(target === undefined ? [id, key] : [id, key, target])}`); await sleep(250);
  const after = s.lines.slice(from);
  const did = after.find(l => l.includes('DID '));
  const no = after.find(l => l.includes(`SENT notify ${who} `));
  return did ? did.match(/DID (.*)/)[1] : no ? JSON.parse(no.match(/SENT notify \d+ (.*)/)[1])[0] : undefined;
};
const POLICE = { label: 'Cuff', description: 'Put them in handcuffs.', icon: 'cuff', jobs: ['police'], target: 'player' };

describe('the job menu', { concurrency: 3 }, () => {
test('what is a line and what is not', () => on(async s => {
  assert.deepEqual(await line(s, 'cuff', POLICE), [true]);
  for (const bad of [{ label: 'Nobody said who' }, { label: 'Both', jobs: ['police'], everyone: true }, { label: 'x', jobs: [] }, { label: 'x', jobs: 'police' },
    { label: 'x', sections: ['a b'] }, { label: 'x', everyone: 1 }, { everyone: true }, { label: 'x', everyone: true, target: 'car' },
    { label: 'x', everyone: true, order: 'first' }, { label: 'x', jobs: ['police'], grade: -1 }, { label: 'x', jobs: ['police'], grade: 1.5 },
    { label: 'x', everyone: true, reach: 'far' }, { label: 'x', everyone: true, nofn: true }]) {
    assert.deepEqual(await line(s, 'bad', bad), [null, 'bad_value'], JSON.stringify(bad));
  }
  assert.deepEqual(await line(s, 'a/b', { label: 'x', everyone: true }), [null, 'bad_value']);
  // A name another script gives is not believed: the line is the asker's own.
  assert.deepEqual(await line(s, 'mine', { label: 'x', everyone: true, by: 'place_two' }), [true]);
  assert.deepEqual(keys(await open(s)), ['mine']);
  assert.deepEqual(await sdk(s, 'RemoveAction', 'mine'), [true]);
  assert.deepEqual(await sdk(s, 'RemoveAction', 'mine'), [false]);
  // A script has so many lines and no more. The same name again is the same line.
  for (let i = 0; i < 39; i++) assert.deepEqual(await line(s, `n${i}`, { label: `Line ${i}`, everyone: true }), [true]);
  assert.deepEqual(await line(s, 'n0', { label: 'Again', everyone: true }), [true]);
  assert.deepEqual(await line(s, 'one_more', { label: 'x', everyone: true }), [null, 'too_many']);
  assert.deepEqual(s.errors(), []);
}));

test('a job, a section, everyone, and the grade', () => on(async s => {
  await line(s, 'cuff', POLICE);
  await line(s, 'fine', { label: 'Fine', jobs: ['police'], grade: 2, order: -5 });
  await line(s, 'aid', { label: 'First aid', sections: ['ems', 'police'], target: 'player', reach: 10 });
  await line(s, 'heal', { label: 'Heal', jobs: ['ambulance'] });
  await line(s, 'wave', { label: 'Wave', everyone: true, grade: 4, order: 3 });
  await line(s, 'carry', { label: 'Carry', everyone: true, target: 'player', reach: 99 });
  // No job: the lines for everyone only, and no word about a job or a duty.
  let w = await open(s);
  assert.deepEqual(keys(w), ['carry', 'wave']);
  assert.deepEqual([w.tab, w.grade, w.duty, w.how, w.tone], [undefined, undefined, undefined, undefined, 'teal']);
  assert.deepEqual(w.people.map(p => [p.source, p.name, Math.round(p.far)]), [[2, 'Bob', 2], [3, 'Cid', 8]]);
  assert.deepEqual(w.actions.map(a => [a.target, a.reach, a.job, a.no]), [['player', 15, undefined, undefined], [undefined, undefined, undefined, undefined]]);
  // Police, grade 1, off duty: its lines are there and wait for duty.
  assert.deepEqual(await sdk(s, 'SetJob', 1, 'police', 1), [true]);
  w = await open(s);
  assert.deepEqual(keys(w), ['cuff', 'aid', 'carry', 'wave']);
  assert.deepEqual([w.tab, w.grade, w.duty, w.how, w.tone], ['Police', 'Officer', false, 'Type /duty to go on duty.', 'blue']);
  assert.deepEqual(w.actions.map(a => [a.job, a.no]), [[true, 'Go on duty first.'], [true, 'Go on duty first.'], [undefined, undefined], [undefined, undefined]]);
  assert.equal(await pick(s, w.id, 'onyx_test/cuff', 2), 'Go on duty first.');
  // On duty, a grade up: one more line, the lowest order first.
  await sdk(s, 'SetJob', 1, 'police', 2); await sdk(s, 'SetDuty', 1, true);
  w = await open(s);
  assert.deepEqual(keys(w), ['fine', 'cuff', 'aid', 'carry', 'wave']);
  assert.deepEqual([w.duty, w.how], [true, undefined]);
  assert.deepEqual(w.actions.map(a => a.no), [undefined, undefined, undefined, undefined, undefined]);
  assert.deepEqual(w.actions[1], { key: 'onyx_test/cuff', label: 'Cuff', description: 'Put them in handcuffs.', icon: 'cuff', target: 'player', reach: 3, job: true });
  assert.equal(await pick(s, w.id, 'onyx_test/cuff', 2), 'test cuff 1 2 onyx_test');
  // What was shown is picked once.
  assert.equal(await pick(s, w.id, 'onyx_test/cuff', 2), undefined);
  // The medics see the section's line and not the police's.
  await sdk(s, 'SetJob', 2, 'ambulance', 0);
  w = await open(s, 2);
  assert.deepEqual([keys(w), w.tone, w.tab], [['aid', 'heal', 'carry', 'wave'], 'rose', 'EMS']);
  assert.deepEqual(s.errors(), []);
}));

test('a pick is looked at again: the line, the job, the grade, the duty, who is close', () => on(async s => {
  await line(s, 'cuff', POLICE);
  await line(s, 'fine', { label: 'Fine', jobs: ['police'], grade: 2 });
  await line(s, 'wave', { label: 'Wave', everyone: true });
  await line(s, 'breaks', { label: 'Breaks', everyone: true });
  await sdk(s, 'SetJob', 1, 'police', 2); await sdk(s, 'SetDuty', 1, true);
  // Nobody is close enough for a line of 3 m when the nearest stands at 8.
  await s.run('stand 2 100 300 30');
  let w = await open(s);
  assert.deepEqual(w.actions.map(a => a.no), ['Nobody is close enough.', undefined, undefined, undefined]);
  assert.equal(Object.keys(w.people).length, 0);
  assert.equal(await pick(s, w.id, 'onyx_test/cuff', 3), 'They are too far away now.');
  await s.run('stand 2 102 100 30');
  // Somebody who walked off, nobody, yourself, somebody who isn't there, a made-up line.
  for (const [key, target, says] of [['onyx_test/cuff', 3, 'They are too far away now.'], ['onyx_test/cuff', undefined, 'They are too far away now.'],
    ['onyx_test/cuff', 1, 'They are too far away now.'], ['onyx_test/cuff', 99, 'They are too far away now.'], ['onyx_test/cuff', 'Bob', 'They are too far away now.'],
    ['onyx_test/nope', 2, "You can't do that any more."], ['place_two/cuff', 2, "You can't do that any more."]]) {
    w = await open(s);
    assert.equal(await pick(s, w.id, key, target), says, `${key} ${target}`);
  }
  // A step more than the line allows still counts, as they may have moved since.
  await s.run('stand 2 104 100 30');
  w = await open(s);
  assert.equal(w.actions[0].no, 'Nobody is close enough.');
  assert.equal(await pick(s, w.id, 'onyx_test/cuff', 2), 'test cuff 1 2 onyx_test');
  // A wrong number, or the number of somebody else's menu: nothing at all.
  w = await open(s);
  const theirs = await open(s, 2, 0);
  assert.equal(await pick(s, w.id + 1, 'onyx_test/wave'), undefined);
  assert.equal(await pick(s, 'x', 'onyx_test/wave'), undefined);
  assert.equal(theirs.id, w.id + 1);
  assert.equal(await pick(s, w.id, 'onyx_test/wave', 2), 'test wave 1 nil onyx_test', 'a line without a target is done to nobody');
  // Between the menu and the pick: a grade down, off duty, the job gone, the line gone.
  w = await open(s);
  await sdk(s, 'SetJob', 1, 'police', 1); await sdk(s, 'SetDuty', 1, true);
  assert.equal(await pick(s, w.id, 'onyx_test/fine'), "You can't do that any more.");
  w = await open(s);
  await sdk(s, 'SetDuty', 1, false);
  assert.equal(await pick(s, w.id, 'onyx_test/cuff', 2), 'Go on duty first.');
  await sdk(s, 'SetDuty', 1, true);
  w = await open(s);
  await sdk(s, 'SetJob', 1, 'unemployed', 0);
  assert.equal(await pick(s, w.id, 'onyx_test/cuff', 2), "You can't do that any more.");
  w = await open(s);
  await sdk(s, 'RemoveAction', 'wave');
  assert.equal(await pick(s, w.id, 'onyx_test/wave'), "You can't do that any more.");
  // A script whose line goes wrong: it is said in the console and nothing else breaks.
  w = await open(s);
  assert.equal(await pick(s, w.id, 'onyx_test/breaks'), 'test breaks 1 nil onyx_test');
  await s.line(/its action "breaks" went wrong/);
  s.lines = s.lines.filter(l => !/its action "breaks" went wrong/.test(l));
  assert.deepEqual(keys(await open(s)), ['breaks']);
}));

test('once a second, and nothing without lines', () => on(async s => {
  assert.equal(await open(s), undefined, 'no lines at all: the key does nothing');
  await line(s, 'cuff', POLICE);
  assert.equal(await open(s), undefined, 'none for them');
  await line(s, 'wave', { label: 'Wave', everyone: true });
  const w = await open(s);
  assert.deepEqual(keys(w), ['wave']);
  assert.equal(await open(s, 1, 300), undefined, 'too soon');
  // Asking again is a new menu: the older one can't be picked from.
  const next = await open(s);
  assert.equal(await pick(s, w.id, 'onyx_test/wave'), undefined);
  assert.equal(await pick(s, next.id, 'onyx_test/wave'), 'test wave 1 nil onyx_test');
  assert.deepEqual(s.errors(), []);
}));

test('two scripts with the same name, and a script that stops', () => on(async s => {
  await line(s, 'cuff', { label: 'Cuff', everyone: true });
  assert.deepEqual(await other(s, 'cuff', { label: 'Their cuff', everyone: true, order: 1 }), [true]);
  // Not a stand-in: the name it gives for another script is not believed.
  assert.deepEqual(await other(s, 'theirs', { label: 'Theirs', everyone: true, order: 2, by: 'onyx_test' }), [true]);
  let w = await open(s);
  assert.deepEqual(w.actions.map(a => [a.key, a.label]), [['onyx_test/cuff', 'Cuff'], ['place_two/cuff', 'Their cuff'], ['place_two/theirs', 'Theirs']]);
  assert.equal(await pick(s, w.id, 'place_two/cuff'), 'two cuff 1 nil place_two');
  w = await open(s);
  assert.equal(await pick(s, w.id, 'onyx_test/cuff'), 'test cuff 1 nil onyx_test');
  // Stopped while the menu is up: the pick is refused. Its lines are gone after.
  w = await open(s);
  await s.run('stop place_two'); await sleep(2100);
  assert.equal(await pick(s, w.id, 'place_two/cuff'), "You can't do that any more.");
  assert.deepEqual((await open(s)).actions.map(a => a.key), ['onyx_test/cuff']);
  assert.deepEqual(s.errors(), []);
}, two));

test('a stand-in for another framework adds lines for the script it answers', async () => {
  const go = to => { change(to); appendFileSync(join(to, 'onyx/config/access.luau'), '\nConfig.access.go_betweens = { "place_two" }\n'); };
  await on(async s => {
    assert.deepEqual(await other(s, 'cuff', { label: 'Cuff', everyone: true, by: 'onyx_test' }), [true]);
    assert.deepEqual(await other(s, 'bad', { label: 'x', everyone: true, by: 'a b' }), [null, 'bad_value']);
    const w = await open(s);
    assert.deepEqual(w.actions.map(a => a.key), ['onyx_test/cuff']);
    assert.equal(await pick(s, w.id, 'onyx_test/cuff'), 'two cuff 1 nil onyx_test');
    // The stand-in stops: what it held for others goes with it.
    await s.run('stop place_two'); await sleep(2100);
    assert.equal(await open(s), undefined);
  }, { ...two, change: go });
});

test('"" for the key turns the menu off', () => on(async s => {
  await line(s, 'wave', { label: 'Wave', everyone: true });
  assert.equal(await open(s), undefined);
  assert.equal(await pick(s, 1, 'onyx_test/wave'), undefined);
  assert.deepEqual(s.errors(), []);
}, { change: to => { change(to); appendFileSync(join(to, 'onyx_ui/config.luau'), '\nConfig.actions_key = ""\n'); } }));
});
