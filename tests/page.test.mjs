// The admin menu's page in a real browser, with a made-up server: every button,
// what it sends, and that nothing sticks out. Needs Playwright, not FasterMP:
//   node --test tests/page.test.mjs
// SHOTS=<folder> also saves a picture of every page.
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT || 'playwright');
const url = pathToFileURL(join(dirname(fileURLToPath(import.meta.url)), '../resources/onyx_admin/ui/index.html')).href;
const shots = process.env.SHOTS;
let browser;
before(async () => { browser = await chromium.launch(); if (shots) mkdirSync(shots, { recursive: true }); });
after(() => browser.close());

const NOW = 1798040000;
const ALL = ['radar_goto', 'radar_repair', 'radar_flip', 'radar_sit', 'radar_home', 'radar_remove', 'radar_clear', 'radar_street', 'radar_lock', 'duty', 'noclip', 'invisible', 'spectate', 'unspectate', 'goto', 'bring', 'message', 'freeze', 'unfreeze', 'heal', 'godmode', 'disarm', 'skin', 'wanted',
  'money', 'job', 'gang', 'kick', 'ban', 'unban', 'car_repair', 'car_flip', 'car_delete', 'car_spawn', 'car_look', 'car_keep', 'car_take', 'car_bring', 'car_fix', 'car_home', 'car_free', 'world', 'garage_make', 'garage_spot', 'garage_name', 'garage_remove', 'garage_go', 'impound_put', 'announce', 'restart', 'log'];
const grades = (...l) => l.map((label, level) => ({ level, label, pay: 100, boss: false }));
const JOBS = [['unemployed', 'Unemployed', grades('None')], ['police', 'Police', grades('Cadet', 'Officer', 'Sergeant', 'Lieutenant', 'Chief')], ['ems', 'EMS', grades('Trainee', 'Paramedic', 'Doctor', 'Chief')], ['trucker', 'Trucker', grades('Driver', 'Long haul')], ['taxi', 'Taxi', grades('Driver')]]
  .map(([name, label, g]) => ({ name, label, grades: g }));
const job = (n, g, onDuty = true) => { const j = JOBS.find((x) => x.name === n); return { name: n, label: j.label, grade: g, gradeLabel: j.grades[g].label, onDuty }; };
const GANGS = [{ name: 'none', label: 'No gang', grades: grades('None') }, ...[['ballas', 'Ballas'], ['families', 'Families'], ['lost', 'The Lost'], ['vagos', 'Vagos'], ['vipers', 'Vipers']].map(([name, label]) => ({ name, label, grades: grades('Runner', 'Soldier', 'Enforcer', 'Underboss', 'Leader') }))];
const gang = (n, g) => { const x = GANGS.find((y) => y.name === n); return { name: n, label: x.label, grade: g, gradeLabel: x.grades[g].label }; };
const person = (id, name, more) => ({ id, name, duty: false, frozen: false, godmode: false, invisible: false, zone: 0, above: false, money: { bank: 2500, cash: 500 }, job: job('unemployed', 0), gang: gang('none', 0), ...more });
const PLAYERS = [
  person(1, 'BlckPhantom', { rank: 'Founder', duty: true, money: { cash: 1240, bank: 88200 } }), person(2, 'Nova', { rank: 'Moderator', duty: true, character: 'Elena Duarte', job: job('ems', 2) }),
  person(4, 'Marcus', { character: 'Marcus Vale', job: job('police', 2), gang: gang('vipers', 4), car: 'driver', money: { cash: 860, bank: 14350 } }), person(5, 'Jaxon', { car: 'rider', character: 'Jax Moreno' }), person(7, 'Riley', { character: 'Riley Brandt', frozen: true, job: job('taxi', 0) }),
  person(8, 'Dez', { character: 'Dez Whitlock', job: job('trucker', 1), car: 'driver' }), person(11, 'Kiara', { rank: 'Helper' }), person(12, 'Tommy Two Times', { choosing: true, zone: 900012, money: undefined, job: undefined, gang: undefined }), person(15, 'Mateo', { godmode: true }), person(16, 'Lena', { character: 'Lena Ortiz', job: job('police', 0) }), person(19, 'Smokey'), person(23, 'Ace', { car: 'driver' }),
];
const LOG = [[12, 'admin', 'Nova', 'Nova (Moderator): heal Riley: Asked Riley\'s game to heal them.'], [48, 'money', 'Marcus/Marcus Vale', '+$350 bank, now $14,350: pay: Police, Sergeant'], [95, 'jobs', 'Lena', 'is now Police, Cadet (was Unemployed, None)'],
  [140, 'admin', 'BlckPhantom', 'BlckPhantom (Founder): world weather rain: Set weather to rain.'], [310, 'money', 'Dez', '-$60 cash, now $440: Fuel'], [420, 'access', null, 'my_shop may now change money, says the console'], [600, 'admin', 'Nova', 'Nova (Moderator): kick Rob (Rude in chat): Rob was kicked.'], [900, 'jobs', 'Dez', 'on duty as Trucker']]
  .map(([ago, category, name, text]) => ({ at: NOW - ago, category, name: name && name.split('/')[0], character: name && name.split('/')[1], text, script: 'onyx' }));
