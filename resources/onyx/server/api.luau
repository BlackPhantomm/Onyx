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

local function withAccount(fn)
    return function(source, ...)
        local account, why = Players.account(source)
        if not account then
            return nil, why
        end
        return fn(account, ...)
    end
end

-- Who is asking? A go-between (config/access.luau) asks for another script, whose name
-- counts then. Only for its own call: a script that hears of the change meanwhile and
-- calls Onyx too is still itself.
local acting = nil
local function caller()
    local script = invoking()
    return acting and acting.by == script and acting.script or script
end

-- For a script that was allowed to. `args` is how many values the function takes:
-- anything after them is dropped, and the name of the calling script comes next.
local function guarded(right, args, fn, with)
    return (with or withPlayer)(function(record, ...)
        local script = caller()
        if not Access.allows(script, right) then
            return nil, "not_allowed"
        end
        local values = { ... }
        values[args + 1] = script
        return fn(record, table.unpack(values, 1, args + 1))
    end)
end

-- For what takes no player: nothing is known before Onyx has read what it saved.
local function ready(fn)
    return function(...)
        if not Core.ready then
            return nil, "loading"
        end
        return fn(...)
    end
end

local Api = {}

-- Right is "money", "jobs", "gangs", "items", "characters", "cars" or "doors". When the answer is no, whoever runs the server is
-- told how to allow it, so ask when your script starts.
--
-- A script that has the right itself can ask it about another one, by name. The
-- inventory does that before it takes or gives cash for a script.
function Api.IsAllowed(right, script)
    if not Core.ready then
        return nil, "loading"
    end
    if not table.find(Access.rights, right) then
        return nil, "no_such_right"
    end
    local asking = caller()
    if script ~= nil and script ~= asking then
        if type(script) ~= "string" or script == "" or #script > 64 then
            return nil, "bad_script"
        elseif not Access.get(asking, right) then
            return nil, "not_allowed"
        end
        asking = script
    end
    return Access.allows(asking, right)
end

function Api.IsReady()
    return Core.ready
end

function Api.GetVersion()
    return Core.version
end

Api.GetPlayer = withPlayer(Players.snapshot)

function Api.GetPlayerById(id)
    local account = Players.byId[id]
    if not account then
        return nil, "no_such_player"
    end
    return Api.GetPlayer(account.source)
end

-- Whoever plays this character now.
function Api.GetPlayerByCharacter(id)
    for _, record in Players.bySource do
        if record.character and record.character.id == id then
            return Players.snapshot(record)
        end
    end
    return nil, "no_such_player"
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

-- Who is near a player or a place, the nearest first, and is this player near it.
Api.GetNearby = Nearby.list
Api.IsNear = Nearby.is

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
Api.ChangeMoney = guarded("money", 2, Money.change)
Api.TransferMoney = guarded("money", 4, function(record, to, ...)
    local other, why = Players.find(to)
    if not other then
        return nil, why
    end
    return Money.transfer(record, other, ...)
end)

-- Company accounts: the shared money of a job that has `account = true` in its file.
Api.GetCompanyMoney = ready(function(name)
    return Companies.get(name, caller())
end)
Api.AddCompanyMoney = guarded("money", 2, Companies.add, ready)
Api.RemoveCompanyMoney = guarded("money", 2, Companies.remove, ready)
Api.PayCompany = guarded("money", 4, Companies.pay)
Api.PayFromCompany = guarded("money", 4, Companies.payOut)

-- Does Onyx keep the money here? With XEL on the server it doesn't.
function Api.KeepsMoney()
    return Core.ready and not Xel.check()
end

Api.GetJob = withPlayer(Jobs.get)
Api.HasJob = withPlayer(Jobs.has)
Api.SetJob = guarded("jobs", 2, Jobs.set)
Api.SetDuty = guarded("jobs", 1, Jobs.setDuty)
Api.GetJobs = Jobs.list
-- What players type for money, job, duty and gang (config/settings.luau). "" is one that is off.
Api.GetCommands = function()
    return table.clone(Config.commands or {})
