// The shared screens in a real browser, told what to show. Needs Playwright, not FasterMP.
// SHOTS=<folder> also saves pictures.
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || 'playwright');
const url = pathToFileURL(join(dirname(fileURLToPath(import.meta.url)), '../resources/onyx_ui/ui/index.html')).href;
const shots = process.env.SHOTS;
let browser;
before(async () => { browser = await chromium.launch(); if (shots) mkdirSync(shots, { recursive: true }); });
after(() => browser.close());

async function withPage(fn, { width = 1600, height = 900 } = {}) {
  const p = await browser.newPage({ viewport: { width, height } });
  p.setDefaultTimeout(3000);
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message));
  p.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  await p.addInitScript(() => { window.posts = []; window.fetch = async (u, o) => { window.posts.push([u, JSON.parse(o.body)]); return new Response('{}'); }; });
  await p.goto(url);
  p.tell = (...m) => p.evaluate((all) => new Promise((r) => { all.forEach((x) => window.postMessage(x, '*')); setTimeout(r, 15); }), m);
  p.sent = () => p.evaluate(() => window.posts.splice(0));
  p.shot = async (name) => shots && p.screenshot({ path: join(shots, `ui_${name}.png`) });
  p.press = async (...keys) => { for (const k of keys) await p.keyboard.press(k); };
  p.seen = (s) => p.isVisible(s);
  p.text = (s) => p.innerText(s);
  assert.deepEqual(await p.sent(), [['/ready', {}]]);
  try { await fn(p); assert.deepEqual(errors, []); } finally { await p.close(); }
}
// Panels that stick out of the window or whose words stick out of them.
const spill = (p) => p.evaluate(() => [...document.querySelectorAll('.pan, .toast')].filter((e) => e.offsetParent !== null).filter((e) => {
  const b = e.getBoundingClientRect();
  return b.left < -1 || b.top < -1 || b.right > innerWidth + 1 || b.bottom > innerHeight + 1
    || [e, ...e.querySelectorAll('*')].some((x) => x.clientWidth && x.scrollWidth > x.clientWidth + 1 && getComputedStyle(x).textOverflow !== 'ellipsis' && x.tagName !== 'INPUT');
}).map((e) => e.id || e.className));
const box = async (p, s) => { const b = await p.locator(s).boundingBox(); return [Math.round(b.x), Math.round(b.y), Math.round(b.width), Math.round(b.height)]; };

const SHOP = { type: 'menu', title: 'Corner Shop', subtitle: 'Cash $500, bank $2,500', at: 3, items: [
  { label: 'Water', right: '$4' }, { label: 'Cola', right: '$5' }, { label: 'Coffee', description: 'Hot, and it keeps you going', right: '$6' },
  { label: 'Sandwich', right: '$14' }, { label: 'Phone', right: 350 },
  { label: 'Pistol rounds', description: 'Needs a licence: weapons', right: '$40', disabled: true, tone: 'amber' }] };
const LONG = { type: 'menu', title: 'Places', subtitle: '24 on this server', at: 1, items: Array.from({ length: 24 }, (_, i) => ({ label: `Spot ${i + 1}`, description: 'Nearest 14 m', right: i, tone: i ? undefined : 'rose' })) };
const BUY = { type: 'form', id: 7, title: 'Coffee', text: '$6 each', fields: [
  { name: 'many', label: 'How many', type: 'number', min: 1, max: 10, default: 2, required: true },
  { name: 'pay', label: 'Pay with', type: 'select', options: [{ value: 'cash', label: 'Cash' }, { value: 'bank', label: 'Bank' }, { value: 3, label: 'Voucher' }] }] };
const WHO = { type: 'form', id: 'f1', title: 'Sign up', fields: [
  { name: 'who', label: 'Name', required: true, min: 3, placeholder: 'Your name' },
  { name: 'note', label: 'Note', type: 'text', max: 5 },
  { name: 'ok', label: 'I agree', type: 'check' },
  { name: 'rate', label: 'Rate', type: 'number', decimals: true, min: 0, max: 5 }] };
