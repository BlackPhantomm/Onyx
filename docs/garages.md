# Garages, tow and impound lot

The design of chunk 5. **Built in 0.11.0.**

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
- Nothing is towed until there is a garage and an impound lot. Until then "Send a tow truck" brings a car back after 10 minutes, as before.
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
