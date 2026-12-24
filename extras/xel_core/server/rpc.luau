-- What scripts of XEL ask for, answered by Onyx.
--
-- A script asks with call("xel_core", "rpc", its name, an id, what it wants, ...). Who asks
-- is read from the platform (invoking()), never from what the script says its name is, and
-- every change is made in that script's name: Onyx decides whether that script may.
local onyx, mirrors, scripts, byCitizen = Core.onyx, Core.mirrors, Core.scripts, Core.byCitizen

local INVENTORY = "phantominventory"

local function as(script, name, ...)
    return call("onyx", "As", script, name, ...)
end

-- Onyx's reasons in the words XEL scripts know. What isn't here goes through as it is, and
-- the script shows its "that didn't work".
local WORDS = {
    not_enough = "not_enough_money", bad_amount = "invalid_amount", bad_count = "invalid_amount",
    too_much = "account_full", no_such_account = "unknown_account", same_account = "unknown_account",
    same_player = "same_person", no_such_player = "offline",
    no_such_job = "unknown_job", no_such_gang = "unknown_gang", no_such_grade = "unknown_grade",
    missing = "not_enough_items", bad_item = "unknown_item", no_such_item = "unknown_item",
    cant_carry = "too_heavy",
}
local DATA = { bad_key = "invalid_metadata", bad_value = "invalid_metadata", too_big = "invalid_metadata", too_many = "invalid_metadata", reserved = "invalid_metadata" }
local PLACE = { bad_value = "invalid_place", taken = "name_taken" }

local function word(why, own)
    if type(why) ~= "string" then
        return "failed"
    end
    return own and own[why] or WORDS[why] or why
end

-- Onyx answers something, or nil and why. A script of XEL hears true, or false and why.
local function yes(value, why, own)
    if value == nil or value == false then
        return false, word(why, own)
    end
    return true, true
end

-- Somebody playing, by the id XEL scripts know them by.
local function who(cid)
    local source = byCitizen[cid]
    if source then
        return source
    end
    return nil, type(cid) == "string" and string.match(cid, "^ONX%w%w%w%w%w$") and "offline" or "not_found"
end

-- Said once for each script and thing, in the console.
local told = {}
local function cant(ask, what)
    local key = ask.script .. " " .. what
    if not told[key] then
        told[key] = true
        print(`[onyx] {ask.script} asked for {what}, which Onyx can't do for XEL scripts yet.`)
    end
    return false, "unsupported"
end

-- An account this server doesn't have, such as XEL's dirty money. The script hears the word it
-- knows for that. The owner reads which account, once for each script, and the line to add.
local function missing(ask, source, why, ...)
    if why ~= "no_such_account" then
        return
    end
    local have = onyx("GetMoney", source) or {}
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        local key = type(name) == "string" and #name <= 32 and string.match(name, "^[%w_-]+$") and have[name] == nil and `{ask.script} account {name}`
        if key and not told[key] then
            told[key] = true
            local label = string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
            print(`[onyx] {ask.script} uses the account "{name}", which this server doesn't have. Nothing was paid or taken. To have it, add \{ name = "{name}", label = "{label}" \} to Config.accounts in onyx/config/money.luau.`)
        end
    end
end

local methods = {}

local function touch(ask, source, keys)
    local mine = ask.touched[source] or {}
    ask.touched[source] = mine
    for _, key in keys do
        mine[key] = true
    end
end

-- Most are about one player, named first by their id.
local function about(method, keys, fn)
    methods[method] = function(ask, cid, ...)
        local source, why = who(cid)
        if not source then
            return false, why
        end
        touch(ask, source, keys)
        return fn(ask, source, ...)
    end
end

-- ---------------------------------------------------------------- money
for method, name in { ["money.add"] = "AddMoney", ["money.remove"] = "RemoveMoney", ["money.set"] = "SetMoney" } do
    about(method, { "money" }, function(ask, source, account, amount, reason)
        ask.reason = reason
        local ok, why = as(ask.script, name, source, account, amount, reason)
        missing(ask, source, why, account)
        return yes(ok, why)
    end)
end

about("money.move", { "money" }, function(ask, source, from, to, amount, reason)
    ask.reason = reason
    local ok, why = as(ask.script, "MoveMoney", source, from, to, amount, reason)
    missing(ask, source, why, from, to)
    return yes(ok, why)
end)

