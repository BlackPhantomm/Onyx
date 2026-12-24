-- What the menu shows, and the clicks that come back from it.
local lines = {}   -- the end of Onyx's log, the newest first
local MOST = 60
local numbered = {}  -- the names of the numbered cars

on("onyx:log", function(line)
    if type(line) ~= "table" then
        return
    end
    table.insert(lines, 1, { at = line.at, category = line.category, script = line.script, name = line.name, character = line.character, text = line.text })
    lines[MOST + 1] = nil
end)

local function readLog()
    Onyx.GetLogs(MOST, function(rows)
        if not rows then
            return
        end
        -- What came in meanwhile is in both.
        local newest = rows[1] and rows[1].at or 0
        local kept = {}
        for _, line in lines do
            if line.at > newest then
                table.insert(kept, line)
            end
        end
        for _, row in rows do
            if #kept < MOST then
                table.insert(kept, { at = row.at, category = row.category, script = row.script, name = row.name, character = row.character, text = row.text })
            end
        end
        lines = kept
    end)
end
on("resource_started", readLog)

local function playerList(source)
    local money, jobs, gangs = Admin.can(source, "money"), Admin.can(source, "job"), Admin.can(source, "gang")
    local owned = Admin.can(source, "car_bring")
    local choosing = Onyx.GetChoosing()
    local list = {}
    for _, p in players() do
        local loaded = Onyx.GetPlayer(p.id)
        local state = Admin.states[p.id] or {}
        local _, rank = Admin.rank(p.id)
        local entry = {
            id = p.id, name = Admin.clean(p.name, 48), rank = rank, duty = state.duty == true,
            frozen = state.frozen == true, godmode = state.godmode == true, invisible = state.invisible == true,
            zone = p.zone, car = type(p.car) == "table" and (p.car.driver and "driver" or "rider") or nil,
            character = loaded and loaded.character and loaded.character.name or nil,
            choosing = table.find(choosing, p.id) ~= nil,
            above = p.id ~= source and Admin.level(p.id) >= Admin.level(source),
        }
        if owned then
            local all = call("onyx_cars", "GetCars", p.id)
            local cars = all and {}
            for _, car in all or {} do
                table.insert(cars, { id = car.id, label = car.label, plate = car.plate, number = car.number, count = car.count,
                    state = car.state, locked = car.locked, metres = car.metres,
                    minutes = car.ready_in and math.max(math.ceil(car.ready_in / 60), 1) or nil,
                    garage = car.garage_name, tow = car.tow_in and math.ceil(car.tow_in / 60) or nil })
            end
            entry.owned = cars
        end
        if money then
            entry.money = call("onyx", "GetMoney", p.id)
        end
        if jobs then
            local job = call("onyx", "GetJob", p.id)
            entry.job = job and { name = job.name, label = job.label, grade = job.grade.level, gradeLabel = job.grade.label, onDuty = job.onDuty }
        end
        if gangs then
            local gang = call("onyx", "GetGang", p.id)
            entry.gang = gang and { name = gang.name, label = gang.label, grade = gang.grade.level, gradeLabel = gang.grade.label }
        end
        table.insert(list, entry)
    end
    table.sort(list, function(a, b)
        return a.id < b.id
    end)
    return list
end

-- Every garage, then the impound lot, and how far they are from this one.
local function garages(source)
    local list, active = call("onyx_cars", "GetGarages")
    if not list then
        return nil
    end
    local p, places = player(source), {}
    for _, garage in list do
        local far = Onyx.Metres(p, garage)
        table.insert(places, { id = garage.id, kind = garage.kind, name = garage.name, spots = garage.spots, cars = garage.cars, nearest = garage.nearest,
            metres = far and math.floor(far + 0.5) })
    end
    return { list = places, active = active }
end

