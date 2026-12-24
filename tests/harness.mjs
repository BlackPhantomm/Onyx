// Starts a real FasterMP server in a temporary folder, with Onyx on it, and lets
// FasterMP's own test bots join. Only the game is missing.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { appendFileSync, copyFileSync, cpSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createInterface } from 'node:readline';

const here = dirname(fileURLToPath(import.meta.url));
export const root = join(here, '..');
const exe = process.env.SIXM_SERVER && resolve(process.env.SIXM_SERVER);
if (!exe) {
  console.error('Set SIXM_SERVER to a sixm-server program (docs/testing.md).');
  process.exit(2);
}
export const sleep = ms => new Promise(r => setTimeout(r, ms));

export class Server {
  constructor({ change, extra = [] } = {}) {
    this.dir = mkdtempSync(join(tmpdir(), 'onyxtest-'));
    this.lines = [];
    this.bots = [];
    const to = join(this.dir, 'resources');
    mkdirSync(to);
    for (const name of ['onyx', 'onyx_cars', 'onyx_example', 'onyx_admin', 'onyx_characters', 'onyx_stores', 'onyx_ui']) cpSync(join(root, 'resources', name), join(to, name), { recursive: true });
    for (const name of ['onyx_test', 'onyx_fivem']) cpSync(join(here, 'resources', name), join(to, name), { recursive: true });
    cpSync(join(root, 'resources/onyx/sdk/onyx.luau'), join(to, 'onyx_test/onyx.luau'));
    for (const [from, name] of extra) cpSync(from, join(to, name), { recursive: true });
    writeFileSync(join(this.dir, 'server.toml'), '');
    // The scripts of the tests may do everything, unless a test says otherwise.
    appendFileSync(join(to, 'onyx/config/access.luau'),
      '\nConfig.access.scripts = { onyx_test = { money = true, jobs = true, gangs = true, items = true, characters = true, cars = true, doors = true }, phantomdoorlock = { doors = true }, onyx_fivem = { money = true }, onyx_admin = { money = true, jobs = true, gangs = true, cars = true }, onyx_cars = { cars = true, money = true }, onyx_characters = { characters = true }, onyx_stores = { money = true, items = true } }\n');
    change?.(to);
  }
  async start() {
    this.lines.length = 0;
    this.process = spawn(exe, ['--who', 'home', '--no-open-port', '--no-ambient', '--bind', '127.0.0.1:0'], { cwd: this.dir });
    this.process.stdin.on('error', () => {});
    for (const s of [this.process.stdout, this.process.stderr]) {
      createInterface({ input: s }).on('line', l => {
        this.lines.push(l);
        if (process.env.VERBOSE) console.log('   |', l);
      });
    }
    this.address = (await this.line(/sixm-server on (\S+)/))[1].replace('0.0.0.0', '127.0.0.1');
    return this;
  }
  async line(pattern, from = 0, ms = 10000) {
    const end = Date.now() + ms;
    for (;;) {
      for (const l of this.lines.slice(from)) {
        const m = l.match(pattern);
        if (m) return m;
      }
      if (Date.now() > end) throw new Error(`waited in vain for ${pattern}. Last lines:\n${this.lines.slice(-15).join('\n')}`);
      await sleep(20);
    }
  }
  async run(command, pattern) {
    const from = this.lines.length;
    this.process.stdin.write(command + '\n');
    return pattern && this.line(pattern, from);
  }
  // One step of tests/resources/onyx_test.
  async step(name, ...values) {
    const m = await this.run(['t', name, ...values].join(' '), new RegExp(`(PASS|FAIL) ${name}\\b.*`));
    if (m[1] === 'FAIL') throw new Error(m[0]);
  }
  // Joins with a key that is kept, so the same name is the same player again.
  async join(name) {
    const from = this.lines.length;
    this.connect(name);
    const m = await this.line(new RegExp(`LOADED ${name} id=(\\S+) join=(\\S+) visits=(\\S+)`), from);
    return { id: m[1], isJoin: m[2], visits: m[3] };
  }
  // `more`: other options of the bot, such as an event to send.
  connect(name, more = []) {
    const bot = spawn(exe, ['bot', this.address, '--name', name, '--stand', '--key', join(this.dir, name + '.key'), ...more], { cwd: this.dir });
    if (process.env.VERBOSE) bot.stdout.on('data', d => console.log('   >', String(d).trim()));
    this.bots.push(bot);
  }
  async sql(query, readOnly = true, name = 'onyx') {
    const { DatabaseSync } = await import('node:sqlite');
    const db = new DatabaseSync(join(this.dir, `data/db/${name}.db`), { readOnly });
    try { return db.prepare(query).all(); } finally { db.close(); }
  }
  // Lines that say a script went wrong.
  errors() {
    // " SENT " is what a probe prints of a message to a game, such as a notice of the kind "error".
    return this.lines.filter(l => /error|CAN'T SAVE|COULDN'T LOAD|NOT STARTED|couldn't/i.test(l) && !/FAIL| SENT /.test(l));
  }
  async kill() {
    if (this.process?.exitCode === null && this.process.signalCode === null) {
      const gone = new Promise(r => this.process.once('exit', r));
      this.process.kill('SIGKILL');
      await gone;
    }
    for (const b of this.bots) b.kill('SIGKILL');
    this.bots.length = 0;
  }
  async remove() {
    await this.kill();
    rmSync(this.dir, { recursive: true, force: true });
  }
}

// A server for one test, and no script may have gone wrong on it.
export async function withServer(options, fn) {
  const s = new Server(options);
  try {
    await s.start();
    await s.line(/Onyx \S+ is ready/);
    await fn(s);
    assert.deepEqual(s.errors(), []);
  } finally {
    await s.remove();
  }
}

// The probe goes in first, so onyx_ui works with its net and player.
export const uiProbe = to => {
  copyFileSync(join(root, 'tests/resources/ui_probe.luau'), join(to, 'onyx_ui/probe.luau'));
  const manifest = join(to, 'onyx_ui/resource.toml');
  writeFileSync(manifest, readFileSync(manifest, 'utf8').replace('server_scripts = [', 'server_scripts = ["probe.luau", '));
};