const ASK = { type: 'form', id: 1, title: 'Flyer stand', text: 'Take a flyer for $5?' };
const answer = (id, more) => [['/act', { id, ...more }]];

test('nothing shows at first, and the background stays clear', () => withPage(async (p) => {
  for (const s of ['#prompt', '#menu', '#form', '#progress', '#task', '.toast']) assert.equal(await p.locator(s).isVisible(), false, s);
  assert.deepEqual(await p.evaluate(() => [document.documentElement, document.body].map((e) => getComputedStyle(e).backgroundColor)), ['rgba(0, 0, 0, 0)', 'rgba(0, 0, 0, 0)']);
  await p.tell(null, 'x', { type: 'what' });
}));

test('the walk-up prompt', () => withPage(async (p) => {
  await p.tell({ type: 'prompt', key: 'E', title: 'Corner Shop', line: 'See what they sell' });
  await p.shot('prompt');
  assert.match(await p.text('#prompt'), /^E\s+Corner Shop\s+See what they sell$/);
  const [x, y, w, h] = await box(p, '#prompt');
  assert.ok(Math.abs(x + w / 2 - 800) < 2 && y + h === 830, `${x} ${y} ${w} ${h}`);
  for (const [more, words] of [[{ title: 'Only a title' }, 'Only a title'], [{ line: 5 }, '5'], [{ title: null, line: 'A line' }, 'A line']]) {
    await p.tell({ type: 'prompt', key: 'E', ...more });
    assert.match(await p.text('#prompt'), new RegExp(`^E\\s+${words}$`));
    const [, ky, , kh] = await box(p, '#prompt .key'), [, ty, , th] = await box(p, '#prompt .words');
    assert.ok(Math.abs(ky + kh / 2 - ty - th / 2) <= 1, 'centred on the key');
  }
  await p.tell({ type: 'prompt' });
  assert.equal(await p.seen('#prompt'), false);
}));

test('toasts stack, five at most, the same words once', () => withPage(async (p) => {
  const all = () => p.locator('.toast').allTextContents();
  await p.tell({ type: 'toast', text: '2 x Coffee for $12.', kind: 'success' }, { type: 'toast', text: 'Elena Duarte gave you a flyer.', kind: 'info' },
    { type: 'toast', text: 'This rod is almost worn out.', kind: 'warning' }, { type: 'toast', text: "You don't have enough money.", kind: 'error' });
  await p.waitForTimeout(250);
  await p.shot('toasts');
  assert.deepEqual(await p.locator('.toast').evaluateAll((l) => l.map((t) => t.dataset.kind)), ['success', 'info', 'warning', 'error']);
  const boxes = await p.locator('.toast').evaluateAll((l) => l.map((t) => t.getBoundingClientRect()).map((b) => [b.right, b.top]));
  assert.ok(boxes.every(([r], i) => Math.round(r) === 1566 && (!i || boxes[i][1] > boxes[i - 1][1])), 'right side, newest at the bottom');
  await p.tell({ type: 'toast', text: 5 }, { type: 'toast', text: '<img src=x>' }, { type: 'toast' }, { type: 'toast', text: null });
  assert.deepEqual(await all(), ['Elena Duarte gave you a flyer.', 'This rod is almost worn out.', "You don't have enough money.", '5', '<img src=x>']);
  assert.equal(await p.locator('img').count(), 0);
  await p.tell({ type: 'clear' }, { type: 'toast', text: 'Gone soon', ms: 250 }, { type: 'toast', text: 'Stays' });
  await p.waitForTimeout(150);
  await p.tell({ type: 'toast', text: 'Gone soon', ms: 250 });
  assert.deepEqual(await all(), ['Gone soon', 'Stays'], 'not twice');
  await p.waitForTimeout(150);
  assert.deepEqual(await all(), ['Gone soon', 'Stays'], 'its time started again');
  await p.waitForTimeout(200);
  assert.deepEqual(await all(), ['Stays']);
  assert.equal(await p.evaluate(() => { const set = window.setTimeout; let ms; window.setTimeout = (f, t) => { ms = t; return set(f, t); }; dispatchEvent(new MessageEvent('message', { data: { type: 'toast', text: 'x' } })); window.setTimeout = set; return ms; }), 5000);
}));

