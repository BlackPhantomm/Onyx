// Doors are kept by Phantom Doorlock: DOORLOCK=<its phantomdoorlock folder>. Most of the
// tests of the two together are in its repo, tests/onyx.test.mjs.
import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, cpSync, existsSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { root, sleep, withServer } from './harness.mjs';

const { DOORLOCK } = process.env;
const evil = join(dirname(fileURLToPath(import.meta.url)), 'resources/onyx_evil');

// `onyx_test_door <function of the SDK> <its values as JSON>`, and the same as onyx_evil.
const ask = name => `
register_command("${name}_door", function(_, args)
    local ok, why = Onyx[args[1]](table.unpack(json.decode(table.concat(args, " ", 2))))
    print("DOOR " .. json.encode({ ok == nil and "nil" or ok, why == nil and "" or why }))
end)
`;
const change = to => {
  cpSync(join(root, 'resources/onyx/sdk/onyx.luau'), join(to, 'onyx_evil/onyx.luau'));
  for (const name of ['onyx_test', 'onyx_evil']) appendFileSync(join(to, name, 'server.luau'), ask(name));
  if (!existsSync(join(to, 'phantomdoorlock'))) return;
  writeFileSync(join(to, '../server.toml'), 'empty_world = true\n');
  // Two doors, as if player 1 had made them in the editor.
  appendFileSync(join(to, 'phantomdoorlock/server.luau'), `
register_command("make_doors", function()
    for i, name in { "Front Desk", "Cells" } do
        editor_actions.save(1, { name = name, group = "mrpd", parts = { { hash = "6812ab5a722ab8a" .. i, x = 100 + i, y = 200, z = 30 } },
            start_locked = true, reach = 2, auto_lock = 0, access = { jobs = { { name = "police", grade = 0 } } } })
    end
    print("MADE " .. #doors)
end)
`);
};
const door = async (s, fn, args, who = 'onyx_test') => JSON.parse((await s.run(`${who}_door ${fn} ${JSON.stringify(args)}`, /DOOR (.*)/))[1]);

describe('doors', { concurrency: 2 }, () => {
test('without Phantom Doorlock every function says so', () => withServer({ change, extra: [[evil, 'onyx_evil']] }, async s => {
  for (const [fn, ...args] of [['GetDoors'], ['GetDoor', 1], ['IsDoorLocked', 1], ['CanOpenDoor', 1, 1], ['SetDoorLocked', 1, true], ['SetDoorGroupLocked', 'mrpd', true]]) {
    const [value, why] = await door(s, fn, args);
    assert.equal(value, 'nil', fn);
    assert.match(why, /phantomdoorlock/, fn);
  }
}));

test('with Phantom Doorlock: read by all, changed by who is allowed', { skip: DOORLOCK ? false : 'no DOORLOCK, see the top of this file' },
  () => withServer({ change, extra: [[evil, 'onyx_evil'], [DOORLOCK, 'phantomdoorlock']] }, async s => {
    await s.line(/0 doors loaded/);
    await s.join('Ann');
    await s.run('make_doors', /MADE 2/);
    const [list] = await door(s, 'GetDoors', [], 'onyx_evil');
    assert.deepEqual(list.map(d => [d.id, d.name, d.group, d.locked, d.x]), [[1, 'Front Desk', 'mrpd', true, 101], [2, 'Cells', 'mrpd', true, 102]]);
    assert.equal((await door(s, 'GetDoor', [2]))[0].name, 'Cells');
    assert.deepEqual(await door(s, 'GetDoor', [3]), ['nil', 'no_such_door']);
    assert.deepEqual(await door(s, 'CanOpenDoor', [1, 1]), [false, '']);
    await s.step('hire', 'Ann', 'police');
    await sleep(200);
    assert.deepEqual(await door(s, 'CanOpenDoor', [1, 1]), [true, '']);

    assert.deepEqual(await door(s, 'SetDoorLocked', [1, false], 'onyx_evil'), ['nil', 'not_allowed']);
    assert.deepEqual(await door(s, 'IsDoorLocked', [1]), [true, '']);
    await s.run('onyx allow onyx_evil doors', /onyx_evil may now lock and unlock doors/);
    assert.deepEqual(await door(s, 'SetDoorLocked', [1, false], 'onyx_evil'), [true, '']);
    assert.deepEqual(await door(s, 'IsDoorLocked', [1]), [false, '']);
    assert.deepEqual(await door(s, 'SetDoorGroupLocked', ['mrpd', true]), [1, ''], 'one was open');
    assert.deepEqual(await door(s, 'SetDoorGroupLocked', ['nowhere', true]), ['nil', 'no_such_group']);
  }));
});
