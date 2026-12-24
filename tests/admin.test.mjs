import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { sleep, withServer } from './harness.mjs';

// `as <source> <action> <json>` in the console: a click in that player's menu.
const change = to => appendFileSync(join(to, 'onyx_admin/server/commands.luau'), `
register_command("as", function(_, args)
    local ok, text = Admin.run(tonumber(args[1]), args[2], json.decode(table.concat(args, " ", 3)))
    print("AS " .. tostring(ok) .. " " .. tostring(text))
end)
register_command("rank", function(_, args)
    local p = player(tonumber(args[1]))
    execute("add_ace identifier." .. p.key .. " onyx.rank." .. args[2] .. " allow")
end)
`);
const as = (s, who, action, data = {}) => s.run(`as ${who} ${action} ${JSON.stringify(data)}`, /AS (true|false) (.*)/).then(m => [m[1] === 'true', m[2]]);

// Two numbered cars, and `sit <player> [car object]`: test bots can't get into a car.
const withCars = to => {
  change(to);
  writeFileSync(join(to, 'onyx_cars/sections/custom.luau'), `Section("custom", { label = "Custom", enabled = true, cars = {
    { name = "stanier_one", label = "Midnight Stanier", model = "3d45e1e69ec09232", count = 1, plate = "PHANTOM" },
} })`);
  appendFileSync(join(to, 'onyx_admin/server/commands.luau'), `
local real, sits = player, {}
player = function(id)
    local p = real(id)
    if p and sits[id] then
        p.car = { object = sits[id], driver = true }
    end
    return p
end
register_command("sit", function(_, args)
    sits[tonumber(args[1])] = tonumber(args[2])
end)
register_command("looked", function()
    car_props = function()
        return { model = "3d45e1e69ec09232", kit = "a1b2", parts = { { "1", "ff" }, { "2", "0c" } } }
    end
end)
register_command("shop", function(_, args)
    call("onyx_cars", "SendToRepair", tonumber(args[1]))
end)
register_command("theirs", function(_, args)
    print("THEIRS " .. json.encode(call("onyx_cars", "GetCars", tonumber(args[1]))))
end)
`);
};
// And the car script's own probe: `stand <player> x y z heading` and `clock <seconds>`.
const withGarages = to => {
  withCars(to);
  copyFileSync(join(dirname(fileURLToPath(import.meta.url)), 'resources/cars_probe.luau'), join(to, 'onyx_cars/server/probe.luau'));
  const manifest = join(to, 'onyx_cars/resource.toml');
  writeFileSync(manifest, readFileSync(manifest, 'utf8').replace('"server/main.luau"', '"server/probe.luau", "server/main.luau"'));
};
const theirs = (s, who) => s.run(`theirs ${who}`, /THEIRS (.*)/).then(m => JSON.parse(m[1]));