test('a menu', () => withPage(async (p) => {
  await p.tell(SHOP);
  await p.shot('menu');
  const [x, y, w] = await box(p, '#menu');
  assert.deepEqual([x, y, w], [210, 130, 520]);
  assert.match(await p.text('#menu'), /Corner Shop\s+Cash \$500, bank \$2,500\s+Water\s+\$4[\s\S]+Phone\s+350[\s\S]+↑ ↓\s*move\s+ENTER\s*pick\s+BACKSPACE\s*close$/);
  assert.equal(await p.text('#menu .it.on b'), 'Coffee');
  assert.equal(await p.seen('#count'), false, 'it fits');
  const off = p.locator('#menu .it').nth(5);
  assert.ok(Number(await off.evaluate((e) => getComputedStyle(e).opacity)) < 0.7);
  for (const s of ['em', 'u']) assert.equal(await off.locator(s).evaluate((e) => getComputedStyle(e).color), 'rgb(255, 181, 71)', s);
  await p.evaluate(() => { window.first = document.querySelector('#menu .it'); });
  await p.tell({ type: 'at', at: 1 });
  assert.equal(await p.text('#menu .it.on b'), 'Water');
  assert.equal(await p.locator('#menu .it.on').count(), 1);
  assert.ok(await p.evaluate(() => window.first === document.querySelector('#menu .it')), 'not drawn again');
  await p.tell({ type: 'menu', title: 0, back: true, items: {} });
  assert.match(await p.text('#menu'), /^0\s+Nothing here\s+[\s\S]+BACKSPACE\s*back$/);
  await p.tell({ type: 'menu', title: 'Empty' });
  assert.match(await p.text('#menu'), /Nothing here/);
  await p.tell({ type: 'menu' });
  assert.equal(await p.seen('#menu'), false);
  await p.tell({ type: 'at', at: 2 });
  assert.equal(await p.seen('#menu'), false);
}));

test('a long menu keeps the lit row in view', () => withPage(async (p) => {
  await p.tell(LONG);
  const inView = () => p.evaluate(() => { const l = document.querySelector('#items').getBoundingClientRect(), r = document.querySelector('#menu .on').getBoundingClientRect(); return r.top >= l.top - 1 && r.bottom <= l.bottom + 1; });
  assert.ok((await box(p, '#menu'))[3] <= 640);
  assert.equal(await p.text('#count'), '1 / 24');
  for (const at of [20, 24, 3, 1]) {
    await p.tell({ type: 'at', at });
    assert.ok(await inView(), `row ${at}`);
    assert.equal(await p.text('#count'), `${at} / 24`);
  }
  await p.tell({ ...LONG, at: 18 });
  assert.ok(await inView());
  await p.shot('long_menu');
  assert.deepEqual(await spill(p), []);
}));

test('yes or no', () => withPage(async (p) => {
  await p.tell(ASK);
  await p.shot('yesno');
  assert.deepEqual((await box(p, '#form')).slice(0, 3), [565, 120, 470]);
  assert.match(await p.text('#form'), /Flyer stand\s+Take a flyer for \$5\?\s+YES\s+NO/i);
  assert.equal(await p.evaluate(() => document.activeElement.id), 'yes');
  await p.press('Enter');
  assert.deepEqual(await p.sent(), answer(1, { value: {} }));
  assert.equal(await p.seen('#form'), false);
  await p.press('Enter', 'Escape');
  assert.deepEqual(await p.sent(), [], 'only once');
  await p.tell({ ...ASK, id: 2, yes: 'Take it', no: 'Leave it', fields: {} });
  assert.match(await p.text('#form'), /TAKE IT\s+LEAVE IT/i);
  await p.press('Escape');
  assert.deepEqual(await p.sent(), answer(2, { no: true }));
  await p.tell(ASK); await p.click('#no');
  await p.tell(ASK); await p.click('#yes');
  await p.tell(ASK); await p.focus('#no'); await p.press('Enter');
  assert.deepEqual(await p.sent(), [...answer(1, { no: true }), ...answer(1, { value: {} }), ...answer(1, { no: true })]);
  await p.tell(ASK, { ...ASK, id: 9 });
  assert.deepEqual(await p.sent(), [], 'replaced without a word');
  await p.tell({ type: 'form' });
  assert.equal(await p.seen('#form'), false);
  assert.deepEqual(await p.sent(), []);
}));

