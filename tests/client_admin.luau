-- The admin menu's client.luau with a stand-in for the game. Run by
-- tests/client.test.mjs, which puts client.luau where the line below says.
local sent, shown, heard, hooks, pages, told, did = {}, {}, {}, {}, {}, {}, {}
local seats, carMine = 0, false
local clock, focus, canFocus, stolen, pageWorks, overlay, down, health_ok = 0, false, true, false, true, false, nil, true
local function doing(name, answer)
    return function(...)
        table.insert(did, { name, ... })
        return if answer == nil then true else answer
    end
end
net = { on = function(n, f) heard[n] = f end, emit = function(...) table.insert(sent, { ... }) end }
on = function(n, f) hooks[n] = f end
now = function() return clock end
input = { has_key = function(k) return k == "f10" or k == "f7" end, pressed = function(k) return k == down end, overlay_busy = function() return overlay end }
ui = { notify = function(t) table.insert(told, t) end, game_notice = function() return false end }
teleport, noclip, skin = { to = doing("tp") }, { set = doing("noclip") }, { set = doing("skin"), reset = doing("skin_reset") }
ped, car = { set = doing("ped"), enter_vehicle = function() seats += 1 return seats > 1 end }, { repair = doing("repair"), take = function() if carMine then return true end return false, "too far" end, clear_street = function(r) return r end, flip = function() return false, "no car" end }
health = { set = function() return health_ok and 100 end, revive = function() return false end }
weapon = { current = function() return nil end, remove = doing("remove") }
NetworkConcealPlayer = doing("conceal")
SendNUIMessage = function(m) if not pageWorks then return false, "no page" end table.insert(shown, m) return true end
SetNuiFocus = function(k) if k and not canFocus then return false, "taken" end focus = k return true end
SetNuiFocusKeepInput = function() return true end
IsNuiFocused = function() return focus and not stolen end
RegisterNUICallback = function(n, f) pages[n] = f end
-- The street around the player: they stand at 0,0 and look north.
local timer, stands, wall = nil, { x = 0, y = 0, z = 0 }, 150
me = function() return { id = 1 } end
player = function() return { pos = stands, heading = 0 } end
set_interval = function(_, f) timer = f return 1 end
clear_timer = function() timer = nil end
camera = { get = function() return { x = 0, y = 0, z = 0, pitch = 0, heading = 0 } end }
local scans = 0
world = {
    doors = function() return { { id = "a", x = 5, y = 0, z = 0, locked = true }, { id = "b", x = -5, y = 0, z = 0 } } end,
    parts = function() scans += 1 return { { model = 77, x = 0, y = -9, z = 0 }, { model = 78 } } end,
    raycast = function() return { x = 0, y = wall, z = 0 } end,
}
atm = { near = function() return { { x = 3, y = 3, z = 0 } } end }
pump = { near = function() error("not in this game") end }
map = { waypoint = doing("mark") }

--CLIENT--

