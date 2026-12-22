-- Starts everything, and stops it without losing anything.
local DAY_MS = 86400 * 1000

on("resource_started", function()
    if not db then
        return Core.say("NOT STARTED: Onyx needs FasterMP's database. Turn it on in server.toml: [database] enabled = true")
    end
    Store.open(function(rows, err)
        if not rows then
            return Core.say(`NOT STARTED, the database can't be used: {err}`)
        end
        for _, row in rows do
            local ok, entry = pcall(json.decode, row.entry)
            if ok and type(entry) == "table" and entry.v ~= nil then
                Data.globals[row.key] = { v = entry.v, sync = entry.s == "all" and "all" or "server", save = true }
            end
        end
        Data.sendAll(0, Data.globals)
        Core.ready = true
        Xel.check()
        Core.say(`Onyx {Core.version} is ready`)
        emit("onyx:ready", Core.version)
        for _, p in players() do
            Players.add(p, false)
        end
        Store.trimLogs()
        set_interval(DAY_MS, Store.trimLogs)
        Jobs.startPay()
        Commands.forPlayers()
    end)
end)

on("player_joined", function(p)
    -- Before Onyx is ready, the list above picks them up.
    if Core.ready then
        Players.add(p, true)
    end
end)

on("player_left", function(p, reason)
    Players.remove(p.id, reason)
end)

on("resource_stopping", function()
    Core.stopping = true
    if not Core.ready then
        return
    end
    Store.last()
    -- Leave nothing behind in the games that Onyx no longer looks after.
    for source, record in Players.bySource do
        Data.clearAll(source, record.data)
    end
    Data.clearAll(0, Data.globals)
end)

Staff.setup()
Money.check()
Jobs.check()
