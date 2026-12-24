-- Onyx answering scripts written for XEL. A script of XEL says hello to a resource named
-- xel_core and gets the players and the lists back; this is that resource, with Onyx
-- behind it. Written from how those scripts talk, not from XEL's core.
Core = { version = "1.1.2", mirrors = {}, scripts = {}, stamps = {} }

local mirrors, scripts, stamps = Core.mirrors, Core.scripts, Core.stamps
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

function parts.metadata(source)
    local all = onyx("GetAllData", source) or {}
    all.job, all.gang = nil, nil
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

on("xel:hello", function(name)
    if type(name) ~= "string" or #name > 64 or table.find(Config.own, name) then
        return
    end
    scripts[name] = true
    sync(name)
end)

-- ---------------------------------------------------------------- players
local function unload(source, reason)
    local m = mirrors[source]
    if m then
        mirrors[source], stamps[source] = nil, nil
        emit("xel:playerUnloaded", source, m, reason)
    end
end

local function load(p)
    unload(p.source, "logout")
    mirrors[p.source], stamps[p.source] = mirror(p), {}
    syncAll()
end

-- One part of a player changed, or may have: read it again and tell the scripts.
function Core.refresh(source, key)
    local m = mirrors[source]
    if not m then
        return
    end
    local now = parts[key](source)
    if json.encode(now) ~= json.encode(m[key]) then
        stamp += 1
        m[key], stamps[source][key] = now, stamp
        emit("xel:playerUpdated", source, key, now, stamp)
    end
    return { source, key, m[key], stamps[source][key] or 0 }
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
    for _, p in onyx("GetPlayers") or {} do
        mirrors[p.source], stamps[p.source] = mirror(p), {}
    end
    emit("xel:ready", Core.version)
end

provide("onyx", function()
    return true
end)

on("onyx:ready", start)
on("resource_started", function()
    if pcall(onyx, "IsReady") and onyx("IsReady") then
        start()
    end
    print("[onyx] XEL scripts can run here. Onyx answers them.")
end)
