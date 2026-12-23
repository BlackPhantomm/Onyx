import { describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { appendFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Server, sleep, withServer } from './harness.mjs';

const fake = join(dirname(fileURLToPath(import.meta.url)), 'resources/fake_xel');
const setting = line => to => appendFileSync(join(to, 'onyx/config/characters.luau'), `\n${line}\n`);
// See the end of tests/resources/onyx_test/server.luau.
const c = (s, line) => s.run(`c ${line}`, new RegExp(`C ${line.split(' ')[0]}: (.*)`)).then(m => m[1]);
async function choosing(s, name) {
  await c(s, 'auto x off');
  const from = s.lines.length;
  s.connect(name);
  await s.line(new RegExp(`CHOOSING ${name}`), from);
}
const play = async (s, name, first) => { const from = s.lines.length; assert.equal(await c(s, `pick ${name} ${first}`), 'true'); await s.line(new RegExp(`LOADED ${name}`), from); };

describe('characters', { concurrency: 4 }, () => {
test('three slots, and what is refused', () => withServer({}, async s => {
  await choosing(s, 'Ann');
  assert.equal(await c(s, 'bad Ann'), 'ok');
  assert.equal(await c(s, "make Ann marcus O'Neil 1994-03-12"), "Marcus O'Neil, slot 1, 1994-03-12");
  assert.equal(await c(s, 'make Ann José Núñez-Díaz 2000-02-29 3'), 'José Núñez-Díaz, slot 3, 2000-02-29');
  assert.equal(await c(s, 'make Ann Jo Reyes 1990-01-31 3'), 'no_free_slot');
  assert.equal(await c(s, 'twice Ann'), 'busy busy');
  assert.equal(await c(s, 'make Ann Jo Four 1990-01-31'), 'no_free_slot');
  assert.equal(await c(s, 'list Ann'), "1 Marcus O'Neil nil nil; 2 Jo One nil nil; 3 José Núñez-Díaz nil nil");
  await s.run('onyx status', /0 players, 0 loading, 1 picking a character/);
  await s.run('onyx player 1', /They are picking a character/);
  await play(s, 'Ann', 'Marcus');
  assert.equal(await c(s, 'make Ann Jo Five 1990-01-31'), 'not_choosing');
  assert.equal(await c(s, 'pick Ann Jo'), 'not_choosing');
  assert.equal(await c(s, 'delete Ann Marcus'), 'not_choosing');
  await s.run('onyx player 1', /plays Marcus O'Neil, character 1/);
  await s.run('onyx characters 1', /slot 3: José Núñez-Díaz, character 2, born 2000-02-29/);
}));

test('money, job and data belong to the character, and so does the log', () => withServer({}, async s => {
  await choosing(s, 'Ann');
  await c(s, 'make Ann Marcus Vale 1994-03-12'); await c(s, 'make Ann Elena Duarte 2001-11-30');
  await play(s, 'Ann', 'Marcus');
  assert.equal(await c(s, 'now Ann bag'), 'Marcus Vale 500 unemployed nil');
  await s.run('onyx money 1 add cash 250', /now has \$750/);
  await s.run('onyx job 1 police 2', /Sergeant/);
  await c(s, 'set Ann bag phone');
  let from = s.lines.length;
  assert.equal(await c(s, 'leave Ann'), 'true');
  await s.line(/LEFT Ann character/, from); await s.line(/CHOOSING Ann/, from);
  assert.equal(await c(s, 'nothing Ann'), 'ok');
  assert.equal(await c(s, 'list Ann'), '1 Marcus Vale 750 Police; 2 Elena Duarte nil nil', 'also before it is saved');
  await play(s, 'Ann', 'Elena');
  assert.equal(await c(s, 'now Ann bag'), 'Elena Duarte 500 unemployed nil');
  await s.run('onyx money 1 set cash 1', /now has \$1 /);
  await c(s, 'leave Ann'); await play(s, 'Ann', 'Marcus');
  assert.equal(await c(s, 'now Ann bag'), 'Marcus Vale 750 police phone');
  await sleep(3500);
  await c(s, 'leave Ann');
  assert.equal(await c(s, 'list Ann'), '1 Marcus Vale 750 Police; 2 Elena Duarte 1 Unemployed', 'from the database');
  const logs = await s.sql("SELECT l.text, c.first_name AS who FROM logs l JOIN characters c ON c.id = l.character WHERE category = 'money' ORDER BY l.id");
  assert.deepEqual(logs.map(l => l.who), ['Marcus', 'Elena']);
  await s.run('onyx logs 30', /\[money\] Ann \(Elena Duarte\): /);
}));

test('a restart of Onyx goes on with the same one, a new visit asks again', () => withServer({}, async s => {
  await choosing(s, 'Ann');
  await c(s, 'make Ann Marcus Vale 1994-03-12'); await c(s, 'make Ann Elena Duarte 2001-11-30');
  await play(s, 'Ann', 'Elena');
  await s.run('onyx money 1 set cash 77', /now has \$77/);
  let from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/LOADED Ann id=1 join=false/, from);
  assert.equal(await c(s, 'now Ann bag'), 'Elena Duarte 77 unemployed nil');
  // While choosing, a restart brings back the choice.
  await c(s, 'leave Ann');
  from = s.lines.length;
  await s.run('restart onyx');
  await s.line(/CHOOSING Ann/, from);
  await sleep(500);
  assert.ok(!s.lines.slice(from).some(l => /LOADED Ann/.test(l)));
  await play(s, 'Ann', 'Elena');
  await sleep(300);
  await s.kill(); await s.start(); await s.line(/Onyx \S+ is ready/);
  await choosing(s, 'Ann');
  assert.match(await c(s, 'list Ann'), /2 Elena Duarte 77 Unemployed/);
}));

test('the choice comes again after a dropped connection', () => withServer({}, async s => {
  await choosing(s, 'Ann');
  const from = s.lines.length;
  s.bots[0].kill('SIGKILL');
  s.connect('Ann');
  await s.line(/CHOOSING Ann/, from);
  assert.equal(await c(s, 'make Ann Jo Reyes 1990-01-31'), 'Jo Reyes, slot 1, 1990-01-31');
}));

test('deleting frees the slot, gives no new start money, and staff can undo it', () => withServer({}, async s => {
  await choosing(s, 'Ann');
  for (const n of ['One', 'Two', 'Three']) await c(s, `make Ann Jo${n} Reyes 1990-01-31`);
  await play(s, 'Ann', 'JoTwo'); await s.run('onyx money 1 set cash 9', /now has \$9/); await c(s, 'leave Ann');
  assert.equal(await c(s, 'delete Ann JoTwo'), 'true');
  assert.equal(await c(s, 'make Ann Again Reyes 1990-01-31'), 'Again Reyes, slot 2, 1990-01-31');
  await play(s, 'Ann', 'Again');
  assert.equal(await c(s, 'now Ann bag'), 'Again Reyes 0 unemployed nil');
  await c(s, 'leave Ann');
  await s.run('onyx restore 2', /no free slot/);
  await s.run('onyx restore 1', /No deleted character has that number/);
  await s.run('onyx restore x', /Use: \/onyx restore/);
  await c(s, 'delete Ann JoOne');
  const from = s.lines.length;
  await s.run('onyx restore 2', /JoTwo Reyes is back/);
  await s.line(/CHOOSING Ann/, from);
  assert.equal(await c(s, 'list Ann'), '1 JoTwo Reyes 9 Unemployed; 2 Again Reyes 0 Unemployed; 3 JoThree Reyes nil nil');
  // Again and again, up to a point.
  for (let i = 5; i <= 10; i++) { await c(s, 'delete Ann JoThree'); assert.match(await c(s, 'make Ann JoThree Reyes 1990-01-31'), /slot 3/); }
  await c(s, 'delete Ann JoThree');
  assert.equal(await c(s, 'make Ann JoThree Reyes 1990-01-31'), 'too_many_today');
}));

test('what players had before there were characters goes to the first one', () => withServer({}, async s => {
  await s.kill();
  const { DatabaseSync } = await import('node:sqlite');
  const db = new DatabaseSync(join(s.dir, 'data/db/onyx.db'));
  // As Onyx 0.5.0 left it.
  db.exec("DROP TABLE characters; DROP TABLE logs; CREATE TABLE logs(id INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER NOT NULL, category TEXT NOT NULL, script TEXT NOT NULL, player INTEGER, text TEXT NOT NULL, data TEXT)");
  db.close();
  await s.start(); await s.line(/Onyx \S+ is ready/);
  await choosing(s, 'Ann');
  await s.kill();
  await s.sql(`UPDATE players SET data = '{"money":{"v":{"cash":12345,"bank":5},"s":"owner"},"job.saved":{"v":{"name":"police","grade":1},"s":"server"},"bag":{"v":"old","s":"all"}}'`, false);
  await s.start(); await s.line(/Onyx \S+ is ready/);
  await choosing(s, 'Ann');
  await c(s, 'make Ann Marcus Vale 1994-03-12'); await c(s, 'make Ann Elena Duarte 2001-11-30');
  assert.equal(await c(s, 'list Ann'), '1 Marcus Vale 12345 Police; 2 Elena Duarte nil nil');
  assert.equal((await s.sql('SELECT data FROM players'))[0].data, '{}');
  await play(s, 'Ann', 'Marcus');
  assert.equal(await c(s, 'now Ann bag'), 'Marcus Vale 12345 police old');
}));

test('damaged data of one character leaves the others alone', async () => {
  const s = new Server();
  try {
    await s.start(); await s.line(/Onyx \S+ is ready/);
    await choosing(s, 'Ann');
    await c(s, 'make Ann Marcus Vale 1994-03-12'); await c(s, 'make Ann Elena Duarte 2001-11-30');
    await s.sql("UPDATE characters SET data = '{broken' WHERE id = 1", false);
    const from = s.lines.length;
    assert.equal(await c(s, 'pick Ann Marcus'), 'not_loaded');
    await s.line(/COULDN'T LOAD Marcus Vale \(character 1\) of Ann/, from); await s.line(/CHOOSING Ann/, from);
    await play(s, 'Ann', 'Elena');
    await c(s, 'leave Ann');
    assert.equal(await c(s, 'list Ann'), '1 Marcus Vale nil nil; 2 Elena Duarte 500 Unemployed');
    await s.run('stop onyx', /onyx stopped/); await sleep(300);
    assert.equal((await s.sql('SELECT data FROM characters WHERE id = 1'))[0].data, '{broken');
  } finally { await s.remove(); }
});

test('without characters, everything belongs to the player', () => withServer({ change: setting('Config.characters.enabled = false') }, async s => {
  let from = s.lines.length;
  s.connect('Ann'); await s.line(/LOADED Ann/, from);
  assert.equal(await c(s, 'now Ann bag'), 'nil 500 unemployed nil');
  assert.equal(await c(s, 'leave Ann'), 'no_character');
  assert.equal(await c(s, 'zone Ann'), '0');
  await c(s, 'set Ann bag phone');
  await sleep(3500);
  assert.equal(JSON.parse((await s.sql('SELECT data FROM players'))[0].data).bag.v, 'phone');
  assert.equal((await s.sql('SELECT count(*) n FROM characters'))[0].n, 0);
}));

test('XEL has its own, also when it starts late', () => withServer({
  extra: [[fake, 'xel_core']],
  change: to => { const f = join(to, 'xel_core/resource.toml'); writeFileSync(f, readFileSync(f, 'utf8') + '\nautostart = false\n'); },
}, async s => {
  await choosing(s, 'Ann');
  const from = s.lines.length;
  await s.run('start xel_core', /xel_core \S+ ?started|xel_core +started/);
  s.connect('Bob');
  await s.line(/LOADED Bob/, from); await s.line(/LOADED Ann/, from);
  assert.equal(await c(s, 'leave Ann'), 'no_character');
}));

// The script with the screen: `click <source> <json>` is a click in that player's page.
const clicks = to => appendFileSync(join(to, 'onyx_characters/server.luau'), `
register_command("click", function(_, args)
    act(tonumber(args[1]), args[2], json.decode(table.concat(args, " ", 3)))
end)
local send = net.emit
net.emit = function(to, name, ...) print("SENT " .. to .. " " .. name .. " " .. json.encode({ ... })) return send(to, name, ...) end
`);
test('the screen: alone while choosing, and what it answers', () => withServer({ change: to => { mkdirSync(to, { recursive: true }); clicks(to); } }, async s => {
  await choosing(s, 'Ann');
  const click = (name, data, want) => s.run(`click 1 ${name} ${JSON.stringify(data)}`, want);
  await s.line(/SENT 1 onyx_characters:open/);
  assert.equal(await c(s, 'zone Ann'), '900001');
  await click('create', { first: 'X', last: 'Vale', birth: '1994-03-12' }, /refused \["A name has 2 to 20 letters\."\]/);
  await click('create', { first: 'Marcus', last: 'Vale', birth: '2025-01-01' }, /refused \["A character is 18 to 90 years old\."\]/);
  await click('create', { first: 'Marcus', last: 'Vale', birth: '1994-03-12', slot: 2 }, /made \[1\]/);
  await click('pick', { id: 'x' }, /refused \["That character isn't there any more\."\]/);
  for (const rubbish of ['nothing {}', 'pick 5', 'create []', 'delete {"id":[]}']) await s.run(`click 1 ${rubbish}`);
  await click('pick', { id: 1 }, /SENT 1 onyx_characters:close/);
  await sleep(200);
  assert.equal(await c(s, 'zone Ann'), '0');
  const from = s.lines.length;
  await click('delete', { id: 1 }); await click('pick', { id: 1 }); await sleep(300);
  assert.ok(!s.lines.slice(from).some(l => /SENT/.test(l)), 'no answer to who plays');
}));

test('it says so when no script shows the choice', () => withServer({}, async s => {
  await s.run('stop onyx_characters', /onyx_characters stopped/); await s.run('stop onyx_test', /onyx_test stopped/);
  s.connect('Ann');
  await s.line(/Ann \(#1\) can't pick a character: no script shows the choice\. Type: start onyx_characters/, 0, 14000);
}));
});
