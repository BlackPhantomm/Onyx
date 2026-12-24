// Places on the map: scripts say what kinds there are, admins put them down with /place,
// and a script hears who uses one. The game side is client_ui.luau.
import assert from 'node:assert/strict';
import { appendFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, test } from 'node:test';
import { root, sleep, uiProbe, withServer } from './harness.mjs';

const on = (fn, more = {}) => withServer({ change: uiProbe, ...more }, async s => { await s.join('Ann'); await fn(s); });
const sdk = (s, name, ...args) => s.run(`sdk ${name} ${JSON.stringify(args)}`, /RESULT (.*)/).then(m => JSON.parse(m[1]));
const kind = (s, type, def) => s.run(`placetype ${type} ${JSON.stringify(def)}`, /RESULT (.*)/).then(m => JSON.parse(m[1]));
const sent = (s, name, from = 0, who = 1) => s.line(new RegExp(`SENT ${name} ${who} (.*)`), from).then(m => JSON.parse(m[1]));
// What the game of a player has now: the newest full list it was sent.
const map = async (s, who = 1) => {
  await sleep(300);
  let list = [];
  for (const l of s.lines) {
    const m = l.match(new RegExp(`SENT places ${who} (.*)`));
    if (!m) continue;
    const [part, first] = JSON.parse(m[1]);
    list = [...(first ? [] : list), ...Object.values(part)];
  }
  return list;
};
const send = (s, event, ...values) => s.run(`act 1 ${event} ${JSON.stringify(values)}`);
const used = async (s, event, id) => {
  const from = s.lines.length;
  await send(s, event, id);
  await sleep(250);
  const line = s.lines.slice(from).find(l => l.includes(' USED '));
  return line && line.match(/USED (\S+) (\d+) (\S+) (.*)/).slice(1);
};
// The menu or form on the screen, and an answer to it.
const screen = async (s, from) => (await sent(s, 'ask', from)).slice(0, 3);
const pick = async (s, id, value) => {
  const from = s.lines.length;
  await send(s, 'answer', id, value);
  return from;
};
const admin = async s => { await s.run('rank 1 admin'); await sleep(300); };
const typed = async (s, words) => { const from = s.lines.length; await s.run(`cmd 1 ${words}`); return from; };

const SHOP = { label: 'Shop', prompt: 'Look at the shelves', radius: 2, ped: 's_m_x_aa_shopkeeperbodega_00', group: 'shops' };
const at = (x, more = {}) => ({ type: 'shop', name: `Shop ${x}`, x, y: 20, z: 5, ...more });

