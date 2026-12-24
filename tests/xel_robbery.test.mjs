// XEL's robbery script (hold-ups and the fence) on Onyx alone: no XEL on the server, and not a
// line of the script changed. extras/xel_core answers it. It needs XEL's own scripts and the
// inventory: XEL=<the resources folder of XEL>, INVENTORY=<the phantominventory folder>.
import test from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { answers, game, inventory, next, on, probe, sdk, skipItems, sleep, uiProbe, USE_EVERY } from './xel_kit.mjs';

const NAME = 'xel_robbery';
const skip = skipItems;
const READY = /XEL scripts can run here\. Onyx answers them\./;

// The script's config.luau is the server owner's: they change values in it. Each change
// must find its line, or the check would run with another config than it says.
const owner = (...changes) => to => {
  const file = join(to, NAME, 'config.luau');
  let text = readFileSync(file, 'utf8');
  for (const [from, into] of changes) {
    assert.ok(text.includes(from), `config.luau of ${NAME} has no "${from}"`);
    text = text.replace(from, into);
  }
  writeFileSync(file, text);
};
// The owner adds dirty money to Onyx, as config/money.luau says how.
const dirtyAccount = to => appendFileSync(join(to, 'onyx/config/money.luau'), '\ntable.insert(Config.accounts, { name = "dirty", label = "Dirty money" })\n');
const server = (fn, ...changes) => on([NAME], fn, { extra: inventory.extra, change: to => { uiProbe(to); probe('xel_core')(to); for (const c of changes) c(to); } });

const count = async (s, source, name) => (await sdk(s, 'CountItem', source, name))[0];
// Everything a player has that a robbery or a fence could change.
const has = async (s, source = 1) => ({
  money: (await sdk(s, 'GetMoney', source))[0],
  bills: await count(s, source, 'markedbills'), jewels: await count(s, source, 'robbery_jewels'), gold: await count(s, source, 'robbery_goldbar'),
});
// The script's items come a moment after Onyx is ready.
const itemsThere = async s => {
  for (let i = 0; i < 50 && !(await sdk(s, 'GetItem', 'robbery_goldbar'))[0]; i++) await sleep(100);
};
const allowed = s => s.run(`onyx allow ${NAME} money items`, new RegExp(`${NAME} may now change items`));
// Something more in the pockets, and the script knows: the inventory tells of a change a moment later.
const holds = async (s, source, name, n) => {
  const from = s.lines.length;
  assert.deepEqual(await sdk(s, 'AddItem', source, name, n), [true]);
  await s.line(new RegExp(` SENT xel:client:update ${source} \\["items"`), from);
};
// Both probes put a player somewhere: Onyx's places and the script each ask the platform.
const stands = async (s, source, x, y, z) => {
  await s.run(`at ${source} ${x} ${y} ${z}`);
  await s.run(`p_${NAME} at ${source} ${x} ${y} ${z}`);
};
// The notices the script sent a player since `from`: [text, type].
const notices = (s, from, source = 1) => s.lines.slice(from).filter(l => l.includes(` SENT xel:ui:notify ${source} `))
  .map(l => JSON.parse(l.match(/ SENT \S+ \S+ (.*)$/)[1])[0]).map(n => [n.text, n.type]);

