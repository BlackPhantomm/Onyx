-- Onyx answering scripts written for XEL. A script of XEL says hello to a resource named
-- xel_core and gets the players and the lists back; this is that resource, with Onyx
-- behind it. Written from how those scripts talk, not from XEL's core.
Core = { version = "1.1.2", ready = false, mirrors = {}, scripts = {}, stamps = {}, byCitizen = {} }

local mirrors, scripts, stamps, byCitizen = Core.mirrors, Core.scripts, Core.stamps, Core.byCitizen
local stamp = 0

local function onyx(name, ...)
    return call("onyx", name, ...)
end
Core.onyx = onyx

-- The id XEL scripts know a character by: eight characters, the same for as long as the
-- character lives.
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
function Core.citizen(id)
    local out = ""
    for _ = 1, 5 do
        local digit = id % 36
        out = string.sub(DIGITS, digit + 1, digit + 1) .. out
        id = id // 36
    end
    return "ONX" .. out
end

local SECTIONS = { police = "law", ems = "medical" }

local function grade(g, withPay)
    return {
        level = g.level,
        name = string.lower(g.label),
        label = g.label,
        isBoss = g.boss == true,
        salary = withPay and (g.pay or 0) or nil,
    }
end

local function job(j)
    return {
        name = j.name,
        label = j.label,
        type = SECTIONS[j.section] or j.section,
        onDuty = j.onDuty == true or j.hasDuty == false,
        grade = grade(j.grade, true),
    }
end

local function gang(g)
    return { name = g.name, label = g.label, grade = grade(g.grade, false) }
end

-- Each part of a player as XEL scripts read it, asked from Onyx when it's needed.
local parts = {}

function parts.group(source)
    local p = onyx("GetPlayer", source)
    return p and p.rank or "user"
end

function parts.job(source)
    return job(onyx("GetJob", source))
end

function parts.gang(source)
    return gang(onyx("GetGang", source))
end

function parts.money(source)
    local money = onyx("GetMoney", source) or {}
    money.dirty = money.dirty or 0
    return money
end

function parts.items(source)
    local totals = {}
    for _, item in onyx("GetItems", source) or {} do
        totals[item.name] = (totals[item.name] or 0) + item.count
    end
    return totals
end

-- What scripts keep on a player. Onyx keeps its own there too, under these names, and XEL
-- scripts get those as money, job and gang, not as theirs.
local OWN = { "money", "job", "job.saved", "gang", "gang.saved", "character" }
function parts.metadata(source)
    local all = onyx("GetAllData", source) or {}
    for _, key in OWN do
        all[key] = nil
    end
    return all
end

local function mirror(p)
    local c = p.character
    local m = {
        source = p.source,
        name = p.name,
        charId = c.id,
        citizenid = Core.citizen(c.id),
        firstname = c.first,
        lastname = c.last,
        fullname = c.name,
        dob = c.birth,
    }
    for key, read in parts do
        m[key] = read(p.source)
    end
    return m
end

-- ---------------------------------------------------------------- the lists
local function shared()
    local out = {
        jobs = {},
        gangs = {},
        items = {},
        groups = { user = { name = "user", label = "Player", level = 0, permissions = {} } },
        config = {
            currency = Config.currency,
            locale = Config.locale,
            keys = { inventory = "i", interact = "e", cancel = "x" },
        },
    }
    for level, rank in onyx("GetRanks") or {} do
        out.groups[rank.name] = {
            name = rank.name,
            label = rank.label,
            level = level,
            permissions = Config.permissions[rank.name] or {},
        }
    end
    for _, j in onyx("GetJobs") or {} do
        local grades = {}
        for i, g in j.grades do
            grades[i] = grade(g, true)
        end
        out.jobs[j.name] = {
            name = j.name,
            label = j.label,
            type = SECTIONS[j.section] or j.section,
            society = false,
            defaultDuty = j.hasDuty == false,
            offDutyPay = false,
            duty = j.hasDuty ~= false,
            grades = grades,
        }
    end
    for _, g in onyx("GetGangs") or {} do
        local grades = {}
        for i, one in g.grades do
            grades[i] = grade(one, false)
        end
        out.gangs[g.name] = { name = g.name, label = g.label, grades = grades }
    end
    for name in onyx("GetItemList") or {} do
        local item = onyx("GetItem", name)
        if item then
            out.items[name] = { name = name, label = item.label, description = item.info, weight = item.weight, stack = item.stack }
        end
    end
    return out
end
Core.shared = shared

