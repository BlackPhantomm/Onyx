-- The game half: holds the player still and shows the page until the server says
-- who they are. It decides nothing. Created by BlckPhantom
local E = "onyx_characters:"
local shown = nil      -- what the page shows, nil when nobody has to choose
local works = false    -- the page can be shown
local triedAt = -10
local told = false

local function page(message)
    local ok, sent = pcall(SendNUIMessage, message)
    return ok and sent ~= false
end

local function take()
    triedAt = now()
    -- Not from the chat, the console or a menu that is open.
    if not IsNuiFocused() and not input.overlay_busy() then
        SetNuiFocusKeepInput(false)
        SetNuiFocus(true, true)
    end
end

local function show()
    works = page({ type = "open", data = shown })
    if works then
        take()
    elseif not told then
        told = true
        ui.notify("The character screen can't be shown on this PC. Type /characters", 15000)
    end
end

local function close()
    if shown then
        shown = nil
        page({ type = "close" })
        SetNuiFocus(false, false)
        ped.set({ frozen = false, invincible = false })
    end
end

net.on(E .. "open", function(data)
    if type(data) == "table" and type(data.list) == "table" then
        if not shown then
            ped.set({ frozen = true, invincible = true })
        end
        shown = data
        show()
    end
end)
net.on(E .. "close", close)
net.on(E .. "refused", function(text)
    if shown and type(text) == "string" and not page({ type = "refused", text = text }) then
        ui.notify(text, 6000)
    end
end)
net.on(E .. "made", function(id)
    if shown then
        page({ type = "made", id = id })
    end
end)

RegisterNUICallback("act", function(data, cb)
    cb({})
    if shown and type(data) == "table" and type(data.name) == "string" then
        net.emit(E .. "act", data.name, data.data)
    end
end)

on("tick", function()
    -- Something else had the mouse, such as the chat: take it back after.
    if shown and works and now() - triedAt > 0.5 then
        take()
    end
end)
-- The page was loaded again and shows nothing.
on("nui_ready", function(again)
    if again and shown then
        show()
    end
end)
on("resource_started", function()
    net.emit(E .. "hello")
end)
on("resource_stopping", close)