test('the robbery script of XEL starts on Onyx: its items, its kinds of place, its own tables', { skip }, () => server(async s => {
  await s.line(READY);
  await s.join('Ann');
  await itemsThere(s);
  await sleep(500);

  // Its three items are in the inventory of Onyx, with the script's words and weights.
  const item = async name => (({ label, weight, info }) => [label, weight, info])((await sdk(s, 'GetItem', name))[0]);
  assert.deepEqual(await item('markedbills'), ['Marked bills', 1, 'Cash from a hold-up, its numbers written down. A fence takes it.']);
  assert.deepEqual(await item('robbery_jewels'), ['Jewels', 50, 'Rings and necklaces. Too hot to wear.']);
  assert.deepEqual(await item('robbery_goldbar'), ['Gold bar', 1000, 'Heavy, and numbered.']);
  // The script says nothing of how many go in one slot: with XEL that is any number, and a
  // dollar a bill, hundreds have to fit in a pocket.
  assert.deepEqual(await sdk(s, 'AddItem', 1, 'markedbills', 600), [true]);
  assert.equal(await count(s, 1, 'markedbills'), 600);

  // Its kinds of place can be put on the map, each with the script's name for it.
  const [shop] = await sdk(s, 'AddPlace', { type: 'robbery', name: 'corner', x: 10, y: 10, z: 5, data: { kind: 'store' } });
  const [safe] = await sdk(s, 'AddPlace', { type: 'robbery_spot', name: 'safe', x: 12, y: 10, z: 5, data: { robbery: 'corner', what: 'safe' } });
  const [fence] = await sdk(s, 'AddPlace', { type: 'fence', name: 'docks', x: 50, y: 10, z: 5 });
  assert.deepEqual([shop.label, safe.label, fence.label], ['Hold-up', 'Robbery: register, case, safe', 'Fence']);

  // What a game hears of them: somebody stands at the hold-up, to aim at and with no key of
  // Onyx; neither is on the map; the spot is only a point for the script.
  const from = s.lines.length;
  await s.run('act 1 hello []');
  const list = JSON.parse((await s.line(/ SENT places 1 (.*)$/, from))[1])[0];
  const told = Object.fromEntries(list.map(p => [p.id, p]));
  assert.deepEqual(list.map(p => p.id).sort(), [shop.id, fence.id].sort());
  assert.deepEqual([told[shop.id].quiet, told[shop.id].aim, told[shop.id].blip ?? null, typeof told[shop.id].ped], [true, true, null, 'string']);
  assert.deepEqual([told[fence.id].prompt, told[fence.id].quiet ?? null, told[fence.id].blip ?? null, told[fence.id].ped ?? null], ['Sell what you took', null, null, null]);

  // Its tables are the platform's database of the script itself, not asked of the core.
  const tables = (await s.sql("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name", true, NAME)).map(r => r.name);
  assert.deepEqual(tables, ['xel_robbery', 'xel_robbery_paid']);
  assert.deepEqual(s.lines.filter(l => /unsupported|can't do for XEL scripts|database:|no robberies until/.test(l)), []);
  assert.deepEqual(s.errors(), []);
}));

test('the fence buys what a robbery gave, for dirty money', { skip }, () => server(async s => {
  await s.line(READY);
  await s.join('Ann');
  await itemsThere(s);
  await allowed(s);
  const [fence] = await sdk(s, 'AddPlace', { type: 'fence', name: 'docks', x: 50, y: 10, z: 5 });
  await stands(s, 1, 50, 10, 5);

  // Nothing they want: the script says so, and asks nothing.
  let from = s.lines.length;
  let [notice] = await next(s, game(1, 'use', fence.id), 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ['You have nothing they want.', 'info']);
  const before = await has(s);
  assert.deepEqual(before.money, { cash: 500, bank: 2500, dirty: 0 });

  // Two jewels: the fence names its price, and asks.
  assert.ok((await sdk(s, 'AddItem', 1, 'robbery_jewels', 2))[0]);
  await sleep(USE_EVERY);
  let [id, asks] = await next(s, game(1, 'use', fence.id), 'xel:ui:dialog');
  assert.deepEqual([asks.title, asks.text], ['Fence', 'Sell all for $360']);
  // No: nothing is sold.
  await s.run(answers(NAME, 1, id, false));
  await sleep(300);
  assert.deepEqual(await has(s), { ...before, jewels: 2 });

  // Yes: the jewels are gone and their price is there, as dirty money and nowhere else.
  await sleep(USE_EVERY);
  [id] = await next(s, game(1, 'use', fence.id), 'xel:ui:dialog');
  [notice] = await next(s, answers(NAME, 1, id, {}), 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ['Sold for $360 in dirty money.', 'success']);
  assert.deepEqual(await has(s), { ...before, money: { cash: 500, bank: 2500, dirty: 360 } });

  // Marked bills, a dollar each, with a gold bar.
  await sdk(s, 'AddItem', 1, 'markedbills', 40);
  await sdk(s, 'AddItem', 1, 'robbery_goldbar', 1);
  await sleep(USE_EVERY);
  [id, asks] = await next(s, game(1, 'use', fence.id), 'xel:ui:dialog');
  assert.equal(asks.text, 'Sell all for $2,540');
  [notice] = await next(s, answers(NAME, 1, id, {}), 'xel:ui:notify');
  assert.equal(notice.type, 'success');
  assert.deepEqual(await has(s), { ...before, money: { cash: 500, bank: 2500, dirty: 2900 } });
  assert.deepEqual(notices(s, from).length, 3);
  assert.deepEqual(s.errors(), []);
}, dirtyAccount));

// ------------------------------------------------------------------ hold-ups
const PISTOL = '362c337e'; // the game's hash of a pistol: what the script's config asks for in the hand
const holdups = owner(['holdups = false,', 'holdups = true,']);
// The owner makes the register of a store quick to empty, and the alarm quick to ring.
const quick = owner(['register = { ms = 15000, dirty = { 250, 600 } }', 'register = { ms = 1000, dirty = { 250, 600 } }'], ['zone = 20, alarm = 20,', 'zone = 20, alarm = 2,']);

// A player whose game says what is in their hand, which a test bot does when told to.
const joins = async (s, name, weapon) => {
  const from = s.lines.length;
  s.connect(name, weapon ? ['--weapon', weapon] : []);
  await s.line(new RegExp(`LOADED ${name} id=`), from);
  if (weapon) await sleep(700); // what is in the hand comes with the first word of where they stand
};
// A store with a clerk at 10 10 5, Ann (1) there, and Bob (2) of the police far away.
const scene = async (s, { armed = PISTOL, gun = true, police = true, onDuty = true } = {}) => {
  await s.line(READY);
  await joins(s, 'Ann', armed);
  await joins(s, 'Bob');
  await itemsThere(s);
  await allowed(s);
  const [shop] = await sdk(s, 'AddPlace', { type: 'robbery', name: 'corner', sign: 'Corner store', x: 10, y: 10, z: 5, data: { kind: 'store' } });
  if (police) assert.deepEqual(await sdk(s, 'SetJob', 2, 'police', 1), [true]);
  if (police && onDuty) await sdk(s, 'SetDuty', 2, true);
  if (gun) await holds(s, 1, 'pistol', 1);
  await stands(s, 1, 10, 10, 5);
  await stands(s, 2, 500, 500, 5);
  await sleep(300);
  return shop;
};
// Her game asks to hold the place up: the script's own prompt near the clerk.
const holdsUp = (id, source = 1) => `p_${NAME} act ${source} xel_robbery:start [${id}]`;
const works = (id, source = 1) => `p_${NAME} act ${source} xel_robbery:act [${id}]`;

test('a hold-up from the gun to the money', { skip }, () => server(async s => {
  const shop = await scene(s);
  const before = await has(s);
  assert.deepEqual(before.money, { cash: 500, bank: 2500, dirty: 0 });

  // It begins: she is told, her game gets the robbery, and the clerk raises their hands in every game.
  let from = s.lines.length;
  let [notice] = await next(s, holdsUp(shop.id), 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ['Hold-up: Corner store. Get what you came for and get out.', 'warning']);
  const state = JSON.parse((await s.line(/ SENT xel_robbery:state 1 (.*)$/, from))[1])[0];
  assert.deepEqual([state.id, state.label, state.spots.length], [shop.id, 'Corner store', 1]);
  const pose = JSON.parse((await s.line(/ SENT pose -1 (.*)$/, from))[1]);
  assert.deepEqual(pose, [shop.id, 'hands_up']);

  // The alarm: the police on duty are told where, the robber that it rang.
  const alarm = JSON.parse((await s.line(/ SENT xel:ui:notify 2 (.*)$/, from))[1])[0];
  assert.deepEqual([alarm.text, alarm.type], ['Alarm: hold-up at Corner store.', 'warning']);
  await s.line(/ SENT xel:ui:notify 1 \[\{.*The alarm went off\./, from);
  assert.deepEqual(notices(s, from, 2).length, 1);

  // The register: a bar that fills, then the money, dirty and within what the config says.
  from = s.lines.length;
  const [id, bar] = await next(s, works(state.spots[0].id), 'xel:ui:progress');
  assert.deepEqual([bar.label, bar.ms], ['Emptying the register', 1000]);
  assert.deepEqual(await has(s), before);
  await sleep(1100);
  [notice] = await next(s, answers(NAME, 1, id, true), 'xel:ui:notify');
  const after = await has(s);
  const got = after.money.dirty;
  assert.ok(got >= 250 && got <= 600, `the register gave ${got}`);
  assert.deepEqual([notice.text, notice.type], [`Done. You got $${got}.`, 'success']);
  assert.deepEqual(after, { ...before, money: { cash: 500, bank: 2500, dirty: got } });
  await s.line(/ SENT xel:ui:notify 1 \[\{.*There is nothing left: get out\./, from);

  // Nothing more to take: a second go at the register gives nothing.
  await sleep(1100);
  from = s.lines.length;
  await s.run(works(state.spots[0].id));
  await sleep(1500);
  assert.equal((await has(s)).money.dirty, got);
  assert.deepEqual(s.errors(), []);
}, holdups, quick, dirtyAccount));

test('a hold-up and a fence on a server without dirty money: nothing is paid, nothing is taken', { skip }, () => server(async s => {
  const shop = await scene(s);
  const before = await has(s);
  assert.deepEqual(before.money, { cash: 500, bank: 2500 });

  let from = s.lines.length;
  await next(s, holdsUp(shop.id), 'xel:ui:notify');
  const state = JSON.parse((await s.line(/ SENT xel_robbery:state 1 (.*)$/, from))[1])[0];
  const [id] = await next(s, works(state.spots[0].id), 'xel:ui:progress');
  await sleep(1100);
  let [notice] = await next(s, answers(NAME, 1, id, true), 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ["That didn't work: unknown_account.", 'error']);
  assert.deepEqual(await has(s), before);

  // The fence: it takes nothing it can't pay for.
  const [fence] = await sdk(s, 'AddPlace', { type: 'fence', name: 'docks', x: 50, y: 10, z: 5 });
  await holds(s, 1, 'robbery_jewels', 2);
  await stands(s, 1, 50, 10, 5);
  const [ask] = await next(s, game(1, 'use', fence.id), 'xel:ui:dialog');
  [notice] = await next(s, answers(NAME, 1, ask, {}), 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ["That didn't work: unknown_account.", 'error']);
  assert.deepEqual(await has(s), { ...before, jewels: 2 });
  assert.deepEqual(s.errors(), []);
}, holdups, quick));

// What the script answers a try with: its first notice to that player.
const tries = async (s, command, source = 1) => (({ text, type }) => [text, type])((await next(s, command, 'xel:ui:notify', source))[0]);
const AGAIN = 1100; // the script takes one try a second from a player

test('who may not hold a place up, and when: too far, no police, the police themselves, too soon again', { skip }, () => server(async s => {
  const shop = await scene(s, { onDuty: false });
  const before = await has(s);

  assert.deepEqual(await tries(s, holdsUp(99)), ['There is nothing to hold up here.', 'error']);
  await stands(s, 1, 30, 10, 5);
  await sleep(AGAIN);
  assert.deepEqual(await tries(s, holdsUp(shop.id)), ['Too far away.', 'error']);

  // Bob has the job but is off duty: nobody would come.
  await stands(s, 1, 12, 10, 5);
  await sleep(AGAIN);
  assert.deepEqual(await tries(s, holdsUp(shop.id)), ['Too quiet: not enough police on duty (0 of 1 needed).', 'error']);

  // On duty he counts, and can't rob it himself.
  const from = s.lines.length;
  await sdk(s, 'SetDuty', 2, true);
  await s.line(/ SENT xel:client:update 2 \["job",.*"onDuty":true/, from);
  await stands(s, 2, 10, 10, 5);
  assert.deepEqual(await tries(s, holdsUp(shop.id, 2), 2), ['Not while on duty.', 'error']);
  await stands(s, 2, 500, 500, 5);
  assert.equal(s.lines.filter(l => l.includes(' SENT pose ')).length, 0);

  // Now it works. She walks out of the zone: it is over for her, the clerk stands again, nothing was paid.
  await sleep(AGAIN);
  assert.equal((await tries(s, holdsUp(shop.id)))[1], 'warning');
  let at = s.lines.length;
  await stands(s, 1, 100, 10, 5);
  await s.line(/ SENT xel:ui:notify 1 \[\{.*You left: the hold-up is over for you\./, at);
  assert.deepEqual(JSON.parse((await s.line(/ SENT pose -1 (.*)$/, at))[1]), [shop.id, 'stand']);

  // Back at once: the place has nothing for an hour.
  await stands(s, 1, 10, 10, 5);
  await sleep(AGAIN);
  assert.deepEqual(await tries(s, holdsUp(shop.id)), ['There is nothing to take here yet. Come back in 60 min.', 'error']);
  // And its register can't be worked without a robbery.
  at = s.lines.length;
  await s.run(works(shop.id));
  await sleep(500);
  assert.equal(s.lines.slice(at).filter(l => l.includes(' SENT xel:ui:progress ')).length, 0);
  assert.deepEqual(await has(s), before);
  assert.deepEqual(s.errors(), []);
}, holdups, quick, dirtyAccount));

test('a hold-up needs a gun of their own in the hand, as their game says it', { skip }, () => server(async s => {
  // Ann has a pistol in her pockets and nothing in her hand.
  const shop = await scene(s, { armed: null });
  assert.deepEqual(await tries(s, holdsUp(shop.id)), ['You need a gun in your hand: Pistol or Rifle.', 'error']);

  // Cid holds a pistol that is not in his pockets.
  await joins(s, 'Cid', PISTOL);
  await stands(s, 3, 10, 10, 5);
  assert.deepEqual(await tries(s, holdsUp(shop.id, 3), 3), ["That gun isn't yours: hold up a place with Pistol or Rifle from your pockets.", 'error']);

  // Dan has the pistol in his pockets, and in his hand something the config doesn't name
  // (any number that is neither of its two).
  await joins(s, 'Dan', '1b06d571');
  await holds(s, 4, 'pistol', 1);
  await stands(s, 4, 10, 10, 5);
  assert.deepEqual(await tries(s, holdsUp(shop.id, 4), 4), ["That won't scare anyone: you need Pistol or Rifle in your hand.", 'error']);

  assert.equal(s.lines.filter(l => l.includes(' SENT pose ') || l.includes(' SENT xel_robbery:state ')).length, 0);
  assert.deepEqual(s.errors(), []);
}, holdups, quick, dirtyAccount));

test('a robber who leaves the server while the register empties is paid nothing', { skip }, () => server(async s => {
  const shop = await scene(s);
  await next(s, holdsUp(shop.id), 'xel:ui:notify');
  const [, bar] = await next(s, works(shop.id), 'xel:ui:progress');
  assert.equal(bar.ms, 30000);
  const from = s.lines.length, began = Date.now();
  // Her game is gone without a word. The server sees it some fifteen seconds later, the bar still filling.
  s.bots[0].kill('SIGKILL');

  // The robbery is over, the clerk stands again, and the server said nothing of an error.
  assert.deepEqual(JSON.parse((await s.line(/ SENT pose -1 (.*)$/, from, 28000))[1]), [shop.id, 'stand']);
  assert.ok(Date.now() - began < 28000, 'she was gone before the bar was full');
  await sleep(1500);
  assert.deepEqual(s.errors(), []);
  // She comes back with what she had.
  await joins(s, 'Ann', PISTOL);
  const ann = Number(s.lines.findLast(l => /LOADED Ann id=/.test(l)).match(/LOADED Ann id=(\d+)/)[1]);
  assert.deepEqual((await has(s, ann)).money, { cash: 500, bank: 2500, dirty: 0 });
  assert.deepEqual(s.errors(), []);
}, holdups, owner(['register = { ms = 15000, dirty = { 250, 600 } }', 'register = { ms = 30000, dirty = { 250, 600 } }']), dirtyAccount));

test('aiming at the clerk holds the place up, the key of Onyx does not', { skip }, () => server(async s => {
  const shop = await scene(s);
  // Cid aims with nothing in his hand, as a changed game could say: the script's word, once, and no robbery.
  await joins(s, 'Cid');
  await stands(s, 3, 12, 10, 5);
  assert.deepEqual(await tries(s, game(3, 'aim', shop.id), 3), ['You need a gun in your hand: Pistol or Rifle.', 'error']);
  await sleep(AGAIN);
  let from = s.lines.length;
  await s.run(game(3, 'aim', shop.id));
  await sleep(500);
  assert.deepEqual(notices(s, from, 3), []);

  // The place has somebody standing there and no key: pressing it does nothing.
  await stands(s, 1, 14, 10, 5);
  from = s.lines.length;
  await s.run(game(1, 'use', shop.id));
  await sleep(500);
  assert.deepEqual(notices(s, from), []);
  // From across the street she is too far for the script, and it says so.
  await stands(s, 1, 22, 10, 5);
  assert.deepEqual(await tries(s, game(1, 'aim', shop.id)), ['Too far away.', 'error']);
  // Near, her gun at the clerk: the hold-up begins.
  await stands(s, 1, 14, 10, 5);
  await sleep(AGAIN);
  from = s.lines.length;
  assert.deepEqual(await tries(s, game(1, 'aim', shop.id)), ['Hold-up: Corner store. Get what you came for and get out.', 'warning']);
  assert.deepEqual(JSON.parse((await s.line(/ SENT pose -1 (.*)$/, from))[1]), [shop.id, 'hands_up']);
  // She keeps aiming: nothing more is said.
  await sleep(AGAIN);
  from = s.lines.length;
  await s.run(game(1, 'aim', shop.id));
  await sleep(500);
  assert.deepEqual(notices(s, from), []);
  assert.deepEqual(s.errors(), []);
}, holdups, quick, dirtyAccount));

test('until the owner allows the script, the fence takes and pays nothing, and the console says how', { skip }, () => server(async s => {
  await s.line(READY);
  await s.join('Ann');
  await itemsThere(s);
  const [fence] = await sdk(s, 'AddPlace', { type: 'fence', name: 'docks', x: 50, y: 10, z: 5 });
  await holds(s, 1, 'robbery_jewels', 2);
  await stands(s, 1, 50, 10, 5);
  const before = await has(s);
  const from = s.lines.length;
  const [id] = await next(s, game(1, 'use', fence.id), 'xel:ui:dialog');
  const [notice] = await next(s, answers(NAME, 1, id, {}), 'xel:ui:notify');
  assert.deepEqual([notice.text, notice.type], ["That didn't work: not_allowed.", 'error']);
  assert.deepEqual(await has(s), before);
  await s.line(/"xel_robbery" wants to .*onyx allow xel_robbery/, 0);
  assert.deepEqual(s.errors(), []);
}, dirtyAccount));

// ------------------------------------------------------------------ the game's own robberies
const says = (event, ...values) => `p_${NAME} act 1 xel_robbery:${event} ${JSON.stringify(values)}`;
const bills = owner(['money = false,', 'money = true,']);

test('as it comes, the script makes a robbery of the game\'s own one of its own, and pays nothing', { skip }, () => server(async s => {
  await scene(s);
  await sdk(s, 'RemovePlace', 1);
  const before = await has(s);
  // Its own hold-ups are off: the prompt of its client does nothing.
  let from = s.lines.length;
  await s.run(holdsUp(1));
  await sleep(500);
  assert.deepEqual(notices(s, from), []);

  // Her game says she threatens the clerk of one of the game's shops, where she stands.
  await sleep(AGAIN);
  from = s.lines.length;
  assert.deepEqual(await tries(s, says('site', 10, 10, 5)), ['Hold-up: Store. Get what you came for and get out.', 'warning']);
  const state = JSON.parse((await s.line(/ SENT xel_robbery:state 1 (.*)$/, from))[1])[0];
  assert.deepEqual([state.label, Object.keys(state.spots).length], ['Store', 0]); // nothing of the script's to empty: the game's registers are the loot
  // The police hear of it as of any other.
  const alarm = JSON.parse((await s.line(/ SENT xel:ui:notify 2 (.*)$/, from))[1])[0];
  assert.equal(alarm.text, 'Alarm: hold-up at Store.');
  // What her game says it took is worth nothing as the script comes: a game can say anything.
  from = s.lines.length;
  await s.run(says('took', 300, 10, 10, 5));
  await sleep(800);
  assert.deepEqual(notices(s, from), []);
  assert.deepEqual(await has(s), before);
  assert.deepEqual(s.errors(), []);
}, owner(['zone = 20, alarm = 20,', 'zone = 20, alarm = 1,'])));

test('with native.money on, cash of the game\'s own robbery becomes marked bills, up to the most one robbery pays', { skip }, () => server(async s => {
  await scene(s);
  const before = await has(s);
  assert.deepEqual(before.money, { cash: 500, bank: 2500 });

  // No robbery, no bills.
  let from = s.lines.length;
  await s.run(says('took', 300, 10, 10, 5));
  await sleep(600);
  assert.deepEqual(await has(s), before);

  await next(s, says('site', 10, 10, 5), 'xel:ui:notify');
  assert.deepEqual(await tries(s, says('took', 300, 10, 10, 5)), ['$300 in marked bills.', 'success']);
  assert.deepEqual(await has(s), { ...before, bills: 300 });
  // A changed game says a million: the most of one robbery, 2000 with what she has.
  assert.deepEqual(await tries(s, says('took', 1000000, 10, 10, 5)), ['$1,700 in marked bills.', 'success']);
  assert.deepEqual(await has(s), { ...before, bills: 2000 });
  // And nothing after that.
  from = s.lines.length;
  await s.run(says('took', 50, 10, 10, 5));
  await sleep(800);
  assert.deepEqual(notices(s, from), []);
  // Nor for a claim from somewhere else.
  await s.run(says('took', 50, 400, 400, 5));
  await sleep(500);
  assert.deepEqual(await has(s), { ...before, bills: 2000 });
  assert.deepEqual(s.errors(), []);
}, bills));

// A gap in what is paid, kept here until it is closed: the player hears "unknown_account", a word
// for scripts, and the owner hears nothing, so nobody learns that one line in Onyx's
// config/money.luau is missing. The answer to `exchange` is where it would be said.
test('a server without dirty money: the console tells the owner which account the script pays into', { skip, todo: 'exchange and money.* of the stand-in say nothing on the console when a script names an account Onyx does not have' }, () => server(async s => {
  await s.line(READY);
  await s.join('Ann');
  await itemsThere(s);
  await allowed(s);
  const [fence] = await sdk(s, 'AddPlace', { type: 'fence', name: 'docks', x: 50, y: 10, z: 5 });
  await holds(s, 1, 'robbery_jewels', 2);
  await stands(s, 1, 50, 10, 5);
  const from = s.lines.length;
  const [id] = await next(s, game(1, 'use', fence.id), 'xel:ui:dialog');
  await next(s, answers(NAME, 1, id, {}), 'xel:ui:notify');
  await sleep(300);
  const said = s.lines.slice(from).filter(l => !l.includes(' SENT ') && !l.includes(' RESULT ') && /xel_robbery/.test(l) && /dirty/.test(l));
  assert.equal(said.length, 1, 'no console line names xel_robbery and the account "dirty"');
}));
