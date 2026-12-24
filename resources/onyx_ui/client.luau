-- The shared screens in the game: keys, mouse and the page. What a player chooses goes to
-- the server, which checks it. Created by BlckPhantom
local E = "onyx_ui:"
local PROMPT_KEY = "e"
-- How long a script's prompt and task stay without it asking again, in seconds.
local PROMPT_LEASE, TASK_LEASE = 1, 3
-- An arrow held down goes on after the first, then again every so often.
local FIRST, AGAIN = 0.45, 0.08

local menu, form, bar -- what the server asked, each { id, ... }
local prompt, task -- what a script here shows: { by, text, till, pressed } and { by, sheet, till }
local line -- the prompt on the page now
local lostFocus, checkAt = nil, 0
local heldKey, heldAt = nil, 0

local function page(message)
    local ok, sent = pcall(SendNUIMessage, message)
    return ok and sent ~= false
end

local function answer(id, value)
    net.emit(E .. "answer", id, value)
end

local function showMenu()
    page({
        type = "menu",
        title = menu.def.title,
        subtitle = menu.def.subtitle,
        items = menu.def.items,
        at = menu.at,
        back = menu.def.back == true,
    })
end

local function showForm()
    local def = form.def
    page({ type = "form", id = form.id, title = def.title, text = def.text, yes = def.yes, no = def.no, fields = def.fields or {} })
end

local function showBar()
    page({ type = "progress", label = bar.def.label, ms = math.max(1, math.floor((bar.till - now()) * 1000)), stop = bar.def.stop == true })
end

local function showTask()
    local message = { type = "task" }
    for key, value in task and task.sheet or {} do
        message[key] = value
    end
    page(message)
end

local function closeMenu()
    menu = nil
    input.capture(false)
    page({ type = "menu" })
end

local function closeForm()
    form, lostFocus = nil, nil
    SetNuiFocus(false, false)
    page({ type = "form" })
end

local function closeBar()
    bar = nil
    page({ type = "progress" })
end

local function choose(value)
    local id = menu.id
    closeMenu()
    answer(id, value)
end

-- ---------------------------------------------------------------- from the server

net.on(E .. "ask", function(kind, id, def)
    if type(id) ~= "number" or type(def) ~= "table" then
        return
    end
    if kind == "progress" then
        bar = { id = id, def = def, till = now() + (tonumber(def.ms) or 0) / 1000 }
        return showBar()
    elseif kind ~= "menu" and kind ~= "form" and kind ~= "confirm" then
        return
    end
    -- One question at a time. The server knows the older one is over.
    if menu then
        closeMenu()
    end
    if form then
        closeForm()
    end
    if kind == "menu" then
        def.items = type(def.items) == "table" and def.items or {}
        menu = { id = id, def = def, at = tonumber(def.at) or 1 }
        heldKey = nil
        input.capture(true)
        return showMenu()
    end
    SetNuiFocusKeepInput(false)
    if SetNuiFocus(true, true) ~= true then
        ui.notify("That can't open right now. Close other windows first.", 5000)
        return answer(id)
    end
    form = { id = id, def = def }
    showForm()
end)

net.on(E .. "close", function(id)
    if menu and menu.id == id then
        closeMenu()
    elseif form and form.id == id then
        closeForm()
    elseif bar and bar.id == id then
        closeBar()
    end
end)

net.on(E .. "notify", function(text, kind, ms)
    if type(text) == "string" and not page({ type = "toast", text = text, kind = kind, ms = ms }) then
        ui.notify(text, 5000)
    end
end)

-- ---------------------------------------------------------------- from the page

RegisterNUICallback("act", function(data, cb)
    cb({})
    if type(data) ~= "table" or not form or data.id ~= form.id then
        return
    end
    closeForm()
    if data.no == true or type(data.value) ~= "table" then
        answer(data.id)
    else
        answer(data.id, data.value)
    end
end)

on("nui_ready", function(again)
    if not again then
        return
    end
    line = nil
    if menu then
        showMenu()
    end
    if form then
        showForm()
    end
    if bar then
        showBar()
    end
    if task then
        showTask()
    end
end)

-- ---------------------------------------------------------------- for scripts in the game

