// The game's own stores and ATMs. The bots have no game, so the tests say what one would.
// The tests with items need INVENTORY=<the phantominventory folder>.
import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { sleep, withServer } from './harness.mjs';

const { INVENTORY } = process.env;
const skip = INVENTORY ? false : 'no INVENTORY, see the top of this file';
const fake = join(dirname(fileURLToPath(import.meta.url)), 'resources/fake_xel');
const WATER = '1a2b3c4d', GONE = 'aaaaaaaa';

// `game <event> <source> <json list>` is what a player's game says. All that goes out is printed.
const tools = (config = '', settle = 0) => to => {
  appendFileSync(join(to, 'onyx_stores/config.luau'), `
Config.items = { ["${WATER.toUpperCase()}"] = { item = "water", price = 5 }, ["${GONE}"] = { item = "no_such_thing", price = 5 } }
${config}\n`);
  appendFileSync(join(to, 'onyx_stores/server.luau'), `
SETTLE, WAIT, QUIET = ${settle}, 2, 500
local does = { game = onGame, bought = onBought, hello = onHello }
register_command("game", function(_, args)
    does[args[1]](tonumber(args[2]), table.unpack(json.decode(args[3] and table.concat(args, " ", 3) or "[]")))
    local p = Onyx.GetPlayer(tonumber(args[2]))
    local m = p and p:GetMoney()
    print("NOW " .. (m and m.cash .. " " .. m.bank or "nothing"))
end)
register_command("give", function(_, args)
    print("GAVE " .. json.encode({ Onyx.GetPlayer(tonumber(args[1])):ChangeMoney(json.decode(args[2])) }))
end)
register_command("has", function(_, args)
    print("HAS " .. tostring(Onyx.GetPlayer(tonumber(args[1])):CountItem(args[2])))
end)
local send = net.emit
net.emit = function(to, name, ...) print("SENT " .. to .. " " .. name .. " " .. json.encode({ ... })) return send(to, name, ...) end
`);
};
const game = async (s, event, values, want) => {
  const from = s.lines.length;
  const m = await s.run(`game ${event} 1 ${JSON.stringify(values)}`, /^.*NOW (.*)$/);
  if (want !== undefined) assert.equal(m[1].trim(), want, `${event} ${JSON.stringify(values)}`);
  return s.lines.slice(from);
};
const sent = lines => lines.map(l => l.match(/SENT 1 wallet:accounts \[(.*)\]/)?.[1]).filter(Boolean).map(j => JSON.parse(j)).map(a => `${a.cash} ${a.bank}`);
const has = async (s, n) => assert.equal((await s.run('has 1 water', /HAS (\S+)/))[1], String(n));

