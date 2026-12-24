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

// The template doesn't start with the server. Most scripts do, before Onyx is ready.
const early = to => {
  const manifest = join(to, 'xel_template/resource.toml');
  writeFileSync(manifest, readFileSync(manifest, 'utf8').replace('autostart = false', ''));
};

test('a script that starts with the server, before Onyx is ready, brings its things all the same', { skip: skipItems }, () => on(['xel_template'], async s => {
  await s.line(/Onyx [\d.]+ is ready/);
  for (let i = 0; i < 40 && !(await sdk(s, 'GetItem', 'flyer'))[0]; i++) await sleep(100);
  assert.equal((await sdk(s, 'GetItem', 'flyer'))[0].label, 'Flyer');
  assert.deepEqual(s.lines.filter(l => /not_ready|error/i.test(l)), []);
}, { ...inventory, change: to => { inventory.change(to); early(to); } }));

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

  // A script brings an item of its own: the games hear the new list.
  const start = s.lines.length;
  await rpc(s, 'registry.item', 'leaflet', { label: 'Leaflet', weight: 10 });
  const [key, items] = await tells(s, 'xel:client:shared', 2, start);
  assert.deepEqual([key, items.leaflet.label, items.flyer.label], ['items', 'Leaflet', 'Flyer']);
  await sleep(200);
  assert.equal(times(s, 'xel:client:shared', start), 2); // Ann and Bob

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
}, { extra: inventory.extra, change: to => { uiProbe(to); probe('phantominventory', 'xel_core')(to); } }));

// The stand-in itself with the probe in it: what it sends to the games, and what they send to it.
const core = { change: to => probe('xel_core')(to) };
const tells = (s, event, source, from) => s.line(new RegExp(` SENT ${event} ${source} `), from).then(sent);
const times = (s, event, from) => s.lines.slice(from).filter(l => l.includes(` SENT ${event} `)).length;

test('the games hear who their player is, and what changes', { skip }, () => on(['xel_dice'], async s => {
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  let from = s.lines.length;
  await s.join('Ann');
  const [me, shared] = await tells(s, 'xel:client:load', 1, from);
  assert.match(me.citizenid, /^ONX\w{5}$/);
  assert.deepEqual([me.source, me.fullname, me.money.cash, me.job.name], [1, 'Ann Tester', 500, 'unemployed']);
  assert.deepEqual([shared.jobs.police.label, shared.config.currency], ['Police', '$']);
  assert.equal(me.metadata.money, undefined);

  // Only the part that changed, whole.
  from = s.lines.length;
  await sdk(s, 'AddMoney', 1, 'cash', 5);
  assert.deepEqual((await tells(s, 'xel:client:update', 1, from)).map(v => v.cash ?? v), ['money', 505]);
  await sleep(200);
  assert.equal(times(s, 'xel:client:update', from), 1);

  // A script started again in a game asks who its player is: once, however often it asks.
  from = s.lines.length;
  await s.run('p_xel_core act 1 xel:client:hello []');
  await s.run('p_xel_core act 1 xel:client:hello []');
  await s.run('p_xel_core act 7 xel:client:hello []');
  assert.equal((await tells(s, 'xel:client:load', 1, from))[0].money.cash, 505);
  await sleep(500);
  assert.equal(times(s, 'xel:client:load', from), 1);

  // Back at choosing who to play: nobody for the scripts.
  from = s.lines.length;
  await s.run('p_xel_core emit onyx:choosing [1]');
  await s.line(/ SENT xel:client:unload 1 /, from);
  assert.deepEqual(s.errors(), []);
}, core));

