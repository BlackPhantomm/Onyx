// Scripts written for XEL, on Onyx alone: no XEL on the server, and not a line of the
// scripts changed. extras/xel_core answers them. They need XEL's own scripts:
// XEL=<the resources folder of XEL>, and for items INVENTORY=<the phantominventory folder>.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { root, sleep, uiProbe, withServer } from './harness.mjs';

const { XEL, INVENTORY } = process.env;
const skip = XEL ? false : 'no XEL, see the top of this file';
const skipItems = XEL && INVENTORY ? false : 'no XEL or no INVENTORY, see the top of this file';
const inventory = { extra: [[INVENTORY, 'phantominventory']], change: uiProbe };
const standIn = [join(root, 'extras/xel_core'), 'xel_core'];
const script = name => [join(XEL, name), name];

// The probe goes in first, so the script works with its net and its commands.
const probe = (...names) => to => {
  for (const name of names) {
    writeFileSync(join(to, name, 'probe.luau'), readFileSync(join(root, 'tests/resources/xel_probe.luau'), 'utf8').replace('__NAME__', name));
    const manifest = join(to, name, 'resource.toml');
    writeFileSync(manifest, readFileSync(manifest, 'utf8').replace('server_scripts = [', 'server_scripts = ["probe.luau", '));
  }
};
const on = (names, fn, more = {}) => withServer({
  extra: [standIn, ...names.map(script), ...(more.extra ?? [])],
  change: to => { probe(...names)(to); more.change?.(to); },
}, fn);
// What a function of Onyx gives, asked through the SDK by the test script.
const sdk = async (s, name, ...args) => JSON.parse((await s.run(`sdk ${name} ${JSON.stringify(args)}`, /RESULT (.*)/))[1]);
// A player types a command of the script, and what came of it: the line the pattern finds.
const types = (s, name, source, line, pattern) => s.run(`p_${name} cmd ${source} ${line}`, pattern);
const sent = m => JSON.parse(m.input.match(/ SENT \S+ \S+ (.*)$/)[1]);
// What the script sends to a game next, after `does` (a console line).
const next = async (s, does, event, source = 1) => {
  const from = s.lines.length;
  await s.run(does);
  return sent(await s.line(new RegExp(` SENT ${event} ${source} `), from));
};
// The game of a player sends something: to Onyx's places, or to the script.
const game = (source, event, ...values) => `act ${source} ${event} ${JSON.stringify(values)}`;
const answers = (name, source, id, value) => `p_${name} act ${source} xel:ui:result ${JSON.stringify([id, value])}`;
// Onyx takes a use of a place from a player only every 0.7 seconds.
const USE_EVERY = 800;
const money = async (s, source = 1) => (await sdk(s, 'GetMoney', source, 'cash'))[0];

test('the dice script of XEL rolls for a player of Onyx', { skip }, () => on(['xel_dice'], async s => {
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  await s.join('Ann');
  const [ann] = await sdk(s, 'GetPlayer', 1);
  const [line] = sent(await types(s, 'xel_dice', 1, 'roll 2d6', / SENT chat:add 1 /));
  assert.equal(line.author, ann.character.name);
  assert.match(line.text, /^rolls 2d6: [1-6] \+ [1-6] = \d+$/);
  // Too many dice: the script says so with a notice, which is the stand-in's to show.
  const [notice] = sent(await types(s, 'xel_dice', 1, 'roll 11d6', / SENT xel:ui:notify 1 /));
  assert.equal(notice.type, 'error');
}));