const car = (name, label) => ({ name, label });
const LISTS = {
  cars: [{ label: 'Police', cars: [car('policestanier', 'Police Stanier'), car('policebuffalo', 'Police Buffalo'), car('policegranger', 'Police Granger'), car('policeriot', 'Police Riot')] }, { label: 'EMS', cars: [car('ambulance', 'Ambulance'), car('firetruck', 'Fire Truck')] }, { label: 'Custom', cars: {} }],
  jobs: JOBS, gangs: GANGS, weathers: ['sunny', 'clear', 'clouds', 'overcast', 'fog', 'drizzle', 'rain', 'thunder', 'hurricane', 'none', 'cycle'],
  reason: { bring: true, freeze: true, wanted: true, kick: true, ban: true, disarm: true, godmode: true, money: true, job: true, gang: true, restart: true, car_keep: true, car_take: true },
  quick: ['Cheating', 'Killing for no reason', 'Ramming with a car', 'Rude in chat', 'Breaking the rules'], colours: { teal: '#2ee6c8', amber: '#ffb547', rose: '#ff5d7d' }, key: 'f10',
};
const DATA = {
  me: 1, rank: 'Founder', duty: true, needDuty: true, on: { noclip: false, invisible: false, spectate: false }, can: Object.fromEntries(ALL.map((k) => [k, true])), players: PLAYERS,
  world: { hour: 21, minute: 40, weather: 'rain', cycle: false, traffic: 0.7, people: 0.55, cops: true, nameplates: true }, maxBan: 'forever',
  radar: { all: true, near: 50, street: 30 },
  bans: [{ id: 3, name: 'xX_Aim_Xx', by: 'BlckPhantom', reason: 'Cheating', ends: 0, text: 'for good' }, { id: 2, name: 'Rob', by: 'Nova', reason: 'Rude in chat, again', ends: NOW + 9e4, text: 'until 2026-12-24 18:00 UTC' }],
  recent: [{ id: 9, name: 'Skid' }, { id: 8, name: 'Hopper' }], log: LOG,
};

// A street at night behind the page, out of focus, so that a picture looks like the game.
function backdrop() {
  addEventListener('DOMContentLoaded', () => {
    const c = document.createElement('canvas'), g = c.getContext('2d'); c.width = 1600; c.height = 900;
    c.style.cssText = 'position:fixed;inset:0;width:100%;height:100%;z-index:-1;filter:blur(5px)'; document.body.prepend(c);
    let s = 5; const R = () => (s = (s * 16807) % 2147483647) / 2147483647;
    const sky = g.createLinearGradient(0, 0, 0, 900); sky.addColorStop(0, '#0a1422'); sky.addColorStop(0.55, '#2a3446'); sky.addColorStop(0.6, '#15191f'); sky.addColorStop(1, '#0b0d10'); g.fillStyle = sky; g.fillRect(0, 0, 1600, 900);
    for (let i = 0; i < 26; i++) { const w = 60 + R() * 90, h = 120 + R() * 330, x = i * 64 - 40; g.fillStyle = `rgb(${14 + R() * 16},${20 + R() * 16},${28 + R() * 20})`; g.fillRect(x, 520 - h, w, h); for (let k = 0; k < 40; k++) if (R() > 0.55) { g.fillStyle = R() > 0.3 ? '#d9a45a' : '#7fb8d6'; g.fillRect(x + 6 + R() * (w - 14), 530 - h + R() * (h - 20), 5, 7); } }
    for (let i = 0; i < 90; i++) { g.globalAlpha = 0.25 + R() * 0.4; g.fillStyle = ['#ffb35c', '#ff6a5a', '#fff1cf', '#5cd8ff'][Math.floor(R() * 4)]; g.beginPath(); g.arc(R() * 1600, 520 + R() * R() * 330, 4 + R() * 16, 0, 7); g.fill(); }
  });
}

// What the game tells the radar: the player stands at 100,100 and looks north.
const thing = (kind, id, name, sub, x, y, more = {}) => ({ kind, id, name, sub, x: 100 + x, y: 100 + y, z: 14, facts: [], ...more });
const auto = (id, name, sub, x, y, more) => thing('vehicle', id, name, sub, x, y, { model: '3d45e1e69ec09232', facts: [['Shared id', String(id)], ['Model', '3d45e1e69ec09232']], ...more });
const FOUND = { type: 'radar', total: 14, me: { x: 100, y: 100, z: 14, heading: 0 }, found: [
  thing('player', 4, 'Marcus', 'On foot', -9, 11, { tag: 'driving', facts: [['Number', '4'], ['In', 'Police Stanier, driver']] }),
  thing('player', 2, 'Nova', 'Moderator, on duty', -27, -16, { staff: true, above: true, facts: [['Number', '2']] }),
  auto(20470, 'Police Stanier', 'Driven by Marcus (4)', -8, 12, { driver: 4, inside: 1 }), auto(20481, 'Coral Buffalo', 'Nobody in it', 16, 15, { inside: 0 }),
  auto(20466, 'Mule', 'Dez owns it, plate ONX 4471', 34, -14, { owned: true, inside: 0, tag: 'owned', facts: [['Shared id', '20466'], ['Plate', 'ONX 4471'], ['Owned by', 'Dez']] }),
  auto(20517, 'Traffic car', "The game's own, driving", -43, 8, { game: true, inside: 0, tag: 'traffic' }),
  thing('ped', 20502, 'Person', "The game's own", 27, 6, { game: true, model: 'a91b3f6c0d72e514', facts: [['Shared id', '20502']] }),
  thing('door', 1, 'Front desk', 'Phantom Doorlock, police', 3, 18, { setup: true, locked: true, tag: 'locked', facts: [['Door', '1']] }),
  thing('door', '51ce77b20d18a07f', 'Door', 'Not in Phantom Doorlock', 8, 22), thing('atm', '1 2 3', 'Cash machine', 'Part of the map', 9, 4),
  thing('object', '4 5 6', 'Map object', '5485370116839483233', 6, -7, { model: '5485370116839483233' }),
  auto(20600, 'Hauler', 'Nobody in it', 60, 60, { inside: 0 }), thing('player', 3, 'Dez', 'On foot', 1900, 800, { facts: [['Number', '3']] }),
] };

