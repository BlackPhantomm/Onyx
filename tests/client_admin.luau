-- The admin menu's client.luau with a stand-in for the game. Run by
-- tests/client.test.mjs, which puts client.luau where the line below says.
local sent, shown, heard, hooks, pages, told, did = {}, {}, {}, {}, {}, {}, {}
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
ped, car = { set = doing("ped") }, { repair = doing("repair"), flip = function() return false, "no car" end }
health = { set = function() return health_ok and 100 end, revive = function() return false end }
weapon = { current = function() return nil end, remove = doing("remove") }
NetworkConcealPlayer = doing("conceal")
SendNUIMessage = function(m) if not pageWorks then return false, "no page" end table.insert(shown, m) return true end
SetNuiFocus = function(k) if k and not canFocus then return false, "taken" end focus = k return true end
SetNuiFocusKeepInput = function() return true end
IsNuiFocused = function() return focus and not stolen end
RegisterNUICallback = function(n, f) pages[n] = f end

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
