-- The game half: shows the menu, passes the clicks on, and does what the server asks
-- of this player's game. It decides nothing. Created by BlckPhantom
local key = "f10"
local open = false
local askedAt, refreshedAt, lostAt = -10, 0, nil
local looking = false       -- the radar is on the screen
local stopAim               -- further down, with the radar

local function page(message)
    local ok, sent = pcall(SendNUIMessage, message)
    return ok and sent ~= false
end

local function close()
    if open then
        open, looking = false, false
        lostAt = nil
        page({ type = "close" })
        SetNuiFocus(false, false)
    end
end

net.on("onyx_admin:open", function(data, lists)
    if not open then
        SetNuiFocusKeepInput(false)
        -- The menu only shows once it has the mouse, or the player would be stuck.
        if SetNuiFocus(true, true) ~= true then
            return ui.notify("The menu can't open right now. Close other windows first.")
        end
        open, lostAt, refreshedAt = true, nil, now()
        stopAim()
    end
    if not page({ type = "open", data = data, lists = lists }) then
        close()
        ui.notify("The menu can't be shown on this PC. The commands work: /help")
    end
end)

net.on("onyx_admin:data", function(data)
    if open then
        page({ type = "data", data = data })
    end
end)

net.on("onyx_admin:result", function(result)
    if type(result) ~= "table" or type(result.text) ~= "string" then
        return
    end
    if open then
        page({ type = "result", ok = result.ok == true, text = result.text })
    else
        ui.notify(result.text, 6000)
    end
end)

net.on("onyx_admin:key", function(name)
    if type(name) == "string" and input.has_key(name) then
        key = name
    end
end)

RegisterNUICallback("close", function(_, cb)
    cb({})
    close()
end)

RegisterNUICallback("act", function(data, cb)
    cb({})
    if open and type(data) == "table" and type(data.name) == "string" then
        net.emit("onyx_admin:act", data.name, data.data)
    end
end)

-- ----------------------------------------------------------------------- the radar
-- The server says what is around. The game adds what only it knows, for those who may
-- see it: doors, cash machines, pumps and the parts of the map.
local AIM_FAR = 150         -- metres
local PARTS = 60            -- parts of the map at once, the nearest first
local WIDE = { vehicle = 2.5, door = 1.5, object = 1.2 }    -- how near the crosshair counts, in metres
local found, near, sentAt = {}, nil, -10
local parts, partsAt = {}, nil          -- found when asked, and where that was
local aiming, aimed, aimedAt = nil, nil, nil     -- the timer, what is in the crosshair, how far
local after = nil                       -- what to pick once the menu is back
local job = nil                         -- something that takes a moment

local function try(f, ...)
    local ok, a, b = pcall(f, ...)
    if ok then
        return a, b
    end
    return nil, a
end

local function here()
    local p = try(function()
        return player(me().id)
    end)
    local at = p and p.pos
    return at and { x = at.x, y = at.y, z = at.z, heading = p.heading or 0 } or nil
end

