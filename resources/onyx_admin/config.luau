-- Onyx admin menu. Edit, then `restart onyx_admin` in the server console.
-- Created by BlckPhantom
Config = {
    -- The key that opens the menu for staff. /admin always works too.
    key = "f10",

    -- Staff powers only work on duty (/aduty). Going off duty drops them all.
    -- This has nothing to do with being on duty for a job.
    require_duty = true,

    -- The lowest rank for each thing. The ranks are in onyx/config/staff.luau.
    -- Nobody can do anything to someone of their own rank or above.
    -- "" turns one off for everybody.
    ranks = {
        players = "helper",      -- open the menu and see who is on
        ["goto"] = "helper",
        message = "helper",
        spectate = "mod",
        bring = "mod",
        freeze = "mod",
        heal = "mod",
        wanted = "mod",
        kick = "mod",
        ban = "mod",             -- also unban, and the list of bans
        announce = "mod",
        car = "mod",             -- repair, flip, delete, spawn, bring one they own or send it home
        noclip = "mod",
        invisible = "mod",
        disarm = "admin",
        godmode = "admin",
        skin = "admin",
        world = "admin",         -- also garages, the impound lot and doors
        log = "admin",
        job = "admin",
        gang = "admin",
        own_car = "admin",       -- give a car to keep, take it away, finish its repair,
                                 -- free it from the impound lot
        money = "director",
        restart = "director",
    },

    -- The longest ban a rank may give, in hours. "forever" is no limit. A rank
    -- that isn't here can't ban.
    max_ban_hours = {
        mod = 24,
        admin = 720,
        director = 8760,
        founder = "forever",
    },

    -- What can't be done without saying why. The reason goes in the log.
    reason = {
        bring = true, freeze = true, wanted = true, kick = true, ban = true,
        disarm = true, godmode = true, money = true, job = true, gang = true, restart = true,
        car_keep = true, car_take = true,
    },

    -- Reasons that staff can pick with one click. They can always type their own.
    quick_reasons = { "Cheating", "Killing for no reason", "Ramming with a car", "Rude in chat", "Breaking the rules" },

    -- Scripts the menu will never restart.
    protected = { "onyx", "onyx_admin", "chat", "voice", "moderation", "weapons" },

    -- Colours of the menu: the main one, for warnings, and for what hurts.
    colours = { teal = "#2ee6c8", amber = "#ffb547", rose = "#ff5d7d" },
}
