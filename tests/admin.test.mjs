import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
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
  assert.deepEqual(await as(s, 1, 'car_fix', { target: 2, id: car.id }), [true, 'The Midnight Stanier is ready again, where it was parked.']);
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
});
