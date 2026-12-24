-- The shared screens' client.luau with a stand-in for the game. Run by
-- tests/client.test.mjs, which puts client.luau where the line below says.
local sent, shown, heard, hooks, pages, told, gives = {}, {}, {}, {}, {}, {}, {}
local clock, focus, mouse, overlay, down, held, caught, caller = 0, false, true, false, nil, nil, false, "xel_a"
net = { on = function(n, f) heard[n] = f end, emit = function(...) table.insert(sent, { n = select("#", ...), ... }) end }
on = function(n, f) hooks[n] = f end
now = function() return clock end
provide = function(n, f) gives[n] = f end
invoking = function() return caller end
input = { overlay_busy = function() return overlay or caught end, pad_pressed = function() return false end,
    pressed = function(k) assert(k == string.lower(k)) return k == down end,
    down = function(k) return k == down or k == held end,
    capture = function(o, opts) assert(opts == nil) caught = o end }
ui = { notify = function(t) table.insert(told, t) end }
local here = { x = 0, y = 0, z = 0 }
me = function() return { id = 7, name = "Dana" } end
player = function(id) assert(id == 7) return here and { pos = here } end
SendNUIMessage = function(m) table.insert(shown, m) return true end
SetNuiFocus = function(k, c) assert(k == c) if k and not mouse then return false, "busy" end focus = k return true end
SetNuiFocusKeepInput = function() return true end
IsNuiFocused = function() return focus end
RegisterNUICallback = function(n, f) pages[n] = f end

--CLIENT--

