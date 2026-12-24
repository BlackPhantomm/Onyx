-- Which scripts may change money, jobs, gangs, items, owned cars and doors, and pick, make and delete
-- characters for players. Reading is open to every script.
--
-- A script that tries without being allowed is refused, and Onyx tells you what
-- to type to allow it:
--
--   onyx allow my_shop money
--
-- In game that is /onyx allow my_shop money. `onyx deny my_shop money` takes it
-- back, and `onyx scripts` lists them all. It is remembered.
Config.access = {
    -- "ask": a new script can't until you allow it.
    -- "allow": every script can, unless you deny it.
    new_scripts = "ask",

    -- Stand-ins for other frameworks. These may ask on behalf of another script, which then
    -- needs the permission itself. They can use any name, so only add what you trust.
    go_betweens = { "xel_core" },

    -- You can also write them down here. What is here can't be changed by command.
    -- my_shop = { money = true, jobs = false, gangs = false, items = true },
    scripts = {
        -- The admin menu: staff who may, change money, jobs, gangs and owned cars with it.
        onyx_admin = { money = true, jobs = true, gangs = true, cars = true },
        -- The inventory: it hands cash from one player to another.
        phantominventory = { money = true },
        -- The game's own stores and ATMs: it books what they take, and hands over what was bought.
        onyx_stores = { money = true, items = true },
        -- The screen where players pick their character.
        onyx_characters = { characters = true },
        -- The owned cars themselves: the impound lot takes money. It asks Onyx which other
        -- scripts may give and take cars.
        onyx_cars = { cars = true, money = true },
        -- The door script. It asks Onyx which other scripts may lock and unlock doors.
        phantomdoorlock = { doors = true },
    },
}