async function withPage({ data = {}, lists = LISTS, size = [1600, 900], scale = 1 } = {}, fn) {
  const p = await browser.newPage({ viewport: { width: size[0], height: size[1] }, deviceScaleFactor: scale }), errors = [];
  p.setDefaultTimeout(5000);
  p.on('pageerror', (e) => errors.push(e.message));
  await p.addInitScript(() => { window.sent = []; window.fetch = async (to, o) => { window.sent.push([to, JSON.parse(o.body)]); return new Response('{}'); }; });
  await p.addInitScript(backdrop);
  await p.goto(url);
  p.tell = (m) => p.evaluate((x) => new Promise((r) => { addEventListener('message', () => setTimeout(r, 0), { once: true }); postMessage(x, '*'); }), m);
  p.sent = async () => (await p.evaluate(() => window.sent.splice(0))).map(([to, d]) => (to === '/act' ? [d.name, d.data] : [to]));
  p.tab = (name) => p.click(`#tabs button:text-is("${name}")`);
  p.tile = (name) => p.click(`#main button:has-text("${name}")`);
  p.now = { ...DATA, ...data };
  await p.tell({ type: 'open', data: p.now, lists });
  try { await fn(p); assert.deepEqual(errors, []); } finally { await p.close(); }
}
const outside = (p) => p.evaluate(() => [...document.querySelectorAll('#stage button, #stage input, .card, .box, .stat, .sec, #main > *')].filter((e) => {
  const r = e.getBoundingClientRect(), m = document.querySelector('#main').getBoundingClientRect(), scrolls = e.closest('[data-scroll]:not(#main)');
  return r.width && !scrolls && (r.left < 0 || r.right > innerWidth || r.bottom > innerHeight || (e.closest('#main') && (r.right > m.right + 1 || r.bottom > m.bottom + 1)) || (/BUTTON/.test(e.tagName) && !e.matches('.blip') && (e.scrollWidth > e.clientWidth + 2 || e.scrollHeight > e.clientHeight + 2)));
}).map((e) => `${e.className} ${e.textContent.trim().slice(0, 30)}`));

for (const size of [[1280, 720], [1920, 1080], [3440, 1440], [1024, 768]]) test(`nothing sticks out at ${size.join('x')}`, () => withPage({ size }, async (p) => {
  await p.click('#p4');
  for (const name of ['Overview', 'Players', 'Cars', 'World', 'Server', 'Log']) { await p.tab(name); assert.deepEqual(await outside(p), [], name); }
  await p.tab('Radar'); await p.tell(FOUND);
  for (const t of FOUND.found) { await p.tell({ type: 'pick', thing: t }); assert.deepEqual(await outside(p), [], `Radar, ${t.name}`); }
  await p.tell({ type: 'data', data: { ...p.now, duty: false } });
  await p.tab('Players'); assert.deepEqual(await outside(p), [], 'off duty');
}));

const onRadar = (p, name) => p.click(`#main .found .p:has(b:text-is("${name}"))`);
test('the radar: what is around, its powers, and the questions first', () => withPage({}, async (p) => {
  await p.tab('Radar'); assert.deepEqual((await p.sent()).at(-1), ['/radar']); await p.tell(FOUND);
  assert.equal(await p.locator('#main .found .p').count(), 10, 'within 50 m, and no map objects at first');
  assert.equal(await p.locator('#main .blip').count(), 10);
  // Ahead is up, and left is left.
  const at = await p.locator('#main .blip[aria-label="Marcus"]').evaluate((e) => [parseFloat(e.style.left), parseFloat(e.style.top)]);
  assert.ok(at[0] < 50 && at[1] < 50, String(at));
  await onRadar(p, 'Coral Buffalo'); await p.tile('Repair'); await p.tile('Sit in it'); await p.tile('Go there');
  assert.deepEqual(await p.sent(), [['radar_repair', { id: 20481 }], ['radar_sit', { id: 20481 }], ['radar_goto', { id: 20481 }]]);
  await p.locator('#main button.tile:has-text("Remove")').click(); assert.deepEqual(await p.sent(), [], 'asks first');
  await p.click('#ask button:has-text("Remove")'); assert.deepEqual(await p.sent(), [['radar_remove', { id: 20481 }]]);
  await onRadar(p, 'Mule'); assert.ok(await p.isDisabled('#main button.tile:has-text("Remove")')); await p.tile('Send home');
  await onRadar(p, 'Front desk'); await p.tile('Unlock');
  await onRadar(p, 'Marcus'); await p.tile('Go there');
  assert.deepEqual(await p.sent(), [['radar_home', { id: 20466 }], ['radar_lock', { id: 1, locked: false }], ['goto', { target: 4 }]]);
  await onRadar(p, 'Nova'); assert.ok(await p.isDisabled('#main button:has-text("Bring")'), 'never on somebody above');
  await onRadar(p, 'Police Stanier'); assert.ok(await p.isDisabled('#main button:has-text("Repair")')); await p.tile('See the driver'); assert.equal(await p.textContent('#main .card h2'), 'Marcus');
  await onRadar(p, 'Traffic car'); await p.tile('Clear the street'); await p.click('#ask button:has-text("Clear it")'); assert.deepEqual(await p.sent(), [['radar_street', {}]]);
  await p.click('#main .chip:text-is("Whole map")'); assert.equal(await p.locator('#main .found .p').count(), 12);
  await p.click('#main .chip:has-text("Objects")'); assert.equal(await p.locator('#main .found .p').count(), 13);
  await p.fill('#main input', 'onx 4471'); assert.equal(await p.locator('#main .found .p').count(), 1);
  // Off duty there is nothing, and leaving the tab stops the looking.
  await p.tell({ type: 'data', data: { ...p.now, duty: false } }); assert.equal(await p.locator('#main .blip, #main .found .p').count(), 0); assert.match(await p.textContent('#main'), /only works on duty/);
  await p.sent(); await p.tell({ type: 'data', data: p.now }); await p.tab('Log');
  assert.deepEqual(await p.sent(), [['/radar'], ['/radar']]);
}));

