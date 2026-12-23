import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync } from 'node:fs';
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
});
