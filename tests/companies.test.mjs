import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { cpSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { root, sleep, withServer } from './harness.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const fake = join(here, 'resources/fake_xel');
const evil = join(here, 'resources/onyx_evil');

// Waits until the database gives what is wanted.
async function saved(s, query, want, ms = 15000) {
  const end = Date.now() + ms;
  for (;;) {
    const got = await s.sql(query);
    try {
      assert.deepEqual(got.map(r => ({ ...r })), want);
      return;
    } catch (e) {
      if (Date.now() > end) throw e;
    }
    await sleep(200);
  }
}
// A save that was stopped on purpose is no mistake of a script.
const forget = (s, pattern) => { s.lines = s.lines.filter(l => !pattern.test(l)); };

describe('company accounts', { concurrency: 4 }, () => {
test('every way to change one, every way to cheat, and it is kept', () => withServer({}, async s => {
  await s.join('Ann');
  await s.step('company', 'Ann');
  await s.step('companyevents', 'Ann');
  await saved(s, 'SELECT name, balance FROM companies', [{ name: 'police', balance: 750 }]);
  const logs = (await s.sql("SELECT text, script FROM logs WHERE category = 'money' AND text LIKE '%company%' ORDER BY id")).map(l => l.text);
  assert.deepEqual(logs.slice(0, 4), [
    '+$1,000 company police, now $1,000: Grant',
    '-$400 company police, now $600: no reason given',
    '+$200 company police, now $800: Fine',
    '-$800 company police, now $0: Bonus',
  ]);
  // Whoever runs the server reads once which account was asked for in vain.
  assert.equal(s.lines.filter(l => /asked for the company account "trucker"/.test(l)).length, 1);
  assert.ok(s.lines.filter(l => /asked for the company account/.test(l)).length <= 20);
  const from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/LOADED Ann/, from);
  await s.step('companyis', 'police', '750');
}));

test('a script without the right to change money can only read', () => withServer({
  extra: [[evil, 'onyx_evil']],
  change: to => cpSync(join(root, 'resources/onyx/sdk/onyx.luau'), join(to, 'onyx_evil/onyx.luau')),
}, async s => {
  await s.join('Ann');
  const m = await s.run('evil company', /EVIL company (.*)/);
  assert.equal(m[1], [...Array(4).fill('nil:not_allowed'), '0:nil'].join(' '));
}));

test('with XEL, the companies are its own', () => withServer({ extra: [[fake, 'xel_core']] }, async s => {
  await s.line(/XEL is here/);
  await s.join('Ann');
  await s.step('companyxel', 'Ann');
}));

test('a save that is refused is tried again, and nothing is lost', () => withServer({}, async s => {
  await s.sql("CREATE TRIGGER stop1 BEFORE INSERT ON companies BEGIN SELECT RAISE(ABORT, 'stopped by the test'); END", false);
  await s.step('companyadd', 'police', '300');
  await s.line(/CAN'T SAVE/, 0, 15000);
  assert.deepEqual(await s.sql('SELECT * FROM companies'), []);
  await s.step('companyadd', 'police', '20');
  await s.sql('DROP TRIGGER stop1', false);
  await saved(s, 'SELECT name, balance FROM companies', [{ name: 'police', balance: 320 }]);
  forget(s, /CAN'T SAVE/);
}));

test('a payment to a company is saved with the player who paid, also in a large save', () => withServer({}, async s => {
  await s.join('Ann');
  await s.join('Bob');
  const [ann] = await s.sql("SELECT id FROM characters WHERE first_name = 'Ann'");
  // Ann's row can't be written for now. Bob's and the company's go first, together.
  await s.sql(`CREATE TRIGGER stop2 BEFORE UPDATE OF data ON characters WHEN new.id = ${ann.id} BEGIN SELECT RAISE(ABORT, 'stopped by the test'); END`, false);
  await s.step('companybig', 'Ann', 'Bob');
  await s.line(/CAN'T SAVE/, 0, 15000);
  const bob = "SELECT json_extract(data, '$.money.v.cash') AS cash, (SELECT balance FROM companies WHERE name = 'police') AS company FROM characters WHERE first_name = 'Bob'";
  await saved(s, bob, [{ cash: 400, company: 100 }]);
  await s.sql('DROP TRIGGER stop2', false);
  await saved(s, "SELECT length(json_extract(data, '$.big55.v')) AS big FROM characters WHERE first_name = 'Ann'", [{ big: 8000 }]);
  forget(s, /CAN'T SAVE/);
}));

test('a balance that can not be right stops the start', () => withServer({}, async s => {
  await s.sql("INSERT INTO companies(name, balance) VALUES ('police', 1.5)", false);
  const from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/NOT STARTED: the company account "police" holds 1\.5/, from);
  await s.step('companyloading');
  forget(s, /NOT STARTED/);
}));
});