local E = "onyx_admin:"
local function cb() end
local function last() return shown[#shown] end
local function opened() heard[E .. "open"]({ me = 1 }, { key = "f10" }) end

hooks.resource_started()
assert(sent[1][1] == E .. "hello")

-- The key asks the server, and only the server opens the menu.
clock, down = 5, "f10"
hooks.tick() assert(sent[#sent][1] == E .. "menu" and not focus)
local n = #sent hooks.tick() assert(#sent == n, "asked twice")
clock, overlay = 10, true hooks.tick() assert(#sent == n, "asked while typing")
overlay = false heard[E .. "key"]("f7") hooks.tick() assert(#sent == n, "the old key still works")
heard[E .. "key"]("nonsense") down = "f7" hooks.tick() assert(#sent == n + 1, "the new key")
down = nil

opened() assert(focus and last().type == "open" and last().lists.key == "f10")
clock = 14 n = #sent hooks.tick() assert(sent[#sent][1] == E .. "refresh")
hooks.tick() assert(#sent == n + 1, "refreshes all the time")
heard[E .. "data"]({ me = 1 }) assert(last().type == "data")

-- Clicks.
pages.act({ name = "heal", data = { target = 2 } }, cb)
assert(sent[#sent][1] == E .. "act" and sent[#sent][2] == "heal" and sent[#sent][3].target == 2)
n = #sent pages.act({ name = 5 }, cb) pages.act("x", cb) assert(#sent == n)
heard[E .. "result"]({ ok = true, text = "Done." }) assert(last().type == "result" and last().ok and #told == 0)
pages.close({}, cb) assert(not focus and last().type == "close")
n = #sent pages.act({ name = "heal" }, cb) assert(#sent == n, "a click after closing")
heard[E .. "result"]({ ok = false, text = "No." }) assert(told[#told] == "No.")

-- Never stuck: something else has the mouse, takes it, or the page is gone.
canFocus = false n = #shown opened() assert(#shown == n and not focus) canFocus = true
opened() stolen = true clock = 20 hooks.tick() clock = 21 hooks.tick() assert(not focus, "kept a menu without the mouse") stolen = false
pageWorks = false opened() assert(not focus and string.find(told[#told], "/help")) pageWorks = true
opened() hooks.nui_ready(true) assert(not focus, "an empty page kept the mouse")
opened() hooks.nui_ready(false) assert(focus, "closed when it had only just loaded") hooks.resource_stopping() assert(not focus)

-- What the server asks of this game, and the answer.
local function ask(kind, d)
    d = d or {} d.kind, d.n = kind, 9
    heard[E .. "do"](d)
    local a = sent[#sent] assert(a[1] == E .. "done" and a[2] == 9)
    return a[3], a[4]
end
opened() assert(ask("teleport", { x = 1, y = 2, z = 3 }) and not focus and did[#did][4] == 3)
opened() assert(ask("noclip", { on = true }) and not focus and did[#did][2] == true)
assert(ask("freeze", { on = true }) and did[#did][2].frozen == true)
assert(ask("godmode", { on = false }) and did[#did][2].invincible == false)
assert(ask("heal")) health_ok = false assert(ask("heal") == false)
assert(ask("disarm") == false and #sent > 0)
assert(ask("skin", { model = "reset" }) and did[#did][1] == "skin_reset")
assert(ask("car_repair")) local ok, why = ask("car_flip") assert(ok == false and why == "no car")
ok, why = ask("nothing") assert(ok == false and why == "this version can't")
n = #sent heard[E .. "do"]("x") assert(#sent == n)
heard[E .. "announce"]("Hi") assert(told[#told] == "[Staff] Hi")
heard[E .. "hide"](3, true) assert(did[#did][2] == 3 and did[#did][3] == true)

-- The radar: only asked for while it is on the screen.
opened() pages.radar({ on = true }, cb)
clock += 1 n = #sent hooks.tick() assert(#sent == n + 1 and sent[#sent][1] == E .. "radar")
hooks.tick() assert(#sent == n + 1, "asked twice")
local van = { kind = "vehicle", id = 40, name = "Van", x = 0, y = 20, z = 0 }
local bob = { kind = "player", id = 2, name = "Bob", x = 10, y = 30, z = 0 }
local front = { kind = "door", id = 1, name = "Front door", setup = true, x = 5, y = 0, z = 0 }
local function finds(near) heard[E .. "found"]({ found = { van, bob, front }, total = 3, near = near }) return last() end
local got = finds(nil)
assert(got.type == "radar" and #got.found == 3 and got.me.heading == 0, "a helper got more than the server gave")
pages.aim({}, cb) assert(focus and not timer, "a helper can't aim")
got = finds(50)
local kinds = {} for _, t in got.found do kinds[t.kind] = (kinds[t.kind] or 0) + 1 end
assert(kinds.door == 2 and kinds.atm == 1 and kinds.object == 1 and not kinds.pump, "doors once, and no place, no object")
finds(50) assert(scans == 1, "the whole map searched again") stands = { x = 0, y = 6, z = 0 } finds(50) assert(scans == 2) stands = { x = 0, y = 0, z = 0 }
pages.radar({ on = true, again = true }, cb) finds(50) assert(scans == 3)
pages.mark({ x = 1, y = 2, z = 3 }, cb) assert(did[#did][1] == "mark" and last().ok)
heard[E .. "found"](false) assert(last().dark and #last().found == 0)

-- Aiming: the menu goes, the crosshair stays, and walls stop it.
finds(50) pages.aim({}, cb) assert(not focus and timer and last().type == "aim")
timer() assert(last().thing == van and math.floor(last().d) == 20) n = #shown timer() assert(#shown == n, "the page is told all the time")
wall = 10 timer() assert(last().on and last().thing == nil) wall = 150 timer()
down = "g" timer() assert(sent[#sent][2] == "radar_goto" and sent[#sent][3].id == 40)
down = "r" timer() assert(sent[#sent][2] == "radar_repair")
down = "x" timer() assert(sent[#sent][1] == E .. "menu" and not timer and last().on == false) down = nil
opened() hooks.tick() assert(last().type == "pick" and last().thing == van and last().remove)
pages.aim({}, cb) down = "escape" timer() down = nil opened() hooks.tick() assert(last().type == "pick" and last().thing == nil)
pages.aim({}, cb) heard[E .. "found"](false) assert(not timer, "off duty and still aiming")

-- To a car first; the answer comes once it is done, or not at all.
local function later(kind, d) d.kind, d.n = kind, 9 n = #sent heard[E .. "do"](d) assert(#sent == n, "answered too soon") end
local car1 = function() return { id = 40, x = 0, y = 20, z = 0, to = { x = 2, y = 20, z = 0 }, seat = 0 } end
later("radar_repair", car1()) assert(did[#did][1] == "tp" and did[#did][2] == 2)
clock += 1 hooks.tick() assert(#sent == n) carMine = true clock += 1 hooks.tick()
assert(sent[#sent][1] == E .. "done" and sent[#sent][3] == true and did[#did][1] == "repair" and did[#did][2] == 40)
later("radar_flip", car1()) for _ = 1, 10 do clock += 1 hooks.tick() end
assert(sent[#sent][1] == E .. "done" and sent[#sent][3] == false and sent[#sent][4] == "no car")
later("radar_sit", car1()) clock += 1 hooks.tick() clock += 1 hooks.tick() assert(sent[#sent][3] == true)
assert(ask("street", { radius = 30, x = 0, y = 0, z = 0 }))
