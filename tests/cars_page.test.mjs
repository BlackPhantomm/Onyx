// My cars in a real browser with a made-up server. Needs Playwright, not FasterMP.
// SHOTS=<folder> also saves pictures.
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || 'playwright');
const url = pathToFileURL(join(dirname(fileURLToPath(import.meta.url)), '../resources/onyx_cars/ui/index.html')).href;
const shots = process.env.SHOTS;
let browser;
before(async () => { browser = await chromium.launch(); if (shots) mkdirSync(shots, { recursive: true }); });
after(() => browser.close());

// A server clock an hour ahead of this PC: the countdown must not care.
const now = () => Math.floor(Date.now() / 1000) + 3600;
const car = (id, label, plate, more) => ({ id, name: `car_${id}`, label, plate, section: 'vans', section_label: 'Vans', owner_name: 'Dana Cole', state: 'out', locked: true, object: 100 + id, mine: true, metres: 180.4, fuel: 0.64, body: 0.86, keys: {}, ...more });
const MULE = car(1, 'Mule', 'ONX 4471', { keys: [{ holder: 9, name: 'Marcus Reed', since: now() - 2 * 86400 }] });
const PHANTOM = car(2, 'Midnight Stanier', 'PHANTOM', { section: 'custom', section_label: 'Custom', number: 1, count: 1 });
const BUFFALO = car(3, 'Coral Buffalo', 'ONX 2207', { locked: false, number: 2, count: 3, section_label: 'Custom' });
const GIVEN = car(4, 'Sabre', 'ONX 1180', { mine: false, owner_name: 'Marcus Reed', metres: 1210, keys: undefined });
const broken = (c, more) => ({ ...c, state: 'wreck', object: undefined, metres: undefined, since: now() - 1070, ready_at: now() + 2530, ready_in: 2530, takes: 3600, ...more });
const page = (cars) => ({ cars, give: 5, tow: 10, now: now(), off: false });

async function withPage({ cars = [MULE, PHANTOM, BUFFALO, GIVEN], give, width = 1600, height = 900 } = {}, fn) {
  const p = await browser.newPage({ viewport: { width, height } });
  p.setDefaultTimeout(5000);
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message));
  p.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  await p.addInitScript(() => { window.posts = []; window.fetch = async (u, o) => { window.posts.push([u, JSON.parse(o.body)]); return new Response('{}'); }; });
  await p.goto(url);
  p.tell = (m) => p.evaluate((x) => new Promise((r) => { window.postMessage(x, '*'); setTimeout(r, 40); }), m);
  p.sent = () => p.evaluate(() => window.posts.splice(0).map(([u, b]) => [u, b.name, b.data]));
  p.shot = async (name) => shots && p.screenshot({ path: join(shots, `cars_${name}.png`) });
  p.text = (s) => p.innerText(s);
  assert.equal(await p.isVisible('#stage'), false, 'hidden until the server says so');
  await p.tell({ type: 'open', data: page(cars), give, key: 'f6' });
  try { await fn(p); assert.deepEqual(errors, []); } finally { await p.close(); }
}
const button = (p, name) => p.getByRole('button', { name, exact: true });

test('the list and one car', () => withPage({}, async (p) => {
  await p.shot('main');
  const list = await p.text('#list'), one = await p.text('#car');
  assert.match(list, /\/\/ Yours\s+3 cars/i);
  assert.match(list, /Mule\s+ONX 4471\s+Locked/i); assert.match(list, /Midnight Stanier\s+PHANTOM\s+1 of 1\s+Parked/i);
  assert.match(list, /2 of 3\s+Unlocked/i); assert.match(list, /Keys you were given\s+Sabre\s+ONX 1180 · from Marcus Reed/i);
  assert.match(one, /\/\/ Vans\s+Mule\s+ONX 4471 · 180 m from you/i);
  assert.match(one, /Doors\s+Locked\s+Body\s+86%\s+Fuel\s+64%\s+Keys out\s+1/i);
  assert.match(one, /You\s+Owner\s+Marcus Reed\s+Since \w{3} \d+\s+Take back/i);
  assert.match(one, /The lock works from beside the car, not from here\./);
  await button(p, 'Show on map').click();
  assert.deepEqual(await p.sent(), [['/act', 'map', { id: 1 }]]);
}));

