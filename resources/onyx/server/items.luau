-- Items. Phantom Inventory keeps them: it knows the characters, saves the things and
-- shows them. Onyx passes on what scripts ask, once they are allowed to, and logs it.
Items = {}

local INVENTORY = "phantominventory"
-- Its reasons (and XEL's, which it passes on) that Onyx has a word of its own for.
local WHY = {
    unknown_item = "no_such_item", bad_item = "bad_item", no_player = "loading",
    not_enough_items = "missing",
}

local function ask(name, ...)
    local ready = call(INVENTORY, "isReady")
    if ready == nil then
        return nil, "no_inventory"
    elseif not ready then
        return nil, "loading"
    end
    local result, why = call(INVENTORY, name, ...)
    if result == nil then
        return nil, WHY[why] or why
    end
    return result
end

-- What of the item, and how many: nil and why when that can't be.
local function check(name, count)
    if type(name) ~= "string" then
        return nil, "bad_item"
    elseif name == "cash" then
        return nil, "use_money"   -- or a script that may not change money could
    elseif not Core.goodAmount(count) then
        return nil, "bad_count"
    end
    return true
end

local function log(record, sign, count, name, reason, script)
    local item = ask("getItem", name)
    reason = type(reason) == "string" and reason ~= "" and string.sub(reason, 1, 100) or "no reason given"
    Log.add("items", `{sign}{count} {item and item.label or name}: {reason}`, { source = record.source, script = script })
end

function Items.list(record)
    return ask("getItems", record.source)
end

function Items.count(record, name)
    return ask("countItem", record.source, name)
end

function Items.has(record, name, count)
    return ask("hasItem", record.source, name, count)
end

function Items.canCarry(record, name, count)
    return ask("canCarry", record.source, name, count)
end

-- { name, label, weight, stack, ... }, or nil and why.
function Items.get(name)
    local item, why = ask("getItem", name)
    if not item then
        return nil, why or "no_such_item"
    end
    return item
end

-- Every item: { [name] = label }.
function Items.all()
    return ask("listItems")
end

local function change(call_, sign)
    return function(record, name, count, reason, metadata, script)
        count = if count == nil then 1 else count
        local ok, why = check(name, count)
        if not ok then
            return nil, why
        end
        ok, why = ask(call_, record.source, name, count, metadata)
        if not ok then
            return nil, why
        end
        log(record, sign, count, name, reason, script)
        return true
    end
end

Items.add = change("addItem", "+")
Items.remove = change("removeItem", "-")

-- Can `by` go on, or with a minus come off, this account? For a script that may change money.
local function canPay(record, account, by, script)
    if not Access.allows(script, "money") then
        return nil, "not_allowed"
    elseif Xel.check() then
        return nil, "xel_keeps_it"
    end
    local now, no = Money.get(record, account)
    if type(now) ~= "number" then
        return nil, no or "no_such_account"
    elseif now + by < 0 then
        return nil, "not_enough"
    elseif now + by > Core.LIMITS.money then
        return nil, "too_much"
    end
    return true
end

-- What both halves of a trade need. `by` is what happens to the account.
local function canTrade(record, name, count, account, price, by, script)
    if not Access.allows(script, "money") then
        return nil, "not_allowed"
    end
    local ok, why = check(name, count)
    if not ok then
        return nil, why
    elseif not Core.goodAmount(price) then
        return nil, "bad_amount"
    end
    return canPay(record, account, by, script)
end

-- `price` is for all of them. The items go first, because that is the half that can be
-- refused: the money was looked at just before, and nothing runs in between.
function Items.buy(record, name, count, account, price, reason, metadata, script)
    local ok, why = canTrade(record, name, count, account, price, -(tonumber(price) or 0), script)
    if not ok then
        return nil, why
    end
    ok, why = Items.add(record, name, count, reason, metadata, script)
    if not ok then
        return nil, why
    end
    return Money.remove(record, account, price, reason, script)
end

function Items.sell(record, name, count, account, price, reason, metadata, script)
    local ok, why = canTrade(record, name, count, account, price, tonumber(price) or 0, script)
    if not ok then
        return nil, why
    end
    ok, why = Items.remove(record, name, count, reason, metadata, script)
    if not ok then
        return nil, why
    end
    return Money.add(record, account, price, reason, script)
end

-- Up to 50 { name, count, metadata }, or nil and why.
local function lines(list)
    if list == nil then
        return {}
    elseif type(list) ~= "table" or #list > 50 then
        return nil, "bad_value"
    end
    local clean = {}
    for i, line in list do
        if type(i) ~= "number" or type(line) ~= "table" then
            return nil, "bad_value"
        end
        local ok, why = check(line.name, line.count)
        if not ok then
            return nil, why
        end
        table.insert(clean, { name = line.name, count = line.count, metadata = line.metadata })
    end
    return clean
end

-- Items and money in one go. The items go first here too, see Items.buy.
function Items.exchange(record, deal, reason, script)
    if type(deal) ~= "table" then
        return nil, "bad_value"
    end
    local take, why = lines(deal.take)
    if not take then
        return nil, why
    end
    local give, no = lines(deal.give)
    if not give then
        return nil, no
    end
    local by, account = deal.money or 0, deal.account or "cash"
    if type(by) ~= "number" or by ~= 0 and not Core.goodAmount(math.abs(by)) then
        return nil, "bad_amount"
    elseif #take + #give == 0 and by == 0 then
        return nil, "bad_value"
    elseif #take + #give > 0 and not Access.allows(script, "items") then
        return nil, "not_allowed"
    end
    if by ~= 0 then
        local ok, refused = canPay(record, account, by, script)
        if not ok then
            return nil, refused
        end
    end
    if #take + #give > 0 then
        local ok, refused = ask("exchange", record.source, take, give)
        if not ok then
            return nil, refused
        end
        for _, line in take do
            log(record, "-", line.count, line.name, reason, script)
        end
        for _, line in give do
            log(record, "+", line.count, line.name, reason, script)
        end
    end
    if by ~= 0 then
        local pay = by < 0 and Money.remove or Money.add
        local now, refused = pay(record, account, math.abs(by), reason, script)
        if not now then
            return nil, refused
        end
    end
    return true
end
