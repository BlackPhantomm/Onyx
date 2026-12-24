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
    has_key = function(k) return k ~= "nokey" end,
    capture = function(o, opts) assert(opts == nil) caught = o end }
local said = {}
print = function(...) table.insert(said, table.concat({ ... }, " ")) end
ui = { notify = function(t) table.insert(told, t) end }
local here = { x = 0, y = 0, z = 0 }
me = function() return { id = 7, name = "Dana" } end
player = function(id) assert(id == 7) return here and { pos = here } end
SendNUIMessage = function(m) table.insert(shown, m) return true end
SetNuiFocus = function(k, c) assert(k == c) if k and not mouse then return false, "busy" end focus = k return true end
SetNuiFocusKeepInput = function() return true end
IsNuiFocused = function() return focus end
RegisterNUICallback = function(n, f) pages[n] = f end
-- The map, the signs, the rings on the ground and the people who stand at a place.
local marks, signs, rings, stood, acts, aim, went = nil, {}, {}, nil, {}, nil, nil
local function shelf(up, most, check)
    return { set = function(id, o) check(o) up[id] = o local c = 0 for _ in up do c += 1 end assert(c <= most) end,
        clear = function(id) assert(up[id], "took down what isn't there") up[id] = nil end }
end
map = { marks = function(l) assert(l == nil or #l <= 100) marks = l end }
label = shelf(signs, 32, function(o) assert(#o.text >= 1 and #o.text <= 64 and o.range <= 50 and o.size >= 0.75 and o.size <= 1.5 and #o.colour == 3) end)
marker = shelf(rings, 16, function(o) assert(o.kind == "cylinder" and o.colour == "green" and o.scale <= 10) end)
peds = { place = function(l) assert(#l >= 1 and #l <= 16) for _, p in l do assert(#p.model == 16 and p.x and p.y and p.z and p.heading) end stood, acts = l, {} end,
    act = function(i, a) assert(stood and stood[i], "nobody of that number") acts[i] = a return true end,
    aimed = function() return aim end, clear = function() stood, acts = nil, {} end }
teleport = { to = function(x, y, z) went = { x, y, z } end }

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

-- Places. The game says it is here, and keeps what the server lists, part by part.
local function size(t) local c = 0 for _ in t do c += 1 end return c end
local function place(id, x, more)
    local p = { id = id, label = "Shop " .. id, prompt = "Look at the shelves", x = x, y = 0, z = 0, heading = 90, radius = 2, blip = "place" }
    for k, v in more or {} do p[k] = v end
    return p
end
local function use() local m = sent[#sent] return m[1] == E .. "use" and m[2] or m[1] == E .. "aim" and -m[2] or nil end
hooks.resource_started() assert(sent[#sent][1] == E .. "hello" and stood == nil and marks == nil)
local desk = place(3, 60, { quiet = true, ped = "00000000000000aa", aim = true }) desk.blip = nil
heard[E .. "places"]({ place(1, 10, { ped = "cbbe9e407f67d2cc" }), place(2, 30) }, true) heard[E .. "places"]({ desk })
here = { x = 0, y = 0, z = 0 } tick(60)
-- On the map those with a mark; a sign over those you can use; a ring where nobody stands.
assert(#marks == 2 and marks[1].label == "Shop 1" and marks[1].kind == "place" and marks[2].x == 30)
assert(size(signs) == 2 and signs[1].text == "Shop 1" and signs[2].x == 30 and signs[3] == nil)
assert(size(rings) == 1 and rings[2].x == 30)
assert(#stood == 2 and stood[1].model == "cbbe9e407f67d2cc" and stood[1].x == 10 and stood[1].heading == 90 and stood[2].x == 60)
local was = stood tick(60.3) assert(stood == was, "the same people aren't made again") assert(last().line == nil)
-- Stand there: its name and what the key does. The key tells the server, not twice in a row.
here = { x = 9, y = 0, z = 0 } tick(60.6) assert(last().type == "prompt" and last().title == "Shop 1" and last().line == "Look at the shelves" and last().key == "E")
tick(60.7, "e") assert(use() == 1) n = #sent tick(60.8, "e") assert(#sent == n, "too soon") tick(61.6, "e") assert(#sent == n + 1 and use() == 1)
-- What a script asks for by the same key comes first.
n = #sent caller = "xel_a" prompt("Mine") tick(61.9, "e") assert(last().line == "Mine" and last().title == nil and #sent == n and prompt("Mine") == true)
prompt(false) tick(62.2) assert(last().title == "Shop 1")
ask("menu", 30, shop) tick(62.5) assert(last().type == "prompt" and last().line == nil) n = #sent tick(62.6, "escape") tick(62.9) assert(last().title == "Shop 1")
-- A quiet place has no key. A gun pointed at whoever stands there is told, where the place wants to hear it.
here = { x = 60, y = 0, z = 0 } n = #sent tick(63.2) tick(63.3, "e") assert(last().line == nil and #sent == n and size(signs) <= 2 and signs[3] == nil)
aim = 2 tick(63.6) assert(use() == -3) n = #sent tick(63.9) assert(#sent == n, "too soon") tick(64.5) assert(#sent == n + 1)
aim = 1 n = #sent tick(65.5) assert(#sent == n, "that place didn't ask") aim = nil
-- What they do: told now, and kept for whoever is made again.
heard[E .. "pose"](3, "hands_up") assert(acts[2] == "hands_up") heard[E .. "pose"](9, "cower") heard[E .. "pose"](3, 5)
desk.pose = "cower" heard[E .. "places"]({ desk }, true) tick(66) assert(#stood == 1 and acts[1] == "cower" and #marks == 0 and size(rings) == 0)
-- Far from everything: no signs. Nobody is made on top of you.
here = { x = 500, y = 0, z = 0 } tick(66.5) assert(size(signs) == 0 and size(rings) == 0)
heard[E .. "places"]({ place(4, 500, { ped = "cbbe9e407f67d2cc" }) }, true) was = stood tick(67) assert(stood == was or stood == nil, "you stand there")
here = { x = 503, y = 0, z = 0 } tick(67.5) assert(stood and #stood == 1 and stood[1].x == 500 and signs[4].text == "Shop 4")
here = { x = 500, y = 0, z = 0 } was = stood tick(68) assert(stood == was, "once there, they stay")
-- An admin is sent somewhere. Nonsense is nothing.
heard[E .. "go"](1, 2, 3) assert(went[1] == 1 and went[3] == 3) went = nil heard[E .. "go"]("x", 2, 3) assert(went == nil)
heard[E .. "places"]("x", true) heard[E .. "places"]({ 5, { id = "x" }, { id = 5, label = "L" } }, true) tick(68.5) assert(stood == nil and size(signs) == 0)
heard[E .. "places"]({ place(4, 500, { ped = "cbbe9e407f67d2cc" }), place(5, 520) }, true) here = { x = 503, y = 0, z = 0 } tick(69) assert(#stood == 1 and size(signs) == 2 and size(rings) == 1 and #marks == 2)
-- The same list again: nobody is made anew. What somebody does there is told all the same.
was = stood heard[E .. "places"]({ place(4, 500, { ped = "cbbe9e407f67d2cc" }), place(5, 520) }, true) tick(69.5) assert(stood == was and acts[1] == nil)
heard[E .. "places"]({ place(4, 500, { ped = "cbbe9e407f67d2cc", pose = "hands_up" }), place(5, 520, { label = "Stand" }) }, true) tick(70)
assert(stood == was and acts[1] == "hands_up" and signs[5].text == "Stand" and size(signs) == 2)
heard[E .. "places"]({ place(4, 501, { ped = "cbbe9e407f67d2cc" }) }, true) tick(70.5) assert(stood ~= was and stood[1].x == 501 and size(signs) == 1 and size(rings) == 0)

-- The job menu. Its key asks the server, once a second, and not while something else is open.
local function lw() for i = #shown, 1, -1 do if shown[i].type == "wheel" then return shown[i] end end return nil end
local function wsent(event) local m = sent[#sent] return m[1] == E .. event and m end
local function act(key, more) local a = { key = "s/" .. key, label = "Do " .. key } for k, v in more or {} do a[k] = v end return a end
local function ids(list) local t = {} for i, r in list do t[i] = r.key .. "=" .. r.id end return table.concat(t, " ") end
n = #sent tick(80, "f5") assert(#sent == n + 1 and wsent("wheel") and not caught) tick(80.5, "f5") assert(#sent == n + 1, "too soon")
ask("menu", 40, shop) tick(82, "f5") assert(#sent == n + 1, "a menu is open") tick(82.1, "escape") n = #sent
local police = { id = 5, tab = "Police", grade = "Officer", duty = true, tone = "blue",
    people = { { source = 2, name = "Bob", far = 2.04 }, { source = 3, name = "Cid", far = 8 } },
    actions = { act("cuff", { job = true, target = "player", reach = 3, no = "Nobody is close enough." }), act("fine", { job = true, target = "player", reach = 10, description = "Write a fine." }),
        act("radio", { job = true }), act("wave", {}), act("carry", { target = "player", reach = 3 }) } }
police.actions[1].no = nil
heard[E .. "wheel"](police)
-- The first line is lit, the job's lines on the number keys and the rest on Z X C V.
local w = lw()
assert(caught and not focus and w.type == "wheel" and w.tab == "Police" and w.grade == "Officer" and w.duty == true and w.tone == "blue")
assert(ids(w.job) == "1=s/cuff 2=s/fine 3=s/radio" and ids(w.all) == "Z=s/wave X=s/carry" and w.lit == "s/cuff")
assert(#w.people == 1 and w.people[1].name == "Bob" and w.people[1].far == "2.0 m" and w.person == 0, "only who the lit line reaches")
assert(w.job[2].description == "Write a fine." and w.job[2].reach == 10 and w.job[1].target == "player")
-- A key lights its line. Tab is the next person, where the line reaches more than one.
tick(83, "tab") assert(lw() == w, "one person in reach")
tick(83.1, "2") w = lw() assert(w.lit == "s/fine" and #w.people == 2 and w.person == 0)
tick(83.2, "tab") assert(lw().person == 1) tick(83.3, "tab") assert(lw().person == 0) tick(83.4, "tab")
n = #sent tick(83.5, "enter") local m = wsent("pick") assert(#sent == n + 1 and m[2] == 5 and m[3] == "s/fine" and m[4] == 3 and not caught and lw().job == nil)
n = #sent tick(83.6, "enter") tick(83.7, "1") assert(#sent == n, "keys after closing")
-- A line for nobody: no person goes with it. The key that opened it closes it, and so does Esc.
heard[E .. "wheel"](police) tick(84, "z") assert(lw().lit == "s/wave" and #lw().people == 0)
n = #sent tick(84.1, "enter") m = wsent("pick") assert(#sent == n + 1 and m[3] == "s/wave" and m.n == 4 and m[4] == nil)
heard[E .. "wheel"](police) n = #sent tick(84.2, "f5") assert(not caught and #sent == n and lw().job == nil)
heard[E .. "wheel"](police) tick(84.3, "escape") assert(not caught and #sent == n)
-- What can't be done now isn't picked, and what can be done is lit first.
local off = { id = 6, tab = "Police", duty = false, how = "Type /duty to go on duty.", tone = "blue", people = {},
    actions = { act("cuff", { job = true, target = "player", reach = 3, no = "Go on duty first." }), act("carry", { target = "player", reach = 3, no = "Nobody is close enough." }), act("wave", {}) } }
heard[E .. "wheel"](off) w = lw() assert(w.lit == "s/wave" and w.duty == false and w.how == "Type /duty to go on duty." and w.job[1].no == "Go on duty first.")
n = #sent tick(85, "1") assert(lw().lit == "s/cuff") tick(85.1, "enter") assert(#sent == n and caught, "off duty")
tick(85.2, "z") tick(85.3, "enter") assert(#sent == n and caught, "nobody near") tick(85.4, "escape")
-- More lines than keys: the last key is More, and round it goes.
local many = { id = 7, people = {}, actions = {} }
for i = 1, 14 do table.insert(many.actions, act("j" .. i, { job = true })) end
for i = 1, 5 do table.insert(many.actions, act("a" .. i, {})) end
heard[E .. "wheel"](many) w = lw()
assert(#w.job == 12 and w.job[11].id == "s/j11" and w.job[12].more and w.job[12].key == "W" and w.job[12].label == "More" and #w.all == 4 and w.all[4].key == "V" and w.all[4].more)
tick(86, "w") w = lw() assert(ids(w.job) == "1=s/j12 2=s/j13 3=s/j14 W=more:1234567890qw" and w.lit == "s/j12" and #w.all == 4)
tick(86.1, "v") w = lw() assert(ids(w.all) == "Z=s/a4 X=s/a5 V=more:zxcv" and w.lit == "s/a4" and #w.job == 4)
tick(86.2, "c") assert(lw() == w, "no line on that key now")
tick(86.3, "w") assert(lw().job[1].id == "s/j1" and lw().lit == "s/j1")
n = #sent tick(86.4, "x") tick(86.5, "enter") m = wsent("pick") assert(#sent == n + 1 and m[2] == 7 and m[3] == "s/a5")
-- A menu or a form comes over it. Nonsense, or an answer while something is open, is nothing.
heard[E .. "wheel"](police) ask("menu", 41, shop) assert(last().type == "menu" and last().title == "Shop" and caught)
n = count("wheel") heard[E .. "wheel"](police) assert(count("wheel") == n) tick(87, "escape")
for _, bad in { 5, { id = "x", actions = {} }, { id = 1 }, { id = 1, actions = {} }, { id = 1, actions = { 5, { key = 1, label = "x" }, { key = "x" } } } } do
    heard[E .. "wheel"](bad) assert(count("wheel") == n and not caught)
end
-- The page came again: it hears the menu. Stopping lets go of it.
heard[E .. "wheel"](police) n = count("wheel") hooks.nui_ready(true) assert(count("wheel") == n + 1 and lw().lit == "s/cuff")
hooks.resource_stopping() assert(not caught and last().type == "clear") hooks.resource_started()
-- A key that isn't one is said once, and then there is no menu. "" is no key too.
assert(#said == 0) Config.actions_key = "NoKey" hooks.resource_started()
assert(#said == 1 and string.find(said[1], 'there is no key "NoKey"', 1, true))
n = #sent tick(95, "nokey") tick(96.5, "f5") assert(#sent == n)
Config.actions_key = "" hooks.resource_started() n = #sent tick(98, "") tick(99.5, "f5") assert(#sent == n and #said == 1)
Config.actions_key = "F5" hooks.resource_started() n = #sent tick(101, "f5") assert(#sent == n + 1 and wsent("wheel"))

-- The page came again: it hears what is open. Stopping lets go of everything.
ask("menu", 18, shop) n = count("menu") hooks.nui_ready(true) assert(count("menu") == n + 1 and last().title == "Shop")
hooks.resource_stopping() assert(not caught and not focus and last().type == "clear")
assert(marks == nil and stood == nil and size(signs) == 0 and size(rings) == 0)
