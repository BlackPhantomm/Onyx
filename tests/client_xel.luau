-- The stand-in for XEL's core, its part in the game, with a stand-in for the game. Run by
-- tests/client.test.mjs, which puts client.luau where the line below says.
local sent, heard, provided, asks = {}, {}, {}, {}
local who, gives = "xel_robbery", nil
net = { on = function(n, f) heard[n] = f end, emit = function(...) table.insert(sent, { ... }) end }
provide = function(n, f) provided[n] = f end
invoking = function() return who end
call = function(...) table.insert(asks, { ... }) return gives end

--CLIENT--

local function last() return sent[#sent] end
local function asked() return asks[#asks] end

-- What a script's server sends to the game for a screen goes on to the stand-in's server,
-- which shows it as a screen of Onyx.
for event, kind in { ["xel:ui:menu"] = "menu", ["xel:ui:dialog"] = "dialog", ["xel:ui:progress"] = "progress" } do
    local def = { title = "Shop" }
    heard[event]("a-1", def)
    assert(last()[1] == "xel_core:ask" and last()[2] == kind and last()[3] == "a-1" and last()[4] == def, kind)
end
local notice = { text = "Hi" }
heard["xel:ui:notify"](notice) assert(last()[1] == "xel_core:notify" and last()[2] == notice)
heard["xel:ui:close"]("a-1") assert(last()[1] == "xel_core:close" and last()[2] == "a-1")
assert(#sent == 5)

-- And the answer goes back to the script, as from the game.
heard["xel_core:answer"]("a-1", 2) assert(last()[1] == "xel:ui:result" and last()[2] == "a-1" and last()[3] == 2)
heard["xel_core:answer"]("a-2", false) assert(last()[2] == "a-2" and last()[3] == false)
heard["xel_core:answer"]("a-3") assert(last()[2] == "a-3" and last()[3] == false, "no answer is a no")
assert(#sent == 8)

-- The prompt by the key E is Onyx's, in the name of the script that asks.
gives = true
assert(provided.prompt("anything", "Rob the till") == true)
assert(asked()[1] == "onyx_ui" and asked()[2] == "Prompt" and asked()[3] == "Rob the till" and asked()[4] == "xel_robbery")
who, gives = "xel_school", false
assert(provided.prompt("xel_school", false) == false and asked()[3] == "" and asked()[4] == "xel_school")
gives = nil
assert(provided.prompt("xel_school", "Start") == false, "Onyx's screens aren't running")

-- The small sheet of what there is to do.
gives = true
assert(provided.task("xel_school", { title = "Bank", text = "Crack the safe", done = 1, count = 3, colour = "red" }) == true)
local sheet = asked()[3]
assert(asked()[2] == "Task" and asked()[4] == "xel_school")
assert(sheet.title == "Bank" and sheet.text == "Crack the safe" and sheet.done == 1 and sheet.count == 3 and sheet.colour == nil)
provided.task("xel_school", { title = "Bank", note = "Hurry" }) assert(asked()[3].text == "Hurry")
gives = false
assert(provided.task("xel_school", false) == false and asked()[3] == false)
