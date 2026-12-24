# Writing a script on Onyx

Created by BlckPhantom

This page is all of it. If a function isn't here, it doesn't exist. You can hand
this page to an AI assistant as it is.

## Three ways to call it

| Your script | How |
|---|---|
| FasterMP, with the SDK | `Onyx.GetPlayer(source):Get("job")` |
| FasterMP, without it | `call("onyx", "GetData", source, "job")` |
| FiveM style | `exports.onyx:GetData(source, "job")` |

They all reach the same data. The SDK is one file: copy
`resources/onyx/sdk/onyx.luau` into your script and list it first.

```toml
server_scripts = ["onyx.luau", "server.luau"]
client_scripts = ["onyx.luau", "client.luau"]
```

`resources/onyx_example` is a small, complete script to copy.

## Three rules

1. **Nothing waits.** Every call answers at once.
2. **Look at the answer.** What can't be done gives `nil` and a reason:
   `local ok, why = player:Set("job", "taxi")`.
3. **The server decides.** A player's game can read values, never change them.
   Check whatever a game sends you before you use it.

## Players

| SDK, on the server | Call | Gives |
|---|---|---|
| `Onyx.GetPlayer(source)` | `GetPlayer` | A player |
| `Onyx.GetPlayerById(id)` | `GetPlayerById` | The same, by Onyx id, if they are here |
| `Onyx.GetPlayerByCharacter(id)` | `GetPlayerByCharacter` | Whoever plays that character now |
| `Onyx.GetPlayers()` | `GetPlayers` | A list of everyone loaded |
| `Onyx.GetNearby(at, metres)` | `GetNearby` | The players near a player or a place, the nearest first, each with `metres` |
| `Onyx.IsNear(source, at, metres)` | `IsNear` | Is this player that near to another player or a place? |
| `Onyx.Metres(a, b)`, also in the game | | How far apart two things are. `nil` in different zones |
| `Onyx.IsReady()` | `IsReady` | true or false |
| | `GetVersion` | Text such as `"0.1.0"` |

`at` is a player's `source`, or a place `{ x, y, z, zone? }`. Height counts, and people in
other zones are never near. `GetNearby` around a player leaves that player out, and it never
has staff who made themselves invisible. Check it on the server before somebody uses a thing
or hands something over: a game can say it stands anywhere.

```lua
for _, other in Onyx.GetNearby(source, 3) do print(other.name, other.metres) end
if not Onyx.IsNear(source, { x = 100, y = 200, z = 30 }, 2) then return end
```

A player has:

| Field | |
|---|---|
| `source` | Their number for this visit |
| `id` | Their Onyx id. It stays theirs for good, whichever character they play. `nil` for a guest |
| `character` | Who they play, below. `nil` for a guest, with XEL, or when characters are off |
| `name` | The player's name, not the character's |
| `rank` | Their staff rank, or `nil` |
| `saved` | false for a guest: they have no key, so nothing is kept |

These are as they were when you asked. Ask again after a while.

## Characters

Each player has a few and picks one when they join. A player is loaded once they
have picked: before that, everything about them gives `nil, "loading"`.

```lua
player.character = { id = 17, slot = 1, first = "Marcus", last = "Vale",
  name = "Marcus Vale", birth = "1994-03-12" }
```

**What belongs to whom.** Data, money, the job and the gang belong to the character. If your
script keeps its own table of who owns what, use `player.character.id`, and
`player.id` when there is no character. Staff ranks belong to the player.

**Switching.** When someone goes back to pick another one, `OnPlayerLeft` comes with
the reason `"character"`, then `OnPlayerLoaded` for the new one. A script that puts
things away in the first and hands them out in the second needs nothing more.

In the player's own game, `Onyx.Get("character")` has the same.

### Your own screen

`onyx_characters` is the screen that comes with Onyx. Stop it and you can make your
own with these. The owner has to allow it: `onyx allow my_screen characters`.