end
Api.GetPlayersByJob = Jobs.players
-- Those who are away too, by the id of the character (of the player on a server without
-- characters). `fn` hears the answer a moment later.
Api.GetJobMembers = ready(Jobs.members)
Api.GetCharacter = ready(Jobs.character)
Api.SetCharacterJob = guarded("jobs", 3, Jobs.setFor, ready)

Api.GetGang = withPlayer(Gangs.get)
Api.HasGang = withPlayer(Gangs.has)
Api.SetGang = guarded("gangs", 2, Gangs.set)
Api.GetGangs = Gangs.list
Api.GetPlayersByGang = Gangs.players

-- ------------------------------------------------------------------ items
-- Kept by Phantom Inventory. Without it these give nil, "no_inventory".
Api.GetItems = withPlayer(Items.list)
Api.CountItem = withPlayer(Items.count)
Api.HasItem = withPlayer(Items.has)
Api.CanCarry = withPlayer(Items.canCarry)
Api.AddItem = guarded("items", 4, Items.add)
Api.RemoveItem = guarded("items", 4, Items.remove)
Api.BuyItem = guarded("items", 6, Items.buy)
Api.SellItem = guarded("items", 6, Items.sell)
-- Several items and money at once: { take = { { name, count, metadata } }, give = {...},
-- money = -20, account = "cash" }. All of it, or nothing.
Api.Exchange = withPlayer(function(record, deal, reason)
    return Items.exchange(record, deal, reason, caller())
end)
Api.GetItem = Items.get
Api.GetItemList = Items.all

-- ------------------------------------------------------------- characters
-- For a script that shows the choice. onyx_characters is one.

-- Everybody who has to pick a character now, by their number.
function Api.GetChoosing()
    local list = {}
    for source in Players.choosing do
        table.insert(list, source)
    end
    table.sort(list)
    return list
end

Api.GetCharacters = withAccount(function(account)
    account.shown = true
    return Characters.list(account)
end)

function Api.GetCharacterRules()
    local c = Config.characters
    return { on = Characters.on(), slots = c.slots, youngest = c.ages[1], oldest = c.ages[2], canDelete = c.can_delete == true }
end

-- `fn` hears how it went, a moment later.
Api.CreateCharacter = guarded("characters", 2, Characters.create, withAccount)
Api.PickCharacter = guarded("characters", 2, Characters.pick, withAccount)
Api.DeleteCharacter = guarded("characters", 2, Characters.delete, withAccount)
Api.LeaveCharacter = guarded("characters", 0, Characters.leave)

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
    return Log.add(category, text, { source = info.source, data = info.data, script = caller() })
end

-- A script from another framework calls a stand-in for that framework, and the stand-in
-- calls Onyx. With this it says who it is for: that script needs the permission, and its
-- name is in the log. call("onyx", "As", "xel_shops", "AddMoney", source, "cash", 5)
local function as(script, name, ...)
    local by = invoking()
    if not table.find(Config.access.go_betweens, by) then
        return nil, "not_allowed"
    elseif type(script) ~= "string" or script == "" or #script > 64 then
        return nil, "bad_script"
    end
    local fn = type(name) == "string" and Api[name]
    if not fn then
        return nil, "no_such_function"
    end
    local before = acting
    acting = { by = by, script = script }
    local result = table.pack(pcall(fn, ...))
    acting = before
    if not result[1] then
        error(result[2], 0)
    end
    return table.unpack(result, 2, result.n)
end

for name, fn in Api do
    provide(name, fn)
end
provide("As", as)

-- Whether a script may do that: the one asking, or the one named.
provide("IsGoBetween", function(script)
    return table.find(Config.access.go_betweens, script or invoking()) ~= nil
end)
