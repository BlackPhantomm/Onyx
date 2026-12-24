// The shops script of XEL (xel_shops) on Onyx alone: its shelves and its dealership, with
// not a line of it changed. It needs XEL's own scripts and an inventory:
// XEL=<the resources folder of XEL>, INVENTORY=<the phantominventory folder>.
import test from 'node:test';
import assert from 'node:assert/strict';
import { answers, game, rpc, inventory, money, next, on, sdk, sent, skipItems, sleep, USE_EVERY } from './xel_kit.mjs';

const skip = skipItems;
const ready = /XEL scripts can run here\. Onyx answers them\./;
const notYet = /\[onyx\] xel_shops asked for (\S+), which Onyx can't do for XEL scripts yet\./;

test('the shops script of XEL starts on Onyx, and the console says the one thing that is not there yet', { skip }, () => on(['xel_shops'], async s => {
  await s.line(ready);
  await s.line(notYet);
  await sleep(500);
  // One line, in plain words, about the action of the car dealers' job menu. Nothing else is wrong.
  assert.deepEqual(s.lines.filter(l => notYet.test(l)).map(l => l.match(notYet)[1]), ['action.register']);
  assert.deepEqual(s.errors(), []);
  // It keeps running: its kinds of place are there to put on the map.
  await s.join('Ann');
  const [shop] = await sdk(s, 'AddPlace', { type: 'shop', name: 'corner', x: 10, y: 10, z: 5 });
  assert.equal(shop.type, 'shop');
}, inventory));

// A shelf on the map, Ann in front of it.
const shelf = async (s, data, type = 'shop') => {
  await s.line(ready);
  await s.join('Ann');
  const [place] = await sdk(s, 'AddPlace', { type, name: 'corner', x: 10, y: 10, z: 5, data });
  await stands(s, 10);
  return place;
};
// Where a player is: for Onyx, and for the script.
const stands = async (s, x, source = 1) => {
  await s.run(`at ${source} ${x} 10 5`);
  await s.run(`p_xel_shops at ${source} ${x} 10 5`);
};
// What a shop needs, said by the owner in the console.
const allow = s => s.run('onyx allow xel_shops money items', /xel_shops may now change items/);
const has = async (s, name, source = 1) => (await sdk(s, 'CountItem', source, name))[0];
const bank = async (s, source = 1) => (await sdk(s, 'GetMoney', source, 'bank'))[0];
const purse = async s => [await money(s), await bank(s)];
const row = (menu, label) => menu.items.findIndex(i => i.label === label) + 1;
const labels = menu => menu.items.map(i => i.label);
// She presses the key at a place, and its menu comes.
const opens = async (s, place) => (([id, menu]) => ({ id, menu }))(await next(s, game(1, 'use', place.id), 'xel:ui:menu'));
// She picks a row of a menu, and the next menu comes.
const picks = async (s, at, label) => (([id, menu]) => ({ id, menu }))(await next(s, answers('xel_shops', 1, at.id, row(at.menu, label)), 'xel:ui:menu'));
// She picks a thing: the form that asks how many, and how she pays.
const wants = async (s, at, label) => (([id, asks]) => ({ id, asks }))(await next(s, answers('xel_shops', 1, at.id, row(at.menu, label)), 'xel:ui:dialog'));
const notice = ([n]) => [n.text, n.type];
// She answers the form and hears what came of it.
const pays = async (s, form, count, account) => notice(await next(s, answers('xel_shops', 1, form.id, { count, account }), 'xel:ui:notify'));
// The whole of it. The shelf shows its menu again afterwards: `again`.
const buys = async (s, at, label, count, account) => {
  const form = await wants(s, at, label);
  const from = s.lines.length;
  const said = await pays(s, form, count, account);
  const [id, menu] = sent(await s.line(/ SENT xel:ui:menu 1 /, from));
  return { said, form: form.asks, again: { id, menu } };
};
// The script lets a player buy once a second.
const PAUSE = 1100;

