import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync } from 'node:fs';
import { join } from 'node:path';
import { sleep, withServer } from './harness.mjs';

// Test bots can't walk: `stand <player> x y z [zone]` tells the core where one is.
// `near <what> <json>` asks through the SDK, `as` is a click in the staff menu.
const change = to => {
  appendFileSync(join(to, 'onyx/server/commands.luau'), `
local real, stands = player, {}
player = function(id)
    local p = real(id)
    if p and stands[id] then
        p.pos, p.zone = stands[id], stands[id].zone
    end
    return p
end
register_command("stand", function(_, args)
    stands[tonumber(args[1])] = { x = tonumber(args[2]), y = tonumber(args[3]), z = tonumber(args[4]), zone = tonumber(args[5]) or 0 }
end)
`);
  appendFileSync(join(to, 'onyx_test/server.luau'), `
register_command("near", function(_, args)
    local ok, why = Onyx[args[1]](table.unpack(json.decode(table.concat(args, " ", 2))))
    if type(ok) == "table" then
        local list = {}
        for _, p in ok do
            table.insert(list, p.source .. "=" .. string.format("%.1f", p.metres))
        end
        ok = "[" .. table.concat(list, " ") .. "]"
    end
    print("NEAR " .. tostring(ok) .. " " .. tostring(why))
end)
`);
  appendFileSync(join(to, 'onyx_admin/server/commands.luau'), `
register_command("as", function(_, args)
    local ok, text = Admin.run(tonumber(args[1]), args[2], json.decode(table.concat(args, " ", 3)))
    print("AS " .. tostring(ok) .. " " .. tostring(text))
end)
register_command("rank", function(_, args)
    execute("add_ace identifier." .. player(tonumber(args[1])).key .. " onyx.rank." .. args[2] .. " allow")
end)
`);
};
const near = (s, what, ...values) => s.run(`near ${what} ${JSON.stringify(values)}`, /NEAR (.*)/).then(m => m[1]);

describe('who is nearby', { concurrency: 3 }, () => {
test('the nearest first, in one zone, with the height, and never yourself', () => withServer({ change }, async s => {
  for (const n of ['Ann', 'Bob', 'Cid', 'Dee']) await s.join(n);
  await s.run('stand 1 100 100 30');
  await s.run('stand 2 104 100 30');
  await s.run('stand 3 100 102 30');
  await s.run('stand 4 100 100 41');
  assert.equal(await near(s, 'GetNearby', 1, 5), '[3=2.0 2=4.0] nil');
  assert.equal(await near(s, 'GetNearby', 1, 11), '[3=2.0 2=4.0 4=11.0] nil', 'exactly on the edge counts, and so does the height');
  assert.equal(await near(s, 'GetNearby', { x: 100, y: 100, z: 30 }, 3), '[1=0.0 3=2.0] nil', 'around a place everybody counts');
  assert.equal(await near(s, 'GetNearby', { x: 100, y: 100, z: 30, zone: 7 }, 3), '[] nil');
  await s.run('stand 3 100 102 30 7');
  assert.equal(await near(s, 'GetNearby', 1, 5), '[2=4.0] nil', 'another zone');
  assert.equal(await near(s, 'IsNear', 1, 2, 4), 'true nil');
  assert.equal(await near(s, 'IsNear', 1, 2, 3.9), 'false nil');
  assert.equal(await near(s, 'IsNear', 1, 3, 50), 'false nil', 'another zone');
  assert.equal(await near(s, 'IsNear', 1, { x: 100, y: 101, z: 30 }, 2), 'true nil');
}));

test('rubbish is refused with a reason', () => withServer({ change }, async s => {
  await s.join('Ann');
  assert.equal(await near(s, 'GetNearby', 9, 5), '[] no_such_player');
  assert.equal(await near(s, 'IsNear', 9, 1, 5), 'false no_such_player');
  assert.equal(await near(s, 'IsNear', 1, 9, 5), 'false no_such_player');
  assert.equal(await near(s, 'IsNear', { x: 1, y: 1, z: 1 }, 1, 5), 'false no_such_player');
  for (const at of ['x', {}, { x: 1, y: 2 }, { x: 1, y: 2, z: 'up' }, { x: 1, y: 2, z: 3, zone: 'a' }]) {
    assert.equal(await near(s, 'GetNearby', at, 5), '[] bad_place', JSON.stringify(at));
  }
  for (const reach of [0, -1, 'far', null]) assert.equal(await near(s, 'GetNearby', 1, reach), '[] bad_value', String(reach));
}));

test('staff who are invisible are left out, until they show themselves', () => withServer({ change }, async s => {
  await s.join('Ann'); await s.join('Bob');
  await s.run('stand 1 100 100 30'); await s.run('stand 2 102 100 30');
  await s.run('rank 2 founder'); await sleep(300);
  assert.equal(await near(s, 'GetNearby', 1, 5), '[2=2.0] nil');
  await s.run('as 2 duty {}', /AS true/);
  await s.run('as 2 invisible {}', /AS true/);
  assert.equal(await near(s, 'GetNearby', 1, 5), '[] nil');
  assert.equal(await near(s, 'IsNear', 2, 1, 5), 'true nil', 'for what they do themselves they are there');
  const from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/LOADED Bob/, from);
  await s.run('stand 1 100 100 30'); await s.run('stand 2 102 100 30');
  assert.equal(await near(s, 'GetNearby', 1, 5), '[] nil', 'also after a restart of Onyx');
  await s.run('as 2 invisible {}', /AS true/);
  assert.equal(await near(s, 'GetNearby', 1, 5), '[2=2.0] nil');
  await s.run('stop onyx_admin');
  assert.equal(await near(s, 'GetNearby', 1, 5), '[2=2.0] nil', 'without the admin menu nobody is invisible');
}));

test('somebody who still picks a character is left out', () => withServer({ change }, async s => {
  await s.join('Ann'); await s.join('Bob');
  await s.run('stand 1 100 100 30'); await s.run('stand 2 102 100 30');
  await s.run('c auto Bob off', /C auto: ok/);
  await s.run('c leave Bob', /C leave: /);
  assert.equal(await near(s, 'GetNearby', 1, 5), '[] nil');
  assert.match(await near(s, 'GetNearby', 2, 5), /^\[\] loading/);
}));
});
