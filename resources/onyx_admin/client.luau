-- The game half: shows the menu, passes the clicks on, and does what the server asks
-- of this player's game. It decides nothing. Created by BlckPhantom
local key = "f10"
local open = false
local askedAt, refreshedAt, lostAt = -10, 0, nil

local function page(message)
    local ok, sent = pcall(SendNUIMessage, message)
    return ok and sent ~= false
end

local function close()
    if open then
        open = false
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

on("tick", function()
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
    end
end)
on("resource_stopping", close)
