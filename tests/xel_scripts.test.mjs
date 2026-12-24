// Scripts written for XEL, on Onyx alone: no XEL on the server, and not a line of the
// scripts changed. extras/xel_core answers them. They need XEL's own scripts:
// XEL=<the resources folder of XEL>, and for items INVENTORY=<the phantominventory folder>.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { root, sleep, withServer } from './harness.mjs';

const { XEL, INVENTORY } = process.env;
const skip = XEL ? false : 'no XEL, see the top of this file';
const standIn = [join(root, 'extras/xel_core'), 'xel_core'];
const script = name => [join(XEL, name), name];

// The probe goes in first, so the script works with its net and its commands.
const probe = (...names) => to => {
  for (const name of names) {
    writeFileSync(join(to, name, 'probe.luau'), readFileSync(join(root, 'tests/resources/xel_probe.luau'), 'utf8').replace('__NAME__', name));
    const manifest = join(to, name, 'resource.toml');
    writeFileSync(manifest, readFileSync(manifest, 'utf8').replace('server_scripts = [', 'server_scripts = ["probe.luau", '));
  }
};
const on = (names, fn, more = {}) => withServer({
  extra: [standIn, ...names.map(script), ...(more.extra ?? [])],
  change: to => { probe(...names)(to); more.change?.(to); },
}, fn);
// What a function of Onyx gives, asked through the SDK by the test script.
const sdk = async (s, name, ...args) => JSON.parse((await s.run(`sdk ${name} ${JSON.stringify(args)}`, /RESULT (.*)/))[1]);
// A player types a command of the script, and what came of it: the line the pattern finds.
const types = (s, name, source, line, pattern) => s.run(`p_${name} cmd ${source} ${line}`, pattern);
const sent = m => JSON.parse(m.input.match(/ SENT \S+ \S+ (.*)$/)[1]);

test('the dice script of XEL rolls for a player of Onyx', { skip }, () => on(['xel_dice'], async s => {
  await s.line(/XEL scripts can run here\. Onyx answers them\./);
  await s.join('Ann');
  const [ann] = await sdk(s, 'GetPlayer', 1);
  const [line] = sent(await types(s, 'xel_dice', 1, 'roll 2d6', / SENT chat:add 1 /));
  assert.equal(line.author, ann.character.name);
  assert.match(line.text, /^rolls 2d6: [1-6] \+ [1-6] = \d+$/);
  // Too many dice: the script says so with a notice, which is the stand-in's to show.
  const [notice] = sent(await types(s, 'xel_dice', 1, 'roll 11d6', / SENT xel:ui:notify 1 /));
  assert.equal(notice.type, 'error');
}));
