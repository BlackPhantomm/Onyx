# Chunk 7b design, second draft (review folded in; not yet approved)

Goal: XEL's job scripts (xel_fishing, xel_delivery, xel_taxi, xel_repair, xel_mechanic,
xel_society, xel_jobcenter, xel_jobs) run on Onyx alone, unchanged, as far as money, jobs and
menus go. Cars, keys, stashes, revive/heal and holding a cuffed player stay for 7c.

Rule kept from 7a: the stand-in (extras/xel_core) keeps nothing of its own. What is new
lives in Onyx; the stand-in only translates.

## Approaches

1. In the core, for every script (picked). Company accounts and the job menu are Onyx's
   own; the stand-in translates. Any Onyx script can use them, and money stays in one
   place with one log and one save path.
2. In the stand-in only. Smaller, but the stand-in would keep money of its own (breaks the
   7a rule), and Onyx scripts could not use company accounts or the menu.
3. Company money as a player-like record ("a bank account with no player"). Reuses
   Money.change, but every player function would need a second kind of owner. More risk in
   the money code for no gain.

## 1. Company accounts (core, resources/onyx)

- A job has a shared account when its job file says `account = true` on the job
  (`readJob` copies it). Asked at each call (`Jobs.byName[name].account`), never at load.
  Any other name is refused: `no_such_company` (to XEL scripts `unknown_society`), and the
  owner reads once per script in the console which script wanted which account and how to
  give the job one.
- Table, made in `Store.open`:
  `companies(name TEXT PRIMARY KEY, balance INTEGER NOT NULL DEFAULT 0
  CHECK(balance BETWEEN 0 AND 1000000000000))`.
  All rows are loaded in the same chain as `globals`, before `Core.ready`, and kept
  whatever the jobs are. Onyx never deletes or zeroes a row: a balance outlives a job that
  is switched off and comes back with it. A row that is not a whole number in range stops
  the start with a clear line (only a hand edit can cause it).
- Functions:
  - `GetCompanyMoney(name)` -> number. No right needed (like `GetMoney`).
  - `AddCompanyMoney(name, amount, reason?)`, `RemoveCompanyMoney(name, amount, reason?)`.
  - `PayCompany(source, name, account, amount, reason?)`: from a player's cash or bank to
    the company. `PayFromCompany(...)`: from the company to the player.
  - The four changing ones need the existing right `money` (no new right), answer
    `nil, "loading"` before `Core.ready`, and `nil, "xel_keeps_it"` when the real XEL is on
    the server (the read too). Amounts: whole, 1..1e12; the balance stays in 0..1e12
    (`not_enough_money`, `account_full`).
  - Both sides are checked first, then both written with no call in between, or nothing.
- Saving: `Store.companies` (set of changed names) + `Store.companyChanged(name)`;
  counted in `Store.waiting()`; the balance is read at batch time; `send()` clears the
  names and puts them back when the transaction fails; `Store.last()` covers them at stop.
  `nextBatch` writes changed companies first (upsert, a few bytes each), then the player
  rows marked `Store.first` (set by PayCompany, PayFromCompany and TransferMoney), then the
  other players up to the 400 KiB limit. Honest rule: both rows of a payment go in the same
  transaction unless more than one batch of such rows waits at once. The comment at
  store.luau:22-24 is corrected to say the same.
- Log, category `money`, in the script's name, with the paying player when there is one:
  `+$120 company taxi, now $4,320: Share of a taxi ride`. Event after both writes:
  `onyx:companyMoneyChanged(name, now, change, reason, source)`.
- Left out of 7b: a company part on `ChangeMoney` / `Exchange` (only xel_farm asks; it
  does not fit the order `Items.exchange` works in), `society.history`, wages paid from
  the company, the boss's balance on the HUD (HUD chunk), paying a player who has left
  (refused, nothing taken).

## 2. Jobs

- Shipped job files: `resources/onyx/jobs/services.luau` (section "services": taxi,
  fisher, courier, cardealer) and `resources/onyx/jobs/mechanic.luau` (section "mechanic",
  so XEL's job type comes out as `mechanic` and xel_repair / xel_mechanic see their
  mechanics). Each job has a boss grade and `account = true`. Shipped police and ambulance
  get `account = true`. A job of the same name in the owner's own files wins (existing
  LEFT OUT line); `enabled = false` in the file turns the shipped ones off.
- `GetJobs()` rows gain `account`; the stand-in passes it on as `society`
  (today hard-coded false).
