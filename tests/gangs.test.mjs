import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { sleep, withServer } from './harness.mjs';

const c = (s, text) => s.run(`c ${text}`, new RegExp(`C ${text.split(' ')[0]}: (.*)`)).then(m => m[1]);

describe('gangs', { concurrency: 4 }, () => {
test('grades, events, the log, and what is kept', () => withServer({}, async s => {
  await s.join('Ann');
  await s.join('Bob');
  await s.step('gangs', 'Ann', 'Bob');
  await s.step('gangevents', 'Ann', 'Bob');
  let from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/LOADED Ann/, from);
  await s.step('gangis', 'Ann', 'vipers.3');
  from = s.lines.length;
  await s.step('kick', 'Ann');
  await s.line(/LEFT Ann/, from);
  await s.join('Ann');
  await s.step('gangis', 'Ann', 'vipers.3');
  await sleep(3500);
  const logs = await s.sql("SELECT text, script FROM logs WHERE category = 'gangs' ORDER BY id");
  assert.deepEqual(logs.map(l => l.text), ['is now in Vipers, Prospect (was in no gang)', 'is now in Vipers, Leader (was in Vipers, Prospect)',
    'is now in Vipers, Member (was in no gang)', 'is now in no gang (was in Vipers, Member)']);
  assert.equal(logs[0].script, 'onyx_test');
}));

test('a gang belongs to the character, and the choice shows it', () => withServer({}, async s => {
  await s.join('Ann');
  const first = await c(s, 'gangs Ann');
  assert.match(first, /^\S+ nil$/);
  await s.run('onyx gang 1 kings 2', /Ann is now in Kings, Enforcer/);
  const name = first.split(' ')[0];
  assert.equal(await c(s, 'gangs Ann'), `${name} Kings Enforcer`);
  await c(s, 'auto x off');   // so that nobody picks for them
  await c(s, 'leave Ann');
  assert.equal(await c(s, 'nothing Ann'), 'ok');
  assert.equal(await c(s, 'gangs Ann'), `${name} Kings Enforcer`, 'before it is saved');
  await c(s, 'make Ann Elena Duarte 2001-11-30');
  const picked = s.lines.length;
  assert.equal(await c(s, 'pick Ann Elena'), 'true');
  await s.line(/LOADED Ann/, picked);
  await s.step('gangis', 'Ann', 'none.0');
  await sleep(3500);
  const from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/LOADED Ann/, from);
  await c(s, 'leave Ann');
  assert.equal(await c(s, 'gangs Ann'), `${name} Kings Enforcer; Elena nil`, 'from the database');
}));

test('a section that is off gives the gang back when it is on again', () => withServer({}, async s => {
  await s.join('Ann');
  await s.run('onyx gang 1 kings 3', /Kings, Leader/);
  const file = join(s.dir, 'resources/onyx/gangs/street.luau');
  const text = readFileSync(file, 'utf8');
  for (const [now, want] of [[text.replace('enabled = true', 'enabled = false'), 'none.0'], [text, 'kings.3']]) {
    writeFileSync(file, now);
    const from = s.lines.length;
    await s.run('refresh');
    await s.run('restart onyx');
    await s.line(/LOADED Ann/, from);
    await s.step('gangis', 'Ann', want);
    if (want === 'none.0') await s.run('onyx gangs', /There are no gangs/);
  }
}));

test('one bad gang leaves the rest alone', () => withServer({ change: to => appendFileSync(join(to, 'onyx/gangs/street.luau'), `
GangSection("bad", { gangs = { { name = "no spaces" }, { name = "none", grades = { {} } }, { name = "kings", grades = { {} } },
    { name = "empty", grades = {} }, { name = "odd", grades = { 5 } }, { name = "good", grades = { {} } } } })
GangSection("worse")
`) }, async s => {
  await s.line(/Onyx \S+ is ready/);
  assert.equal(s.lines.filter(l => l.includes('LEFT OUT')).length, 6, s.lines.join('\n'));
  await s.join('Ann');
  await s.run('onyx gang 1 good', /Ann is now in good, Grade 0/);
  await s.run('onyx gang 1 kings', /Kings, Prospect/);
}));

test('staff from the console', () => withServer({}, async s => {
  await s.join('Ann');
  await s.run('onyx gang 1', /Use: \/onyx gang/);
  await s.run('onyx gang 1 vipers 9', /Not done: no_such_grade/);
  await s.run('onyx gang 1 crows', /Not done: no_such_gang/);
  await s.run('onyx gang 7 vipers', /No such player/);
  await s.run('onyx gangs', /vipers \(street\): grades 0 to 3/);
  await s.run('onyx gang 1 vipers 1', /Ann is now in Vipers, Member/);
  await s.run('onyx gang 1 none', /Ann is now in no gang/);
  // The admin menu's own command, typed in the console.
  await s.run('agang 1 kings 2 joined', /Ann is now in Kings, Enforcer/);
  await s.run('agang 1 none left them', /Ann is in no gang now/);
  await s.run('agang 1 kings 0 back', /Ann is now in Kings, Prospect/);
  await s.run('agang 1 none 0 out', /Ann is in no gang now/);
}));
});
