-- Staff ranks, lowest first. A higher rank can do everything a lower one can.
--
-- Who has a rank is set in FasterMP's own permissions, so there is one list of
-- staff for the whole server. In the server console:
--
--   add_ace group.moderator onyx.rank.mod allow
--
-- Everybody in group.moderator is then a "mod" here. Server admins and the
-- console always have the highest rank.
--
-- Rename, add or remove ranks as you like. `name` is what scripts ask for and
-- what goes after "onyx.rank.". `label` is what people read.
Config.ranks = {
    { name = "helper", label = "Helper" },
    { name = "mod", label = "Moderator" },
    { name = "admin", label = "Admin" },
    { name = "director", label = "Director" },
    { name = "founder", label = "Founder" },
}

-- The lowest rank that can use /onyx.
Config.command_rank = "admin"