| SDK, on the server | Call | Gives |
|---|---|---|
| `Onyx.OnChoosing(fn)` | event `onyx:choosing` | `fn(source)`: this player has to pick one now |
| `Onyx.GetChoosing()` | `GetChoosing` | The sources of all who have to |
| `Onyx.GetCharacters(source)` | `GetCharacters` | Their characters, also with `created`, `played`, `money`, `job`, and `gang` if they are in one |
| `Onyx.GetCharacterRules()` | `GetCharacterRules` | `on`, `slots`, `youngest`, `oldest`, `canDelete` |
| `Onyx.CreateCharacter(source, info, fn?)` | `CreateCharacter` | true. `info`: `first`, `last`, `birth`, `slot?` |
| `Onyx.PickCharacter(source, id, fn?)` | `PickCharacter` | true, then `OnPlayerLoaded` comes |
| `Onyx.DeleteCharacter(source, id, fn?)` | `DeleteCharacter` | true |
| `Onyx.LeaveCharacter(source)` | `LeaveCharacter` | true, and they choose again |

The database takes a moment, so `true` means that it is under way. `fn` hears how it
went: the new character or `true`, or `nil` and why. Onyx checks names, dates, slots
and whose character it is, so you can pass on what a game sends.

## Data

A value is anything JSON can hold. `Set` with `nil` removes it.

| SDK, on the server | Call |
|---|---|
| `player:Get(key)` | `GetData, source, key` |
| `player:Set(key, value, options?)` | `SetData, source, key, value, options?` |
| `player:Add(key, amount, options?)` | `AddData, source, key, amount, options?` |
| | `GetAllData, source` |
| `Onyx.GetGlobal(key)` | `GetGlobal, key` |
| `Onyx.SetGlobal(key, value, options?)` | `SetGlobal, key, value, options?` |

Options:

| Option | |
|---|---|
| `save = true` | Kept for the next visit. Without it, it goes when they leave |
| `sync = "server"` | Only server scripts see it. This is the default |
| `sync = "owner"` | Their own game sees it too |
| `sync = "all"` | Every player's game sees it |
| `min`, `max` | Only for `Add`: refuses instead of going past them |

Options you leave out stay as they were. `Add` changes a number in one step and
gives the new one, so use it instead of `Get` and then `Set`.

Global data belongs to the whole server. It has no `"owner"`.

Start your keys with your script's name, such as `fuel.level`, so that two
scripts don't use the same one.

## Being allowed

Whoever runs the server decides which scripts may change money, jobs, gangs, items, cars and doors. Until
yours may, those functions give `nil, "not_allowed"` and change nothing. Reading
is always open.

Ask when your script starts. If the answer is no, the owner is told at once what
to type, and not when the first player tries to pay:

```lua
on("onyx:ready", function() Onyx.IsAllowed("money") end)
on("resource_started", function() Onyx.IsAllowed("money") end)
```

| SDK, on the server | Call | Gives |
|---|---|---|
| `Onyx.IsAllowed(right)` | `IsAllowed, right` | true or false, for `"money"`, `"jobs"`, `"gangs"`, `"items"`, `"characters"`, `"cars"` or `"doors"` |

FasterMP tells Onyx which script is calling. The log has that name, and a script
can't give another one's.

This is a guard against mistakes and sloppy scripts. A script made to do harm can
still type in the server console, as every FasterMP server script can, so only
install scripts you trust.

## Money

Accounts are in `config/money.luau`: `cash` and `bank` to begin with. Amounts are
whole numbers above 0. An account never goes below 0, and every change is logged,
so give a reason.

| SDK, on the server | Call | Gives |
|---|---|---|
| `player:GetMoney(account?)` | `GetMoney, source, account?` | What is in it, or all accounts |
| `player:AddMoney(account, amount, reason?)` | `AddMoney, source, ...` | What is in it now |
| `player:RemoveMoney(account, amount, reason?)` | `RemoveMoney, source, ...` | What is in it now |
| `player:SetMoney(account, amount, reason?)` | `SetMoney, source, ...` | What is in it now |
| `player:MoveMoney(from, to, amount, reason?)` | `MoveMoney, source, ...` | What is left in `from` |
| `player:TransferMoney(other, account, amount, reason?)` | `TransferMoney, source, toSource, ...` | What this player has left |
| `player:ChangeMoney(changes, reason?)` | `ChangeMoney, source, ...` | All their money. `{ cash = -5, bank = -45 }` does both or neither |

Don't look first and take after. Take it, and see if that worked:

```lua
local left, why = player:RemoveMoney("cash", 50, "Coffee")
if not left then
    return player:Notify("You can't pay for that.")
end
```

`Move`, `Transfer` and `Change` do all of it or nothing.

`Onyx.KeepsMoney()` (`KeepsMoney`) is false while XEL keeps the money, and until Onyx is ready.

## Jobs

