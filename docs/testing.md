# Testing

The tests start a real FasterMP server with Onyx on it, and FasterMP's test bots
join. Only the game is missing, so what players see still needs a check in game.

You need Node.js 22.13 or later and FasterMP's server, build 199 or later:

```
git clone https://git.gtahub.st/FasterMP/FasterMP
cd FasterMP
cargo build --release -p sixm-server
```

Then, in this repo:

```
SIXM_SERVER=../FasterMP/target/release/sixm-server node --test tests/*.test.mjs
```

`VERBOSE=1` shows what the server writes.

`tests/items.test.mjs` and `tests/stores.test.mjs` need Phantom Inventory:
`INVENTORY=<its phantominventory folder>`. Without it, the parts that use items are
skipped. The larger tests of the two
together are in its repo: `tests/onyx.test.mjs`.

`tests/doors.test.mjs` needs Phantom Doorlock in the same way: `DOORLOCK=<its phantomdoorlock
folder>`.

`tests/xel_scripts.test.mjs` runs scripts written for XEL on Onyx alone, with `extras/xel_core`
answering them. It needs XEL's own scripts: `XEL=<the resources folder of XEL>`, and for the
checks with items `INVENTORY=` as above. Without `XEL` all of its checks are skipped, without
`INVENTORY` the ones with items. What those checks share is in `tests/xel_kit.mjs`. The check of
`Exchange` in `tests/go_between.test.mjs` needs `INVENTORY=` too.

Five of the files don't need the server:

- `tests/page.test.mjs`, `tests/characters_page.test.mjs`, `tests/cars_page.test.mjs` and
  `tests/hud_page.test.mjs` click through the admin menu, the character screen, My cars, the
  garage, the impound lot and the HUD in a real browser. They need Playwright.
  `SHOTS=<folder>` also saves pictures.
- `tests/client.test.mjs` runs the scripts of the game's side with a stand-in for
  the game. It needs the [luau](https://github.com/luau-lang/luau/releases)
  program: `LUAU=<path to luau>`. Without it, that test is skipped.
