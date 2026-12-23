-- The character screen's client.luau with a stand-in for the game. Run by
-- tests/client.test.mjs, which puts client.luau where the line below says.
local sent, shown, heard, hooks, pages, told, held = {}, {}, {}, {}, {}, {}, nil
local clock, focus, pageWorks, overlay = 0, false, true, false
net = { on = function(n, f) heard[n] = f end, emit = function(...) table.insert(sent, { ... }) end }
on = function(n, f) hooks[n] = f end
now = function() return clock end
input = { overlay_busy = function() return overlay end }
ui = { notify = function(t) table.insert(told, t) end }
ped = { set = function(o) assert(o.frozen == o.invincible) held = o.frozen return true end }
SendNUIMessage = function(m) if not pageWorks then return false, "no page" end table.insert(shown, m) return true end
SetNuiFocus = function(k) focus = k return true end
SetNuiFocusKeepInput = function() return true end
IsNuiFocused = function() return focus end
RegisterNUICallback = function(n, f) pages[n] = f end

--CLIENT--

local E = "onyx_characters:"
local function cb() end
local function last() return shown[#shown] end
local function tick(t) clock = t hooks.tick() end

hooks.resource_started()
assert(sent[1][1] == E .. "hello")
tick(1) assert(not focus and held == nil and #shown == 0, "nobody has to choose yet")
heard[E .. "close"]() assert(#shown == 0 and held == nil)
heard[E .. "open"]("x") heard[E .. "open"]({}) assert(#shown == 0)

heard[E .. "open"]({ list = {}, rules = { slots = 3 } })
assert(focus and held == true and last().type == "open" and last().data.rules.slots == 3)
pages.act({ name = "create", data = { first = "Jo" } }, cb)
assert(sent[#sent][1] == E .. "act" and sent[#sent][2] == "create" and sent[#sent][3].first == "Jo")
local n = #sent pages.act({ name = 5 }, cb) pages.act("x", cb) assert(#sent == n)
heard[E .. "refused"]("No.") assert(last().type == "refused" and last().text == "No." and #told == 0)
heard[E .. "made"](7) assert(last().type == "made" and last().id == 7)

-- The mouse comes back after the chat or the console had it, not before.
focus, overlay = false, true tick(5) assert(not focus, "took the mouse from an open menu")
overlay = false tick(6) assert(focus, "never took it back")
-- The page was loaded again.
n = #shown hooks.nui_ready(false) assert(#shown == n) hooks.nui_ready(true) assert(last().type == "open")

heard[E .. "close"]() assert(not focus and held == false and last().type == "close")
tick(9) assert(not focus)
n = #sent pages.act({ name = "pick" }, cb) assert(#sent == n, "a click after closing")

-- A PC that can't show it: say how, once, and leave the keys to the player.
pageWorks = false
heard[E .. "open"]({ list = {} }) assert(not focus and held == true and string.find(told[1], "/characters"))
heard[E .. "open"]({ list = {} }) tick(20) assert(#told == 1 and not focus)
heard[E .. "refused"]("No.") assert(told[2] == "No.")
hooks.resource_stopping() assert(held == false)
