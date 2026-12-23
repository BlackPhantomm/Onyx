-- The one true version of what scripts keep, about a player or the whole server.
-- Each value says who may see it:
--   "server"  only scripts on the server (the default)
--   "owner"   also the game of the player it belongs to
--   "all"     also every player's game
-- Sending is FasterMP's player_data: only changes go out, and someone who joins
-- late gets what is there.
Data = { globals = {} }

local PREFIX = "onyx:"
local PLAYER_SYNC = { server = true, owner = true, all = true }
local GLOBAL_SYNC = { server = true, all = true }

local function send(source, key, value, sync)
    local name = PREFIX .. key
    if source ~= 0 and sync == "owner" then
        player_data.private(source, name, true)
    end
    if sync == "server" then
        -- Gone from every game first, so that a private value is never shown.
        player_data.set(source, name, nil)
    else
        player_data.set(source, name, value)
    end
    if source ~= 0 and sync ~= "owner" and player_data.is_private(source, name) then
        player_data.private(source, name, false)
    end
end

-- Kept by Onyx itself. Scripts read them like anything else, and change them with
-- the functions for money, jobs, gangs and characters.
local OWN = { money = true, job = true, ["job.saved"] = true, gang = true, ["gang.saved"] = true, character = true }
-- Of the whole server: which scripts may do what.
local OWN_GLOBAL = { access = true }

-- Onyx's own values don't take up a script's room.
local function count(entries)
    local n = 0
    for key in entries do
        if not OWN[key] then
            n += 1
        end
    end
    return n
end

-- Checks a change and makes it, all in one go: nothing waits in here.
-- `own` is for Onyx's own values: they count even when a game can't be told.
local function change(entries, source, key, value, options, allowed, most, own)
    if not Core.goodKey(key) then
        return nil, "bad_key"
    end
    if options ~= nil and type(options) ~= "table" then
        return nil, "bad_options"
    end
    options = options or {}
    local before = entries[key]
    if value == nil then
        if before then
            if before.sync ~= "server" then
                send(source, key, nil, "server")
            end
            entries[key] = nil
        end
        return true, before, nil
    end

    local copy, size = Core.copy(value)
    if copy == nil then
        return nil, "bad_value"
    end
    if size > Core.LIMITS.value then
        return nil, "too_big"
    end
    if not own and not before and count(entries) >= most then
        return nil, "too_many"
    end
    -- What isn't said stays as it was.
    local sync = options.sync or (before and before.sync) or "server"
    local save = options.save
    if save == nil then
        save = before ~= nil and before.save or false
    end
    if not allowed[sync] or type(save) ~= "boolean" then
        return nil, "bad_options"
    end

    if sync ~= "server" or (before and before.sync ~= "server") then
        local ok, err = pcall(send, source, key, copy, sync)
        if not ok then
            Core.say(`couldn't send "{key}": {err}`)
            if not own then
                return nil, "sync_failed"
            end
        end
    end
    local entry = { v = copy, sync = sync, save = save }
    entries[key] = entry
    return true, before, entry
end

local function set(record, key, value, options, own)
    local ok, before, entry = change(record.data, record.source, key, value, options, PLAYER_SYNC, Core.LIMITS.keys, own)
    if not ok then
        return nil, before
    end
    if (before and before.save) or (entry and entry.save) then
        Store.playerChanged(record)
    end
    emit("onyx:dataChanged", record.source, key, entry and entry.v, before and before.v)
    return true
end

function Data.set(record, key, value, options)
    if OWN[key] then
        return nil, "reserved"
    end
    return set(record, key, value, options, false)
end

function Data.setOwn(record, key, value, options)
    return set(record, key, value, options, true)
end

-- Adds to a number in one step, so that two scripts can't undo each other.
function Data.add(record, key, delta, options)
    if OWN[key] then
        return nil, "reserved"
    end
    if not Core.goodNumber(delta) then
        return nil, "not_a_number"
    end
    if options ~= nil and type(options) ~= "table" then
        return nil, "bad_options"
    end
    options = options or {}
    local entry = Core.goodKey(key) and record.data[key]
    local old = entry and entry.v or 0
    if type(old) ~= "number" then
        return nil, "not_a_number"
    end
    local new = old + delta
    if not Core.goodNumber(new) then
        return nil, "not_a_number"
    end
    if (options.min and new < options.min) or (options.max and new > options.max) then
        return nil, "out_of_range"
    end
    local ok, why = Data.set(record, key, new, { sync = options.sync, save = options.save })
    if not ok then
        return nil, why
    end
    return new
end

local function setGlobal(key, value, options, own)
    local ok, before, entry = change(Data.globals, 0, key, value, options, GLOBAL_SYNC, Core.LIMITS.global_keys, own)
    if not ok then
        return nil, before
    end
    if (before and before.save) or (entry and entry.save) then
        Store.globalChanged(key)
    end
    emit("onyx:globalChanged", key, entry and entry.v, before and before.v)
    return true
end

function Data.setGlobal(key, value, options)
    if OWN_GLOBAL[key] then
        return nil, "reserved"
    end
    return setGlobal(key, value, options, false)
end

function Data.setOwnGlobal(key, value)
    return setGlobal(key, value, { sync = "server", save = true }, true)
end

-- What was saved, back as it was. A line that can't be read is left out.
function Data.read(text)
    local entries = {}
    local ok, saved = pcall(json.decode, text)
    if not ok or type(saved) ~= "table" then
        return nil
    end
    for key, entry in saved do
        if Core.goodKey(key) and type(entry) == "table" and entry.v ~= nil then
            entries[key] = { v = entry.v, sync = PLAYER_SYNC[entry.s] and entry.s or "server", save = true }
        end
    end
    return entries
end

function Data.sendAll(source, entries)
    for key, entry in entries do
        if entry.sync ~= "server" then
            local ok, err = pcall(send, source, key, entry.v, entry.sync)
            if not ok then
                Core.say(`couldn't send "{key}": {err}`)
            end
        end
    end
end

function Data.clearAll(source, entries)
    for key, entry in entries do
        if entry.sync ~= "server" then
            pcall(send, source, key, nil, "server")
        end
    end
end
