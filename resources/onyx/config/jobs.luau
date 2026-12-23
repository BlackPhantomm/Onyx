-- The jobs themselves are in the jobs/ folder, one file for each section.
Config.jobs = {
    -- The job of somebody who has none.
    default = "unemployed",

    -- true: people who join are on duty at once.
    duty_on_join = false,

    -- Who can see somebody's job in their own game: "owner" (only themselves),
    -- "all", or "server" (nobody, only scripts on the server).
    sync = "owner",
}

-- Everybody on duty gets the pay of their grade. Only time on duty counts, and
-- it starts again when they leave the server.
Config.pay = {
    enabled = true,
    minutes = 15,
    account = "bank",
    tell = true,      -- tell the player
}
