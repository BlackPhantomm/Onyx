-- The radar: what is around a member of staff, and what may be done with it. The game
-- of whoever looks shows it and finds the map's own things; how far they see, what is
-- told to them and every power are decided here. Off duty nothing is sent.
local actions, ask, carSays = Admin.actions, Admin.ask, Admin.carSays

local MOST = 120        -- things told at once, the nearest first
local NEAR = 50         -- metres a game can find doors and parts of the map in
local STREET = 30       -- metres of street that are cleared
local HEARD = 200       -- players this near are asked to clear it too

local function metres(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

-- How far this rank sees, in metres.
local function reach(source)
    local far = Config.radar[Admin.rank(source) or ""]
    return if far == "all" then math.huge else tonumber(far) or 0
end

-- For the page: nil hides the tab.
function Admin.radar(source)
    if not Admin.can(source, "radar") or reach(source) <= 0 then
        return nil
    end
    local far = reach(source)
    return { max = if far == math.huge then nil else far, all = Admin.can(source, "radar_all"), near = NEAR, street = STREET }
end

-- ------------------------------------------------------------------ what is around
-- One look at the server's list serves everybody for a moment.
local seen, seenAt = {}, -10
local function around()
    if now() - seenAt > 1.5 then
        seen, seenAt = objects(), now()
    end
    return seen
end

local function hex(model)
    return (string.gsub(string.lower(tostring(model or "")), "^0x", ""))
end

local names     -- the car list's names, by model
local function nameOf(model)
    if not names then
        names = {}
        for _, section in call("onyx_cars", "GetSections") or {} do
            for _, car in call("onyx_cars", "GetSection", section.name) or {} do
                names[hex(car.model)] = names[hex(car.model)] or car.label
            end
        end
        if next(names) == nil then
            names = nil     -- the car script isn't up yet
            return nil
        end
    end
    return names[hex(model)]
end

local function who(id)
    return `{Admin.name(id)} ({id})`
end

local function driverOf(o)
    for _, seated in o.occupants or {} do
        if seated.seat == -1 then
            return seated.player
        end
    end
    return nil
end

local function car(o)
    local driver, inside = driverOf(o), #(o.occupants or {})
    local owned = not o.ambient and call("onyx_cars", "GetCarByObject", o.id) or nil
    local facts = { { "Shared id", tostring(o.id) }, { "Model", hex(o.model) } }
    if owned then
        table.insert(facts, { "Plate", owned.plate })
        table.insert(facts, { "Owned by", owned.owner_name })
    end
    if type(o.fuel) == "number" then
        table.insert(facts, { "Fuel", `{math.floor(o.fuel * 100 + 0.5)} %` })
    end
    if (o.owner or 0) ~= 0 and player(o.owner) then
        table.insert(facts, { "Run by", who(o.owner) })
    end
    local sub = if driver then `Driven by {who(driver)}`
        elseif inside > 0 then `{inside} inside, nobody drives`
        elseif o.ambient then `The game's own, {if o.driving then "driving" else "parked"}`
        elseif owned then `{owned.owner_name} owns it, plate {owned.plate}`
        else "Nobody in it"
    return {
        kind = "vehicle", id = o.id, model = hex(o.model), facts = facts, sub = sub, driver = driver, inside = inside,
        name = owned and owned.label or nameOf(o.model) or (o.ambient and "Traffic car" or "Car"),
        owned = owned ~= nil or nil, game = o.ambient == true or nil,
        tag = if owned then "owned" elseif o.ambient then "traffic" else nil,
    }
end

local function person(p, by)
    local _, rank = Admin.rank(p.id)
    local facts, sub = { { "Number", tostring(p.id) } }, rank and `{rank}, {if Admin.onDuty(p.id) then "on" else "off"} duty` or "On foot"
    local object = type(p.car) == "table" and p.car.object
    local o = object and object(object)
    if o then
        local inside = nameOf(o.model) or "a car"
        table.insert(facts, { "In", `{inside}{if p.car.driver then ", driver" else ""}` })
        sub = rank and sub or `In {inside}`
    end
    return {
        kind = "player", id = p.id, name = p.name, sub = sub, facts = facts, staff = rank ~= nil or nil,
        above = not Admin.above(by, p.id) or nil, tag = o and (if p.car.driver then "driving" else "in a car") or nil,
    }
end

local function look(source)
    local me = player(source)
    local at = me and me.pos
    if not at then
        return nil
    end
    local all, far, close = Admin.can(source, "radar_all"), reach(source), {}
    local function near(pos, make)
        local d = pos and metres(pos, at)
        if d and d <= far then
            table.insert(close, { d = d, pos = pos, make = make })
        end
    end
    for _, p in players() do
        if p.id ~= source and p.zone == me.zone then
            near(p.pos, function() return person(p, source) end)
        end
    end
    for _, o in around() do
        if o.zone == me.zone and (all or (o.kind == "vehicle" and not o.ambient)) then
            near(o.pos, function()
                return if o.kind == "vehicle" then car(o) else {
                    kind = "ped", id = o.id, model = hex(o.model), name = "Person", game = o.ambient == true or nil,
                    sub = if o.ambient then "The game's own" else "Put there by a script",
                    facts = { { "Shared id", tostring(o.id) }, { "Model", hex(o.model) } },
                }
            end)
        end
    end
    -- The doors that Phantom Doorlock keeps. The rest are found by the game itself.
    if all then
        far = math.min(far, NEAR)
        for _, d in call("phantomdoorlock", "GetDoors") or {} do
            near(d, function()
                return { kind = "door", id = d.id, setup = true, locked = d.locked, name = d.name, tag = if d.locked then "locked" else "open",
                    sub = `Phantom Doorlock{if d.group then `, {d.group}` else ""}`, facts = { { "Door", tostring(d.id) } } }
            end)
        end
    end
    table.sort(close, function(a, b) return a.d < b.d end)
    local found = {}
    for i = 1, math.min(#close, MOST) do
        local thing = close[i].make()
        thing.x, thing.y, thing.z = close[i].pos.x, close[i].pos.y, close[i].pos.z
        table.insert(found, thing)
    end
    return { found = found, total = #close, near = all and NEAR or nil }
end

-- A game asks again and again while its radar is open. No answer to anybody else.
net.on("onyx_admin:radar", function(sender)
    if Admin.may(sender, "radar") then
        net.emit(sender, "onyx_admin:found", look(sender) or false)
    end
end)
net.limit("onyx_admin:radar", 15, 10000)

-- ---------------------------------------------------------------------- the powers
-- The shared thing a click named, as it is now: never what the page says about it.
local function thing(ctx, kind)
    local ok, why = Admin.may(ctx.source, "radar")
    if not ok then
        return nil, why
    end
    local me, id = ctx.source ~= 0 and player(ctx.source), ctx.data.id
    if not me or not me.pos then
        return nil, "Only in the game."
    end
    local o = type(id) == "number" and id % 1 == 0 and id >= 1 and id <= 2 ^ 53 and object(id)
    if not o or (kind and o.kind ~= kind) or not o.pos then
        return nil, "That is gone."
    end
    local hidden = (o.ambient or o.kind ~= "vehicle") and not Admin.can(ctx.source, "radar_all")
    if hidden or o.zone ~= me.zone or metres(o.pos, me.pos) > reach(ctx.source) then
        return nil, "That is too far away."
    end
    ctx.text = if o.kind == "vehicle" then `{nameOf(o.model) or "car"} {o.id}` else `person {o.id}`
    return o
end

-- Nobody's car goes away from under somebody of the same rank or a higher one.
local function mayMove(ctx, o, owned)
    for _, seated in o.occupants or {} do
        local ok, why = Admin.above(ctx.source, seated.player)
        if not ok then
            return false, why
        end
    end
    for _, p in owned and players() or {} do
        local ok, why = Admin.above(ctx.source, p.id)
        if not ok then
            for _, own in call("onyx_cars", "GetCars", p.id) or {} do
                if own.id == owned.id then
                    return false, why
                end
            end
        end
    end
    return true
end

-- Where a car stands, and a place to stand next to it.
local function spot(o)
    local at, h = o.pos, math.rad(o.heading or 0)
    return { id = o.id, x = at.x, y = at.y, z = at.z, to = { x = at.x - math.cos(h) * 2.2, y = at.y - math.sin(h) * 2.2, z = at.z } }
end

local function riding(source)
    local p = player(source)
    return p and type(p.car) == "table"
end

-- To a car or a person of the game, or to a place: a door or a part of the map, that
-- only the game knows. A place counts only as far as the rank sees.
actions.radar_goto = {
    what = "goto",
    run = function(ctx)
        if ctx.data.id ~= nil then
            local o, why = thing(ctx)
            if not o then
                return false, why
            end
            ask(ctx.source, "teleport", spot(o).to, ctx.source)
            return true, "On your way."
        end
        local ok, why = Admin.may(ctx.source, "radar_all")
        if not ok then
            return false, why
        end
        local at, me = {}, ctx.source ~= 0 and player(ctx.source)
        for _, k in { "x", "y", "z" } do
            local n = ctx.data[k]
            if type(n) ~= "number" or n ~= n or math.abs(n) > 20000 then
                return false, "That isn't a place."
            end
            at[k] = n
        end
        if not me or not me.pos or metres(at, me.pos) > reach(ctx.source) then
            return false, "That is too far away."
        end
        ctx.text = string.format("%.1f %.1f %.1f", at.x, at.y, at.z)
        ask(ctx.source, "teleport", at, ctx.source)
        return true, "On your way."
    end,
}

-- These happen in the game of whoever asks: it goes there and takes the car over first.
local function beside(kind, says, empty)
    return {
        what = "car",
        run = function(ctx)
            local o, why = thing(ctx, "vehicle")
            if not o then
                return false, why
            elseif o.ambient then
                return false, "That is the game's own car."
            elseif driverOf(o) or (empty and #(o.occupants or {}) > 0) then
                return false, "Somebody is in that car."
            elseif riding(ctx.source) then
                return false, "Get out of your own car first."
            end
            ask(ctx.source, kind, spot(o), ctx.source)
            return true, says
        end,
    }
end
actions.radar_repair = beside("radar_repair", "Going there to repair it.")
actions.radar_flip = beside("radar_flip", "Going there to put it on its wheels.", true)

actions.radar_sit = {
    what = "car",
    run = function(ctx)
        local o, why = thing(ctx, "vehicle")
        if not o then
            return false, why
        elseif o.ambient then
            return false, "That is the game's own car."
        elseif riding(ctx.source) then
            return false, "Get out of your own car first."
        end
        local to = spot(o)
        to.seat = if #(o.occupants or {}) == 0 then -1 else 0
        for _, seated in o.occupants or {} do
            if seated.seat == to.seat then
                to.seat += 1
            end
        end
        ask(ctx.source, "radar_sit", to, ctx.source)
        return true, "Going there to sit in it."
    end,
}

actions.radar_home = {
    what = "car",
    run = function(ctx)
        local o, why = thing(ctx, "vehicle")
        if not o then
            return false, why
        end
        local owned = call("onyx_cars", "GetCarByObject", o.id)
        if not owned then
            return false, "Nobody owns that car."
        end
        ctx.text = `{owned.label} {owned.plate}`
        local ok, no = mayMove(ctx, o, owned)
        if not ok then
            return false, no
        end
        local sent, where = call("onyx_cars", "SendHome", owned.id)
        if not sent then
            return false, carSays(where)
        end
        return true, `The {owned.label} is back {if where then `in {where}` else "where it was parked"}.`
    end,
}

actions.radar_remove = {
    what = "car",
    run = function(ctx)
        local o, why = thing(ctx, "vehicle")
        if not o then
            return false, why
        elseif o.ambient then
            return false, "That is the game's own car."
        end
        -- One that somebody owns is never deleted.
        local owned = call("onyx_cars", "GetCarByObject", o.id)
        if owned then
            return false, `{owned.owner_name} owns that {owned.label}. Send it home instead.`
        end
        local ok, no = mayMove(ctx, o)
        if not ok then
            return false, no
        end
        if not remove_object(o.id) then
            return false, "The server wouldn't take that car away. It may belong to another script."
        end
        seenAt = -10
        return true, "The car is gone."
    end,
}

-- The game's own people and cars.
actions.radar_clear = {
    what = "street",
    run = function(ctx)
        local o, why = thing(ctx)
        if not o then
            return false, why
        elseif not o.ambient or #(o.occupants or {}) > 0 then
            return false, "That isn't one of the game's own."
        elseif not remove_object(o.id) then
            return false, "The server wouldn't take that away."
        end
        seenAt = -10
        return true, "Gone."
    end,
}

actions.radar_street = {
    what = "street",
    run = function(ctx)
        local ok, why = Admin.may(ctx.source, "radar")
        local at, zone = Admin.place(ctx.source)
        if not ok or not at then
            return false, why or "Only in the game."
        end
        -- Each game takes away its own traffic only.
        for _, p in players() do
            if p.zone == zone and p.pos and metres(p.pos, at) <= HEARD then
                ask(p.id, "street", { x = at.x, y = at.y, z = at.z, radius = STREET }, p.id == ctx.source and ctx.source or nil)
            end
        end
        return true, `The street is clear for {STREET} m.`
    end,
}

actions.radar_lock = {
    what = "doors",
    run = function(ctx)
        local ok, why = Admin.may(ctx.source, "radar_all")
        if not ok then
            return false, why
        end
        local id, locked = ctx.data.id, ctx.data.locked
        local at = Admin.place(ctx.source)
        local door = type(id) == "number" and call("phantomdoorlock", "GetDoor", id)
        if not door or type(locked) ~= "boolean" then
            return false, "Phantom Doorlock doesn't keep that door."
        elseif not at or metres(door, at) > math.min(reach(ctx.source), NEAR) then
            return false, "That is too far away."
        end
        ctx.text = door.name
        local done, no = call("phantomdoorlock", "SetDoorLocked", door.id, locked, ctx.source)
        if not done then
            return false, if no == "not_allowed" then "onyx_admin may not lock doors. In the console: onyx allow onyx_admin doors"
                elseif no == "held" then `{door.name} is held open. Switch that off in the door editor first.`
                else `{door.name} didn't change: {no or "Phantom Doorlock isn't running"}.`
        end
        return true, `{door.name} is {if locked then "locked" else "unlocked"}.`
    end,
}
