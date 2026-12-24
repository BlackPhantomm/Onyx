-- The shared screens in the game: keys, mouse and the page. What a player chooses goes to
-- the server, which checks it. Created by BlckPhantom
local E = "onyx_ui:"
local PROMPT_KEY = "e"
-- How long a script's prompt and task stay without it asking again, in seconds.
local PROMPT_LEASE, TASK_LEASE = 1, 3
-- An arrow held down goes on after the first, then again every so often.
local FIRST, AGAIN = 0.45, 0.08

-- The job menu: its lines' keys, the first row of the keyboard for the job's and four of
-- the last for everyone's. When they don't all fit, the last key of an arc is More.
local JOB_KEYS, ALL_KEYS = "1234567890qw", "zxcv"
local WHEEL_EVERY = 1

local menu, form, bar -- what the server asked, each { id, ... }
local wheel -- the job menu: { id, data, job, all, jobAt, allAt, lit, person, caps }
local wheelKey, wheelAt = "", -WHEEL_EVERY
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

-- ---------------------------------------------------------------- the job menu

-- The lines of one arc that fit now, each with the key it is on.
local function arc(list, keys, at, caps)
    local most, shown = #keys, {}
    local first, per = 0, #list
    if #list > most then
        per = most - 1
        first = (at % math.ceil(#list / per)) * per
    end
    for i = first + 1, math.min(first + per, #list) do
        local a = list[i]
        local cap = string.sub(keys, i - first, i - first)
        caps[cap] = a
        table.insert(shown, {
            id = a.key, key = string.upper(cap), label = a.label, description = a.description,
            icon = a.icon, target = a.target, reach = a.reach, no = a.no,
        })
    end
    if #list > most then
        local cap = string.sub(keys, most, most)
        caps[cap] = { more = keys }
        table.insert(shown, { id = "more:" .. keys, key = string.upper(cap), label = "More", icon = "more", more = true })
    end
    return shown
end

local function lit()
    for _, a in wheel.caps do
        if a.key == wheel.lit then
            return a
        end
    end
    return nil
end

-- Those the lit line can be done to, the nearest first.
local function inReach()
    local a, list = lit(), {}
    if a and a.target then
        for _, one in wheel.data.people do
            if type(one) == "table" and (tonumber(one.far) or math.huge) <= (tonumber(a.reach) or 0) then
                table.insert(list, one)
            end
        end
    end
    return list
end

local function lay()
    wheel.caps = {}
    return arc(wheel.job, JOB_KEYS, wheel.jobAt, wheel.caps), arc(wheel.all, ALL_KEYS, wheel.allAt, wheel.caps)
end

local function showWheel()
    local d = wheel.data
    local job, all = lay()
    local people = {}
    for i, one in inReach() do
        people[i] = { name = one.name, far = string.format("%.1f m", one.far) }
    end
    wheel.person = math.clamp(wheel.person, 1, math.max(#people, 1))
    page({
        type = "wheel", tab = d.tab, grade = d.grade, duty = d.duty, tone = d.tone, how = d.how,
        people = people, person = wheel.person - 1, job = job, all = all, lit = lit() and wheel.lit or nil,
    })
end

local function closeWheel()
    wheel = nil
    input.capture(false)
    page({ type = "wheel" })
end

-- What can be done comes first, so that Enter does something from the start.
local function firstLine(...)
    local blocked
    for _, list in { ... } do
        for _, a in list do
            if not a.no then
                return a.key
            end
            blocked = blocked or a.key
        end
    end
    return blocked
end

net.on(E .. "wheel", function(data)
    if type(data) ~= "table" or type(data.id) ~= "number" or type(data.actions) ~= "table" or menu or form then
        return
    end
    local job, all = {}, {}
    for _, a in data.actions do
        if type(a) == "table" and type(a.key) == "string" and type(a.label) == "string" then
            table.insert(a.job and job or all, a)
        end
    end
    if #job + #all == 0 then
        return
    end
    data.people = type(data.people) == "table" and data.people or {}
    wheel = { id = data.id, data = data, job = job, all = all, jobAt = 0, allAt = 0, person = 1, caps = {} }
    wheel.lit = firstLine(job, all)
    input.capture(true)
    showWheel()
end)

local function wheelKeys()
    if input.pressed("escape") or input.pad_pressed("b") or wheelKey ~= "" and input.pressed(wheelKey) then
        return closeWheel()
    elseif input.pressed("enter") or input.pad_pressed("a") then
        local a = lit()
        local who = inReach()[wheel.person]
        -- The page says why not. The server looks again at all of it.
        if a and not a.no and (who or not a.target) then
            net.emit(E .. "pick", wheel.id, a.key, who and who.source or nil)
            closeWheel()
        end
        return
    elseif input.pressed("tab") then
        local many = #inReach()
        if many > 1 then
            wheel.person = wheel.person % many + 1
            showWheel()
        end
        return
    end
    for cap, a in wheel.caps do
        if input.pressed(cap) then
            if a.more == JOB_KEYS then
                wheel.jobAt += 1
            elseif a.more then
                wheel.allAt += 1
            else
                wheel.lit, wheel.person = a.key, 1
                return showWheel()
            end
            -- The next lines of that arc: the first of them is lit.
            local first = string.sub(a.more, 1, 1)
            lay()
            wheel.lit, wheel.person = wheel.caps[first] and wheel.caps[first].key, 1
            return showWheel()
        end
    end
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
    if wheel then
        closeWheel()
    end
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
    if wheel then
        showWheel()
    end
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

-- ---------------------------------------------------------------- places

-- How often the game looks where the player is, and how far away things show, in metres.
local LOOK_EVERY = 0.25
local SIGN_FAR, RING_FAR = 60, 60
-- People come within the first and go past the second, so nobody flickers at the edge.
local PEOPLE_IN, PEOPLE_OUT = 110, 140
-- Nobody is made on top of the player.
local STEP_ASIDE = 1.5
local USE_EVERY, AIM_EVERY = 0.75, 0.6
local SIGNS, RINGS, PEOPLE, MARKS = 16, 8, 16, 100
local POSES = { hands_up = true, cower = true, stand = true }

local places = {} -- what the server listed, by id
local signs, rings = {}, {} -- up now: id -> the place it was put up for
local standing, crowd, doing = {}, "", {} -- the people up now: index -> place id; who they are; what each does
local spot -- the place whose key shows
local lookAt, usedAt, aimedAt = 0, -1, -1
local marksDue, marksAt = false, nil

local function where()
    local mine = me()
    local found = mine and player(mine.id)
    return found and found.pos or nil
end

local function metres(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

-- The nearest of a list of { place, far }, nearest first.
local function nearest(list, most)
    table.sort(list, function(a, b)
        return a.far < b.far
    end)
    local found = {}
    for i = 1, math.min(#list, most) do
        found[i] = list[i].place
    end
    return found
end

-- Takes down what is no longer wanted and puts up what is new or listed anew.
local function keep(up, wanted, set, clear, make)
    local now = {}
    for _, place in wanted do
        now[place.id] = place
    end
    for id in table.clone(up) do
        if not now[id] then
            up[id] = nil
            clear(id)
        end
    end
    for id, place in now do
        if up[id] ~= place then
            up[id] = place
            set(id, make(place))
        end
    end
end

local function sign(place)
    return {
        x = place.x, y = place.y, z = place.z, height = 2.4, range = 40, size = 1.2,
        text = string.sub(place.label, 1, 64), colour = { 46, 230, 200 },
    }
end

local function ring(place)
    return {
        x = place.x, y = place.y, z = place.z, kind = "cylinder", colour = "green",
        scale = math.clamp(place.radius or 2, 1, 5),
    }
end

local function mark(here)
    local list = {}
    for _, place in places do
        if place.blip then
            table.insert(list, { place = place, far = metres(here, place) })
        end
    end
    local marks = {}
    for i, place in nearest(list, MARKS) do
        marks[i] = { x = place.x, y = place.y, z = place.z, kind = "place", label = string.sub(place.label, 1, 32), colour = "teal" }
    end
    map.marks(marks)
    -- With more than fit, which ones show depends on where the player is.
    marksDue, marksAt = false, #list > MARKS and here or nil
end

-- The people at the places near here. They are made anew only when they are others, or
-- stand elsewhere: making them again would have them blink.
local function people(here)
    local up = {}
    for _, id in standing do
        up[id] = true
    end
    local list = {}
    for id, place in places do
        local far = place.ped and metres(here, place)
        if far and far <= (up[id] and PEOPLE_OUT or PEOPLE_IN) and (up[id] or far > STEP_ASIDE) then
            table.insert(list, { place = place, far = far })
        end
    end
    local ids, who = {}, {}
    for i, place in nearest(list, PEOPLE) do
        ids[i] = place.id
    end
    table.sort(ids)
    for i, id in ids do
        local place = places[id]
        who[i] = string.format("%d %s %.2f %.2f %.2f %.0f", id, place.ped, place.x, place.y, place.z, place.heading or 0)
    end
    who = table.concat(who, ",")
    if who ~= crowd then
        crowd, standing, doing = who, ids, {}
        if #ids == 0 then
            return peds.clear()
        end
        local made = {}
        for i, id in ids do
            local place = places[id]
            made[i] = { x = place.x, y = place.y, z = place.z, heading = place.heading or 0, model = place.ped }
        end
        peds.place(made)
    end
    for i, id in ids do
        local pose = places[id].pose or "stand"
        if (doing[i] or "stand") ~= pose then
            doing[i] = pose
            peds.act(i, pose)
        end
    end
end

local function look()
    local here = where()
    if not here then
        return
    end
    if marksDue or (marksAt and metres(here, marksAt) > 100) then
        mark(here)
    end
    local signsNear, ringsNear, at, atFar = {}, {}, nil, nil
    for _, place in places do
        if not place.quiet then
            local far = metres(here, place)
            if far <= SIGN_FAR and place.label ~= "" then
                table.insert(signsNear, { place = place, far = far })
            end
            if far <= RING_FAR and not place.ped then
                table.insert(ringsNear, { place = place, far = far })
            end
            if far <= (place.radius or 2) and (not atFar or far < atFar) then
                at, atFar = place, far
            end
        end
    end
    spot = at
    keep(signs, nearest(signsNear, SIGNS), label.set, label.clear, sign)
    keep(rings, nearest(ringsNear, RINGS), marker.set, marker.clear, ring)
    people(here)
end

net.on(E .. "places", function(part, first)
    if type(part) ~= "table" then
        return
    end
    if first then
        places = {}
    end
    for _, place in part do
        if type(place) == "table" and type(place.id) == "number" and type(place.label) == "string"
            and type(place.x) == "number" and type(place.y) == "number" and type(place.z) == "number" then
            place.radius = tonumber(place.radius)
            place.heading = tonumber(place.heading)
            place.prompt = type(place.prompt) == "string" and string.sub(place.prompt, 1, 200) or place.label
            place.ped = type(place.ped) == "string" and #place.ped == 16 and place.ped or nil
            place.pose = POSES[place.pose] and place.pose or nil
            places[place.id] = place
        end
    end
    spot, lookAt, marksDue = nil, 0, true
end)

net.on(E .. "pose", function(id, pose)
    local place = places[id]
    if not place or not POSES[pose] then
        return
    end
    place.pose = pose
    for i, there in standing do
        if there == id then
            doing[i] = pose
            peds.act(i, pose)
        end
    end
end)

net.on(E .. "go", function(x, y, z)
    if type(x) == "number" and type(y) == "number" and type(z) == "number" then
        teleport.to(x, y, z)
    end
end)

on("resource_started", function()
    local key = type(Config) == "table" and Config.actions_key or ""
    wheelKey = type(key) == "string" and string.lower(key) or ""
    if wheelKey ~= "" and not input.has_key(wheelKey) then
        print(`onyx_ui/config.luau: there is no key "{key}"`)
        wheelKey = ""
    end
    net.emit(E .. "hello")
end)

on("tick", function()
    if now() >= lookAt then
        lookAt = now() + LOOK_EVERY
        look()
    end
    if #standing > 0 and now() >= aimedAt + AIM_EVERY then
        local place = places[standing[peds.aimed() or 0]]
        if place and place.aim then
            aimedAt = now()
            net.emit(E .. "aim", place.id)
        end
    end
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
    local free = not menu and not form and not wheel and not input.overlay_busy() and not IsNuiFocused()
    if wheel then
        wheelKeys()
    elseif wheelKey ~= "" and free and not bar and now() - wheelAt > WHEEL_EVERY and input.pressed(wheelKey) then
        wheelAt = now()
        net.emit(E .. "wheel")
    end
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
    -- What a script asks for comes before the place you stand at.
    local at = free and not prompt and spot or nil
    local text = free and (prompt and prompt.text or at and at.prompt) or nil
    local title = at and at.label or nil
    local words = text and (title or "") .. "\n" .. text or nil
    if words ~= line then
        line = words
        page({ type = "prompt", key = string.upper(PROMPT_KEY), title = title, line = text })
    end
    if text and not bar and input.pressed(PROMPT_KEY) then
        if prompt then
            prompt.pressed = true
        elseif now() >= usedAt + USE_EVERY then
            usedAt = now()
            net.emit(E .. "use", at.id)
        end
    end
end)

on("resource_stopping", function()
    if menu or wheel then
        input.capture(false)
    end
    wheel = nil
    if form then
        SetNuiFocus(false, false)
    end
    menu, form, bar, prompt, task = nil, nil, nil, nil, nil
    places = {}
    keep(signs, {}, label.set, label.clear, sign)
    keep(rings, {}, marker.set, marker.clear, ring)
    map.marks(nil)
    peds.clear()
    standing, crowd, doing, spot = {}, "", {}, nil
    page({ type = "clear" })
end)
