# Handoff
Onyx 0.14.0, branch `core-base`. Functions: docs/api.md. Tests: docs/testing.md, all passed. Look functions up in FasterMP's own docs (its repo, `docs/modding/`), not SixStarMP's.
## Done
- Core: players, money, jobs, staff ranks, shared data, log, permissions for scripts
- Characters, 3 for each player (`onyx_characters`), and gangs (`onyx/gangs/`)
- Items through Phantom Inventory 0.12.0 (its repo, branch `onyx`; its tests: `tests/onyx.test.mjs`)
- The game's stores and ATMs with Onyx money (`onyx_stores`), on the bundled `wallet`
- Owned cars, keys, lock, wrecks, garages, 10-minute tow and impound lot (`onyx_cars`, F6, own database). Design: docs/garages.md
- Doors through Phantom Doorlock 1.5.0 (its repo, branch `onyx`; its tests: `tests/onyx.test.mjs`). Design: docs/doors.md
- One "who is nearby" check for all scripts (`onyx/server/nearby.luau`), admin menu (`onyx_admin`, F10), example (`onyx_example`)
- Radar and entity finder in the admin menu (`onyx_admin/server/radar.luau`), more powers for each rank. Ranges and ranks: its config
- The HUD (`onyx_hud`, with `onyx_hud_tilt`): every player moves, reshapes and recolors it with `/hud`, saved on their PC. Design: docs/hud.md
- The job menu (`onyx_ui`, F5, `server/actions.luau`): a wheel with the lines of a player's job and the lines for everyone. Scripts add lines with `RegisterAction`; every pick is checked again on the server. docs/api.md "The job menu", tests/actions.test.mjs
- XEL scripts on Onyx alone, step 7a: the stand-in `extras/xel_core`, and Onyx's own screens and places (`onyx_ui`, `/place`). XEL's template, dice, shops, robbery and school run with not a line changed. What works and what doesn't: docs/xel-scripts.md. Their checks need `XEL=` (docs/testing.md)

## Not tested in the game
Nothing has been. Check first: the screens (mouse, keys, focus, and if the owner likes the look), holding players still while they pick, their own zone, every admin action, cash and switching characters in the inventory (its TESTING.md). Stores: `/bought` for the real codes, if food leaves the game's bag, one buy that gives many (ammo), taking cash out at an ATM with $20,000 showing, being busted (paid twice?). Cars: U and Left Alt, the engine staying off, a wreck, and "Write down its look" on a tuned car.
Garages: the height of the signs and rings, the map marks, the people, E and F, cars coming out on their spots, the tow truck, "Go there". Doors: the scan, the entity finder and aim mode, icons and prompts at a real door, if it holds for everybody, the editor opening from F10, police alerts.
Radar: if things sit where they should on it, aiming, repair, flip and sit in (they go there and take the car over first), clearing traffic, locking a door. HUD: the list at the end of docs/hud.md. XEL scripts: all of it. First the menus and forms of `onyx_ui`, `/place`, a shop shelf, a hold-up, and a driving test driven to the end (no check can sit in a car). Job menu: F5 and its keys in the game (1 to 0, Q W, Z X C V, Tab, Enter, Esc are assumed key names; only F5 is checked), the look over the game, and that walking stops while it is open.

## Decisions
- Money, job, gang, items and script data belong to the character. Staff ranks and bans to the player.
- Deleting a character only hides it, `/onyx restore`. Start money for a player's first 3 characters only, at most 10 new ones a day.
- Cash is only Onyx money: shown and handed over in the inventory, never dropped or stored.
- Stores: the game takes the money, Onyx books it or puts it back. Payouts off. Only listed things go to the inventory, at our price. Guns stay in the game. $20,000 cash shows at most.
- Scripts must be allowed to change money, jobs, gangs, items, cars, doors or characters (`config/access.luau`).
- Gangs: no pay or duty, bosses can't invite yet.
- HUD: the owner approved the look on 2026-12-24 (teal hexagons are the default). No revs or gears, and nothing made up: what the game can't tell stays off. Scripts add to it with one `Set` call.
- Doors stay Phantom Doorlock's: one door script, Onyx only says who somebody is. A player on a door is their character. Needs `empty_world = true`, 256 doors at most.
- Radar: on duty only. Helper 50 m, mod 150 m, admin the whole map. An owned car is only sent home. Doorlock's own finder stays look and copy. Map objects can't be moved.
- The stand-in is called `xel_core`, so it can't run beside the real XEL. It keeps nothing of its own: what a XEL script keeps on a player is saved with the character. An account the server lacks (XEL's `dirty`) is refused and the owner reads which one, once.
- With XEL on the server, XEL keeps money, items, jobs and characters. Gangs and owned cars are off until chunk 9.
- Owned cars belong to the character and are never deleted. Wreck 10 min, one of one 60.
- Left empty 10 minutes outside a garage: towed, $250. After a restart it is in its garage, free. Numbered cars: never more than `count`. No selling between players yet.
- Ranks come from the server's permissions, `onyx.rank.<name>`, never from names. Admin and up: garages, giving or taking a car, finishing a repair, freeing one. Mod: bringing one, sending it home.
- One car resource with sections. QBCore, then Qbox, ESX only if asked. Pages: map-table look, 1600x900 scaled, teal #2ee6c8, amber #ffb547, rose #ff5d7d.

## Chunks, in order
7. XEL scripts on Onyx alone, nothing changed in them. Design: docs/xel-scripts.md. 7a is built. 7b (company accounts and the job wheel) is APPROVED by the owner: build straight from docs/job-accounts-and-wheel.md (build notes at its end, pictures docs/job-wheel-*.jpg), no new design round. Built of 7b: company accounts in the core (`server/companies.luau`, tests/companies.test.mjs); the shipped job files `jobs/services.luau` (taxi, fisher, courier, cardealer) and `jobs/mechanic.luau`, listed last so an owner's job of the same name wins (tests/jobfiles.test.mjs); staff who are away: `GetJobMembers`, `GetCharacter`, `SetCharacterJob` (end of `server/jobs.luau`, the SQL in `store.luau` "the job of somebody away", `Characters.opening`, tests/members.test.mjs, docs/api.md "Jobs"). The wheel is built too (see Done; the core got `GetCommands` for it). Next, in the build notes' order: the stand-in's translations (`extras/xel_core`: XEL's job actions and company money onto `RegisterAction` and the company accounts), one test for each XEL job script, the rest of docs/api.md. Then Onyx's own ambulance job (short design and mockups first, reference at the end of that file), police, then 7c cars and the rest. Left from 7a: no check drives a school's route to the licence (a `sit` command in tests/resources/xel_probe.luau would open it) or passes the theory on the school's own page, no console line for an item the server lacks (the pawn shop's `goldwatch`), and some "nothing happened" checks in tests/xel_robbery.test.mjs only sleep. 8. QBCore scripts, then Qbox. 9. Onyx next to the real XEL (docs/xel.md). 10. Settings panel in the game, 11. starter script, docs, release