test('a form with a number and a list', () => withPage(async (p) => {
  const many = () => p.inputValue('[name=many]'), pay = () => p.text('[name=pay] span');
  await p.tell(BUY);
  await p.shot('form');
  assert.deepEqual((await box(p, '#form')).slice(0, 3), [550, 170, 500]);
  assert.match(await p.text('#form'), /Coffee\s+\$6 each\s+How many[\s\S]+Pay with\s+Cash[\s\S]+OK\s+CANCEL/i);
  assert.equal(await p.evaluate(() => document.activeElement.name), 'many');
  assert.equal(await p.locator('select').count(), 0);
  await p.press('ArrowUp'); assert.equal(await many(), '3');
  await p.press('ArrowDown', 'ArrowDown', 'ArrowDown', 'ArrowDown'); assert.equal(await many(), '1', 'not under min');
  await p.click('[aria-label=More]'); assert.equal(await many(), '2');
  await p.click('[aria-label=Less]'); assert.equal(await many(), '1');
  // Out of range: put in range, say so, and wait.
  await p.fill('[name=many]', '40'); await p.click('#yes');
  assert.equal(await many(), '10');
  assert.match(await p.text('.bad:visible'), /1 to 10/);
  assert.equal(await p.locator('.bad:visible').evaluate((e) => getComputedStyle(e).color), 'rgb(255, 93, 125)');
  await p.fill('[name=many]', ''); await p.focus('#yes'); await p.press('Enter');
  assert.match(await p.text('.bad:visible'), /Needed/);
  assert.equal(await p.evaluate(() => document.activeElement.name), 'many');
  assert.deepEqual(await p.sent(), []);
  await p.fill('[name=many]', '2.6x');
  assert.equal(await many(), '2.6', 'no letters');
  // The list.
  await p.press('Tab');
  await p.press('ArrowRight'); assert.equal(await pay(), 'Bank');
  await p.press('ArrowRight'); assert.equal(await pay(), 'Voucher');
  await p.press('ArrowLeft', 'ArrowLeft'); assert.equal(await pay(), 'Cash');
  for (const open of ['Enter', 'Space']) {
    await p.press(open); assert.equal(await p.seen('.list'), true, open);
    await p.press('ArrowDown', 'Escape'); assert.equal(await p.seen('.list'), false);
    assert.equal(await pay(), 'Cash');
  }
  await p.press('Enter', 'ArrowDown', 'ArrowDown', 'Enter');
  assert.equal(await p.seen('.list'), false); assert.equal(await pay(), 'Voucher');
  await p.click('[name=pay]'); await p.click('.list >> text=Bank');
  assert.equal(await pay(), 'Bank');
  await p.click('[name=pay]'); await p.click('.list >> text=Voucher');
  assert.deepEqual(await p.sent(), [], 'still open');
  await p.click('#yes');
  assert.deepEqual(await p.sent(), answer(7, { value: { many: 3, pay: 3 } }));
  assert.equal(await p.seen('#form'), false);
}));