test('Ann buys two bottles of water at a shelf, in cash', { skip }, () => on(['xel_shops'], async s => {
  const shop = await shelf(s, { stock: 'general' });
  let at = await opens(s, shop);
  // The shelf is called what it sells, shows what she has, and only things Onyx knows: no cola, no bread.
  assert.deepEqual([at.menu.title, at.menu.subtitle], ['General store', 'Cash $500, bank $2,500']);
  assert.deepEqual(labels(at.menu), ['Water', 'Burger', 'Phone', 'Radio']);
  assert.deepEqual(at.menu.items.map(i => i.right), ['$4', '$12', '$350', '$180']);

  // Nobody allowed the script anything yet: she hears that it didn't work, the console how to allow it.
  let did = await buys(s, at, 'Water', 2, 'cash');
  assert.deepEqual(did.said, ["That didn't work.", 'error']);
  assert.deepEqual([...await purse(s), await has(s, 'water')], [500, 2500, 2]);
  assert.ok(s.lines.some(l => /"xel_shops" wants to .* onyx allow xel_shops/.test(l)), 'how to allow it');

  await allow(s);
  await sleep(PAUSE);
  did = await buys(s, did.again, 'Water', 2, 'cash');
  assert.deepEqual([did.form.title, did.form.text], ['Water', '$4 each']);
  assert.deepEqual(did.form.fields.map(f => [f.name, f.type, f.label]), [['count', 'number', 'How many'], ['account', 'select', 'Pay with']]);
  assert.deepEqual(did.form.fields[1].options, [{ value: 'cash', label: 'Cash ($500)' }, { value: 'bank', label: 'Bank ($2,500)' }]);
  assert.deepEqual(did.said, ['2 x Water for $8.', 'success']);
  assert.deepEqual([...await purse(s), await has(s, 'water')], [492, 2500, 4]);
  // The shelf is still open, and knows what she has left.
  assert.equal(did.again.menu.subtitle, 'Cash $492, bank $2,500');

  // She closes the menu: nothing more happens.
  await s.run(answers('xel_shops', 1, did.again.id, false));
  await sleep(300);
  assert.deepEqual([...await purse(s), await has(s, 'water')], [492, 2500, 4]);
  assert.deepEqual(s.errors(), []);
}, inventory));

test('she pays from the bank', { skip }, () => on(['xel_shops'], async s => {
  const shop = await shelf(s, { stock: 'general' });
  await allow(s);
  const did = await buys(s, await opens(s, shop), 'Burger', 3, 'bank');
  assert.deepEqual(did.said, ['3 x Burger for $36.', 'success']);
  assert.deepEqual([...await purse(s), await has(s, 'burger')], [500, 2464, 4]);
  assert.equal(did.again.menu.subtitle, 'Cash $500, bank $2,464');
  assert.deepEqual(s.errors(), []);
}, inventory));

test('not enough money: nothing is taken, nothing is given', { skip }, () => on(['xel_shops'], async s => {
  const shop = await shelf(s, { stock: 'general' });
  await allow(s);
  await sdk(s, 'RemoveMoney', 1, 'cash', 497);
  // $3 in cash, $4 a bottle. The bank has plenty, and isn't touched: she said cash.
  let did = await buys(s, await opens(s, shop), 'Water', 1, 'cash');
  assert.deepEqual(did.said, ["You can't afford that.", 'error']);
  assert.deepEqual([...await purse(s), await has(s, 'water')], [3, 2500, 2]);
  // The same from an empty bank.
  await sdk(s, 'RemoveMoney', 1, 'bank', 2499);
  await sleep(PAUSE);
  did = await buys(s, did.again, 'Radio', 1, 'bank');
  assert.deepEqual(did.said, ["You can't afford that.", 'error']);
  assert.deepEqual([...await purse(s), await has(s, 'radio')], [3, 1, 0]);
  assert.deepEqual(s.errors(), []);
}, inventory));