about("money.transfer", { "money" }, function(ask, source, to, account, amount, reason)
    local other, why = who(to)
    if not other then
        return false, why
    end
    touch(ask, other, { "money" })
    ask.reason = reason
    local ok, refused = as(ask.script, "TransferMoney", source, other, account, amount, reason)
    missing(ask, source, refused, account)
    return yes(ok, refused)
end)

-- ---------------------------------------------------------------- job, gang
about("job.set", { "job" }, function(ask, source, name, level)
    return yes(as(ask.script, "SetJob", source, name, level))
end)

about("job.duty", { "job" }, function(ask, source, onDuty)
    return yes(as(ask.script, "SetDuty", source, onDuty == true))
end)

about("gang.set", { "gang" }, function(ask, source, name, level)
    return yes(as(ask.script, "SetGang", source, name, level))
end)

-- ---------------------------------------------------------------- what a script keeps on a player
-- Kept with the character for the next visit, as XEL keeps it. Onyx's own ends hold: 64 for one player.
local KEPT = { save = true }

about("meta.set", { "metadata" }, function(_, source, key, value)
    local ok, why = onyx("SetData", source, key, value, KEPT)
    return yes(ok, why, DATA)
end)

-- Adds to a number and keeps it between two ends, 0 and 100 when the script names none.
about("meta.add", { "metadata" }, function(_, source, key, by, least, most)
    least, most = type(least) == "number" and least or 0, type(most) == "number" and most or 100
    if type(by) ~= "number" or by ~= by or least > most then
        return false, "invalid_amount"
    end
    local old = onyx("GetData", source, key)
    if old ~= nil and type(old) ~= "number" then
        return false, "invalid_metadata"
    end
    local new = math.clamp((old or 0) + by, least, most)
    local ok, why = onyx("SetData", source, key, new, KEPT)
    if not ok then
        return false, word(why, DATA)
    end
    return true, new
end)

about("character.get", {}, function(_, source)
    return true, mirrors[source]
end)

-- ---------------------------------------------------------------- items
about("item.add", { "items" }, function(ask, source, name, count, metadata)
    return yes(as(ask.script, "AddItem", source, name, count, nil, metadata))
end)

about("item.remove", { "items" }, function(ask, source, name, count)
    return yes(as(ask.script, "RemoveItem", source, name, count))
end)

about("item.canCarry", {}, function(_, source, name, count)
    local fits, why = onyx("CanCarry", source, name, count)
    if fits then
        return true, true
    end
    return false, word(why or "cant_carry")
end)

-- From one player to another, with what is written on each item. Nothing is lost on the
-- way: what the other can't take goes back.
about("item.transfer", { "items" }, function(ask, source, to, name, count)
    local other, why = who(to)
    if not other then
        return false, why
    elseif other == source then
        return false, "same_person"
    elseif type(name) ~= "string" or type(count) ~= "number" or count < 1 or count % 1 ~= 0 then
        return false, "invalid_amount"
    end
    touch(ask, other, { "items" })
    local lines, left = {}, count
    for _, item in onyx("GetItems", source) or {} do
        if left > 0 and item.name == name then
            local some = math.min(left, item.count)
            table.insert(lines, { name = name, count = some, metadata = item.metadata })
            left -= some
        end
    end
    if left > 0 then
        return false, "not_enough_items"
    end
    local ok, refused = as(ask.script, "Exchange", source, { take = lines }, "Given away")
    if not ok then
        return false, word(refused)
    end
    ok, refused = as(ask.script, "Exchange", other, { give = lines }, "Given")
    if not ok then
        as(ask.script, "Exchange", source, { give = lines }, "Given back")
        return false, word(refused)
    end
    return true, true
end)