test('the radar: a helper sees less and has fewer powers', () => withPage({ data: { radar: { max: 50, all: false, near: 50, street: 30 }, can: { goto: true, message: true, radar_goto: true } } }, async (p) => {
  await p.tab('Radar'); await p.tell(FOUND); await onRadar(p, 'Coral Buffalo');
  assert.deepEqual(await p.locator('#main .tile').allTextContents(), ['Go there', 'Mark it']);
  assert.equal(await p.locator('#main button:has-text("Aim at it"), #main .chip:text-is("Whole map")').count(), 0);
  await p.tell({ type: 'open', data: { ...p.now, radar: undefined }, lists: LISTS }); assert.equal(await p.locator('#tabs button:text-is("Radar")').count(), 0);
}));

test('the radar: the crosshair, and back with what was in it', () => withPage({}, async (p) => {
  await p.tab('Radar'); await p.tell(FOUND); await p.sent(); await p.click('#main button:has-text("Aim at it")'); assert.deepEqual(await p.sent(), [['/aim']]);
  await p.tell({ type: 'close' }); await p.tell({ type: 'aim', on: true, thing: FOUND.found[3], d: 22 });
  assert.ok(!await p.isVisible('#stage')); assert.ok(await p.isVisible('#aim .hair')); assert.match(await p.textContent('#aim'), /Car, 22 m.*Coral Buffalo.*Remove/);
  if (shots) { await p.waitForTimeout(300); await p.screenshot({ path: join(shots, '12-aim.png') }); }
  await p.tell({ type: 'aim', on: true }); assert.doesNotMatch(await p.textContent('#aim'), /Remove/);
  await p.tell({ type: 'aim', on: false }); assert.ok(!await p.isVisible('#aim'));
  await p.tell({ type: 'open', data: p.now, lists: LISTS }); await p.tell({ type: 'pick', thing: FOUND.found[3], remove: true });
  assert.equal(await p.textContent('#tabs .on'), 'Radar'); await p.click('#ask button:has-text("Remove")');
  assert.deepEqual((await p.sent()).at(-1), ['radar_remove', { id: 20481 }]);
}));

test('each button on a player sends its action, and why when the config wants it', () => withPage({}, async (p) => {
  await p.click('#p4');
  const say = async (why) => { await p.fill('#why', why); await p.keyboard.press('Enter'); };
  await p.tile('Go to'); assert.deepEqual(await p.sent(), [['goto', { target: 4 }]]);
  await p.tile('Watch'); await p.tile('Heal'); assert.deepEqual(await p.sent(), [['spectate', { target: 4 }], ['heal', { target: 4 }]]);
  for (const [label, name] of [['Bring', 'bring'], ['Message', 'message'], ['Hold still', 'freeze'], ['God mode', 'godmode'], ['Take weapon', 'disarm'], ['Kick', 'kick']]) {
    await p.tile(label); assert.deepEqual(await p.sent(), [], label + ' asks first'); assert.equal(await p.isDisabled('#ask .main'), true, label + ' needs words');
    await say('because'); assert.deepEqual(await p.sent(), [[name, { target: 4, reason: 'because' }]]);
  }
  await p.click('.stars button[aria-label="3 stars"]'); await p.click('#ask .chip:text-is("Cheating")'); await p.click('#ask .main'); assert.deepEqual(await p.sent(), [['wanted', { target: 4, level: 3, reason: 'Cheating' }]]);
  await p.tile('Ban'); await p.fill('#why', 'x'); assert.equal(await p.isDisabled('#ask .main'), true, 'a ban needs hours');
  await p.click('#ask .chip:text-is("3 days")'); await p.click('#ask .main'); assert.deepEqual(await p.sent(), [['ban', { target: 4, hours: 72, reason: 'x' }]]);
  await p.tile('Look'); await p.click('text=Back to their own look'); assert.deepEqual(await p.sent(), [['skin', { target: 4, model: 'reset' }]]);
  await p.tile('Look'); await say('397adc12ac14eee3'); assert.deepEqual(await p.sent(), [['skin', { target: 4, model: '397adc12ac14eee3' }]]);
  await p.click('.chip:has-text("Bank")'); await p.fill('#f-amount', '1,500'); await p.tile('Give'); await say('event'); assert.deepEqual(await p.sent(), [['money', { target: 4, how: 'add', account: 'bank', amount: 1500, reason: 'event' }]]);
  for (const bad of ['', 'abc', '-5', '1.5', '0']) { await p.fill('#f-amount', bad); await p.click('#main .btn:text-is("Take")'); assert.equal(await p.isVisible('#ask form'), false, bad); }
  await p.click('.chip:text-is("EMS")'); await p.click('.chip:text-is("Doctor")'); await p.tile('Give this job'); await say('hired'); assert.deepEqual(await p.sent(), [['job', { target: 4, job: 'ems', grade: 2, reason: 'hired' }]]);
}));

