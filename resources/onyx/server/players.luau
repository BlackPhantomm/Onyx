-- Everybody on the server. `source` is the player's number for this visit, `id`
-- is their Onyx id, which stays theirs for good.
--
-- An account is a player who is here: { source, key, name, id, list }. A record is
-- what they play with: { source, name, id, account, row, data, character }. With
-- characters, an account has one record after another.
Players = {
    bySource = {},   -- [source] = record, of who is playing
    choosing = {},   -- [source] = account, of who has to pick a character
    loading = {},    -- [source] = account, of who waits for the database
    byId = {},       -- [onyx id] = account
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
        character = record.character and table.clone(record.character) or nil,
    }
end

-- They play now. `row` is where their data is kept (store.luau), nil for a guest.
function Players.start(account, row, data, character, isJoin)
    local source = account.source
    local record = {
        source = source, key = account.key, name = account.name, id = account.id,
        account = account, row = row, data = data, character = character,
    }
    -- Left a moment ago and not saved yet: go on with that, it is the newest.
    local newer = row and Store.unwritten(row)
    if newer then
        if newer.data ~= data then
            record.data = {}
            for key, entry in newer.data do
                if entry.save then
                    record.data[key] = entry
                end
            end
        end
        Store.playerChanged(record)
    end
    Players.loading[source] = nil
    Players.choosing[source] = nil
    Players.bySource[source] = record
    if character then
        Data.setOwn(record, "character", character, { sync = "owner", save = false })
    end
    Money.setup(record)
    Jobs.setup(record, isJoin)
    Gangs.setup(record)
    Data.sendAll(source, record.data)
    emit("onyx:playerLoaded", source, Players.snapshot(record), isJoin)
end

-- They don't play any more, or not as this character.
function Players.stop(record, reason)
    Players.bySource[record.source] = nil
    local snapshot = Players.snapshot(record)
    snapshot.rank = nil
    emit("onyx:playerLeft", record.source, snapshot, reason)
end

-- What is saved of them, and then the choice of a character, or straight on.
function Players.load(account, isJoin)
    local source = account.source
    Players.choosing[source] = nil
    Players.loading[source] = account
    local characters = Characters.on()
    Store.load(account.key, account.name, characters, function(row, err)
        if Players.loading[source] ~= account or Core.stopping then
            return   -- they left meanwhile
        end
        local data = row and (characters and {} or Data.read(row.data))
        if not data then
            -- Never go on with empty data: scripts would take them for new and
            -- save over what they had.
            Core.say(`COULDN'T LOAD {account.name} (#{source}), trying again: {err or "their data can't be read"}`)
            set_timeout(RETRY_MS, function()
                if Players.loading[source] == account then
                    Players.load(account, isJoin)
                end
            end)
            return
        end
        account.id = row.id
        account.list = row.list
        -- Still here from a connection that dropped.
        local other = Players.byId[row.id]
        if other and other ~= account and other.source ~= source then
            local record = Players.bySource[other.source]
            Players.remove(other.source, "replaced")
            if record and not characters then
                data = record.data
            end
        end
        Players.byId[row.id] = account
        if not characters then
            return Players.start(account, "p" .. row.id, data, nil, isJoin)
        end
        -- Onyx was restarted while they were playing: go on with the same one.
        if not isJoin then
            for _, character in account.list do
                if character.playing == 1 then
                    return Characters.play(account, character.id, false)
                end
            end
        end
        Characters.choose(account)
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
    local record = Players.bySource[p.id]
    local here = record and record.account or Players.choosing[p.id] or Players.loading[p.id]
    if here and here.key == p.key then
        -- Back over a new connection before the old one was seen to go. FasterMP
        -- says "joined" again without "left". They keep everything, also what
        -- isn't saved, and their new game is told it all.
        here.name = p.name
        if record then
            record.name = p.name
            Data.sendAll(p.id, record.data)
            emit("onyx:playerReturned", p.id, Players.snapshot(record))
        elseif Players.choosing[p.id] then
            Characters.choose(here)
        end
        return
    elseif here then
        Players.remove(p.id, "replaced")
    end
    -- The key stays in here: no other script and no log ever gets it.
    local account = { source = p.id, key = p.key, name = p.name }
    if not p.key then
        -- A guest has no key to be known by, so nothing can be saved.
        return Players.start(account, nil, {}, nil, isJoin)
    end
    Players.load(account, isJoin)
end

function Players.remove(source, reason)
    local record = Players.bySource[source]
    local account = record and record.account or Players.choosing[source] or Players.loading[source]
    Players.choosing[source] = nil
    Players.loading[source] = nil
    if account and account.id and Players.byId[account.id] == account then
        Players.byId[account.id] = nil
    end
    if record then
        Players.stop(record, reason)
    end
end

-- Somebody left, or a script says so.
function Players.left(p, reason)
    local source = type(p) == "table" and p.id
    if type(source) ~= "number" then
        return
    end
    local record = Players.bySource[source]
    local here = record and record.account or Players.choosing[source] or Players.loading[source]
    local there = real(p)
    if here and there and there.key == here.key then
        return
    end
    Players.remove(source, reason)
end

-- The record of a player who is playing, or nil and why.
function Players.find(source)
    local record = Players.bySource[source]
    if record then
        return record
    end
    if not Core.ready or Players.loading[source] or Players.choosing[source] then
        return nil, "loading"
    end
    return nil, "no_such_player"
end

-- The account of a player who can have characters, or nil and why.
function Players.account(source)
    local record = Players.bySource[source]
    local account = record and record.account or Players.choosing[source]
    if not account then
        return nil, select(2, Players.find(source))
    end
    if not account.list then
        return nil, "no_characters"
    end
    return account
end
