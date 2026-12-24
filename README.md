# Onyx

Created by BlckPhantom

![Onyx](docs/onyx-banner.jpg)

A framework base that any server can run and any creator can build on.

**Status: early.** The base is written and tested on a real server with test
bots. It hasn't been tested in the game yet, and there is no release date.

## What's here now

| Resource | |
|---|---|
| `resources/onyx` | The core: players, characters, money, jobs, gangs, staff ranks, shared data and the log |
| `resources/onyx_characters` | The screen where players pick or make their character |
| `resources/onyx_admin` | The admin menu |
| `resources/onyx_cars` | Cars that players own, their keys and repairs, and the car lists: police, EMS, trucking, custom |
| `resources/onyx_stores` | The game's own stores and ATMs with Onyx money |
| `resources/onyx_hud` | The HUD: gauges for cars, bikes, boats and aircraft, health, money, compass and voice. Each player moves and recolors it |
| `resources/onyx_hud_tilt` | A small helper for it: how far a vehicle leans |
| `resources/onyx_example` | A small script to copy. It doesn't start by itself |

Items come from [Phantom Inventory](https://github.com/BlackPhantomm/Phantom-Inventory)
0.12.0 or later, in its own repo. Doors come from
[Phantom Doorlock](https://github.com/BlackPhantomm/phantom-doorlock) 1.5.0 or later. Onyx runs
without them too. The settings panel isn't built yet.

## Try it

1. Copy the folders in `resources/` into your server's `resources/`.
2. In the server console: `refresh`, then `start onyx`, `start onyx_characters`,
   `start onyx_cars`, `start onyx_stores`, `start onyx_admin`, `start onyx_hud_tilt` and
   `start onyx_hud`.
3. Settings are in `onyx/config/`, the jobs in `onyx/jobs/` and the gangs in
   `onyx/gangs/`, one file for each section. The two gangs there are examples.
   After a change: `restart onyx`.

Onyx saves in FasterMP's built-in database, so there is nothing else to install.
**Your scripts ask first.** A new script can't change money, jobs, gangs or items until you
allow it. The first time one tries, the console says what to type, such as
`onyx allow my_shop money`. `onyx scripts` lists them. To let every script in, see
`onyx/config/access.luau`.

`/onyx` shows staff how it is doing, a player's data and the log, and changes
money, jobs and gangs. Players have `/money`, `/job`, `/gang` and `/duty`.

If XEL is on the server, it keeps the money and the jobs. Onyx reads them from
it, but can't change them yet. Gangs are off with XEL for now.

Writing a script? Everything is in [docs/api.md](docs/api.md). How it is tested
is in [docs/testing.md](docs/testing.md).

## Characters

![Picking a character](docs/onyx-characters.jpg)

Each player has 3 characters and picks one when they join. Money, the job, the
gang and what scripts save belong to the character. Staff ranks and bans belong to
the player.

- How many, how old they can be and whether players may delete one is in
  `onyx/config/characters.luau`. You can also turn characters off there.
- `/characters` goes back to the screen, on foot and after a minute of playing.
- What players had before there were characters goes to the first one they make.
- A deleted character is only put away. `/onyx restore <number>` brings it back, and
  the number is in `/onyx logs`.
- The start money is for a player's first 3 only, so deleting and making a new one
  doesn't pay.

With XEL on the server, XEL has the characters and this screen stays away.

## The HUD

![The HUD](docs/onyx-hud.jpg)

`/hud` opens the editor: drag each piece where you want it and change its shape, color, size and glow. Settings and
your own logo are in `onyx_hud/config.luau`. What it shows, and what the game can't tell it: [docs/hud.md](docs/hud.md).

## Items

Copy the `phantominventory` folder into `resources/` and start it. Nothing to set up:

- Each character has their own pockets, bag and stashes.
- Cash is Onyx's money. It shows in the inventory, and you can hand it to somebody
  next to you, but you can't drop it or put it away.
- Admins and up can use `/giveitem`, `/takeitem`, `/clearinv` and `/stash`.
- Scripts give, take, buy and sell items with Onyx once you allow it:
  `onyx allow my_shop items`. Scripts that call Phantom Inventory itself don't have to
  ask, except for cash.

If you had Phantom Inventory before Onyx, what players had goes to the first character
they play.

## The game's stores and ATMs

`onyx_stores` makes the cash and bank in the game the character's Onyx money. Players pay
in the game's own stores and pumps and use its ATMs, and Onyx books it and logs it.

It needs `wallet`, a script that comes with FasterMP: `start wallet` in the console.

**If your world is empty** (`empty_world` in `server.toml`), `wallet` may be missing. Copy
it from `apps/sixm-server/resources/wallet` in FasterMP's code. And leave the stores in:

```toml
[empty_world_parts]
hide_cash = false
block_shops = false
block_atms = false
block_rentals = false
block_world_systems = false
```

**Things for the inventory.** What is on the list in `onyx_stores/config.luau` goes to
Phantom Inventory when it is bought. The list starts empty, because the game has its own
code for each thing:

1. In the game, as an admin and up: `/bought`, then buy a bottle of water.
2. The server console shows the line for it. Put it in `config.luau` with the name the
   item has in Phantom Inventory, such as `water`, and your price.
3. `restart onyx_stores`.

Everything else, guns too, stays in the game's own bag. If somebody can't carry what they
bought, they get their money back.

- **Payouts of the game are off:** robbed tills, sold things, cash from the ground. The
  player's game says how much, so a cheater could ask for anything. The switch and its
  limits are `Config.earn`.
- The game shows $20,000 in cash at most, its stores break with more. Onyx has the rest.
- Run no other script that keeps the game's money. With XEL on the server, this one does
  nothing.

## Owned cars

Staff give a car to keep in the admin menu, or a script does it. F6 or `/mycars` shows
players their cars. U locks and unlocks a car they have a key for, and so does looking at
it with Left Alt.

- A car stays where it was left, also after a restart. Without a key a locked car can't be
  opened, and its engine won't start.
- **Garages and the impound lot** are made in the game. In the admin menu, open World, stand
  where cars should come out and press "Make a garage here", then "Put the impound lot
  here" somewhere else. Admin and up.
- F on the person at a garage opens it. On a spot, in a car you have a key for, E puts the
  car away. `/garage`, `/garage in` and `/impound` do the same.
- **An empty car outside a garage is towed after 10 minutes**, with a warning before. It costs
  $250 at the impound lot to get it back, and that never goes up. Nothing is towed until there
  is a garage and an impound lot. The times and the price are in `onyx_cars/config.luau`.
- **A wreck is never gone.** It comes back whole after 10 minutes in repair, a one of one
  after 60. The times are in `onyx_cars/config.luau`.
- **One of ones** go in `onyx_cars/sections/custom.luau` with `count = 1`. Sit a player in
  the car as it should look, press "Write down its look" in the admin menu, and paste the
  line from the server log. There are never more than `count` of them.
- With XEL on the server, owned cars are off for now.

## Doors

With Phantom Doorlock on the server, doors follow Onyx:

- **Who gets in** is set for each door in its editor, `/doorlock`: a job with its lowest grade, on
  duty only if you want, a gang, an item, or a player, by the character they play.
- **Who may edit**: admins and up, also from the admin menu, World. Edits, holds, lockdowns and
  lockpicks are in the log.
- **`empty_world = true`** must be in `server.toml`: FasterMP only locks doors in an empty world,
  and holds 256 at most.
- Other scripts may lock and unlock doors once you type `onyx allow my_shop doors`.

## The admin menu

![The admin menu](docs/onyx-admin.jpg)

F10 or `/admin` opens it, for staff only. It has the players, cars to borrow or to keep, the
weather and the time, a radar, garages and the impound lot, doors, bans, restarting scripts and the log.

- **Who is staff** is set in the server console, with FasterMP's permissions. To
  make everybody in `group.moderator` a moderator:
  `add_ace group.moderator onyx.rank.mod allow`. The ranks are in
  `onyx/config/staff.luau`.
- **Going on duty** comes first: the switch at the top of the menu, or `/aduty`.
- **What each rank may do**, the key, the ban lengths and the colours are in
  `onyx_admin/config.luau`. Nobody can do anything to their own rank or above.
- **The radar** shows what is around you: players and cars, and from moderator up also the
  game's own people and traffic, doors, cash machines and parts of the map. Pick one to go
  there, mark it, copy its id or place, or use a power on it. "Aim at it" closes the menu and
  picks what is under the crosshair. On duty only, and everything is logged.
  Helpers see 50 m, moderators 150 m and can repair, flip, send home or remove a car, admins
  see the whole map and can clear traffic and lock doors. Both lists are in the config.
  Doors, machines and parts of the map are only found within 50 m, for everybody.
  To lock doors from it, let the menu do that once, in the console: `onyx allow onyx_admin doors`.
- Everything but the radar also works as a command. They all start with `a`, such as `/akick`.

## The idea

Most servers need the same basics: who is staff, who the players are, what they
own, whether a door is locked, and what gets logged. Right now scripts often
handle all of that on their own, each with its own timers, updates and saved
data. Onyx will do it once and share the result with every script.

My own scripts will use it, but it isn't being made just for them.

## What it's meant to do

- **Better sync.** FasterMP already moves players and cars. Onyx will handle
  what scripts add on top, like money, jobs, doors, weather and vehicle data.
  The server holds one true version, and anyone who joins late or reconnects
  gets the current state right away.
- **Less stress.** Scripts react when something happens, so they don't have to
  keep checking for it. Updates go out only when something changes, and only to
  the players who need them.
- **See what's heavy.** Owners will be able to see which connected scripts are
  doing the most work.
- **Built for creators.** Clear docs, an example script to start from, a stable
  set of functions, ready-made staff checks and an in-game settings panel.

## With XEL

Scripts made for [XEL](https://github.com/xel-framework/xel) run on a server
that only has Onyx, with not a line changed in them. Put `extras/xel_core` in
your resources and allow each script what it needs. The first ones run today:
the template, dice, shop shelves, robberies and the driving school. What works
and what doesn't yet is in [docs/xel-scripts.md](docs/xel-scripts.md).

Onyx will also run alongside XEL. If XEL is on the server, XEL keeps the money
and items, so nothing gets counted twice.

Onyx isn't here to push XEL out. It's a framework of its own for any kind of
server, and I want the two to work well together.

## Plan

1. In-game testing of my current scripts
2. The core
3. My scripts moved over, one at a time
4. Opening it up to other creators

The plan is to release it for free.