test('a gang and a rank in it, and taking somebody out again', () => withPage({}, async (p) => {
  const box = '#main .sec:has(> small:text-is("// Gang"))', put = `${box} .btn.main`, why = async () => { await p.fill('#why', 'x'); await p.keyboard.press('Enter'); };
  await p.click('#p4'); assert.equal(await p.isDisabled(put), true, 'They have it');
  assert.deepEqual(await p.locator(`${box} .chip.on`).allTextContents(), ['Vipers', 'Leader']);
  await p.click(`${box} .chip:text-is("Ballas")`); await p.click(`${box} .chip:text-is("Enforcer")`); await p.click(put);
  assert.equal(await p.innerText('#ask h2'), 'Change the gang of Marcus'); assert.equal(await p.innerText('#ask p'), 'Ballas, Enforcer.');
  await why(); assert.deepEqual(await p.sent(), [['gang', { target: 4, gang: 'ballas', grade: 2, reason: 'x' }]]);
  await p.click(`${box} .chip:text-is("No gang")`); assert.equal(await p.locator(`${box} .chips`).count(), 1, 'no ranks');
  assert.equal(await p.textContent(put), 'Take out of the gang'); await p.click(put); assert.equal(await p.innerText('#ask p'), 'No gang.');
  await why(); assert.deepEqual(await p.sent(), [['gang', { target: 4, gang: 'none', grade: 0, reason: 'x' }]]);
  await p.click('#p5'); assert.deepEqual(await p.locator(`${box} .chip.on`).allTextContents(), ['No gang'], 'picked anew for each player'); assert.equal(await p.isDisabled(put), true);
}));

test('the gang box only for who may, and only when there are gangs', async () => {
  const boxes = (p) => p.locator('#main .sec > small').allTextContents();
  const look = (data, lists, want) => withPage({ data, lists }, async (p) => { await p.click('#p4'); assert.deepEqual((await boxes(p)).filter((t) => /Money|Job|Gang/.test(t)), want); });
  await look({ can: { ...DATA.can, gang: false } }, LISTS, ['// Money', '// Job']);
  for (const gangs of [[GANGS[0]], {}, undefined]) await look({}, { ...LISTS, gangs }, ['// Money', '// Job']);
  await look({ can: { gang: true } }, LISTS, ['// Gang']);
});

// Dez owns two cars, one of them numbered and in repair.
const OWNED = [{ id: 11, label: 'Mule', plate: 'ONX 4471', state: 'out', locked: true, metres: 180 }, { id: 12, label: 'Midnight Stanier', plate: 'PHANTOM', state: 'wreck', locked: true, number: 1, count: 1, minutes: 42 }];
const OWNS = {
  data: { players: PLAYERS.map((p) => ({ ...p, owned: p.id === 8 ? OWNED : {} })), plate: 'ONX 9026', left: { stanier: 0, coral: 1 } },
  lists: { ...LISTS, cars: [{ label: 'Trucks', cars: [car('hauler', 'Hauler'), car('packer', 'Packer'), car('mule', 'Mule'), car('benson', 'Benson')] },
    { label: 'Custom', cars: [{ ...car('stanier', 'Midnight Stanier'), count: 1 }, { ...car('coral', 'Coral Buffalo'), count: 3 }] }] },
};
const snap = async (p, name) => { if (shots) { await p.waitForTimeout(400); await p.screenshot({ path: `${shots}/${name}.png` }); } };

test('the cars they own, and a car to keep', () => withPage(OWNS, async (p) => {
  await p.click('#p8'); await p.tab('Cars'); await snap(p, 'owned');
  const rows = p.locator('.line.own'); assert.equal(await rows.count(), 2);
  assert.match(await rows.nth(0).innerText(), /Mule\s+ONX 4471 · locked, 180 m from them/); assert.match(await rows.nth(1).innerText(), /Midnight Stanier\s*1 of 1\s+PHANTOM · in repair, 42 min left/i);
  await rows.nth(0).locator('button:text-is("Bring")').click(); await rows.nth(1).locator('button:text-is("Finish repair")').click(); await p.tile('Write down its look');
  assert.deepEqual(await p.sent(), [['car_bring', { target: 8, id: 11 }], ['car_fix', { target: 8, id: 12 }], ['car_look', { target: 8 }]]);
  await rows.nth(1).locator('button:text-is("Take away")').click(); await snap(p, 'owned_take');
  assert.match(await p.innerText('#ask'), /Dez · PHANTOM[^]*Take the Midnight Stanier away\?[^]*1 of 1 is free again/i); assert.ok(await p.isDisabled('#ask .main'));
  await p.fill('#why', 'Glitched it'); await p.click('#ask .main'); assert.deepEqual(await p.sent(), [['car_take', { target: 8, id: 12, reason: 'Glitched it' }]]);

  await p.tile('Coral Buffalo · 1 of 3 left'); assert.deepEqual(await p.sent(), [['car_spawn', { target: 8, model: 'coral' }]]);
  await p.tile('To keep'); assert.equal(await p.locator('#f-model').count(), 0); await p.tile('Benson');
  assert.match(await p.innerText('#ask'), /For Dez[^]*A Benson to keep\?/i); assert.equal(await p.getAttribute('#plate', 'placeholder'), 'ONX 9026');
  await p.fill('#why', 'Won the drag race event'); await snap(p, 'owned_keep'); await p.keyboard.press('Enter');
  await p.tile('Midnight Stanier · taken'); await p.fill('#plate', ' NOVA 1 '); await p.fill('#why', 'x'); await p.click('#ask .main');
  assert.deepEqual(await p.sent(), [['car_keep', { target: 8, model: 'benson', reason: 'Won the drag race event' }], ['car_keep', { target: 8, model: 'stanier', reason: 'x', plate: 'NOVA 1' }]]);
  await p.click('#p5'); assert.match(await p.innerText('#main'), /They own no car\./);
}));

