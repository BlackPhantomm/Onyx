// The HUD's server half: when it may show, and what other scripts put on it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, cpSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { root, withServer } from './harness.mjs';

// What goes to a game is written down, and `put <player> <name> <json>` is another script.
const change = (to) => {
  for (const name of ['onyx_hud', 'onyx_hud_tilt']) cpSync(join(root, 'resources', name), join(to, name), { recursive: true });
  const file = join(to, 'onyx_hud/server.luau');
  writeFileSync(file, `local real = net.emit
net = setmetatable({ emit = function(source, name, ...)
    print("TOLD " .. source .. " " .. name .. " " .. json.encode({ ... }))
    return real(source, name, ...)
end }, { __index = net })
${readFileSync(file, 'utf8')}`);
  appendFileSync(join(to, 'onyx_test/server.luau'), `
register_command("put", function(_, args)
    local value = args[3] and json.decode(table.concat(args, " ", 3)) or nil
    local ok, why = call("onyx_hud", "Set", tonumber(args[1]), args[2], value)
    print("PUT " .. tostring(ok) .. " " .. tostring(why))
end)
`);
};
const put = (s, ...args) => s.run(['put', ...args.map((a) => (typeof a === 'string' || typeof a === 'number' ? a : JSON.stringify(a)))].join(' '), /PUT (\S+) (\S+)/).then((m) => (m[1] === 'true' ? true : m[2]));

test('the HUD: shown with a character, and one line for other scripts', () => withServer({ change }, async (s) => {
  const from = s.lines.length;
  const { id } = await s.join('Ann');
  await s.line(new RegExp(`TOLD ${id} onyx_hud:show \\[true`), from);
  const at = s.lines.length;
  assert.equal(await put(s, id, 'food', '62.5'), true);
  assert.match((await s.line(/TOLD \S+ onyx_hud:value (.*)/, at))[1], /"food".*62\.5/);
  const told = () => s.lines.filter((l) => l.includes('onyx_hud:value')).length;
  const before = told();
  assert.equal(await put(s, id, 'food', '62.5'), true);
  assert.equal(told(), before, 'the same again is not sent');
  assert.equal(await put(s, id, 'oxygen', { value: 50, label: 'Oxygen', icon: 'lungs', color: '#88ccff' }), true);
  assert.equal(await put(s, id, 'seatbelt', 'true'), true);
  assert.equal(await put(s, id, 'credit', '"712"'), true);
  assert.equal(told(), before + 3);
  assert.equal(await put(s, id, 'food'), true);
  assert.equal(told(), before + 4);
  assert.equal(await put(s, 99, 'food', '1'), 'no_such_player');
  assert.equal(await put(s, id, 'a<b', '1'), 'bad_name');
  assert.equal(await put(s, id, 'a', '[1]'), 'bad_value');
  assert.equal(await put(s, id, 'a', { value: 1, color: 'red;' }), 'bad_color');
  assert.equal(await put(s, id, 'a', { value: 1, icon: '<b>' }), 'bad_icon');
  assert.equal(await put(s, id, 'a', { value: 1, label: 'x'.repeat(25) }), 'bad_label');
  for (let n = 1; n <= 21; n++) assert.equal(await put(s, id, `n${n}`, `${n}`), true);
  assert.equal(await put(s, id, 'n22', '1'), 'too_many');

  // The HUD starts again, and Onyx too: it still knows who plays.
  let now = s.lines.length;
  await s.run('restart onyx_hud');
  await s.line(new RegExp(`TOLD ${id} onyx_hud:show \\[true`), now);
  now = s.lines.length;
  await s.run('restart onyx');
  await s.line(new RegExp(`TOLD ${id} onyx_hud:show \\[true`), now);
}));

test('hidden while they pick a character, and the next one starts without the bars', () => withServer({ change }, async (s) => {
  const { id } = await s.join('Ann');
  assert.equal(await put(s, id, 'food', '10'), true);
  const now = s.lines.length;
  await s.run('c leave Ann', /C leave: true/);
  await s.line(new RegExp(`TOLD ${id} onyx_hud:show \\[false,(\\[\\]|\\{\\})\\]`), now);
}));

test('a game that asks again is told again, but not without end', () => withServer({ change }, async (s) => {
  s.connect('Bob', ['--event', 'onyx_hud:hello', '--args', '[]', '--event-every', '1']);
  const id = (await s.line(/LOADED Bob id=(\S+)/))[1];
  await new Promise((r) => setTimeout(r, 3000));
  const n = s.lines.filter((l) => l.includes(`TOLD ${id} onyx_hud:show`)).length;
  assert.ok(n >= 2 && n <= 7, `told ${n} times`);
}));
