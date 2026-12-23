-- Characters. Each player has a few and picks one when they join. Money, the job
-- and what scripts save belong to the character. Staff ranks and bans belong to
-- the player, whichever character they play.
--
-- The screen where they pick one is its own script, onyx_characters. With XEL on
-- the server, XEL has the characters and Onyx leaves them alone.
Config.characters = {
    -- false: no characters, players are only themselves. If you turn it off later,
    -- the characters stay in the database and are back when you turn it on.
    enabled = true,

    -- How many each player can have. With fewer than before, nobody loses one.
    slots = 3,

    -- How old a new character can be.
    ages = { 18, 90 },

    -- "latin": A to Z and accented letters in a name. "any": every alphabet.
    letters = "latin",

    -- May players delete a character? It is only put away: /onyx restore brings
    -- it back.
    can_delete = true,
}
