# Handoff

Onyx 0.8.0, branch `core-base`. Functions: docs/api.md. Tests: docs/testing.md.

## Done
- Core: players, money, jobs, staff ranks, shared data, log, permissions for scripts
- Characters, 3 for each player (`onyx_characters`), and gangs (`onyx/gangs/`)
- Items through Phantom Inventory 0.12.0 (its repo, branch `onyx` until it is merged):
  `server/items.luau` here, `with_onyx.luau` there. Its tests: `tests/onyx.test.mjs`
- Admin menu (`onyx_admin`, F10), car lists (`onyx_cars`), example (`onyx_example`)
- All tests passed at 0.8.0: real server with test bots, pages in a browser.

## Not tested in the game
Nothing has been. Check first: both screens (mouse, keys, focus, and if the owner likes the
look), holding players still while they pick, their own zone, every admin action, cash and
switching characters in the inventory (its TESTING.md).

## Decisions
- Money, job, gang, items and script data belong to the character. Staff ranks and bans to the player.
- Old player data goes to the first character. Deleting only hides one, `/onyx restore`.
- Start money for a player's first 3 characters only, at most 10 new ones a day.
- Cash is only Onyx money: shown and handed over in the inventory, never dropped or stored.
- Scripts must be allowed to change money, jobs, gangs, items or characters (`config/access.luau`).
- Gangs: no pay or duty, off with XEL until chunk 7, bosses can't invite yet. Two examples.
- Ranks come from the server's permissions, `onyx.rank.<name>`, never from names.
- With XEL on the server, XEL keeps money, items, jobs and characters.
- One car resource with sections. QBCore and Qbox before ESX, ESX only if asked.
- Pages: map-table look, 1600x900 scaled, teal #2ee6c8, amber #ffb547, rose #ff5d7d.
- The all-in-one HUD waits until asked for. Stores can use `player:BuyItem`.

## Chunks, in order
3. The game's own stores and ATMs with Onyx money
4. Owned cars and keys. Wrecked one-of-ones take time to fix, never gone for good
5. Garages
6. Doors and the shared "who is nearby" check
7. XEL: scripts written once work on both
8. QBCore scripts, then Qbox
9. Settings panel in the game
10. Starter script, docs, release