local function metres(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

-- What this game finds within `near` metres.
local function own(at)
    local list = {}
    local function add(kind, name, sub, thing, id)
        if type(thing.x) == "number" and type(thing.y) == "number" and type(thing.z) == "number" then
            table.insert(list, { kind = kind, name = name, sub = sub, x = thing.x, y = thing.y, z = thing.z,
                id = id or string.format("%.1f %.1f %.1f", thing.x, thing.y, thing.z), model = thing.model and tostring(thing.model) })
        end
    end
    for _, door in try(function() return world.doors(near) end) or {} do
        local kept = false
        for _, thing in found do
            kept = kept or (thing.kind == "door" and metres(thing, door) < 1)
        end
        if not kept then
            add("door", "Door", if door.locked then "Locked by the game" else "Not in Phantom Doorlock", door, tostring(door.id))
        end
    end
    for _, thing in try(function() return atm.near(10) end) or {} do
        add("atm", "Cash machine", "Part of the map", thing)
    end
    for _, thing in try(function() return pump.near(10) end) or {} do
        add("pump", "Fuel pump", "Part of the map", thing)
    end
    if not partsAt or metres(partsAt, at) > 5 then
        parts, partsAt = {}, at
        for _, part in try(function() return world.parts(near) end) or {} do
            if type(part.x) == "number" and type(part.y) == "number" and type(part.z) == "number" then
                table.insert(parts, part)
            end
        end
        table.sort(parts, function(a, b) return metres(a, at) < metres(b, at) end)
    end
    for i = 1, math.min(#parts, PARTS) do
        add("object", "Map object", tostring(parts[i].model), parts[i])
    end
    return list
end

local all = {}      -- what the server found and what this game found
local function dark()
    found, all, near = {}, {}, nil
    page({ type = "radar", found = {}, dark = true })
end

net.on("onyx_admin:found", function(result)
    if type(result) ~= "table" or type(result.found) ~= "table" then
        stopAim()
        return dark()
    end
    local at = here()
    if not (looking or aiming) or not at then
        return
    end
    found, near = result.found, type(result.near) == "number" and result.near or nil
    all = table.clone(found)
    for _, thing in near and own(at) or {} do
        table.insert(all, thing)
    end
    page({ type = "radar", found = all, total = result.total, me = at })
end)

RegisterNUICallback("radar", function(data, cb)
    cb({})
    looking = open and type(data) == "table" and data.on == true
    if looking then
        sentAt = -10
        if data.again then
            partsAt = nil
        end
    end
end)

RegisterNUICallback("mark", function(data, cb)
    cb({})
    if open and type(data) == "table" then
        local ok = pcall(function()
            map.waypoint(data.x, data.y, data.z)
        end)
        page({ type = "result", ok = ok, text = if ok then "It is on your map." else "This game can't mark a place." })
    end
end)

-- What the crosshair is on: the thing nearest to the line from the camera, and not
-- behind a wall.
local function sight()
    local eye = try(function() return camera.get() end)
    if not eye then
        return nil
    end
    local h, p = math.rad(eye.heading), math.rad(eye.pitch)
    local x, y, z = -math.sin(h) * math.cos(p), math.cos(h) * math.cos(p), math.sin(p)
    local hit = try(function()
        return world.raycast({ x = eye.x, y = eye.y, z = eye.z }, { x = eye.x + x * AIM_FAR, y = eye.y + y * AIM_FAR, z = eye.z + z * AIM_FAR })
    end)
    local far = hit and metres(hit, eye) or AIM_FAR
    local best, least = nil, math.huge
    for _, thing in all do
        local dx, dy, dz = thing.x - eye.x, thing.y - eye.y, thing.z - eye.z
        local along, wide = dx * x + dy * y + dz * z, WIDE[thing.kind] or 1.2
        if along > 0.5 and along < far + wide then
            local off = math.sqrt(math.max(dx * dx + dy * dy + dz * dz - along * along, 0))
            if off < wide and off + along * 0.05 < least then
                best, least = thing, off + along * 0.05
            end
        end
    end
    return best, best and metres(best, eye)
end

function stopAim()
    if aiming then
        clear_timer(aiming)
        aiming, aimed = nil, nil
        page({ type = "aim", on = false })
    end
end

-- Only the server opens the menu, so it is asked for again. `thing` is picked in it.
local function back(thing, remove)
    after = { thing = thing, remove = remove, at = now() }
    askedAt = now()
    stopAim()
    net.emit("onyx_admin:menu")
end

local function aim()
    local thing, d = sight()
    if thing ~= aimed or (d and math.floor(d)) ~= aimedAt then
        aimed, aimedAt = thing, d and math.floor(d)
        page({ type = "aim", on = true, thing = thing, d = d })
    end
    if input.overlay_busy() then
        return
    elseif input.pressed("escape") or input.pressed("backspace") then
        back(nil)
    elseif not thing then
        return
    elseif input.pressed("e") then
        back(thing)
    elseif input.pressed("g") then
        if thing.kind == "player" then
            net.emit("onyx_admin:act", "goto", { target = thing.id })
        elseif thing.kind == "vehicle" or thing.kind == "ped" then
            net.emit("onyx_admin:act", "radar_goto", { id = thing.id })
        else
            net.emit("onyx_admin:act", "radar_goto", { x = thing.x, y = thing.y, z = thing.z })
        end
    elseif thing.kind == "vehicle" and not thing.game and input.pressed("r") then
        net.emit("onyx_admin:act", "radar_repair", { id = thing.id })
    elseif thing.kind == "vehicle" and not thing.game and input.pressed("x") then
        back(thing, true)       -- the menu asks first
    end
end

RegisterNUICallback("aim", function(_, cb)
    cb({})
    if open and near and not aiming then
        close()
        aiming = set_interval(50, aim)
        page({ type = "aim", on = true })
    end
end)

local function radarTick()
    if (looking or aiming) and now() - sentAt > (if aiming then 1 else 2) then
        sentAt = now()
        net.emit("onyx_admin:radar")
    end
    if open and after then
        page({ type = "pick", thing = after.thing, remove = after.remove })
        after = nil
    elseif after and now() - after.at > 3 then
        after = nil
    end
    -- A car is taken over first, and that needs a few tries.
    if job and now() - job.tried >= 1 then
        job.tried = now()
        local ok, why = try(job.step)
        if ok == true or now() - job.at > 8 then
            net.emit("onyx_admin:done", job.n, ok == true, ok ~= true and string.sub(tostring(why or "it took too long"), 1, 100) or nil)
            job = nil
        end
    end
end

on("tick", function()
    radarTick()
    if open then
        -- Something else took the mouse: don't leave a menu that can't be clicked.
        if IsNuiFocused() then
            lostAt = nil
        else
            lostAt = lostAt or now()
            if now() - lostAt > 0.5 then
                return close()
            end
        end
        if now() - refreshedAt > 3 then
            refreshedAt = now()
            net.emit("onyx_admin:refresh")
        end
    elseif now() - askedAt > 1 and input.pressed(key) and not input.overlay_busy() then
        askedAt = now()
        -- The server says nothing to somebody who isn't staff.
        net.emit("onyx_admin:menu")
    end
end)

-- ------------------------------------------------- what the server asks for
local tasks = {}

function tasks.teleport(d)
    close()
    teleport.to(d.x, d.y, d.z)
    return true
end
function tasks.close()
    close()
    return true
end
function tasks.noclip(d)
    if d.on then
        close()
    end
    noclip.set(d.on == true)
    return true
end
function tasks.freeze(d)
    return ped.set({ frozen = d.on == true })
end
function tasks.godmode(d)
    return ped.set({ invincible = d.on == true })
end
function tasks.heal()
    if health.set(100000) or health.revive() then
        return true
    end
    return false, "they can't be healed right now"
end
function tasks.disarm()
    local held = weapon.current()
    if not held then
        return false, "no weapon known yet"
    end
    return weapon.remove(held)
end
function tasks.skin(d)
    if d.model == "reset" then
        skin.reset()
    else
        skin.set(d.model)
    end
    return true
end
function tasks.car_repair()
    return car.repair()
end
function tasks.car_flip()
    return car.flip()
end

-- To a car first, and then what is to be done there. The answer comes when it is done.
local function beside(d, step)
    close()
    local at = here()
    if not at or metres(at, d) > 3 then
        teleport.to(d.to.x, d.to.y, d.to.z)
    end
    job = { n = d.n, step = step, at = now(), tried = now() }
    return "later"
end
local function taken(d, step)
    local mine = false
    return beside(d, function()
        if not mine then
            local ok, why = car.take(d.id)
            if ok ~= true then
                return false, if ok == "asked" then "the car wasn't handed over" else why
            end
            mine = true
        end
        return step(d.id)
    end)
end
function tasks.radar_repair(d)
    return taken(d, car.repair)
end
function tasks.radar_flip(d)
    return taken(d, car.flip)
end
function tasks.radar_sit(d)
    return beside(d, function()
        return ped.enter_vehicle(d.id, d.seat) == true, "the seat is taken or too far away"
    end)
end
function tasks.street(d)
    local cleared, why = car.clear_street(d.radius, { x = d.x, y = d.y, z = d.z })
    return type(cleared) == "number", why
end

net.on("onyx_admin:do", function(d)
    if type(d) ~= "table" then
        return
    end
    local task = tasks[d.kind]
    local ran, ok, why = pcall(task or function()
        return false, "this version can't"
    end, d)
    if not ran then
        ok, why = false, ok
    elseif ok == "later" then
        return
    end
    net.emit("onyx_admin:done", d.n, ok == true, ok ~= true and string.sub(tostring(why or "refused"), 1, 100) or nil)
end)

net.on("onyx_admin:announce", function(text)
    if type(text) == "string" and not ui.game_notice("big", "Staff", text, 8) then
        ui.notify(`[Staff] {text}`, 8000)
    end
end)

-- Staff who don't want to be seen. Each game hides them on its own screen.
net.on("onyx_admin:hide", function(id, on)
    NetworkConcealPlayer(id, on == true)
end)

on("resource_started", function()
    net.emit("onyx_admin:hello")
end)
-- The page was loaded again and shows nothing: give the mouse back.
on("nui_ready", function(again)
    if again then
        close()
        stopAim()
    end
end)
on("resource_stopping", function()
    close()
    stopAim()
end)