- Staff list: `GetJobMembers(name, fn)` -> up to 500 rows
  `{ character, name, grade, gradeLabel, here }`, away ones included. Built from two
  sources: the database (`deleted IS NULL`, only id, names and the job fields), minus every
  character that is connected or still waiting to be saved, plus those records from memory.
  Every row goes through `Jobs.describe`. One query in flight per job name; askers that
  arrive meanwhile share its answer. The default job is refused (`no_such_job`).
- Away staff: `GetCharacter(id, fn)` (plain key lookup) and
  `SetCharacterJob(id, job, grade, fn)` (right `jobs`), decided in memory, in this order:
  connected -> `Jobs.set`; record still waiting to be saved -> patch that record's
  `job.saved` and mark it changed; somebody is opening this character right now -> `busy`;
  else one statement that patches only the job field of the saved row (`json_set`;
  fallback compare-and-swap on the text that was read, retried once).
- Stand-in: `job.members`, and `character.get` / `job.set` for a character that is not
  connected, answer "later" and send the answer by `xel:rpc:<script>`. Row mapping:
  character -> citizenid, name -> fullname, grade = level number, here -> online.
- Left out of 7b: `AddJob` / `registry.job` (only xel_casino asks; it lets a script with
  the right `jobs` create pay and accounts, so it needs its own rules: comes with the
  casino).

## 3. The job menu (onyx_ui, Onyx's own, for any script)

- `RegisterAction(name, def, fn)` / `RemoveAction(name)` in onyx_ui. def: `label` (60),
  `description?` (120), `icon?` (a name from Onyx's own small icon set; unknown -> a
  plain default), one of `jobs = {...}` / `sections = {...}` / `everyone = true` (none ->
  `bad_value`, so a forgotten job list never becomes a public line), `grade?`,
  `target?` ("player": done to somebody within `reach` metres, 1..15, default 3; left
  out: no target), `order?`. Owned by the calling script (a go-between passes `by`, as
  for places), keyed by owner + name, dropped when the script stops, capped per script.