test('the screens XEL scripts ask for are the ones of Onyx', { skip }, () => on(['xel_dice'], async s => {
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  await s.join('Ann');
  // What the stand-in's part in the game passes on, and what it gets back for the script.
  const shows = async (...ask) => {
    const from = s.lines.length;
    await s.run(`p_xel_core act 1 xel_core:ask ${JSON.stringify(ask)}`);
    return JSON.parse((await s.line(/SENT ask 1 (.*)/, from))[1]);
  };
  const back = async (id, ...value) => {
    const from = s.lines.length;
    await s.run(`act 1 answer ${JSON.stringify([id, ...value])}`);
    return tells(s, 'xel_core:answer', 1, from);
  };
  const MENU = { title: 'Corner shop', subtitle: 'Open', back: true, items: [{ label: 'Water', right: '$5', description: 'Cold' }, { label: 'Bread', disabled: true }] };

  let [kind, id, def] = await shows('menu', 'm1', MENU);
  assert.deepEqual([kind, def.title, def.subtitle, def.items[0].right, def.items[1].disabled], ['menu', 'Corner shop', 'Open', '$5', true]);
  assert.deepEqual(await back(id, 1), ['m1', 1]);
  [, id] = await shows('menu', 'm2', MENU);
  assert.deepEqual(await back(id, 'back'), ['m2', 'back']);
  [, id] = await shows('menu', 'm3', MENU);
  assert.deepEqual(await back(id, false), ['m3', false]);

  // A new one while the last is up: the last one is over.
  await shows('menu', 'm4', MENU);
  let from = s.lines.length;
  [, id] = await shows('menu', 'm5', MENU);
  assert.deepEqual(await tells(s, 'xel_core:answer', 1, from), ['m4', false]);
  await back(id, false);

  // Asking for values, and asking yes or no (which XEL scripts do with no fields).
  [kind, id, def] = await shows('dialog', 'd1', { title: 'How many', fields: [{ name: 'n', label: 'Count', type: 'number', min: 1, max: 5, required: true }, { name: 'gift', label: 'As a gift', type: 'check' },
    { name: 'kind', label: 'Kind', type: 'select', options: [{ value: 'a', label: 'A' }, { value: 'b', label: 'B' }] }, { name: 'note', label: 'Note' }] });
  assert.deepEqual([kind, def.title, def.fields.map(f => f.type).join()], ['form', 'How many', 'number,check,select,text']);
  assert.deepEqual(await back(id, { n: 3, kind: 'b' }), ['d1', { n: 3, gift: false, kind: 'b' }]);
  [kind, id, def] = await shows('dialog', 'd2', { title: 'Flyer stand', text: 'Buy one?', fields: [] });
  assert.deepEqual([kind, def.title, def.text], ['confirm', 'Flyer stand', 'Buy one?']);
  assert.deepEqual(await back(id, true), ['d2', {}]);
  [, id] = await shows('dialog', 'd3', { title: 'Flyer stand', text: 'Buy one?', fields: [] });
  assert.deepEqual(await back(id, false), ['d3', false]);

  // Something that takes a while: done when the time is up, or stopped where the script allows.
  from = s.lines.length;
  [kind, id, def] = await shows('progress', 'p1', { label: 'Reading', ms: 300 });
  assert.deepEqual([kind, def.label, def.ms], ['progress', 'Reading', 300]);
  assert.deepEqual(await tells(s, 'xel_core:answer', 1, from), ['p1', true]);
  [, id] = await shows('progress', 'p2', { label: 'Reading', ms: 5000, cancel: true });
  assert.deepEqual(await back(id, false), ['p2', false]);
  // The script takes it away itself: nothing to answer.
  [, id] = await shows('progress', 'p3', { label: 'Reading', ms: 5000 });
  from = s.lines.length;
  await s.run('p_xel_core act 1 xel_core:close ["p3"]');
  await s.line(/SENT close 1 /, from);
  await s.run('p_xel_core act 1 xel_core:close ["p3"]');
  await sleep(200);
  assert.equal(times(s, 'xel_core:answer', from), 0);

  // A notice.
  from = s.lines.length;
  await s.run(`p_xel_core act 1 xel_core:notify ${JSON.stringify([{ text: 'It says: be kind.', type: 'success', ms: 3000 }])}`);
  assert.deepEqual(JSON.parse((await s.line(/SENT notify 1 (.*)/, from))[1]), ['It says: be kind.', 'success', 3000]);

  // What can't be shown is over at once, and nothing breaks on what isn't a screen at all.
  from = s.lines.length;
  await s.run('p_xel_core act 1 xel_core:ask ["menu","m9",{"title":"Empty","items":[]}]');
  assert.deepEqual(await tells(s, 'xel_core:answer', 1, from), ['m9', false]);
  assert.equal(JSON.parse((await s.line(/ SENT notify 1 (.*)/, from))[1])[0], 'Empty'); // as XEL does: it says the title
  for (const bad of ['["menu","x"]', '["tea","x",{}]', '[1,2,3]', '["menu",{},{}]', `["menu","${'x'.repeat(80)}",{}]`]) await s.run(`p_xel_core act 1 xel_core:ask ${bad}`);
  await s.run('p_xel_core act 1 xel_core:notify [5]');
  await s.run('p_xel_core act 9 xel_core:ask ["menu","m1",{"title":"A","items":[{"label":"B"}]}]');
  await sleep(200);
  assert.deepEqual(s.errors(), []);

  // The screens of Onyx start again with a menu up: its script hears a no, and doesn't wait.
  await shows('menu', 'm10', { title: 'Stand', items: [{ label: 'Flyer' }] });
  await shows('progress', 'p10', { label: 'Reading', ms: 60000 });
  from = s.lines.length;
  await s.run('restart onyx_ui');
  await tells(s, 'xel_core:answer', 1, from);
  await sleep(300);
  assert.deepEqual(s.lines.slice(from).filter(l => l.includes(' SENT xel_core:answer 1 ')).map(l => JSON.parse(l.match(/ SENT \S+ \S+ (.*)$/)[1])).sort(), [['m10', false], ['p10', false]]);
}, { change: to => { uiProbe(to); probe('xel_core')(to); } }));