-- ---------------------------------------------------------------- who hears
-- A script gets the players in the answer to its hello, and again when someone comes in.
-- Never as an event to everyone: scripts that speak to Onyx themselves carry XEL's kit as
-- well and would take that for XEL running.
local function sync(name)
    local list = {}
    for _, m in mirrors do
        table.insert(list, m)
    end
    emit("xel:sync:" .. name, Core.version, list, shared())
end

local function syncAll()
    for name in scripts do
        sync(name)
    end
end
Core.syncAll = syncAll

on("xel:hello", function(name)
    if type(name) ~= "string" or #name > 64 or table.find(Config.own, name) then
        return
    end
    scripts[name] = true
    -- Before Onyx is ready there is nothing to tell. Ready is said to everybody, and they
    -- say hello again.
    if Core.ready then
        sync(name)
    end
end)

-- The scripts in a player's game hear who they play and the lists, and after that only what
-- changes.
function Core.toGame(source)
    local m = mirrors[source]
    if m and player(source) then
        net.emit(source, "xel:client:load", m, shared())
    end
end

function Core.toGames(key)
    local value = shared()[key]
    for source in mirrors do
        if player(source) then
            net.emit(source, "xel:client:shared", key, value)
        end
    end
end

-- ---------------------------------------------------------------- players
local function unload(source, reason)
    local m = mirrors[source]
    if m then
        mirrors[source], stamps[source], byCitizen[m.citizenid] = nil, nil, nil
        emit("xel:playerUnloaded", source, m, reason)
        -- Their game too, when they are still there.
        if reason ~= "left" and player(source) then
            net.emit(source, "xel:client:unload")
        end
    end
end

local function load(p)
    unload(p.source, "logout")
    local m = mirror(p)
    mirrors[p.source], stamps[p.source], byCitizen[m.citizenid] = m, {}, p.source
    syncAll()
    Core.toGame(p.source)
end

-- What scripts hear on top of the part itself. Worked out from what Onyx has now and what
-- it had, never from what an event says: any script can send an event.
local tells = {}

function tells.money(source, now, before, reason)
    for account, balance in now do
        local by = balance - (before[account] or 0)
        if by ~= 0 then
            emit("xel:moneyChanged", source, account, balance, by, reason)
        end
    end
end

function tells.job(source, now, before)
    emit("xel:jobChanged", source, now, before)
end

function tells.gang(source, now, before)
    emit("xel:gangChanged", source, now, before)
end

-- One part of a player changed, or may have: read it again and tell the scripts.
function Core.refresh(source, key, reason)
    local m = mirrors[source]
    if not m or not parts[key] then
        return
    end
    local now, before = parts[key](source), m[key]
    if json.encode(now) ~= json.encode(before) then
        stamp += 1
        m[key], stamps[source][key] = now, stamp
        emit("xel:playerUpdated", source, key, now, stamp)
        if player(source) then
            net.emit(source, "xel:client:update", key, now)
        end
        if tells[key] then
            tells[key](source, now, before, type(reason) == "string" and reason or nil)
        end
    end
    return { source, key, m[key], stamps[source][key] or 0 }
end

-- Onyx says that something changed. That only tells where to look.
for event, key in { ["onyx:moneyChanged"] = "money", ["onyx:jobChanged"] = "job", ["onyx:gangChanged"] = "gang", ["onyx:dataChanged"] = "metadata", ["phantominventory:changed"] = "items" } do
    on(event, function(source, _, _, _, reason)
        if type(source) == "number" then
            Core.refresh(source, key, key == "money" and reason or nil)
        end
    end)
end

on("onyx:playerLoaded", function(_, snapshot)
    load(snapshot)
end)
on("onyx:choosing", function(source)
    unload(source, "logout")
end)
on("onyx:playerLeft", function(source)
    unload(source, "left")
end)

local function start()
    table.clear(mirrors)
    table.clear(byCitizen)
    for _, p in onyx("GetPlayers") or {} do
        local m = mirror(p)
        mirrors[p.source], stamps[p.source], byCitizen[m.citizenid] = m, {}, p.source
    end
    Core.ready = true
    emit("xel:ready", Core.version)
end
Core.start = start

provide("onyx", function()
    return true
end)

on("onyx:ready", start)
-- The screens and places started again: the scripts say once more what they have there.
on("onyx_ui:ready", function()
    if Core.ready then
        start()
    end
end)
on("resource_started", function()
    if pcall(onyx, "IsReady") and onyx("IsReady") then
        start()
    end
    print("[onyx] XEL scripts can run here. Onyx answers them.")
end)