test('the template script of XEL sells its flyer at a stand', { skip: skipItems }, () => on(['xel_template'], async s => {
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  await s.join('Ann');
  await s.run('start xel_template');
  await sleep(500);
  // Its item is in the inventory, and its kind of place can be put on the map.
  assert.equal((await sdk(s, 'GetItem', 'flyer'))[0].label, 'Flyer');
  const [stand] = await sdk(s, 'AddPlace', { type: 'flyerstand', name: 'one', x: 10, y: 10, z: 5 });
  assert.equal(stand.label, 'Flyer stand');
  await s.run('at 1 10 10 5');
  await s.run('p_xel_template at 1 10 10 5');

  // Nobody allowed the script anything yet: the player hears that it didn't work, the console how to allow it.
  let [id, asks] = await next(s, game(1, 'use', stand.id), 'xel:ui:dialog');
  assert.equal(asks.title, 'Flyer stand');
  let [notice] = await next(s, answers('xel_template', 1, id, {}), 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ["That didn't work.", 'error']);
  assert.equal(await money(s), 500);
  assert.ok(s.lines.some(l => /"xel_template" wants to .* onyx allow xel_template/.test(l)), 'how to allow it');

  await s.run('onyx allow xel_template money items', /xel_template may now change items/);
  await sleep(USE_EVERY);
  [id] = await next(s, game(1, 'use', stand.id), 'xel:ui:dialog');
  [notice] = await next(s, answers('xel_template', 1, id, {}), 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ['You took a flyer.', 'success']);
  assert.equal(await money(s), 498);
  assert.equal((await sdk(s, 'CountItem', 1, 'flyer'))[0], 1);

  // They said no: nothing is taken.
  await sleep(USE_EVERY);
  [id] = await next(s, game(1, 'use', stand.id), 'xel:ui:dialog');
  await s.run(answers('xel_template', 1, id, null));
  await sleep(300);
  assert.equal(await money(s), 498);
  assert.deepEqual(s.errors(), []);
}, inventory));

// What a script of XEL asks its core for, as XEL's kit asks it: `done`, what changed, yes or no, and the answer.
const rpc = async (s, method, ...args) => {
  const [done, list, ok, ...rest] = JSON.parse((await s.run(`p_${s.asks ?? 'xel_dice'} rpc ${method} ${JSON.stringify(args)}`, / RPC (.*)/))[1]);
  assert.equal(done, 'done', method);
  const changes = Array.isArray(list) ? list : []; // nothing changed: an empty table is {} in JSON
  return { changes, ok, rest, keys: changes.map(c => `${c[0]} ${c[1]}`).sort() };
};
const refused = async (s, why, method, ...args) => assert.deepEqual((({ ok, rest }) => [ok, rest[0]])(await rpc(s, method, ...args)), [false, why], method);

