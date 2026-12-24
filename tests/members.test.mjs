import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, cpSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { root, sleep, withServer } from './harness.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const fake = join(here, 'resources/fake_xel');
const evil = join(here, 'resources/onyx_evil');
const noCharacters = to => appendFileSync(join(to, 'onyx/config/characters.luau'), '\nConfig.characters.enabled = false\n');
// See the end of tests/resources/onyx_test/server.luau.
const c = (s, line) => s.run(`c ${line}`, new RegExp(`C ${line.split(' ')[0]}: (.*)`)).then(m => m[1]);
async function choosing(s, name) {
  await c(s, 'auto x off');
  const from = s.lines.length;
  s.connect(name);
  await s.line(new RegExp(`CHOOSING ${name}`), from);
}
const play = async (s, name, first) => { const from = s.lines.length; assert.equal(await c(s, `pick ${name} ${first}`), 'true'); await s.line(new RegExp(`LOADED ${name}`), from); };
const leave = async (s, name) => { const from = s.lines.length; assert.equal(await c(s, `leave ${name}`), 'true'); await s.line(new RegExp(`CHOOSING ${name}`), from); };
const data = async (s, id, table = 'characters') => JSON.parse((await s.sql(`SELECT data FROM ${table} WHERE id = ${id}`))[0].data);
const job = async (s, id, table) => (await data(s, id, table))['job.saved'];
const WRITTEN = 3500;

