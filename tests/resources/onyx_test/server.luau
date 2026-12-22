-- Run by tests/core.test.mjs: `t <step> [values]` in the console does one step and
-- prints "PASS <step>" or "FAIL <step>: why".
local seen = {}
on("onyx:dataChanged", function(source, key, value, before)
    table.insert(seen, { source = source, key = key, value = value, before = before })
end)
on("onyx:log", function(line)
    seen.log = line
end)
Onyx.OnPlayerLoaded(function(p, isJoin)
    print(`LOADED {p.name} id={p.id} join={isJoin} visits={p:Get("visits")}`)
end)
Onyx.OnPlayerReturned(function(p)
    print(`RETURNED {p.name} id={p.id}`)
end)
Onyx.OnPlayerLeft(function(p, reason)
    print(`LEFT {p.name} {reason}`)
end)

local function same(got, want, what)
    if json.encode({ got }) ~= json.encode({ want }) then
        error(`{what or "value"}: got {json.encode({ got })}, wanted {json.encode({ want })}`, 0)
    end
end
local function refuses(want, ok, why)
    same(ok, nil, "refused")
    same(why, want, "reason")
end
local function byName(name)
    for _, p in Onyx.GetPlayers() do
        if p.name == name then
            return p
        end
    end
    error(`{name} isn't loaded`, 0)
end

local steps = {}

function steps.data(name)
    local p = byName(name)
    same(p:Get("nothing"), nil)
    same(p:Set("visits", 1, { save = true }), true)
    same(p:Add("visits", 4), 5)
    same(p:Set("bag", { items = { "a", "b" }, n = 1.5 }, { save = true, sync = "owner" }), true)
    same(p:Get("bag"), { items = { "a", "b" }, n = 1.5 })
    same(p:Set("tag", "red", { save = true, sync = "all" }), true)
    same(p:Set("passing", true), true)
    same(p:Set("off", false, { save = true }), true)
    same(p:Get("off"), false)
end

function steps.sync(name)
    local p = byName(name)
    same(player_data.get(p.source, "onyx:visits"), nil, "server only value")
    same(player_data.get(p.source, "onyx:tag"), "red")
    same(player_data.is_private(p.source, "onyx:tag"), false, "tag private")
    same(player_data.get(p.source, "onyx:bag").n, 1.5)
    same(player_data.is_private(p.source, "onyx:bag"), true, "bag private")
    -- Every way from one kind to another.
    for _, from in { "server", "owner", "all" } do
        for _, to in { "server", "owner", "all" } do
            p:Set("moving", 1, { sync = from })
            p:Set("moving", 2, { sync = to })
            local shown = player_data.get(p.source, "onyx:moving")
            same(shown, if to == "server" then nil else 2, `{from} to {to}`)
            same(player_data.is_private(p.source, "onyx:moving"), to == "owner", `{from} to {to} private`)
        end
    end
    -- What isn't said stays.
    p:Set("tag", "red")
    same(player_data.get(p.source, "onyx:tag"), "red")
    p:Set("moving", nil)
    same(player_data.get(p.source, "onyx:moving"), nil)
end

function steps.refusals(name)
    local p = byName(name)
    refuses("bad_key", p:Set("no spaces", 1))
    refuses("bad_key", p:Set("", 1))
    refuses("bad_key", p:Set(string.rep("x", 49), 1))
    refuses("bad_key", p:Add(nil, 1))
    refuses("bad_options", p:Set("a", 1, { sync = "everyone" }))
    refuses("bad_options", p:Set("a", 1, { save = "yes" }))
    refuses("too_big", p:Set("a", string.rep("x", 9000)))
    refuses("not_a_number", p:Add("tag", 1))
    refuses("not_a_number", p:Add("visits", "5"))
    refuses("out_of_range", p:Add("visits", -100, { min = 0 }))
    same(p:Get("visits"), 5, "unchanged")
    refuses("no_such_player", Onyx.GetPlayer(9999))
    refuses("no_such_player", Onyx.GetPlayer(nil))
    refuses("no_such_player", Onyx.GetPlayerById(9999))
    refuses("bad_category", Onyx.Log("no spaces", "x"))
    refuses("bad_text", Onyx.Log("test", ""))
    local n = 0
    local why
    for i = 1, 100 do
        local ok, w = p:Set("many" .. i, i)
        if not ok then
            why = w
            break
        end
        n += 1
    end
    same(why, "too_many")
    for i = 1, n do
        p:Set("many" .. i, nil)
    end
    same(p:Set("again", 1), true)
    p:Set("again", nil)
