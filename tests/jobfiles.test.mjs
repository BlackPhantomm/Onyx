import { describe, test } from 'node:test';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { withServer } from './harness.mjs';

const edit = (file, from, to) => {
  const text = readFileSync(file, 'utf8');
  if (!text.includes(from)) throw new Error(`${file} has no ${from}`);
  writeFileSync(file, text.replace(from, to));
};

describe('shipped job files', { concurrency: 3 }, () => {
test('the shipped jobs are there', () => withServer({}, async s => {
  await s.step('shippedJobs');
}));

test("an owner's job of the same name wins", () => withServer({
  change: to => {
    writeFileSync(join(to, 'onyx/jobs/mine.luau'),
      'JobSection("mine", { label = "Mine", enabled = true, jobs = { { name = "taxi", label = "My cabs", grades = { { label = "Cabbie", pay = 10 } } } } })\n');
    edit(join(to, 'onyx/resource.toml'), '"jobs/services.luau",', '"jobs/mine.luau",\n    "jobs/services.luau",');
  },
}, async s => {
  await s.line(/LEFT OUT: services: "taxi" is already in mine/);
  await s.step('ownJob');
}));

test('enabled = false turns a shipped file off', () => withServer({
  change: to => edit(join(to, 'onyx/jobs/mechanic.luau'), 'enabled = true', 'enabled = false'),
}, async s => {
  await s.step('mechanicOff');
}));
});
