// The driving school of XEL, on Onyx alone: no XEL on the server, and not a line of the
// script changed. extras/xel_core answers it, and what the school asks its players stands
// on the screens of Onyx. It needs XEL's own scripts: XEL=<the resources folder of XEL>.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { answers, game, money, on, probe, sdk, sent, skip, sleep, tells, times, types, uiProbe, USE_EVERY, XEL } from './xel_kit.mjs';

const SCHOOL = 'xel_school';
const AT = { x: 10, y: 10, z: 5 };
const PASSED = '10 out of 10: you have passed. The driving test is next.';
const FAILED = '0 out of 10: you needed 8. Come back later.';

// The server with the school in it, Ann at its desk, and the script allowed to take money.
const school = (fn, more = {}) => on([SCHOOL], async s => {
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  await comes(s, 'Ann');
  const [desk] = await sdk(s, 'AddPlace', { type: 'driving_school', name: 'one', ...AT });
  await stands(s, 1, AT);
  if (more.allow !== false) await s.run(`onyx allow ${SCHOOL} money`, /xel_school may now change money/);
  await fn(s, desk);
  assert.deepEqual(s.errors(), []);
}, { change: to => { uiProbe(to); probe('xel_core')(to); more.change?.(to); } });
// Somebody joins and stands at the desk, for the server too: a vehicle is brought near its player only.
const comes = async (s, name, at = AT) => {
  const from = s.lines.length;
  s.connect(name, ['--at', `${at.x},${at.y},${at.z}`]);
  await s.line(new RegExp(`LOADED ${name} `), from);
};
// Somebody who was here comes again. Who they are for the game now.
const back = async (s, name) => {
  const from = s.lines.length;
  await comes(s, name);
  const source = Number((await s.line(/ SENT xel:client:load (\d+) /, from))[1]);
  await stands(s, source, AT);
  return source;
};
// The owner's own numbers, in the copy of the script's config that this server runs.
const config = (from, to) => dir => {
  const file = join(dir, SCHOOL, 'config.luau');
  const text = readFileSync(file, 'utf8');
  assert.ok(text.includes(from), `the config of the school has "${from}"`);
  writeFileSync(file, text.replace(from, to));
};
// Where a player is: for Onyx's places and screens, and for the script.
const stands = async (s, source, at) => {
  await s.run(`at ${source} ${at.x} ${at.y} ${at.z}`);
  await s.run(`p_${SCHOOL} at ${source} ${at.x} ${at.y} ${at.z}`);
};
const does = (s, what) => typeof what === 'function' ? what() : s.run(what);
const uses = (desk, source = 1) => game(source, 'use', desk.id);
const notice = m => sent(m)[0];
const line = item => [item.label, item.right, item.disabled === true];
const said = m => [m.text, m.type];
const bank = async (s, source = 1) => (await sdk(s, 'GetMoney', source, 'bank'))[0];
// Every vehicle and thing the server has now, as its console lists them.
const objects = async s => {
  const from = s.lines.length;
  const [, count] = await s.run('objects', /(\d+) objects/);
  await sleep(100);
  return { count: Number(count), lines: s.lines.slice(from) };
};
// Nothing new is asked and nothing new is said: a pick that did not count.
const quiet = async (s, from) => {
  await sleep(400);
  assert.equal(times(s, 'xel:ui:menu', from) + times(s, 'xel:ui:notify', from), 0);
};
const hears = (s, pattern, from, source = 1) => s.line(new RegExp(` SENT xel:ui:notify ${source} .*${pattern}`), from).then(notice);

// The game's part of the stand-in, played here as extras/xel_core/client.luau does it: the menu
// the script sends goes to the screens of Onyx. `asks` is what the script sent, `screen` what
// the player has in front of them.
const menu = async (s, what, source = 1) => {
  let from = s.lines.length;
  await does(s, what);
  const [id, asks] = sent(await s.line(new RegExp(` SENT xel:ui:menu ${source} `), from));
  from = s.lines.length;
  await s.run(`p_xel_core act ${source} xel_core:ask ${JSON.stringify(['menu', id, asks])}`);
  const [, onyx, screen] = JSON.parse((await s.line(new RegExp(` SENT ask ${source} (.*)`), from))[1]);
  return { id, asks, onyx, screen, source };
};
// They pick a row on that screen, and the game hands Onyx's answer back to the script.
const picks = (s, { onyx, source }, row) => async () => {
  const from = s.lines.length;
  await s.run(game(source, 'answer', onyx, row));
  const [id, value] = await tells(s, 'xel_core:answer', source, from);
  await s.run(answers(SCHOOL, source, id, value));
};

