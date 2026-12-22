-- Onyx for script authors. Copy this file into your resource, never edit it, and
-- list it first in server_scripts, client_scripts, or both:
--
--   server_scripts = ["onyx.luau", "server.luau"]
--
-- docs/api.md in the Onyx repo explains every function.
-- Created by BlckPhantom
Onyx = {}

if SERVER then
    local function ask(name, ...)
        return call("onyx", name, ...)
    end

    local Player = {}
    Player.__index = Player

    local function wrap(snapshot)
        return setmetatable(snapshot, Player)
    end

    -- player.source, player.id, player.name, player.rank and player.saved are
    -- as they were when you asked for the player.
    function Player:Get(key)
        return ask("GetData", self.source, key)
    end

    -- options: { sync = "server" | "owner" | "all", save = true | false }
    function Player:Set(key, value, options)
        return ask("SetData", self.source, key, value, options)
    end

    -- options: the same, and min, max. Gives the new number.
    function Player:Add(key, amount, options)
        return ask("AddData", self.source, key, amount, options)
    end

    function Player:IsStaff(rank)
        return ask("IsStaff", self.source, rank) == true
    end

    function Player:Log(category, text, data)
        return Onyx.Log(category, text, self.source, data)
    end

    function Player:Notify(text)
        notice(self.source, text)
    end

    function Onyx.IsReady()
        return ask("IsReady") == true
    end

    function Onyx.GetPlayer(source)
        local snapshot, why = ask("GetPlayer", source)
        if not snapshot then
            return nil, why
        end
        return wrap(snapshot)
    end

    function Onyx.GetPlayerById(id)
        local snapshot, why = ask("GetPlayerById", id)
        if not snapshot then
            return nil, why
        end
        return wrap(snapshot)
    end

    function Onyx.GetPlayers()
        local list = ask("GetPlayers") or {}
        for _, snapshot in list do
            wrap(snapshot)
        end
        return list
    end

    -- Works for the console too, which is source 0.
    function Onyx.IsStaff(source, rank)
        return ask("IsStaff", source, rank) == true
    end

    function Onyx.GetGlobal(key)
        return ask("GetGlobal", key)
    end

    function Onyx.SetGlobal(key, value, options)
        return ask("SetGlobal", key, value, options)
    end

    function Onyx.Log(category, text, source, data)
        return ask("Log", category, text, { source = source, data = data, script = resource })
    end

    -- fn(player, isJoin), once for each visit of each player. Players who are
    -- already here when your script starts come too, with isJoin false.
    local loadedHandlers, seen = {}, {}

    local function loaded(snapshot, isJoin)
        if seen[snapshot.source] then
            return
        end
        seen[snapshot.source] = true
        for _, fn in loadedHandlers do
            fn(wrap(table.clone(snapshot)), isJoin)
        end
    end

    function Onyx.OnPlayerLoaded(fn)
        table.insert(loadedHandlers, fn)
    end

    on("onyx:playerLoaded", function(_, snapshot, isJoin)
        loaded(snapshot, isJoin)
    end)
    on("onyx:playerLeft", function(source)
        seen[source] = nil
    end)
    -- Onyx itself was restarted.
    on("onyx:ready", function()
        seen = {}
    end)
    on("resource_started", function()
        for _, snapshot in ask("GetPlayers") or {} do
            loaded(snapshot, false)
        end
    end)

    -- fn(player, reason). Their data can't be changed any more.
    function Onyx.OnPlayerLeft(fn)
        on("onyx:playerLeft", function(_, snapshot, reason)
            fn(snapshot, reason)
        end)
    end

    -- fn(player), when someone's connection dropped and they are back. It is the
    -- same visit: OnPlayerLoaded and OnPlayerLeft aren't called for it.
    function Onyx.OnPlayerReturned(fn)
        on("onyx:playerReturned", function(_, snapshot)
            fn(wrap(snapshot))
        end)
    end

    -- fn(source, key, value, before)
    function Onyx.OnDataChanged(fn)
        on("onyx:dataChanged", fn)
    end

    -- fn(key, value, before)
    function Onyx.OnGlobalChanged(fn)
        on("onyx:globalChanged", fn)
    end
end

if CLIENT then
    local PREFIX = "onyx:"

    -- A value of this player, or of another one (only what is synced to "all").
    function Onyx.Get(key, source)
        local id = source
        if not id then
            local mine = me()
            id = mine and mine.id
        end
        return id and player_data.get(id, PREFIX .. key)
    end

    function Onyx.GetGlobal(key)
        return player_data.get(0, PREFIX .. key)
    end

    local function listen(wanted, fn)
        on("player_data", function(id, name, value)
            if string.sub(name, 1, #PREFIX) == PREFIX then
                wanted(fn, id, string.sub(name, #PREFIX + 1), value)
            end
        end)
    end

    -- fn(key, value), for this player's own values.
    function Onyx.OnChange(fn)
        listen(function(f, id, key, value)
            local mine = me()
            if mine and id == mine.id then
                f(key, value)
            end
        end, fn)
    end

    -- fn(key, value)
    function Onyx.OnGlobalChange(fn)
        listen(function(f, id, key, value)
            if id == 0 then
                f(key, value)
            end
        end, fn)
    end
end