test('more than she can carry: nothing is taken, nothing is given', { skip }, () => on(['xel_shops'], async s => {
  const shop = await shelf(s, { stock: 'general' });
  await allow(s);
  // Her pockets hold 30 kg. With 27 kg of scrap in them two more bottles fit, three don't.
  assert.deepEqual(await sdk(s, 'AddItem', 1, 'scrap', 27), [true]);
  // The inventory has one word for "doesn't fit", too heavy or no slot left, so that is what she hears.
  let did = await buys(s, await opens(s, shop), 'Water', 3, 'cash');
  assert.deepEqual(did.said, ['Your pockets are full.', 'error']);
  assert.deepEqual([...await purse(s), await has(s, 'water')], [500, 2500, 2]);
  await sleep(PAUSE);
  did = await buys(s, did.again, 'Water', 2, 'cash');
  assert.deepEqual(did.said, ['2 x Water for $8.', 'success']);
  assert.deepEqual([...await purse(s), await has(s, 'water')], [492, 2500, 4]);
  assert.deepEqual(s.errors(), []);
}, inventory));

test('a gun needs a licence, a knife does not', { skip }, () => on(['xel_shops'], async s => {
  const shop = await shelf(s, { stock: 'guns' });
  await allow(s);
  let at = await opens(s, shop);
  assert.equal(at.menu.title, 'Gun shop');
  const gun = () => at.menu.items[row(at.menu, 'Pistol') - 1];
  assert.deepEqual([gun().disabled, gun().description, gun().right], [true, 'Needs a licence: weapons', '$2,500']);
  assert.equal(at.menu.items[row(at.menu, 'Knife') - 1].disabled, false);
  // Her game says she picked it all the same: the shelf closes, and nothing is asked.
  let from = s.lines.length;
  await s.run(answers('xel_shops', 1, at.id, row(at.menu, 'Pistol')));
  await sleep(400);
  assert.deepEqual(s.lines.slice(from).filter(l => / SENT xel:ui:/.test(l)), []);
  assert.deepEqual([...await purse(s), await has(s, 'pistol')], [500, 2500, 0]);

  // With the licence the row is open. It is taken away while the form is up: no gun.
  await sdk(s, 'Set', 1, 'licences', { weapon: true });
  await sleep(USE_EVERY);
  at = await opens(s, shop);
  assert.deepEqual([gun().disabled, gun().description], [false, undefined]);
  const form = await wants(s, at, 'Pistol');
  await sdk(s, 'Set', 1, 'licences', {});
  assert.deepEqual(await pays(s, form, 1, 'bank'), ['Needs a licence: weapons', 'error']);
  assert.deepEqual([...await purse(s), await has(s, 'pistol')], [500, 2500, 0]);

  // And with it kept: one pistol, from the bank.
  await sdk(s, 'Set', 1, 'licences', { weapon: true });
  await sleep(PAUSE);
  at = await opens(s, shop);
  const did = await buys(s, at, 'Pistol', 1, 'bank');
  assert.deepEqual(did.said, ['1 x Pistol for $2,500.', 'success']);
  assert.deepEqual([...await purse(s), await has(s, 'pistol')], [500, 0, 1]);
  assert.deepEqual(s.errors(), []);
}, inventory));

test('she walks away before she answers: nothing is sold', { skip }, () => on(['xel_shops'], async s => {
  const shop = await shelf(s, { stock: 'general' });
  await allow(s);
  // Between the menu and the form's answer.
  let at = await opens(s, shop);
  const form = await wants(s, at, 'Water');
  await stands(s, 300);
  let from = s.lines.length;
  assert.deepEqual(await pays(s, form, 2, 'cash'), ['You walked away.', 'warning']);
  await sleep(300);
  assert.deepEqual([...await purse(s), await has(s, 'water')], [500, 2500, 2]);
  // The shelf doesn't come up again for somebody who is gone.
  assert.deepEqual(s.lines.slice(from).filter(l => / SENT xel:ui:menu /.test(l)), []);

  // Between the key and the pick.
  await stands(s, 10);
  await sleep(USE_EVERY);
  at = await opens(s, shop);
  await stands(s, 300);
  from = s.lines.length;
  assert.deepEqual(notice(await next(s, answers('xel_shops', 1, at.id, row(at.menu, 'Water')), 'xel:ui:notify')), ['You walked away.', 'warning']);
  await sleep(300);
  assert.deepEqual(s.lines.slice(from).filter(l => / SENT xel:ui:dialog /.test(l)), []);
  // From over there the key does nothing at all.
  from = s.lines.length;
  await sleep(USE_EVERY);
  await s.run(game(1, 'use', shop.id));
  await sleep(400);
  assert.deepEqual(s.lines.slice(from).filter(l => / SENT xel:ui:/.test(l)), []);
  assert.deepEqual([...await purse(s), await has(s, 'water')], [500, 2500, 2]);
  assert.deepEqual(s.errors(), []);
}, inventory));

