// What the checks of XEL scripts on Onyx share: the server with the stand-in and the scripts in it,
// and how a check asks, types, uses and answers. They need XEL's own scripts:
// XEL=<the resources folder of XEL>, and for items INVENTORY=<the phantominventory folder>.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { root, sleep, uiProbe, withServer } from './harness.mjs';
export { root, sleep, uiProbe, withServer };

export const { XEL, INVENTORY } = process.env;
export const skip = XEL ? false : 'no XEL, see the top of this file';
export const skipItems = XEL && INVENTORY ? false : 'no XEL or no INVENTORY, see the top of this file';
export const inventory = { extra: [[INVENTORY, 'phantominventory']], change: uiProbe };
export const standIn = [join(root, 'extras/xel_core'), 'xel_core'];
export const script = name => [join(XEL, name), name];

// The probe goes in first, so the script works with its net and its commands.
export const probe = (...names) => to => {
  for (const name of names) {
    writeFileSync(join(to, name, 'probe.luau'), readFileSync(join(root, 'tests/resources/xel_probe.luau'), 'utf8').replace('__NAME__', name));
    const manifest = join(to, name, 'resource.toml');
    writeFileSync(manifest, readFileSync(manifest, 'utf8').replace('server_scripts = [', 'server_scripts = ["probe.luau", '));
  }
};
export const on = (names, fn, more = {}) => withServer({
  extra: [standIn, ...names.map(script), ...(more.extra ?? [])],
  change: to => { probe(...names)(to); more.change?.(to); },
}, fn);
// What a function of Onyx gives, asked through the SDK by the test script.
export const sdk = async (s, name, ...args) => JSON.parse((await s.run(`sdk ${name} ${JSON.stringify(args)}`, /RESULT (.*)/))[1]);
// A player types a command of the script, and what came of it: the line the pattern finds.
export const types = (s, name, source, line, pattern) => s.run(`p_${name} cmd ${source} ${line}`, pattern);
export const sent = m => JSON.parse(m.input.match(/ SENT \S+ \S+ (.*)$/)[1]);
// What the script sends to a game next, after `does` (a console line).
export const next = async (s, does, event, source = 1) => {
  const from = s.lines.length;
  await s.run(does);
  return sent(await s.line(new RegExp(` SENT ${event} ${source} `), from));
};
// The game of a player sends something: to Onyx's places, or to the script.
export const game = (source, event, ...values) => `act ${source} ${event} ${JSON.stringify(values)}`;
export const answers = (name, source, id, value) => `p_${name} act ${source} xel:ui:result ${JSON.stringify([id, value])}`;
// Onyx takes a use of a place from a player only every 0.7 seconds.
export const USE_EVERY = 800;
export const money = async (s, source = 1) => (await sdk(s, 'GetMoney', source, 'cash'))[0];

// What a script of XEL asks its core for, as XEL's kit asks it: `done`, what changed, yes or no, and the answer.
export const rpc = async (s, method, ...args) => {
  const [done, list, ok, ...rest] = JSON.parse((await s.run(`p_${s.asks ?? 'xel_dice'} rpc ${method} ${JSON.stringify(args)}`, / RPC (.*)/))[1]);
  assert.equal(done, 'done', method);
  const changes = Array.isArray(list) ? list : []; // nothing changed: an empty table is {} in JSON
  return { changes, ok, rest, keys: changes.map(c => `${c[0]} ${c[1]}`).sort() };
};
export const refused = async (s, why, method, ...args) => assert.deepEqual((({ ok, rest }) => [ok, rest[0]])(await rpc(s, method, ...args)), [false, why], method);


// The template doesn't start with the server. Most scripts do, before Onyx is ready.
export const early = to => {
  const manifest = join(to, 'xel_template/resource.toml');
  writeFileSync(manifest, readFileSync(manifest, 'utf8').replace('autostart = false', ''));
};


// The stand-in itself with the probe in it: what it sends to the games, and what they send to it.
export const core = { change: to => probe('xel_core')(to) };
export const tells = (s, event, source, from) => s.line(new RegExp(` SENT ${event} ${source} `), from).then(sent);
export const times = (s, event, from) => s.lines.slice(from).filter(l => l.includes(` SENT ${event} `)).length;
