// The shared screens on a real server: what a script asks for, what the game gets, and
// which answers count. The page is tests/ui_page.test.mjs, the game side client_ui.luau.
import assert from 'node:assert/strict';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, test } from 'node:test';
import { sleep, uiProbe, withServer } from './harness.mjs';

const on = fn => withServer({ change: uiProbe }, async s => { await s.join('Ann'); await fn(s); });
const ask = (s, kind, def) => s.run(`ui 1 ${kind} ${JSON.stringify(def)}`, /ASKED (.*)/).then(m => m[1]);
const act = (s, ...values) => s.run(`act 1 answer ${JSON.stringify(values)}`, /GOT .*/).then(m => m[0]);
// Sends an answer that must not count.
const deaf = async (s, ...values) => {
  const from = s.lines.length;
  await s.run(`act 1 answer ${JSON.stringify(values)}`);
  await sleep(300);
  assert.equal(s.lines.slice(from).find(l => l.includes(' GOT ')), undefined);
};
const sent = (s, name, from = 0) => s.line(new RegExp(`SENT ${name} 1 (.*)`), from).then(m => JSON.parse(m[1]));

const SHOP = { title: 'Corner Shop', items: [
  { label: 'Water', right: '$4', value: { item: 'water' } }, { label: 'Phone', disabled: true }, { label: 'Cola' }] };
const COFFEE = { title: 'Coffee', fields: [
  { name: 'count', label: 'How many', type: 'number', min: 1, max: 10, default: 1 },
  { name: 'pay', type: 'select', options: [{ value: 1, label: 'Cash' }, 'bank'] },
  { name: 'note', type: 'text', max: 5 }, { name: 'bag', type: 'check' }] };