- One menu on one key. New `onyx_ui/config.luau` (onyx_ui's first settings file):
  `actions_key = "F5"`, "" turns it off; a wrong key name is said once in the console.
  XEL has two (F6 job menu, F5 actions); F6 is Onyx's cars menu, so both become this one.
- Opening: the client asks only while no other screen is open and at most once a second.
  The server sends the lines of your job (your grade or lower) and the lines for
  everyone, the people within reach (nearest first, Onyx's own nearby list), and for each
  line whether it can be done now and, if not, why in plain words: "Go on duty first.",
  "Nobody is close enough.". No lines at all: the key does nothing.
- Picking: the page sends line + chosen person. The server reads the line again, checks
  the character is still the same, job, grade, duty, and that the chosen person is still
  within the line's reach, then calls `fn(source, target, name, by)`. Refusals are a
  notice, never a script error.
- Stand-in: passes `action.register` / `action.remove` on (`types` -> sections: law ->
  police, medical -> ems, else same name; `everyone = true`; `nearest = false` -> no
  target, the script picks for itself as in XEL), hands over one shared function, and
  turns a pick into `xel:jobAction(source, script, name, target)` for a player it has
  loaded. Lines aimed at a car, npc, model or zone are answered true and not shown
  (said once in the console): targeting things in the world is 7c.
- The look: see the mockups (the winner of the redesign), not the plain list.

## 4. Weapon licence

No new code: xel_jobs' "Licences" line gives and takes weapon / driver / bike / truck,
stored as the character's saved `licences` (7a). xel_shops already reads it.

## 5. What works after 7b

- xel_fishing, xel_delivery, xel_taxi, xel_repair, xel_mechanic, xel_society,
  xel_jobcenter: all of it.
- xel_jobs: duty, Fine (into the police account), Licences, Escort lines as far as they
  need no body functions. Handcuff sets the saved flag, but holding the player (no
  walking, no weapons) comes with 7c, as do Search (stash), Revive, Treat wounds and the
  fleet (cars, keys): those say "can't do yet" once in the console.
- The cardealer job and its account ship now; selling a car waits for 7c.

## 6. Tests

- Core: company accounts (limits, refusals, all-or-nothing with a player's money, saved
  and loaded again, refused without `money`, refused while loading and with the real XEL,
  a refused transaction stays dirty and is saved next time, PayCompany during a large
  save keeps both rows together, log lines); GetJobMembers (away, unsaved, deleted,
  never played); SetCharacterJob (connected, just left, disconnected without leaving the
  character, away); shipped job clash; `society` true for the seven company jobs.
- onyx_ui: actions (job / section / everyone, grade, duty, reach, chosen person out of
  reach, two owners with the same name, gone when the script stops, key off).
- XEL: one test file per job script run unchanged on a real server with bots, incl. a
  mechanic on duty passing xel_repair's and xel_mechanic's check.

## Build notes (worked out, nothing built yet)

The owner approved this design and the wheel on 2026-12-24. The look: `docs/job-wheel-*.jpg`,
and `docs/job-wheel-mock.html` is the page to port into `resources/onyx_ui/ui/` (without its
backdrop and fonts).

**Saving (`server/store.luau`)**
- `companies` table goes into the list in `Store.open`; its rows are read before the globals
  and handed to `main.luau`, which fills `Companies.balance` before `Core.ready`. A row whose
  balance is not a number from 0 to 1e12 stops the start with a clear line.
- New: `Store.companies` (changed names), `Store.first` (player rows to write first),
  `Store.companyChanged(name)`, `Store.together(record)`.
- `nextBatch`: companies first, one upsert for up to 100 of them
  (`INSERT INTO companies(name, balance) VALUES (?, ?), ... ON CONFLICT(name) DO UPDATE SET
  balance = excluded.balance`), balance read at that moment; then the rows in `Store.first`;
  then the other players, same byte limit. `send` clears both sets and puts them back when the
  transaction fails. `Store.waiting()` counts companies. Correct the comment at lines 22-24.
- `Money.transfer` marks both records with `Store.together`.

**`server/companies.luau`** (new, after `server/jobs.luau` in resource.toml)
- `known(name, script)`: `Core.goodKey(name)` and `Jobs.byName[name].account`, else
  `nil, "no_such_company"` and one console line for each script and name (20 for a script at
  most; no "error" or "couldn't" in it, the tests read those as failures).
- `Companies.get / add / remove / pay / payOut`. Pay: check the company side first (known,
  `Core.goodAmount`, balance + amount within `Core.LIMITS.money`), then `Money.remove` on the
  player, and only when that worked write the company, `Store.together(record)`,
  `Store.companyChanged(name)`. PayOut the other way round with `Money.add`. Reasons use
  Onyx's words (`not_enough`, `too_much`, `bad_amount`); the stand-in turns them into XEL's.
- Answers: Add and Remove give the company's new balance; Pay and PayOut the player's, then
  the company's.
- `readJob` in `jobs.luau` gets `account = job.account == true`.

**`server/api.luau`**: a `ready(fn)` wrapper (`nil, "loading"` before `Core.ready`), and
`guarded("money", n, fn, plain)` for the two that take no player.

**Members and away characters**: kind `c` when `Characters.on()`, else `p`. The members query
reads `json_extract(data, '$."job.saved".v')` where `deleted IS NULL`, drops every row whose
record is in memory (`Players.bySource`, `Store.players`, `Store.writing`) and adds those
records instead. `SetCharacterJob` for an away row: one `UPDATE ... json_set(...)` (a test
must show FasterMP's SQLite has `json_set`; if not, compare and swap on the text, tried
twice). `busy`: a `Characters.opening[id]` mark set in `Characters.play`.

**Wheel (`onyx_ui`)**: the client holds the state as it does for the menu, the page only draws.
- Client to server `onyx_ui:wheel` (only while no screen is open, once a second at most);
  server to client `onyx_ui:wheel` with `{ id, tab, grade, duty, tone, how, people =
  { { source, name, far } }, actions = { { key = "<owner>/<name>", label, description, icon,
  target, job, no } } }`, nothing when there are no lines; client to server
  `onyx_ui:pick(id, key, target)`; the server checks again and calls `fn(source, target,
  name, by)`.
- Keys: job lines `1234567890QW`, everyone lines `ZXCV`, the last key of a full page is More,
  Tab next person, Enter pick, Esc close.
- Page message `{ type = "wheel", tab, grade, duty, tone, how, people, job, all, lit, person }`;
  `{ type = "wheel" }` alone closes it.
- `onyx_ui/config.luau` (`actions_key = "F5"`) in both script lists. Tone: police blue, ems
  rose, others teal.

**Order to build in**: core accounts and their tests, job files, members and away characters,
the wheel, the stand-in's translations, one test for each XEL job script, docs/api.md.

## Next: the ambulance job
The owner's reference is OSP Ambulance Job V2 (function and look, none of its code or
pictures): body map with a wound for each limb, stretcher, blood, hospital screens,
prescriptions, symptoms, medical bag, CPR and other minigames, crutch and wheelchair, x-ray
and fractures, insurance, check-in. Its own short design and mockups come first.
