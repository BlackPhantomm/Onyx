-- Owned cars and their keys. Prices and models are in sections/, not here.
Config = {
    -- Opens My cars. "" for no command or no key.
    command = "mycars",
    key = "F6",

    -- Locks and unlocks the nearest car you have a key for, this many metres away.
    lock_key = "U",
    lock_distance = 10,

    -- How close somebody must stand to be handed a key, in metres.
    give_distance = 5,

    -- Minutes in the repair shop after a wreck. A one of one takes longer, and is
    -- never gone. The clock goes on while the owner is away. A car in sections/ can
    -- have its own with `repair = 30`.
    repair_minutes = 10,
    one_of_one_minutes = 60,

    -- Minutes after the tow truck was sent for a car that is stuck, sunk or lost.
    tow_minutes = 10,

    -- How many seconds a wreck lies there before it is taken to the shop.
    wreck_stays = 15,

    -- What a new plate starts with, up to 3 letters or digits.
    plate = "ONX",
}
