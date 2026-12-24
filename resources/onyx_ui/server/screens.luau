-- The screens every script can use: a menu, a form, yes or no, a progress and a notice.
-- A game only shows them. What it answers is checked here before a script hears it.
-- Created by BlckPhantom
Screens = {}

local E = "onyx_ui:"
local KINDS = { info = true, success = true, warning = true, error = true }
local MOST = { items = 200, fields = 20, options = 200, reach = 50, ms = 3600000, notice = 300 }

-- One question (a menu, a form, yes or no) and one progress for each player.
local asked, busy = {}, {}
local last = 0

local function number(value)
    return type(value) == "number" and value == value and math.abs(value) < 1e15
end

-- Words for a screen: at most so many letters. nil for what isn't words.
local function words(value, most)
    if number(value) then
        value = tostring(value)
    end
    if type(value) ~= "string" or value == "" or not utf8.len(value) then
        return nil
    end
    if utf8.len(value) > most then
        value = string.sub(value, 1, utf8.offset(value, most + 1) - 1)
    end
    return value
end
Screens.words, Screens.number = words, number

local function within(value, from, to, default)
    return number(value) and math.clamp(value, from, to) or default
end

-- Tells the script. One that has stopped since makes no noise.
local function tell(question, ...)
    local ok, why = pcall(question.fn, ...)
    if not ok and not string.find(tostring(why), "is not running", 1, true) then
        print(`[onyx_ui] {question.by}: {why}`)
    end
end

-- Takes a question away, with "no" as its answer.
local function drop(list, source)
    local question = list[source]
    if question then
        list[source] = nil
        if question.timer then
            clear_timer(question.timer)
        end
        if player(source) then
            net.emit(source, E .. "close", question.id)
        end
        tell(question, question.no)
    end
end

local function put(list, source, kind, def, question, fn)
    if type(fn) ~= "function" then
        return nil, "bad_value"
    end
    if type(source) ~= "number" or not player(source) then
        return nil, "no_such_player"
    end
    last += 1
    question.id, question.kind, question.fn, question.by = last, kind, fn, invoking() or "onyx_ui"
    -- The new one is there before the older one hears that it is over, so that a script
    -- that asks again from there doesn't close what came after it.
    local older = list[source]
    list[source] = question
    net.emit(source, E .. "ask", kind, question.id, def)
    if older then
        if older.timer then
            clear_timer(older.timer)
        end
        net.emit(source, E .. "close", older.id)
        tell(older, older.no)
    end
    return true
end