describe('admin menu', { concurrency: 3 }, () => {
test('ranks, duty, reasons, and nobody above you', () => withServer({ change }, async s => {
  for (const n of ['Ann', 'Bob', 'Cid']) await s.join(n);
  assert.match((await as(s, 1, 'kick', { target: 2, reason: 'x' }))[1], /not staff/);
  assert.match((await as(s, 1, 'duty'))[1], /not staff/);
  await s.run('rank 1 mod'); await s.run('rank 2 mod'); await sleep(300);
  assert.match((await as(s, 1, 'kick', { target: 3, reason: 'x' }))[1], /off duty/);
  assert.deepEqual(await as(s, 1, 'duty'), [true, 'You are on duty.']);
  assert.match((await as(s, 1, 'kick', { target: 3 }))[1], /why first/);
  assert.match((await as(s, 1, 'kick', { target: 2, reason: 'x' }))[1], /your rank/);
  assert.match((await as(s, 1, 'money', { target: 3, how: 'add', account: 'cash', amount: 5, reason: 'x' }))[1], /need to be Director/);
  assert.match((await as(s, 1, 'gang', { target: 3, gang: 'vipers', reason: 'x' }))[1], /need to be Admin/);
  for (const target of [99, -1, 1.5, '3', null, {}]) assert.equal((await as(s, 1, 'kick', { target, reason: 'x' }))[0], false);
  assert.equal((await as(s, 1, 'nothing'))[0], false);
  await s.run('rank 1 founder'); await sleep(300);
  assert.match((await as(s, 1, 'money', { target: 3, how: 'add', account: 'cash', amount: 5, reason: 'x' }))[1], /now has \$505 in cash/);
  assert.match((await as(s, 1, 'job', { target: 3, job: 'police', grade: 2, reason: 'x' }))[1], /Police, Sergeant/);
  assert.match((await as(s, 1, 'gang', { target: 3, gang: 'vipers', grade: 3, reason: 'x' }))[1], /Cid is now in Vipers, Leader/);
  assert.match((await as(s, 1, 'gang', { target: 3, gang: 'vipers', grade: 9, reason: 'x' }))[1], /no such grade/);
  assert.match((await as(s, 1, 'gang', { target: 3, gang: 'crows', grade: 0, reason: 'x' }))[1], /no such gang/);
  assert.match((await as(s, 1, 'gang', { target: 3, gang: 'none' }))[1], /why first/);
  assert.match((await as(s, 1, 'gang', { target: 3, gang: 'none', reason: 'x' }))[1], /Cid is in no gang now/);
  assert.match((await as(s, 1, 'restart', { name: 'onyx; stop chat', reason: 'x' }))[1], /Only its name/);
  assert.match((await as(s, 1, 'restart', { name: 'onyx', reason: 'x' }))[1], /protected/);
  assert.equal((await as(s, 1, 'world', { set: 'time', value: '21:30' }))[0], true);
  assert.equal((await as(s, 1, 'world', { set: 'time', value: '25:00' }))[0], false);
  assert.equal((await as(s, 1, 'kick', { target: 2, reason: 'rude' }))[0], true);
  await s.line(/LEFT Bob kicked/);
  await sleep(3500);
  const logs = (await s.sql("SELECT text FROM logs WHERE category = 'admin'")).map(l => l.text);
  assert.ok(logs.includes('Ann (Founder): kick Bob (rude): Bob was kicked.'), logs.join('\n'));
}));

test('bans hold through a restart and end when they should', () => withServer({ change }, async s => {
  await s.join('Ann');
  await s.run('rank 1 mod'); await sleep(300);
  await as(s, 1, 'duty');
  await s.join('Bob');
  assert.match((await as(s, 1, 'ban', { target: 2, hours: 48, reason: 'x' }))[1], /24 hours at most/);
  assert.match((await as(s, 1, 'ban', { target: 2, hours: 0, reason: 'x' }))[1], /24 hours at most/);
  assert.equal((await as(s, 1, 'ban', { target: 2, hours: 1, reason: 'cheating' }))[0], true);
  await s.line(/LEFT Bob kicked/);
  await s.run('restart onyx_admin'); await sleep(600);
  const from = s.lines.length;
  s.connect('Bob');
  await sleep(1500);
  assert.ok(!s.lines.slice(from).some(l => /LOADED Bob/.test(l)), 'kept out');
  await s.run('abans', /1: Bob, until .* by Ann: cheating/);
  await s.run('aunban 1', /Bob isn't banned any more/);
  await s.join('Bob');
}));

test('cars somebody owns: given, brought, repaired, taken away, never deleted', () => withServer({ change: withCars }, async s => {
  for (const n of ['Ann', 'Bob', 'Cid']) await s.join(n);
  await sleep(1200);
  await s.run('rank 1 mod'); await sleep(300); await as(s, 1, 'duty');
  const keep = (target, model, more) => as(s, 1, 'car_keep', { target, model, reason: 'Won a race', ...more });
  assert.match((await keep(2, 'stanier_one'))[1], /need to be Admin/);
  await s.run('rank 1 founder'); await sleep(300);
  assert.match((await keep(2, 'stanier_one', { reason: '' }))[1], /why first/);
  for (const model of ['nothing', null, 5, {}]) assert.deepEqual(await keep(2, model), [false, 'There is no such car.']);
  assert.deepEqual(await keep(2, 'stanier_one'), [true, 'Bob owns a Midnight Stanier now. Plate PHANTOM.']);
  assert.deepEqual(await keep(3, 'stanier_one'), [false, 'Someone already owns the Midnight Stanier.']);
  assert.deepEqual(await keep(3, 'policebuffalo', { plate: 'phantom' }), [false, 'Another car has that plate.']);
  assert.match((await keep(3, 'policebuffalo', { plate: 'no/such' }))[1], /A plate is/);
  assert.match((await keep(3, 'policebuffalo', { plate: {} }))[1], /A plate is/);
  assert.deepEqual(await keep(3, 'policebuffalo', { plate: 'cid 1' }), [true, 'Cid owns a Police Buffalo now. Plate CID 1.']);
  await sleep(500);
  const [car] = await theirs(s, 2);

  // Only a car of the player that was clicked.
  for (const id of [car.id + 1, 99, -1, 1.5, '1', null, {}]) assert.equal((await as(s, 1, 'car_bring', { target: 2, id }))[0], false);
  assert.match((await as(s, 1, 'car_take', { target: 3, id: car.id, reason: 'x' }))[1], /Cid doesn't own that car/);
  assert.deepEqual(await as(s, 1, 'car_bring', { target: 2, id: car.id }), [true, 'The Midnight Stanier is next to Bob now.']);
  assert.match((await as(s, 1, 'car_fix', { target: 2, id: car.id }))[1], /isn't in repair/);
  await s.run(`shop ${car.id}`); await sleep(300);
  const [inShop] = await theirs(s, 2);
  assert.equal(inShop.state, 'tow'); assert.ok(inShop.ready_in > 580 && inShop.ready_in <= 600, `ten minutes: ${inShop.ready_in}`);
  assert.equal((await as(s, 1, 'car_bring', { target: 2, id: car.id }))[0], false);
  assert.deepEqual(await as(s, 1, 'car_fix', { target: 2, id: car.id }), [true, 'The Midnight Stanier is ready again.']);
  assert.equal((await theirs(s, 2))[0].state, 'out');

  // Remove, on a car somebody owns.
  assert.match((await as(s, 1, 'car_look', { target: 3 }))[1], /isn't in a shared car/);
  await s.run(`sit 3 ${(await theirs(s, 2))[0].object}`);
  assert.match((await as(s, 1, 'car_look', { target: 3 }))[1], /hasn't read that car's look yet/);
  assert.match((await as(s, 1, 'car_delete', { target: 3 }))[1], /Bob Tester owns that Midnight Stanier, so it went back/);
  assert.equal((await theirs(s, 2)).length, 1);
  await s.run('looked');
  const from = s.lines.length;
  assert.deepEqual(await as(s, 1, 'car_look', { target: 3 }), [true, 'The look is in the server log. Paste it into sections/custom.luau.']);
  assert.ok(s.lines.slice(from).some(l => l.includes('model = "3d45e1e69ec09232", count = 1, kit = "a1b2", parts = { { "1", "ff" }, { "2", "0c" } } },')), 'the line for the list');

  assert.match((await as(s, 1, 'car_take', { target: 2, id: car.id }))[1], /why first/);
  assert.deepEqual(await as(s, 1, 'car_take', { target: 2, id: car.id, reason: 'Glitched it' }), [true, "Bob doesn't own the Midnight Stanier any more."]);
  assert.equal((await theirs(s, 2)).length ?? 0, 0);
  assert.equal((await keep(3, 'stanier_one'))[0], true);
  assert.deepEqual((await theirs(s, 3)).map(c => [c.label, c.number ?? 0]).sort(), [['Midnight Stanier', 1], ['Police Buffalo', 0]]);
  assert.equal((await s.sql('SELECT * FROM cars', true, 'onyx_cars')).length, 2, 'the same record went on to Cid');
  await sleep(3500);
  const logs = (await s.sql("SELECT text FROM logs WHERE category = 'admin'")).map(l => l.text);
  assert.ok(logs.some(l => l.startsWith('Ann (Founder): car_take Bob Midnight Stanier PHANTOM (Glitched it)') || /car_take Bob.*PHANTOM.*Glitched it/.test(l)), logs.join('\n'));
}));

// A stand-in for Phantom Doorlock: its own tests have the real one with Onyx.
const doorlock = to => {
  mkdirSync(join(to, 'phantomdoorlock'));
  writeFileSync(join(to, 'phantomdoorlock/resource.toml'), 'server_scripts = ["server.luau"]\n');
  writeFileSync(join(to, 'phantomdoorlock/server.luau'), `
provide("GetStatus", function() return { doors = 1, locked = 1, unlocked = 0, used = 2, max = 256 } end)
local door = { id = 7, name = "Front door", x = 0, y = 0, z = 0, locked = false, group = "Bank" }
register_command("door_at", function(_, args)
    door.x, door.y, door.z = tonumber(args[1]), tonumber(args[2]), tonumber(args[3])
end)
provide("GetDoors", function() return { door } end)
provide("GetDoor", function(id) return if id == 7 then door else nil end)
provide("SetDoorLocked", function(id, locked, source)
    if door.held then
        return false, "held"
    end
    door.locked = locked
    print("LOCKED " .. tostring(locked) .. " by " .. tostring(source))
    return true
end)
provide("OpenEditor", function(source)
    print("EDITOR " .. source)
    if source == 2 then
        return nil, "not_allowed"
    end
    return true
end)
`);
};
const withDoorlock = to => { change(to); doorlock(to); };
test('the door editor opens from the World page, for who may', () => withServer({ change: withDoorlock }, async s => {
  for (const n of ['Ann', 'Bob', 'Cid']) await s.join(n);
  await s.run('rank 1 admin'); await s.run('rank 2 admin'); await s.run('rank 3 mod'); await sleep(300);
  assert.match((await as(s, 1, 'doors_open'))[1], /off duty/);
  for (const n of [1, 2, 3]) await as(s, n, 'duty');
  assert.match((await as(s, 3, 'doors_open'))[1], /need to be Admin/);
  assert.equal((await as(s, 1, 'doors_open'))[0], true);
  await s.line(/EDITOR 1/);
  assert.deepEqual(await as(s, 2, 'doors_open'), [false, "Phantom Doorlock doesn't let you change doors."]);
  await s.run('stop phantomdoorlock'); await sleep(200);
  assert.deepEqual(await as(s, 1, 'doors_open'), [false, "Phantom Doorlock isn't running."]);
}));

test('garages and the impound lot: made, named, moved and removed', () => withServer({ change: withGarages }, async s => {
  for (const n of ['Ann', 'Bob']) await s.join(n);
  await sleep(1200);
  const [, x, y, z] = (await s.run('pos 1', /POS (\S+) (\S+) (\S+)/)).map(Number);
  const stand = (dx, dy) => s.run(`stand 1 ${x + dx} ${y + dy} ${z} 90`, /STANDS/);
  await s.run('rank 1 mod'); await sleep(300); await as(s, 1, 'duty');
  for (const name of ['garage_make', 'garage_spot', 'garage_name', 'garage_remove', 'garage_go', 'impound_put'])
    assert.match((await as(s, 1, name, { id: 1, label: 'Mine' }))[1], /need to be Admin/, name);
  assert.match((await as(s, 2, 'garage_make', { label: 'Mine' }))[1], /not staff/);
  await s.run('rank 1 founder'); await sleep(300);

  for (const label of ['', '  ', null, 5, {}, 'x'.repeat(33)]) assert.deepEqual(await as(s, 1, 'garage_make', { label }), [false, 'A name is 1 to 32 letters.']);
  await stand(40, 0);
  assert.deepEqual(await as(s, 1, 'garage_make', { label: 'Harbor Garage' }), [true, 'Harbor Garage is on the map.']);
  await stand(45, 0);
  assert.deepEqual(await as(s, 1, 'garage_make', { label: 'Other' }), [false, 'There is a garage or the impound lot within 30 m already.']);
  assert.deepEqual(await as(s, 1, 'impound_put'), [false, 'There is a garage within 30 m already.']);
  assert.deepEqual(await as(s, 1, 'garage_spot', { id: 1 }), [true, 'Spot added. Harbor Garage has 2 now.']);
  assert.deepEqual(await as(s, 1, 'garage_spot', { id: 1 }), [false, 'There is a spot right here already.']);
  await stand(400, 0);
  assert.match((await as(s, 1, 'garage_spot', { id: 1 }))[1], /too far from Harbor Garage/);
  for (const id of [99, -1, 1.5, '1', null, {}]) assert.deepEqual(await as(s, 1, 'garage_spot', { id }), [false, "That garage isn't there any more."]);
  await stand(40, 90);
  assert.deepEqual(await as(s, 1, 'garage_make', { label: 'harbor garage' }), [false, 'Another place has that name.']);
  assert.deepEqual(await as(s, 1, 'garage_make', { label: 'Pier' }), [true, 'Pier is on the map.']);
  assert.deepEqual(await as(s, 1, 'garage_name', { id: 2, label: 'North Garage' }), [true, 'Pier is called North Garage now.']);
  await stand(-60, 0);
  assert.deepEqual(await as(s, 1, 'impound_put'), [true, 'The impound lot is here now.']);
  assert.equal((await as(s, 1, 'garage_name', { id: 3, label: 'Mine' }))[0], false);
  assert.equal((await as(s, 1, 'garage_remove', { id: 3 }))[0], false);
  assert.deepEqual(await as(s, 1, 'garage_go', { id: 1 }), [true, 'Going to Harbor Garage.']);

  // Bob's car: to its garage, out next to Bob, to the lot, and out for free.
  await as(s, 1, 'car_keep', { target: 2, model: 'stanier_one', reason: 'Won a race' });
  await sleep(500);
  const [{ id }] = await theirs(s, 2);
  const car = { target: 2, id };
  assert.deepEqual(await as(s, 1, 'car_free', car), [false, "That car isn't at the impound lot."]);
  assert.deepEqual(await as(s, 1, 'car_home', car), [true, 'The Midnight Stanier is back in Harbor Garage.']);
  assert.deepEqual(await as(s, 1, 'car_home', car), [false, 'That car is in a garage already.']);
  assert.equal((await theirs(s, 2))[0].garage_name, 'Harbor Garage');
  assert.deepEqual(await as(s, 1, 'car_bring', car), [true, 'The Midnight Stanier is next to Bob now.']);
  assert.equal((await theirs(s, 2))[0].state, 'out');
  await s.run('clock 0', /TICKED/); await s.run('clock 601', /TICKED/); await sleep(300); await s.run('clock 60', /TICKED/); await sleep(300);
  assert.equal((await theirs(s, 2))[0].state, 'impound');
  assert.deepEqual(await as(s, 1, 'car_home', car), [false, 'That car is at the impound lot. Free it first.']);
  await s.run('purse 2 cash', /PURSE/);
  const cash = (await s.run('purse 2 cash', /PURSE (\d+)/))[1];
  const freed = await as(s, 1, 'car_free', car);
  assert.ok(freed[0]); assert.match(freed[1], /^The Midnight Stanier is back in (Harbor|North) Garage\. Nothing was charged\.$/);
  assert.equal((await s.run('purse 2 cash', /PURSE (\d+)/))[1], cash);

  // The cars of a removed garage go to the other one, and the last one stays while there are any.
  const [from, to] = /Harbor/.test(freed[1]) ? [['Harbor Garage', 1], ['North Garage', 2]] : [['North Garage', 2], ['Harbor Garage', 1]];
  assert.deepEqual(await as(s, 1, 'garage_remove', { id: from[1] }), [true, `${from[0]} removed. 1 car moved to ${to[0]}.`]);
  assert.deepEqual(await as(s, 1, 'garage_remove', { id: to[1] }), [false, "That's the last garage, and 1 car is inside. Make another one first."]);
  assert.equal((await as(s, 1, 'car_bring', car))[0], true);
  assert.deepEqual(await as(s, 1, 'garage_remove', { id: to[1] }), [true, `${to[0]} removed.`]);
  await sleep(3500);
  const logs = (await s.sql("SELECT text FROM logs WHERE category = 'admin'")).map(l => l.text);
  for (const want of ['garage_remove ' + from[0], 'garage_make', 'car_free Bob']) assert.ok(logs.some(l => l.includes(want)), want + '\n' + logs.join('\n'));
}));

// The radar. Test bots have no street around them, so this makes one: `at <player> <x>`
// puts somebody somewhere, `thing <json>` puts a car or a person of the game there, and
// `look <player>` prints what that player's game is sent. Car 50 is Bob's own.
const withRadar = to => {
  change(to); doorlock(to);
  writeFileSync(join(to, 'onyx_admin/server/first.luau'), `
local real = { net = net, player = player, players = players, objects = objects, object = object, call = call }
local heard, told, stands, things = {}, {}, {}, {}
net = setmetatable({
    on = function(name, f)
        heard[name] = f
        return real.net.on(name, f)
    end,
    emit = function(to, name, ...)
        if name == "onyx_admin:found" then
            told[to] = { ... }
        elseif name == "onyx_admin:do" then
            print("TASK " .. to .. " " .. json.encode(...))
        end
        return real.net.emit(to, name, ...)
    end,
}, { __index = real.net })
local function placed(p)
    if p then
        p.zone, p.pos = 1, { x = stands[p.id] or 0, y = 0, z = 0 }
    end
    return p
end
player = function(id) return placed(real.player(id)) end
players = function()
    local list = real.players()
    for _, p in list do placed(p) end
    return list
end
object = function(id) return things[id] end
objects = function()
    local list = {}
    for _, o in things do table.insert(list, o) end
    return list
end
remove_object = function(id)
    local was = things[id]
    things[id] = nil
    return was ~= nil
end
call = function(resource, name, a, ...)
    local bobs = { id = 9, label = "Midnight Stanier", plate = "PHANTOM", owner_name = "Bob" }
    if name == "GetCarByObject" then return if a == 50 then bobs else nil
    elseif name == "GetCars" and resource == "onyx_cars" then return if a == 2 then { bobs } else {}
    elseif name == "SendHome" then things[50] = nil return true, "Harbor Garage" end
    return real.call(resource, name, a, ...)
end
register_command("at", function(_, args) stands[tonumber(args[1])] = tonumber(args[2]) end)
register_command("thing", function(_, args)
    local o = json.decode(table.concat(args, " "))
    o.zone, o.model, o.heading, o.occupants, o.pos = 1, "0x3D45E1E69EC09232", 0, o.occupants or {}, { x = o.x, y = 0, z = 0 }
    things[o.id] = o
end)
register_command("look", function(_, args)
    local who = tonumber(args[1])
    told[who] = nil
    heard["onyx_admin:radar"](who)
    print("LOOK " .. json.encode(told[who] or { "silence" }))
end)
`);
  const manifest = join(to, 'onyx_admin/resource.toml');
  writeFileSync(manifest, readFileSync(manifest, 'utf8').replace('"server/core.luau"', '"server/first.luau", "server/core.luau"'));
};
const look = (s, who) => s.run(`look ${who}`, /LOOK (.*)/).then(m => JSON.parse(m[1])[0]);
const ids = seen => seen.found.map(t => `${t.kind} ${t.id}`);
const street = async s => {
  for (const n of ['Ann', 'Bob', 'Cid', 'Dee']) await s.join(n);
  await s.run('rank 1 helper'); await s.run('rank 3 mod'); await s.run('rank 4 admin');
  // Ann the helper at 0, Bob 10 m on, Cid the moderator and Dee the admin next to Ann.
  for (const [who, x] of [[1, 0], [2, 10], [3, 1], [4, 2]]) await s.run(`at ${who} ${x}`);
  const things = [{ id: 40, kind: 'vehicle', x: 20 }, { id: 41, kind: 'vehicle', x: 100 }, { id: 42, kind: 'vehicle', x: 900 }, { id: 43, kind: 'vehicle', x: 30, ambient: true, driving: true },
    { id: 44, kind: 'ped', x: 25, ambient: true }, { id: 50, kind: 'vehicle', x: 12, fuel: 0.5, occupants: [{ player: 2, seat: -1 }] }];
  for (const t of things) await s.run('thing ' + JSON.stringify(t));
  await s.run('door_at 5 0 0'); await sleep(1800);
};
test('the radar: each rank sees and does what is theirs', () => withServer({ change: withRadar }, async s => {
  await street(s);
  // Off duty, and for somebody who isn't staff, nothing at all.
  assert.equal(await look(s, 1), 'silence'); assert.equal(await look(s, 2), 'silence');
  assert.equal((await as(s, 4, 'radar_remove', { id: 40 }))[0], false);
  for (const who of [1, 3, 4]) assert.equal((await as(s, who, 'duty', { on: true }))[0], true);
  const helper = await look(s, 1), mod = await look(s, 3), admin = await look(s, 4);
  assert.deepEqual(ids(helper), ['player 3', 'player 4', 'player 2', 'vehicle 50', 'vehicle 40'], 'players and cars within 50 m, the nearest first');
  assert.equal(helper.near, undefined);
  assert.deepEqual([...ids(mod)].sort(), ['door 7', 'ped 44', 'player 1', 'player 2', 'player 4', 'vehicle 40', 'vehicle 41', 'vehicle 43', 'vehicle 50']);
  assert.ok(ids(admin).includes('vehicle 42') && admin.near === 50);
  const car = mod.found.find(t => t.id === 50);
  assert.equal(car.name, 'Midnight Stanier'); assert.equal(car.driver, 2); assert.equal(car.owned, true); assert.ok(car.facts.some(f => f[1] === '50 %'));
  assert.equal(mod.found.find(t => t.id === 4).above, true); assert.equal(mod.found.find(t => t.id === 1).above, undefined);
  // The server looks again at what is asked for, whatever the page says.
  assert.equal((await as(s, 1, 'radar_goto', { id: 40 }))[0], true);
  assert.deepEqual(await as(s, 1, 'radar_goto', { id: 41 }), [false, 'That is too far away.']);
  assert.deepEqual(await as(s, 1, 'radar_goto', { id: 44 }), [false, 'That is too far away.']);
  assert.equal((await as(s, 1, 'radar_goto', { x: 5, y: 0, z: 0 }))[0], false);
  assert.equal((await as(s, 3, 'radar_goto', { x: 5, y: 0, z: 0 }))[0], true);
  assert.deepEqual(await as(s, 3, 'radar_goto', { x: 5000, y: 0, z: 0 }), [false, 'That is too far away.']);
  assert.deepEqual(await as(s, 3, 'radar_goto', { x: 'a', y: 0, z: 0 }), [false, "That isn't a place."]);
  for (const id of [99, -1, 1.5, '40', null, { a: 1 }]) assert.equal((await as(s, 4, 'radar_remove', { id }))[0], false, String(id));
  // A helper has no car powers, a moderator none over the game's own.
  assert.equal((await as(s, 1, 'radar_remove', { id: 40 }))[0], false); assert.equal((await as(s, 1, 'radar_repair', { id: 40 }))[0], false);
  for (const [name, d] of [['radar_clear', { id: 43 }], ['radar_street', {}], ['radar_lock', { id: 7, locked: true }]]) assert.equal((await as(s, 3, name, d))[0], false, name);
  // Off duty again: the last picture goes away too.
  await as(s, 4, 'duty', { on: false }); assert.equal(await look(s, 4), 'silence');
}));

test('the radar: cars, the street and doors', () => withServer({ change: withRadar }, async s => {
  await street(s);
  for (const who of [3, 4]) await as(s, who, 'duty', { on: true });
  assert.deepEqual(await as(s, 3, 'radar_repair', { id: 50 }), [false, 'Somebody is in that car.']);
  assert.deepEqual(await as(s, 3, 'radar_repair', { id: 43 }), [false, "That is the game's own car."]);
  assert.match((await s.run('as 3 radar_repair {"id":40}', /TASK 3 (.*)/))[1], /"kind":"radar_repair"/);
  const seat = JSON.parse((await s.run('as 3 radar_sit {"id":50}', /TASK 3 (.*)/))[1]); assert.equal(seat.seat, 0, 'next to the driver');
  // Somebody's own car is never deleted, only sent home.
  assert.deepEqual(await as(s, 4, 'radar_remove', { id: 50 }), [false, 'Bob owns that Midnight Stanier. Send it home instead.']);
  await s.run('rank 2 admin'); await sleep(300);
  assert.equal((await as(s, 3, 'radar_home', { id: 50 }))[0], false, 'a car of a higher rank');
  assert.equal((await as(s, 3, 'radar_home', { id: 40 }))[1], 'Nobody owns that car.');
  assert.equal((await as(s, 4, 'radar_home', { id: 50 }))[0], false, 'a car of the same rank');
  await s.run('thing ' + JSON.stringify({ id: 45, kind: 'vehicle', x: 22, occupants: [{ player: 2, seat: 0 }] }));
  assert.equal((await as(s, 4, 'radar_remove', { id: 45 }))[0], false, 'somebody of the same rank sits in it');
  assert.deepEqual(await as(s, 3, 'radar_remove', { id: 40 }), [true, 'The car is gone.']);
  assert.deepEqual(await as(s, 3, 'radar_remove', { id: 40 }), [false, 'That is gone.']);
  // The game's own.
  assert.equal((await as(s, 4, 'radar_clear', { id: 41 }))[0], false);
  for (const id of [43, 44]) assert.deepEqual(await as(s, 4, 'radar_clear', { id }), [true, 'Gone.']);
  assert.deepEqual(await as(s, 4, 'radar_street'), [true, 'The street is clear for 30 m.']);
  // Doors that Phantom Doorlock keeps, near by only.
  await s.run('as 4 radar_lock {"id":7,"locked":true}', /LOCKED true by 4/);
  assert.equal((await as(s, 4, 'radar_lock', { id: 8, locked: true }))[0], false);
  await s.run('door_at 60 0 0'); assert.deepEqual(await as(s, 4, 'radar_lock', { id: 7, locked: false }), [false, 'That is too far away.']);
  await sleep(3500);
  const logs = (await s.sql("SELECT text FROM logs WHERE category = 'admin'")).map(l => l.text);
  for (const want of ['radar_remove', 'radar_clear', 'radar_street', 'radar_lock Front door']) assert.ok(logs.some(l => l.includes(want)), want + '\n' + logs.join('\n'));
}));
});
