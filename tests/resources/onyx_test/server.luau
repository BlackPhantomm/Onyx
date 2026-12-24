-- Run by tests/core.test.mjs: `t <step> [values]` in the console does one step and
-- prints "PASS <step>" or "FAIL <step>: why".
local seen = {}
on("onyx:dataChanged", function(source, key, value, before)
    table.insert(seen, { source = source, key = key, value = value, before = before })
end)
on("onyx:log", function(line)
    seen.log = line
end)
-- Bots can't click. This picks for them: the first character they have, or a new
-- one with their name. `t auto off` stops it.
local auto = true
local function choose(source)
    if not auto or not table.find(Onyx.GetChoosing(), source) then
        return
    end
    local list = Onyx.GetCharacters(source)
    if list[1] then
        return Onyx.PickCharacter(source, list[1].id)
    end
    Onyx.CreateCharacter(source, { first = player(source).name, last = "Tester", birth = "1990-01-31" }, function(c, why)
        if not c then
            return print(`FAIL auto: {why}`)
        end
        Onyx.PickCharacter(source, c.id)
    end)
end
Onyx.OnChoosing(function(source)
    print(`CHOOSING {player(source) and player(source).name}`)
    choose(source)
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

-- The shipped job files (tests/jobfiles.test.mjs).
local function jobsByName()
    local jobs = {}
    for _, job in Onyx.GetJobs() do
        jobs[job.name] = job
    end
    return jobs
end
function steps.shippedJobs()
    local jobs = jobsByName()
    local sections = { taxi = "services", fisher = "services", courier = "services", cardealer = "services", mechanic = "mechanic" }
    for name, section in sections do
        local job = jobs[name]
        same(job ~= nil, true, `{name} is listed`)
        same(job.section, section, `section of {name}`)
        same(job.account, true, `account of {name}`)
        same(job.grades[#job.grades].boss, true, `boss of {name}`)
    end
    same(Onyx.GetCompanyMoney("taxi"), 0)
end
function steps.ownJob()
    local jobs = jobsByName()
    same({ jobs.taxi.label, jobs.taxi.section, jobs.taxi.account }, { "My cabs", "mine", false })
    same(jobs.fisher.section, "services")
end
function steps.mechanicOff()
    local jobs = jobsByName()
    same(jobs.mechanic, nil, "mechanic")
    same(jobs.taxi ~= nil, true, "taxi is listed")
end

-- The police have a company account, the truckers have none.
local companySeen = {}
Onyx.OnCompanyMoneyChanged(function(...)
    table.insert(companySeen, { ... })
end)
function steps.company(name)
    local p = byName(name)
    same(Onyx.GetCompanyMoney("police"), 0, "start")
    local companies = { "police", "ambulance", "taxi", "fisher", "courier", "cardealer", "mechanic" }
    local listed = {}
    for _, job in Onyx.GetJobs() do
        listed[job.name] = true
        same(job.account, table.find(companies, job.name) ~= nil, `account of {job.name}`)
    end
    for _, wanted in companies do
        same(listed[wanted], true, `{wanted} is listed`)
    end
    same(Onyx.AddCompanyMoney("police", 1000, "Grant"), 1000)
    same(Onyx.RemoveCompanyMoney("police", 400), 600)
    refuses("not_enough", Onyx.RemoveCompanyMoney("police", 601))
    refuses("too_much", Onyx.AddCompanyMoney("police", 1e12))
    for _, bad in { 0, -5, 1.5, 0 / 0, math.huge, 1e13, "5", false } do
        refuses("bad_amount", Onyx.AddCompanyMoney("police", bad))
        refuses("bad_amount", Onyx.RemoveCompanyMoney("police", bad))
        refuses("bad_amount", p:PayCompany("police", "cash", bad))
        refuses("bad_amount", p:PayFromCompany("police", "cash", bad))
    end
    refuses("bad_amount", Onyx.AddCompanyMoney("police"))
    for _, none in { "trucker", "astronaut", "", "po lice", 5, false, {} } do
        refuses("no_such_company", Onyx.GetCompanyMoney(none))
        refuses("no_such_company", Onyx.AddCompanyMoney(none, 5))
        refuses("no_such_company", Onyx.RemoveCompanyMoney(none, 5))
        refuses("no_such_company", p:PayCompany(none, "cash", 5))
        refuses("no_such_company", p:PayFromCompany(none, "cash", 5))
    end
    refuses("no_such_company", Onyx.GetCompanyMoney())
    same(Onyx.GetCompanyMoney("police"), 600, "after what was refused")

    -- Between a player and the company: both sides, or neither.
    same({ p:PayCompany("police", "cash", 200, "Fine") }, { 300, 800 })
    refuses("not_enough", p:PayCompany("police", "cash", 301))
    refuses("no_such_account", p:PayCompany("police", "gold", 5))
    refuses("no_such_account", p:PayFromCompany("police", "gold", 5))
    refuses("not_enough", p:PayFromCompany("police", "bank", 801))
    same({ Onyx.GetCompanyMoney("police"), p:GetMoney("cash"), p:GetMoney("bank") }, { 800, 300, 2500 }, "nothing half done")
    same({ p:PayFromCompany("police", "bank", 800, "Bonus") }, { 3300, 0 })
    refuses("not_enough", p:PayFromCompany("police", "bank", 1))
    -- The player is full: the company keeps its money.
    same(Onyx.AddCompanyMoney("police", 50), 50)
    same(p:SetMoney("bank", 1e12), 1e12)
    refuses("too_much", p:PayFromCompany("police", "bank", 1))
    same(Onyx.GetCompanyMoney("police"), 50)
    -- The company is full: the player keeps theirs.
    same(Onyx.AddCompanyMoney("police", 1e12 - 50), 1e12)
    refuses("too_much", p:PayCompany("police", "cash", 1))
    same(p:GetMoney("cash"), 300)
    same(Onyx.RemoveCompanyMoney("police", 1e12 - 750, "Back to earth"), 750)
    same(p:SetMoney("bank", 3300), 3300)
end

function steps.companyevents(name)
    local p = byName(name)
    same(companySeen[1], { "police", 1000, 1000, "Grant" })
    same(companySeen[2], { "police", 600, -400, "no reason given" })
    same(companySeen[3], { "police", 800, 200, "Fine", p.source })
    same(companySeen[4], { "police", 0, -800, "Bonus", p.source })
    same(#companySeen, 7, "nothing is told of what was refused")
end

function steps.companyis(name, amount)
    same(Onyx.GetCompanyMoney(name), tonumber(amount))
end

function steps.companyadd(name, amount)
    same(type(Onyx.AddCompanyMoney(name, tonumber(amount), "More")), "number")
end

-- Both have a row of some 440 KiB to save, more than one transaction takes, and the
-- second pays the company.
function steps.companybig(a, b)
    local big = string.rep("x", 8000)
    for _, p in { byName(a), byName(b) } do
        for i = 1, 55 do
            same(p:Set(`big{i}`, big, { save = true }), true)
        end
    end
    same({ byName(b):PayCompany("police", "cash", 100, "Fee") }, { 400, 100 })
end

function steps.companyloading()
    refuses("loading", Onyx.GetCompanyMoney("police"))
    refuses("loading", Onyx.AddCompanyMoney("police", 5))
    refuses("loading", Onyx.RemoveCompanyMoney("police", 5))
    refuses("loading", call("onyx", "PayCompany", 1, "police", "cash", 5))
    refuses("loading", call("onyx", "PayFromCompany", 1, "police", "cash", 5))
end

function steps.companyxel(name)
    local p = byName(name)
    refuses("xel_keeps_it", Onyx.GetCompanyMoney("police"))
    refuses("xel_keeps_it", Onyx.AddCompanyMoney("police", 5))
    refuses("xel_keeps_it", Onyx.RemoveCompanyMoney("police", 5))
    refuses("xel_keeps_it", p:PayCompany("police", "cash", 5))
    refuses("xel_keeps_it", p:PayFromCompany("police", "cash", 5))
end

-- Ann starts with $500 cash and $2,500 in the bank.
function steps.change(name)
    local p = byName(name)
    same(p:ChangeMoney({ cash = -100, bank = 100 }, "Move"), { cash = 400, bank = 2600 })
    same(p:ChangeMoney({ cash = -400, bank = -600 }, "Both"), { cash = 0, bank = 2000 })
    same(p:ChangeMoney({ cash = 0, bank = 5 }), { cash = 0, bank = 2005 })
    refuses("not_enough", p:ChangeMoney({ cash = -1, bank = 100 }))
    refuses("not_enough", p:ChangeMoney({ cash = 100, bank = -2006 }))
    refuses("too_much", p:ChangeMoney({ cash = 5, bank = 1e12 }))
    refuses("no_such_account", p:ChangeMoney({ cash = 5, gold = 5 }))
    for _, bad in { {}, { cash = 0 }, { cash = 1.5 }, { cash = "5" }, { cash = 1e300 }, { cash = 5, bank = -0.5 } } do
        refuses("bad_amount", p:ChangeMoney(bad))
    end
    refuses("bad_amount", p:ChangeMoney("cash"))
    refuses("bad_amount", p:ChangeMoney())
    same(p:GetMoney(), { cash = 0, bank = 2005 }, "after what was refused")
    same(Onyx.KeepsMoney(), true)
end

function steps.xelkeeps(name)
    same(Onyx.KeepsMoney(), false)
    refuses("xel_keeps_it", byName(name):ChangeMoney({ cash = 5 }))
end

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

local moneySeen, jobSeen, gangSeen = {}, {}, {}
Onyx.OnMoneyChanged(function(...)
    table.insert(moneySeen, { ... })
end)
Onyx.OnJobChanged(function(source, job, before)
    table.insert(jobSeen, { source, job.name, job.grade.level, job.onDuty, before.name })
end)

Onyx.OnGangChanged(function(source, gang, before)
    table.insert(gangSeen, { source, gang.name, gang.grade.level, before.name })
end)

function steps.money(a, b)
    local p, q = byName(a), byName(b)
    same(p:GetMoney(), { cash = 500, bank = 2500 }, "start")
    same(p:AddMoney("cash", 100, "found"), 600)
    same(p:RemoveMoney("cash", 600), 0, "down to nothing")
    refuses("not_enough", p:RemoveMoney("cash", 1))
    refuses("no_such_account", p:AddMoney("gold", 1))
    refuses("no_such_account", p:GetMoney("gold"))
    for _, bad in { 0, -5, 1.5, 0 / 0, math.huge, 1e13, "5", false } do
        refuses("bad_amount", p:AddMoney("cash", bad))
        refuses("bad_amount", p:RemoveMoney("cash", bad))
        refuses("bad_amount", p:TransferMoney(q, "cash", bad))
        refuses("bad_amount", p:MoveMoney("bank", "cash", bad))
    end
    refuses("bad_amount", p:SetMoney("cash", -1))
    refuses("no_such_account", p:SetMoney("gold", 1))
    same(p:MoveMoney("bank", "cash", 500), 2000)
    same(p:GetMoney(), { cash = 500, bank = 2000 }, "moved")
    refuses("not_enough", p:MoveMoney("bank", "cash", 2001))
    refuses("same_account", p:MoveMoney("bank", "bank", 1))
    refuses("no_such_account", p:MoveMoney("bank", "gold", 1))
    same(p:GetMoney(), { cash = 500, bank = 2000 }, "nothing half done")
    same(p:TransferMoney(q, "cash", 200, "lent"), 300)
    same(q:GetMoney("cash"), 700)
    refuses("not_enough", p:TransferMoney(q, "cash", 301))
    refuses("same_player", p:TransferMoney(p, "cash", 1))
    refuses("no_such_player", p:TransferMoney(9999, "cash", 1))
    same(p:SetMoney("bank", 1e12), 1e12)
    refuses("too_much", p:AddMoney("bank", 1))
    same(p:SetMoney("bank", 0), 0)
    same(p:GetMoney(), { cash = 300, bank = 0 })
    -- Only through the functions for money.
    refuses("reserved", p:Set("money", { cash = 1 }))
    refuses("reserved", p:Add("money", 1))
    refuses("reserved", p:Set("job", nil))
    refuses("reserved", p:Set("job.saved", { name = "police", grade = 4 }))
    -- Their own game sees it, and nobody else's.
    same(player_data.get(p.source, "onyx:money").cash, 300)
    same(player_data.is_private(p.source, "onyx:money"), true)
    same(player_data.get(p.source, "onyx:job.saved"), nil)
end

function steps.functions(a)
    refuses("bad_value", byName(a):Set("fn", function() end))
    refuses("bad_value", byName(a):Set("fn", { run = print }))
    refuses("reserved", Onyx.SetGlobal("access", { evil = { money = true } }, { save = true }))
end

function steps.duty(a)
    same(byName(a):SetDuty(false), true)
end

function steps.moneyevents(a)
    same(moneySeen[1], { byName(a).source, "cash", 600, 100, "found" })
    same(moneySeen[2][4], -600)
end

function steps.jobs(a)
    local p = byName(a)
    same(p:GetJob().name, "unemployed")
    same(p:GetJob().onDuty, true, "no duty counts as on duty")
    refuses("no_duty", p:SetDuty(false))
    refuses("no_such_job", p:SetJob("astronaut", 0))
    refuses("no_such_grade", p:SetJob("police", 5))
    refuses("no_such_grade", p:SetJob("police", -1))
    refuses("no_such_grade", p:SetJob("police", 0.5))
    refuses("no_such_grade", p:SetJob("police", "2"))
    same(p:SetJob("police", 2), true)
    local job = p:GetJob()
    same(job.grade, { level = 2, label = "Sergeant", pay = 350, boss = false })
    same(job.onDuty, false, "starts off duty")
    same(p:HasJob("police"), true)
    same(p:HasJob("police", 2), true)
    same(p:HasJob("police", 3), false)
    same(p:HasJob("police", 0, true), false, "off duty")
    same(p:HasJob("ambulance"), false)
    same(#Onyx.GetPlayersByJob("police"), 1)
    same(#Onyx.GetPlayersByJob("police", true), 0)
    same(p:SetDuty(true), true)
    same(#Onyx.GetPlayersByJob("police", true), 1)
    refuses("bad_value", p:SetDuty("yes"))
    same(p:SetJob("police", 4), true)
    same(p:GetJob().onDuty, true, "a new grade keeps the duty")
    same(p:GetJob().grade.boss, true)
    same(player_data.get(p.source, "onyx:job").grade.label, "Chief")
    same(player_data.is_private(p.source, "onyx:job"), true)
    same(#Onyx.GetJobs(), 9)
end

function steps.jobevents(a)
    local src = byName(a).source
    same(jobSeen[1], { src, "police", 2, false, "unemployed" })
    same(jobSeen[2], { src, "police", 2, true, "police" })
    same(jobSeen[3], { src, "police", 4, true, "police" })
end

function steps.jobis(a, want)
    local job = byName(a):GetJob()
    same(`{job.name}.{job.grade.level}.{if job.onDuty then "on" else "off"}`, want)
end

function steps.hire(a, job)
    same(byName(a):SetJob(job, 0), true)
    same(byName(a):SetDuty(true), true)
end

function steps.gangs(a, b)
    local p, q = byName(a), byName(b)
    same(p:GetGang(), { name = "none", label = "No gang", section = "none", grade = { level = 0, label = "None", boss = false } })
    refuses("no_such_gang", p:SetGang("crows", 0))
    refuses("no_such_gang", p:SetGang(nil))
    for _, bad in { 4, -1, 0.5, "2", {} } do
        refuses("no_such_grade", p:SetGang("vipers", bad))
    end
    same(p:GetGang().name, "none", "nothing changed")
    same(p:SetGang("vipers"), true)
    same(p:SetGang("vipers", 3), true)
    same(p:GetGang(), { name = "vipers", label = "Vipers", section = "street", grade = { level = 3, label = "Leader", boss = true } })
    same(p:HasGang("vipers"), true)
    same(p:HasGang("vipers", 3), true)
    same(p:HasGang("kings"), false)
    same(q:SetGang("vipers", 1), true)
    same(q:HasGang("vipers", 2), false)
    same(#Onyx.GetPlayersByGang("vipers"), 2)
    same(#Onyx.GetPlayersByGang("kings"), 0)
    same(q:SetGang("none"), true)
    same(Onyx.GetPlayersByGang("vipers")[1].source, p.source)
    same(Onyx.GetGangs()[1].name, "none")
    same(#Onyx.GetGangs(), 3)
    same(p:GetJob().name, "unemployed", "the job is another thing")
    -- Only through its own functions, and only their own game sees it.
    refuses("reserved", p:Set("gang", nil))
    refuses("reserved", p:Set("gang.saved", { name = "kings", grade = 3 }))
    same(player_data.get(p.source, "onyx:gang").grade.label, "Leader")
    same(player_data.is_private(p.source, "onyx:gang"), true)
    same(player_data.get(p.source, "onyx:gang.saved"), nil)
end

function steps.gangevents(a, b)
    local src, other = byName(a).source, byName(b).source
    same(gangSeen, {
        { src, "vipers", 0, "none" }, { src, "vipers", 3, "vipers" }, { other, "vipers", 1, "none" }, { other, "none", 0, "vipers" },
    })
end

function steps.gangis(a, want)
    local gang = byName(a):GetGang()
    same(`{gang.name}.{gang.grade.level}`, want)
end

function steps.bankis(a, want)
    same(byName(a):GetMoney("bank"), tonumber(want))
end

-- Money goes round between two players without end.
function steps.trade(a, b)
    local p, q = byName(a), byName(b)
    set_interval(5, function()
        for i = 1, 5 do
            p:TransferMoney(q, "bank", 7)
            q:TransferMoney(p, "cash", 3)
            q:MoveMoney("bank", "cash", 2)
        end
    end)
end

function steps.xel(a)
    local p = byName(a)
    same(p:GetMoney(), { cash = 11, bank = 22, dirty = 33 })
    same(p:GetMoney("dirty"), 33)
    refuses("xel_keeps_it", p:AddMoney("cash", 5))
    refuses("xel_keeps_it", p:SetMoney("cash", 5))
    refuses("xel_keeps_it", p:SetJob("police", 0))
    refuses("xel_keeps_it", p:SetDuty(true))
    local job = p:GetJob()
    same({ job.name, job.section, job.onDuty, job.grade.pay, job.grade.boss }, { "taxi", "service", true, 40, false })
    same(p:HasJob("taxi", 1), true)
    same(player_data.get(p.source, "onyx:money"), nil, "Onyx's own isn't shown")
    same(player_data.get(p.source, "onyx:job"), nil)
    -- No gangs with XEL.
    refuses("xel_keeps_it", p:GetGang())
    refuses("xel_keeps_it", p:SetGang("vipers", 0))
    same(p:HasGang("none"), false)
    same(Onyx.GetGangs(), {})
    same(Onyx.GetPlayersByGang("none"), {})
    same(player_data.get(p.source, "onyx:gang"), nil)
end

function steps.xelgone(a)
    -- XEL is being restarted: Onyx must not become the bank meanwhile.
    refuses("loading", byName(a):GetMoney())
    refuses("xel_keeps_it", byName(a):AddMoney("cash", 5))
end

-- Characters. `c <what> <name> [values]` prints "C <what>: <what came of it>", a
-- moment later when the database is asked.
local function sourceOf(name)
    for _, p in players() do
        if p.name == name then
            return p.id
        end
    end
    return -1
end
local function who(c)
    return `{c.name}, slot {c.slot}, {c.birth}`
end
local ops = {}
function ops.auto(_, on)
    auto = on == "on"
    return "ok"
end
function ops.make(source, first, last, birth, slot, done)
    return Onyx.CreateCharacter(source, { first = first, last = last, birth = birth, slot = tonumber(slot) }, function(c, why)
        done(c and who(c) or why)
    end)
end
-- Everything that must be refused at once, and nothing of it made.
function ops.bad(source)
    local function why(first, last, birth, more)
        local info = more or {}
        info.first, info.last, info.birth = first, last, birth
        return (select(2, Onyx.CreateCharacter(source, info)))
    end
    local ok = "1990-01-31"
    for _, name in { "", "A", "  A  ", "Ann2", "Ann!", "-Ann", "Ann-", "An--na", "O' Neil", string.rep("a", 21), string.rep("é", 21), "<b>", "Ann\u{202E}", "Аня", 5, {} } do
        same(why(name, "Vale", ok), "bad_name", tostring(name))
        same(why("Marcus", name, ok), "bad_name", tostring(name))
    end
    for _, birth in { "", "1990-1-31", "31-01-1990", "1990-02-30", "1991-02-29", "1990-13-01", "1990-00-10", "1990-01-00", "x", 5, { 1 } } do
        same(why("Marcus", "Vale", birth), "bad_birth", tostring(birth))
    end
    same(why("Marcus", "Vale", nil), "bad_birth")
    same(why("Marcus", "Vale", "1800-01-01"), "bad_age")
    same(why("Marcus", "Vale", os.date("!%Y-01-01")), "bad_age")
    for _, slot in { 0, 4, 1.5, -1, "1", {} } do
        same(why("Marcus", "Vale", ok, { slot = slot }), "no_free_slot", tostring(slot))
    end
    same(select(2, Onyx.CreateCharacter(source, "x")), "bad_name")
    for _, id in { 9999, "1", {} } do
        same(select(2, Onyx.PickCharacter(source, id)), "no_such_character")
        same(select(2, Onyx.DeleteCharacter(source, id)), "no_such_character")
    end
    same(#Onyx.GetCharacters(source), 0, "made one")
    same(select(2, Onyx.GetPlayer(source)), "loading")
    same(select(2, Onyx.GetCharacters(9999)), "no_such_player")
    same(select(2, Onyx.LeaveCharacter(source)), "loading")
    return "ok"
end
-- Two at once: the second one is refused.
function ops.twice(source, _, _, _, _, done)
    local second
    Onyx.CreateCharacter(source, { first = "Jo", last = "One", birth = "1990-01-31" }, function() done(second) end)
    second = select(2, Onyx.CreateCharacter(source, { first = "Jo", last = "Two", birth = "1990-01-31" }))
    second ..= " " .. select(2, Onyx.PickCharacter(source, 1))
    return true
end
function ops.list(source)
    local out = {}
    for _, c in Onyx.GetCharacters(source) do
        table.insert(out, `{c.slot} {c.name} {c.money and c.money.cash} {c.job and c.job.label}`)
    end
    return table.concat(out, "; ")
end
local function byFirst(source, first)
    for _, c in Onyx.GetCharacters(source) or {} do
        if c.first == first then
            return c.id
        end
    end
    return -1
end
function ops.gangs(source)
    local out = {}
    for _, c in Onyx.GetCharacters(source) do
        table.insert(out, `{c.first} {c.gang and `{c.gang.label} {c.gang.grade.label}`}`)
    end
    return table.concat(out, "; ")
end
function ops.pick(source, first, _, _, _, done)
    return Onyx.PickCharacter(source, byFirst(source, first), function(ok, why)
        done(tostring(ok or why))
    end)
end
function ops.delete(source, first, _, _, _, done)
    return Onyx.DeleteCharacter(source, byFirst(source, first), function(ok, why)
        done(tostring(ok or why))
    end)
end
function ops.leave(source)
    local ok, why = Onyx.LeaveCharacter(source)
    return tostring(ok or why)
end
-- Those who are away too (tests/members.test.mjs). `c members x police`.
function ops.members(_, job, _, _, _, done)
    return Onyx.GetJobMembers(job, function(list, why)
        local out = {}
        for _, m in list or {} do
            table.insert(out, `{m.character} {m.name} {m.grade} {m.gradeLabel} {m.here}`)
        end
        done(list and table.concat(out, "; ") or why)
    end)
end
-- Two who ask at once both hear it.
function ops.members2(_, job, _, _, _, done)
    local first
    Onyx.GetJobMembers(job, function(list) first = #list end)
    return Onyx.GetJobMembers(job, function(list) done(`{first} {#list}`) end)
end
function ops.char(_, id, _, _, _, done)
    return Onyx.GetCharacter(tonumber(id) or id, function(c, why)
        done(c and `{c.name} {c.job.name} {c.job.grade.level} {c.job.grade.label} {c.here} {c.source}` or why)
    end)
end
function ops.setjob(_, id, job, grade, _, done)
    return Onyx.SetCharacterJob(tonumber(id) or id, job, tonumber(grade), function(ok, why)
        done(tostring(ok or why))
    end)
end
-- While a character is being opened, what is saved of it stays as it is.
function ops.busy(source, first)
    local id = byFirst(source, first)
    same(Onyx.PickCharacter(source, id), true)
    return (select(2, Onyx.SetCharacterJob(id, "police", 0)))
end
function ops.badaway()
    local function fn() end
    for _, id in { 0, -1, 1.5, "1", {}, 2 ^ 60 } do
        refuses("bad_value", Onyx.GetCharacter(id, fn))
        refuses("bad_value", Onyx.SetCharacterJob(id, "police", 0, fn))
    end
    refuses("bad_value", Onyx.GetCharacter(1))
    refuses("bad_value", Onyx.GetJobMembers("police"))
    refuses("bad_value", Onyx.SetCharacterJob(1, "police", 0, "x"))
    for _, name in { "unemployed", "nope", 5 } do
        refuses("no_such_job", Onyx.GetJobMembers(name, fn))
    end
    refuses("no_such_job", Onyx.SetCharacterJob(1, "nope", 0, fn))
    refuses("no_such_job", Onyx.SetCharacterJob(1, nil, 0, fn))
    for _, grade in { 5, -1, 1.5, "1" } do
        refuses("no_such_grade", Onyx.SetCharacterJob(1, "police", grade, fn))
    end
    return "ok"
end
function ops.awayxel()
    local function fn() end
    refuses("xel_keeps_it", Onyx.GetJobMembers("police", fn))
    refuses("xel_keeps_it", Onyx.GetCharacter(1, fn))
    refuses("xel_keeps_it", Onyx.SetCharacterJob(1, "police", 0, fn))
    return "ok"
end
function ops.set(source, key, value)
    local p = Onyx.GetPlayer(source)
    same(p:Set(key, value, { save = true, sync = "all" }), true)
    return "ok"
end
-- What a script and the games see of who plays now.
function ops.now(source, key)
    local p = Onyx.GetPlayer(source)
    local shown = player_data.get(source, "onyx:character")
    same(shown, p.character, "in their own game")
    same(p:Get("character"), p.character, "as data")
    if p.character then
        same(player_data.is_private(source, "onyx:character"), true)
        same(Onyx.GetPlayerByCharacter(p.character.id).source, source)
        refuses("reserved", p:Set("character", { id = 1 }))
    end
    same(player_data.get(source, `onyx:{key}`), p:Get(key), "sent")
    return `{p.character and p.character.name} {p:GetMoney("cash")} {p:GetJob().name} {p:Get(key)}`
end
function ops.zone(source)
    return tostring(player(source).zone)
end
-- Nothing of a character stays in the games while they choose.
function ops.nothing(source)
    for _, key in { "character", "money", "job", "gang", "bag" } do
        same(player_data.get(source, "onyx:" .. key), nil, key)
    end
    return "ok"
end
register_command("c", function(source, args)
    if source ~= 0 then
        return
    end
    local what = args[1]
    local function done(text)
        print(`C {what}: {text}`)
    end
    local ran, ok, why = pcall(ops[what], sourceOf(args[2]), args[3], args[4], args[5], args[6], done)
    if not ran then
        done(`FAIL {ok}`)
    elseif type(ok) == "string" then
        done(ok)
    elseif not ok then
        done(tostring(why))
    end
end)

-- Items through the SDK, with Phantom Inventory on the server.
function steps.items(name)
    local p = byName(name)
    same(Onyx.IsAllowed("items"), true, "allowed")
    same(p:HasItem("lockpick"), false, "none yet")
    same(p:AddItem("lockpick", 2, "found", { durability = 20 }), true, "added")
    same(p:CountItem("lockpick"), 2, "count")
    same(p:RemoveItem("lockpick", 1), true, "removed")
    same(p:HasItem("lockpick"), true, "one left")
    same(p:CanCarry("scrap", 1000), false, "too heavy")
    same(p:BuyItem("lockpick", 3, "bank", 300, "Tools"), 2200, "bought")
    same(p:SellItem("lockpick", 4, "cash", 40), 540, "sold")
    refuses("missing", p:SellItem("lockpick", 1, "cash", 40))
    refuses("not_enough", p:BuyItem("water", 1, "cash", 541))
    refuses("use_money", p:AddItem("cash", 5))
    same(Onyx.GetItem("water").label, "Water", "item")
    same(Onyx.GetItemList().water, "Water", "list")
    same(#p:GetItems() > 0, true, "items")
    same(p:GetMoney(), { bank = 2200, cash = 540 }, "money")
end

function steps.xelitems(name)
    refuses("xel_keeps_it", byName(name):BuyItem("water", 1, "cash", 5))
end

-- One script asking for another one.
function steps.asno(name)
    refuses("not_allowed", call("onyx", "As", "onyx_admin", "AddMoney", byName(name).source, "cash", 5, "x"))
    same(call("onyx", "IsGoBetween"), false, "on the list")
    same(byName(name):GetMoney("cash"), 500, "cash")
end

function steps.asask(name)
    local source = byName(name).source
    refuses("not_allowed", call("onyx", "As", "some_shop", "AddMoney", source, "cash", 5, "x"))
    refuses("not_allowed", call("onyx", "As", "some_shop", "SetJob", source, "police", 1))
    refuses("no_such_function", call("onyx", "As", "some_shop", "Nope", source))
    refuses("no_such_function", call("onyx", "As", "some_shop", "As", "onyx_admin", "GetRank", source))
    refuses("bad_script", call("onyx", "As", "", "GetRank", source))
    same(call("onyx", "IsGoBetween"), true, "on the list")
    same(call("onyx", "IsGoBetween", "onyx_admin"), false, "another one on the list")
    same(call("onyx", "As", "some_shop", "GetMoney", source, "cash"), 500, "reading")
end

-- While it is changed another script hears of it. That one doesn't get the name as well.
function steps.asmay(name)
    local source = byName(name).source
    same(call("onyx", "As", "some_shop", "AddMoney", source, "cash", 25, "A tip"), 525, "as the shop")
    same(call("onyx", "IsAllowed", "jobs"), true, "itself again")
end

function steps.aslog()
    same({ seen.log.script, seen.log.category }, { "some_shop", "money" }, "in the log")
end

function steps.keeps(name)
    same(Onyx.KeepsMoney(), true, "Onyx keeps it")
    same(byName(name):AddMoney("cash", 5, "x"), 505, "adding")
end

function steps.exchange(name)
    local p = byName(name)
    local function deal(d, why) return Onyx.Exchange(p.source, d, why or "Deal") end
    same(deal({ give = { { name = "mask", count = 2 }, { name = "scrap", count = 3 } }, money = -20 }), true, "bought two things")
    same({ p:CountItem("mask"), p:CountItem("scrap"), p:GetMoney("cash") }, { 2, 3, 480 }, "after")
    refuses("not_enough", deal({ give = { { name = "mask", count = 1 } }, money = -481 }))
    refuses("missing", deal({ take = { { name = "mask", count = 1 }, { name = "scrap", count = 4 } }, money = 5 }))
    refuses("no_such_account", deal({ take = { { name = "mask", count = 1 } }, money = 5, account = "gold" }))
    refuses("use_money", deal({ give = { { name = "cash", count = 1 } } }))
    refuses("bad_count", deal({ give = { { name = "mask", count = -1 } } }))
    refuses("bad_amount", deal({ give = { { name = "mask", count = 1 } }, money = 0.5 }))
    refuses("bad_value", deal({}))
    refuses("bad_value", deal({ give = { mask = 1 } }))
    same({ p:CountItem("mask"), p:CountItem("scrap"), p:GetMoney("cash") }, { 2, 3, 480 }, "nothing changed")
    same(deal({ take = { { name = "mask", count = 1 } }, give = { { name = "lockpick", count = 1 } }, money = 7, account = "bank" }), true, "traded")
    same({ p:CountItem("mask"), p:CountItem("lockpick"), p:GetMoney("bank") }, { 1, 1, 2507 }, "traded, after")
    same(deal({ money = 3 }), true, "money alone")
    refuses("not_allowed", call("onyx", "As", "some_shop", "Exchange", p.source, { money = 5 }, "x"))
    refuses("not_allowed", call("onyx", "As", "some_shop", "Exchange", p.source, { give = { { name = "mask", count = 1 } } }, "x"))
    same(p:GetMoney("cash"), 483, "at the end")
end

-- And without it.
function steps.noitems(name)
    local p = byName(name)
    refuses("no_inventory", p:AddItem("water", 1))
    refuses("no_inventory", p:RemoveItem("water", 1))
    refuses("no_inventory", p:BuyItem("water", 1, "cash", 5))
    refuses("no_inventory", p:SellItem("water", 1, "cash", 5))
    refuses("no_inventory", p:GetItems())
    refuses("no_inventory", Onyx.GetItem("water"))
    same(p:HasItem("water"), false, "has")
    same(p:CanCarry("water"), false, "can")
    same(p:GetMoney("cash"), 500, "nothing paid")
end

-- ------------------------------------------------------------- owned cars

local function cars(name, ...)
    return call("onyx_cars", name, ...)
end
-- The first car of theirs with that name.
local function carOf(who, name)
    for _, car in cars("GetCars", byName(who).source) do
        if car.name == name then
            return car
        end
    end
    return nil
end

function steps.givecar(who, name)
    local car, why = cars("GiveCar", byName(who).source, name)
    if not car then
        error(why, 0)
    end
    same(cars("GetOwnedCar", car.id).plate, car.plate, "by id")
    same(cars("GetCarByPlate", string.lower(car.plate)).id, car.id, "by plate")
    same(cars("GetCarByObject", car.object).id, car.id, "by object")
    same({ car.name, car.state, car.locked, car.owner_name }, { name, "out", false, `{who} Tester` }, "the car")
end
function steps.nogive(who, name)
    local _, why = cars("GiveCar", byName(who).source, name)
    error(why or "given", 0)
end
function steps.takecar(who, name)
    local car = carOf(who, name)
    same(cars("TakeCar", car.id, { text = "Staff took it." }).id, car.id)
    same(carOf(who, name), nil, "still theirs")
end
function steps.carkeys(a, b)
    local p, q, car = byName(a), byName(b), carOf(a, "mule")
    same(cars("HasKey", p.source, car.object), true, "owner")
    same(cars("HasKey", q.source, car.object), false, "no key yet")
    same(cars("GiveKey", car.id, q.source), true, "given")
    refuses("has_key", cars("GiveKey", car.id, q.source))
    refuses("is_owner", cars("GiveKey", car.id, p.source))
    refuses("not_loaded", cars("GiveKey", car.id, 99))
    same(cars("HasKey", q.source, car.object), true, "has key")
    same(#cars("GetCars", q.source), 0, "not their car")
    same(cars("TakeKey", car.id, q.source), true, "taken")
    refuses("no_key", cars("TakeKey", car.id, q.source))
    same(cars("HasKey", q.source, car.object), false, "gone")
    same(cars("GiveKey", car.id, q.source), true, "again")
end
function steps.carwrong(who)
    local source, car = byName(who).source, carOf(who, "mule")
    refuses("no_such_car", cars("GiveCar", source, "nope"))
    refuses("bad_value", cars("GiveCar", source, 5))
    refuses("bad_plate", cars("GiveCar", source, "mule", { plate = "much too long" }))
    refuses("plate_taken", cars("GiveCar", source, "mule", { plate = string.lower(car.plate) }))
    refuses("bad_place", cars("GiveCar", source, "mule", { x = 1, y = 0 / 0, z = 3 }))
    refuses("not_loaded", cars("GiveCar", 99, "mule"))
    refuses("no_such_car", cars("TakeCar", 99))
    refuses("no_such_car", cars("TakeCar", "1"))
    refuses("bad_value", cars("SetLocked", car.id, "yes"))
    refuses("bad_value", cars("SendToRepair", car.id, -1))
    refuses("bad_value", cars("SendToRepair", car.id, 99999))
    refuses("not_in_repair", cars("RepairCar", car.id))
    same(#cars("GetCars", source), 1, "nothing was given")
end
function steps.carshop(who, name)
    local car = carOf(who, name)
    same(cars("SetLocked", car.id, true), true, "locked")
    same(car_locked(car.object), true, "in the world")
    same(cars("SendToRepair", car.id, 5), true, "to the shop")
    local now = cars("GetOwnedCar", car.id)
    same({ now.state, now.object or "gone", now.ready_in > 290 }, { "tow", "gone", true }, "in the shop")
    refuses("in_repair", cars("SendToRepair", car.id, 5))
    refuses("in_repair", cars("SetLocked", car.id, false))
    refuses("in_repair", cars("BringCar", car.id, byName(who).source))
    refuses("in_repair", cars("SendHome", car.id))
    same(cars("RepairCar", car.id), true, "out again")
    now = cars("GetOwnedCar", car.id)
    same({ now.state, now.locked, car_locked(now.object) }, { "out", true, true }, "back, locked")
end
function steps.bringcar(who, name)
    local car = carOf(who, name)
    same(cars("BringCar", car.id, byName(who).source), true, "brought")
    same(cars("GetOwnedCar", car.id).object ~= nil, true, "in the world")
    same(cars("SendHome", car.id), true, "home")
end
function steps.carsthere(who, plate)
    -- plate is "ONX", its number is lost on the way: a step gets two words.
    local list = cars("GetCars", byName(who).source)
    same({ #list, string.sub(list[1].plate, 1, 3), list[1].locked }, { 1, plate, true })
end
function steps.nocars(who)
    local source = byName(who).source
    refuses("not_allowed", cars("GiveCar", source, "mule"))
    refuses("not_allowed", cars("TakeCar", 1))
    refuses("not_allowed", cars("SetLocked", 1, true))
    same(#cars("GetCars", source), 0)
end
function steps.xelcars(who)
    refuses("xel_keeps_it", cars("GiveCar", byName(who).source, "mule"))
    refuses("xel_keeps_it", cars("GetCars", byName(who).source))
end

register_command("t", function(source, args)
    if source ~= 0 then
        return
    end
    local ok, err = pcall(steps[args[1]], args[2], args[3])
    print(ok and `PASS {args[1]}` or `FAIL {args[1]}: {err}`)
end)
-- `ui 1 Menu {"title":"Shop"}` asks player 1 through the SDK and prints what comes back.
register_command("ui", function(_, args, raw)
    local def = json.decode(string.match(raw, "^ui %S+ %S+ (.+)$") or "null")
    local p = Onyx.GetPlayer(tonumber(args[1]))
    if args[2] == "Notify" then
        return print("ASKED", json.encode({ p:Notify(table.unpack(def)) }))
    end
    if args[2] == "Close" then
        return print("ASKED", json.encode({ p:Close(def) }))
    end
    local ok, why = p[args[2]](p, def, function(...)
        print(`GOT {args[2]} {json.encode({ ... })} of {select("#", ...)}`)
    end)
    print(`ASKED {ok} {why}`)
end)
-- `sdk GetPlaces ["shop"]` calls Onyx.GetPlaces("shop") and prints what it gives.
register_command("sdk", function(_, args, raw)
    local values = json.decode(string.match(raw, "^sdk %S+ (.+)$") or "[]")
    -- What only a player has, such as SetJob, is asked of the player with that number.
    if not Onyx[args[1]] then
        local who = Onyx.GetPlayer(table.remove(values, 1))
        return print("RESULT", json.encode({ who[args[1]](who, table.unpack(values)) }))
    end
    print("RESULT", json.encode({ Onyx[args[1]](table.unpack(values)) }))
end)
-- `placetype shop {"label":"Shop"}` makes a kind of place, and prints who uses one.
register_command("placetype", function(_, args, raw)
    print("RESULT", json.encode({ Onyx.RegisterPlace(args[1], json.decode(string.match(raw, "^placetype %S+ (.+)$")), function(source, place, how)
        print(`USED {args[1]} {source} {how} {json.encode(place)}`)
    end) }))
end)