local E = "onyx_ui:"
local function cb() end
local function last() return shown[#shown] end
local function tick(t, key) clock, down = t, key hooks.tick() down = nil end
local function count(kind) local n = 0 for _, m in shown do if m.type == kind then n += 1 end end return n end
local function ask(...) heard[E .. "ask"](...) end
local function answered(id, value)
    local m = sent[#sent]
    return m and m[1] == E .. "answer" and m[2] == id and m[3] == value
end

-- A menu: arrows, over the ends, past nothing greyed on Enter, and the row is the answer.
local shop = { title = "Shop", items = { { label = "Water" }, { label = "Phone", disabled = true }, { label = "Cola" } }, at = 1, back = false }
ask("menu", 1, shop)
assert(caught and last().type == "menu" and last().title == "Shop" and last().at == 1 and not focus)
tick(1, "down") assert(last().type == "at" and last().at == 2)
local n = #sent tick(2, "enter") assert(#sent == n and caught, "a greyed row")
tick(3, "backspace") assert(#sent == n, "back where none is offered")
tick(4, "down") tick(5, "down") assert(last().at == 1) tick(6, "up") assert(last().at == 3)
tick(7, "enter") assert(answered(1, 3) and not caught and last().type == "menu" and last().title == nil)
n = #sent tick(8, "enter") assert(#sent == n, "keys after closing")

-- Held down it goes on by itself.
ask("menu", 2, shop) held = "down"
tick(10, "down") assert(last().at == 2) tick(10.1) assert(last().at == 2) tick(10.6) assert(last().at == 3) held = nil
tick(10.7) tick(11, "escape") assert(answered(2, nil) and not caught)
shop.back = true ask("menu", 3, shop) tick(12, "backspace") assert(answered(3, "back"))
ask("menu", 4, { title = "Empty", items = {}, at = 1 }) tick(13, "down") tick(13, "enter") assert(caught) tick(13, "escape") assert(answered(4, nil))
ask("menu", 5, "x") ask(5, 5, {}) assert(not caught, "nonsense")

-- The server closes it by number; an old number does nothing. A newer one takes its place.
ask("menu", 6, shop) ask("menu", 7, shop) heard[E .. "close"](6) assert(caught) n = #sent
heard[E .. "close"](7) assert(not caught and #sent == n and last().title == nil)

-- Walking off closes a menu that belongs to a place.
shop.near, shop.reach = { x = 0, y = 0, z = 0 }, 3
ask("menu", 8, shop) tick(20) assert(caught) here = { x = 5, y = 0, z = 0 } tick(20.3) assert(not caught and answered(8, nil))
here = { x = 0, y = 0, z = 0 } shop.near = nil

-- A form and yes or no take the mouse.
ask("menu", 9, shop) ask("form", 10, { title = "Coffee", fields = { { name = "n", type = "number" } } })
assert(focus and not caught and last().type == "form" and last().id == 10 and #last().fields == 1)
pages.act({ id = 9, value = {} }, cb) assert(focus, "an answer to another one")
pages.act({ id = 10, value = { n = 2 } }, cb) assert(not focus and sent[#sent][2] == 10 and sent[#sent][3].n == 2)
assert(last().type == "form" and last().id == nil)
ask("confirm", 11, { title = "Sure?" }) assert(last().type == "form" and #last().fields == 0)
pages.act({ id = 11, no = true }, cb) assert(answered(11, nil) and not focus)
pages.act("x", cb) pages.act({ id = 11, value = {} }, cb) assert(answered(11, nil))
-- Something else took the mouse, or has it already.
ask("confirm", 12, { title = "Sure?" }) focus = false tick(30) tick(30.3) assert(not answered(12, nil)) tick(30.9) assert(answered(12, nil))
mouse = false ask("confirm", 13, { title = "Sure?" }) assert(answered(13, nil) and #told == 1) mouse = true

-- A progress runs beside the rest. X stops it only where that is offered.
clock = 40 ask("progress", 14, { label = "Fishing", ms = 2000, stop = true })
assert(last().type == "progress" and last().ms == 2000 and last().stop and not caught)
overlay = true tick(41, "x") assert(not answered(14, false), "typing") overlay = false
tick(41, "x") assert(answered(14, false))
ask("progress", 15, { label = "Fishing", ms = 2000, stop = false }) n = #sent
tick(42, "x") assert(#sent == n and last().label == "Fishing") tick(43.1) assert(#sent == n and last().type == "progress" and last().ms == nil, "the time is up")
ask("progress", 16, { label = "a", ms = 9000 }) heard[E .. "close"](16) assert(last().type == "progress" and last().ms == nil)

heard[E .. "notify"]("Hi", "success", 3000) assert(last().type == "toast" and last().text == "Hi" and last().kind == "success")

-- The prompt of a script: it asks again and again, and hears a press once.
local prompt, task = gives.Prompt, gives.Task
clock = 49.9 assert(prompt("Pick up") == false) tick(50) assert(last().type == "prompt" and last().line == "Pick up" and last().key == "E")
n = count("prompt") prompt("Pick up") tick(50.1, "e") assert(count("prompt") == n, "the same words again")
assert(prompt("Pick up") == true and prompt("Pick up") == false)
caller = "xel_b" assert(prompt("Mine") == false) tick(50.2) assert(last().line == "Pick up", "another one has it")
caller = "xel_a" prompt(false) caller = "xel_b" prompt("Mine") tick(50.3) assert(last().line == "Mine")
tick(51.5) assert(last().type == "prompt" and last().line == nil, "it went quiet")
prompt("Mine") tick(52) ask("menu", 17, shop) tick(52.1) assert(last().type == "prompt" and last().line == nil, "a menu is open")
tick(52.2, "escape") prompt(5) prompt(nil)

assert(task({ title = "Robbery", text = "Take it", done = 1, count = 3 }) == true) assert(last().type == "task" and last().count == 3)
n = count("task") task({ title = "Robbery", text = "Take it", done = 1, count = 3 }) assert(count("task") == n)
tick(54) assert(last().title ~= nil or count("task") == n) tick(56) assert(count("task") == n + 1 and last().title == nil, "three seconds")
task({ title = "Robbery" }) task(false) assert(last().type == "task" and last().title == nil)

-- The page came again: it hears what is open. Stopping lets go of everything.
ask("menu", 18, shop) n = count("menu") hooks.nui_ready(true) assert(count("menu") == n + 1 and last().title == "Shop")
hooks.resource_stopping() assert(not caught and not focus and last().type == "clear")
