# Garages, tow and impound lot: the plan

Chunk 5. The design is approved. **Nothing of it is built yet.**

## How it works
- **Garages** are made in the game by staff and saved in the database. An attendant stands at each,
  and everyone sees them on the map (garage teal, impound lot rose).
- **Put away**: drive onto the spot, `E` "Put the Mule away". Not while somebody else is in the car.
- **Pull out**: talk to the attendant, `F` "Open Harbor Garage". A car only comes out of the garage
  it is in, unlocked, on a free spot. The owner or anyone with a key can do both.
- **Left out**: a car that sits empty outside a garage for 10 minutes gets towed. Warning at 8. At 10 a
  tow truck and a worker stand beside it for 30 s, and everybody near sees them. Driven off by someone
  with a key: saved. Otherwise all three vanish and the car is in the impound lot. This also counts
  while the owner is offline; they are told when they join.
- **Impound lot**: $250, cash or bank. The price never goes up. Only the owner gets it out, there.
- **After a restart** a car in a garage is still in that garage, and they go there to pull it out.
  A car left out goes back to its last garage, free (the nearest one if it never had one).
- A repaired wreck goes to its garage. "Send a tow truck" in My cars goes to the impound lot, $250.
- Nothing is towed until there is a garage and an impound lot. Until then all is as in 0.10.0.
- Unchanged: wreck 10 min, one of one 60; cars are never deleted; off with XEL until chunk 7.

## Staff
- World page: Make a garage here (a name), Add a spot here, Rename, Remove, Go there. Put the impound
  lot here / Move it here, Add a spot here, Go there. Cars come out where staff stand, facing their way.
- Garages are at least 30 m apart. Removing one moves its cars to the nearest other garage and tells
  the owners. The last garage can't be removed while cars are in it.
- Cars page: Bring and To its garage are mod and up. "Free it to its garage" (no charge) is admin and
  up. All of it goes in the log.

## Chat, for a PC that can't show pages
`/garage`, `/garage in`, `/garage out 2`, `/impound pay 3 cash`, standing at the garage or the lot.

## How to build it (`onyx_cars`)
- New states `garage` and `impound` beside `out`, `wreck`, `tow`. `car.since` is when it was put away or
  towed, `car.place.garage` its current or last garage, and a flag there for what to tell the owner.
- `Owned.tick` fixes every car that isn't `out` once `ready` has passed: limit that to `wreck` and `tow`.
- The tow clock is its own field, not `leftAt`: locking the car must not stop it. It starts when the last
  rider leaves, or when the car is pulled out, brought or given, and stops when anybody sits in it.
- New `server/garages.luau` with tables for garages (kind `garage` or `impound`) and their spots.
- Paying: check the spot is free, take the money, then release the car. Pay back if that fails, and
  never charge twice for a double click.
- `BringCar` and `SendHome` refuse a car that isn't `out`: they need the new states.
- A FasterMP person can't drive, so the tow truck stands there and then vanishes. `npc_interact` fires
  in every resource: check the id is ours. Every blip of a resource counts toward 100 map marks.
- Prices and times go in `config.luau`: 250, 10 minutes, warning 2 before, 30 s, 30 m.

## Order
1. Server and tests. 2. Garage and impound pages, My cars, prompts. 3. Admin menu. 4. Docs, release.
