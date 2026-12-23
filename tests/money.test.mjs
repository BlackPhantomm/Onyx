import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, readFileSync, writeFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Server, sleep, withServer } from './harness.mjs';

const fake = join(dirname(fileURLToPath(import.meta.url)), 'resources/fake_xel');
const setting = line => to => appendFileSync(join(to, 'onyx/config/jobs.luau'), `\n${line}\n`);

describe('money and jobs', { concurrency: 4 }, () => {
test('money: every way to change it, and every way to cheat', () => withServer({}, async s => {
  await s.join('Ann');
  await s.join('Bob');
  await s.step('money', 'Ann', 'Bob');
  await s.step('moneyevents', 'Ann');
  await sleep(3500);
  const logs = await s.sql("SELECT text, script FROM logs WHERE category = 'money' ORDER BY id");
  assert.equal(logs[0].text, '+$100 cash, now $600: found');
  assert.equal(logs[0].script, 'onyx_test');
  assert.equal(logs[1].text, '-$600 cash, now $0: no reason given');
}));

test('money: several accounts at once, all or none', () => withServer({}, async s => {
  await s.join('Ann');
  await s.step('change', 'Ann');
}));

test('jobs: grades, duty, and what is kept', () => withServer({}, async s => {
  await s.join('Ann');
  await s.step('jobs', 'Ann');
  await s.step('jobevents', 'Ann');
  // A restart of Onyx leaves people on duty, a new visit starts off duty.
  const from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/LOADED Ann/, from);
  await s.step('jobis', 'Ann', 'police.4.on');
  await s.step('kick', 'Ann');
  await s.line(/LEFT Ann/, from);
  await s.join('Ann');
  await s.step('jobis', 'Ann', 'police.4.off');
}));

test('a section that is off gives the job back when it is on again', () => withServer({}, async s => {
  await s.join('Ann');
  await s.step('hire', 'Ann', 'police');
  const file = join(s.dir, 'resources/onyx/jobs/police.luau');
  const text = readFileSync(file, 'utf8');
  for (const [now, want] of [[text.replace('enabled = true', 'enabled = false'), 'unemployed.0.on'], [text, 'police.0.on']]) {
    writeFileSync(file, now);
    const from = s.lines.length;
    await s.run('refresh');
    await s.run('restart onyx');
    await s.line(/LOADED Ann/, from);
    await s.step('jobis', 'Ann', want);
  }
}));

test('payday only for those on duty', () => withServer({ change: setting('Config.pay.minutes = 0.02') }, async s => {
  await s.join('Ann');
  await s.join('Bob');
  await s.step('hire', 'Ann', 'police');
  await sleep(2000);
  await s.step('bankis', 'Bob', 2500);
  await sleep(2000);
  const paid = await s.sql("SELECT text FROM logs WHERE text LIKE '%pay: Police, Recruit'");
  assert.ok(paid.length >= 1, 'paid');
  assert.equal(paid[0].text, '+$150 bank, now $2,650: pay: Police, Recruit');
}));

test('staff change money and jobs from the console', () => withServer({}, async s => {
  await s.join('Ann');
  await s.run('onyx money 1 add cash 250', /Ann now has \$750 in cash/);
  await s.run('onyx money 1 remove cash 9999', /Not done: not_enough/);
  await s.run('onyx money 1 set bank 0', /Ann now has \$0 in bank/);
  await s.run('onyx money 1 steal bank 1', /Use: \/onyx money/);
  await s.run('onyx job 1 police 3', /Ann is now Police, Lieutenant/);
  await s.run('onyx job 1 police 9', /Not done: no_such_grade/);
  await s.run('onyx job 7 police', /No such player/);
  await s.run('onyx jobs', /trucker \(trucking\): grades 0 to 2/);
}));

test('a server killed in the middle of trades makes or loses no money', async () => {
  const s = new Server({ change: to => appendFileSync(join(to, 'onyx/config/settings.luau'), '\nConfig.save_seconds = 0.1\n') });
  try {
    const seen = new Set();
    for (let round = 0; round < 8; round++) {
      await s.start();
      await s.line(/Onyx \S+ is ready/);
      await s.join('Ann');
      await s.join('Bob');
      await s.step('trade', 'Ann', 'Bob');
      await sleep(300 + Math.random() * 400);
      await s.kill();
      const rows = (await s.sql('SELECT data FROM characters')).map(r => JSON.parse(r.data).money.v);
      const total = rows.reduce((n, m) => n + m.cash + m.bank, 0);
      assert.equal(total, 6000, `round ${round}`);
      seen.add(JSON.stringify(rows));
    }
    assert.ok(seen.size > 1, 'money moved between the kills');
  } finally {
    await s.remove();
  }
});

test('more players than fit in one statement are saved together', () => withServer({
  change: to => {
    const file = join(to, 'onyx/server/store.luau');
    const text = readFileSync(file, 'utf8');
    assert.ok(text.includes('PLAYERS_EACH = 100'));
    writeFileSync(file, text.replace('PLAYERS_EACH = 100', 'PLAYERS_EACH = 2'));
  },
}, async s => {
  const names = ['Ann', 'Bob', 'Cid', 'Dee', 'Eve'];
  for (const name of names) await s.join(name);
  for (const name of names) await s.step('quick', name, name);
  await sleep(3500);
  const rows = await s.sql('SELECT first_name AS name, data FROM characters');
  assert.deepEqual(rows.map(r => [r.name, JSON.parse(r.data).quick?.v]), names.map(n => [n, n]));
}));

test('with XEL, it keeps the money and the jobs', () => withServer({ extra: [[fake, 'xel_core']] }, async s => {
  await s.line(/XEL is here/);
  await s.join('Ann');
  await s.step('xel', 'Ann');
  await s.run('stop xel_core', /xel_core stopped/);
  await s.step('xelgone', 'Ann');
}));
});
