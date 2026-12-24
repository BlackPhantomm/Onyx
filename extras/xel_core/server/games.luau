-- What the games of the players ask of the stand-in. A script of XEL sends its menus, forms
-- and bars straight to the game; the stand-in's part there hands them on to here, and they
-- are shown as the screens of Onyx. A game only ever asks for its own player.
local mirrors = Core.mirrors
local HELLO_MS = 250
local ID = 64

-- ---------------------------------------------------------------- who am I
-- A script started in a game asks who its player is. One answer, however many ask at once.
local waiting = {}
net.on("xel:client:hello", function(source)
    if waiting[source] or not mirrors[source] then
        return
    end
    waiting[source] = true
    set_timeout(HELLO_MS, function()
        waiting[source] = nil
        Core.toGame(source)
    end)
end)

-- ---------------------------------------------------------------- the screens
local function ui(name, ...)
    return call("onyx_ui", name, ...)
end

local function known(id)
    return (type(id) == "string" and #id > 0 and #id <= ID) or (type(id) == "number" and id == id)
end

-- What stands with a player: the question and the bar, each with the id its script gave it.
local open = {}

local function answer(source, slot, id, value)
    local mine = open[source]
    if not mine or mine[slot] ~= id then
        return
    end
    mine[slot] = nil
    if player(source) then
        net.emit(source, "xel_core:answer", id, value)
    end
end

local function text(value)
    return (type(value) == "string" or type(value) == "number") and value or nil
end

local shows = {}

function shows.menu(source, id, def)
    local items = {}
    for i, item in ipairs(type(def.items) == "table" and def.items or {}) do
        item = type(item) == "table" and item or {}
        items[i] = {
            label = text(item.label) or " ",
            description = text(item.description),
            right = text(item.right),
            disabled = item.disabled == true,
        }
    end
    -- Nothing to pick from: XEL says the title and that is that.
    if #items == 0 then
        ui("Notify", source, text(def.title))
        return "question", nil
    end
    return "question", ui("Menu", source, {
        title = text(def.title),
        subtitle = text(def.subtitle),
        items = items,
        at = def.at,
        back = def.back == true,
        near = type(def.near) == "table" and def.near or nil,
        reach = def.reach,
    }, function(index)
        answer(source, "question", id, index or false)
    end)
end

-- With nothing to fill in it is a yes or no, and yes is an empty list of values.
function shows.dialog(source, id, def)
    local fields = {}
    for i, field in ipairs(type(def.fields) == "table" and def.fields or {}) do
        field = type(field) == "table" and field or {}
        fields[i] = {
            name = field.name,
            label = text(field.label),
            type = field.type or "text",
            required = field.required == true,
            default = field.default,
            placeholder = text(field.placeholder),
            min = field.min,
            max = field.max,
            decimals = field.decimals == true,
            options = field.options,
        }
    end
    if #fields == 0 then
        return "question", ui("Confirm", source, { title = text(def.title), text = text(def.text) }, function(yes)
            answer(source, "question", id, yes and {} or false)
        end)
    end
    return "question", ui("Form", source, { title = text(def.title), text = text(def.text), fields = fields }, function(values)
        answer(source, "question", id, values or false)
    end)
end

function shows.progress(source, id, def)
    return "progress", ui("Progress", source, { label = text(def.label) or " ", ms = def.ms, stop = def.cancel == true }, function(done)
        answer(source, "progress", id, done == true)
    end)
end

net.on("xel_core:ask", function(source, kind, id, def)
    local show = type(kind) == "string" and shows[kind]
    if not show or not known(id) or type(def) ~= "table" or not mirrors[source] then
        return
    end
    open[source] = open[source] or {}
    local mine = open[source]
    -- The one before it is over for its script as soon as Onyx takes it away, which it
    -- says to the function that one was asked with. So the new id goes in after.
    local slot = kind == "progress" and "progress" or "question"
    local before = mine[slot]
    local _, ok = show(source, id, def)
    if ok then
        if before ~= nil and mine[slot] == before then
            answer(source, slot, before, false)
        end
        mine[slot] = id
    elseif player(source) then
        -- What Onyx can't show is over at once: the script doesn't wait for nothing.
        net.emit(source, "xel_core:answer", id, false)
    end
end)

-- The script takes its screen away itself, and wants no answer for it.
net.on("xel_core:close", function(source, id)
    local mine = open[source]
    if not mine or not known(id) then
        return
    end
    for _, slot in { "question", "progress" } do
        if mine[slot] == id then
            mine[slot] = nil
            ui("Close", source, slot)
        end
    end
end)

net.on("xel_core:notify", function(source, def)
    if type(def) == "table" and mirrors[source] then
        ui("Notify", source, text(def.text), def.type, def.ms)
    end
end)

-- The screens of Onyx started again and what was up is gone: its scripts hear a no.
on("onyx_ui:ready", function()
    for source, mine in open do
        for _, slot in { "question", "progress" } do
            if mine[slot] ~= nil then
                answer(source, slot, mine[slot], false)
            end
        end
    end
end)

on("onyx:playerLeft", function(source)
    open[source], waiting[source] = nil, nil
end)
