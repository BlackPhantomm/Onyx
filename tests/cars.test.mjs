// Owned cars and their keys, on a real FasterMP server.
import assert from 'node:assert/strict';
import { appendFileSync, copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { sleep, withServer } from './harness.mjs';

const here = dirname(fileURLToPath(import.meta.url));

// With the probe of tests/resources/cars_probe.luau, and two numbered cars.
const probe = to => {
  copyFileSync(join(here, 'resources/cars_probe.luau'), join(to, 'onyx_cars/server/probe.luau'));
  const manifest = join(to, 'onyx_cars/resource.toml');
  const text = readFileSync(manifest, 'utf8');
  const changed = text.replace(/"server\/main\.luau"/, '"server/probe.luau", "server/main.luau"');
  assert.notEqual(changed, text);
  writeFileSync(manifest, changed);
  const custom = join(to, 'onyx_cars/sections/custom.luau');
  writeFileSync(custom, `Section("custom", { label = "Custom", enabled = true, cars = {
    { name = "stanier", label = "Midnight Stanier", model = "2e5f37f8732e594f", count = 1, plate = "PHANTOM" },
    { name = "coral", label = "Coral Buffalo", model = "b1aabbe379e6c06b", count = 2 } } })`);
};
const settings = text => to => { probe(to); appendFileSync(join(to, 'onyx_cars/config.luau'), '\n' + text + '\n'); };
const owned = s => s.sql('SELECT * FROM cars ORDER BY id', true, 'onyx_cars');
// Given, and made by a game near it.
const give = async (s, who, name) => {
  const from = s.lines.length;
  await s.step('givecar', who, name);
  await s.line(/world car \d+ made/, from);
};
const saved = () => sleep(900);
// Joined, and FasterMP knows where they stand.
const arrive = async (s, ...names) => { for (const name of names) await s.join(name); await sleep(1200); };

describe('owned cars', { concurrency: 4 }, () => {
  test('a car is given, saved, and there again after a restart', () => withServer({ change: probe }, async s => {
    await arrive(s, 'Ann');
    await give(s, 'Ann', 'mule');
    const [, plate, place] = await s.run('carnow 1', /CAR Ann Tester (ONX \d{4}) out open (\S+) -/);
    await s.step('carwrong', 'Ann');
    await s.step('carshop', 'Ann', 'mule');
    await saved();
    let from = s.lines.length;
    await s.run('restart onyx_cars');
    await s.line(/1 owned cars/, from);
    await s.step('carsthere', 'Ann', plate.slice(0, 3));
    assert.equal((await s.run('carnow 1', /CAR .*/))[0], `CAR Ann Tester ${plate} out locked ${place} shut`);
    // The whole server dies: it is all there still.
    await saved();
    await s.kill();
    await s.start();
    await s.line(/1 owned cars/);
    await s.line(/Onyx \S+ is ready/);
    await sleep(300);
    assert.equal((await s.run('carnow 1', /CAR .*/))[0], `CAR Ann Tester ${plate} out locked ${place} shut`);
    await arrive(s, 'Ann');
    await s.step('carsthere', 'Ann', plate.slice(0, 3));
  }));

  test('keys: given, used, taken back, and kept', () => withServer({ change: probe }, async s => {
    await arrive(s, 'Ann', 'Bob');
    await give(s, 'Ann', 'mule');
    await s.step('carkeys', 'Ann', 'Bob');
    // Bob has one now: he can lock it, but not hand out keys or send a tow truck.
    await s.run('from 2 lock 1', /SENT say 2 \["ok","Mule locked\."\]/);
    await s.run('carnow 1', /out locked \S+ shut/);
    await s.run('from 2 lock', /SENT say 2 \["ok","Mule unlocked\."\]/);
    let from = s.lines.length;
    await s.run('from 2 tow {"id":1}', /DONE/);
    await s.run('from 2 near {"id":1}', /DONE/);
    await s.run('from 2 take {"id":1,"holder":"c2"}', /DONE/);
    assert.equal(s.lines.slice(from).filter(l => /SENT (say|near)/.test(l)).length, 0);
    await saved();
    from = s.lines.length;
    await s.run('restart onyx_cars');
    await s.line(/1 owned cars/, from);
    await s.run('from 2 lock', /SENT say 2 \["ok","Mule locked\."\]/);
    // He sees it in his list, without who else has a key.
    const seen = JSON.parse((await s.run('from 2 open', /SENT open 2 (.*)/))[1])[0].cars[0];
    assert.equal(seen.mine, false);
    assert.equal(seen.owner_name, 'Ann Tester');
    assert.equal(Object.keys(seen.keys).length, 0);
    assert.equal(seen.owner, undefined);
    // She takes it back.
    await s.run('from 1 take {"id":1,"holder":"c2"}', /SENT say 2 \["bad","Ann Tester took back the key to the Mule\."\]/);
    await s.run('from 2 lock', /SENT say 2 \["bad","No car of yours is close enough\."\]/);
    await s.run('from 2 lock 1', /SENT say 2 \["bad","You don't have a key for this car\."\]/);
    // She gives one herself, he gives it back.
    await s.run('from 1 near {"id":1}', /SENT near 1 \[1,\[\{"id":2,"metres":\d,"name":"Bob Tester"\}\]\]/);
    await s.run('from 1 give {"id":1,"to":2}', /SENT say 2 \["ok","Ann Tester gave you a key to the Mule\. \/mycars shows it\."\]/);
    await s.run('from 1 give {"id":1,"to":2}', /SENT say 1 \["bad","Bob Tester has a key already\."\]/);
    await s.run('from 1 give {"id":1,"to":7}', /SENT say 1 \["bad","They aren't close enough\."\]/);
    await s.run('from 2 back {"id":1}', /SENT say 2 \["ok","You gave back the key to the Mule\."\]/);
    await saved();
    assert.equal((await s.sql('SELECT * FROM car_keys', true, 'onyx_cars')).length, 0);
    await sleep(3000);
    await s.run('onyx logs 3', /Bob Tester gave back the key to the Mule/);
  }));

  test('without a key the engine stays off', () => withServer({ change: probe }, async s => {
    await arrive(s, 'Ann', 'Bob');
    await give(s, 'Ann', 'mule');
    let from = s.lines.length;
    await s.run('ride 1 1 driver', /RIDE 1/);
    assert.equal(s.lines.slice(from).filter(l => /SENT (engine|say)/.test(l)).length, 0);
    await s.run('from 1 tow {"id":1}', /SENT say 1 \["bad","Someone is in the car\."\]/);
    await s.run('ride 1', /RIDE 1/);
    from = s.lines.length;
    await s.run('ride 2 1 driver', /RIDE 2/);
    await s.line(/SENT engine 2 \[false\]/, from);
    await s.line(/SENT say 2 \["bad","You don't have a key for this car\. The engine won't start\."\]/, from);
    // To the other seat: let go. Back at the wheel: held again.
    await s.run('ride 2 1 seat', /SENT engine 2 \[true\]/);
    await s.run('ride 2 1 driver', /SENT engine 2 \[false\]/);
    // A key while sitting in it starts it.
    await s.run('from 1 give {"id":1,"to":2}', /SENT engine 2 \[true\]/);
  }));

  test('a wreck goes to the shop and comes back whole', () => withServer({ change: settings('Config.repair_minutes = 0.1 Config.wreck_stays = 1') }, async s => {
    await arrive(s, 'Ann', 'Bob');
    await give(s, 'Ann', 'mule');
    await give(s, 'Ann', 'stanier');
    const place = (await s.run('carnow 1', /open (\S+) -/))[1];
    // Bob isn't near it in any way: not believed.
    await s.run('from 2 wrecked 1', /DONE/);
    await s.run('carnow 1', /CAR Ann Tester ONX \d{4} out/);
    await s.run('ride 1 1 driver', /RIDE/);
    await s.run('from 1 wrecked 1', /SENT say 1 \["warn","Your Mule is wrecked\. It is in repair for 0\.1 minutes\."\]/);
    await s.run('ride 1', /RIDE/);
    await s.run('carnow 1', /wreck locked gone/);
    await s.run('from 1 wrecked 1', /DONE/);
    // The one of one takes an hour.
    await s.run('ride 1 2 driver', /RIDE/);
    await s.run('from 1 wrecked 2', /SENT say 1 \["warn","Your Midnight Stanier is wrecked\. It is in repair for 60 minutes\."\]/);
    await s.run('ride 1', /RIDE/);
    await s.line(/SENT say 1 \["ok","Your Mule is fixed and back where you last parked it\."\]/, 0, 15000);
    assert.equal((await s.run('carnow 1', /out locked (\S+) shut/))[1], place);
    await saved();
    const [, stanier] = await owned(s);
    assert.equal(stanier.state, 'wreck');
    assert.equal(stanier.ready - stanier.since, 3600);
    assert.equal(stanier.plate, 'PHANTOM');
    // The clock goes on while the server is off.
    await s.kill();
    { const { DatabaseSync } = await import('node:sqlite');
      const db = new DatabaseSync(join(s.dir, 'data/db/onyx_cars.db'));
      db.exec('UPDATE cars SET ready = ready - 3600, since = since - 3600 WHERE id = 2'); db.close(); }
    await s.start();
    await s.line(/2 owned cars/);
    await sleep(6000);
    await s.run('carnow 2', /CAR Ann Tester PHANTOM out locked \S+ shut/);
  }));

  test('a tow truck fetches it, also after they left', () => withServer({ change: settings('Config.tow_minutes = 0.02') }, async s => {
    await arrive(s, 'Ann');
    await give(s, 'Ann', 'mule');
    await s.run('from 1 tow {"id":1}', /SENT say 1 \["warn","The tow truck took the Mule\. Ready in 0\.02 minutes\."\]/);
    await s.run('from 1 tow {"id":1}', /SENT say 1 \["bad","It is in the shop already\."\]/);
    await s.run('kick 1');
    await sleep(6500);
    await s.run('carnow 1', /CAR Ann Tester ONX \d{4} out locked \S+ shut/);
  }));

  test('numbered cars: never more than there are, and never gone', () => withServer({ change: probe }, async s => {
    await arrive(s, 'Ann', 'Bob');
    await give(s, 'Ann', 'stanier');
    await assert.rejects(s.step('nogive', 'Bob', 'stanier'), /none_left/);
    await s.step('givecar', 'Ann', 'coral');
    await s.step('givecar', 'Bob', 'coral');
    await assert.rejects(s.step('nogive', 'Bob', 'coral'), /none_left/);
    await s.step('takecar', 'Ann', 'stanier');
    await s.run('carnow 1', /CAR nobody PHANTOM out open gone/);
    await saved();
    const from = s.lines.length;
    await s.run('restart onyx_cars');
    await s.line(/3 owned cars/, from);
    await give(s, 'Bob', 'stanier');
    await s.run('carnow 1', /CAR Bob Tester PHANTOM out open/);   // the same one
    await saved();
    const all = await owned(s);
    assert.deepEqual(all.map(c => [c.id, c.name, c.number, c.owner_name]), [[1, 'stanier', 1, 'Bob Tester'], [2, 'coral', 1, 'Ann Tester'], [3, 'coral', 2, 'Bob Tester']]);
    // A normal car nobody owns stays in the database too.
    await give(s, 'Ann', 'mule');
    await s.step('takecar', 'Ann', 'mule');
    await s.run('carnow 4', /CAR none/);
    await saved();
    assert.equal((await owned(s))[3].owner, '');
  }));

  test('brought and sent home by a script', () => withServer({ change: probe }, async s => {
    await arrive(s, 'Ann');
    await give(s, 'Ann', 'mule');
    await s.step('bringcar', 'Ann', 'mule');
  }));

  test('what a game sends is checked', () => withServer({ change: probe }, async s => {
    await arrive(s, 'Ann');
    await give(s, 'Ann', 'mule');
    // Junk of every kind from Bob, who owns nothing.
    const junk = [['act', ['take', { id: 1, holder: 'c1' }]], ['act', ['tow', { id: 1 }]], ['act', ['give', { id: '1', to: {} }]], ['act', [5, 5]], ['act', ['__index', 'x']],
      ['lock', ['x']], ['lock', [1]], ['wrecked', [1]], ['wrecked', [{}]], ['open', [{}]], ['chat', []], ['hello', []]];
    for (const [i, [name, args]] of junk.entries()) s.connect('Bob' + 'abcdefghijklmnop'[i], ['--event', 'onyx_cars:' + name, '--args', JSON.stringify(args), '--event-every', '1']);
    await s.line(/SENT setup \d+ \[\{"command":"mycars","distance":10,"key":"F6","lock":"U","park":"E"\}\]/);
    await s.line(/SENT say \d+ \["bad","You don't have a key for this car\."\]/);
    await sleep(3000);
    await s.run('carnow 1', /CAR Ann Tester ONX \d{4} out open/);
  }));

  test('only scripts with the right', () => withServer({ change: to => {
    const file = join(to, 'onyx/config/access.luau');
    writeFileSync(file, readFileSync(file, 'utf8').replace(/(onyx_test = \{[^}]*), cars = true/, '$1'));
  } }, async s => {
    await arrive(s, 'Ann');
    await s.step('nocars', 'Ann');
  }));

  test('with XEL they are off', () => withServer({ change: probe, extra: [[join(here, 'resources/fake_xel'), 'xel_core']] }, async s => {
    await arrive(s, 'Ann');
    await s.step('xelcars', 'Ann');
    await s.run('from 1 open', /SENT say 1 \["bad","Owned cars are off while XEL is on this server\."\]/);
  }));

  test('the list by chat', () => withServer({ change: probe }, async s => {
    await arrive(s, 'Ann');
    await give(s, 'Ann', 'mule');
    await s.run('from 1 chat', /DONE/);
  }));
});
