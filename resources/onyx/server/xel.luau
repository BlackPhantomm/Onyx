-- Is XEL on this server? Then it keeps the money and the jobs, and Onyx reads
-- them from it. Changing them has to go through XEL's own SDK, which waits for an
-- answer, and a call to Onyx can't wait: so for now Onyx refuses that. Gangs are off
-- with XEL for now.
Xel = { here = false }

-- Once XEL was seen it stays that way until Onyx restarts. Otherwise a restart of
-- XEL would make Onyx the bank for a moment.
function Xel.check()
    if Xel.here or Config.xel == "no" then
        return Xel.here
    end
    -- Onyx's own stand-in for XEL has the same name, but the money stays here.
    if Config.xel ~= "yes" and call("xel_core", "onyx") == true then
        return false
    end
    if Config.xel == "yes" or call("xel_core", "isReady") ~= nil then
        Xel.here = true
        Core.say("XEL is here: it keeps the money and the jobs, Onyx only reads them")
        for _, record in Players.bySource do
            Money.setup(record)
            Jobs.setup(record, false)
            Gangs.setup(record)
        end
        -- XEL has the characters, so nobody has to pick one of Onyx's.
        for _, account in table.clone(Players.choosing) do
            Players.load(account, true)
        end
    end
    return Xel.here
end

-- The character of a player, or nil and why.
function Xel.player(source)
    local p = call("xel_core", "getPlayer", source)
    if not p then
        return nil, "loading"
    end
    return p
end
