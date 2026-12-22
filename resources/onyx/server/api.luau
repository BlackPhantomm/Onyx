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

local Api = {}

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
Api.AddMoney = withPlayer(Money.add)
Api.RemoveMoney = withPlayer(Money.remove)
Api.SetMoney = withPlayer(Money.set)
Api.MoveMoney = withPlayer(Money.move)
Api.TransferMoney = withPlayer(function(record, to, ...)
    local other, why = Players.find(to)
    if not other then
        return nil, why
    end
    return Money.transfer(record, other, ...)
end)

Api.GetJob = withPlayer(Jobs.get)
Api.HasJob = withPlayer(Jobs.has)
Api.SetJob = withPlayer(Jobs.set)
Api.SetDuty = withPlayer(Jobs.setDuty)
Api.GetJobs = Jobs.list
Api.GetPlayersByJob = Jobs.players

Api.GetRank = Staff.rank
Api.IsStaff = Staff.is
Api.Log = Log.add

for name, fn in Api do
    provide(name, fn)
end
