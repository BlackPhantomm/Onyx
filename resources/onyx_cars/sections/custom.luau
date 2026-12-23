-- One of ones and small runs, built on the game's own cars.
--
--   { name = "phantom_stanier", label = "Midnight Stanier", model = "...",
--     count = 1, plate = "PHANTOM", kit = "...", parts = { ... } },
--
-- count   how many there are on this server. They are numbered, and the server never
--         makes more. A wrecked one is repaired, never gone.
-- kit and parts   the saved look. Build it in game, sit in it, open the staff menu,
--         and pick Cars, "Write down its look": the line for this file is then in the
--         server log.
-- plate   what the first one has on it. Leave it out for the next free plate.
-- repair  minutes in the shop after a wreck, when config.luau's don't fit.
Section("custom", {
    label = "Custom",
    enabled = true,
    cars = {},
})