describe('screens', { concurrency: 4 }, () => {
test('a menu goes to the game without its values, and the answer gives the row and its value', () => on(async s => {
  assert.equal(await ask(s, 'Menu', SHOP), 'true nil');
  const [kind, id, def] = await sent(s, 'ask');
  assert.deepEqual([kind, id, def.title, def.items.length], ['menu', 1, 'Corner Shop', 3]);
  assert.equal(def.items[0].value, undefined);
  assert.equal(await act(s, 1, 1), 'GOT Menu [1,{"item":"water"}] of 2');
  await deaf(s, 1, 1); // Only once.
}));

test('answers that can\'t be: another number, a greyed row, a row that isn\'t there', () => on(async s => {
  await ask(s, 'Menu', SHOP);
  await deaf(s, 7, 1);
  await deaf(s, 1, 2);
  await deaf(s, 1, 4);
  await deaf(s, 1, 1.5);
  await deaf(s, 1, 'back'); // Not offered.
  await deaf(s, 1, { a: 1 });
  assert.match(await act(s, 1), /of 1$/);
}));

test('back only where it is offered', () => on(async s => {
  await ask(s, 'Menu', { ...SHOP, back: true });
  assert.equal(await act(s, 1, 'back'), 'GOT Menu ["back"] of 1');
}));

test('a menu at a place closes for who walked off', () => on(async s => {
  await s.run('at 1 10 10 5');
  await ask(s, 'Menu', { ...SHOP, near: { x: 10, y: 10, z: 5 }, reach: 3 });
  await s.run('at 1 20 10 5');
  assert.match(await act(s, 1, 1), /GOT Menu \S+ of 1$/);
}));

test('a form: every value is checked again on the server', () => on(async s => {
  await ask(s, 'Form', COFFEE);
  const [kind, , def] = await sent(s, 'ask');
  assert.equal(kind, 'form');
  assert.deepEqual(def.fields[1].options, [{ value: 1, label: 'Cash' }, { value: 'bank', label: 'bank' }]);
  assert.match(await act(s, 1, { count: 3, pay: 1, note: 'hi', bag: true, more: 1 }),
    /"count":3/);
  const good = { count: 3, pay: 'bank', note: '', bag: false };
  const wrong = [{ count: 0 }, { count: 11 }, { count: 2.5 }, { count: '3' }, { pay: 'gold' }, { note: 'too long' }, { bag: 'yes' }, { note: { a: 1 } }];
  let id = 1;
  for (const w of wrong) {
    await ask(s, 'Form', COFFEE);
    assert.match(await act(s, ++id, { ...good, ...w }), /^GOT Form \S+ of 1$/, JSON.stringify(w));
    assert.ok(!s.lines.at(-1).includes('count'), JSON.stringify(w));
  }
  await ask(s, 'Form', COFFEE);
  const got = await act(s, ++id, good);
  assert.ok(got.includes('"pay":"bank"') && !got.includes('more'), got);
}));

test('yes or no', () => on(async s => {
  await ask(s, 'Confirm', { title: 'Flyer stand', text: 'Take one for $5?' });
  assert.equal(await act(s, 1, {}), 'GOT Confirm [true] of 1');
  await ask(s, 'Confirm', { title: 'Flyer stand' });
  assert.equal(await act(s, 2), 'GOT Confirm [false] of 1');
}));

test('the server keeps the time of a progress', () => on(async s => {
  await ask(s, 'Progress', { label: 'Fishing', ms: 1000 });
  await deaf(s, 1, true);
  await deaf(s, 1, false); // It can't be stopped.
  await s.line(/GOT Progress \[true\]/);
  await ask(s, 'Progress', { label: 'Fishing', ms: 60000, stop: true });
  await deaf(s, 2, true);
  assert.equal(await act(s, 2, false), 'GOT Progress [false] of 1');
}));

test('a newer question closes the older one, and a progress runs beside it', () => on(async s => {
  await ask(s, 'Progress', { label: 'Fishing', ms: 60000 });
  await ask(s, 'Menu', SHOP);
  const from = s.lines.length;
  await ask(s, 'Confirm', { title: 'Sure?' });
  await s.line(/GOT Menu \S+ of 1/, from);
  assert.equal(await act(s, 3, {}), 'GOT Confirm [true] of 1');
  await ask(s, 'Menu', SHOP);
  const at = s.lines.length;
  await s.run('ui 1 Close', /GOT Menu/);
  assert.deepEqual(await sent(s, 'close', at), [4]);
}));

test('a script can close its progress and leave its question, or the other way round', () => on(async s => {
  await ask(s, 'Progress', { label: 'Fishing', ms: 60000 });
  await ask(s, 'Menu', SHOP);
  let at = s.lines.length;
  await s.run('ui 1 Close "progress"', /GOT Progress \[false\]/);
  assert.deepEqual(await sent(s, 'close', at), [1]);
  await sleep(200);
  assert.equal(s.lines.slice(at).filter(l => l.includes('GOT Menu')).length, 0);
  await ask(s, 'Progress', { label: 'Fishing', ms: 60000 });
  at = s.lines.length;
  await s.run('ui 1 Close "question"', /GOT Menu/);
  assert.deepEqual(await sent(s, 'close', at), [2]);
  await sleep(200);
  assert.equal(s.lines.slice(at).filter(l => l.includes('GOT Progress')).length, 0);
}));

test('who leaves has answered no', () => on(async s => {
  await ask(s, 'Menu', SHOP);
  await ask(s, 'Progress', { label: 'Fishing', ms: 60000 });
  const from = s.lines.length;
  await s.step('kick', 'Ann');
  await s.line(/GOT Menu \S+ of 1/, from);
  await s.line(/GOT Progress \[false\]/, from);
}));

test('a script that stopped while asking makes no noise', () => on(async s => {
  await ask(s, 'Menu', SHOP);
  await s.run('stop onyx_test', /stopped|onyx_test/);
  await s.run('act 1 answer [1,1]');
  await sleep(300);
}));

test('what can\'t be shown is refused, and long words are cut', () => on(async s => {
  const bad = [['Menu', {}], ['Menu', { title: 'x', items: 3 }], ['Menu', { title: 'x', items: [3] }],
    ['Menu', { title: 'x', items: Array(201).fill({ label: 'a' }) }], ['Menu', { ...SHOP, near: { x: 1 } }],
    ['Form', { title: 'x' }], ['Form', { title: 'x', fields: [{ type: 'text' }] }],
    ['Form', { title: 'x', fields: [{ name: 'a', type: 'date' }] }], ['Form', { title: 'x', fields: [{ name: 'a', type: 'select', options: [] }] }],
    ['Form', { title: 'x', fields: [{ name: 'a' }, { name: 'a' }] }],
    ['Confirm', {}], ['Progress', { label: 'x' }], ['Progress', { label: 'x', ms: 0 }], ['Progress', { label: 'x', ms: 1e9 }]];
  for (const [kind, def] of bad) assert.equal(await ask(s, kind, def), 'nil bad_value', `${kind} ${JSON.stringify(def).slice(0, 60)}`);
  await ask(s, 'Menu', { title: 'é'.repeat(300), items: [] });
  const [, , def] = await sent(s, 'ask');
  assert.equal([...def.title].length, 60);
}));

test('a notice', () => on(async s => {
  await ask(s, 'Notify', ['You got a flyer.', 'success', 3000]);
  assert.deepEqual(await sent(s, 'notify'), ['You got a flyer.', 'success', 3000]);
  await ask(s, 'Notify', ['Hello', 'nonsense']);
  assert.deepEqual(await sent(s, 'notify', s.lines.length - 3), ['Hello', 'info', 5000]);
}));

test('without onyx_ui a notice still shows, and a question says why not', () => withServer({
  change: to => writeFileSync(join(to, 'onyx_ui/resource.toml'), 'server_scripts = ["broken.luau"]\n'),
}, async s => {
  await s.join('Ann');
  assert.match(await ask(s, 'Menu', SHOP), /^nil /);
  await ask(s, 'Notify', ['Hello']);
  s.errors = () => []; // onyx_ui itself fails to start, on purpose.
}));
});