Jobs are in `jobs/`, one file for each section. Grades count from 0.

| SDK, on the server | Call | Gives |
|---|---|---|
| `player:GetJob()` | `GetJob, source` | The job, below |
| `player:HasJob(name, grade?, onDuty?)` | `HasJob, source, ...` | true with that grade or higher |
| `player:SetJob(name, grade?)` | `SetJob, source, ...` | true |
| `player:SetDuty(onDuty)` | `SetDuty, source, onDuty` | true |
| `Onyx.GetJobs()` | `GetJobs` | Every job and its grades |
| `Onyx.GetPlayersByJob(name, onDuty?)` | `GetPlayersByJob` | A list of players |

```lua
{ name = "police", label = "Police", section = "police", hasDuty = true, onDuty = false,
  grade = { level = 2, label = "Sergeant", pay = 350, boss = false } }
```

In the player's game, `Onyx.Get("money")` and `Onyx.Get("job")` have the same, and
`Onyx.OnChange` says when they change.

**With XEL on the server**, these read XEL's money and jobs. Changing them gives
`nil, "xel_keeps_it"`: use XEL's own SDK for that. XEL needs a character to be
chosen first, until then they give `nil, "loading"`.

## Gangs

Gangs are in `gangs/`, one file for each section. Each character has one, next to
their job. There is no pay and no duty. Grades count from 0.

| SDK, on the server | Call | Gives |
|---|---|---|
| `player:GetGang()` | `GetGang, source` | The gang, below |
| `player:HasGang(name, grade?)` | `HasGang, source, ...` | true with that grade or higher |
| `player:SetGang(name, grade?)` | `SetGang, source, ...` | true. `"none"` takes them out |
| `Onyx.GetGangs()` | `GetGangs` | Every gang and its grades. The first is `"none"` |
| `Onyx.GetPlayersByGang(name)` | `GetPlayersByGang` | A list of players |

```lua
{ name = "vipers", label = "Vipers", section = "street",
  grade = { level = 3, label = "Leader", boss = true } }
```

Somebody in no gang has the one with the name `"none"`, so there is always an
answer. In the player's game, `Onyx.Get("gang")` has the same. Only their own game
knows it, unless the owner changed that in `config/gangs.luau`.

With XEL on the server there are no gangs for now: `GetGang` and `SetGang` give
`nil, "xel_keeps_it"`.

## Items

