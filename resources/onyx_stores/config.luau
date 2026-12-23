-- The game's own stores and ATMs with Onyx money. After a change: restart onyx_stores
-- Created by BlckPhantom
Config = {}

-- What goes to Phantom Inventory when it is bought in a store of the game. The code is the
-- game's own for the thing, the item is a name in Phantom Inventory, and the price is for one.
-- It is what the game's stores then ask for it.
--
-- To find a code: type /bought in the game, then buy the thing. The line to put here is
-- in the server console. What isn't on the list stays in the game's own bag.
Config.items = {
    -- ["1a2b3c4d"] = { item = "water", price = 5 },
}

-- The most of one thing at a time.
Config.most = 20

-- Who may use /bought. A rank from onyx/config/staff.luau.
Config.staff = "admin"

-- The game's stores break with more cash than this. The player still has all of it in
-- Onyx, the game just shows no more.
Config.cash_shown = 20000

-- Money that the game itself pays out: robbed tills, things sold, cash from the ground.
-- The player's game says how much, and a cheater's game can say anything. So this is off,
-- and what the game pays is taken back.
Config.earn = {
    on = false,
    once = 1000,    -- the most at one time
    hour = 5000,    -- the most in an hour, for each player
}
