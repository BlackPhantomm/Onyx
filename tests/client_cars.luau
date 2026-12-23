-- The cars' client.luau with a stand-in for the game. Run by tests/client.test.mjs,
-- which puts client.luau where the line below says.
local sent, shown, heard, hooks, pages, told, actions = {}, {}, {}, {}, {}, {}, {}
local clock, focus, mouse, pageWorks, overlay, down = 0, false, true, true, false, nil
local health, plates, facts, engine, point = {}, {}, {}, nil, nil
net = { on = function(n, f) heard[n] = f end, emit = function(...) table.insert(sent, { ... }) end }
on = function(n, f) hooks[n] = f end
now = function() return clock end
input = { overlay_busy = function() return overlay end, has_key = function(k) return #k <= 3 end,
    pressed = function(k) assert(k == string.lower(k)) return k == down end }
ui = { notify = function(t) table.insert(told, t) end }
local marks, up, here, speed, left = {}, {}, nil, nil, 0
map = { waypoint = function(x, y, z) point = { x, y, z } end, marks = function(l) marks = l end }
local function shelf(most, check)
    return { set = function(id, o) check(o) up[id] = o local n = 0 for k in up do if string.sub(k, 1, 4) == string.sub(id, 1, 4) then n += 1 end end assert(n <= most) end,
        clear = function(id) assert(up[id], "took down what isn't there") up[id] = nil end }