-- What a script here shows by the key E. It asks again at least every second for as long as
-- it stands; false takes it away. True once, when the key was pressed since it last asked.
-- `by` is for a resource that asks for another one. One at a time: the first keeps it.
local function askPrompt(text, by)
    by = type(by) == "string" and by or invoking() or "onyx_ui"
    if prompt and prompt.by ~= by and prompt.till > now() then
        return false
    end
    if type(text) ~= "string" or text == "" then
        prompt = nil
        return false
    end
    local pressed = prompt ~= nil and prompt.by == by and prompt.pressed == true
    prompt = { by = by, text = string.sub(text, 1, 200), till = now() + PROMPT_LEASE }
    return pressed
end

-- A small sheet at the left of the screen: { title, text, done, count }. The same rules, for
-- three seconds. True when it shows.
local function askTask(sheet, by)
    by = type(by) == "string" and by or invoking() or "onyx_ui"
    if task and task.by ~= by and task.till > now() then
        return false
    end
    local before = task
    if type(sheet) ~= "table" or type(sheet.title) ~= "string" or sheet.title == "" then
        task = nil
        if before then
            showTask()
        end
        return false
    end
    task = {
        by = by,
        till = now() + TASK_LEASE,
        sheet = {
            title = string.sub(sheet.title, 1, 80),
            text = type(sheet.text) == "string" and string.sub(sheet.text, 1, 300) or nil,
            done = tonumber(sheet.done),
            count = tonumber(sheet.count),
        },
    }
    local same = before ~= nil
    for _, key in { "title", "text", "done", "count" } do
        same = same and before.sheet[key] == task.sheet[key]
    end
    if not same then
        showTask()
    end
    return true
end

provide("Prompt", askPrompt)
provide("Task", askTask)

-- ---------------------------------------------------------------- every frame

-- The first press, and again while it is held.
local function moves(key)
    if input.pressed(key) or input.pad_pressed(key) then
        heldKey, heldAt = key, now() + FIRST
        return true
    end
    if heldKey == key and input.down(key) and now() >= heldAt then
        heldAt = now() + AGAIN
        return true
    end
    return false
end

local function menuKeys()
    local many = #menu.def.items
    local by = moves("down") and 1 or moves("up") and -1 or 0
    if by ~= 0 and many > 1 then
        menu.at = (menu.at - 1 + by) % many + 1
        page({ type = "at", at = menu.at })
    elseif input.pressed("enter") or input.pad_pressed("a") then
        local item = menu.def.items[menu.at]
        if item and not item.disabled then
            choose(menu.at)
        end
    elseif menu.def.back and input.pressed("backspace") then
        choose("back")
    elseif input.pressed("escape") or input.pad_pressed("b") then
        choose(nil)
    end
end

local function near(at, reach)
    local mine = me()
    local spot = mine and player(mine.id)
    spot = spot and spot.pos
    if not spot then
        return true
    end
    local x, y, z = spot.x - at.x, spot.y - at.y, spot.z - at.z
    return x * x + y * y + z * z <= reach * reach
end

on("tick", function()
    if menu then
        menuKeys()
    end
    if menu and menu.def.near and now() >= checkAt then
        checkAt = now() + 0.25
        if not near(menu.def.near, tonumber(menu.def.reach) or 4) then
            choose(nil)
        end
    end
    -- Something else took the mouse, such as the chat.
    if form then
        if IsNuiFocused() then
            lostFocus = nil
        elseif not lostFocus then
            lostFocus = now()
        elseif now() - lostFocus > 0.5 then
            local id = form.id
            closeForm()
            answer(id)
        end
    end
    local free = not menu and not form and not input.overlay_busy() and not IsNuiFocused()
    if bar then
        if now() >= bar.till then
            closeBar()
        elseif bar.def.stop and free and input.pressed("x") then
            local id = bar.id
            closeBar()
            answer(id, false)
        end
    end
    if prompt and now() >= prompt.till then
        prompt = nil
    end
    if task and now() >= task.till then
        task = nil
        showTask()
    end
    local text = free and prompt and prompt.text or nil
    if text ~= line then
        line = text
        page({ type = "prompt", key = string.upper(PROMPT_KEY), line = text })
    end
    if text and not bar and input.pressed(PROMPT_KEY) then
        prompt.pressed = true
    end
end)

on("resource_stopping", function()
    if menu then
        input.capture(false)
    end
    if form then
        SetNuiFocus(false, false)
    end
    menu, form, bar, prompt, task = nil, nil, nil, nil, nil
    page({ type = "clear" })
end)