-- { title, subtitle, items = { { label, description, right, disabled, tone, value } }, at,
--   back, near = { x, y, z }, reach }. fn(row, value), fn("back") or fn(nil).
function Screens.menu(source, def, fn)
    local title = type(def) == "table" and words(def.title, 60)
    if not title or type(def.items) ~= "table" or #def.items > MOST.items then
        return nil, "bad_value"
    end
    local items, rows = {}, {}
    for i, item in ipairs(def.items) do
        local label = type(item) == "table" and words(item.label, 80)
        if not label then
            return nil, "bad_value"
        end
        items[i] = {
            label = label,
            description = words(item.description, 200),
            right = words(item.right, 30),
            disabled = item.disabled == true or nil,
            tone = (item.tone == "amber" or item.tone == "rose") and item.tone or nil,
        }
        rows[i] = { value = item.value, off = item.disabled == true }
    end
    local near, reach = def.near, nil
    if near ~= nil then
        if type(near) ~= "table" or not (number(near.x) and number(near.y) and number(near.z)) then
            return nil, "bad_value"
        end
        near, reach = { x = near.x, y = near.y, z = near.z }, within(def.reach, 1, MOST.reach, 4)
    end
    return put(asked, source, "menu", {
        title = title,
        subtitle = words(def.subtitle, 200),
        items = items,
        at = math.floor(within(def.at, 1, math.max(#items, 1), 1)),
        back = def.back == true,
        near = near,
        reach = reach,
    }, { rows = rows, back = def.back == true, near = near, reach = reach }, fn)
end

local function options(list)
    if type(list) ~= "table" or #list == 0 or #list > MOST.options then
        return nil
    end
    local out = {}
    for i, option in ipairs(list) do
        local value, label = option, option
        if type(option) == "table" then
            value, label = option.value, option.label or option.value
        end
        if type(value) ~= "string" and not number(value) then
            return nil
        end
        out[i] = { value = value, label = words(label, 80) or tostring(value) }
    end
    return out
end

local TYPES = { text = true, number = true, select = true, check = true }

-- { title, text, yes, no, fields = { { name, label, type = "text", "number", "select" or
--   "check", required, default, placeholder, min, max, decimals, options } } }.
-- fn(values), with the values by name, or fn(nil).
function Screens.form(source, def, fn)
    if type(def) ~= "table" or not words(def.title, 60) or type(def.fields) ~= "table"
        or #def.fields == 0 or #def.fields > MOST.fields
    then
        return nil, "bad_value"
    end
    local fields, known = {}, {}
    for i, field in ipairs(def.fields) do
        local name = type(field) == "table" and field.name
        local kind = type(field) == "table" and (field.type or "text")
        if type(name) ~= "string" or #name == 0 or #name > 48 or known[name] or not TYPES[kind] then
            return nil, "bad_value"
        end
        known[name] = true
        local one = {
            name = name,
            label = words(field.label, 60) or name,
            type = kind,
            required = field.required == true or nil,
            placeholder = words(field.placeholder, 80),
        }
        if kind == "select" then
            one.options = options(field.options)
            if not one.options then
                return nil, "bad_value"
            end
        elseif kind == "number" then
            one.min = number(field.min) and field.min or nil
            one.max = number(field.max) and field.max or nil
            one.decimals = field.decimals == true or nil
        elseif kind == "text" then
            one.max = math.floor(within(field.max, 1, 500, 200))
        end
        if type(field.default) == "boolean" or number(field.default) then
            one.default = field.default
        else
            one.default = words(field.default, 500)
        end
        fields[i] = one
    end
    return put(asked, source, "form", {
        title = words(def.title, 60),
        text = words(def.text, 400),
        yes = words(def.yes, 24),
        no = words(def.no, 24),
        fields = fields,
    }, { fields = fields }, fn)
end

-- { title, text, yes, no }. fn(true) or fn(false).
function Screens.confirm(source, def, fn)
    if type(def) ~= "table" or not (words(def.title, 60) or words(def.text, 400)) then
        return nil, "bad_value"
    end
    return put(asked, source, "confirm", {
        title = words(def.title, 60) or "Sure?",
        text = words(def.text, 400),
        yes = words(def.yes, 24),
        no = words(def.no, 24),
    }, { no = false }, fn)
end

-- { label, ms, stop }: with `stop` the player can break it off. The time is kept here, so
-- a changed game can't be done sooner. fn(true) or fn(false).
function Screens.progress(source, def, fn)
    if type(def) ~= "table" or not words(def.label, 80) or not number(def.ms)
        or def.ms < 1 or def.ms > MOST.ms
    then
        return nil, "bad_value"
    end
    local question = { no = false, stop = def.stop == true }
    local ok, why = put(busy, source, "progress", {
        label = words(def.label, 80),
        ms = math.floor(def.ms),
        stop = def.stop == true,
    }, question, fn)
    -- Who asked for the older one may have asked again while it was told.
    if ok and busy[source] == question then
        question.timer = set_timeout(math.floor(def.ms), function()
            if busy[source] == question then
                busy[source] = nil
                tell(question, true)
            end
        end)
    end
    return ok, why
end

function Screens.notify(source, text, kind, ms)
    text = words(text, MOST.notice)
    if not text then
        return nil, "bad_value"
    end
    if type(source) ~= "number" or not player(source) then
        return nil, "no_such_player"
    end
    net.emit(source, E .. "notify", text, KINDS[kind] and kind or "info", math.floor(within(ms, 1000, 15000, 5000)))
    return true
end

-- What the script itself has open with this player: all of it, or with "question" or
-- "progress" only that.
function Screens.close(source, what)
    local by = invoking()
    for _, one in { { "question", asked }, { "progress", busy } } do
        local list = one[2]
        if (what == nil or what == one[1]) and list[source] and list[source].by == by then
            drop(list, source)
        end
    end
    return true
end

-- A form's values, only the ones it asked for, or nil when one can't be right.
local function values(fields, given)
    if type(given) ~= "table" then
        return nil
    end
    local out = {}
    for _, field in fields do
        local value = given[field.name]
        if value == "" then
            value = nil
        end
        if field.type == "check" then
            if value == nil then
                value = false
            end
            if type(value) ~= "boolean" or (field.required and not value) then
                return nil
            end
        elseif value == nil then
            if field.required then
                return nil
            end
        elseif field.type == "number" then
            if not number(value) or (not field.decimals and value % 1 ~= 0)
                or value < (field.min or value) or value > (field.max or value)
            then
                return nil
            end
        elseif field.type == "select" then
            local there = false
            for _, option in field.options do
                there = there or option.value == value
            end
            if not there then
                return nil
            end
        elseif type(value) ~= "string" or not utf8.len(value) or utf8.len(value) > field.max then
            return nil
        end
        out[field.name] = value
    end
    return out
end

net.on(E .. "answer", function(source, id, value)
    local progress = busy[source]
    if progress and progress.id == id then
        if progress.stop and value == false then
            drop(busy, source)
        end
        return
    end
    local question = asked[source]
    if not question or question.id ~= id then
        return
    end
    if question.kind == "menu" and value ~= nil and value ~= false then
        if value == "back" then
            if question.back then
                asked[source] = nil
                tell(question, "back")
            end
            return
        end
        local row = type(value) == "number" and question.rows[value]
        if not row or row.off then
            return
        end
        asked[source] = nil
        if question.near then
            local p, at = player(source), question.near
            -- A step more than the game allows: it is always a moment ahead or behind.
            if not p or not p.pos or Onyx.Metres(p.pos, at) > question.reach + 1.5 then
                return tell(question, nil)
            end
        end
        return tell(question, value, row.value)
    end
    asked[source] = nil
    if question.kind == "form" then
        tell(question, values(question.fields, value))
    elseif question.kind == "confirm" then
        tell(question, value == true or type(value) == "table")
    else
        tell(question, nil)
    end
end)

local function gone(source)
    drop(asked, source)
    drop(busy, source)
end
on("onyx:playerLeft", gone)
on("player_left", function(p)
    -- Any script can send an event with this name, with nothing in it.
    if type(p) == "table" and p.id then
        gone(p.id)
    end
end)

provide("Menu", Screens.menu)
provide("Form", Screens.form)
provide("Confirm", Screens.confirm)
provide("Progress", Screens.progress)
provide("Notify", Screens.notify)
provide("Close", Screens.close)