test('the dealership is open to everybody, and sells no car while there is no garage', { skip }, () => on(['xel_shops'], async s => {
  const cars = await shelf(s, undefined, 'dealership');
  await allow(s);
  assert.equal((await sdk(s, 'GetJob', 1))[0].name, 'unemployed');
  await sdk(s, 'AddMoney', 1, 'bank', 10000);
  // Its kind names the job of the car dealers, and says it is for everybody all the same.
  let at = await opens(s, cars);
  assert.deepEqual([at.menu.title, at.menu.subtitle], ['Dealership', 'Cash $500, bank $12,500']);
  assert.equal(at.menu.items[0].label, 'Coupes & sedans');
  at = await picks(s, at, 'Coupes & sedans');
  assert.deepEqual([at.menu.title, at.menu.items[0].label, at.menu.items[0].right], ['Coupes & sedans', 'Emperor', '$6,500']);
  // How she pays: cash is not enough, and that row says so.
  at = await picks(s, at, 'Emperor');
  assert.deepEqual([at.menu.title, at.menu.subtitle], ['Emperor', '$6,500']);
  assert.deepEqual(at.menu.items.map(i => [i.label, i.right, i.disabled]), [['Pay in cash', '$500', true], ['Pay by bank', '$12,500', false]]);
  const said = notice(await next(s, answers('xel_shops', 1, at.id, row(at.menu, 'Pay by bank')), 'xel:ui:notify'));
  assert.deepEqual(said, ['There is no garage to deliver to yet. Tell the staff.', 'error']);
  await sleep(300);
  assert.deepEqual(await purse(s), [500, 12500]);
  assert.deepEqual(s.errors(), []);
}, inventory));

// What the game of player 1 shows now: the menu or form of Onyx, and an answer to it.
const screen = async (s, from) => JSON.parse((await s.line(/ SENT ask 1 (.*)/, from))[1]);
const answer = async (s, id, value) => { const from = s.lines.length; await s.run(game(1, 'answer', id, value)); return from; };
// The places the game of player 1 has: the newest full list it was sent.
const map = async s => {
  await sleep(300);
  let list = [];
  for (const l of s.lines) {
    const m = l.match(/ SENT places 1 (.*)/);
    if (!m) continue;
    const [part, first] = JSON.parse(m[1]);
    list = [...(first ? [] : list), ...Object.values(part)];
  }
  return list;
};

test('an admin puts a gun shop on the map with /place, and a shopkeeper stands there', { skip }, () => on(['xel_shops'], async s => {
  await s.line(ready);
  await s.join('Ann');
  await s.run('rank 1 admin');
  await sleep(300);
  await stands(s, 10);
  let from = s.lines.length;
  await s.run('cmd 1 place shop');
  let [, id, menu] = await screen(s, from);
  assert.deepEqual([menu.title, menu.items[0].label], ['Shop', 'Put one here']);
  // The form asks what the script wants to know of a shelf: what it sells.
  let form; [, id, form] = await screen(s, await answer(s, id, 1));
  assert.deepEqual(form.fields.map(f => f.name), ['name', 'sign', 'stock', 'radius']);
  assert.deepEqual(form.fields[2].placeholder, 'what it sells: clinic, general, guns, hardware');
  from = await answer(s, id, { name: 'Guns', stock: 'guns', radius: 2 });
  assert.match(JSON.parse((await s.line(/ SENT notify 1 (.*)/, from))[1])[0], /Guns is on the map/);

  // In her game: the sign, what the key does, and the man behind the counter.
  await s.run(game(1, 'hello'));
  const [shop] = await map(s);
  assert.deepEqual([shop.label, shop.prompt, shop.blip, shop.radius], ['Shop', 'See what they sell', 'place', 2]);
  assert.match(shop.ped, /^[0-9a-f]{16}$/);
  assert.equal(s.lines.some(l => /nobody stands at its place/.test(l)), false);
  // And it sells guns.
  assert.equal((await opens(s, shop)).menu.title, 'Gun shop');
  assert.deepEqual(s.errors(), []);
}, inventory));

