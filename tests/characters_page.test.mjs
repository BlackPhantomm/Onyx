// The page where players pick their character, in a real browser with a made-up
// server. Needs Playwright, not FasterMP. SHOTS=<folder> also saves pictures.
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || 'playwright');
const url = pathToFileURL(join(dirname(fileURLToPath(import.meta.url)), '../resources/onyx_characters/ui/index.html')).href;
const shots = process.env.SHOTS;
let browser;
before(async () => { browser = await chromium.launch(); if (shots) mkdirSync(shots, { recursive: true }); });
after(() => browser.close());

const now = () => Date.now() / 1000;
const person = (id, slot, first, last, more) => ({ id, slot, first, last, name: `${first} ${last}`, birth: '1994-03-12', created: now() - 9e6, played: now() - 3 * 86400, money: { cash: 860, bank: 14350 },
  job: { name: 'police', label: 'Police', hasDuty: true, grade: { level: 2, label: 'Sergeant' } }, ...more });
const MARCUS = person(17, 1, 'Marcus', 'Vale', { gang: { name: 'vipers', label: 'Vipers', section: 'Gangs', grade: { level: 3, label: 'Leader', boss: true } } });
const ELENA = person(42, 2, 'Elena', 'Duarte', { birth: '2001-11-30', played: now() - 3600, money: { cash: 2310, bank: 480 }, job: { name: 'unemployed', label: 'Unemployed', hasDuty: false, grade: { level: 0, label: 'None' } } });
const RULES = { on: true, slots: 3, youngest: 18, oldest: 90, canDelete: true };
const COLOURS = { teal: '#2ee6c8', amber: '#ffb547', rose: '#ff5d7d' };

async function withPage({ list = [MARCUS, ELENA], rules = RULES, width = 1600, height = 900, scale = 1 } = {}, fn) {
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: scale });
  page.setDefaultTimeout(5000);
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  await page.addInitScript(() => { window.posts = []; window.fetch = async (u, o) => { window.posts.push([u, JSON.parse(o.body)]); return new Response('{}'); }; });
  await page.goto(url);
  page.tell = (m) => page.evaluate((x) => new Promise((r) => { window.postMessage(x, '*'); setTimeout(r, 40); }), m);
  page.sent = () => page.evaluate(() => window.posts.splice(0).map(([u, b]) => [u, b.name, b.data]));
  page.open = (l) => page.tell({ type: 'open', data: { list: l, rules, title: 'ONYX', colours: COLOURS } });
  await page.open(list);
  try { await fn(page); assert.deepEqual(errors, []); } finally { await page.close(); }
}
const fill = async (p, first, last, d, m, y) => { for (const [k, v] of Object.entries({ first, last, d, m, y })) await p.fill(`#ask [name=${k}]`, v); };

test('hidden until the server says so, and after', () => withPage({}, async (p) => {
  assert.equal(await p.isVisible('#stage'), true);
  await p.tell({ type: 'close' });
  assert.equal(await p.isVisible('#stage'), false); assert.equal(await p.isVisible('#map'), false);
}));

