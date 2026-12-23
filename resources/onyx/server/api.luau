-- What other scripts can call. These names are a promise: once released they
-- don't change and don't go away.
--
-- From a FasterMP script:  call("onyx", "GetData", source, "job")
-- From a FiveM script:     exports.onyx:GetData(source, "job")
-- With sdk/onyx.luau:      Onyx.GetPlayer(source):Get("job")
--
-- Something that can't be done gives nil and a short reason, never an error.
-- docs/api.md has them all.

local function withPlayer(fn)
    return function(source, ...)
        local record, why = Players.find(source)
        if not record then
            return nil, why
        end
        return fn(record, ...)
    end
end

-- For a script that was allowed to. `args` is how many values the function takes:
-- anything after them is dropped, and the name of the calling script comes next.
local function guarded(right, args, fn)
    return withPlayer(function(record, ...)
        local script = invoking()
        if not Access.allows(script, right) then
            return nil, "not_allowed"
        end
        local values = { ... }
        values[args + 1] = script
        return fn(record, table.unpack(values, 1, args + 1))
    end)
end

local Api = {}

-- Right is "money" or "jobs". When the answer is no, whoever runs the server is
-- told how to allow it, so ask when your script starts.
function Api.IsAllowed(right)
    if not Core.ready then
        return nil, "loading"
    end
    if not table.find(Access.rights, right) then
        return nil, "no_such_right"
    end
    return Access.allows(invoking(), right)
end

function Api.IsReady()
    return Core.ready
end

function Api.GetVersion()
    return Core.version
end

Api.GetPlayer = withPlayer(Players.snapshot)

function Api.GetPlayerById(id)
    local record = Players.byId[id]
    if not record then
        return nil, "no_such_player"
    end
    return Players.snapshot(record)
end

function Api.GetPlayers()
    local list = {}
    for _, record in Players.bySource do
        table.insert(list, Players.snapshot(record))
    end
    table.sort(list, function(a, b)
        return a.source < b.source
    end)
    return list
end

Api.GetData = withPlayer(function(record, key)
    local entry = record.data[key]
    return entry and entry.v
end)

Api.GetAllData = withPlayer(function(record)
    local all = {}
    for key, entry in record.data do
        all[key] = entry.v
    end
    return all
end)

Api.SetData = withPlayer(Data.set)
Api.AddData = withPlayer(Data.add)

function Api.GetGlobal(key)
    local entry = Data.globals[key]
    return entry and entry.v
end

function Api.SetGlobal(key, value, options)
    if not Core.ready then
        return nil, "loading"
    end
    return Data.setGlobal(key, value, options)
end

Api.GetMoney = withPlayer(Money.get)
Api.AddMoney = guarded("money", 3, Money.add)
Api.RemoveMoney = guarded("money", 3, Money.remove)
Api.SetMoney = guarded("money", 3, Money.set)
Api.MoveMoney = guarded("money", 4, Money.move)
Api.TransferMoney = guarded("money", 4, function(record, to, ...)
    local other, why = Players.find(to)
    if not other then
        return nil, why
    end
    return Money.transfer(record, other, ...)
end)

Api.GetJob = withPlayer(Jobs.get)
Api.HasJob = withPlayer(Jobs.has)
Api.SetJob = guarded("jobs", 2, Jobs.set)
Api.SetDuty = guarded("jobs", 1, Jobs.setDuty)
Api.GetJobs = Jobs.list
Api.GetPlayersByJob = Jobs.players

Api.GetRank = Staff.rank
Api.IsStaff = Staff.is

-- Every rank there is, the lowest first: { { name, label }, ... }
function Api.GetRanks()
    return Config.ranks
end

-- The last lines of the log, the newest first, to fn(lines) or fn(nil, why). The
-- database takes a moment, so this one can't answer at once.
function Api.GetLogs(count, fn)
    if not Core.ready then
        return nil, "loading"
    end
    if type(count) ~= "number" or type(fn) ~= "function" then
        return nil, "bad_value"
    end
    Store.readLogs(math.clamp(math.floor(count), 1, 200), function(rows, err)
        pcall(fn, rows, err)   -- they may have stopped meanwhile
    end)
    return true
end

function Api.Log(category, text, info)
    info = type(info) == "table" and info or {}
    return Log.add(category, text, { source = info.source, data = info.data, script = invoking() })
end

for name, fn in Api do
    provide(name, fn)
end
