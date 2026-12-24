Config = {
    -- What each staff rank of Onyx may do in XEL scripts. "*" is everything, "command.*"
    -- every command. A rank that isn't here may do what any player may.
    permissions = {
        admin = { "*" },
        director = { "*" },
        founder = { "*" },
    },

    -- Scripts that speak to Onyx themselves. They are left alone, or they would think
    -- XEL is running.
    own = { "phantominventory", "phantomdoorlock" },

    -- What XEL scripts read from XEL's settings.
    currency = "$",
    locale = "en",
}