test('cards, and picking one with the mouse and the keys', () => withPage({}, async (p) => {
  assert.equal(await p.locator('.card').count(), 3); assert.equal(await p.locator('.card.new').count(), 1);
  assert.match(await p.innerText('.card >> nth=0'), /Marcus Vale[\s\S]*12 Mar 1994[\s\S]*Police, Sergeant[\s\S]*\$860[\s\S]*\$14,350[\s\S]*3 days ago/);
  assert.match(await p.innerText('.card >> nth=1'), /Unemployed\n/);
  assert.match(await p.innerText('.card.on'), /Elena/, 'the last one played is chosen');
  await p.mouse.move(2, 2);
  await p.keyboard.press('Enter'); assert.deepEqual(await p.sent(), [['/act', 'pick', { id: 42 }]]);
  assert.equal(await p.isVisible('#wait'), true);
  await p.keyboard.press('Enter'); assert.deepEqual(await p.sent(), [], 'not twice');
  await p.tell({ type: 'refused', text: "That character can't be loaded." });
  assert.equal(await p.isVisible('#wait'), false); assert.match(await p.innerText('.toast'), /can't be loaded/);
  await p.keyboard.press('ArrowLeft'); await p.keyboard.press('Enter'); assert.deepEqual(await p.sent(), [['/act', 'pick', { id: 17 }]]);
  await p.open([MARCUS, ELENA]);
  await p.click('.card >> nth=1 >> .btn'); assert.deepEqual(await p.sent(), [['/act', 'pick', { id: 42 }]]);
}));

test('the gang is a row after Work, only for who has one', () => withPage({}, async (p) => {
  assert.match(await p.innerText('.card >> nth=0'), /Work\s+Police, Sergeant\s+Gang\s+Vipers, Leader\s+Cash/);
  assert.doesNotMatch(await p.innerText('.card >> nth=1'), /Gang/);
}));

test('a new one: what is missing is said, and the server has the last word', () => withPage({}, async (p) => {
  await p.click('.card.new');
  const go = () => p.click('#ask [type=submit]'), bad = () => p.innerText('#ask .bad');
  await go(); assert.match(await bad(), /first name/);
  await fill(p, 'Jo', '', '', '', ''); await go(); assert.match(await bad(), /last name/);
  await fill(p, 'Jo', 'Reyes', '1', 'x', '95'); assert.equal(await p.inputValue('[name=m]'), '', 'only digits');
  await go(); assert.match(await bad(), /month/);
  await fill(p, 'Jo', 'Reyes', '1', '2', '95'); await go(); assert.match(await bad(), /4 digits/);
  assert.deepEqual(await p.sent(), []);
  await p.click('[name=d]'); await p.fill('[name=d]', ''); await p.keyboard.type('01021995'); assert.equal(await p.inputValue('[name=y]'), '1995', 'goes on by itself');
  await p.keyboard.press('Enter');
  assert.deepEqual(await p.sent(), [['/act', 'create', { first: 'Jo', last: 'Reyes', birth: '1995-02-01', slot: 3 }]]);
  await p.open([MARCUS, ELENA]); await p.tell({ type: 'refused', text: 'A name has 2 to 20 letters.' });
  assert.match(await bad(), /2 to 20/); assert.equal(await p.inputValue('[name=first]'), 'Jo', 'what was typed stays');
  await p.click('[name=y]'); await p.keyboard.press('Enter'); await p.sent();
  await p.open([MARCUS, ELENA, person(60, 3, 'Jo', 'Reyes', { played: 0, money: undefined, job: undefined })]); await p.tell({ type: 'made', id: 60 });
  assert.equal(await p.isVisible('#ask'), false); assert.match(await p.innerText('.card.on'), /Jo Reyes[\s\S]*New here[\s\S]*Never/);
  assert.equal(await p.locator('.card.new').count(), 0);
}));

test('deleting asks for the last name', () => withPage({}, async (p) => {
  await p.click('[title="Delete Marcus Vale"]');
  assert.equal(await p.isDisabled('#ask [type=submit]'), true);
  await p.keyboard.type('val'); await p.keyboard.press('Enter'); assert.deepEqual(await p.sent(), []);
  await p.keyboard.type('E'); await p.click('#ask [type=submit]'); assert.deepEqual(await p.sent(), [['/act', 'delete', { id: 17 }]]);
  await p.open({}); assert.equal(await p.locator('.card.new').count(), 3, 'an empty list comes as {}');
  await p.click('.card.new >> nth=0'); await p.keyboard.press('Escape'); assert.equal(await p.isVisible('#ask'), false); assert.equal(await p.isVisible('#stage'), true, 'never closes itself');
}));

test('no deleting when it is off, and more cards than slots', () => withPage({ list: [MARCUS, person(5, 5, 'Old', 'Timer')], rules: { ...RULES, slots: 1, canDelete: false } }, async (p) => {
  assert.equal(await p.locator('.bin').count(), 0); assert.equal(await p.locator('.card').count(), 2); assert.equal(await p.locator('.card.new').count(), 0);
}));

test('names are text, never code', () => withPage({ list: [person(1, 1, '<img src=x onerror=alert(1)>', '<b>x</b>')] }, async (p) => {
  assert.equal(await p.locator('.card img, .card b b').count(), 0); assert.match(await p.innerText('h3'), /<img/);
}));

const LONG = person(99999, 3, 'Maximiliano-Alejandr', 'Featherstonehaugh Wo', { money: { cash: 1e12, bank: 1e12 }, job: { label: 'Something Quite Long Here', hasDuty: true, grade: { label: 'Senior Vice Chief' } }, gang: { label: 'The Longest Gang Name Around', grade: { label: 'Second In Command' } } });
for (const [width, height] of [[1280, 720], [1920, 1080], [3440, 1440], [1024, 768]]) {
  test(`everything fits on ${width}x${height}`, () => withPage({ width, height, list: [MARCUS, ELENA, LONG] }, async (p) => {
    const out = () => p.evaluate(() => [...document.querySelectorAll('#stage *')].filter((e) => { const r = e.getBoundingClientRect(); return e.checkVisibility() && !e.closest('svg, #ask, .fr') && r.width && (r.left < -1 || r.top < -1 || r.right > innerWidth + 1 || r.bottom > innerHeight + 1); }).map((e) => e.className || e.tagName));
    await p.waitForTimeout(800); assert.deepEqual(await out(), []);
    assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('.card, .id')].filter((e) => e.scrollHeight > e.clientHeight + 1).map((e) => e.className)), []);
  }));
}
test('eight slots scroll', () => withPage({ rules: { ...RULES, slots: 8 } }, async (p) => {
  await p.mouse.move(2, 2); for (let i = 0; i < 6; i++) await p.keyboard.press('ArrowRight');
  await p.waitForTimeout(600); const box = await p.locator('.card.on').boundingBox(); assert.ok(box.x >= 0 && box.x + box.width <= 1600, JSON.stringify(box));
}));

test('pictures', { skip: !shots }, () => withPage({ scale: 2 }, async (p) => {
  const shot = async (name) => { await p.waitForTimeout(700); await p.screenshot({ path: join(shots, name + '.png') }); };
  await p.mouse.move(2, 2); await shot('c1-cards');
  await p.click('.card.new'); await fill(p, 'Jo', 'Reyes', '01', '02', '1995'); await shot('c2-new'); await p.keyboard.press('Escape');
  await p.click('[title="Delete Marcus Vale"]'); await shot('c3-delete');
}));
