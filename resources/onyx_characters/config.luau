-- The screen where players pick their character. Edit, then `restart onyx_characters`
-- in the server console. How many they can have is in onyx/config/characters.luau.
-- Created by BlckPhantom
Config = {
    -- What players type to go back to the screen and pick another one. "" turns it off.
    command = "characters",

    -- Seconds they have to play before they can go back. On foot and alive only.
    wait = 60,

    -- The name on the screen.
    title = "ONYX",

    -- Colours: the main one, for warnings, and for what hurts.
    colours = { teal = "#2ee6c8", amber = "#ffb547", rose = "#ff5d7d" },
}
