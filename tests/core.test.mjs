// The servers are separate, so the tests run side by side.
import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { Server, root, sleep } from './harness.mjs';

async function withServer(options, fn) {
  const s = new Server(options);
  try {
    await s.start();
    await s.line(/Onyx \S+ is ready/);
    await fn(s);
    assert.deepEqual(s.errors(), []);
  } finally {
    await s.remove();
  }
}

describe('onyx', { concurrency: 4 }, () => {
test('data: kept, sent to the right games, refused when wrong', () => withServer({}, async s => {
  const ann = await s.join('Ann');
  assert.equal(ann.isJoin, 'true');
  await s.step('data', 'Ann');
  await s.step('sync', 'Ann');
  await s.step('refusals', 'Ann');
  const from = s.lines.length;
  await s.step('events', 'Ann');
  const later = await s.line(/(PASS|FAIL) events later.*/, from);
  assert.equal(later[1], 'PASS', later[0]);
  await s.run('fivem', /PASS fivem/);
}));

test('a restart of Onyx, of the server, and a kill', () => withServer({}, async s => {
  const ann = await s.join('Ann');
  const bob = await s.join('Bob');
  assert.notEqual(ann.id, bob.id);
  await s.step('data', 'Ann');
  await s.step('global');

  // At once, before the save was due.
  let from = s.lines.length;
  await s.run('restart onyx');
  const again = await s.line(/LOADED Ann id=(\S+) join=(\S+)/, from);
  assert.equal(again[1], ann.id);
  assert.equal(again[2], 'false');
  await s.step('kept', 'Ann');
  await s.step('globalkept');

  // Killed after the save was due: nothing is lost.
  await s.step('quick', 'Bob', 'before');
  await sleep(4000);
  assert.deepEqual(s.errors(), []);
  await s.kill();
  await s.start();
  const back = await s.join('Ann');
  assert.equal(back.id, ann.id);
  assert.equal(back.visits, '5');
  await s.step('kept', 'Ann');
  await s.step('globalkept');
  await s.join('Bob');
  await s.step('quickis', 'Bob', 'before');
}));

test('a dropped connection keeps everything, also what is not saved', () => withServer({}, async s => {
  const ann = await s.join('Ann');
  await s.step('data', 'Ann');
  const from = s.lines.length;
  s.bots[0].kill('SIGKILL');
  s.connect('Ann');
  const back = await s.line(/RETURNED Ann id=(\S+)/, from);
  assert.equal(back[1], ann.id);
  await s.step('dropped', 'Ann');
  await sleep(500);
  assert.ok(!s.lines.slice(from).some(l => /\] (LEFT|LOADED) Ann/.test(l)));
}));

test('leaving and coming back before it was saved keeps the newest', () => withServer({
  change: to => appendFileSync(join(to, 'onyx/config/settings.luau'), '\nConfig.save_seconds = 60\n'),
}, async s => {
  const ann = await s.join('Ann');
  await s.step('quick', 'Ann', 'newest');
  const from = s.lines.length;
  await s.step('kick', 'Ann');
  await s.line(/LEFT Ann/, from);
  assert.equal((await s.sql('SELECT data FROM players'))[0].data, '{}', 'not on the disk yet');
  const back = await s.join('Ann');
  assert.equal(back.id, ann.id);
  assert.equal(back.isJoin, 'true');
  await s.step('quickis', 'Ann', 'newest');
  // A normal stop saves it.
  await s.run('stop onyx', /onyx stopped/);
  await sleep(500);
  const [row] = await s.sql('SELECT data FROM players');
  assert.equal(JSON.parse(row.data).quick.v, 'newest');
}));

test('damaged data is never taken for a new player', async () => {
  const s = new Server();
  try {
    await s.start();
    await s.line(/Onyx \S+ is ready/);
    await s.join('Ann');
    await s.kill();
    await s.sql("UPDATE players SET data = '{broken'", false);
    await s.start();
    await s.line(/Onyx \S+ is ready/);
    s.connect('Ann');
    await s.line(/COULDN'T LOAD Ann/);
    await s.run('onyx player 1', /Still loading/);
    await s.run('stop onyx', /onyx stopped/);
    await sleep(300);
    assert.equal((await s.sql('SELECT data FROM players'))[0].data, '{broken');
  } finally {
    await s.remove();
  }
});

test('staff ranks come from the permissions of the server', () => withServer({}, async s => {
  await s.join('Ann');
  await s.step('staff', 'Ann', 'none');
  await s.run('add_ace builtin.everyone onyx.rank.mod allow');
  await sleep(300);
  await s.step('staff', 'Ann', 'mod');
  await s.run('remove_ace builtin.everyone onyx.rank.mod allow');
  await sleep(300);
  await s.step('staff', 'Ann', 'none');
}));

test('500 changes and log lines at once', () => withServer({}, async s => {
  const ann = await s.join('Ann');
  await s.step('busy', 'Ann');
  await sleep(5000);
  const [{ n }] = await s.sql("SELECT count(*) n FROM logs WHERE category = 'busy' AND script = 'onyx_test'");
  assert.equal(n, 500);
  const [row] = await s.sql(`SELECT data FROM players WHERE id = ${ann.id}`);
  assert.equal(JSON.parse(row.data).busy.v, 500);
  await s.run('onyx status', /ready, 1 players, 0 loading, everything saved/);
  await s.run('onyx logs 3', /\[busy\] Ann: line 500/);
  await s.run('onyx player 1', /busy = 500 \(all, saved\)/);
}));

test('car sections', () => withServer({}, async s => {
  await s.step('cars');
}));

test('one bad car and a section that is off leave the rest alone', () => withServer({
  change: to => {
    const ems = join(to, 'onyx_cars/sections/ems.luau');
    writeFileSync(ems, readFileSync(ems, 'utf8').replace('cars = {', 'cars = {\n{ name = "broken", model = "oops" },'));
    const trucking = join(to, 'onyx_cars/sections/trucking.luau');
    writeFileSync(trucking, readFileSync(trucking, 'utf8').replace('enabled = true', 'enabled = false'));
  },
}, async s => {
  await s.line(/LEFT OUT: ems: "broken"/);
  await s.step('carsbroken');
}));

test('the example counts visits', () => withServer({}, async s => {
  await s.run('start onyx_example');
  await sleep(500);
  await s.join('Ann');
  await sleep(4000);
  const [row] = await s.sql('SELECT data FROM players');
  assert.equal(JSON.parse(row.data)['example.visits'].v, 1);
}));

test('the copies of the SDK are the same', () => {
  const read = f => readFileSync(join(root, 'resources', f), 'utf8');
  assert.equal(read('onyx_example/onyx.luau'), read('onyx/sdk/onyx.luau'));
});
});