describe('staff who are away', { concurrency: 4 }, () => {
test('the members of a job: here, not saved yet, away, deleted, never played', () => withServer({}, async s => {
  await choosing(s, 'Ann');
  await c(s, 'make Ann Marcus Vale 1994-03-12'); await c(s, 'make Ann Elena Duarte 2001-11-30'); await c(s, 'make Ann Jo Reyes 1990-01-31');
  assert.equal(await c(s, 'badaway x'), 'ok');
  assert.equal(await c(s, 'members x police'), '', 'nobody yet');
  await play(s, 'Ann', 'Marcus');
  await s.run('onyx job 1 police 2', /Sergeant/);
  assert.equal(await c(s, 'members x police'), '1 Marcus Vale 2 Sergeant true', 'here');
  assert.equal(await c(s, 'char x 1'), 'Marcus Vale police 2 Sergeant true 1');
  await leave(s, 'Ann');
  assert.equal(await c(s, 'members x police'), '1 Marcus Vale 2 Sergeant false', 'left, not saved yet');
  assert.equal(await c(s, 'char x 1'), 'Marcus Vale police 2 Sergeant false nil');
  await play(s, 'Ann', 'Elena');
  await s.run('onyx job 1 police 4', /Chief/);
  await s.run('onyx job 1 ambulance 1', /Paramedic/);
  assert.equal(await c(s, 'members x police'), '1 Marcus Vale 2 Sergeant false', 'Elena has another job now');
  await s.run('onyx job 1 police 4', /Chief/);
  await sleep(WRITTEN);
  assert.equal(await c(s, 'members x police'), '2 Elena Duarte 4 Chief true; 1 Marcus Vale 2 Sergeant false', 'the highest grade first');
  assert.equal(await c(s, 'members2 x police'), '2 2');
  await leave(s, 'Ann');
  await sleep(WRITTEN);
  assert.equal(await c(s, 'members x police'), '2 Elena Duarte 4 Chief false; 1 Marcus Vale 2 Sergeant false', 'from the database');
  assert.equal(await c(s, 'members x ambulance'), '');
  assert.equal(await c(s, 'char x 2'), 'Elena Duarte police 4 Chief false nil', 'from the database');
  assert.equal(await c(s, 'char x 3'), 'Jo Reyes unemployed 0 Freelancer false nil', 'never played');
  assert.equal(await c(s, 'char x 99'), 'no_such_character');
  assert.equal(await c(s, 'delete Ann Elena'), 'true');
  assert.equal(await c(s, 'members x police'), '1 Marcus Vale 2 Sergeant false', 'deleted');
  assert.equal(await c(s, 'char x 2'), 'no_such_character');
  assert.equal(await c(s, 'setjob x 2 police 0'), 'no_such_character');
}));

test('a job for somebody here, who just left, who dropped out, and who is away', () => withServer({}, async s => {
  await choosing(s, 'Ann');
  await c(s, 'make Ann Marcus Vale 1994-03-12'); await c(s, 'make Ann Elena Duarte 2001-11-30');
  await play(s, 'Ann', 'Marcus');
  assert.equal(await c(s, 'setjob x 1 police 2'), 'true', 'here');
  assert.equal(await c(s, 'now Ann bag'), 'Marcus Vale 500 police nil');
  await s.run('sdk SetDuty [1,true]', /RESULT \[true\]/);
  await leave(s, 'Ann');
  assert.equal(await c(s, 'setjob x 1 police 3'), 'true', 'just left');
  assert.equal(await c(s, 'members x police'), '1 Marcus Vale 3 Lieutenant false');
  await sleep(WRITTEN);
  assert.deepEqual((await job(s, 1)).v, { name: 'police', grade: 3, duty: true }, 'the same job keeps its duty');
  assert.equal(await c(s, 'setjob x 1 police 1'), 'true', 'away');
  assert.deepEqual(await job(s, 1), { v: { name: 'police', grade: 1, duty: true }, s: 'server' });
  assert.equal(await c(s, 'setjob x 1 ambulance 1'), 'true', 'away, another job');
  const saved = await data(s, 1);
  assert.deepEqual(saved['job.saved'], { v: { name: 'ambulance', grade: 1, duty: false }, s: 'server' });
  assert.equal(saved.money.v.cash, 500, 'the rest of what is saved stays');
  assert.equal(await c(s, 'setjob x 2 mechanic 2'), 'true', 'never played');
  assert.deepEqual((await job(s, 2)).v, { name: 'mechanic', grade: 2, duty: false });
  assert.equal(await c(s, 'members x mechanic'), '2 Elena Duarte 2 Garage owner false');
  assert.equal(await c(s, 'setjob x 99 police 0'), 'no_such_character');
  assert.equal(await c(s, 'busy Ann Marcus'), 'busy');
  await s.line(/LOADED Ann/);
  assert.equal(await c(s, 'now Ann bag'), 'Marcus Vale 500 ambulance nil');
  // Gone without leaving the character, with something still to be written.
  await c(s, 'set Ann bag phone');
  let from = s.lines.length;
  s.bots[0].kill('SIGKILL');
  await s.line(/LEFT Ann/, from, 30000);
  assert.equal(await c(s, 'setjob x 1 unemployed 0'), 'true', 'dropped out');
  await sleep(WRITTEN);
  const after = await data(s, 1);
  assert.deepEqual([after['job.saved'].v.name, after.bag.v], ['unemployed', 'phone']);
  assert.equal(await c(s, 'setjob x 1 taxi 1'), 'true');
  await choosing(s, 'Ann'); await play(s, 'Ann', 'Marcus');
  assert.equal(await c(s, 'now Ann bag'), 'Marcus Vale 500 taxi phone');
  await sleep(WRITTEN);
  const logs = (await s.sql("SELECT text, script FROM logs WHERE category = 'jobs' AND text LIKE '%while away' ORDER BY id")).map(l => `${l.script}: ${l.text}`);
  // The one who dropped out is named when their record was still to be written.
  assert.deepEqual(logs.map(l => l.replace('Marcus Vale is now Unemployed', 'character 1 is now Unemployed')), [
    'onyx_test: Marcus Vale is now Police, Lieutenant, while away',
    'onyx_test: character 1 is now Police, Officer, while away',
    'onyx_test: character 1 is now EMS, Paramedic, while away',
    'onyx_test: character 2 is now Mechanic, Garage owner, while away',
    'onyx_test: character 1 is now Unemployed, Freelancer, while away',
    'onyx_test: character 1 is now Taxi, Owner, while away',
  ]);
}));

test('without characters, the job is the player\'s', () => withServer({ change: noCharacters }, async s => {
  await s.join('Ann');
  await s.run('onyx job 1 police 2', /Sergeant/);
  assert.equal(await c(s, 'members x police'), '1 Ann 2 Sergeant true');
  assert.equal(await c(s, 'char x 1'), 'Ann police 2 Sergeant true 1');
  const from = s.lines.length;
  s.bots[0].kill('SIGKILL');
  await s.line(/LEFT Ann/, from, 30000);
  await sleep(WRITTEN);
  assert.equal(await c(s, 'members x police'), '1 Ann 2 Sergeant false');
  assert.equal(await c(s, 'setjob x 1 mechanic 1'), 'true');
  assert.deepEqual((await job(s, 1, 'players')).v, { name: 'mechanic', grade: 1, duty: false });
  assert.equal(await c(s, 'char x 1'), 'Ann mechanic 1 Mechanic false nil');
  await s.join('Ann');
  assert.equal(await c(s, 'now Ann bag'), 'nil 500 mechanic nil');
}));

test('a script without the right to change jobs can only read', () => withServer({
  extra: [[evil, 'onyx_evil']],
  change: to => cpSync(join(root, 'resources/onyx/sdk/onyx.luau'), join(to, 'onyx_evil/onyx.luau')),
}, async s => {
  await s.join('Ann');
  const m = await s.run('evil away', /EVIL away (.*)/);
  assert.equal(m[1], 'nil:not_allowed true');
}));

test('with XEL, the jobs are its own', () => withServer({ extra: [[fake, 'xel_core']] }, async s => {
  await s.line(/XEL is here/);
  assert.equal(await c(s, 'awayxel x'), 'ok');
}));
});