end

function steps.events(name)
    local p = byName(name)
    table.clear(seen)
    p:Set("watched", 1)
    p:Set("watched", 2)
    p:Set("watched", nil)
    Onyx.Log("test", "hello", p.source, { n = 1 })
    set_timeout(300, function()
        local ok, err = pcall(function()
            same(#seen, 3, "events")
            same(seen[1], { source = p.source, key = "watched", value = 1 })
            same(seen[2], { source = p.source, key = "watched", value = 2, before = 1 })
            same(seen[3], { source = p.source, key = "watched", before = 2 })
            same(seen.log.text, "hello")
            same(seen.log.name, name)
            same(seen.log.script, "onyx_test")
            same(seen.log.data, { n = 1 })
        end)
        print(ok and "PASS events later" or `FAIL events later: {err}`)
    end)
end

function steps.kept(name)
    local p = byName(name)
    same(p:Get("visits"), 5)
    same(p:Get("bag"), { items = { "a", "b" }, n = 1.5 })
    same(p:Get("off"), false)
    same(p:Get("tag"), "red")
    same(p:Get("passing"), nil, "not saved")
    same(player_data.get(p.source, "onyx:tag"), "red", "sent again")
    same(player_data.is_private(p.source, "onyx:bag"), true, "still private")
    same(player_data.get(p.source, "onyx:passing"), nil)
end

function steps.staff(name, want)
    local p = byName(name)
    same(Onyx.IsStaff(0, "admin"), true, "console")
    same(p.rank, want ~= "none" and want or nil, "rank")
    same(p:IsStaff(), want ~= "none", "staff")
    same(p:IsStaff("helper"), want ~= "none", "helper")
    same(p:IsStaff("mod"), want == "mod" or want == "admin", "mod")
    same(p:IsStaff("admin"), want == "admin", "admin")
    same(p:IsStaff("amdin"), false, "misspelled")
    same(Onyx.IsStaff(0, "amdin"), false, "misspelled, console")
    same(Onyx.IsStaff(9999), false, "nobody")
end

function steps.global()
    same(Onyx.SetGlobal("weather", "rain", { save = true, sync = "all" }), true)
    same(Onyx.SetGlobal("secret", 7, { save = true }), true)
    same(player_data.get(0, "onyx:weather"), "rain")
    same(player_data.get(0, "onyx:secret"), nil)
    refuses("bad_options", Onyx.SetGlobal("weather", 1, { sync = "owner" }))
end

function steps.globalkept()
    same(Onyx.GetGlobal("weather"), "rain")
    same(Onyx.GetGlobal("secret"), 7)
    same(player_data.get(0, "onyx:weather"), "rain")
end

function steps.quick(name, value)
    same(byName(name):Set("quick", value, { save = true }), true)
end

function steps.quickis(name, value)
    same(byName(name):Get("quick"), value)
end

function steps.dropped(name)
    local p = byName(name)
    same(p:Get("passing"), true, "not saved, but the same visit")
    same(player_data.get(p.source, "onyx:tag"), "red")
    same(player_data.get(p.source, "onyx:bag").n, 1.5)
    same(player_data.is_private(p.source, "onyx:bag"), true, "still private")
end

function steps.kick(name)
    same(kick(byName(name).source, "test"), true)
end

function steps.busy(name)
    local p = byName(name)
    for i = 1, 500 do
        same(p:Add("busy", 1, { save = true, sync = "all" }), i)
        Onyx.Log("busy", `line {i}`, p.source)
    end
end

function steps.cars()
    same(call("onyx_cars", "GetCar", "ambulance").section, "ems")
    same(call("onyx_cars", "GetCar", "nope"), nil)
    same(#call("onyx_cars", "GetSections"), 4)
    same(#call("onyx_cars", "GetSection", "police"), 4)
end

function steps.carsbroken()
    -- One bad line of ems is gone, trucking is off, the rest is there.
    same(call("onyx_cars", "GetCar", "ambulance").section, "ems")
    same(call("onyx_cars", "GetCar", "broken"), nil)
    same(call("onyx_cars", "GetCar", "hauler"), nil)
    same(call("onyx_cars", "GetCar", "policeriot").section, "police")
end

register_command("t", function(source, args)
    if source ~= 0 then
        return
    end
    local ok, err = pcall(steps[args[1]], args[2], args[3])
    print(ok and `PASS {args[1]}` or `FAIL {args[1]}: {err}`)
end)
