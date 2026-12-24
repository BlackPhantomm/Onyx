// The HUD in a real browser with a made-up game. Needs Playwright, not FasterMP.
// SHOTS=<folder> also saves pictures.
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || 'playwright');
const url = pathToFileURL(join(dirname(fileURLToPath(import.meta.url)), '../resources/onyx_hud/ui/index.html')).href;
const shots = process.env.SHOTS;
let browser;
before(async () => { browser = await chromium.launch(); if (shots) mkdirSync(shots, { recursive: true }); });
after(() => browser.close());

const SETUP = { type: 'setup', units: 'mph', look: 'Onyx', logo: '', without: {} };
const FOOT = { mode: 'foot', health: 86, armor: 55, stamina: 70, heading: 38, talk: false, radio: false, street: 'Ocean Drive', cross: '5th Street', way: { bearing: 74, metres: 1290 },
  money: { cash: 2310, bank: 14350 }, job: { name: 'police', label: 'Police', hasDuty: true, onDuty: true, grade: { level: 2, label: 'Sergeant' } } };
const CAR = { mode: 'car', speed: 40, engine: true, fuel: 0.62, body: 0.9, locked: true };
const MODES = ['foot', 'car', 'bike', 'air', 'boat'];

async function withPage({ width = 1600, height = 900, setup = SETUP, game = FOOT, show = true } = {}, fn) {
  const p = await browser.newPage({ viewport: { width, height } });
  p.setDefaultTimeout(5000);
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message));
  p.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  await p.addInitScript(() => { window.posts = []; window.fetch = async (u, o) => { window.posts.push([u, JSON.parse(o.body)]); return new Response('{}'); }; });
  await p.goto(url);
  p.tell = (m, ms = 60) => p.evaluate(([x, t]) => new Promise((r) => { window.postMessage(x, '*'); setTimeout(r, t); }), [m, ms]);
  p.game = (values, ms = 900) => p.tell({ type: 'set', values }, ms);
  p.sent = () => p.evaluate(() => window.posts.splice(0).map(([u, b]) => [u, b.name, b.data]));
  p.there = () => p.evaluate(() => [...document.querySelectorAll('.pc:not(.off)')].map((e) => e.dataset.piece));
  p.word = (piece, name) => p.evaluate(([i, n]) => document.querySelector(`[data-piece=${i}] [data-t="${n}"]`)?.textContent, [piece, name]);
  p.shot = async (name) => shots && p.screenshot({ path: join(shots, `hud_${name}.png`) });
  assert.equal(await p.isVisible('#stage'), false, 'hidden until the game says so');
  await p.tell(setup);
  await p.game(game, 30);
  if (show) await p.tell({ type: 'show', on: true }, 900);
  try {
    await fn(p);
    assert.deepEqual(errors, []);
  } finally {
    await p.close();
  }
}
// A street at night, so that a picture shows it the way a player would see it.
const night = (p) => p.addStyleTag({ content: 'html{background:linear-gradient(#0a1030,#46295c 38%,#d9685a 50%,#2a1a30 51%,#07080e)!important}' });

test('on foot: health, armor, money, job, street and the way there', () => withPage({}, async (p) => {
  await night(p); await p.shot('foot');
  assert.deepEqual((await p.there()).sort(), ['compass', 'logo', 'money', 'status', 'voice']);
  assert.equal(await p.word('status', 'health'), '86');
  assert.equal(await p.word('status', 'armor'), '55');
  assert.equal(await p.word('money', 'cash'), '$2,310');
  assert.equal(await p.word('money', 'bank'), 'Bank $14,350');
  assert.equal(await p.word('money', 'job'), 'Police, Sergeant');
  assert.equal(await p.word('compass', 'street'), 'Ocean Drive / 5th Street');
  assert.equal(await p.word('compass', 'far'), '0.8 mi');
  await p.game({ job: { ...FOOT.job, onDuty: false }, way: false, cross: false, money: { cash: -5, bank: 0 } });
  assert.equal(await p.word('money', 'job'), 'Police, Sergeant (off duty)');
  assert.equal(await p.word('money', 'cash'), '-$5');
  assert.equal(await p.word('compass', 'far'), '');
  assert.equal(await p.word('compass', 'street'), 'Ocean Drive');
  await p.game({ money: false, job: false });
  assert.equal(await p.word('money', 'cash'), '');
  assert.equal(await p.word('money', 'bank'), undefined, 'no line for what is not known');
}));

