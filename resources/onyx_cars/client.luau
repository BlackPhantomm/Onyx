-- The game half: My cars, the lock key, what Left Alt shows on a car, the engine that
-- won't start without a key, and noticing a wreck. It decides nothing: the server
-- checks all it is told. Created by BlckPhantom
local E = "onyx_cars:"
local setup = { command = "mycars", distance = 10 }
local mine = {}         -- car in the world -> true when it is theirs, false for a given key
local owned = {}        -- every owned car in the world this game was told of -> true
local open = false
local askedAt, lostAt = -10, nil
local giving = nil      -- the car Left Alt was used on, until the page is there
local held = false      -- the engine is held off: no key
local seen = {}         -- car -> { whole, gone, told }, for noticing a wreck
local lookedAt = 0

local function page(message)
    local ok, sent = pcall(SendNUIMessage, message)
    return ok and sent ~= false
end

local function say(tone, text)
    if type(text) == "string" and not page({ type = "say", tone = tone, text = text }) then
        ui.notify(text, 5000)
    end
end

-- ------------------------------------------------------------- the page

-- Only this game knows how whole a car is, and how full while it is driven.
local function filled(data)
    for _, row in data.cars do
        if type(row) == "table" and type(row.object) == "number" then
            local health = car.health(row.object)
            row.body = health and health.body or nil
            row.fuel = car.fuel(row.object) or row.fuel
        end
    end
    return data
end

local function close(quiet)
    if open then
        open, lostAt = false, nil
        page({ type = "close" })
        SetNuiFocus(false, false)
        if not quiet then
            net.emit(E .. "act", "close")
        end
    end
end

local function ask()
    askedAt = now()
    net.emit(E .. "open")
end

net.on(E .. "open", function(data)
    if type(data) ~= "table" or type(data.cars) ~= "table" then
        return
    end
    local give
    for _, row in data.cars do
        if giving and row.object == giving and row.mine then
            give = row.id
        end
    end
    giving = nil
    if not open then
        SetNuiFocusKeepInput(false)
        -- It only shows once it has the mouse, or the player would be stuck.
        if SetNuiFocus(true, true) ~= true then
            net.emit(E .. "act", "close")
            return ui.notify("My cars can't open right now. Close other windows first.")
        end
        open, lostAt = true, nil
    end
    if not page({ type = "open", data = filled(data), give = give, key = setup.key }) then
        close(true)
        -- The same in chat, for a PC that can't show pages.
        net.emit(E .. "chat")
    end
end)
net.on(E .. "data", function(data)
    if open and type(data) == "table" and type(data.cars) == "table" then
        page({ type = "data", data = filled(data) })
    end
end)
net.on(E .. "near", function(id, list)
    if open then
        page({ type = "near", id = id, list = list })
    end
end)
net.on(E .. "map", function(x, y, z)
    if type(x) == "number" and type(y) == "number" and type(z) == "number" then
        map.waypoint(x, y, z)
    end
end)
net.on(E .. "say", say)
net.on(E .. "close", function()
    close(true)
end)

RegisterNUICallback("act", function(data, cb)
    cb({})
    if open and type(data) == "table" and type(data.name) == "string" then
        if data.name == "close" then
            close()
        else
            net.emit(E .. "act", data.name, data.data)
        end
    end
end)

-- ------------------------------------------------------------- keys and locks

net.on(E .. "setup", function(told)
    if type(told) == "table" then
        setup = { command = told.command, distance = told.distance }
        for _, name in { "key", "lock" } do
            local key = type(told[name]) == "string" and string.lower(told[name]) or ""
            if key ~= "" and input.has_key(key) then
                setup[name] = key
            elseif key ~= "" then
                print(`onyx_cars/config.luau: there is no key "{key}"`)
            end
        end
    end
end)

net.on(E .. "mine", function(list)
    mine = {}
    if type(list) == "table" then
        for _, pair in list do
            if type(pair) == "table" and type(pair[1]) == "number" then
                mine[pair[1]] = pair[2] == true
            end
        end
    end
end)

net.on(E .. "engine", function(on)
    if on == false then
        held = true
    elseif held then
        held = false
        car.engine()
    end
end)

-- What Left Alt shows on a car they have a key for.
local options = {}

local function option(name, label)
    local id, why = target.add({ kind = "car", label = label, distance = 3 })
    if id then
        options[id] = name
    else
        print(`{label} can't be shown on a car: {why}`)
    end
end

on("target_check", function(id, what)
    local name, object = options[id], type(what) == "table" and what.car or nil
    if not name then
        return nil
    end
    if not object or mine[object] == nil then
        return false
    elseif name == "give" then
        return mine[object]
    end
    return (entity_data.get(object, "locked") == true) == (name == "unlock")
end)

on("target_selected", function(id, what)
    local name, object = options[id], type(what) == "table" and what.car or nil
    if not name or not object then
        return
    elseif name == "give" then
        giving = object
        ask()
    else
        net.emit(E .. "lock", object)
    end
end)

-- ------------------------------------------------------------- wrecks

on("entity_data", function(object, key, value)
    if key == "onyx_owned" then
        owned[object] = value and true or nil
        if not value then
            seen[object] = nil
        end
    end
end)

-- A wrecked car still has its plate but no health. One that is out of sight has
-- neither. Twice in a row, as the two are not read in the same moment.
local function look(object)
    local s = seen[object]
    if car.health(object) then
        if not s or s.gone > 0 then
            seen[object] = { gone = 0, told = -100 }
        end
    elseif s and car.plate(object) then
        s.gone += 1
        if s.gone >= 2 and now() - s.told > 10 then
            s.told = now()
            net.emit(E .. "wrecked", object)
        end
    else
        seen[object] = nil
    end
end

-- ------------------------------------------------------------- the clock

on("tick", function()
    if held then
        car.engine(false)
    end
    local time = now()
    if open then
        -- Something else took the mouse, such as the chat.
        if IsNuiFocused() then
            lostAt = nil
        else
            lostAt = lostAt or time
            if time - lostAt > 0.5 then
                close()
            end
        end
    elseif not IsNuiFocused() and not input.overlay_busy() then
        if setup.key and time - askedAt > 1 and input.pressed(setup.key) then
            ask()
        elseif setup.lock and input.pressed(setup.lock) then
            net.emit(E .. "lock")
        end
    end
    if time - lookedAt >= 1 then
        lookedAt = time
        for object in table.clone(owned) do
            if entity_data.get(object, "onyx_owned") then
                look(object)
            else
                owned[object], seen[object] = nil, nil
            end
        end
        for object in mine do
            if not owned[object] then
                look(object)
            end
        end
    end
end)

-- The page was loaded again and shows nothing.
on("nui_ready", function(again)
    if again and open then
        ask()
    end
end)

on("resource_started", function()
    option("unlock", "Unlock")
    option("lock", "Lock")
    option("give", "Give a key")
    net.emit(E .. "hello")
end)

on("resource_stopping", function()
    close(true)
    if held then
        car.engine()
    end
end)
