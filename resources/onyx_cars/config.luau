-- Owned cars and their keys. Prices and models are in sections/, not here.
Config = {
    -- Opens My cars. "" for no command or no key.
    command = "mycars",
    key = "F6",

    -- Locks and unlocks the nearest car you have a key for, this many metres away.
    lock_key = "U",
    lock_distance = 10,

    -- Puts away the car you drive, on a garage spot.
    park_key = "E",

    -- How close somebody must stand to be handed a key, in metres.
    give_distance = 5,

    -- Minutes in the repair shop after a wreck. A one of one takes longer, and is
    -- never gone. The clock goes on while the owner is away. A car in sections/ can
    -- have its own with `repair = 30`.
    repair_minutes = 10,
    one_of_one_minutes = 60,

    -- Garages and the impound lot are made in the game, by staff: F10, World. Until there
    -- is at least one of each no car is towed, and "Send a tow truck" brings a car back
    -- after this many minutes.
    tow_minutes = 10,

    -- An empty car outside a garage is towed after this many minutes. Its people are
    -- warned this many minutes before, and the truck stands there this many seconds.
    tow_after = 10,
    tow_warning = 2,
    tow_waits = 30,

    -- What it costs to get a car out of the impound lot. It never goes up.
    impound_price = 250,

    -- How far apart two garages must be, in metres.
    garage_apart = 30,

    -- The people who stand there. Names from FasterMP's peds list work too.
    garage_person = "16bad74eb88521a8",
    impound_person = "4a2710a23af0756a",
    tow_truck = "3f0d910b190db6fc",

    -- How many seconds a wreck lies there before it is taken to the shop.
    wreck_stays = 15,

    -- What a new plate starts with, up to 3 letters or digits.
    plate = "ONX",
}