local function data(source)
    local can = {}
    for name, action in Admin.actions do
        can[name] = Admin.can(source, action.what)
    end
    can.log = Admin.can(source, "log")
    local state = Admin.state(source)
    local _, rank = Admin.rank(source)
    local most = Config.max_ban_hours[Admin.rank(source) or ""]
    can.ban = can.ban and most ~= nil
    local out = {
        me = source, rank = rank, duty = Admin.onDuty(source), needDuty = Config.require_duty,
        on = { noclip = state.noclip == true, invisible = state.invisible == true, spectate = spectating(source) },
        can = can, players = playerList(source), radar = Admin.radar(source),
    }
    if can.car_spawn then
        -- How many of a numbered car are left, by name.
        out.left = {}
        for _, name in numbered do
            out.left[name] = call("onyx_cars", "GetLeft", name)
        end
        out.plate = call("onyx_cars", "GetFreePlate")   -- nil while cars can't be owned
    end
    if can.world then
        local w = world.get()
        out.world = { hour = w.hour, minute = w.minute, weather = w.weather, cycle = w.cycle, traffic = w.traffic, people = w.people,
            cops = w.cops, nameplates = w.nameplates }
        out.garages = garages(source)   -- nil while cars can't be owned
        out.doors = call("phantomdoorlock", "GetStatus") or { off = true }   -- not on the server
    end
    if can.ban then
        out.maxBan = most
        out.bans = Bans.show()
        out.recent = {}
        for _, who in Bans.recent do
            if who.level < Admin.level(source) then
                table.insert(out.recent, { id = who.id, name = who.name })
            end
        end
    end
    if can.log then
        out.log = lines
    end
    return out
end

-- What doesn't change while the menu is open is sent once.
local function lists()
    local cars = {}
    numbered = {}
    for _, section in call("onyx_cars", "GetSections") or {} do
        local list = {}
        for _, car in call("onyx_cars", "GetSection", section.name) or {} do
            table.insert(list, { name = car.name, label = car.label, count = car.count })
            if car.count then
                table.insert(numbered, car.name)
            end
        end
        table.insert(cars, { label = section.label, cars = list })
    end
    return { cars = cars, jobs = Onyx.GetJobs(), gangs = Onyx.GetGangs(), weathers = Admin.weathers, reason = Config.reason,
        quick = Config.quick_reasons, colours = Config.colours, key = Config.key }
end

function Admin.open(source)
    if not Admin.can(source, "players") then
        return false, "You are not staff here."
    end
    local list = lists()   -- first: it finds the numbered cars
    net.emit(source, "onyx_admin:open", data(source), list)
    return true
end

net.on("onyx_admin:menu", function(sender)
    Admin.open(sender)
end)
net.on("onyx_admin:refresh", function(sender)
    if Admin.can(sender, "players") then
        net.emit(sender, "onyx_admin:data", data(sender))
    end
end)
net.on("onyx_admin:act", function(sender, name, given)
    if Admin.level(sender) == 0 then
        return
    end
    local ok, text = Admin.run(sender, name, given)
    if not (ok and Admin.actions[name].quiet) then
        net.emit(sender, "onyx_admin:result", { ok = ok, text = text })
    end
    if Admin.can(sender, "players") then
        net.emit(sender, "onyx_admin:data", data(sender))
    end
end)
-- A game that just loaded this script.
net.on("onyx_admin:hello", function(sender)
    Admin.sendHidden(sender)
    net.emit(sender, "onyx_admin:key", Config.key)
end)
net.limit("onyx_admin:menu", 10, 10000)
net.limit("onyx_admin:refresh", 10, 10000)
net.limit("onyx_admin:act", 30, 10000)
net.limit("onyx_admin:hello", 5, 10000)

-- For other scripts: call("onyx_admin", "IsOnDuty", source)
--
-- IsHidden is true for staff who are invisible or watching somebody. Onyx leaves
-- them out of who is nearby.
provide("IsHidden", function(source)
    if type(source) ~= "number" or not player(source) then
        return false
    end
    local state = Admin.states[source]
    return state ~= nil and state.invisible == true or spectating(source) ~= nil
end)
provide("IsOnDuty", function(source)
    return Admin.level(source) > 0 and Admin.onDuty(source)
end)
