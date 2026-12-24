-- The HUD's client.luau with a stand-in for the game. Run by tests/client.test.mjs,
-- which puts client.luau where the line below says.
local sent, shown, heard, hooks, pages, told, commands, provided, saved, hid = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local clock, focus, mouse, overlay, down, map_open = 0, false, true, false, {}, false
local at, ride, seen, tilt, ground, onyx, dead = { x = 0, y = 0, z = 30 }, nil, nil, nil, nil, {}, false
SERVER, CLIENT = false, true
net = { on = function(n, f) heard[n] = f end, emit = function(...) table.insert(sent, { ... }) end }
on = function(n, f) hooks[n] = f end
now = function() return clock end
me = function() return { id = 7, name = "Dana" } end
player = function(id) assert(id == 7) return { pos = at } end
player_data = { get = function(id, key) assert(id == 7) return onyx[key] end }
json = { encode = function(v) local keys = {} for k in v do table.insert(keys, tostring(k)) end table.sort(keys) local out = {} for _, k in keys do table.insert(out, k .. "=" .. tostring(v[k])) end return table.concat(out, ",") end }
input = { overlay_busy = function() return overlay end, has_key = function(k) return #k <= 3 end, pressed = function(k) return down[k] == true end,
    down = function(k) return down[k] == true end, action_key = function(a) assert(a == "talk") return "N" end }
ui = { notify = function(t) table.insert(told, t) end }
store = { get = function(k) return saved[k] end, set = function(k, v) saved[k] = v end }
hud = { hide = function(part, on) if part == "stamina" then error("an older build") end hid[part] = on or nil end }
ped = { health = function() return 150 end, max_health = function() return 200 end, vehicle = function() return ride and ride.object end,
    describe = function() seen = (seen or 0) + 1 return { vehicle = ride and { class = ride.class } } end }
car = { speed = function() if ride then return ride.speed, ride.runs end return nil end, model = function() return ride and ride.model end,
    fuel = function() return ride and ride.fuel end, health = function() return ride and { body = 0.876, parts = 0 } end, key_locked = function() return false end }
armour = { get = function() return 0, 0 end }
stamina = { get = function() return 12, 24 end }
voice = { radio_held = function() return down.radio == true end }
entity_data = { get = function(o, k) assert(k == "locked") return o == 44 end }
camera = { get = function() return { heading = 90, pitch = 0 } end }
map = { location = function() return { street = "Ocean Drive" } end }
world = { ground = function() return ground end }
waypoint = function() return 100, 0, 5 end
IsTitleOverlayOpen = function() return map_open end
SetNuiPersistent = function(v) assert(v == true) return true end
SendNUIMessage = function(m) if dead then return false, "no page" end table.insert(shown, m) return true end
SetNuiFocus = function(k) if k and not mouse then return false, "busy" end focus = k return true end
SetNuiFocusKeepInput = function() return true end
IsNuiFocused = function() return focus end
RegisterNUICallback = function(n, f) pages[n] = f end
register_command = function(n, f) commands[n] = f end
provide = function(n, f) provided[n] = f end
call = function(resource, name) assert(resource == "onyx_hud_tilt" and name == "Tilt") if tilt then return tilt[1], tilt[2] end return nil, "onyx_hud_tilt is not running" end

--CLIENT--

local E = "onyx_hud:"
local function cb() end
local game = {}
local function last(kind) for i = #shown, 1, -1 do if shown[i].type == kind then return shown[i] end end return nil end
local function count(kind) local n = 0 for _, m in shown do if m.type == kind then n += 1 end end return n end
-- What the page knows after a while.
local function run(seconds)
    local from = #shown
    for _ = 1, math.ceil(seconds / 0.05) do clock += 0.0501 hooks.tick() end
    for i = from + 1, #shown do if shown[i].type == "set" then for k, v in shown[i].values do game[k] = v end end end
end

