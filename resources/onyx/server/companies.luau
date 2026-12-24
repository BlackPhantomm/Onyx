-- Company accounts: the money of a job, shared by everybody in it. A job has one when
-- its file says `account = true`. Whole dollars, never below 0, and every change is
-- checked first and then made in one go, like a player's money.
Companies = {
    balance = {},   -- [name] = dollars. Also of jobs that are off now: nothing is lost.
}

local MOST_TOLD = 20
local told = {}   -- [script] = { count = n, [name] = true }

-- Is it a job with an account, as the jobs are right now? If not, whoever runs the
-- server reads once which script wanted which account.
local function known(name, script)
    if Core.goodKey(name) and Jobs.byName[name] and Jobs.byName[name].account then
        return true
    end
    script = script or "onyx"
    local shown = string.gsub(string.sub(tostring(name), 1, Core.LIMITS.key), "[^%w_%.%-]", "?")
    local mine = told[script] or { count = 0 }
    told[script] = mine
    if not mine[shown] and mine.count < MOST_TOLD then
        mine[shown] = true
        mine.count += 1
        Core.say(`{script} asked for the company account "{shown}", and no job has one by that name. To give a job an account, write account = true on that job in its file in resources/onyx/jobs.`)
    end
    return nil, "no_such_company"
end

-- What the database had. A balance that can't be right is said, and nothing starts.
function Companies.load(rows)
    for _, row in rows do
        local n = row.balance
        if type(row.name) ~= "string" or type(n) ~= "number" or n % 1 ~= 0 or n < 0 or n > Core.LIMITS.money then
            return nil, `the company account "{tostring(row.name)}" holds {tostring(n)} in the table "companies". It must be a whole number from 0 to 1000000000000: put that right and start again.`
        end
        Companies.balance[row.name] = n
    end
    return true
end

-- Only writes. Everything was checked before.
local function write(name, by)
    local now = (Companies.balance[name] or 0) + by
    Companies.balance[name] = now
    Store.companyChanged(name)
    return now
end

-- The log line and the event, when both sides of a payment are written.
local function tell(name, by, now, reason, script, source)
    Log.add("money", `{by > 0 and "+" or ""}{Core.dollars(by)} company {name}, now {Core.dollars(now)}: {reason}`,
        { source = source, script = script })
    emit("onyx:companyMoneyChanged", name, now, by, reason, source)
end

-- Can this much go in (by > 0) or out (by < 0)? Gives the balance now, or nil and why.
local function room(name, amount, by, script)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    local ok, why = known(name, script)
    if not ok then
        return nil, why
    end
    if not Core.goodAmount(amount) then
        return nil, "bad_amount"
    end
    local now = (Companies.balance[name] or 0) + by * amount
    if now < 0 then
        return nil, "not_enough"
    elseif now > Core.LIMITS.money then
        return nil, "too_much"
    end
    return now
end

function Companies.get(name, script)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    local ok, why = known(name, script)
    if not ok then
        return nil, why
    end
    return Companies.balance[name] or 0
end

local function change(name, amount, by, reason, script)
    local ok, why = room(name, amount, by, script)
    if not ok then
        return nil, why
    end
    reason = Money.clean(reason)
    local now = write(name, by * amount)
    tell(name, by * amount, now, reason, script)
    return now
end

function Companies.add(name, amount, reason, script)
    return change(name, amount, 1, reason, script)
end

function Companies.remove(name, amount, reason, script)
    return change(name, amount, -1, reason, script)
end

-- Between a player and a company. The company's side is checked first, then the
-- player's, and only then are both written, with nothing in between: no script hears
-- of one side before the other is done. `by` is 1 when the company gets the money.
local function between(record, name, account, amount, by, reason, script)
    local ok, why = room(name, amount, by, script)
    if not ok then
        return nil, why
    end
    reason = Money.clean(reason)
    local company
    local player = by > 0 and Money.remove or Money.add
    local now, refused = player(record, account, amount, reason, script, function()
        company = write(name, by * amount)
        Store.together(record)
    end)
    if not now then
        return nil, refused
    end
    tell(name, by * amount, company, reason, script, record.source)
    return now, company
end

-- From a player's account to the company. Gives what the player has left there, and
-- what the company has now.
function Companies.pay(record, name, account, amount, reason, script)
    return between(record, name, account, amount, 1, reason, script)
end

-- From the company to a player.
function Companies.payOut(record, name, account, amount, reason, script)
    return between(record, name, account, amount, -1, reason, script)
end