test('text, a box, decimals, and many fields', () => withPage(async (p) => {
  await p.tell(WHO);
  assert.equal(await p.getAttribute('[name=who]', 'placeholder'), 'Your name');
  assert.equal(await p.getAttribute('[name=who]', 'maxlength'), '200');
  await p.press('Enter');
  assert.match(await p.text('#form'), /Name\s+Needed/);
  await p.fill('[name=who]', 'Al'); await p.press('Enter');
  assert.match(await p.text('#form'), /At least 3 letters/);
  await p.fill('[name=who]', 'Alex'); await p.fill('[name=rate]', '2.5');
  await p.type('[name=note]', 'abcdefgh');
  await p.press('Tab', 'Space');
  assert.equal(await p.getAttribute('[name=ok]', 'aria-checked'), 'true');
  await p.press('Enter');
  assert.deepEqual(await p.sent(), answer('f1', { value: { who: 'Alex', note: 'abcde', ok: true, rate: 2.5 } }));
  await p.tell({ type: 'form', id: 3, title: 'Terms', fields: [{ name: 'ok', label: 'Agree', type: 'check', required: true }] });
  await p.press('Enter');
  assert.match(await p.text('.bad:visible'), /Needed/);
  await p.click('[name=ok]'); await p.press('Enter');
  assert.deepEqual(await p.sent(), answer(3, { value: { ok: true } }));
  // A number that isn't needed may stay empty, and is left out.
  await p.tell({ type: 'form', id: 5, title: 'Price', fields: [{ name: 'most', label: 'Most', type: 'number', min: 1 }] });
  await p.press('Enter');
  assert.deepEqual(await p.sent(), answer(5, { value: {} }));
  await p.tell({ type: 'form', id: 4, title: 'Lots', fields: Array.from({ length: 12 }, (_, i) => ({ name: `f${i}`, label: `Field ${i}`, required: i === 11 })) });
  assert.ok((await box(p, '#form'))[3] <= 640);
  await p.press('Enter');
  assert.equal(await p.evaluate(() => document.activeElement.name), 'f11');
  const [, y, , h] = await box(p, '[name=f11]');
  assert.ok(y > 170 && y + h < 810, 'scrolled into view');
  assert.deepEqual(await spill(p), []);
}));

test('progress, and the prompt waits for it', () => withPage(async (p) => {
  const percent = async () => Number((await p.text('#percent')).replace('%', ''));
  await p.tell({ type: 'prompt', key: 'E', title: 'Pier' }, { type: 'progress', label: 'Fishing', ms: 600, stop: true });
  assert.equal(await p.seen('#prompt'), false);
  await p.waitForTimeout(360);
  await p.shot('progress');
  const first = await percent();
  assert.ok(first > 40 && first < 100, `${first}`);
  assert.match(await p.text('#progress'), /^Fishing\s+\d+%\s+X\s*stop$/);
  await p.waitForTimeout(350);
  assert.equal(await percent(), 100);
  await p.tell({ type: 'prompt', key: 'E', title: 'New pier' });
  assert.equal(await p.seen('#prompt'), false);
  await p.tell({ type: 'progress' });
  assert.equal(await p.seen('#progress'), false);
  assert.match(await p.text('#prompt'), /New pier/);
  await p.tell({ type: 'progress', ms: 5000 });
  assert.match(await p.text('#progress'), /^\s*\d+%$/);
  assert.deepEqual(await p.sent(), []);
}));

test('the task, and clear', () => withPage(async (p) => {
  await p.tell({ type: 'task', title: 'Flyer run', text: 'Hand them out downtown', done: 2, count: 5 });
  await p.shot('task');
  assert.deepEqual((await box(p, '#task')).slice(0, 3), [34, 300, 330]);
  assert.match(await p.text('#task'), /Flyer run\s+Hand them out downtown\s+2 \/ 5/);
  await p.tell({ type: 'task', title: 'Just this', count: 0 });
  assert.equal(await p.text('#task'), 'Just this');
  await p.tell({ type: 'task' });
  assert.equal(await p.seen('#task'), false);
  await p.tell({ type: 'task', title: 'a' }, SHOP, ASK, { type: 'toast', text: 'x' }, { type: 'prompt', title: 'y' }, { type: 'progress', ms: 900 }, { type: 'clear' });
  for (const s of ['#prompt', '#menu', '#form', '#progress', '#task', '.toast']) assert.equal(await p.locator(s).isVisible(), false, s);
  assert.deepEqual(await p.sent(), []);
}));