test('owned cars are not shown without the right, or while cars cannot be owned', async () => {
  await withPage({}, async (p) => { await p.click('#p8'); await p.tab('Cars'); assert.doesNotMatch(await p.innerText('#main'), /they own|to keep/i); });
  await withPage({ ...OWNS, data: { ...OWNS.data, can: { ...DATA.can, car_keep: false, car_take: false, car_fix: false } } }, async (p) => {
    await p.click('#p8'); await p.tab('Cars'); assert.match(await p.innerText('#main'), /Cars they own/i); assert.doesNotMatch(await p.innerText('#main'), /take away|to keep|finish repair/i);
  });
});

test('the gang is on their card, when they have one', () => withPage({}, async (p) => {
  await p.click('#p4'); assert.match(await p.innerText('#main .card .facts'), /Vipers\s+Leader/i);
  await p.click('#p5'); assert.doesNotMatch(await p.innerText('#main .card .facts'), /gang/i);
}));

test('cars, world and server send their actions', () => withPage({}, async (p) => {
  await p.click('#p8'); await p.tab('Cars');
  await p.tile('Police Buffalo'); await p.tile('Repair'); assert.deepEqual(await p.sent(), [['car_spawn', { target: 8, model: 'policebuffalo' }], ['car_repair', { target: 8 }]]);
  await p.tile('Remove'); assert.deepEqual(await p.sent(), []); await p.click('#ask .main'); assert.deepEqual(await p.sent(), [['car_delete', { target: 8 }]]);
  await p.fill('#f-model', 'BF0A70C52349C98F'); await p.keyboard.press('Enter'); await p.fill('#f-model', 'not a car'); await p.keyboard.press('Enter'); assert.deepEqual(await p.sent(), [['car_spawn', { target: 8, model: 'bf0a70c52349c98f' }]]);
  await p.tab('World'); await p.tile('Thunder'); await p.tile('Night'); await p.tile('Names over heads'); await p.focus('input[aria-label=Traffic]'); await p.keyboard.press('Home'); await p.waitForTimeout(350);
  assert.deepEqual(await p.sent(), [['world', { set: 'weather', value: 'thunder' }], ['world', { set: 'time', value: '23:00' }], ['world', { set: 'nameplates', value: false }], ['world', { set: 'traffic', value: 0 }]]);
  await p.tab('Server'); await p.fill('#f-say', 'Race at the pier!'); await p.keyboard.press('Enter'); assert.equal(await p.inputValue('#f-say'), '');
  await p.fill('#f-script', 'my_shop'); await p.keyboard.press('Enter'); await p.fill('#why', 'new prices'); await p.keyboard.press('Enter');
  await p.click('.line:has-text("Rob") button'); await p.click('#ask .main'); await p.click('.line:has-text("Skid") button'); await p.click('#ask .chip:text-is("For good")'); await p.fill('#why', 'x'); await p.click('#ask .main');
  assert.deepEqual(await p.sent(), [['announce', { reason: 'Race at the pier!' }], ['restart', { name: 'my_shop', reason: 'new prices' }], ['unban', { id: 2 }], ['ban', { recent: 9, hours: 0, reason: 'x' }]]);
}));

const DOORS = { doors: 10, locked: 6, unlocked: 4, used: 37, max: 256 };
test('doors on the World page', () => withPage({ data: { doors: DOORS } }, async (p) => {
  await p.tab('World'); const part = p.locator('.doors'), open = part.locator('button'), row = part.locator('.line');
  const now = async (doors, name) => { await p.tell({ type: 'data', data: { ...p.now, doors } }); await part.scrollIntoViewIfNeeded(); await snap(p, name); return (await row.innerText()).replace(/\s+/g, ' '); };
  assert.match(await now(DOORS, 'doors'), /^Phantom Doorlock is running Add doors, choose who gets in, lock a whole group OPEN THE DOOR EDITOR$/i);
  assert.deepEqual((await part.locator('.stat').allInnerTexts()).map((t) => t.replace(/\s+/g, ' ').toLowerCase()), ['doors 10', 'locked now 6', 'unlocked now 4', 'used of 256 37']);
  await open.click(); assert.deepEqual(await p.sent(), [['doors_open', {}]]);
  // What can be wrong. There is no button for what the editor can't help with.
  assert.match(await now({ ...DOORS, used: 256 }, 'doors_full'), /No room for more doors All 256 are in use\. That's FasterMP's limit\. Remove one to add another\./); assert.equal(await open.count(), 1);
  assert.match(await now({ doors: 0, locked: 0, unlocked: 0, used: 0, max: 256 }, 'doors_none'), /No doors yet Open the editor, stand at a door and press Scan & add\./); assert.equal(await open.count(), 1); assert.equal(await part.locator('.stat').count(), 0);
  assert.equal(await now({ ...DOORS, problem: 'empty_world' }, 'doors_world'), "Doors can't lock yet Set empty_world = true in server.toml, then restart the server.");
  assert.match(await now({ ...DOORS, problem: 'old_build' }, 'doors_old'), /Update FasterMP/);
  assert.equal(await now({ off: true }, 'doors_off'), "Phantom Doorlock isn't running Add it to your server's resources, or start it, to lock doors."); assert.equal(await open.count(), 0);
  await p.tell({ type: 'data', data: { ...p.now, duty: false } }); assert.ok(await open.isDisabled());
}));

