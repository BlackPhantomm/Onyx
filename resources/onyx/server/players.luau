-- Everybody on the server. `source` is the player's number for this visit, `id`
-- is their Onyx id, which stays theirs for good.
Players = {
    bySource = {},   -- loaded
    byId = {},
    loading = {},    -- [source] = record
}

local RETRY_MS = 5000

-- What FasterMP knows of a player who is here now, or nil.
local function real(p)
    local ok, there = pcall(player, type(p) == "table" and p.id)
    return ok and there or nil
end

function Players.snapshot(record)
    return {
        source = record.source,
        id = record.id,
        name = record.name,
        saved = record.id ~= nil,
        rank = Staff.rank(record.source),
    }
end

local function finish(record, isJoin)
    Players.loading[record.source] = nil
    Players.bySource[record.source] = record
    if record.id then
        Players.byId[record.id] = record
    end
    Money.setup(record)
    Jobs.setup(record, isJoin)
    Data.sendAll(record.source, record.data)
    emit("onyx:playerLoaded", record.source, Players.snapshot(record), isJoin)
end

local function load(record, key, isJoin)
    Store.load(key, record.name, function(row, err)
        if Players.loading[record.source] ~= record or Core.stopping then
            return   -- they left meanwhile
        end
        local data = row and Data.read(row.data)
        if not data then
            -- Never go on with empty data: scripts would take them for new and
            -- save over what they had.
            Core.say(`COULDN'T LOAD {record.name} (#{record.source}), trying again: {err or "their data can't be read"}`)
            set_timeout(RETRY_MS, function()
                if Players.loading[record.source] == record then
                    load(record, key, isJoin)
                end
            end)
            return
        end
        record.id = row.id
        -- Still here from a connection that dropped, or left a moment ago and
        -- not saved yet: go on with that, it is the newest.
        local other = Players.byId[row.id]
        local newer = other or Store.unwritten(row.id)
        if newer then
            data = newer.data
        end
        record.data = data
        if other then
            Players.remove(other.source, "replaced")
        end
        if newer and Store.unwritten(row.id) then
            Store.playerChanged(record)
        end
        finish(record, isJoin)
    end)
end

-- `isJoin` is false for someone who was already here when Onyx started.
function Players.add(p, isJoin)
    -- Any script can send out an event that looks like FasterMP's own, with
    -- somebody else's key in it. Only who is really here counts.
    p = real(p)
    if not p then
        return
    end
    local here = Players.bySource[p.id] or Players.loading[p.id]
    if here and here.key == p.key then
        -- Back over a new connection before the old one was seen to go. FasterMP
        -- says "joined" again without "left". They keep everything, also what
        -- isn't saved, and their new game is told it all.
        here.name = p.name
        if Players.bySource[p.id] then
            Data.sendAll(p.id, here.data)
            emit("onyx:playerReturned", p.id, Players.snapshot(here))
        end
        return
    elseif here then
        Players.remove(p.id, "replaced")
    end
    -- The key stays in here: no other script and no log ever gets it.
    local record = { source = p.id, key = p.key, name = p.name, data = {} }
    Players.loading[p.id] = record
    if not p.key then
        -- A guest has no key to be known by, so nothing can be saved.
        return finish(record, isJoin)
    end
    load(record, p.key, isJoin)
end

function Players.remove(source, reason)
    Players.loading[source] = nil
    local record = Players.bySource[source]
    if not record then
        return
    end
    Players.bySource[source] = nil
    if record.id and Players.byId[record.id] == record then
        Players.byId[record.id] = nil
    end
    emit("onyx:playerLeft", source, {
        source = source,
        id = record.id,
        name = record.name,
        saved = record.id ~= nil,
    }, reason)
end

-- Somebody left, or a script says so.
function Players.left(p, reason)
    local source = type(p) == "table" and p.id
    if type(source) ~= "number" then
        return
    end
    local record = Players.bySource[source] or Players.loading[source]
    local there = real(p)
    if record and there and there.key == record.key then
        return
    end
    Players.remove(source, reason)
end

-- The record of a loaded player, or nil and why.
function Players.find(source)
    local record = Players.bySource[source]
    if record then
        return record
    end
    if not Core.ready or Players.loading[source] then
        return nil, "loading"
    end
    return nil, "no_such_player"
end
