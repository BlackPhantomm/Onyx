// Items need Phantom Inventory: INVENTORY=<its phantominventory folder>. Most of the
// tests of the two together are in its repo, tests/onyx.test.mjs.
import { describe, test } from 'node:test';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { sleep, withServer } from './harness.mjs';

const { INVENTORY } = process.env;
const fake = join(dirname(fileURLToPath(import.meta.url)), 'resources/fake_xel');

describe('items', { concurrency: 4 }, () => {
test('without an inventory every function says so and nothing is paid', () => withServer({}, async s => {
  await s.join('Ann');
  await s.step('noitems', 'Ann');
}));

test('with Phantom Inventory: give, take, buy and sell', { skip: INVENTORY ? false : 'no INVENTORY, see the top of this file' },
  () => withServer({ extra: [[INVENTORY, 'phantominventory']] }, async s => {
    await s.line(/Phantom Inventory v\S+ ready/);
    await s.join('Ann');
    await s.step('items', 'Ann');
    await sleep(3500);   // until it is saved
    await s.run('onyx logs 20', /\[items\] Ann \(.*\): \+3 Lockpick: Tools/);
  }));

test('with XEL nothing is bought with money that Onyx does not keep', { skip: INVENTORY ? false : 'no INVENTORY, see the top of this file' },
  () => withServer({ extra: [[INVENTORY, 'phantominventory'], [fake, 'xel_core']] }, async s => {
    await s.line(/XEL is here/);
    await s.join('Ann');
    await s.step('xelitems', 'Ann');
  }));
});
