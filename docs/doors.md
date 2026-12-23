# Doors, and who is nearby

The design of chunk 6. **Built in 0.12.0**, with Phantom Doorlock 1.5.0.

## How it works
- **Phantom Doorlock is the door script.** It keeps the doors, the prompts, the keypad and the
  lockpick. Onyx has no doors of its own. Doorlock also works without Onyx, or with XEL. If both
  run, XEL has the jobs and gangs.
- **Who gets in**: jobs, duty and gangs are Onyx's. Grades show by name, "Police · Sergeant and up".
- **Players** on a door are characters: another character of the same player doesn't get in.
  Players added before, by account, still do. Nobody gets in while picking a character.
- **Lockpick alerts** go to police on duty.
- **The log** has door edits, holds, group lockdowns, lockpicks and code lockouts. Not every lock and
  unlock: Doorlock's own Activity page has those.
- **Limits of FasterMP**: `empty_world = true` in `server.toml`, and 256 doors at most.

## Staff
- Admins and up open the editor: `/doorlock`, or F10, World, Doors. Which rank is `onyx.staff` in
  Doorlock's config. Server admins can always open it, and every door, as before.
- The Doors part shows how many there are, how many are locked and how many of the 256 are used. When
  doors can't work it says why: Doorlock isn't running, no `empty_world`, or an old FasterMP.
- The editor has two radars: "Scan & add" finds doors to lock, and the entity finder shows every door,
  object, car, person and player around and the nearest ATM and pump, with IDs to copy, and "Aim at it".
  Players show by their character's name.

## Other scripts
- Read doors freely. Lock and unlock them after `onyx allow my_shop doors`. See Doors in api.md.

## Who is nearby
- One check in the core for every script: `Onyx.GetNearby` and `Onyx.IsNear`. Height and zone count,
  and invisible staff are never given away. The car keys use it.