test('a one of one, whole and in repair', () => withPage({ cars: [PHANTOM] }, async (p) => {
  await p.shot('one_of_one');
  assert.match(await p.text('#car'), /\/\/ One of one\s+Midnight Stanier\s+PHANTOM · the only one on this server · 180 m from you\s+1 of 1/i);
  await p.tell({ type: 'data', data: page([broken(PHANTOM)]) });
  await p.shot('repair');
  assert.match(await p.text('#list'), /In repair 43 min/i);
  const one = await p.text('#car');
  assert.match(one, /In repair\s+Wrecked (today|yesterday) at \d\d:\d\d\. It isn't gone, it just needs time\./);
  assert.match(one, /Ready in\s+42:\d\d/i); assert.match(one, /comes back whole to the last place you parked it/);
  assert.doesNotMatch(one, /from beside the car|Doors/i);
  for (const [name, off] of [['Show on map', true], ['Send a tow truck', true], ['Give a key', false]]) assert.equal(await button(p, name).isDisabled(), off, name);
  const width = () => p.evaluate(() => parseFloat(document.querySelector('#done').style.width));
  const first = await p.text('#left'), done = await width();
  assert.ok(done > 29 && done < 31, `${done}`);
  await p.waitForTimeout(1600);
  assert.notEqual(await p.text('#left'), first, 'the clock runs');
  // An hour or more, a tow, and done.
  await p.tell({ type: 'data', data: page([broken(PHANTOM, { state: 'tow', ready_at: now() + 7205, takes: 7205 })]) });
  assert.match(await p.text('#car'), /Towed/); assert.match(await p.text('#left'), /^2:00:0\d$/);
  await p.tell({ type: 'data', data: page([broken(PHANTOM, { ready_at: now() - 5 })]) });
  assert.equal(await p.text('#left'), '00:00');
}));

test('a car they only have a key to', () => withPage({ cars: [GIVEN] }, async (p) => {
  await p.shot('given');
  assert.match(await p.text('#list'), /No cars/i);
  const one = await p.text('#car');
  assert.match(one, /\/\/ Marcus Reed's car\s+Sabre\s+ONX 1180 · 1\.2 km from you/i);
  assert.match(one, /You can lock it, open it and drive it\. Only the owner can give out keys or send a tow truck\./);
  assert.equal(await button(p, 'Give a key').count(), 0); assert.equal(await button(p, 'Send a tow truck').count(), 0);
  await button(p, 'Give the key back').click();
  assert.deepEqual(await p.sent(), [['/act', 'back', { id: 4 }]]);
}));

test('no cars, and an empty list as the game sends it', () => withPage({ cars: {} }, async (p) => {
  await p.shot('empty');
  assert.match(await p.text('#car'), /You don't own a car yet\s+Cars you own, and cars you were given a key to, show up here\./);
  assert.equal(await p.text('#list'), ''); assert.match(await p.text('#keys'), /^ESC\s*close$/);
  await p.keyboard.press('ArrowDown');
}));

test('giving a key', () => withPage({}, async (p) => {
  await button(p, 'Give a key').click();
  assert.deepEqual(await p.sent(), [['/act', 'near', { id: 1 }]]);
  assert.equal(await p.isVisible('#ask'), false, 'waits for who is near');
  await p.tell({ type: 'near', id: 2, list: [{ id: 5, name: 'X', metres: 1 }] });
  assert.equal(await p.isVisible('#ask'), false, 'an answer about another car');
  await p.tell({ type: 'near', id: 1, list: {} });
  await p.shot('give_nobody');
  assert.match(await p.text('#ask'), /Mule · ONX 4471\s+Give a key to who\?\s+Nobody is close enough\. Stand within 5 m of each other\./i);
  await button(p, 'Look again').click();
  assert.deepEqual(await p.sent(), [['/act', 'near', { id: 1 }]]);
  await p.tell({ type: 'near', id: 1, list: [{ id: 5, name: 'Dana <b>Cole', metres: 2.1 }, { id: 6, name: 'Bob Reed', metres: 4 }] });
  await p.shot('give');
  assert.match(await p.text('#ask'), /Dana <b>Cole\s+2 m\s+Bob Reed\s+4 m\s+Only people standing within 5 m are listed\./i);
  await p.keyboard.press('ArrowDown');
  await p.tell({ type: 'data', data: page([MULE, PHANTOM]) });
  assert.equal(await p.isVisible('#ask'), true, 'news does not close the question');
  await button(p, 'Give the key').click();
  assert.deepEqual(await p.sent(), [['/act', 'give', { id: 1, to: 6 }]]);
  assert.equal(await p.isVisible('#ask'), false);
  await p.tell({ type: 'near', id: 1, list: [{ id: 5, name: 'Late', metres: 1 }] });
  assert.equal(await p.isVisible('#ask'), false, 'a late answer');
}));

test('Left Alt, Give a key: the page opens on that car', () => withPage({ give: 3 }, async (p) => {
  assert.match(await p.text('#car'), /Coral Buffalo/);
  assert.deepEqual(await p.sent(), [['/act', 'near', { id: 3 }]]);
  await p.tell({ type: 'near', id: 3, list: [{ id: 5, name: 'Dana Cole', metres: 2 }] });
  await button(p, 'Give the key').click();
  assert.deepEqual(await p.sent(), [['/act', 'give', { id: 3, to: 5 }]]);
}));

test('taking a key back and the tow truck', () => withPage({}, async (p) => {
  await p.getByRole('button', { name: 'Take back the key from Marcus Reed' }).click();
  await p.shot('take');
  assert.match(await p.text('#ask'), /Take the key back from Marcus Reed\?\s+They can't open or drive it any more\. If they are driving it now/);
  await button(p, 'Cancel').click(); assert.deepEqual(await p.sent(), []);
  await p.getByRole('button', { name: 'Take back the key from Marcus Reed' }).click();
  await button(p, 'Take it back').click();
  assert.deepEqual(await p.sent(), [['/act', 'take', { id: 1, holder: 9 }]]);
  await button(p, 'Send a tow truck').click();
  await p.shot('tow');
  assert.match(await p.text('#ask'), /It goes to the repair shop for 10 minutes, then comes back whole[^]*Not while someone is in it\./);
  await p.keyboard.press('Escape'); assert.equal(await p.isVisible('#ask'), false); assert.deepEqual(await p.sent(), []);
  await button(p, 'Send a tow truck').click(); await button(p, 'Send it').click();
  assert.deepEqual(await p.sent(), [['/act', 'tow', { id: 1 }]]);
  await button(p, 'Send a tow truck').click();
  await p.tell({ type: 'data', data: page([PHANTOM]) });
  assert.equal(await p.isVisible('#ask'), false, 'the car is gone, so is its question');
}));

test('keys, closing, and news that keeps the place', () => withPage({}, async (p) => {
  await p.keyboard.press('ArrowDown'); assert.match(await p.text('#car'), /Midnight/);
  await p.keyboard.press('ArrowUp'); await p.keyboard.press('ArrowUp'); assert.match(await p.text('#car'), /Sabre/);
  await p.locator('#list .row', { hasText: 'Buffalo' }).click();
  await p.tell({ type: 'data', data: page([GIVEN, BUFFALO, MULE]) });
  assert.match(await p.text('#car'), /Coral Buffalo/);
  assert.match(await p.evaluate(() => document.activeElement.textContent), /Coral Buffalo/);
  await p.keyboard.press('Escape'); await p.keyboard.press('F6'); await p.getByRole('button', { name: 'Close' }).click();
  assert.deepEqual((await p.sent()).map((x) => x[1]), ['close', 'close', 'close']);
  await p.tell({ type: 'close' });
  assert.equal(await p.isVisible('#stage'), false);
  await p.keyboard.press('F6'); await p.tell({ type: 'data', data: page([MULE]) });
  assert.deepEqual(await p.sent(), []); assert.equal(await p.isVisible('#stage'), false);
}));

test('the notices, with the page closed too', () => withPage({}, async (p) => {
  await p.tell({ type: 'close' });
  await p.tell({ type: 'say', tone: 'ok', text: 'Mule locked.' });
  await p.waitForTimeout(250); await p.shot('notice');
  assert.equal(await p.text('#toasts'), 'Mule locked.');
  await p.tell({ type: 'say', tone: 'bad', text: '<img src=x>' });
  assert.deepEqual(await p.locator('.toast').allTextContents(), ['Mule locked.', '<img src=x>'], 'under each other, and only as text');
  assert.equal(await p.locator('.toast.rose').count(), 1);
  // What happened while they were away comes all at once.
  for (const n of [1, 2, 3, 4]) await p.tell({ type: 'say', tone: 'warn', text: `Your car ${n} was towed while you were away.` });
  await p.tell({ type: 'prompt', key: 'E', text: 'Put the Mule away' });
  await p.waitForTimeout(250); await p.shot('notices');
  assert.deepEqual((await p.locator('.toast').allTextContents()).map((t) => t.match(/car (\d)/)?.[1]), ['1', '2', '3', '4'], 'four at most, the oldest goes');
  const boxes = await p.locator('.toast').evaluateAll((l) => l.map((t) => t.getBoundingClientRect()).map((b) => [b.top, b.bottom]));
  boxes.slice(1).forEach(([top], i) => assert.ok(top >= boxes[i][1], 'none covers another'));
  assert.ok((await p.locator('#prompt b').boundingBox()).y >= boxes[3][1], 'nor the key to press');
}));

test('many cars, long names, small windows', () => withPage({ width: 1024, height: 576,
  cars: Array.from({ length: 14 }, (_, i) => car(i + 1, i ? `Car ${i}` : 'A very long name for a car that somebody made and nobody shortened in time', `ONX ${1000 + i}`, {
    keys: Array.from({ length: 20 }, (_, k) => ({ holder: k + 1, name: `Holder ${k}`, since: now() })) })) }, async (p) => {
  await p.shot('many');
  for (const s of ['#list', '#car']) {
    const b = await p.evaluate((q) => { const e = document.querySelector(q), r = e.getBoundingClientRect(); return [r.top, innerHeight - r.bottom, e.scrollWidth - e.clientWidth]; }, s);
    assert.ok(b[0] > 0 && b[1] > 0 && b[2] <= 0, `${s} ${b}`);
  }
  await p.evaluate(() => { document.querySelector('#car').scrollTop = 200; });
  await p.tell({ type: 'data', data: page([car(1, 'Mule', 'ONX 1', { keys: Array.from({ length: 20 }, (_, k) => ({ holder: k + 1, name: 'x', since: now() })) })]) });
  assert.equal(await p.evaluate(() => document.querySelector('#car').scrollTop), 200);
}));

test('nonsense from outside does no harm', () => withPage({}, async (p) => {
  for (const m of [null, 5, {}, { type: 'open' }, { type: 'data', data: { cars: 'x' } }, { type: 'near', id: 1 }, { type: 'say' }]) await p.tell(m);
  assert.match(await p.text('#car'), /You don't own a car yet/);
}));

// ------------------------------------------------------------- garages
const at = (view, garage, more) => ({ towing: true, tow_after: 10, price: 250, cash: 500, bank: 100, view, garage, ...more });
const HARBOR = { id: 1, name: 'Harbor Garage' }, LOT = { id: 9, name: 'Impound lot' };
const stored = (c, more) => ({ ...c, state: 'garage', object: undefined, garage: 1, garage_name: 'Harbor Garage', since: now() - 600, metres: 3, ...more });
const towed = (c, more) => ({ ...c, state: 'impound', object: undefined, garage: 9, garage_name: 'Impound lot', since: now() - 600, metres: 900, ...more });
const NORTH = stored(BUFFALO, { garage: 2, garage_name: 'North Garage', metres: 2400 });
const show = (p, cars, more) => p.tell({ type: 'open', data: { ...page(cars), ...more }, key: 'f6' });

test('at a garage: what is in here first, and pulled out', () => withPage({}, async (p) => {
  await show(p, [NORTH, towed(PHANTOM), stored(MULE), stored(GIVEN)], at('garage', HARBOR));
  await p.shot('garage');
  const list = await p.text('#list'), one = await p.text('#car');
  assert.match(list, /You are at\s+Harbor Garage\s+Mule\s+ONX 4471\s+Here\s+Sabre\s+ONX 1180 · Marcus Reed's\s+Here\s+\/\/ Somewhere else\s+Coral Buffalo\s+ONX 2207\s+2 of 3\s+North Garage\s+Midnight Stanier\s+PHANTOM\s+1 of 1\s+Impounded/i);
  assert.match(one, /Parked here\s+Mule\s+ONX 4471 · put away (today|yesterday) at \d\d:\d\d\s+Fuel\s+64%\s+Parked in\s+Harbor Garage\s+Keys out\s+1/i);
  assert.match(one, /It comes out on the free spot outside, unlocked\.\s+Once it sits empty outside a garage for 10 minutes, it gets towed\./);
  assert.match(await p.text('#keys'), /ENTER\s*pull it out/i);
  await button(p, 'Pull it out').click();
  assert.deepEqual(await p.sent(), [['/act', 'out', { id: 1 }]]);
  await p.locator('#car').click({ position: { x: 5, y: 5 } });
  await p.keyboard.press('ArrowDown'); assert.match(await p.text('#car'), /Sabre/i);
  await p.evaluate(() => document.activeElement?.blur()); await p.keyboard.press('Enter');
  assert.deepEqual(await p.sent(), [['/act', 'out', { id: 4 }]]);
  await p.keyboard.press('ArrowDown');
  await p.shot('garage_elsewhere');
  assert.match(await p.text('#car'), /It's in North Garage\s+2\.4 km from here\. You have to go there to pull it out\./i);
  assert.equal(await button(p, 'Pull it out').isDisabled(), true);
  await p.keyboard.press('Enter'); assert.deepEqual(await p.sent(), [], 'not from here');
  await button(p, 'Show North Garage on the map').click();
  assert.deepEqual(await p.sent(), [['/act', 'map', { id: 3 }]]);
  await p.tell({ type: 'close' }); await p.sent();
  await show(p, [NORTH], at('garage', HARBOR));
  await p.shot('garage_empty');
  assert.match(await p.text('#car'), /Nothing of yours is in here\s+Drive a car you own, or have a key to, onto the garage spot to put it away\. F6 shows/i);
}));

test('at the impound lot: paying', () => withPage({}, async (p) => {
  await show(p, [stored(MULE), towed(PHANTOM), towed(GIVEN)], at('impound', LOT));
  await p.shot('impound');
  assert.match(await p.text('#list'), /Impound lot\s+Midnight Stanier\s+PHANTOM\s+1 of 1\s+\$250/i);
  const one = await p.text('#car');
  assert.match(one, /Impounded\s+Midnight Stanier\s+PHANTOM · towed (today|yesterday)/i);
  assert.match(one, /Left out for 10 minutes[\s\S]*To pay\s+\$250[\s\S]*Your cash\s+\$500\s+Your bank\s+\$100/i);
  assert.equal(await button(p, 'Pay from the bank').isDisabled(), true);
  await button(p, 'Pay with cash').click();
  assert.deepEqual(await p.sent(), [['/act', 'pay', { id: 2, account: 'cash' }]]);
  await p.locator('.row', { hasText: 'Sabre' }).click();
  assert.equal(await button(p, 'Pay with cash').count(), 0, 'only its owner');
  assert.match(await p.text('#car'), /Only the owner can get a car out/);
  await p.tell({ type: 'close' });
  await show(p, [towed(MULE)], at('impound', LOT, { cash: 5, bank: 6 }));
  await p.shot('impound_broke');
  assert.equal(await button(p, 'Pay with cash').isDisabled(), true);
  assert.match(await p.text('#car'), /You don't have \$250 in cash or in the bank\. The car waits here\./);
}));

test('My cars: the tow truck, garages and the lot', () => withPage({}, async (p) => {
  await show(p, [{ ...MULE, tow_in: 372 }, NORTH, towed(PHANTOM), stored(GIVEN)], at('cars'));
  await p.shot('towed_in');
  assert.match(await p.text('#list'), /Towed in 7 min[\s\S]*North Garage[\s\S]*Impounded/i);
  assert.match(await p.text('#car'), /Sitting empty\s+Drive it, or put it in a garage, before the tow truck comes\.\s+Towed in\s+06:1[12]/i);
  const clock = await p.text('#left'); await p.waitForTimeout(1600); assert.notEqual(await p.text('#left'), clock);
  await button(p, 'Send a tow truck').click();
  await p.shot('tow_lot');
  assert.match(await p.text('#ask'), /It goes straight to the impound lot, and you get it back there for \$250\./);
  await p.keyboard.press('Escape');
  await p.locator('.row', { hasText: 'Coral' }).click(); await p.shot('in_garage');
  assert.match(await p.text('#car'), /In North Garage\s+Go there to pull it out\./i);
  assert.equal(await button(p, 'Send a tow truck').isDisabled(), true);
  await button(p, 'Show the garage').click(); assert.deepEqual(await p.sent(), [['/act', 'map', { id: 3 }]]);
  await p.locator('.row', { hasText: 'Stanier' }).click(); await p.shot('impounded');
  assert.match(await p.text('#car'), /Towed (today|yesterday) at \d\d:\d\d\. Go to the impound lot to get it back\.\s+\$250/i);
  assert.equal(await button(p, 'Show the impound lot').isEnabled(), true);
  await p.locator('.row', { hasText: 'Sabre' }).click(); await p.shot('given_garage');
  assert.match(await p.text('#car'), /In Harbor Garage/i);
  await show(p, [broken(PHANTOM)], at('cars'));
  assert.match(await p.text('#car'), /comes back whole, in its garage\./);
}));

test('the key to press', () => withPage({}, async (p) => {
  await p.tell({ type: 'close' });
  await p.tell({ type: 'prompt', key: 'E', text: 'Put the Mule away' }); await p.shot('prompt');
  assert.match(await p.text('#prompt'), /E\s*Put the Mule away/);
  await p.tell({ type: 'prompt' }); assert.equal(await p.isVisible('#prompt'), false);
}));