saved.layout = { money = { on = false } }
hooks.resource_started()
assert(sent[1][1] == E .. "hello")
run(1) assert(count("set") == 0, "no page yet")
hooks.nui_ready(false)
assert(last("setup").units == "mph" and last("setup").layout == saved.layout and last("show").on == false)
run(1) assert(count("set") == 0 and next(hid) == nil, "nobody picked a character")
commands.hud(0, {}) assert(not focus and #told == 1)

-- They play: ours shows, the game's own goes, but not the one they turned off here.
onyx["onyx:money"] = { cash = 5, bank = 6 }
heard[E .. "show"](true, { food = { value = 60 }, bad = { value = {} }, ["no good"] = { value = 1 } })
run(0.5)
assert(last("show").on == true and last("values").values.food.value == 60 and last("values").values.bad == nil and last("values").values["no good"] == nil)
assert(hid.health and not hid.cash, "their own money piece is off")
assert(game.mode == "foot" and game.health == 75 and game.armor == 0 and game.stamina == 50 and game.heading == 270 and game.street == "Ocean Drive" and game.cross == false)
assert(game.way.bearing == 90 and game.way.metres == 100 and game.money.cash == 5 and game.job == false and game.speed == nil)
local n = count("set") run(2) assert(count("set") == n, "says only what changed")
onyx["onyx:money"] = { cash = 9, bank = 6 } run(0.5) assert(count("set") == n + 1 and game.money.cash == 9)

-- Talking: the talk key or the radio key.
down.n = true run(0.1) assert(game.talk and not game.radio) down.n = nil down.radio = true run(0.1) assert(game.talk and game.radio) down.radio = nil run(0.1) assert(not game.talk)

-- A car, told apart once, not on every look.
seen = 0 ride = { model = "aa", object = 44, class = "car", speed = 20.04, runs = true, fuel = 0.505 } run(1)
assert(seen == 1 and game.mode == "car" and game.speed == 20 and game.engine and game.locked and game.fuel == 0.51 and game.body == 0.88 and game.roll == false, seen)
ride = { model = "bb", object = false, class = nil, speed = 1, runs = false } run(3) assert(game.mode == "car" and seen <= 3 and not game.locked and game.fuel == false)
ride = { model = "cc", object = 45, class = "motorbike", speed = 9, runs = true } tilt = { 1.2, -20 } run(0.5) assert(game.mode == "bike" and game.roll == -20 and game.pitch == 1)
ride = { model = "dd", object = 46, class = "boat", speed = 9, runs = true } ground = 21.5 run(0.5) assert(game.mode == "boat" and math.abs(game.depth - 8.5) < 0.01 and game.over == false and game.roll == false)
ground = nil run(0.5) assert(game.depth == false)
ride = { model = "ee", object = 47, class = "helicopter", speed = 50, runs = true } ground = 10 tilt = nil run(0.5)
assert(game.mode == "air" and game.alt == 30 and math.abs(game.over - 20) < 0.01 and game.roll == false and game.depth == false)
ride = nil run(0.5) assert(game.mode == "foot" and game.over == false)

-- The game's map is open.
map_open = true run(0.5) assert(last("show").on == false and next(hid) == nil) map_open = false run(0.5) assert(last("show").on and hid.health)

-- The editor.
mouse = false commands.hud(0, {}) assert(not focus and #told == 2) mouse = true
commands.hud(0, {}) assert(focus and last("edit").on == true)
pages.act({ name = "save", data = { layout = { status = { on = false }, money = { on = true } } } }, cb)
assert(saved.layout.status.on == false and hid.cash and not hid.health, "the game's bars follow at once")
pages.act({ name = "save", data = 5 }, cb) pages.act("x", cb) assert(saved.layout.status)
pages.act({ name = "close" }, cb) assert(not focus) run(0.1)
commands.hud(0, {}) focus = false run(0.3) assert(last("edit").on == true) run(0.5) assert(last("edit").on == false, "the chat took the mouse")
commands.hud(0, { "OFF" }) assert(saved.off == true and last("show").on == false and next(hid) == nil)
commands.hud(0, { "on" }) assert(saved.off == nil and last("show").on == true)

-- Other scripts, from here and from the server. The nearer one wins.
local set = provided.Set
assert(set("oxygen", { value = 50, label = "Oxygen", icon = "lungs", color = "#88ccff" }) == true and last("value").value.value == 50)
n = count("value") assert(set("oxygen", { value = 50, label = "Oxygen", icon = "lungs", color = "#88ccff" }) == true and count("value") == n)
heard[E .. "value"]("oxygen", { value = 10 }) assert(count("value") == n) set("oxygen") assert(last("value").value.value == 10)
for why, bad in { bad_name = { "a b", 1 }, bad_value = { "a", {} }, bad_color = { "a", { value = 1, color = "red" } }, bad_icon = { "a", { value = 1, icon = "<b>" } }, bad_label = { "a", { value = 1, label = "" } } } do
    local ok, said = set(bad[1], bad[2]) assert(ok == nil and said == why, why)
end
assert(select(2, set("a", 0 / 0)) == "bad_value")
for i = 1, 24 do assert(set("n" .. i, i)) end assert(select(2, set("n25", 1)) == "too_many")

-- A fresh page gets everything again, and without one the game's bars come back.
hooks.nui_unloaded() assert(next(hid) == nil) hooks.nui_ready(true) assert(hid.cash and last("values").values.n24.value == 24 and last("setup").layout.money.on == true)
game = {} run(0.5) assert(game.mode == "foot" and game.health == 75)

-- Back to picking a character.
commands.hud(0, {}) heard[E .. "show"](false, {}) assert(not focus and last("show").on == false and next(hid) == nil)
heard[E .. "show"](true, {}) assert(hid.cash) hooks.resource_stopping() assert(next(hid) == nil)
