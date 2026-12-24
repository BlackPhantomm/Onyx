# The HUD

One HUD for everything, made by the player. **Built in 0.14.0** (`onyx_hud`). Not tried in the game yet.

![The HUD in a car](onyx-hud.jpg)
![The editor](onyx-hud-editor.jpg)

## The pieces
| Piece | When | Shows |
|---|---|---|
| Speedometer | in a car | speed, fuel on the left, damage on the right, lights for the lock and the engine |
| Bike gauge | on a bike | the same, and how far it leans |
| Boat gauge and depth | in a boat | knots, fuel, damage, and the water under you |
| Flight dial | in a helicopter or plane | horizon, knots, height, height over the ground, fuel |
| Health and needs | always | armor, health, stamina, and what scripts add |
| Compass | always | direction, street, and the way to your waypoint |
| Money and job | always | cash, bank, job, and lines that scripts add |
| Voice | always | lights up while you hold your talk key, amber on the radio |
| Server logo | always | yours, or the Onyx ghost |

## For players
- `/hud` opens the editor. Drag a piece anywhere, and give it a shape, color, size, glow and thickness.
  Hide what you don't want, undo what you didn't mean. It works on foot too: the gauges show sample numbers.
- Four looks to start from: Onyx, Neon, Minimal and Heavy.
- `/hud off` and `/hud on` hide and show it. It is away while you pick a character or have the map open.
- What you make is kept on your PC, for this server.

## For the server's owner
`onyx_hud/config.luau`: the command and a key, mph or km/h, the look players start with, your logo,
pieces nobody gets, and which of the game's own bars go away.

`onyx_hud_tilt` is a small helper: only its kind of script can read how far a vehicle leans. Without it
the bike gauge has no lean mark, and the flight dial shows the height over the ground instead of a horizon.

## For scripts
One line puts a bar, a light or a line of words on every player's HUD. See The HUD in api.md.

## What the game can't tell
- Revs and gears. So there is no rev counter.
- Whether you are heard. The voice piece follows the key, so it doesn't light up on an open mic.
- Whisper, normal or shout, until a script says so.
- FasterMP can't move the game's own minimap, so it stays where it is.
- Onyx has no hunger, thirst, stress, credit score or seatbelt. They show once a script sets them.
- With XEL on the server the cash and bank aren't shown: XEL has them, and they don't reach this script yet.

## How it works
- The game half reads what moves 20 times a second and the rest 4 times, and only tells the page what changed.
  The page sleeps while nothing moves.
- Every gauge is one line that fills up. That is why any piece can have any shape.
- The layout is saved in the player's game, not on the server: it is only looks, and costs the server nothing.

## Check in the game
If the horizon and the bike mark lean the right way, the compass and the diamond, the depth in a boat, stamina and
armor, if the game's own health, stamina and cash go away and come back, if it covers the minimap, and the frame rate.
