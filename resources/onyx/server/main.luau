-- Starts everything, and stops it without losing anything.
local DAY_MS = 86400 * 1000

local started = false

on("resource_started", function()
    -- Any script can send this one out again. Twice would pay everybody twice.
    if started then
        return
    end
    started = true
    if type(invoking) ~= "function" then
        return Core.say("NOT STARTED: Onyx needs a newer FasterMP server, build 199 or later. Type restart in its console to update it.")
    end
    if not db then
        return Core.say("NOT STARTED: Onyx needs FasterMP's database. Turn it on in server.toml: [database] enabled = true")
    end
    Store.open(function(rows, err, companies)
        if not rows then
            return Core.say(`NOT STARTED, the database can't be used: {err}`)
        end
        local fine, wrong = Companies.load(companies)
        if not fine then
            return Core.say(`NOT STARTED: {wrong}`)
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
    Players.left(p, reason)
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
    -- Nothing runs after a real stop. If this does, a script made it up.
    set_timeout(500, function()
        Core.stopping = false
        Core.say("A script sent out a false stop of Onyx. Onyx goes on.")
        Data.sendAll(0, Data.globals)
        for source, record in Players.bySource do
            Data.sendAll(source, record.data)
        end
        for source in table.clone(Players.loading) do
            Players.loading[source] = nil
            Players.add({ id = source }, true)
        end
        Store.soon()
    end)
end)

Staff.setup()
Access.check()
Money.check()
Jobs.check()
Gangs.check()
Characters.check()