test('a long line under a menu\'s title is shown in whole', () => withPage(async (p) => {
  const line = Array.from({ length: 40 }, (_, i) => `w${String(i).padStart(3, '0')}`).join(' ') + ' end';
  assert.equal(line.length, 203);
  await p.tell({ type: 'menu', title: 'Question 1 of 10', subtitle: line.slice(0, 200), items: [{ label: 'Yes' }, { label: 'No' }] });
  assert.deepEqual(await p.evaluate(() => { const e = document.querySelector('#menu .sub'); return [e.textContent.length, e.scrollHeight <= e.clientHeight + 1]; }), [200, true]);
  assert.deepEqual(await spill(p), []);
}));

for (const [width, height] of [[1600, 900], [1280, 720]]) {
  test(`long words and odd values stay inside at ${width}`, () => withPage(async (p) => {
    const long = 'x'.repeat(150), html = '<b id=bad>hi</b>';
    await p.tell({ type: 'menu', title: long, subtitle: html, items: [{ label: long, description: long, right: long }, { label: 7, description: null }, {}] },
      { type: 'task', title: long, text: long, done: long, count: 3 }, { type: 'toast', text: long }, { type: 'prompt', key: 'E', title: long, line: long });
    assert.deepEqual(await spill(p), []);
    await p.tell({ type: 'progress', label: long, ms: 900 },
      { type: 'form', id: 1, title: long, text: html, yes: long, fields: [{ name: 'a', label: long, default: null }, { name: 'b', type: 'select', default: long, options: [{ value: long, label: long }, { value: 1 }] }, { name: 'c', type: 'check', label: long }, { name: 'd', type: 'number' }, { name: 'e', type: 'select', options: {} }] });
    await p.click('[name=b]');
    assert.deepEqual(await spill(p), []);
    assert.doesNotMatch(await p.text('body'), /undefined|null|NaN|\[object/);
    assert.equal(await p.locator('#bad').count(), 0);
    assert.match(await p.text('#menu'), /<b id=bad>hi<\/b>/);
    await p.tell({ type: 'clear' }, SHOP, BUY, { type: 'progress', label: 'Fishing', ms: 900, stop: true });
    assert.deepEqual(await spill(p), []);
  }, { width, height }));
}

const line = (id, key, label, more) => ({ id, key, label, icon: 'search', ...more });
const COPS = ['cuff', 'uncuff', 'search', 'fine', 'licences', 'escort', 'release', 'putin', 'takeout', 'ticket', 'impound']
  .map((n, i) => line(`police/${n}`, '1234567890Q'[i], `Police ${n}`, { target: 'player', description: `About ${n}` }));
const WHEEL = { type: 'wheel', tab: 'Police', grade: 'Sergeant', duty: true, tone: 'blue', lit: 'police/fine', person: 0,
  people: [{ name: 'Marta Vega', far: '0.9 m' }, { name: 'Lena Fischer', far: '2.6 m' }],
  job: [...COPS, line('wheel/more', 'W', 'More', { icon: 'more', more: true })],
  all: ['Z', 'X', 'C', 'V'].map((k) => line(`all/${k}`, k, `Everyone ${k}`)) };
// Parts of the wheel that stick out of the window.
const out = (p) => p.evaluate(() => [...document.querySelectorAll('#w-head, #w-hub, #w-every, #w-detail, #w-foot, #wheel .row, #wheel .wedge')]
  .filter((e) => { const b = e.getBoundingClientRect(); return b.left < -1 || b.top < -1 || b.right > innerWidth + 1 || b.bottom > innerHeight + 1; }).map((e) => e.id || e.dataset.id));

test('the job wheel', () => withPage(async (p) => {
  await p.tell(WHEEL);
  await p.shot('wheel');
  assert.equal(await p.seen('#wheel'), true);
  assert.match(await p.text('#w-head'), /^Police\s+Sergeant\s+On duty$/);
  assert.match(await p.text('#w-hub'), /Police fine\s+Marta Vega\s+0\.9 m away, 1 of 2\s+Tab\s+Next: Lena Fischer\s+2\.6 m away, 2 of 2/);
  const keys = [...WHEEL.job, ...WHEEL.all].map((a) => a.key).sort();
  for (const s of ['#wheel .row .k', '#wheel .wedge text']) assert.deepEqual((await p.locator(s).allTextContents()).sort(), keys, s);
  assert.match(await p.text('#w-foot'), /Tab\s+Next person\s+Enter\s+Pick\s+Esc\s+Close/);
  assert.equal(await p.text('#w-detail'), 'About fine');
  assert.deepEqual(await p.evaluate(() => window.WHEEL.problems), []);
  assert.deepEqual([await spill(p), await out(p)], [[], []]);
  await p.tell({ ...WHEEL, person: 1 });
  assert.match(await p.text('#w-hub'), /Lena Fischer[\s\S]+2 of 2[\s\S]+Next: Marta Vega/);
}));

test('the job wheel off duty', () => withPage(async (p) => {
  await p.tell({ ...WHEEL, duty: false, how: 'Type /duty to go on duty.', job: COPS.map((a) => ({ ...a, no: 'Go on duty first.' })) });
  await p.shot('wheel_off');
  assert.match(await p.text('#w-head'), /Off duty\s+You are off duty\. Type \/duty to go on duty\./);
  assert.equal(await p.locator('#wheel .wedge.off').count(), COPS.length);
  assert.equal(await p.locator('#wheel .row.dim').count(), COPS.length);
  assert.match(await p.text('#w-detail'), /^You are off duty\. Type \/duty to go on duty\.\s+About fine$/);
  assert.deepEqual(await spill(p), []);
}));

test('the job wheel with nobody near', () => withPage(async (p) => {
  await p.tell({ ...WHEEL, people: {}, lit: 'police/cuff', job: [line('police/cuff', '1', 'Handcuff', { target: 'player', reach: 5, icon: 'nonsense', no: 'Nobody is close enough.' })] });
  assert.match(await p.text('#w-hub'), /Handcuff\s+Nobody near\s+Get within 5 m of someone/);
  assert.equal(await p.text('#w-detail'), 'Nobody is close enough.');
  assert.doesNotMatch(await p.text('#w-foot'), /Tab/);
  assert.deepEqual(await p.evaluate(() => window.WHEEL.wedges.filter((w) => !w.known).map((w) => w.id)), ['police/cuff']);
}));

test('the job wheel for everyone, and closing it', () => withPage(async (p) => {
  const only = { type: 'wheel', all: WHEEL.all, job: {} };
  await p.tell(only);
  assert.equal(await p.seen('#wheel'), true);
  assert.equal(await p.seen('#w-head'), false);
  assert.equal(await p.seen('#w-hub'), false);
  assert.equal(await p.seen('#w-detail'), false);
  await p.tell({ type: 'wheel' });
  assert.equal(await p.seen('#wheel'), false);
  await p.tell(only, { type: 'clear' });
  assert.equal(await p.seen('#wheel'), false);
}));

test('the job wheel shows markup as words', () => withPage(async (p) => {
  const bad = '<img src=x onerror=alert(1)>';
  await p.tell({ ...WHEEL, tab: bad, grade: bad, how: bad, duty: false, lit: 'a', people: [{ name: bad, far: bad }, { name: bad }],
    job: [line('a', bad, bad, { target: 'player', description: bad, no: bad, icon: bad })] });
  assert.equal(await p.locator('#wheel img').count(), 0);
  for (const s of ['#w-head h2', '#w-hub .lock b', '#wheel .row.on .t b', '#w-detail span']) assert.equal(await p.locator(s).textContent(), bad, s);
}));

test('the job wheel fits a small window', () => withPage(async (p) => {
  await p.tell(WHEEL);
  assert.deepEqual([await spill(p), await out(p)], [[], []]);
}, { width: 1280, height: 720 }));