end
label = shelf(32, function(o) assert(#o.text >= 1 and #o.text <= 64 and o.range <= 50 and o.size <= 1.5 and #o.colour == 3) end)
marker = shelf(16, function(o) assert(o.kind == "cylinder" and o.colour == "green" and o.scale <= 10) end)
me = function() return { id = 7, name = "Dana" } end
player = function(id) assert(id == 7) return { pos = here } end
seat = { leave = function() left += 1 end }
target = { add = function(o) assert(o.kind == "car" and not o.car) table.insert(actions, o) return #actions end }
entity_data = { get = function(o, k) return facts[o] and facts[o][k] end }
car = {
    health = function(o) return health[o] and { body = health[o], parts = 0 } end,
    plate = function(o) return plates[o] end,
    fuel = function(o) return health[o] and 0.5 end,
    engine = function(k) engine = k return true end,
    speed = function() return speed end,
}
SendNUIMessage = function(m) if not pageWorks then return false, "no page" end table.insert(shown, m) return true end
SetNuiFocus = function(k) if k and not mouse then return false, "busy" end focus = k return true end
SetNuiFocusKeepInput = function() return true end
IsNuiFocused = function() return focus end
RegisterNUICallback = function(n, f) pages[n] = f end

--CLIENT--

local E = "onyx_cars:"
local function cb() end
local function last() return shown[#shown] end
local function tick(t, key) clock, down = t, key hooks.tick() down = nil end
local function count(name) local n = 0 for _, m in sent do if m[1] == E .. name then n += 1 end end return n end

hooks.resource_started()
assert(sent[1][1] == E .. "hello" and #actions == 3)
tick(1, "f6") assert(#sent == 1, "a key before the server named one")
heard[E .. "setup"]({ key = "F6", lock = "U", park = "E", command = "mycars", distance = 10 })

-- The page: asked for with the key, shown when the server answers.
tick(2, "f6") assert(count("open") == 1) tick(2.5, "f6") assert(count("open") == 1, "asked twice at once")
health[5] = 0.86
local function data() return { cars = { { id = 1, object = 5, mine = true, fuel = 0.1 }, { id = 2, object = 6, mine = false, fuel = 0.2 }, { id = 3, mine = true } } } end
heard[E .. "open"]("x") heard[E .. "open"]({}) assert(#shown == 0 and not focus)
heard[E .. "open"](data())
assert(focus and last().type == "open" and last().key == "f6" and last().give == nil)
assert(last().data.cars[1].body == 0.86 and last().data.cars[1].fuel == 0.5)
assert(last().data.cars[2].body == nil and last().data.cars[2].fuel == 0.2, "what the server knew")
heard[E .. "data"](data()) assert(last().type == "data")
heard[E .. "near"](1, { { id = 2, name = "Bob", metres = 2 } }) assert(last().type == "near" and #last().list == 1)
pages.act({ name = "tow", data = { id = 1 } }, cb)
assert(sent[#sent][1] == E .. "act" and sent[#sent][2] == "tow" and sent[#sent][3].id == 1)
local n = #sent pages.act({ name = 5 }, cb) pages.act("x", cb) assert(#sent == n)
heard[E .. "map"](1, 2, 3) assert(point[3] == 3) heard[E .. "map"]("a") assert(point[1] == 1)
tick(4, "u") assert(count("lock") == 0, "locks while the page has the mouse")
n = #sent hooks.nui_ready(false) assert(#sent == n) hooks.nui_ready(true) assert(count("open") == 2)
pages.act({ name = "close" }, cb) assert(not focus and last().type == "close" and sent[#sent][2] == "close")
n = #sent pages.act({ name = "tow", data = { id = 1 } }, cb) assert(#sent == n, "a click after closing")
heard[E .. "open"](data()) heard[E .. "close"]() assert(not focus and #sent == n)

-- The chat took the mouse: the page goes, and the server hears it.
heard[E .. "open"](data()) focus = false tick(5) tick(5.3) assert(count("act") == 2) tick(5.8) assert(count("act") == 3 and last().type == "close")
overlay = true tick(8, "f6") tick(8, "u") assert(count("open") == 2 and count("lock") == 0, "keys while typing") overlay = false
tick(9, "u") assert(count("lock") == 1 and sent[#sent][2] == nil)

-- Another window has the mouse, or this PC shows no pages.
mouse = false heard[E .. "open"](data()) assert(not focus and #told == 1) mouse = true
pageWorks = false heard[E .. "open"](data()) assert(not focus and sent[#sent][1] == E .. "chat")
heard[E .. "say"]("ok", "Mule locked.") assert(told[2] == "Mule locked.") pageWorks = true
heard[E .. "say"]("ok", "Mule locked.") assert(#told == 2 and last().type == "say" and last().tone == "ok")

-- Left Alt: only on cars they have a key for, one of Lock and Unlock.
local function shows(o) local list = {} for id, a in actions do if hooks.target_check(id, { car = o }) ~= false then table.insert(list, a.label) end end return table.concat(list, ", ") end
heard[E .. "mine"]({ { 5, true }, { 6, false }, "x" })
facts[5] = { locked = true }
assert(shows(5) == "Unlock, Give a key", shows(5)) assert(shows(6) == "Lock", shows(6))
assert(shows(7) == "" and shows(nil) == "", "a car without a key")
assert(hooks.target_check(99, { car = 5 }) == nil, "another script's action")
hooks.target_selected(1, { car = 5 }) assert(sent[#sent][1] == E .. "lock" and sent[#sent][2] == 5)
hooks.target_selected(3, { car = 5 }) assert(sent[#sent][1] == E .. "open")
heard[E .. "open"](data()) assert(last().give == 1) heard[E .. "open"](data()) assert(last().give == nil, "asked twice")
heard[E .. "close"]()

-- The engine: held off without a key, let go of once.
heard[E .. "engine"](true) tick(20) assert(engine == nil)
heard[E .. "engine"](false) tick(21) assert(engine == false)
heard[E .. "engine"](true) assert(engine == nil) tick(22) assert(engine == nil)

-- Wrecks: whole before, no health now, still there.
health[5], plates[5] = 1, "ONX 1"
tick(31) health[5] = nil tick(32) assert(count("wrecked") == 0, "too soon") tick(33)
assert(count("wrecked") == 1 and sent[#sent][2] == 5) tick(34) tick(35) assert(count("wrecked") == 1) tick(44) assert(count("wrecked") == 2)
plates[5] = nil tick(45) tick(60) assert(count("wrecked") == 2)
-- Never seen whole, or gone out of sight: no wreck.
plates[6] = "ONX 2" tick(61) tick(62) tick(63) assert(count("wrecked") == 2)
-- Somebody else's car counts too, and is forgotten when it goes.
facts[8], health[8], plates[8] = { onyx_owned = true }, 1, "ONX 3"
hooks.entity_data(8, "onyx_owned", true) tick(64) health[8] = nil tick(65) tick(66) assert(count("wrecked") == 3 and sent[#sent][2] == 8)
facts[8] = nil tick(90) tick(91) tick(92) assert(count("wrecked") == 3)

-- Garages: a mark each, and signs and rings only for what is near.
local function spot(x) return { x = x, y = 0, z = 0, heading = 0, zone = 0 } end
heard[E .. "garages"]("x") assert(#marks == 0)
heard[E .. "garages"]({ { id = 1, kind = "garage", name = "Harbor Garage", x = 0, y = 0, z = 0, spots = { spot(10), spot(14) } },
    { id = 2, kind = "impound", name = "Impound lot", x = 30, y = 0, z = 0, spots = { spot(36) } },
    { id = 3, kind = "garage", name = "North Garage", x = 900, y = 0, z = 0, spots = { spot(905) } }, "x" })
assert(#marks == 3 and marks[1].label == "Harbor Garage" and marks[1].colour == "teal" and marks[2].colour == "pink")
tick(100) assert(next(up) == nil, "it isn't known where they are")
here = { x = 0, y = 0, z = 0 } tick(101)
assert(up.sign1.text == "HARBOR GARAGE" and up.sign2.text == "IMPOUND" and not up.sign3 and up["spot1.1"] and up["spot1.2"] and not up["spot2.1"])

-- E: only at the wheel of a car they have a key for, slow, on a garage spot.
local function asks() return last().type == "prompt" and last().text or nil end
local function acts() return count("act") end
heard[E .. "mine"]({ { 5, true } }) here = spot(10) speed = 0 tick(102) n = acts() tick(102.1, "e") assert(asks() == nil and acts() == n)
heard[E .. "drives"](5, "Mule") tick(103) assert(asks() == "Put the Mule away" and last().key == "E")
local many = #shown tick(104) assert(#shown == many, "said again")
tick(104.1, "e") assert(acts() == n + 1 and sent[#sent][2] == "park")
speed = 20 tick(105) assert(last().type == "prompt" and asks() == nil) tick(105.1, "e") assert(acts() == n + 1) speed = 0
tick(106) assert(asks()) here = spot(25) tick(107) assert(asks() == nil) here = spot(36) tick(108) assert(asks() == nil, "not in the impound lot")
here = spot(12) tick(109) assert(asks()) heard[E .. "mine"]({}) tick(110) assert(asks() == nil, "no key") heard[E .. "mine"]({ { 5, true } })
tick(111) assert(asks()) heard[E .. "open"](data()) tick(112) assert(last().type == "prompt" and asks() == nil, "behind the page") heard[E .. "close"]()
tick(113) assert(asks()) heard[E .. "leave"]() assert(left == 1) tick(114) assert(asks() == nil)
-- No pages on this PC: in words, once.
pageWorks = false n = #told heard[E .. "drives"](5, "Mule") tick(115) tick(116) assert(#told == n + 1 and told[#told] == "E: Put the Mule away") pageWorks = true
heard[E .. "drives"]() tick(117)
here = spot(500) tick(118) assert(next(up) == nil) here = spot(0) tick(119) assert(next(up))

heard[E .. "engine"](false) tick(120) heard[E .. "open"](data())
hooks.resource_stopping() assert(engine == nil and not focus and #marks == 0 and next(up) == nil)
