# XEL scripts on Onyx alone

Chunk 7. **Step 7a is built**, 7b and 7c are next. The pictures are the mockups it was built from.

![A prompt, notices and progress](xel-scripts-screen.jpg)
![A menu and a form](xel-scripts-menu.jpg)
![Places for admins](xel-scripts-places.jpg)
![How it fits](xel-scripts-how.jpg)

## What it's for
A script made for XEL runs on a server that only has Onyx, with not a line changed in it. Onyx is a
framework of its own that people build on, and it also takes the scripts that are already out there.
It isn't here to push XEL out. A server with the real XEL is a later chunk, docs/xel.md.

## How it works
- **A stand-in.** XEL scripts look for a resource called `xel_core`. Ours, in `extras/xel_core`, answers
  them and passes everything on to Onyx. It's written from scratch and holds none of XEL's code. It's
  in `extras` so nobody puts it over a real XEL by accident. The two can't run together.
- **One of everything.** Money, jobs, gangs, items and characters stay Onyx's. The stand-in keeps no
  second copy, so Onyx scripts and XEL scripts always see the same.
- **Permissions stay.** The stand-in asks in the name of the real script, and Onyx checks and logs that
  name: `onyx allow xel_shops money items`. Only resources listed in `config/access.luau` may ask for
  another script. The name comes from the server itself, so a script can't pretend to be another one.
- **Onyx's own screens.** The prompt, notices, menu, form, yes/no and progress bar are Onyx's, and any
  Onyx script can use them too. QBCore scripts get the same ones later.
- **Places.** Admins put a script's counters, desks and stands on the map with `/place`.
- **What it can't do yet, it says.** The script gets a reason and the console one line, such as
  "xel_garage asked for vehicle.store, which Onyx can't do for XEL scripts yet."

## Setting it up
1. Copy `extras/xel_core` into the server's resources, and the XEL scripts you want. Not XEL itself.
2. Allow each script what it changes, in the server window: `onyx allow xel_shops money items`.
   Until then it pays and takes nothing, and the window says which command is missing.
3. Put its places on the map in the game with `/place`.
4. For robberies, add `{ name = "dirty", label = "Dirty money" }` to `Config.accounts` in
   `onyx/config/money.luau`. Without it the script is paid nothing, and the window says so once.

## Who is who
| XEL scripts ask for | They get |
|---|---|
| Citizen id | An 8-character id that belongs to the Onyx character |
| Cash and bank | Onyx's |
| Dirty money | Always 0, and it can't be given, unless the server adds a `dirty` account |
| Group | The Onyx staff rank |
| Script data | Saved with the Onyx character |

Only players who are playing can be changed. For somebody who left, the script hears `offline`.

## In steps, each tried with real XEL scripts
1. **7a**: players, money, jobs, gangs, items, buying, script data, the screens, places and commands.
   Tried with XEL's template, dice, robbery, driving school and shop shelves.
2. **7b**: shared job accounts and job menus (fishing, delivery, taxi, repair, mechanic).
3. **7c**: cars and what's left (garage, fuel, keys, banking).

## What runs today
| Script | Works | Not yet |
|---|---|---|
| `xel_template`, `xel_dice` | All of it | |
| `xel_shops` | Shops with shelves, paid in cash or from the bank | Guns: nothing on Onyx gives the weapon licence. Dealerships: a car can't be handed over before 7c. The dealers' `sell` in the job menu: 7b |
| `xel_robbery` | Holding up a shop's clerk, the fence, marked bills | Safes, vaults and jewellery cases are untried. The pawn shop asks for an item Onyx doesn't have. The police alert needs `xel_jobs`. Robbing the game's own shops (`native` in its config) is untried: the robber may lose as much cash as the bills are worth, so try that in the game first |
| `xel_school` | The theory test and its bill in cash or bank, starting a driving test (the vehicle waits, the first check point shows), stopping it, running out of time, and the staff putting schools and check points on the map | Driving the route to the end and getting the licence is untried, and so are the faults on the way (too fast, a knock, leaving the vehicle): the test players can't sit in a car. Put the vehicle's place within 150 m of the desk: the game brings no car from further away, and the test ends with the money back. In the game the questions stand on the school's own page, and that path has one check so far |

All of this is tried on a test server with a stand-in for the game. Nothing has been tried in the
game yet.

## Other ways, and why not
- **Changing every script, or its copy of XEL's SDK**: then nobody can update them, and it has to be
  done again for each one.
- **Running XEL next to Onyx**: a good way too, but that needs XEL. It's a later chunk.

## Not in this chunk
Moving saved XEL data over, houses and phones, the all-in-one HUD.