test('a long list under a field of /place ends at a whole word, with … after it', { skip }, () => on(['xel_shops'], async s => {
  await s.line(ready);
  await s.join('Ann');
  await s.run('rank 1 admin');
  await sleep(300);
  await stands(s, 10);
  const from = s.lines.length;
  await s.run('cmd 1 place dealership');
  const [, id] = await screen(s, from);
  const [, , form] = await screen(s, await answer(s, id, 1));
  const help = form.fields.find(f => f.name === 'category').placeholder;
  assert.match(help, /^to sell only one: \w+(, \w+)* …$/);
  assert.ok([...help].length <= 80, help);
}, inventory));

test('a shelf put down with nothing said sells the general things', { skip }, () => on(['xel_shops'], async s => {
  await s.line(ready);
  await s.join('Ann');
  await s.run('rank 1 admin');
  await sleep(300);
  await stands(s, 10);
  let from = s.lines.length;
  await s.run('cmd 1 place shop');
  let [, id] = await screen(s, from);
  [, id] = await screen(s, await answer(s, id, 1));
  await answer(s, id, { name: 'Corner', sign: 'Ann\'s Corner', radius: 2 });
  await s.run(game(1, 'hello'));
  const [shop] = await map(s);
  assert.equal(shop.label, 'Ann\'s Corner');
  const at = await opens(s, shop);
  assert.deepEqual([at.menu.title, labels(at.menu)[0]], ['Ann\'s Corner', 'Water']);
  assert.deepEqual(s.errors(), []);
}, inventory));

test('with a garage on the map the dealership says an honest "not yet", and takes no money', { skip }, () => on(['xel_shops'], async s => {
  const cars = await shelf(s, undefined, 'dealership');
  await allow(s);
  await s.run('placetype garage {"label":"Garage"}', /RESULT/);
  await sdk(s, 'AddPlace', { type: 'garage', name: 'depot', x: 40, y: 10, z: 5 });
  await sdk(s, 'AddMoney', 1, 'bank', 10000);
  let at = await opens(s, cars);
  at = await picks(s, at, 'Coupes & sedans');
  at = await picks(s, at, 'Emperor');
  const from = s.lines.length;
  const said = notice(await next(s, answers('xel_shops', 1, at.id, row(at.menu, 'Pay by bank')), 'xel:ui:notify'));
  assert.deepEqual(said, ["That didn't work.", 'error']);
  // The owner reads why, once.
  assert.equal((await s.line(notYet, from))[1], 'vehicle.buy');
  await sleep(300);
  assert.deepEqual(await purse(s), [500, 12500]);
  assert.deepEqual(s.errors(), []);
}, inventory));

test('a kind whose person the game does not have: the console says so, and the place is there without one', { skip }, () => on(['xel_shops'], async s => {
  await s.line(ready);
  await s.join('Ann');
  s.asks = 'xel_shops';
  const from = s.lines.length;
  assert.equal((await rpc(s, 'place.type', 'stall', { label: 'Stall', ped: 's_m_x_nobody_00' })).ok, true);
  await s.line(/\[onyx_ui\] xel_shops: nobody stands at its place "stall"\. The game has no person called s_m_x_nobody_00\./, from);
  await sdk(s, 'AddPlace', { type: 'stall', name: 'one', x: 10, y: 10, z: 5 });
  await s.run(game(1, 'hello'));
  const [stall] = await map(s);
  assert.deepEqual([stall.label, stall.ped], ['Stall', undefined]);
  assert.deepEqual(s.errors(), []);
}, inventory));
