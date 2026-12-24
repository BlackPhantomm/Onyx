import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, cpSync, rmSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { root, sleep, withServer } from './harness.mjs';

const evil = join(dirname(fileURLToPath(import.meta.url)), 'resources/onyx_evil');
const withEvil = (then = '') => ({
  extra: [[evil, 'onyx_evil']],
  change: to => {
    cpSync(join(root, 'resources/onyx/sdk/onyx.luau'), join(to, 'onyx_evil/onyx.luau'));
    if (then) appendFileSync(join(to, 'onyx/config/jobs.luau'), `\n${then}\n`);
  },
});
const does = (s, step) => s.run(`evil ${step}`, new RegExp(`EVIL ${step} (.*)`)).then(m => m[1]);

describe('scripts that may not', { concurrency: 4 }, () => {
test('a script can change nothing until it is allowed, and is asked about once', () => withServer(withEvil(), async s => {
  await s.join('Ann');
  assert.equal(await does(s, 'change'), Array(12).fill('nil:not_allowed').join(' '));
  assert.equal(await does(s, 'reads'), '500 unemployed false');
  await does(s, 'change');
  const asked = s.lines.filter(l => l.includes('type: onyx allow'));
  assert.equal(asked.length, 4, asked.join('\n'));
  assert.match(asked[0], /onyx allow onyx_evil money/);

  await s.run('onyx allow onyx_evil money', /onyx_evil may now change money/);
  assert.equal(await does(s, 'add'), '505 nil');
  await s.run('onyx scripts', /onyx_evil: money yes, jobs no, gangs no, items no, characters no, cars no, doors no/);
  const from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/LOADED Ann/, from);
  assert.equal(await does(s, 'add'), '510 nil', 'remembered');
  await s.run('onyx deny onyx_evil money', /may no longer change money/);
  assert.equal(await does(s, 'add'), 'nil not_allowed');
  assert.equal(await does(s, 'gang'), 'nil not_allowed');
  await s.run('onyx allow onyx_evil gangs', /onyx_evil may now change gangs/);
  assert.equal(await does(s, 'gang'), 'true nil');
  await s.run('onyx deny onyx_test money', /set in config\/access.luau/);
  // Several at once, as the console line for a new script says it.
  const two = s.lines.length;
  await s.run('onyx allow onyx_evil money items', /onyx_evil may now change items/);
  await s.line(/onyx_evil may now change money/, two);
  await s.run('onyx scripts', /onyx_evil: money yes, jobs no, gangs yes, items yes,/);
  await s.run('onyx allow onyx_evil jobs flying cars', /It is money, jobs, gangs, items, characters, cars or doors\./);
  await s.run('onyx scripts', /onyx_evil: money yes, jobs yes, gangs yes, items yes, characters no, cars no,/);
  await s.run('onyx allow onyx_evil boats', /money, jobs, gangs, items, characters, cars or doors/);
}));

test('new_scripts = "allow" lets all in, but not who was denied', () => withServer(withEvil('Config.access.new_scripts = "allow"'), async s => {
  await s.join('Ann');
  assert.equal(await does(s, 'add'), '505 nil');
  await s.run('onyx deny onyx_evil money', /may no longer/);
  assert.equal(await does(s, 'add'), 'nil not_allowed');
}));

test('the log has the true name of the script', () => withServer(withEvil(), async s => {
  await s.join('Ann');
  await s.step('hire', 'Ann', 'police');
  await s.step('duty', 'Ann');
  await s.step('functions', 'Ann');
  await does(s, 'log');
  await sleep(3500);
  const logs = await s.sql("SELECT category, script FROM logs WHERE category IN ('test', 'jobs') ORDER BY id");
  assert.deepEqual(logs.map(l => l.script), ['onyx_test', 'onyx_test', 'onyx_test', 'onyx_evil', 'onyx_evil']);
}));

test('false events change nothing', () => withServer({
  ...withEvil(),
  change: to => {
    withEvil('Config.pay.minutes = 0.02').change(to);
    rmSync(join(to, 'onyx_fivem'), { recursive: true });   // FasterMP's own FiveM layer trips over rubbish
  },
}, async s => {
  await s.join('Ann');
  await s.step('hire', 'Ann', 'police');
  for (const step of ['join', 'rejoin', 'left', 'rubbish', 'start']) {
    await does(s, step);
    await sleep(200);
    await s.step('jobis', 'Ann', 'police.0.on');
    assert.ok(!s.lines.some(l => /Ghost|LEFT Ann/.test(l)), step);
  }
  // Still paid once each time.
  await sleep(2600);
  const paid = await s.sql("SELECT at FROM logs WHERE text LIKE '%pay: Police%'");
  const span = paid.at(-1).at - paid[0].at;
  assert.ok(paid.length <= (span + 1) / 1.2 + 1, `${paid.length} times in ${span} s`);
}));

test('after a false stop, Onyx goes on and still saves', () => withServer(withEvil(), async s => {
  await s.join('Ann');
  await does(s, 'stop');
  await s.join('Bob');          // comes in while Onyx thinks it stops
  await s.line(/Onyx goes on/);
  await s.line(/LOADED Bob/);
  await s.step('quick', 'Ann', 'kept');
  await s.step('quick', 'Bob', 'kept');
  await sleep(3500);
  const rows = await s.sql('SELECT data FROM characters');
  assert.deepEqual(rows.map(r => JSON.parse(r.data).quick?.v), ['kept', 'kept']);
  // And a true leave is still a leave.
  await s.step('kick', 'Ann');
  await s.line(/LEFT Ann kicked/);
}));
});
