-- Money. Whole dollars, never below 0. Every change is checked and made in one go,
-- with nothing in between, and logged.
Money = {}

function Money.check()
    if type(Config.accounts) ~= "table" or #Config.accounts == 0 then
        error("config/money.luau: Config.accounts needs at least one account")
    end
    local names = {}
    for i, account in Config.accounts do
        local start = type(account) == "table" and (account.start or 0)
        if not start or not Core.goodKey(account.name) or names[account.name] then
            error(`config/money.luau: account {i} needs a name of its own`)
        end
        if start ~= 0 and not Core.goodAmount(start) then
            error(`config/money.luau: "start" of {account.name} must be a whole number, 0 or more`)
        end
        names[account.name] = true
    end
    Money.names = names
    if Config.pay.enabled and not names[Config.pay.account] then
        error(`config/jobs.luau: the pay goes to "{Config.pay.account}", which is not an account`)
    end
end

-- A player who was just loaded.
function Money.setup(record)
    if Xel.here then
        -- Keep what Onyx had saved, but show it to nobody.
        local entry = record.data.money
        if entry and entry.sync ~= "server" then
            Data.setOwn(record, "money", entry.v, { sync = "server" })
        end
        return
    end
    local entry = record.data.money
    local before = entry and entry.v
    local money = before and table.clone(before) or {}
    for _, account in Config.accounts do
        if money[account.name] == nil then
            money[account.name] = (not before and record.row) and account.start or 0
        end
    end
    Data.setOwn(record, "money", money, { sync = "owner", save = true })
end

function Money.get(record, account)
    local all
    if Xel.check() then
        local p, why = Xel.player(record.source)
        if not p then
            return nil, why
        end
        all = p.money
    else
        all = record.data.money.v
    end
    if account == nil then
        return all
    end
    if all[account] == nil then
        return nil, "no_such_account"
    end
    return all[account]
end

local function clean(reason)
    return type(reason) == "string" and reason ~= "" and string.sub(reason, 1, 100) or "no reason given"
end

Money.clean = clean

-- changes: { { record, account, by }, ... }. All of them, or none. `also` writes the
-- other side of a payment (a company's account): it runs when nothing can be refused
-- any more, and before any script hears of the change.
local function apply(changes, reason, script, also)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    reason = clean(reason)
    local after = {}   -- [record] = its money when this is done
    for _, change in changes do
        local record, account, by = change[1], change[2], change[3]
        if not Money.names[account] then
            return nil, "no_such_account"
        end
        after[record] = after[record] or table.clone(record.data.money.v)
        local now = after[record][account] + by
        if now < 0 then
            return nil, "not_enough"
        elseif now > Core.LIMITS.money then
            return nil, "too_much"
        end
        after[record][account] = now
        change.now = now
    end
    for record, money in after do
        Data.setOwn(record, "money", money)
    end
    if also then
        also()
    end
    for _, change in changes do
        local record, account, by, now = change[1], change[2], change[3], change.now
        if by ~= 0 then
            local sign = by > 0 and "+" or ""
            Log.add("money", `{sign}{Core.dollars(by)} {account}, now {Core.dollars(now)}: {reason}`,
                { source = record.source, script = script })
            emit("onyx:moneyChanged", record.source, account, now, by, reason)
        end
    end
    return changes[1].now
end

-- `also` is only for Onyx's own files: the functions scripts call never pass it on.
function Money.add(record, account, amount, reason, script, also)
    if not Core.goodAmount(amount) then
        return nil, "bad_amount"
    end
    return apply({ { record, account, amount } }, reason, script, also)
end

function Money.remove(record, account, amount, reason, script, also)
    if not Core.goodAmount(amount) then
        return nil, "bad_amount"
    end
    return apply({ { record, account, -amount } }, reason, script, also)
end

function Money.set(record, account, amount, reason, script)
    if amount ~= 0 and not Core.goodAmount(amount) then
        return nil, "bad_amount"
    end
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    if not Money.names[account] then
        return nil, "no_such_account"
    end
    return apply({ { record, account, amount - record.data.money.v[account] } }, reason, script)
end

function Money.move(record, from, to, amount, reason, script)
    if not Core.goodAmount(amount) then
        return nil, "bad_amount"
    end
    if from == to then
        return nil, "same_account"
    end
    return apply({ { record, from, -amount }, { record, to, amount } }, reason, script)
end

-- Several accounts of one player at once: { cash = -5, bank = -45 }. All, or none.
function Money.change(record, changes, reason, script)
    if type(changes) ~= "table" then
        return nil, "bad_amount"
    end
    local list, count = {}, 0
    for name, by in changes do
        if type(name) ~= "string" or not Money.names[name] then
            return nil, "no_such_account"
        elseif type(by) ~= "number" or by ~= 0 and not Core.goodAmount(math.abs(by)) then
            return nil, "bad_amount"
        end
        count += 1
    end
    for _, account in Config.accounts do   -- always in the same order, for the log
        local by = changes[account.name]
        if by and by ~= 0 then
            table.insert(list, { record, account.name, by })
        end
    end
    if count == 0 or #list == 0 then
        return nil, "bad_amount"
    end
    local ok, why = apply(list, reason, script)
    if not ok then
        return nil, why
    end
    return table.clone(record.data.money.v)
end

function Money.transfer(record, other, account, amount, reason, script)
    if not Core.goodAmount(amount) then
        return nil, "bad_amount"
    end
    if record == other then
        return nil, "same_player"
    end
    return apply({ { record, account, -amount }, { other, account, amount } }, reason, script, function()
        Store.together(record)
        Store.together(other)
    end)
end