test('each vehicle has its own gauge', () => withPage({}, async (p) => {
  await night(p);
  await p.game(CAR); await p.shot('car');
  assert.ok((await p.there()).includes('speed') && !(await p.there()).includes('bike'));
  assert.equal(await p.word('speed', 'speed'), '89');
  const lamp = (n) => p.getAttribute(`[data-piece=speed] [data-lamp=${n}]`, 'opacity');
  assert.deepEqual([await lamp('lock'), await lamp('engine')], ['1', '1']);
  await p.game({ engine: false, locked: false, fuel: 0.1, body: false });
  assert.deepEqual([await lamp('lock'), await lamp('engine')], ['.28', '.28']);
  assert.equal(await p.getAttribute('[data-piece=speed] [data-v=fuel]', 'stroke'), '#ffb547', 'low fuel is amber');
  assert.equal(await p.evaluate(() => document.querySelector('[data-piece=speed] [data-if=body]').style.visibility), 'hidden');
  await p.game({ mode: 'bike', speed: 20, roll: 20, pitch: 0 }); await p.shot('bike');
  assert.ok((await p.there()).includes('bike') && !(await p.there()).includes('speed'));
  await p.game({ mode: 'boat', speed: 10, depth: 3, roll: false, pitch: false }); await p.shot('boat');
  assert.equal(await p.word('boat', 'knots'), '19');
  assert.equal(await p.word('depth', 'depth'), '10');
  await p.game({ depth: false });
  assert.ok(!(await p.there()).includes('depth'), 'the sea bed is too far to know');
  await p.game({ mode: 'air', speed: 50, alt: 200, over: 100, fuel: 0.5 }); await p.shot('air_flat');
  assert.deepEqual([await p.word('flight', 'air'), await p.word('flight', 'alt'), await p.word('flight', 'over'), await p.word('flight', 'tank')], ['97', '656', '328', 'Fuel 50%']);
  const seen = (s) => p.evaluate((x) => document.querySelector(`[data-piece=flight] [data-if=${x}]`).style.visibility !== 'hidden', s);
  assert.deepEqual([await seen('tilt'), await seen('flat')], [false, true], 'no made-up horizon');
  await p.game({ roll: -9, pitch: 4 }); await p.shot('air');
  assert.deepEqual([await seen('tilt'), await seen('flat')], [true, false]);
  assert.equal(await p.word('flight', 'ground'), '328 to ground');
}));

test('metric, another look, own logo and pieces nobody gets', () => withPage({ setup: { ...SETUP, units: 'kmh', look: 'Heavy', without: { money: true }, logo: '../x.png' }, game: { ...FOOT, ...CAR } }, async (p) => {
  await night(p); await p.shot('heavy');
  assert.equal(await p.word('speed', 'speed'), '144');
  assert.equal(await p.word('compass', 'far'), '1.3 km');
  assert.ok(!(await p.there()).includes('money'));
  assert.equal(await p.locator('image').count(), 0, 'a logo is a file next to the page');
  assert.equal(await p.getAttribute('[data-piece=speed] [data-v=dial]', 'stroke'), '#ffb547');
}));

test('other scripts: a bar, a light, a line, and gone again', () => withPage({ game: { ...FOOT, ...CAR } }, async (p) => {
  await night(p);
  await p.tell({ type: 'values', values: { food: { value: 62 }, thirst: { value: 40 }, oxygen: { value: 90, label: 'Oxygen', icon: 'lungs', color: '#88ccff' }, seatbelt: { value: true }, credit: { value: '712' }, voice_range: { value: 2 } } }, 900);
  await p.shot('scripts');
  assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('[data-piece=status] [data-v^="m."]')].map((e) => e.dataset.v)), ['m.food', 'm.thirst', 'm.stamina', 'm.oxygen']);
  assert.equal(await p.getAttribute('[data-lamp=seatbelt]', 'opacity'), '1');
  assert.equal(await p.word('money', 'x.credit'), 'Credit 712');
  assert.deepEqual(await p.evaluate(() => [...document.querySelectorAll('[data-range]')].map((e) => e.getAttribute('stroke-opacity'))), ['1', '1', '.25']);
  await p.tell({ type: 'value', name: 'food' });
  await p.tell({ type: 'value', name: 'seatbelt', value: { value: false } });
  await p.tell({ type: 'value', name: 'note', value: { value: '<img src=x onerror=boom()>', label: '<b>' } });
  assert.equal(await p.locator('[data-v="m.food"]').count(), 0);
  assert.equal(await p.getAttribute('[data-lamp=seatbelt]', 'opacity'), '.28');
  assert.equal(await p.locator('img').count(), 0);
  assert.equal(await p.word('money', 'x.note'), '<b> <img src=x onerror=boom()>');
}));

test('it sleeps while nothing moves', () => withPage({}, async (p) => {
  const frames = () => p.evaluate(() => new Promise((r) => { const real = requestAnimationFrame; let n = 0; window.requestAnimationFrame = (f) => { n++; return real(f); }; setTimeout(() => { window.requestAnimationFrame = real; r(n); }, 400); }));
  assert.equal(await frames(), 0);
  await p.game({ talk: true }, 50);
  assert.ok(await frames() > 5, 'the bars move while talking');
  await p.game({ talk: false }, 100);
  assert.equal(await frames(), 0);
  await p.game({ heading: 359 }); await p.game({ heading: 1 }, 40);
  const at = await p.evaluate(() => +document.querySelector('[data-strip]').getAttribute('transform').match(/-?[\d.]+/)[0]);
  assert.ok(at < -1070 || at > -10, `goes past north the short way, ${at}`);
}));