describe('places', { concurrency: 4 }, () => {
test('a place is put down, listed, saved and taken away', () => on(async s => {
  assert.deepEqual(await kind(s, 'shop', SHOP), [true]);
  const [place] = await sdk(s, 'AddPlace', at(10, { heading: 450, sign: 'Corner Shop', data: { stock: 'food' } }));
  assert.deepEqual(place, { id: 1, type: 'shop', name: 'Shop 10', label: 'Corner Shop', sign: 'Corner Shop',
    x: 10, y: 20, z: 5, heading: 90, radius: 2, data: { stock: 'food' } });
  assert.equal((await sdk(s, 'AddPlace', at(50)))[0].label, 'Shop');
  await sdk(s, 'AddPlace', at(60));
  assert.deepEqual(await sdk(s, 'RemovePlace', 2), [true]);
  assert.equal((await sdk(s, 'RemovePlace', 2))[1], 'not_found');
  await sleep(500);
  await s.run('restart onyx_ui', /onyx_ui/); await sleep(800);
  // The script tells its kinds again by itself.
  const [list] = await sdk(s, 'GetPlaces', 'shop');
  assert.deepEqual(list.map(p => [p.id, p.label]), [[1, 'Corner Shop'], [3, 'Shop']]);
  assert.deepEqual(list[0].data, { stock: 'food' });
  assert.equal((await sdk(s, 'AddPlace', at(70)))[0].id, 4);
  assert.deepEqual(Object.values((await sdk(s, 'GetPlaces', 'bank'))[0]), []);
}));

test('what can\'t be: bad names, bad spots, the same name twice, another script\'s kind', () => on(async s => {
  for (const [type, def] of [['a.b', SHOP], ['shop', { label: '' }], ['shop', { label: 'x', fields: [{ name: 'a' }, 5] }], ['shop', 5]]) {
    assert.equal((await kind(s, type, def))[1], 'bad_value', type);
  }
  await kind(s, 'shop', SHOP);
  assert.match((await s.run('two shop', /TWO (.*)/))[1], /"taken"/);
  assert.match((await s.run('two bank', /TWO (.*)/))[1], /true/);
  assert.equal((await sdk(s, 'AddPlace', at(1)))[0].id, 1);
  assert.equal((await sdk(s, 'AddPlace', at(1)))[1], 'name_taken');
  assert.equal((await sdk(s, 'AddPlace', at(1, { type: 'bank' })))[0].id, 2);
  for (const bad of [{ name: '' }, { x: 'here' }, { x: 1e9 }, { type: 'a b' }, { data: 'no' }, { data: { big: 'x'.repeat(9000) } }]) {
    assert.equal((await sdk(s, 'AddPlace', at(2, bad)))[1], 'bad_value', JSON.stringify(bad).slice(0, 40));
  }
  // Once the other script is off, its kind is free.
  await s.run('stop place_two', /place_two/); await sleep(300);
  assert.deepEqual(await kind(s, 'bank', SHOP), [true]);
}, { extra: [[join(root, 'tests/resources/place_two'), 'place_two']] }));

test('a game hears what to show, and only that', () => on(async s => {
  await kind(s, 'shop', SHOP);
  await kind(s, 'secret', { label: 'Secret', hidden: true });
  await kind(s, 'desk', { label: 'Desk', quiet: true, blip: false, ped: 'random', aim: true });
  await kind(s, 'stand', { label: 'Stand', ped: 'no_such_person' });
  await sdk(s, 'AddPlace', at(10));
  await sdk(s, 'AddPlace', at(20, { type: 'secret' }));
  await sdk(s, 'AddPlace', at(30, { type: 'desk' }));
  await sdk(s, 'AddPlace', at(40, { type: 'unknown', data: { code: 1 } }));
  await sdk(s, 'AddPlace', at(50, { type: 'stand' }));
  await send(s, 'hello');
  const list = await map(s);
  assert.deepEqual(list.map(p => p.label), ['Shop', 'Desk', 'Stand']);
  assert.deepEqual(list[0], { id: 1, label: 'Shop', prompt: 'Look at the shelves', x: 10, y: 20, z: 5, heading: 0,
    radius: 2, ped: 'cbbe9e407f67d2cc', blip: 'place' });
  assert.match(list[1].ped, /^[0-9a-f]{16}$/, 'somebody, the same for every game');
  assert.equal(list[1].aim, true);
  assert.equal(list[2].ped, undefined, 'a model the game doesn\'t have');
  assert.equal(list[1].quiet, true);
  assert.equal(list[1].blip, undefined);
  await sdk(s, 'RemovePlace', 1);
  assert.deepEqual((await map(s)).map(p => p.label), ['Desk', 'Stand']);
  await sdk(s, 'RemovePlace', 3);
  await sdk(s, 'RemovePlace', 5);
  assert.deepEqual(Object.values(await map(s)), []);
}));

test('the script hears who uses a place, when they stand there', () => on(async s => {
  await kind(s, 'shop', SHOP);
  await kind(s, 'desk', { label: 'Desk', quiet: true });
  await sdk(s, 'AddPlace', at(10, { data: { stock: 'food' } }));
  await sdk(s, 'AddPlace', at(10, { type: 'desk' }));
  await s.run('at 1 12 20 5');
  const [type, source, how, place] = await used(s, 'use', 1);
  assert.deepEqual([type, source, how], ['shop', '1', 'use']);
  assert.equal(JSON.parse(place).data.stock, 'food');
  assert.equal(await used(s, 'use', 1), undefined, 'twice at once');
  await sleep(700);
  assert.equal(await used(s, 'use', 2), undefined, 'a quiet one');
  assert.equal(await used(s, 'use', 99), undefined);
  assert.equal(await used(s, 'use', 'x'), undefined);
  assert.equal(await used(s, 'aim', 1), undefined, 'not asked for');
  await s.run('at 1 30 20 5');
  assert.equal(await used(s, 'use', 1), undefined, 'too far');
}));

test('a gun pointed at its person, for a script that asks', () => on(async s => {
  await kind(s, 'shop', { ...SHOP, aim: true });
  await sdk(s, 'AddPlace', at(10));
  await s.run('at 1 20 20 5');
  assert.deepEqual((await used(s, 'aim', 1))?.slice(0, 3), ['shop', '1', 'aim']);
  assert.equal(await used(s, 'aim', 1), undefined);
  await sleep(500);
  await s.run('at 1 40 20 5');
  assert.equal(await used(s, 'aim', 1), undefined);
  await send(s, 'hello');
  let from = s.lines.length;
  assert.deepEqual(await sdk(s, 'PosePlace', 1, 'hands_up'), [true]);
  assert.deepEqual(await sent(s, 'pose', from, -1), [1, 'hands_up']);
  assert.equal((await sdk(s, 'PosePlace', 1, 'dance'))[1], 'bad_value');
  assert.equal((await sdk(s, 'PosePlace', 9, 'stand'))[1], 'not_found');
  await send(s, 'hello');
  assert.equal((await map(s))[0].pose, 'hands_up');
}));

test('a place for one job is only there for that job', () => on(async s => {
  await kind(s, 'armory', { label: 'Armory', jobs: ['police'] });
  await kind(s, 'desk', { label: 'Desk', jobs: true });
  await sdk(s, 'AddPlace', at(10, { type: 'armory' }));
  await sdk(s, 'AddPlace', at(11, { type: 'desk', data: { job: 'ambulance' } }));
  await send(s, 'hello');
  assert.deepEqual(await map(s), []);
  await s.run('at 1 10 20 5');
  assert.equal(await used(s, 'use', 1), undefined);
  assert.deepEqual(await sdk(s, 'SetJob', 1, 'police', 0), [true]);
  assert.deepEqual((await map(s)).map(p => p.label), ['Armory']);
  assert.equal((await used(s, 'use', 1))?.[0], 'armory');
}));

test('a script that stopped: its places go, and come back with it', () => on(async s => {
  await kind(s, 'shop', SHOP);
  await sdk(s, 'AddPlace', at(10));
  await send(s, 'hello');
  assert.equal((await map(s)).length, 1);
  await s.run('stop onyx_test', /onyx_test/); await sleep(5500);
  assert.deepEqual(await map(s), []);
  await s.run('start onyx_test', /onyx_test/); await sleep(500);
  await kind(s, 'shop', SHOP);
  assert.equal((await map(s)).length, 1);
}));

test('/place is for admins', () => on(async s => {
  await kind(s, 'shop', SHOP);
  const from = await typed(s, 'place');
  await sleep(300);
  assert.equal(s.lines.slice(from).find(l => l.includes(' SENT ask ')), undefined);
  await s.run('rank 1 mod'); await sleep(300);
  const again = await typed(s, 'place'); await sleep(300);
  assert.equal(s.lines.slice(again).find(l => l.includes(' SENT ask ')), undefined);
}));

test('an admin sees every kind, the nearest place, and what is still needed', () => on(async s => {
  await kind(s, 'shop', SHOP);
  await kind(s, 'bank', { label: 'Bank', need: true });
  await kind(s, 'atm', { label: 'Cash machine' });
  await sdk(s, 'AddPlace', at(10)); await sdk(s, 'AddPlace', at(1300));
  await sdk(s, 'AddPlace', at(5, { type: 'lost' }));
  await admin(s); await s.run('at 1 10 34 5');
  const [, , def] = await screen(s, await typed(s, 'place'));
  assert.deepEqual([def.title, def.subtitle], ['Places', '3 on this server']);
  assert.deepEqual(def.items.map(i => [i.label, i.description, i.right, i.tone]), [
    ['Bank', 'Needed, none yet', '0', 'rose'], ['Cash machine', 'None yet', '0', undefined],
    ['Shop', 'Nearest 14 m', '2', undefined], ['lost', 'Its script isn\'t running', '1', 'amber']]);
}));

test('an admin puts one down, changes it, goes there and takes it away', () => on(async s => {
  await kind(s, 'shop', { ...SHOP, next: 'till', fields: [{ name: 'stock', label: 'What it sells', default: 'general' }, { name: 'step', type: 'number', count: true }] });
  await kind(s, 'till', { label: 'Till' });
  await admin(s); await s.run('at 1 10 34 5');
  let [, id, def] = await screen(s, await typed(s, 'place shop'));
  assert.deepEqual([def.title, def.subtitle, def.back], ['Shop', 'None on the map yet', true]);
  assert.deepEqual([def.items[0].label, def.items[0].description], ['Put one here', 'Where you stand, facing your way']);
  let form; [, id, form] = await screen(s, await pick(s, id, 1));
  assert.deepEqual(form.fields.map(f => [f.name, f.default]), [['name', 'Shop 1'], ['sign', undefined], ['stock', 'general'], ['step', 1], ['radius', 2]]);
  let from = await pick(s, id, { name: 'Corner', sign: 'Corner Shop', stock: 'food', step: 1, radius: 3 });
  assert.match((await sent(s, 'notify', from))[0], /Corner.*\/place till/);
  [, id, def] = await screen(s, from);
  assert.deepEqual(def.items[1], { label: 'Corner Shop', description: 'stock: food, step: 1', right: '0 m' });
  let [list] = await sdk(s, 'GetPlaces', 'shop');
  assert.deepEqual([list[0].name, list[0].heading, list[0].radius, list[0].data], ['Corner', 90, 3, { stock: 'food', step: 1, radius: 3 }]);

  // The same name again is refused, and nothing is put down.
  [, id] = await screen(s, await pick(s, id, 1));
  from = await pick(s, id, { name: 'Corner', stock: 'x', step: 2 });
  assert.match((await sent(s, 'notify', from))[0], /already/);
  assert.equal((await sdk(s, 'GetPlaces', 'shop'))[0].length, 1);

  [, id] = await screen(s, await typed(s, 'place shop'));
  [, id, def] = await screen(s, await pick(s, id, 2));
  assert.deepEqual([def.title, def.items.map(i => i.label)], ['Corner Shop', ['Go there', 'Change it', 'Move it here', 'Remove it']]);
  from = await pick(s, id, 1);
  assert.deepEqual(await sent(s, 'go', from), [10, 34, 5]);

  await s.run('at 1 50 34 5');
  [, id] = await screen(s, await typed(s, 'place shop'));
  [, id] = await screen(s, await pick(s, id, 2));
  [, id] = await screen(s, await pick(s, id, 3));
  assert.equal((await sdk(s, 'GetPlaces', 'shop'))[0][0].x, 50);

  [, id, form] = await screen(s, await pick(s, id, 2));
  assert.deepEqual(form.fields.map(f => f.default), ['Corner', 'Corner Shop', 'food', 1, 3]);
  await pick(s, id, { name: 'Corner 2', stock: 'food', step: 1 });
  [list] = await sdk(s, 'GetPlaces', 'shop');
  assert.deepEqual([list[0].name, list[0].label, list[0].radius], ['Corner 2', 'Shop', 2]);

  [, id] = await screen(s, await typed(s, 'place shop'));
  [, id] = await screen(s, await pick(s, id, 2));
  [form, id] = await screen(s, await pick(s, id, 4));
  assert.equal(form, 'confirm');
  await pick(s, id, true); await sleep(200);
  assert.deepEqual(Object.values((await sdk(s, 'GetPlaces', 'shop'))[0]), []);
}));

test('somebody who is no admin any more can\'t go on with an open menu', () => on(async s => {
  await kind(s, 'shop', SHOP);
  await admin(s); await s.run('at 1 10 34 5');
  let [, id] = await screen(s, await typed(s, 'place shop'));
  await s.run('norank 1 admin'); await sleep(300);
  const from = await pick(s, id, 1); await sleep(300);
  assert.equal(s.lines.slice(from).find(l => l.includes(' SENT ask ')), undefined);
}));
test('a stand-in for another framework registers a kind for the script it answers', async () => {
  const two = { extra: [[join(root, 'tests/resources/place_two'), 'place_two']] };
  const go = to => { uiProbe(to); appendFileSync(join(to, 'onyx/config/access.luau'), '\nConfig.access.go_betweens = { "place_two" }\n'); };
  // Anyone else saying a name is not believed: the kind is its own.
  await on(async s => {
    assert.match((await s.run('two bank onyx_test', /TWO (.*)/))[1], /true/);
    assert.equal((await kind(s, 'bank', SHOP))[1], 'taken');
  }, two);
  await withServer({ change: go, ...two }, async s => {
    assert.match((await s.run('two bank onyx_test', /TWO (.*)/))[1], /true/);
    assert.deepEqual(await kind(s, 'bank', SHOP), [true]);
    assert.match((await s.run('two bank place_two', /TWO (.*)/))[1], /"taken"/);
    assert.match((await s.run('two cafe a.b', /TWO (.*)/))[1], /"bad_value"/);
    // A script that isn't running holds nothing.
    assert.match((await s.run('two cafe not_here', /TWO (.*)/))[1], /true/);
    assert.deepEqual(await kind(s, 'cafe', SHOP), [true]);
  });
});
});
