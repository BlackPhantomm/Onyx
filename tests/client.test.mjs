// The scripts that run in the game, with a stand-in for the game. Needs the `luau`
// program (https://github.com/luau-lang/luau/releases), not FasterMP:
//   LUAU=<path to luau> node --test tests/client.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const luau = process.env.LUAU || 'luau';
const missing = spawnSync(luau, ['--help']).error ? 'no luau program, see the top of tests/client.test.mjs' : false;

// The last one: the files that its manifest puts before client.luau.
for (const [name, client, first = []] of [['client_admin', 'onyx_admin'], ['client_cars', 'onyx_cars'], ['client_characters', 'onyx_characters'], ['client_stores', 'onyx_stores'],
  ['client_ui', 'onyx_ui', ['config.luau']], ['client_hud', 'onyx_hud', ['onyx.luau', 'config.luau', 'value.luau']], ['client_xel', '../extras/xel_core']]) {
  test(`${client}/client.luau`, { skip: missing }, () => {
    const dir = mkdtempSync(join(tmpdir(), 'onyxclient-'));
    try {
      const code = [...first, 'client.luau'].map((f) => `do\n${readFileSync(join(here, '../resources', client, f), 'utf8')}\nend`).join('\n');
      const file = join(dir, 'all.luau');
      writeFileSync(file, readFileSync(join(here, `${name}.luau`), 'utf8').replace('--CLIENT--', () => code));
      const run = spawnSync(luau, [file], { encoding: 'utf8' });
      assert.equal(run.status, 0, run.stdout + run.stderr);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
}