const PLACES = [{ id: 1, kind: 'garage', name: 'Harbor Garage', spots: 3, cars: 14, metres: 210, nearest: 'North Garage' }, { id: 2, kind: 'garage', name: 'North Garage', spots: 1, cars: 6, metres: 2400, nearest: 'Harbor Garage' }, { id: 3, kind: 'impound', name: 'Impound lot', spots: 2, cars: 3, metres: 1100 }];
test('garages and the impound lot on the World page', () => withPage({ data: { garages: { active: true, list: PLACES } } }, async (p) => {
  await p.tab('World'); await p.locator('#main .btn:text-is("Put the impound lot here")').scrollIntoViewIfNeeded(); await snap(p, 'garages');
  const rows = p.locator('.line.own'); assert.equal(await rows.count(), 3); const press = (i, label) => rows.nth(i).locator(`button:text-is("${label}")`).click();
  assert.match(await rows.nth(0).innerText(), /Harbor Garage\s+3 spots · 14 cars inside · 210 m from you/); assert.match(await rows.nth(1).innerText(), /1 spot · 6 cars inside · 2\.4 km from you/); assert.match(await rows.nth(2).innerText(), /Impound lot\s+2 spots · 3 cars · 1\.1 km from you/);
  assert.equal(await p.locator('.warn').count(), 0);
  await press(0, 'Go there'); await press(1, 'Add a spot here'); await press(2, 'Add a spot here');
  assert.deepEqual(await p.sent(), [['garage_go', { id: 1 }], ['garage_spot', { id: 2 }], ['garage_spot', { id: 3 }]]);

  await press(0, 'Remove'); await snap(p, 'garages_remove');
  assert.match(await p.innerText('#ask'), /Remove Harbor Garage\?[^]*The 14 cars inside move to North Garage, the nearest one/); assert.deepEqual(await p.sent(), []);
  await p.click('#ask .main'); assert.deepEqual(await p.sent(), [['garage_remove', { id: 1 }]]);
  await press(1, 'Rename'); assert.equal(await p.inputValue('#place'), 'North Garage'); await p.fill('#place', '  '); assert.ok(await p.isDisabled('#ask .main'));
  await p.fill('#place', ' Pier Garage '); await p.keyboard.press('Enter'); assert.deepEqual(await p.sent(), [['garage_name', { id: 2, label: 'Pier Garage' }]]);
  await press(2, 'Move it here'); assert.match(await p.innerText('#ask'), /Move the impound lot here\?[^]*The 2 spots it has now are gone after/); await p.click('#ask .main');
  await p.click('#main .btn:text-is("Make a garage here")'); assert.ok(await p.isDisabled('#ask .main')); await p.fill('#place', 'South Garage'); await snap(p, 'garages_make'); await p.click('#ask .main');
  assert.deepEqual(await p.sent(), [['impound_put', {}], ['garage_make', { label: 'South Garage' }]]);

  // None yet: said in amber, and the lot goes down without a question.
  await p.tell({ type: 'data', data: { ...p.now, garages: { active: false, list: {} } } }); assert.match(await p.innerText('.warn'), /No garage yet\. Cars don't get towed until/); await snap(p, 'garages_none');
  await p.click('#main .btn:text-is("Put the impound lot here")'); assert.deepEqual(await p.sent(), [['impound_put', {}]]);
  await p.tell({ type: 'data', data: { ...p.now, garages: undefined } }); assert.equal(await p.locator('.places').count(), 0);
}));

test('an owned car in a garage, at the lot, or about to be towed', () => withPage({ ...OWNS, data: { ...OWNS.data, players: PLAYERS.map((x) => ({ ...x, owned: x.id === 8 ? [{ ...OWNED[0], tow: 6 }, { ...OWNED[1], state: 'garage', garage: 'North Garage' }, { id: 13, label: 'Benson', plate: 'ONX 9026', state: 'impound', locked: true }] : {} })) } }, async (p) => {
  await p.click('#p8'); await p.tab('Cars'); await snap(p, 'owned_places'); const rows = p.locator('.line.own'); const buttons = (i) => rows.nth(i).locator('button').allTextContents();
  assert.match(await rows.nth(0).innerText(), /180 m from them, towed in 6 min/); assert.match(await rows.nth(1).innerText(), /PHANTOM · in North Garage/); assert.match(await rows.nth(2).innerText(), /ONX 9026 · impounded/);
  assert.deepEqual([await buttons(0), await buttons(1), await buttons(2)], [['Bring', 'To its garage', 'Take away'], ['Bring', 'Take away'], ['Bring', 'Free it to its garage', 'Take away']]);
  await rows.nth(0).locator('button:text-is("To its garage")').click(); await rows.nth(2).locator('button:text-is("Free it to its garage")').click();
  assert.deepEqual(await p.sent(), [['car_home', { target: 8, id: 11 }], ['car_free', { target: 8, id: 13 }]]);
}));

test('what somebody may not do is not there, and off duty nothing works', () => withPage({ data: { rank: 'Moderator', maxBan: 24, log: undefined, radar: undefined, world: undefined, can: { duty: true, goto: true, message: true, kick: true, ban: true, unban: true }, players: PLAYERS.map((x) => ({ ...x, money: undefined, job: undefined, gang: undefined, above: x.id === 2 })) } }, async (p) => {
  assert.deepEqual(await p.locator('#tabs button').allTextContents(), ['Overview', 'Players', 'Server']);
  await p.click('#p4'); assert.equal(await p.locator('#main .tile').count(), 4); assert.equal(await p.locator('text=Give this job').count(), 0);
  await p.tile('Ban'); assert.deepEqual(await p.locator('#ask .chips').first().locator('button').allTextContents(), ['1 hour', '6 hours', '1 day']); await p.keyboard.press('Escape');
  await p.click('#p2'); assert.equal(await p.isDisabled('.tile:has-text("Kick")'), true, 'same rank'); assert.equal(await p.isDisabled('.tile:has-text("Go to")'), false);
  await p.tell({ type: 'data', data: { ...p.now, duty: false } }); await p.click('#p4');
  assert.equal(await p.locator('#main .tile:not(:disabled)').count(), 0); await p.sent(); await p.click('text=Go on duty'); await p.click('#duty'); assert.deepEqual(await p.sent(), [['duty', { on: true }], ['duty', { on: true }]]);
}));

test('new data never takes the place, the words or the click', () => withPage({ data: { players: Array.from({ length: 90 }, (_, i) => person(i + 1, 'Player ' + (i + 1))) } }, async (p) => {
  await p.click('#p4'); await p.evaluate(() => { document.querySelector('#roster').scrollTop = 900; });
  await p.focus('#f-amount'); await p.keyboard.type('12');
  const next = { ...p.now, players: p.now.players.slice(1).map((x) => ({ ...x, car: 'driver', money: { cash: 1, bank: 2 } })) };
  await p.tell({ type: 'data', data: next }); await p.keyboard.type('34');
  assert.equal(await p.inputValue('#f-amount'), '1234'); assert.equal(await p.evaluate(() => document.querySelector('#roster').scrollTop), 900);
  const at = await p.locator('.tile:has-text("Heal")').boundingBox(); await p.mouse.move(at.x + 20, at.y + 20); await p.mouse.down(); await p.tell({ type: 'data', data: p.now }); await p.mouse.up(); assert.deepEqual(await p.sent(), [['heal', { target: 4 }]]);
  await p.tell({ type: 'data', data: { ...next, players: next.players.filter((x) => x.id !== 4) } }); assert.equal(await p.locator('text=Left the server').count(), 1); assert.equal(await p.locator('#main .tile:not(:disabled)').count(), 0);
  await p.fill('#find', '#77'); assert.equal(await p.locator('#roster .p').count(), 1); await p.fill('#find', 'zzz'); assert.equal(await p.locator('#roster .none').count(), 1);
}));

test('who plays whom, in the list, on the card and in the log', () => withPage({}, async (p) => {
  await p.fill('#find', 'moreno'); assert.match(await p.innerText('#roster .p'), /Jaxon\s+Jax Moreno/);
  await p.click('#p5'); assert.match(await p.innerText('#main .card'), /#5 · plays Jax Moreno · in a car/);
  await p.fill('#find', 'tommy'); assert.match(await p.innerText('#roster .p'), /Picking a character/);
  await p.click('#p12'); assert.match(await p.innerText('#main .card'), /#12 · picking a character$/m);
  await p.tab('Log'); assert.match(await p.innerText('#main .lines'), /Marcus \(Marcus Vale\) \+\$350/);
}));

test('keys, and a name full of code stays a name', () => withPage({ data: { players: [person(1, 'Me'), person(2, '<img src=x onerror=alert(1)>')], bans: {}, recent: {}, log: {} } }, async (p) => {
  await p.keyboard.press('e'); assert.equal(await p.textContent('#tabs .on'), 'Players'); await p.keyboard.press('q'); await p.keyboard.press('q'); assert.equal(await p.textContent('#tabs .on'), 'Log');
  await p.keyboard.press('/'); await p.keyboard.type('img'); await p.keyboard.press('Enter'); assert.equal(await p.locator('#stage img').count(), 0); assert.match(await p.textContent('.card h2'), /^<img/);
  await p.tab('Server'); await p.tab('Players'); await p.tile('Kick'); await p.keyboard.press('Escape'); assert.equal(await p.isVisible('#stage'), true); await p.sent();
  await p.keyboard.press('Escape'); assert.equal(await p.isVisible('#stage'), false); assert.deepEqual(await p.sent(), [['/close']]);
  await p.tell({ type: 'open', data: p.now, lists: LISTS }); await p.keyboard.press('F10'); assert.equal(await p.isVisible('#stage'), false);
  await p.tell({ type: 'open', data: p.now, lists: LISTS }); await p.tell({ type: 'close' }); assert.equal(await p.isVisible('#stage'), false);
}));

test('pictures', { skip: !shots }, () => withPage({ scale: 2 }, async (p) => {
  const shot = async (name) => { await p.mouse.move(800, 5); await p.waitForTimeout(450); await p.screenshot({ path: join(shots, name + '.png') }); };
  await shot('1-overview'); await p.click('#p4'); await shot('2-players');
  await p.tell({ type: 'data', data: { ...p.now, duty: false } }); await shot('2-players-off-duty'); await p.tell({ type: 'data', data: p.now });
  for (const [i, n] of [[3, 'Cars'], [4, 'World'], [5, 'Server'], [6, 'Log']]) { await p.tab(n); await shot(`${i}-${n.toLowerCase()}`); }
  await p.tab('Players'); await p.tile('Ban'); await p.click('#ask .chip:text-is("3 days")'); await p.click('#ask .chip:text-is("Cheating")'); await shot('7-ban');
  await p.keyboard.press('Escape'); await p.tell({ type: 'data', data: { ...p.now, duty: false } }); await p.tell({ type: 'result', ok: true, text: 'You are off duty.' }); await shot('8-off-duty');
  await p.tell({ type: 'data', data: p.now }); await p.tab('Radar'); await p.tell(FOUND);
  for (const [i, n] of [[3, 'car'], [0, 'player'], [5, 'traffic'], [7, 'door']]) { await p.tell({ type: 'pick', thing: FOUND.found[i] }); await shot('9-radar-' + n); }
}));
