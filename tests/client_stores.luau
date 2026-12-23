-- onyx_stores' client.luau with a stand-in for the game. Run by tests/client.test.mjs,
-- which puts client.luau where the line below says.
local sent, heard, hooks, told, tick = {}, {}, {}, {}, nil
local clock, held, roam = 0, {}, true
net = { on = function(n, f) heard[n] = f end, emit = function(...) table.insert(sent, { ... }) end }
on = function(n, f) hooks[n] = f end
now = function() return clock end
set_interval = function(_, f) tick = f end
ui = { notify = function(t) table.insert(told, t) end }
shop = { price_of = function(code) return code == "bbbbbbbb" and 12 or nil end }
items = {
    list = function(root)
        assert(root == 0)
        if not roam then return nil, "not in free roam" end
        local rows = {}
        for code, n in held do table.insert(rows, { item = code, n = n }) end
        return rows
    end,
    take = function(code, n)
        local taken = math.min(n, held[code] or 0)
        held[code] = (held[code] or 0) - taken
        return taken
    end,
    set = function(code, n) held[code] = n return true end,
}

--CLIENT--

local W, B = "1a2b3c4d", "bbbbbbbb"
local function run(seconds) for _ = 1, seconds * 2 do clock += 0.5 tick() end end
local function pay(n) hooks.money_changed({ cash = 100 - n, bank = 0 }, { cash = 100, bank = 0 }) end
local function count() local n = 0 for _, s in sent do if s[1] == "onyx_stores:bought" then n += 1 end end return n end

assert(sent[1][1] == "onyx_stores:hello")
held = { [W] = 2 }
run(10) pay(5) held[W] = 3 run(5)
assert(count() == 0 and held[W] == 3, "nothing is on the list yet")

heard["onyx_stores:list"]({ [W] = true })
run(10) assert(count() == 0 and held[W] == 2 + 1, "what they had stays")
-- Money first, then the thing.
pay(5) run(1) held[W] = 4 run(1)
assert(count() == 1 and sent[#sent][2] == W and sent[#sent][3] == 1 and held[W] == 3)
run(10) assert(count() == 1)
-- The thing first, seen by one look before the money went.
held[W] = 5 run(3) pay(10) run(1)
assert(count() == 2 and sent[#sent][3] == 2 and held[W] == 3)
run(10)
-- More money, or a first look: nothing. Other things stay too.
held[W] = 4 hooks.money_changed({ cash = 9, bank = 0 }, { cash = 5, bank = 0 }) hooks.money_changed({ cash = 9, bank = 0 }, nil)
run(10) assert(count() == 2 and held[W] == 4)
pay(5) held[B] = 1 run(5) assert(count() == 2 and held[B] == 1)
-- An ATM.
run(10) hooks.money_changed({ cash = 0, bank = 9 }, { cash = 9, bank = 0 }) held[W] = 5 run(5) assert(count() == 2)

-- Not paid for: back in the bag, and not taken again.
run(10) pay(5) held[W] = 6 run(1) assert(count() == 3 and held[W] == 5)
heard["onyx_stores:back"](W, 1) assert(held[W] == 6)
run(10) assert(count() == 3 and held[W] == 6)
heard["onyx_stores:back"](5, "x")

-- Out of free roam and back.
roam = false run(10) pay(5) run(5) roam = true run(1) pay(5) run(5) assert(count() == 3)

-- /bought: say the code and the price, take nothing that isn't on the list.
run(10) heard["onyx_stores:watch"](true) run(7) pay(24) held[B] = 3 run(5)
assert(#told == 1 and string.find(told[1], "bbbbbbbb: 2 of it, $12", 1, true), told[1])
local last = sent[#sent] assert(last[1] == "onyx_stores:found" and last[2] == B and last[3] == 2 and last[4] == 12 and held[B] == 3)
heard["onyx_stores:watch"](false) run(7) pay(12) held[B] = 4 run(5) assert(#told == 1)