// The right answer of each question, read from the script's own list: the first one after the question.
const right = () => {
  const out = new Map();
  for (const line of readFileSync(join(XEL, SCHOOL, 'questions.luau'), 'utf8').split('\n')) {
    const [question, answer] = [...line.matchAll(/"((?:[^"\\]|\\.)*)"/g)].map(m => m[1]);
    if (/^\s*\{ "/.test(line)) out.set(question, answer);
  }
  return out;
};
const row = (question, well) => {
  const answer = right().get(question.asks.subtitle);
  assert.ok(answer, `one of the script's questions: ${question.asks.subtitle}`);
  return question.screen.items.findIndex(item => (item.label === answer) === well) + 1;
};
// At the desk: theory, paid in cash. The first question stands when this is done.
const theory = async (s, desk, source = 1) => {
  const offers = await menu(s, uses(desk, source), source);
  const pay = await menu(s, picks(s, offers, 1), source);
  return { offers, pay, question: await menu(s, picks(s, pay, 1), source) };
};
// All the questions from this one on, answered right or wrong. What the player hears at the end.
const sits = async (s, question, well) => {
  const from = s.lines.length;
  for (let n = Number(question.screen.title.match(/^Question (\d+) of 10$/)[1]); n < 10; n++) {
    question = await menu(s, picks(s, question, row(question, well)), question.source);
  }
  await picks(s, question, row(question, well))();
  return hears(s, 'out of', from, question.source);
};
// What the desk offers now.
const desk = async (s, place, source = 1) => {
  await sleep(USE_EVERY);
  return menu(s, uses(place, source), source);
};

test('the driving school of XEL starts on Onyx, and a school can be put on the map', { skip }, () => school(async (s, place) => {
  assert.equal(place.label, 'Driving school');
  assert.deepEqual(s.lines.filter(l => /error|can't do for XEL/i.test(l) && !l.includes(' SENT ')), []);
  // The places of a route are the script's kinds too.
  const [start] = await sdk(s, 'AddPlace', { type: 'driving_start', name: 'yard', x: 20, y: 10, z: 5 });
  const [check] = await sdk(s, 'AddPlace', { type: 'driving_check', name: 'first', x: 60, y: 10, z: 5 });
  assert.deepEqual([start.label, check.label], ['Where the test vehicles wait', 'Check point']);
}, { allow: false }));

test('someone passes the theory test: the money is taken and the school remembers it', { skip }, () => school(async (s, place) => {
  const { offers, pay, question } = await theory(s, place);
  assert.equal(offers.screen.title, 'Driving school');
  assert.deepEqual(line(offers.screen.items[0]), ['Theory test', '$100', false]);
  assert.deepEqual(offers.screen.items[1], { label: 'Car licence', description: 'The theory test comes first', disabled: true });
  assert.deepEqual([pay.screen.title, pay.screen.subtitle, pay.screen.items[0].label, pay.screen.items[0].right], ['Theory test', '$100', 'Pay in cash', '$500']);
  assert.equal(question.screen.title, 'Question 1 of 10');
  assert.equal(question.screen.items.length, 3);
  assert.equal(await money(s), 400);

  const last = await sits(s, question, true);
  assert.deepEqual([last.text, last.type], [PASSED, 'success']);
  assert.equal(await money(s), 400);

  // Back at the desk: the theory is done, and the licences are next.
  const again = (await desk(s, place)).screen;
  assert.deepEqual(line(again.items[0]), ['Theory test', 'Passed', true]);
  assert.equal(again.items[1].label, 'Car licence');
  assert.notEqual(again.items[1].description, 'The theory test comes first');
}));

test('someone fails the theory test: the money stays with the school and they wait', { skip }, () => school(async (s, place) => {
  const { question } = await theory(s, place);
  const from = s.lines.length;
  const last = await sits(s, question, false);
  assert.deepEqual([last.text, last.type], [FAILED, 'error']);
  // Each wrong answer came with the right one.
  assert.equal(s.lines.slice(from).filter(l => / SENT xel:ui:notify 1 .*"Wrong: /.test(l)).length, 10);
  assert.equal(await money(s), 400);

  const again = await desk(s, place);
  assert.deepEqual(line(again.screen.items[0]), ['Theory test', 'Again in 2 min', true]);
  assert.equal(again.screen.items[1].description, 'The theory test comes first');
  // A row that is off can't be picked on the screens of Onyx: no second test, no second bill.
  const at = s.lines.length;
  await s.run(game(1, 'answer', again.onyx, 1));
  await sleep(400);
  assert.equal(s.lines.slice(at).filter(l => l.includes(' SENT xel:ui:menu 1 ')).length, 0);
  assert.equal(await money(s), 400);
}));

test('someone who can not pay loses nothing and is told so, and the bank pays as well as cash', { skip }, () => school(async (s, place) => {
  const pay = await menu(s, picks(s, await menu(s, uses(place)), 1));
  // The money goes between the bill and the paying.
  await s.run('onyx money 1 set cash 50', /now has \$50/);
  let from = s.lines.length;
  await picks(s, pay, 1)();
  assert.deepEqual(said(await hears(s, 'pay', from)), ["You can't pay for that.", 'error']);
  await sleep(400);
  assert.equal(times(s, 'xel:ui:menu', from), 0);
  assert.equal(await money(s), 50);

  // At the desk again the bill shows what they have, and cash can't be picked.
  const again = await menu(s, picks(s, await desk(s, place), 1));
  assert.deepEqual(again.screen.items.map(line), [['Pay in cash', '$50', true], ['Pay by bank', '$2,500', false]]);
  from = s.lines.length;
  await s.run(game(1, 'answer', again.onyx, 1));
  await quiet(s, from);
  assert.equal(await money(s), 50);

  const question = await menu(s, picks(s, again, 2));
  assert.equal(question.screen.title, 'Question 1 of 10');
  assert.deepEqual([await money(s), await bank(s)], [50, 2400]);
}));

test('until the owner allows it the school takes no money, and the console says how to allow it', { skip }, () => school(async (s, place) => {
  const pay = await menu(s, picks(s, await menu(s, uses(place)), 1));
  const from = s.lines.length;
  await picks(s, pay, 1)();
  assert.deepEqual(said(await hears(s, 'pay', from)), ["You can't pay for that.", 'error']);
  await s.line(/onyx allow xel_school money/, from);
  await sleep(400);
  assert.equal(times(s, 'xel:ui:menu', from), 0);
  assert.deepEqual([await money(s), await bank(s)], [500, 2500]);
}, { allow: false }));

test('a licence with no route is not sold', { skip }, () => school(async (s, place) => {
  const { question } = await theory(s, place);
  await sits(s, question, true);
  let offers = await desk(s, place);
  assert.deepEqual(offers.screen.items.slice(1), ['Car licence', 'Motorbike licence', 'Truck licence']
    .map(label => ({ label, description: 'No route yet: ask the staff', disabled: true })));
  let from = s.lines.length;
  await s.run(game(1, 'answer', offers.onyx, 2));
  await quiet(s, from);
  await picks(s, offers, false)();

  // A check point of another school is not on the way of this one.
  await sdk(s, 'AddPlace', { type: 'driving_check', name: 'theirs', x: 60, y: 30, z: 5, data: { school: 'two' } });
  offers = await desk(s, place);
  assert.deepEqual(offers.screen.items[1], { label: 'Car licence', description: 'No route yet: ask the staff', disabled: true });
  await picks(s, offers, false)();

  // The staff take the only check point away while the desk's menu is open: told, and no bill.
  const [check] = await sdk(s, 'AddPlace', { type: 'driving_check', name: 'first', x: 60, y: 10, z: 5 });
  offers = await desk(s, place);
  assert.deepEqual(offers.screen.items[1], { label: 'Car licence', right: '$500' });
  await sdk(s, 'RemovePlace', check.id);
  from = s.lines.length;
  await picks(s, offers, 2)();
  assert.deepEqual(said(await hears(s, 'route', from)), ['No route yet: ask the staff', 'warning']);
  await sleep(400);
  assert.equal(times(s, 'xel:ui:menu', from), 0);
  assert.equal(await money(s), 400);
}));

// Theory passed, and the car licence picked at the desk: the bill is on the screen.
const licence = async (s, place) => {
  const { question } = await theory(s, place);
  await sits(s, question, true);
  const offers = await desk(s, place);
  assert.deepEqual(offers.screen.items[1], { label: 'Car licence', right: '$500' });
  return menu(s, picks(s, offers, 2));
};

test('a driving test starts: it is paid, the vehicle waits at its place, the first check point is shown, and stopping ends it', { skip }, () => school(async (s, place) => {
  await s.run('onyx money 1 set cash 1000', /now has \$1,000/);
  await sdk(s, 'AddPlace', { type: 'driving_start', name: 'yard', x: 14, y: 10, z: 5 });
  // Put down out of order: the route goes by each one's turn.
  await sdk(s, 'AddPlace', { type: 'driving_check', name: 'far', x: 60, y: 60, z: 5, data: { step: 2 } });
  await sdk(s, 'AddPlace', { type: 'driving_check', name: 'near', x: 60, y: 10, z: 5, data: { step: 1 } });
  const pay = await licence(s, place);
  assert.deepEqual([pay.screen.title, pay.screen.subtitle, line(pay.screen.items[0])], ['Car licence', '$500', ['Pay in cash', '$900', false]]);

  let from = s.lines.length;
  await picks(s, pay, 1)();
  const [object] = await tells(s, 'xel_school:test', 1, from);
  assert.equal(typeof object, 'number');
  assert.deepEqual(await tells(s, 'xel_school:spot', 1, from), [{ label: 'Check point 1', x: 60, y: 10, z: 5 }]);
  assert.deepEqual(said(await hears(s, 'Get in', from)), ['Get in and follow the check points. 80 km/h at most, 3 faults and it is over.', 'info']);
  assert.equal(await money(s), 400);
  let there = await objects(s);
  assert.equal(there.count, 1);
  assert.ok(there.lines.some(l => new RegExp(`^${object} Vehicle 3d45e1e69ec09232 owner #1 at \\(14\\.0, 10\\.0, 5\\.0\\)`).test(l)), there.lines.join('\n'));

  // The desk has nothing for someone in a test.
  from = s.lines.length;
  await sleep(USE_EVERY);
  await s.run(uses(place));
  assert.deepEqual(said(await hears(s, '', from)), ['You are taking a test already.', 'warning']);
  assert.equal(times(s, 'xel:ui:menu', from), 0);

  from = s.lines.length;
  await types(s, SCHOOL, 1, 'stoptest');
  assert.deepEqual(await tells(s, 'xel_school:test', 1, from), [false]);
  assert.deepEqual(said(await hears(s, 'stopped', from)), ['You stopped the test.', 'error']);
  // The script's rule: a test given up is paid all the same. The vehicle goes after a moment.
  await sleep(4500);
  assert.equal((await objects(s)).count, 0);
  assert.equal(await money(s), 400);
  const again = await desk(s, place);
  assert.deepEqual(again.screen.items[1], { label: 'Car licence', description: 'Again in 5 min', disabled: true });

  from = s.lines.length;
  await types(s, SCHOOL, 1, 'stoptest');
  assert.deepEqual(said(await hears(s, 'test', from)), ["You aren't taking a test.", 'info']);
}));

test('when no vehicle can be brought the money comes back', { skip }, () => school(async (s, place) => {
  // The vehicles wait too far from where the player is for the server to bring one there.
  await sdk(s, 'AddPlace', { type: 'driving_start', name: 'yard', x: 190, y: 10, z: 5 });
  await sdk(s, 'AddPlace', { type: 'driving_check', name: 'first', x: 60, y: 10, z: 5 });
  await s.run('onyx money 1 set cash 1000', /now has \$1,000/);
  const pay = await licence(s, place);
  const from = s.lines.length;
  await picks(s, pay, 1)();
  assert.deepEqual(said(await hears(s, 'vehicle', from)), ['No vehicle could be brought. Your money is back.', 'error']);
  assert.equal(times(s, 'xel_school:test', from), 0);
  assert.equal((await objects(s)).count, 0);
  assert.deepEqual([await money(s), await bank(s)], [900, 2500]);
  // Nothing was held against them: the licence is still for sale.
  assert.deepEqual((await desk(s, place)).screen.items[1], { label: 'Car licence', right: '$500' });
}));

test('a driving test that takes too long is over: they are told, the vehicle goes and they wait', { skip }, () => school(async (s, place) => {
  await sdk(s, 'AddPlace', { type: 'driving_start', name: 'yard', x: 14, y: 10, z: 5 });
  await sdk(s, 'AddPlace', { type: 'driving_check', name: 'first', x: 60, y: 10, z: 5 });
  await s.run('onyx money 1 set cash 1000', /now has \$1,000/);
  const pay = await licence(s, place);
  const from = s.lines.length;
  await picks(s, pay, 1)();
  const [object] = await tells(s, 'xel_school:test', 1, from);
  assert.equal(typeof object, 'number');
  assert.equal((await objects(s)).count, 1);
  // The owner gave the whole way three seconds.
  assert.deepEqual(said(await hears(s, 'Out of time', from)), ['Out of time: the test is over.', 'error']);
  assert.deepEqual(await s.line(/ SENT xel_school:test 1 \[false\]/, from).then(sent), [false]);
  await sleep(4500);
  assert.equal((await objects(s)).count, 0);
  // Paid all the same, no licence, and the desk makes them wait.
  assert.equal(await money(s), 400);
  assert.deepEqual((await desk(s, place)).screen.items[1], { label: 'Car licence', description: 'Again in 5 min', disabled: true });
}, { change: config('minutes = 10', 'minutes = 0.05') }));

test('a question nobody answers is closed after its seconds and counts as wrong', { skip }, () => school(async (s, place) => {
  const { question } = await theory(s, place);
  const from = s.lines.length;
  let closed;
  const second = await menu(s, async () => {
    // The script calls its question back, and the game closes Onyx's screen as the stand-in's client does.
    closed = await tells(s, 'xel:ui:close', 1, from);
    await s.run(`p_xel_core act 1 xel_core:close ${JSON.stringify(closed)}`);
  });
  assert.deepEqual(closed, [question.id]);
  await s.line(/ SENT close 1 /, from);
  assert.deepEqual(said(await hears(s, 'Wrong: ', from)), [`Wrong: ${right().get(question.asks.subtitle)}`, 'error']);
  assert.equal(second.screen.title, 'Question 2 of 10');
  // An answer that comes for the closed question changes nothing.
  const at = s.lines.length;
  await s.run(game(1, 'answer', question.onyx, 1));
  await sleep(300);
  assert.equal(times(s, 'xel_core:answer', at), 0);
  // Left alone, the whole test ends by itself.
  const last = await s.line(/ SENT xel:ui:notify 1 .*out of/, from, 40000).then(notice);
  assert.deepEqual(said(last), [FAILED, 'error']);
  assert.equal(await money(s), 400);
}, { change: config('seconds = 30', 'seconds = 1') }));

test('someone leaves in the middle of the questions: nobody else is disturbed', { skip }, () => school(async (s, place) => {
  await comes(s, 'Bob');
  await stands(s, 2, AT);
  let { question } = await theory(s, place);
  const bobs = await theory(s, place, 2);
  question = await menu(s, picks(s, question, row(question, true)));
  assert.equal(question.screen.title, 'Question 2 of 10');

  let from = s.lines.length;
  s.bots[0].kill('SIGKILL');
  await s.line(/LEFT Ann/, from, 30000);
  const last = await sits(s, bobs.question, true);
  assert.deepEqual(said(last), [PASSED, 'success']);
  assert.equal(await money(s, 2), 400);

  // Ann comes back: what she paid is gone, and the desk serves her again.
  const ann = await back(s, 'Ann');
  assert.equal(await money(s, ann), 400);
  assert.equal((await desk(s, place, ann)).screen.title, 'Driving school');
}));

test('someone who passed the theory still has it when they come back to the server', { skip }, () => school(async (s, place) => {
  const { question } = await theory(s, place);
  await sits(s, question, true);
  const from = s.lines.length;
  s.bots[0].kill('SIGKILL');
  await s.line(/LEFT Ann/, from, 30000);
  const ann = await back(s, 'Ann');
  assert.equal(await money(s, ann), 400);
  assert.deepEqual(line((await desk(s, place, ann)).screen.items[0]), ['Theory test', 'Passed', true]);
}));

// What Onyx asks about every place itself, and what stands in the form about one thing.
const OWN = ['name', 'sign', 'radius'];
const field = f => [f.name, f.label, f.placeholder, f.type, f.default];
// What Onyx asks its player now.
const asked = async (s, what, source = 1) => {
  const from = s.lines.length;
  await s.run(what);
  return JSON.parse((await s.line(new RegExp(` SENT ask ${source} (.*)`), from))[1]);
};

test('the staff are asked what a check point is for, and one for the motorbike is on no other route', { skip }, () => school(async (s, place) => {
  await s.run('rank 1 admin');
  await sleep(300);
  let [, id, list] = await asked(s, 'cmd 1 place driving_check');
  assert.equal(list.items[0].label, 'Put one here');
  let form; [, id, form] = await asked(s, game(1, 'answer', id, 1));
  // Each thing the script wants to know: its name, the script's own words as the hint, and for the
  // turn on the way a number, with the next one filled in.
  assert.deepEqual(form.fields.filter(f => !OWN.includes(f.name)).map(field), [
    ['limit', 'limit', 'km/h from here on', 'text', undefined], ['only', 'only', 'for one licence: driver, bike or truck', 'text', undefined],
    ['school', 'school', 'for one school: the name of its place', 'text', undefined], ['step', 'step', 'its turn on the way: 1, 2, 3...', 'number', 1]]);
  let from = s.lines.length;
  await s.run(game(1, 'answer', id, { name: 'First', only: 'bike', limit: '30', school: '', step: 1 }));
  assert.match((await tells(s, 'notify', 1, from))[0], /First is on the map\. Next: \/place driving_check/);
  let [checks] = await sdk(s, 'GetPlaces', 'driving_check');
  // What was left empty is not kept: this one is on the way of every school.
  assert.deepEqual(checks.map(c => [c.name, c.data]), [['First', { only: 'bike', limit: '30', step: 1 }]]);

  // The next one put down is offered the next turn, and words where the number goes are not taken.
  [, id] = await asked(s, 'cmd 1 place driving_check');
  [, id, form] = await asked(s, game(1, 'answer', id, 1));
  assert.deepEqual(field(form.fields.find(f => f.name === 'step')).slice(3), ['number', 2]);
  from = s.lines.length;
  await s.run(game(1, 'answer', id, { name: 'Second', step: 'last' }));
  await sleep(400);
  assert.equal(times(s, 'notify', from), 0);
  [checks] = await sdk(s, 'GetPlaces', 'driving_check');
  assert.deepEqual(checks.map(c => c.name), ['First']);
  // A check point between two others: a turn like 1.5 is taken, as the school sorts by number.
  [, id] = await asked(s, 'cmd 1 place driving_check');
  [, id] = await asked(s, game(1, 'answer', id, 1));
  from = s.lines.length;
  await s.run(game(1, 'answer', id, { name: 'Between', only: 'bike', step: 1.5 }));
  await s.line(/ SENT notify 1 .*Between is on the map/, from);
  [checks] = await sdk(s, 'GetPlaces', 'driving_check');
  assert.deepEqual(checks.map(c => [c.name, c.data.step]), [['First', 1], ['Between', 1.5]]);

  const { question } = await theory(s, place);
  await sits(s, question, true);
  const offers = await desk(s, place);
  assert.deepEqual(offers.screen.items.slice(1, 3), [
    { label: 'Car licence', description: 'No route yet: ask the staff', disabled: true }, { label: 'Motorbike licence', right: '$400' }]);
}));

test('a long question of the school is on the screen in whole', { skip }, () => school(async s => {
  // The longest one in English, the language this server speaks.
  const english = readFileSync(join(XEL, SCHOOL, 'questions.luau'), 'utf8').split(/^\s*fr = \{/m)[0];
  const [longest, answer] = [...right()].filter(([question]) => english.includes(`"${question}"`)).sort(([a], [b]) => b.length - a.length)[0];
  assert.ok(longest.length > 80, 'the school has a question of more than 80 letters');
  const [, , screen] = await asked(s, `p_xel_core act 1 xel_core:ask ${JSON.stringify(['menu', 'long-1', { title: 'Question 1 of 10', subtitle: longest, items: [{ label: answer }], back: false }])}`);
  assert.equal(screen.subtitle, longest);
}, { allow: false }));

test('back on the bill takes nothing, and someone who walks away from a question has given up', { skip }, () => school(async (s, place) => {
  const pay = await menu(s, picks(s, await menu(s, uses(place)), 1));
  const offers = await menu(s, picks(s, pay, 'back'));
  assert.equal(offers.screen.title, 'Driving school');
  assert.equal(await money(s), 500);

  const question = await menu(s, picks(s, await menu(s, picks(s, offers, 1)), 1));
  await stands(s, 1, { x: 100, y: 10, z: 5 });
  const from = s.lines.length;
  await picks(s, question, 1)();
  assert.deepEqual(said(await hears(s, 'gave up', from)), ['The test is over: you gave up.', 'warning']);
  assert.deepEqual(said(await hears(s, 'out of', from)), [FAILED, 'error']);
  assert.equal(times(s, 'xel:ui:menu', from), 0);
  assert.equal(await money(s), 400);
  await stands(s, 1, AT);
  assert.deepEqual(line((await desk(s, place)).screen.items[0]), ['Theory test', 'Again in 2 min', true]);
}));

// What the school's own page in the game would send: it has no game here, so the check plays it.
const page = (source, event, ...values) => `p_${SCHOOL} act ${source} xel_school:${event} ${JSON.stringify(values)}`;

test('when the school\'s own page is up in the game the questions go to it, and giving up there ends the test', { skip }, () => school(async (s, place) => {
  await s.run(page(1, 'page'));
  const pay = await menu(s, picks(s, await menu(s, uses(place)), 1));
  let from = s.lines.length;
  await picks(s, pay, 1)();
  const [{ question }] = await tells(s, 'xel_school:tablet', 1, from);
  assert.deepEqual([question.n, question.count, question.seconds, question.answers.length, question.words.count], [1, 10, 30, 3, 'Question 1 of 10']);
  assert.equal(await money(s), 400);
  const at = question.answers.indexOf(right().get(question.text)) + 1;
  assert.ok(at > 0, `one of the script's questions: ${question.text}`);
  await s.run(page(1, 'answer', question.id, at));
  assert.deepEqual(sent(await s.line(/ SENT xel_school:tablet 1 .*"verdict"/, from)), [{ verdict: { chosen: at, right: at } }]);
  await s.line(/ SENT xel_school:tablet 1 .*"n":2/, from);
  // Not one of these questions was put on a screen of Onyx.
  assert.equal(times(s, 'xel:ui:menu', from), 0);

  from = s.lines.length;
  await s.run(page(1, 'leave'));
  assert.deepEqual(said(await hears(s, 'gave up', from)), ['The test is over: you gave up.', 'warning']);
  const [{ result }] = sent(await s.line(/ SENT xel_school:tablet 1 .*"result"/, from));
  assert.deepEqual([result.passed, result.words.verdict], [false, FAILED]);
  assert.deepEqual(line((await desk(s, place)).screen.items[0]), ['Theory test', 'Again in 2 min', true]);
}));
