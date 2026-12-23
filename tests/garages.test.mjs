// Garages, the tow truck and the impound lot, on a real FasterMP server.
import assert from 'node:assert/strict';
import { appendFileSync, copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { sleep, withServer } from './harness.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const change = to => {
  copyFileSync(join(here, 'resources/cars_probe.luau'), join(to, 'onyx_cars/server/probe.luau'));
  const manifest = join(to, 'onyx_cars/resource.toml');
  writeFileSync(manifest, readFileSync(manifest, 'utf8')
    .replace('"server/main.luau"', '"server/probe.luau", "server/main.luau"'));
};
const cheap = text => to => { change(to); appendFileSync(join(to, 'onyx_cars/config.luau'), '\n' + text + '\n'); };
const cars = s => s.sql('SELECT * FROM cars ORDER BY id', true, 'onyx_cars');
const garages = s => s.sql('SELECT * FROM garages ORDER BY id', true, 'onyx_cars');
const saved = () => sleep(900);
const arrive = async (s, ...names) => { for (const name of names) await s.join(name); await sleep(1200);
  for (const i of names.keys()) await s.run(`hello ${i + 1}`, /HELLO/);
};
const give = async (s, who, name) => {
  const from = s.lines.length;
  await s.step('givecar', who, name);
  await s.line(/world car \d+ made/, from);
};
// Harbor Garage 30 m east of where bots arrive, North Garage 90 m north of it, the lot west.
const world = async (s, { lot = true, north = true } = {}) => {
  const [, x, y, z] = (await s.run('pos 1', /POS (\S+) (\S+) (\S+)/)).map(Number);
  const at = { car: [x, y, z], harbor: [x + 30, y, z, 0], north: [x + 30, y + 90, z, 0], lot: [x - 40, y, z, 90] };
  const stand = (who, place, dx = 0, dy = 0) =>
    s.run(`stand ${who} ${at[place][0] + dx} ${at[place][1] + dy} ${z} ${at[place][3] ?? 0}`, /STANDS/);
  await stand(1, 'harbor');
  await s.run('staff 1 make Harbor Garage', /STAFF \{.*"name":"Harbor Garage"/);
  if (north) { await stand(1, 'north'); await s.run('staff 1 make North Garage', /STAFF \{/); }
  if (lot) { await stand(1, 'lot'); await s.run('staff 1 lot', /STAFF \{.*"kind":"impound"/); }
  await s.run('stand 1', /STANDS/);
  return { at, stand };
};
const state = async (s, id = 1) => (await s.run(`carnow ${id}`, /CAR .*/))[0];
const cash = async (s, account = 'cash') => (await s.run(`purse 1 ${account}`, /PURSE (\d+)/))[1] * 1;
// Pulled out at Harbor Garage, sat in at the wheel.
const out = async (s, who = 1, id = 1) => {
  const from = s.lines.length;
  await s.run(`from ${who} out {"id":${id}}`, /SENT say \d \["ok","Your .* is outside\."\]/);
  await s.line(/world car \d+ made/, from);
};

describe('garages', { concurrency: 4 }, () => {
  test('staff make, name and remove them, and they are there after a restart', () => withServer({ change }, async s => {
    await arrive(s, 'Ann');
    const { stand } = await world(s);
    await stand(1, 'harbor', 10);
    await s.run('staff 1 make Too Near', /STAFF nil too_near/);
    await s.run('staff 1 lot', /STAFF nil too_near/);
    await s.run('staff 1 spot 1', /STAFF \{.*"spots":2/);
    await s.run('staff 1 spot 1', /STAFF nil spot_there/);
    await s.run('staff 1 spot 2', /STAFF nil spot_there|STAFF nil too_far/);
    await stand(1, 'car', 0, -90);
    await s.run('staff 1 make  north  GARAGE ', /STAFF nil name_taken/);
    await s.run('staff 1 make ' + 'x'.repeat(33), /STAFF nil bad_name/);
    await s.run('staff 1 spot 1', /STAFF nil too_far|STAFF \{/);
    await s.run('staff 1 rename 2 Upper Garage', /STAFF \{.*"name":"Upper Garage"/);
    const before = (await s.run('garages', /GARAGES .*/))[0];
    assert.match(before, /1 Harbor Garage \d\/0 manned, 2 Upper Garage 1\/0 manned, 3 Impound lot 1\/0 manned/);
    await sleep(300);
    assert.equal((await garages(s)).length, 3);
    let from = s.lines.length;
    await s.run('restart onyx_cars');
    await s.line(/0 owned cars/, from);
    assert.equal((await s.run('garages', /GARAGES .*/))[0], before);
    // Removed, and its number isn't used again for another.
    await s.run('staff 1 remove 2', /STAFF 0 Harbor Garage/);
    await sleep(300);
    assert.deepEqual((await garages(s)).map(g => g.id), [1, 3]);
  }));

  test('a car goes in and comes out, for the owner and whoever has a key', () => withServer({ change }, async s => {
    await arrive(s, 'Ann', 'Bob');
    const { at, stand } = await world(s, { lot: false });
    await give(s, 'Ann', 'mule');
    await s.run('from 1 park {}', /SENT say 1 \["bad","Sit at the wheel/);
    await s.run('ride 1 1 driver', /RIDE/);
    await s.run('from 1 park {}', /SENT say 1 \["bad","Drive onto a garage spot first\."\]/);
    await s.run('ride 1', /RIDE/);
    // A garage right where the car stands.
    const [, x, y] = await s.run('carnow 1', /CAR .* (-?\d+),(-?\d+) /);
    await s.run(`stand 1 ${x} ${y} ${at.car[2]} 0`, /STANDS/);
    await s.run('staff 1 remove 1', /STAFF 0/);
    await s.run('staff 1 make Dock', /STAFF \{/);
    // Not with somebody next to them, and not without a key.
    await s.run('ride 1 1 driver', /RIDE/);
    await s.run('ride 2 1 seat', /RIDE/);
    await s.run('from 1 park {}', /SENT say 1 \["bad","Someone else is still in the car\."\]/);
    await s.run('ride 1', /RIDE/);
    await s.run('ride 2 1 driver', /RIDE/);
    await s.run('from 2 park {}', /SENT say 2 \["bad","You don't have a key for this car\."\]/);
    await s.run('ride 2', /RIDE/);
    // A game that doesn't let go of them keeps the car.
    await s.run('ride 1 1 driver stuck', /RIDE/);
    await s.run('from 1 park {}', /SENT say 1 \["bad","Get out of the car first\."\]/);
    assert.match(await state(s), / out open /);
    await s.run('ride 1 1 driver', /RIDE/);
    await s.run('from 1 park {}', /SENT say 1 \["ok","Mule put away in Dock\."\]/);
    assert.match(await state(s), / garage locked gone/);
    await saved();
    assert.equal((await cars(s))[0].state, 'garage');
    // Its page, with the car in it. Not from far away.
    const id = JSON.parse((await cars(s))[0].place).garage;
    const opened = JSON.parse((await s.run(`talk 1 ${id}`, /SENT open 1 (.*)/))[1])[0];
    assert.equal(opened.view, 'garage');
    assert.deepEqual([opened.garage.name, opened.cars[0].state, opened.cars[0].garage_name], ['Dock', 'garage', 'Dock']);
    await stand(1, 'north');
    let from = s.lines.length;
    await s.run(`talk 1 ${id}`, /TALKED/);
    assert.equal(s.lines.slice(from).filter(l => /SENT open/.test(l)).length, 0);
    await s.run('from 1 out {"id":1}', /SENT say 1 \["bad","Go to where the car is first\."\]/);
    // Bob has no key, then he has one.
    await s.run(`stand 2 ${x} ${y} ${at.car[2]} 0`, /STANDS/);
    from = s.lines.length;
    await s.run('from 2 out {"id":1}', /DONE/);
    assert.match(await state(s), / garage /);
    await s.run(`stand 1 ${x} ${y} ${at.car[2]} 0`, /STANDS/);
    await s.run('from 1 give {"id":1,"to":2}', /SENT say 2 /);
    await out(s, 2);
    assert.match(await state(s), / out open \S+ -/);
    // The spot is taken now.
    await give(s, 'Ann', 'benson');
    from = s.lines.length;
    await s.run('from 1 out {"id":1}', /SENT say 1 \["bad","It isn't in there\."\]/);
  }));

  test('left outside it is warned, towed, and paid for', () => withServer({ change }, async s => {
    await arrive(s, 'Ann', 'Bob');
    const { stand } = await world(s);
    await give(s, 'Ann', 'mule');
    await s.run('onyx money 1 set cash 100');
    await s.run('onyx money 1 set bank 1000');
    await s.run('clock 0', /TICKED/);
    // Sitting in it starts the clock again.
    await s.run('clock 400', /TICKED/);
    await s.run('ride 2 1 seat', /RIDE/);
    await s.run('ride 2', /RIDE/);
    await s.run('clock 1', /TICKED/);
    await s.run('clock 481', /SENT say 1 \["warn","Your Mule gets towed in 2 minutes\. Drive it or put it in a garage\."\]/);
    let from = s.lines.length;
    await s.run('clock 5', /TICKED/);
    assert.equal(s.lines.slice(from).filter(l => /SENT say/.test(l)).length, 0);
    await s.run('clock 120', /SENT say 1 \["warn","The tow truck is here for your Mule\. 30 seconds left\."\]/);
    // Somebody with a key drives it off; without one it goes all the same.
    await s.run('ride 1 1 driver', /RIDE/);
    from = s.lines.length;
    await s.run('clock 40', /TICKED/);
    assert.match(await state(s), / out /);
    await s.run('ride 1', /RIDE/);
    await s.run('clock 1', /TICKED/);
    await s.run('clock 601', /The tow truck is here/);
    await s.run('ride 2 1 driver', /RIDE/);
    from = s.lines.length;
    await s.run('clock 31', /SENT say 1 \["bad","Your Mule was towed\. Get it back at the impound lot for \$250\."\]/);
    assert.ok(s.lines.slice(from).some(l => /SENT leave 2/.test(l)));
    assert.match(await state(s), / impound locked gone/);
    // Only there, only the owner, and only with the money.
    await s.run('from 1 pay {"id":1,"account":"bank"}', /SENT say 1 \["bad","Go to where the car is first\."\]/);
    await stand(1, 'lot');
    await s.run('from 1 pay {"id":1,"account":"cash"}', /SENT say 1 \["bad","You don't have enough money there\."\]/);
    await s.run('from 1 pay {"id":1,"account":"xel"}', /SENT say 1 \["bad","Pay with cash or from the bank\."\]/);
    assert.deepEqual([await cash(s), await cash(s, 'bank')], [100, 1000]);
    await s.run('from 1 out {"id":1}', /SENT say 1 \["bad","It isn't in there\."\]/);
    from = s.lines.length;
    await s.run('from 1 pay {"id":1,"account":"bank"}', /SENT say 1 \["ok","You paid \$250\. Your Mule is outside\."\]/);
    await s.line(/world car \d+ made/, from);
    // The second click of a double click: not paid twice, and no error on top of the good news.
    from = s.lines.length;
    await s.run('from 1 pay {"id":1,"account":"bank"}', /DONE/);
    await s.run('from 1 out {"id":1}', /DONE/);
    assert.deepEqual(s.lines.slice(from).filter(l => /SENT say/.test(l)), []);
    assert.deepEqual([await cash(s), await cash(s, 'bank')], [100, 750]);
    assert.match(await state(s), / out open /);
  }));

  test('the money comes back when the car cannot', () => withServer({ change }, async s => {
    await arrive(s, 'Ann');
    const { stand } = await world(s);
    await give(s, 'Ann', 'mule');
    await s.run('onyx money 1 set cash 300');
    await s.run('from 1 tow {"id":1}', /was towed/);
    await stand(1, 'lot');
    await s.run('break_world', /BROKEN/);
    await s.run('from 1 pay {"id":1,"account":"cash"}', /SENT say 1 \["bad","There is no room for it right now/);
    assert.equal(await cash(s), 300);
    assert.match(await state(s), / impound locked gone/);
    await saved();
    assert.equal((await cars(s))[0].state, 'impound');
    // The owner of the server is told why, once. That line is meant to be there.
    assert.equal(s.errors().length, 1);
    s.lines = s.lines.filter(l => !/couldn't put the Mule/.test(l));
  }));

  test('a restart brings cars left out to their garage, free', () => withServer({ change }, async s => {
    await arrive(s, 'Ann');
    await world(s);
    await give(s, 'Ann', 'mule');
    await saved();
    let from = s.lines.length;
    await s.run('restart onyx_cars');
    await s.line(/1 owned cars/, from);
    assert.match(await state(s), / garage locked gone/);
    await s.run('garages', /Harbor Garage 1\/1/);
    // They hear it once their game is there, and only once.
    from = s.lines.length;
    await s.run('hello 1', /SENT say 1 \["ok","The server restarted\. Your Mule is back in Harbor Garage\."\]/);
    from = s.lines.length;
    await s.run('hello 1', /HELLO/);
    assert.equal(s.lines.slice(from).filter(l => /SENT say/.test(l)).length, 0);
    // Without its garage it goes to the other one. The last one stays while cars are in it.
    await s.run('staff 1 remove 1', /STAFF 1 North Garage/);
    await s.run('staff 1 remove 2', /STAFF nil last_garage/);
    await s.run('garages', /2 North Garage 1\/1/);
  }));

  test('a game that says hello before the cars are read hears it all the same', () => withServer({ change: cheap('Config.early_hello = true') }, async s => {
    await arrive(s, 'Ann');
    await world(s);
    await give(s, 'Ann', 'mule');
    await saved();
    const from = s.lines.length;
    await s.run('restart onyx_cars');
    await s.line(/SENT garages 1 \[\[\{.*Harbor Garage/, from);
    await s.line(/SENT say 1 \["ok","The server restarted\. Your Mule is back in Harbor Garage\."\]/, from);
  }));

  test('nothing is towed before there is a garage and a lot', () => withServer({ change }, async s => {
    await arrive(s, 'Ann');
    await world(s, { lot: false });
    await give(s, 'Ann', 'mule');
    await s.run('clock 0', /TICKED/);
    await s.run('clock 700', /TICKED/);
    await s.run('clock 700', /TICKED/);
    assert.match(await state(s), / out /);
    await s.run('from 1 tow {"id":1}', /DONE/);
    assert.match(await state(s), / tow /);
  }));

  test('a repaired wreck goes to its garage, and a free lot takes no money', () => withServer({ change: cheap('Config.impound_price = 0') }, async s => {
    await arrive(s, 'Ann');
    const { stand } = await world(s);
    await give(s, 'Ann', 'mule');
    await s.run('from 1 wrecked 1', /DONE/);
    if (/ out /.test(await state(s))) await s.run('ride 1 1 driver', /RIDE/);
    await s.run('mend 1', /SENT say 1 \["ok","Your Mule is fixed\. It's in Harbor Garage\."\]/);
    await stand(1, 'harbor');
    await out(s);
    await s.run('from 1 tow {"id":1}', /was towed/);
    await stand(1, 'lot');
    const before = await cash(s);
    await s.run('from 1 pay {"id":1,"account":"cash"}', /You paid \$0/);
    assert.equal(await cash(s), before);
  }));
});