[Phantom Inventory](https://github.com/BlackPhantomm/Phantom-Inventory) 0.12.0 or
later keeps them, and each character has their own. Without it on the server these
give `nil, "no_inventory"`, so a script can go on without items. Changing them needs
the right `"items"`, and is logged, so give a reason.

| SDK, on the server | Call | Gives |
|---|---|---|
| `player:GetItems()` | `GetItems, source` | A list of `{ slot, inBag, name, count, metadata }` |
| `player:CountItem(name)` | `CountItem, source, name` | How many, in the pockets and the worn bag |
| `player:HasItem(name, count?)` | `HasItem, source, ...` | true or false |
| `player:CanCarry(name, count?)` | `CanCarry, source, ...` | true if there is room for it |
| `player:AddItem(name, count?, reason?, metadata?)` | `AddItem, source, ...` | true. All of it or nothing |
| `player:RemoveItem(name, count?, reason?, metadata?)` | `RemoveItem, source, ...` | true. All of it or nothing |
| `player:BuyItem(name, count, account, price, reason?, metadata?)` | `BuyItem, source, ...` | What is left in the account |
| `player:SellItem(name, count, account, price, reason?, metadata?)` | `SellItem, source, ...` | What is in the account now |
| `Onyx.GetItem(name)` | `GetItem, name` | `{ name, label, weight, stack, rarity, ... }` |
| `Onyx.GetItemList()` | `GetItemList` | Every item: `{ [name] = label }` |
| `Onyx.OnItemsChanged(fn)` | event `phantominventory:changed` | `fn(source)` |

`BuyItem` and `SellItem` do both halves or neither, and need the right `"money"` too.
`price` is for all of them together:

```lua
local left, why = player:BuyItem("water", 2, "cash", 30, "Drinks")
if not left then
    player:Notify(why == "not_enough" and "You can't pay for that." or "You can't carry that.")
end
```

Cash is money and no item: `AddItem("cash", 5)` gives `nil, "use_money"`.

Items, bags, stashes and uses of your own, and opening a stash, are Phantom
Inventory's own functions: its README has them.

With XEL on the server these work on XEL's items. Buying and selling give
`nil, "xel_keeps_it"`, as other money does. If the server crashes, one half of a
trade from the last seconds can be missing. A normal stop saves both.

## Staff

| SDK, on the server | Call |
|---|---|
| `player:IsStaff(rank?)` | |
| `Onyx.IsStaff(source, rank?)` | `IsStaff, source, rank?` |
| `Onyx.GetRanks()` | `GetRanks`: every rank, the lowest first, each with `name` and `label` |
| | `GetRank, source` |

With a rank, it means that rank or higher. A rank that doesn't exist is always
false. The console is source 0 and may do everything.

## Log

| SDK, on the server | Call |
|---|---|
| `player:Log(category, text, data?)` | |
| `Onyx.Log(category, text, source?, data?)` | `Log, category, text, { source?, data? }` |
| `Onyx.GetLogs(count, fn)` | `GetLogs`: calls `fn(lines)` a moment later, the newest first, or `fn(nil, why)` |

Staff read it with `/onyx logs`. Never log a player's key.

## When something happens

An event says that something happened. Any script on the server can send one that
looks the same, so ask Onyx (`GetMoney`, `GetJob`) before you hand something out
because of it.

| SDK, on the server | Event | Your function gets |
|---|---|---|
| `Onyx.OnPlayerLoaded` | `onyx:playerLoaded` | `player, isJoin` |
| `Onyx.OnPlayerLeft` | `onyx:playerLeft` | `player, reason` |
| `Onyx.OnPlayerReturned` | `onyx:playerReturned` | `player` |
| `Onyx.OnDataChanged` | `onyx:dataChanged` | `source, key, value, before` |
| `Onyx.OnGlobalChanged` | `onyx:globalChanged` | `key, value, before` |
| `Onyx.OnMoneyChanged` | `onyx:moneyChanged` | `source, account, now, change, reason` |
| `Onyx.OnJobChanged` | `onyx:jobChanged` | `source, job, before`, also for duty |
| `Onyx.OnGangChanged` | `onyx:gangChanged` | `source, gang, before` |
| `Onyx.OnChoosing` | `onyx:choosing` | `source`. It can come more than once |
| | `onyx:log` | The line: `at, category, script, source, name, character, text, data` |
| | `onyx:ready` | The version |

`isJoin` is false for players who were already here when your script or Onyx
started. `OnPlayerReturned` is for someone whose connection dropped and who is
back at once: it is still the same visit, and they kept everything. The three
player events themselves have the player's `source` in front.

## In the player's game

| SDK, in client scripts | |
|---|---|
| `Onyx.Get(key, source?)` | This player's value, or another's if it is synced to `"all"` |
| `Onyx.GetGlobal(key)` | |
| `Onyx.OnChange(fn)` | `fn(key, value)`, for this player's values |
| `Onyx.OnGlobalChange(fn)` | `fn(key, value)` |

## Cars

`onyx_cars` holds the car lists, one file for each section.

| Call | Gives |
|---|---|
| `call("onyx_cars", "GetSections")` | `{ name, label, count }` of each |
| `call("onyx_cars", "GetSection", name)` | Its cars |
| `call("onyx_cars", "GetCar", name)` | `{ name, label, model, price, section }`, and `count` when only so many exist |

### Cars somebody owns

An owned car belongs to a character. It is saved, stands where it was left, and is
never deleted: a wreck goes to the repair shop and comes back. `id` is its number for
good, `object` the car in the world, as in `player(source).car.object`.

Reading is open to every script. All of it is `call("onyx_cars", ...)`:

| Call | Gives |
|---|---|
| `"GetCars", source` | The cars that player owns, each with `metres` from them |
| `"GetOwnedCar", id`, `"GetCarByPlate", plate`, `"GetCarByObject", object` | One car, or nil |
| `"HasKey", source, object` | true or false. Owners always have one |
| `"GetLeft", name` | How many of a numbered car are left, nil when it isn't numbered |
| `"GetFreePlate"` | The next free plate |

A car is `{ id, name, label, plate, model, section, section_label, number, count, owner,
owner_name, state, locked, object, since, ready_in, garage, garage_name, tow_in }`. `state` is
`"out"`, `"garage"`, `"impound"`, or `"wreck"` or `"tow"` while it is in repair, with `ready_in`
in seconds. `garage` and `garage_name` are where it is stored, `tow_in` the seconds until an
empty car outside is towed. `object` is nil while it isn't out. `number` and `count` are the
1 of 3.

These need the right `cars` and are written to the log:

| Call | |
|---|---|
| `"GiveCar", source, name, options?` | A car to keep. Options: `plate`, `quiet`, and `x, y, z, heading, zone` for where it stands. Gives the car |
| `"TakeCar", id, { text }?` | They stop owning it and all keys stop working. A numbered car is free again. `text` tells them |
| `"GiveKey", id, source`, `"TakeKey", id, source` | |
| `"SetLocked", id, true` | |
| `"BringCar", id, source` | Next to that player, also out of a garage or the impound lot. Not while someone is in it |
| `"SendHome", id` | Into the garage it was in last, or else the nearest. Gives true and its name. Without garages, back to where it was parked, and only true |
| `"FreeCar", id` | Out of the impound lot into its garage, for free. Gives true and the garage's name |
| `"SendToRepair", id, minutes?` | Into the repair shop. Without minutes as long as `tow_minutes` |
| `"RepairCar", id` | Out of the shop at once |

```lua
local car, why = call("onyx_cars", "GiveCar", source, "mule", { plate = "MOVERS" })
if not car then
    return ui.notify(source, why == "none_left" and "Sold out." or "That didn't work.")
end
```

If the car costs money, take it first and give it back when `car` is nil.
With XEL on the server, all of this gives `xel_keeps_it`.

### Garages and the impound lot

`call("onyx_cars", "GetGarages")` gives the list, whether cars are towed (there is a garage and an
impound lot), and how far apart garages must be. Each is `{ id, kind, name, spots, cars, nearest,
x, y, z, heading, zone }`: `kind` is `"garage"` or `"impound"`, `spots` and `cars` are how many,
`nearest` is the garage its cars go to when it is removed.

These need the right `cars` too. `source` is a player who stands, or sits in a car, where cars
should come out, facing the way they should face:

| Call | |
|---|---|
| `"MakeGarage", source, name` | A new garage |
| `"PutImpound", source` | The impound lot. There is one: made again, it moves |
| `"AddGarageSpot", id, source` | Another place where its cars come out |
| `"RenameGarage", id, name` | |
| `"RemoveGarage", id` | Gives how many cars moved, and the garage they went to |

## Doors

Doors are kept by [Phantom Doorlock](https://github.com/BlackPhantomm/phantom-doorlock) 1.5.0 or
later. Without it, all of these give `nil` and why. Staff make the doors in the game, with `/doorlock`.

| SDK, on the server | Call to `phantomdoorlock` | Gives |
|---|---|---|
| `Onyx.GetDoors()` | `GetDoors` | A list of all doors |
| `Onyx.GetDoor(id)` | `GetDoor` | `{ id, name, group, locked, held, x, y, z }` |
| `Onyx.IsDoorLocked(id)` | `IsDoorLocked` | true or false |
| `Onyx.CanOpenDoor(source, id)` | `CanOpenDoor` | Has this player access? Codes and lockpicks don't count |
| `Onyx.SetDoorLocked(id, locked, source?)` | `SetDoorLocked` | true |
| `Onyx.SetDoorGroupLocked(group, locked, source?)` | `SetGroupLocked` | How many doors changed |

The last two need the right `doors`: `onyx allow my_shop doors`. `source` is who did it, for the
log. They don't check whether that player has access: ask `CanOpenDoor` first if it matters.
`held` is `"open"` or `"unlocked"` while staff keep a door that way, and then it can't be locked.

## The HUD

`onyx_hud` shows what your script tells it, on the server or in the player's game. No right is needed.

```lua
call("onyx_hud", "Set", source, "food", 62)   -- on the server
call("onyx_hud", "Set", "food", 62)           -- in the player's game
```

| The value | Shows as |
|---|---|
| A number from 0 to 100 | A bar next to health |
| `true` or `false` | A light in the car's and the bike's gauge |
| Words, 48 letters at most | A line under the money, after its label |
| `nil` | It is gone |

It knows `food`, `thirst`, `stress`, `seatbelt` and `credit`. `voice_range` is 1 to 3 marks under the voice. Give
anything else a name of your own, and say how it looks:

```lua
call("onyx_hud", "Set", source, "oxygen", { value = 80, label = "Oxygen", icon = "lungs", color = "#88ccff" })
```

Icons: `heart`, `shield`, `food`, `cup`, `stress`, `bolt`, `drop`, `lungs`, `star`, `clock`, `flame`, `ghost`, `lock`,
`engine`, `belt`, `key`, `fuel`, `car`.

It gives true, or `nil` and why. Call it as often as you like: the same value again is not sent. Values go when the
player leaves or picks another character, so set them again in `Onyx.OnPlayerLoaded`. A player has 24 at most, and up to
8 bars, 4 lights and 4 lines show. A value from the player's game wins over one from the server.

## Reasons

| Reason | |
|---|---|
| `loading` | Onyx or the player isn't loaded yet, or they are picking a character |
| `no_such_player` | |
| `bad_key` | A key is 1 to 48 letters, digits, `_`, `.` or `-` |
| `bad_value` | JSON can't hold it |
| `bad_options` | An option that doesn't exist |
| `too_big` | Over 8 KiB, or 2 KiB of `data` in the log |
| `too_many` | Over 64 values for a player, or 256 global ones |
| `not_a_number` | `Add` on something else, or with something else |
| `out_of_range` | `Add` would go past `min` or `max` |
| `not_allowed` | The owner hasn't allowed your script to change this |
| `no_such_right` | It is `"money"`, `"jobs"`, `"gangs"`, `"items"`, `"characters"`, `"cars"` or `"doors"` |
| `reserved` | Onyx's own: `money`, `job`, `gang` and `character` have their own functions |
| `bad_amount` | Not a whole number above 0 |
| `not_enough`, `too_much` | An account holds 0 to 1,000,000,000,000 |
| `no_such_account`, `same_account`, `same_player` | |
| `no_inventory` | Phantom Inventory isn't on the server |
| `no_such_item`, `bad_item`, `bad_count` | A count is a whole number above 0 |
| `missing` | They don't have that many |
| `no_room`, `too_heavy` | |
| `use_money` | Cash is no item: `AddMoney` and the others |
| `no_such_job`, `no_such_gang`, `no_such_grade` | |
| `no_duty` | That job has no duty |
| `no_characters`, `no_character` | A guest, or characters are off, or XEL has them |
| `not_choosing` | They are playing. `LeaveCharacter` comes first |
| `bad_name` | A name is 2 to 20 letters, with a space, `'` or `-` between them |
| `bad_birth`, `bad_age` | Not a day such as `"1990-01-31"`, or too young or too old |
| `no_free_slot`, `no_such_character` | |
| `busy` | The last one isn't done yet |
| `too_many_today` | A player can make 10 a day |
| `cant_delete` | The owner turned that off |
| `not_loaded`, `not_saved` | The database couldn't. The console says why |
| `xel_keeps_it` | XEL is on the server and keeps the money and the jobs, and gangs are off |
| `sync_failed` | FasterMP refused to send it. The value didn't change |
| `bad_category`, `bad_text` | For the log |
| `no_such_rank` | From the call `IsStaff`, next to false |
| `no_such_section`, `no_such_car` | From `onyx_cars`, and the ones below |
| `none_left` | Every one of that numbered car is owned |
| `bad_plate`, `plate_taken`, `no_plates_left` | A plate is 1 to 8 letters, digits and spaces |
| `bad_place`, `no_place` | Not numbers, or FasterMP has no place for the car yet, such as right after joining |
| `in_repair`, `not_in_repair`, `somebody_inside` | |
| `in_garage`, `impounded`, `not_impounded` | |
| `no_such_door`, `no_such_group` | |
| `held` | Staff keep that door open or unlocked. `/doorhold` ends it |
| `empty_world`, `old_build` | Doors can't lock: `server.toml` needs `empty_world = true`, or FasterMP is too old |
| `no_garage`, `no_such_garage`, `last_garage` | The last one stays while cars are in it |
| `name_taken`, `too_near`, `too_far`, `spot_there` | For a garage: names are 1 to 32 letters. Garages are 30 m apart, spots 3 m, and a spot is at most 100 m from its garage |
| `has_key`, `is_owner`, `no_key`, `too_many_keys` | At most 20 keys for a car |
| `bad_value`, `bad_label`, `bad_icon`, `bad_color`, `too_many` | From the HUD: a label is 1 to 24 letters, a color is like `"#88ccff"` |

If Onyx isn't running, `call` gives `nil` and FasterMP's own words.
FasterMP keeps at most 64 values on a player for all scripts together, synced
ones only.