test('the editor: drag, shape, color, undo, and what is saved', () => withPage({}, async (p) => {
  await night(p);
  await p.tell({ type: 'edit', on: true }, 500); await p.shot('editor');
  assert.equal(await p.getAttribute('.pc.sel', 'data-piece'), 'status');
  await p.click('#modes >> text=Car'); await p.waitForTimeout(700); await p.shot('editor_car');
  const box = async (i) => p.locator(`[data-piece=${i}]`).boundingBox();
  const was = await box('speed');
  await p.mouse.move(was.x + was.width / 2, was.y + was.height / 2);
  await p.mouse.down(); await p.mouse.move(820, 300, { steps: 6 });
  assert.ok(await p.evaluate(() => document.querySelector('#panel').classList.contains('away')), 'the panel is out of the way');
  await p.mouse.move(803, 300); await p.mouse.up();
  let is = await box('speed');
  assert.ok(Math.abs(is.x + is.width / 2 - 800) < 1, 'snaps to the middle');
  await p.waitForTimeout(500);
  let saved = (await p.sent()).at(-1);
  assert.deepEqual([saved[0], saved[1], saved[2].layout.speed.x], ['/act', 'save', 0.5]);
  await p.click('#panel >> text=Cut corner');
  await p.click('[aria-label=Pink]');
  assert.equal(await p.getAttribute('[data-piece=speed] [data-v=dial]', 'stroke'), '#ff4fa3');
  await p.click('#panel >> text=Use color on everything');
  assert.equal(await p.getAttribute('[data-piece=status] [data-v=health]', 'stroke'), '#ff4fa3');
  await p.waitForTimeout(100); await p.shot('editor_pink');
  await p.click('#undo'); await p.click('#undo');
  assert.equal(await p.getAttribute('[data-piece=speed] [data-v=dial]', 'stroke'), '#2ee6c8');
  await p.click('#undo'); await p.click('#undo');
  is = await box('speed');
  assert.ok(Math.abs(is.x - was.x) < 1 && Math.abs(is.y - was.y) < 1, 'back where it was');
  assert.ok(await p.isDisabled('#undo'));
  await p.click('#panel >> text=Hide it');
  assert.ok(!(await p.there()).includes('speed'));
  await p.keyboard.press('Escape');
  const last = await p.sent();
  assert.equal(last.at(-1)[1], 'close');
  assert.equal(last.at(-2)[1], 'save', 'saved before it closes');
  assert.equal(last.at(-2)[2].layout.speed.on, false);
  assert.equal(await p.isVisible('#panel'), false);
}));

test('every piece in every shape and look, small and large screens', async () => {
  await Promise.all([[1280, 720], [2560, 1080], [3840, 2160]].map(([width, height]) =>
    withPage({ width, height, game: { ...FOOT, ...CAR, roll: 5, pitch: 2, alt: 50, over: 20, depth: 4 } }, async (p) => {
      const bad = await p.evaluate(async (modes) => {
        const out = [], tell = (m) => new Promise((r) => { window.postMessage(m, '*'); setTimeout(r, 25); });
        for (const look of ['Onyx', 'Neon', 'Minimal', 'Heavy']) for (const mode of modes) {
          for (let n = 0; n < (look === 'Onyx' ? 6 : 1); n++) {
            const layout = look === 'Onyx' ? Object.fromEntries(Object.entries(PIECES).map(([i, q]) => [i, { shape: q.shapes[n % q.shapes.length] }])) : undefined;
            await tell({ type: 'setup', units: 'mph', look, logo: '', without: {}, layout });
            await tell({ type: 'set', values: { mode } });
            if (/NaN|undefined|Infinity/.test(document.querySelector('#stage').innerHTML)) out.push(`${look} ${mode} ${n}: not a number`);
            for (const e of document.querySelectorAll('.pc:not(.off)')) {
              const r = e.getBoundingClientRect();
              if (r.left < -1 || r.top < -1 || r.right > innerWidth + 1 || r.bottom > innerHeight + 1) out.push(`${look} ${mode} ${n}: ${e.dataset.piece} is off the screen`);
            }
          }
        }
        return out;
      }, MODES);
      assert.deepEqual(bad, []);
    })));
});

test('a broken or old layout does no harm, and nothing shows before a character', async () => {
  const layout = { speed: { x: 'a', y: 9, size: 99, color: 'red;"><script>', shape: 'star', on: 'no', w: null }, status: 5, compass: { shape: 'cut', x: 0.4 }, gone: {} };
  await withPage({ setup: { ...SETUP, layout }, game: { ...FOOT, ...CAR } }, async (p) => {
    assert.equal(await p.getAttribute('[data-piece=speed] [data-v=dial]', 'stroke'), '#2ee6c8');
    const box = await p.locator('[data-piece=compass]').boundingBox();
    assert.ok(Math.abs(box.x + box.width / 2 - 640) < 1);
    await p.tell({ type: 'constructor' }); await p.tell(null); await p.tell({ type: 'set', values: 5 });
    await p.tell({ type: 'show', on: false });
    assert.equal(await p.isVisible('#stage'), false);
  });
  await withPage({ show: false }, async (p) => assert.equal(await p.isVisible('#stage'), false));
});