methods["inventory.get"] = function(_, id)
    local cid = type(id) == "string" and string.match(id, "^player:(.+)$")
    local source = cid and who(cid)
    if not source then
        return false, "not_found"
    end
    local items, weight = {}, 0
    for _, item in onyx("GetItems", source) or {} do
        local def = onyx("GetItem", item.name) or {}
        weight += (def.weight or 0) * item.count
        table.insert(items, {
            slot = item.slot, name = item.name, label = def.label or item.name, count = item.count,
            weight = def.weight or 0, description = def.info, usable = false, metadata = item.metadata or {},
        })
    end
    return true, { id = id, label = mirrors[source].fullname, slots = #items, weight = weight, items = items }
end

-- Money for items in one step: {{ name, count, price }}. The script hears what it cost.
about("shop.buy", { "money", "items" }, function(ask, source, cart, account, reason)
    if type(cart) ~= "table" or #cart == 0 then
        return false, "invalid_amount"
    end
    local give, total = {}, 0
    for _, line in cart do
        if type(line) ~= "table" or type(line.count) ~= "number" or type(line.price) ~= "number" or line.price < 0 or line.price % 1 ~= 0 then
            return false, "invalid_amount"
        end
        total += line.price * line.count
        table.insert(give, { name = line.name, count = line.count, metadata = line.metadata })
    end
    ask.reason = reason
    local ok, why = as(ask.script, "Exchange", source, { give = give, money = -total, account = account or "cash" }, reason)
    if not ok then
        missing(ask, source, why, account)
        return false, word(why)
    end
    return true, total
end)

-- Several changes at once: { take, give, money, account, meta }.
about("exchange", { "money", "items", "metadata" }, function(ask, source, deal, reason)
    if type(deal) ~= "table" then
        return false, "invalid_amount"
    elseif deal.society ~= nil then
        return cant(ask, "an exchange with a company's money")
    elseif deal.meta ~= nil and type(deal.meta) ~= "table" then
        return false, "invalid_metadata"
    end
    ask.reason = reason
    local items = (type(deal.take) == "table" and #deal.take or 0) + (type(deal.give) == "table" and #deal.give or 0)
    if items > 0 or (deal.money or 0) ~= 0 or deal.take ~= nil and type(deal.take) ~= "table" or deal.give ~= nil and type(deal.give) ~= "table" then
        local ok, why = as(ask.script, "Exchange", source, { take = deal.take, give = deal.give, money = deal.money, account = deal.account }, reason)
        if not ok then
            missing(ask, source, why, deal.account)
            return false, word(why)
        end
    end
    for key, value in deal.meta or {} do
        onyx("SetData", source, key, value)
    end
    return true, true
end)

-- ---------------------------------------------------------------- what a script brings
-- The lists changed. Scripts hear it once, a moment later, however many things were added.
local telling = false
local function listsChanged()
    if not telling then
        telling = true
        set_timeout(0, function()
            telling = false
            Core.syncAll()
            Core.toGames("items")
        end)
    end
end

local MANY = 1000000 -- in one slot: as the inventory has it for its own cash
methods["registry.item"] = function(_, name, def)
    if type(name) ~= "string" or type(def) ~= "table" then
        return false, "invalid_item"
    end
    -- With XEL any number of an item goes in one slot, unless its script says stack = false.
    local stack = def.stack == false and 1 or type(def.stack) == "number" and def.stack or MANY
    local ok, why = call(INVENTORY, "registerItem", name, {
        label = def.label, weight = def.weight, stack = stack, info = def.description, fallback = true,
    })
    if not ok then
        return false, why == nil and "no_inventory" or "invalid_item"
    end
    listsChanged()
    return true, true
end

-- One answer for each item, whichever scripts want to hear of it: they all do.
local usable = {}
methods["registry.usable"] = function(_, name)
    if type(name) ~= "string" then
        return false, "invalid_item"
    end
    local ok, why = call(INVENTORY, "onUse", name, function(source, item)
        if mirrors[source] and type(item) == "table" then
            emit("xel:itemUsed", source, { name = name, slot = item.slot, count = item.count or 1, metadata = item.metadata or {} })
        end
    end)
    if not ok then
        return false, why == nil and "no_inventory" or "unknown_item"
    end
    usable[name] = true
    return true, true
end

-- ---------------------------------------------------------------- places
local function shaped(place)
    place.ownLabel, place.marked = place.sign, true
    return place
end

local function used(source, place, how)
    if mirrors[source] then
        emit(how == "aim" and "xel:placeAimed" or "xel:placeUsed", source, shaped(place))
    end
end

-- What /place asks for a kind. XEL scripts give a name and a few words for each
-- ({ stock = "what it sells" }), Onyx wants a list. In the order of the names: a script
-- says them in none. A name Onyx would refuse the whole kind for is left out. "step" is the
-- turn of a place on a way, for every XEL script: a number (1.5 goes between 1 and 2), and the
-- next one is filled in.
local OWN = { name = true, sign = true, radius = true }
-- The help under a field: Onyx shows 80 letters. A longer line ends at a whole word, and says
-- with its last sign that there is more.
local HELP = 80
local function help(words)
    if type(words) ~= "string" then
        return nil
    end
    if (utf8.len(words) or #words) <= HELP then
        return words
    end
    local cut = string.sub(words, 1, (utf8.offset(words, HELP - 1) or HELP - 1) - 1)
    cut = string.match(cut, "^(.*%S)%s+%S*$") or cut
    return (string.gsub(cut, "[,;:]$", "")) .. " …"
end
local function asked(fields)
    if type(fields) ~= "table" or #fields > 0 then
        return fields
    end
    local list = {}
    for name, words in fields do
        if type(name) == "string" and #name <= 40 and string.match(name, "^[%w_-]+$") and not OWN[name] then
            local turn = name == "step"
            table.insert(list, {
                name = name,
                label = name,
                placeholder = help(words),
                type = turn and "number" or nil,
                count = turn or nil,
                decimals = turn or nil,
            })
        end
    end
    table.sort(list, function(a, b)
        return a.name < b.name
    end)
    return list
end

methods["place.type"] = function(ask, kind, def)
    if type(def) ~= "table" then
        return false, "invalid_place"
    end
    local mine = table.clone(def)
    mine.by, mine.aim = ask.script, def.ped ~= nil
    -- A kind of a job that is open to everybody all the same, such as a dealership: on Onyx
    -- a kind with a list of jobs is for those jobs alone.
    if def.public == true then
        mine.jobs = nil
    end
    mine.fields = asked(def.fields)
    return yes(call("onyx_ui", "RegisterPlace", kind, mine, used))
end

methods["place.add"] = function(_, def)
    if type(def) ~= "table" then
        return false, "invalid_place"
    end
    local place, why = call("onyx_ui", "AddPlace", {
        type = def.type, name = def.name, sign = def.label, x = def.x, y = def.y, z = def.z, heading = def.heading, data = def.data,
    })
    if not place then
        return false, word(why, PLACE)
    end
    return true, shaped(place)
end

methods["place.remove"] = function(_, id)
    return yes(call("onyx_ui", "RemovePlace", id))
end

methods["place.list"] = function(_, kind)
    local list = call("onyx_ui", "GetPlaces", kind) or {}
    for _, place in list do
        shaped(place)
    end
    return true, list
end

methods["place.pose"] = function(_, id, act)
    local ok, why = call("onyx_ui", "PosePlace", id, act or "stand")
    return yes(ok, why, { bad_value = "unknown_pose" })
end

-- ---------------------------------------------------------------- what a job can do
-- A line for the job menu of XEL, which Onyx doesn't have yet. The console says so, once, and
-- the script hears yes: told no, its kit prints an error at every start, and nothing of the
-- rest of the script depends on it.
methods["action.register"] = function(ask)
    cant(ask, "action.register")
    return true, true
end

methods["action.remove"] = function()
    return true, true
end

-- ---------------------------------------------------------------- the door
local function own(name)
    return table.find(Config.own, name) ~= nil
end

provide("rpc", function(resource, id, method, ...)
    local script = invoking()
    if type(script) ~= "string" or script ~= resource or not scripts[script] or type(method) ~= "string" then
        return nil
    elseif type(id) ~= "string" and type(id) ~= "number" or #tostring(id) > 40 then
        return nil
    elseif not Core.ready then
        return "done", {}, false, "not_ready"
    end
    local ask = { script = script, touched = {} }
    local fn = methods[method]
    local out
    if fn then
        out = table.pack(pcall(fn, ask, ...))
        if not out[1] then
            print(`[onyx] {script} asked for {method} and that went wrong: {out[2]}`)
            out = table.pack(true, false, "failed")
        end
    else
        out = table.pack(true, cant(ask, method))
    end
    -- What it changed, so the script reads the new state straight after its call.
    local changes = {}
    for source, keys in ask.touched do
        for key in keys do
            local change = Core.refresh(source, key, ask.reason)
            if change then
                table.insert(changes, change)
            end
        end
    end
    return "done", changes, table.unpack(out, 2, out.n)
end)

-- Asked by a script whose call got no answer: is one on its way? Never, here. Scripts that
-- speak to Onyx themselves ask this to find XEL, and must hear nothing at all.
provide("rpc.resend", function(resource)
    local script = invoking()
    if type(script) ~= "string" or script ~= resource or own(script) then
        return nil
    end
    return false
end)
