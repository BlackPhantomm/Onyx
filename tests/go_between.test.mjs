// A script that asks for another one (what the stand-ins for other frameworks do), and
// changing items and money together.
import { describe, test } from 'node:test';
import { appendFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { Server, withServer } from './harness.mjs';

const { INVENTORY } = process.env;
const trusted = to => appendFileSync(join(to, 'onyx/config/access.luau'),
  '\nConfig.access.go_betweens = { "onyx_test" }\n');

describe('go-betweens', { concurrency: 4 }, () => {
test('a script that is not on the list may not ask for another one', () => withServer({}, async s => {
  await s.join('Ann');
  await s.step('asno', 'Ann');
}));

test('one on the list asks with the rights and the name of the other', () => withServer({ change: trusted }, async s => {
  await s.join('Ann');
  const from = s.lines.length;
  await s.step('asask', 'Ann');
  await s.line(/"some_shop" wants to change money .*onyx allow some_shop money/, from);
  await s.run('onyx allow some_shop money', /some_shop/);
  await s.step('asmay', 'Ann');
  await s.step('aslog');
}));

test('a wrong list stops Onyx', async () => {
  const s = new Server({
    change: to => appendFileSync(join(to, 'onyx/config/access.luau'), '\nConfig.access.go_betweens = { xel_core = true }\n'),
  });
  try {
    s.start().catch(() => {});
    await s.line(/go_betweens must be a list/);
  } finally {
    await s.remove();
  }
});

test('an xel_core that is a stand-in on Onyx is not XEL: Onyx keeps the money', () => withServer({
  change: to => {
    mkdirSync(join(to, 'xel_core'));
    writeFileSync(join(to, 'xel_core/resource.toml'), 'server_scripts = ["server.luau"]\n');
    writeFileSync(join(to, 'xel_core/server.luau'), 'provide("onyx", function() return true end)\nprovide("isReady", function() return true end)\n');
  },
}, async s => {
  await s.join('Ann');
  await s.step('keeps', 'Ann');
}));

test('items and money together, all or nothing', { skip: INVENTORY ? false : 'no INVENTORY, see items.test.mjs' },
  () => withServer({ change: trusted, extra: [[INVENTORY, 'phantominventory']] }, async s => {
    await s.line(/Phantom Inventory v\S+ ready/);
    await s.join('Ann');
    await s.step('exchange', 'Ann');
  }));
});