test('money, jobs, gangs and what scripts keep: asked the XEL way, done by Onyx', { skip }, () => on(['xel_dice'], async s => {
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  await s.join('Ann');
  await s.join('Bob');

  // Nobody allowed the script anything.
  await refused(s, 'not_allowed', 'money.add', '@1', 'cash', 5);
  assert.equal(await money(s), 500);
  await s.run('onyx allow xel_dice money jobs gangs', /xel_dice may now change gangs/);

  // The answer carries what changed, so the script knows the new balance at once.
  let did = await rpc(s, 'money.add', '@1', 'cash', 5, 'A gift');
  assert.deepEqual([did.ok, did.rest[0], did.keys], [true, true, ['1 money']]);
  assert.equal(did.changes[0][2].cash, 505);
  assert.equal(await money(s), 505);
  await refused(s, 'not_enough_money', 'money.remove', '@1', 'cash', 9000);
  await refused(s, 'invalid_amount', 'money.add', '@1', 'cash', -1);
  await refused(s, 'unknown_account', 'money.add', '@1', 'gold', 1);
  // Onyx has no dirty money unless the server adds the account.
  await refused(s, 'unknown_account', 'money.add', '@1', 'dirty', 1);
  did = await rpc(s, 'money.transfer', '@1', '@2', 'cash', 100, 'Rent');
  assert.deepEqual([did.ok, did.keys], [true, ['1 money', '2 money']]);
  assert.deepEqual([await money(s), await money(s, 2)], [405, 600]);
  await refused(s, 'same_person', 'money.transfer', '@1', '@1', 'cash', 1);
  did = await rpc(s, 'money.move', '@1', 'cash', 'bank', 5);
  assert.equal(did.changes[0][2].bank, 2505);
  assert.equal((await rpc(s, 'money.set', '@1', 'cash', 50)).ok, true);
  assert.equal(await money(s), 50);

  // Somebody who isn't playing, and somebody who never was.
  await refused(s, 'offline', 'money.add', 'ONXZZZZZ', 'cash', 5);
  await refused(s, 'not_found', 'money.add', 'somebody', 'cash', 5);

  did = await rpc(s, 'job.set', '@1', 'police', 1);
  assert.deepEqual([did.ok, did.keys, did.changes[0][2].name], [true, ['1 job'], 'police']);
  assert.equal((await sdk(s, 'GetJob', 1))[0].name, 'police');
  await refused(s, 'unknown_job', 'job.set', '@1', 'wizard', 0);
  await refused(s, 'unknown_grade', 'job.set', '@1', 'police', 99);
  assert.equal((await rpc(s, 'job.duty', '@1', true)).changes[0][2].onDuty, true);
  await refused(s, 'unknown_gang', 'gang.set', '@1', 'wizards', 0);

  // What a script keeps on a player is saved with their Onyx character.
  did = await rpc(s, 'meta.set', '@1', 'thirst', 40);
  // Only what scripts keep: not what Onyx keeps there itself, such as the character.
  assert.deepEqual([did.ok, did.keys, did.changes[0][2]], [true, ['1 metadata'], { thirst: 40 }]);
  assert.equal((await sdk(s, 'Get', 1, 'thirst'))[0], 40);
  // Adding stays between two ends, 0 and 100 unless the script names others.
  assert.deepEqual((await rpc(s, 'meta.add', '@1', 'thirst', 90)).rest, [100]);
  assert.deepEqual((await rpc(s, 'meta.add', '@1', 'thirst', -500, 10, 50)).rest, [10]);
  await refused(s, 'invalid_amount', 'meta.add', '@1', 'thirst', 'much');
  await refused(s, 'invalid_metadata', 'meta.set', '@1', 'job', 'x');

  did = await rpc(s, 'character.get', '@2');
  assert.deepEqual([did.ok, did.rest[0].source, did.rest[0].money.cash], [true, 2, 600]);
  assert.deepEqual(s.errors(), []);
}));

test('what Onyx can not do for XEL scripts yet, it says, once', { skip }, () => on(['xel_dice'], async s => {
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  await s.join('Ann');
  const said = /\[onyx\] xel_dice asked for vehicle\.store, which Onyx can't do for XEL scripts yet\./;
  await refused(s, 'unsupported', 'vehicle.store', '@1', 'ABC123');
  await refused(s, 'unsupported', 'vehicle.store', '@1', 'ABC123');
  assert.equal(s.lines.filter(l => said.test(l)).length, 1);
  // A script can only ask in its own name, and only one that said hello is heard.
  assert.match((await s.run('p_xel_dice rpc money.add as onyx ["@1","cash",5]', / RPC (.*)/))[1], /^(\[\]|\{\})$/);
  // Asked by a script whose call got no answer. Nothing is ever on its way here.
  assert.deepEqual(JSON.parse((await s.run('p_xel_dice ask xel_core rpc.resend', / ASKED (.*)/))[1]), [true, false]);
  assert.deepEqual(s.errors(), []);
}));