describe('stores', { concurrency: 4 }, () => {
test('what the game takes is booked, and a lie makes no money', () => withServer({ change: tools() }, async s => {
  await s.join('Ann');
  await s.line(/SENT 1 wallet:accounts .*500/);
  assert.deepEqual(sent(await game(s, 'hello', [], '500 2500')), ['500 2500']);
  assert.deepEqual(sent(await game(s, 'game', [-50, 0, 'Game'], '450 2500')), ['450 2500']);
  await game(s, 'game', [-20, -30, 'Fuel'], '430 2470');
  await game(s, 'game', [-100, 100, 'ATM'], '330 2570');
  await game(s, 'game', [70, -70, 'ATM'], '400 2500');
  await game(s, 'game', [-500, 0, 'Game'], '0 2400');       // the rest from the other side
  await game(s, 'game', [100, -2400, 'Game'], '100 0');
  await game(s, 'game', [0, -40, 'Game'], '60 0');
  // Refused: the game gets back what they have.
  for (const lie of [[-61, 0, 'Game'], [-100, 100, 'ATM'], [50, -50, 'ATM'], [1, 0, 'Game'], [0, 1e6], [500, -1], [-1.5, 0],
    ['5', 0], [null, 5], [], [1e300, 0], [{}, []], [-1e9, 1e9], [0, 0]]) {
    assert.deepEqual(sent(await game(s, 'game', lie, '60 0')), ['60 0'], JSON.stringify(lie));
  }
  await sleep(3500);   // until it is saved
  await s.run('onyx logs 40', /\[stores\] Ann.*Refused: cash 1, bank 0/);
}));

test('the cash that shows, other scripts, and a real event from a game', () => withServer({ change: tools() }, async s => {
  await s.join('Ann');
  let from = s.lines.length;
  await s.run('give 1 {"cash":49500}', /GAVE/);
  await s.line(/SENT 1 wallet:accounts .*20000/, from);
  assert.deepEqual(sent(await game(s, 'game', [-5, 0, 'Game'], '49995 2500')), ['20000 2500']);
  from = s.lines.length;
  s.connect('Bob', ['--event', 'wallet:game', '--args', '[-7,0,"Game"]', '--event-every', '2']);
  await s.line(/LOADED Bob/, from);
  await s.line(/SENT 2 wallet:accounts .*493/, from, 8000);
}));

test('nobody picked yet, another character and a late report', () => withServer({ change: tools('', 2) }, async s => {
  const c = async (line, want) => assert.equal((await s.run(`c ${line}`, new RegExp(`C ${line.split(' ')[0]}: (.*)`)))[1], want);
  await c('auto x off', 'ok');
  s.connect('Ann');
  await s.line(/CHOOSING Ann/);
  await s.line(/SENT 1 wallet:accounts \[\{"(cash|bank)":0,"(cash|bank)":0\}\]/);
  assert.deepEqual(sent(await game(s, 'game', [-5, 0], 'nothing')), ['0 0']);
  assert.ok((await game(s, 'bought', [WATER, 1], 'nothing')).some(l => /onyx_stores:back/.test(l)));
  await s.run('c make Ann Marcus Vale 1990-01-31', /C make: /);
  await s.run('c make Ann Lena Vale 1990-01-31', /C make: /);
  for (const [first, now, later] of [['Marcus', '500 2500', '495 2500'], ['Lena', '500 2500', '495 2500'], ['Marcus', '495 2500', '490 2500']]) {
    const from = s.lines.length;
    await c(`pick Ann ${first}`, 'true');
    await s.line(/LOADED Ann/, from);
    await s.line(new RegExp(`SENT 1 wallet:accounts .*${now.split(' ')[0]}`), from);
    await game(s, 'game', [-5, 0, 'Game'], now);            // of the one before
    await sleep(2200);
    await game(s, 'game', [-5, 0, 'Game'], later);
    const left = s.lines.length;
    await c('leave Ann', 'true');
    await s.line(/SENT 1 wallet:accounts \[\{"(cash|bank)":0,"(cash|bank)":0\}\]/, left);
  }
}));

test('payouts: only when they are on, and within the limits', () => withServer({ change: tools('Config.earn = { on = true, once = 100, hour = 250 }') }, async s => {
  await s.join('Ann');
  await game(s, 'game', [100, 0, 'Game'], '600 2500');
  await game(s, 'game', [101, 0, 'Game'], '600 2500');
  await game(s, 'game', [150, -50, 'Game'], '750 2450');
  await game(s, 'game', [51, 0, 'Game'], '750 2450');
  await game(s, 'game', [0, 50, 'Game'], '750 2500');
  await game(s, 'game', [1, 0, 'Game'], '750 2500');
}));

test('without an inventory nothing leaves the bag of the game', () => withServer({ change: tools() }, async s => {
  await s.join('Ann');
  await game(s, 'game', [-5, 0, 'Game'], '495 2500');
  assert.ok((await game(s, 'bought', [WATER, 1], '495 2500')).some(l => l.includes(`onyx_stores:back ["${WATER}",1]`)));
}));

test('things from the list: paid for once, or not at all', { skip }, () => withServer({ change: tools(), extra: [[INVENTORY, 'phantominventory']] }, async s => {
  await s.join('Ann');
  await s.line(/SENT -1 onyx_stores:list .*1a2b3c4d/);
  assert.ok(!s.lines.some(l => /onyx_stores:list .*aaaaaaaa/.test(l)), 'an item that is not there');
  const back = n => new RegExp(`SENT 1 onyx_stores:back \\["${WATER}",${n}\\]`);
  await sleep(500);
  const begin = Number((await s.run('has 1 water', /HAS (\S+)/))[1]);
  const water = n => has(s, begin + n);

  await game(s, 'game', [-10, 0, 'Game'], '490 2500');
  await game(s, 'bought', [WATER, 2], '490 2500'); await water(2);
  // The same money doesn't pay twice.
  let from = s.lines.length;
  await game(s, 'bought', [WATER, 1], '490 2500'); await water(2);
  await s.line(back(1), from); await water(2);
  // The thing first, then the money, from both sides.
  await game(s, 'bought', [WATER.toUpperCase(), 3]); await water(2);
  await game(s, 'game', [-7, -8, 'Game'], '483 2492'); await water(5);
  // Too little: back to the game, and the money stays paid.
  from = s.lines.length;
  await game(s, 'game', [-4, 0, 'Game'], '479 2492');
  await game(s, 'bought', [WATER, 1]);
  await s.line(back(1), from); await water(5);
  // An ATM pays for nothing. $4 are still open from before, and are not enough.
  from = s.lines.length;
  await game(s, 'game', [-50, 50, 'ATM'], '429 2542');
  await game(s, 'bought', [WATER, 1]);
  await s.line(back(1), from); await water(5);
  // Rubbish.
  for (const bad of [[GONE, 1], ['12345678', 1], ['x', 1], [5, 1], [WATER, 0], [WATER, -1], [WATER, 1.5], [WATER, '1'], [WATER, 21], [], [{}, {}]]) await game(s, 'bought', bad, '429 2542');
  await water(5);
}));

test('no room: the money comes back to where it was', { skip }, () => withServer({ change: tools('Config.most = 100000'), extra: [[INVENTORY, 'phantominventory']] }, async s => {
  await s.join('Ann');
  await s.line(/SENT -1 onyx_stores:list .*1a2b3c4d/);
  await sleep(500);
  const begin = Number((await s.run('has 1 water', /HAS (\S+)/))[1]);
  await s.run('give 1 {"bank":100000}', /GAVE/);
  await game(s, 'game', [-100, -99900, 'Game'], '400 2600');
  const lines = await game(s, 'bought', [WATER, 20000], '500 102500');
  assert.ok(lines.length);
  await game(s, 'bought', [WATER, 1], '500 102500');
  await has(s, begin);
  await sleep(3500);
  await s.run('onyx logs 20', /\[stores\].*20000 water for \$100000 not handed over: .*Money back: yes/);
}));

test('with XEL it stays out of the way', () => withServer({ change: tools(), extra: [[fake, 'xel_core']] }, async s => {
  await s.line(/XEL is here/);
  await s.join('Ann');
  await s.step('xelkeeps', 'Ann');
  const from = s.lines.length;
  for (const say of [['hello', []], ['game', [-5, 0, 'Game']]]) await game(s, ...say);
  await sleep(300);
  assert.ok(!s.lines.slice(from).some(l => /SENT 1 wallet:/.test(l)));
}));

test('it says so when the wallet script is missing', () => withServer({ change: tools() }, async s => {
  const from = s.lines.length;
  s.connect('Ann', ['--event', 'onyx_stores:hello', '--args', '[]']);
  await s.line(/hears nothing from FasterMP's own script/, from, 8000);
}));

test('/bought is for staff', () => withServer({ change: tools() }, async s => {
  await s.run('bought', /This one is for the game/);
  await s.join('Ann');
}));

for (const [what, line] of Object.entries({
  "isn't a code": 'Config.items = { water = { item = "water", price = 5 } }',
  'whole number': 'Config.items = { ["1a2b3c4d"] = { item = "water", price = 0 } }',
})) test(`a mistake in the settings is said: ${what}`, async () => {
  await assert.rejects(withServer({ change: to => appendFileSync(join(to, 'onyx_stores/config.luau'), `\n${line}\n`) }, () => sleep(500)), new RegExp(what));
});
});