test('items: asked the XEL way, kept by the inventory of Onyx', { skip: skipItems }, () => on(['xel_template'], async s => {
  s.asks = 'xel_template';
  const count = async source => (await sdk(s, 'CountItem', source, 'flyer'))[0];
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  await s.join('Ann');
  await s.join('Bob');
  await s.run('start xel_template');
  for (let i = 0; i < 40 && !(await sdk(s, 'GetItem', 'flyer'))[0]; i++) await sleep(100);

  await refused(s, 'not_allowed', 'item.add', '@1', 'flyer', 3);
  await s.run('onyx allow xel_template items', /xel_template may now change items/);
  let did = await rpc(s, 'item.add', '@1', 'flyer', 3);
  assert.deepEqual([did.ok, did.keys], [true, ['1 items']]);
  assert.equal(await count(1), 3);
  await refused(s, 'unknown_item', 'item.add', '@1', 'unicorn', 1);
  await refused(s, 'invalid_amount', 'item.add', '@1', 'flyer', -1);
  assert.equal((await rpc(s, 'item.remove', '@1', 'flyer', 1)).ok, true);
  await refused(s, 'not_enough_items', 'item.remove', '@1', 'flyer', 50);
  assert.deepEqual((await rpc(s, 'item.canCarry', '@1', 'flyer', 1)).rest, [true]);
  await refused(s, 'too_heavy', 'item.canCarry', '@1', 'flyer', 1000000);

  // From one player to the other, in one step for both.
  did = await rpc(s, 'item.transfer', '@1', '@2', 'flyer', 1);
  assert.deepEqual([did.ok, did.keys], [true, ['1 items', '2 items']]);
  assert.deepEqual([await count(1), await count(2)], [1, 1]);
  await refused(s, 'same_person', 'item.transfer', '@1', '@1', 'flyer', 1);
  await refused(s, 'not_enough_items', 'item.transfer', '@1', '@2', 'flyer', 50);
  await refused(s, 'offline', 'item.transfer', '@1', 'ONXZZZZZ', 'flyer', 1);
  assert.deepEqual([await count(1), await count(2)], [1, 1]);

  // What somebody carries, as XEL scripts read it.
  const [bag] = (await rpc(s, 'inventory.get', `player:@1`)).rest;
  assert.equal(bag.label, 'Ann Tester');
  assert.deepEqual(bag.items.filter(i => i.name === 'flyer').map(i => [i.label, i.count, i.weight]), [['Flyer', 1, 5]]);
  assert.ok(bag.items.some(i => i.name === 'phone'), 'what they had already');
  await refused(s, 'not_found', 'inventory.get', 'stash:anything');

  // The script's own command, /giveflyer: only to somebody standing near.
  await s.run('p_xel_template at 1 10 10 5');
  await s.run('p_xel_template at 2 300 10 5');
  let [notice] = await next(s, 'p_xel_template cmd 1 giveflyer 2', 'xel:ui:notify');
  assert.equal(notice.type, 'error');
  assert.deepEqual([await count(1), await count(2)], [1, 1]);
  await s.run('p_xel_template at 2 11 10 5');
  [notice] = await next(s, 'p_xel_template cmd 1 giveflyer 2', 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ['You gave a flyer to Bob Tester.', 'success']);
  assert.deepEqual([await count(1), await count(2)], [0, 2]);

  // Bob uses one from their pockets: the script hears it, once.
  const flyer = (await sdk(s, 'GetItems', 2))[0].find(i => i.name === 'flyer');
  const from = s.lines.length;
  await s.run(`p_phantominventory act 2 phantominventory:act ${JSON.stringify(['use', 'me', flyer.slot])}`);
  assert.equal(sent(await s.line(/ SENT xel:ui:notify 2 /, from))[0].text, 'It says: be kind.');
  await sleep(300);
  assert.equal(s.lines.slice(from).filter(l => / SENT xel:ui:notify 2 /.test(l)).length, 1);

  // The inventory doesn't take the stand-in for XEL: it goes on working for Onyx.
  assert.deepEqual(JSON.parse((await s.run('p_xel_template ask phantominventory mode', / ASKED (.*)/))[1]), [true, 'own']);
  assert.deepEqual(JSON.parse((await s.run('p_phantominventory ask xel_core rpc.resend', / ASKED (.*)/))[1]), [true, 'nothing']);
  assert.deepEqual(s.errors(), []);
}, { extra: inventory.extra, change: to => { uiProbe(to); probe('phantominventory')(to); } }));
