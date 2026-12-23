-- The player's game always holds the cash and the bank of their character. FasterMP's own
-- `wallet` resource sets them, and tells us what the game did with them: a store, a pump,
-- an ATM. We book that, or send the money as it was, which undoes it.
--
-- What a game says is a claim. A lie can't make money here: less in all is a spend, the same
-- is a move, and more is refused unless the owner turned that on. An item from the list is only
-- handed over for money that was booked just before, and each dollar of it counts once.
-- Created by BlckPhantom
local MOST = 999999999   -- what the game can count to
local SETTLE = 3         -- seconds after a character was picked: a late report is of the one before
local PAID = 15          -- seconds in which paid money can be matched with a thing
local WAIT = 6           -- seconds in which the money for a thing can still come in
local HOUR = 3600
local QUIET = 60000      -- ms until we say that the wallet script is missing

local function whole(n)
    return type(n) == "number" and n % 1 == 0 and math.abs(n) <= MOST
end

local function goodCode(code)
    return type(code) == "string" and string.match(code, "^%x%x%x%x%x%x%x%x$") ~= nil
end

-- ----------------------------------------------------------- the settings
local wanted, prices = {}, {}   -- [code] = { item, price }, [code] = price

local function check()
    for code, entry in Config.items do
        if not goodCode(code) then
            error(`onyx_stores/config.luau: "{code}" isn't a code of the game, those have 8 letters a-f and digits`)
        elseif type(entry) ~= "table" or type(entry.item) ~= "string" then
            error(`onyx_stores/config.luau: {code} needs an item, such as item = "water"`)
        elseif not whole(entry.price) or entry.price < 1 then
            error(`onyx_stores/config.luau: the price of {code} must be a whole number, 1 or more`)
        end
        code = string.lower(code)
        if wanted[code] then
            error(`onyx_stores/config.luau: {code} is there twice`)
        end
        wanted[code] = { item = entry.item, price = entry.price }
        prices[code] = entry.price
    end
    local earn = Config.earn
    for name, n in { most = Config.most, cash_shown = Config.cash_shown, once = earn.once, hour = earn.hour } do
        if not whole(n) or n < 1 then
            error(`onyx_stores/config.luau: {name} must be a whole number, 1 or more`)
        end
    end
end
check()

-- ------------------------------------------------------------- the money
-- Those here: [source] = { settled, sent,
--   paid = { { cash, bank, till }, ... },      booked just now, for things from the list
--   claims = { { code, count, till }, ... } }  taken out of the game's bag, not paid for yet
local here = {}
local earned = {}   -- [player's id] = { since, sum }

local function state(source)
    local s = here[source]
    if not s then
        s = { settled = 0, paid = {}, claims = {} }
        here[source] = s
    end
    return s
end

local told = false

-- Their money, or nil: the game has a cash and a bank, so Onyx needs both.
local function moneyOf(p)
    local money = p:GetMoney()
    if money and not (money.cash and money.bank) then
        if not told then
            told = true
            print("onyx_stores needs the accounts cash and bank in onyx/config. Without them it does nothing.")
        end
        return nil
    end
    return money
end

-- The game is set to what they have. Nothing for who has no character now.
-- `always`: also when it is what we sent last, because the game has something else.
local function send(source, always)
    if not Onyx.KeepsMoney() or not player(source) then
        return
    end
    local p = Onyx.GetPlayer(source)
    local money = { cash = 0, bank = 0 }
    if p then
        money = moneyOf(p)
        if not money then
            return
        end
    end
    local cash = math.min(money.cash, Config.cash_shown)
    local bank = math.min(money.bank, MOST)
    local s, now_ = state(source), `{cash} {bank}`
    if always or s.sent ~= now_ then
        s.sent = now_
        net.emit(source, "wallet:accounts", { cash = cash, bank = bank })
    end
end

local function log(source, text)
    Onyx.Log("stores", text, source)
end

-- May the game pay this out? Counted for the player, so another character doesn't help.
local function mayEarn(p, amount)
    local earn = Config.earn
    if earn.on ~= true or amount > earn.once then
        return false
    end
    local e = earned[p.id]
    if not e or now() - e.since >= HOUR then
        e = { since = now(), sum = 0 }
        earned[p.id] = e
    end
    if e.sum + amount > earn.hour then
        return false
    end
    e.sum += amount
    return true
end

-- Books what the game did. Gives true, or false and why.
local function book(p, cash, bank, what)
    local total = cash + bank
    local have = moneyOf(p)
    if not have then
        return false, "loading"
    end
    if total < 0 then
        -- What one side is short of comes from the other.
        local short = math.min(0, have.cash + cash)
        cash -= short
        bank += short
        short = math.min(0, have.bank + bank)
        bank -= short
        cash += short
    elseif total > 0 and not mayEarn(p, total) then
        return false, "the game doesn't pay out here"
    end
    local reason = if total > 0 then "Paid out by the game"
        elseif total == 0 then "ATM"
        elseif what == "Fuel" then "Fuel"
        else "Paid in the game"
    local ok, why = p:ChangeMoney({ cash = cash, bank = bank }, reason)
    if not ok then
        return false, why
    end
    if total < 0 then
        local fromBank = math.min(math.max(0, -bank), -total)
        table.insert(state(p.source).paid, { cash = -total - fromBank, bank = fromBank, till = now() + PAID })
    end
    return true
end

-- ------------------------------------------------------------- the items
-- Takes `price` out of what was paid just now, or nothing at all. Gives where it came from.
local function usePaid(s, price)
    local sum = 0
    for i = #s.paid, 1, -1 do
        local paid = s.paid[i]
        if now() > paid.till or paid.cash + paid.bank <= 0 then
            table.remove(s.paid, i)
        else
            sum += paid.cash + paid.bank
        end
    end
    if sum < price then
        return nil
    end
    local from = { cash = 0, bank = 0 }
    for _, paid in s.paid do
        for _, account in { "cash", "bank" } do
            local part = math.min(price, paid[account])
            paid[account] -= part
            from[account] += part
            price -= part
        end
    end
    return from
end

-- Back into the game's own bag. It only tells them about their own game.
local function giveBack(source, claims)
    for _, claim in claims do
        net.emit(source, "onyx_stores:back", claim.code, claim.count)
    end
end

-- Hands over what is paid for, and gives back to the game what nobody paid for in time.
local function handOver(source)
    local s = here[source]
    if not s or #s.claims == 0 then
        return
    end
    local p = Onyx.GetPlayer(source)
    local claims, open = s.claims, {}
    s.claims = {}
    if not p then
        return giveBack(source, claims)
    end
    for _, claim in claims do
        local entry = wanted[claim.code]
        local price = entry.price * claim.count
        local from = usePaid(s, price)
        if from then
            local ok, why = p:AddItem(entry.item, claim.count, "Bought in a store")
            if not ok then
                local back, no = p:ChangeMoney(from, "Money back, not handed over")
                log(source, `{claim.count} {entry.item} for ${price} not handed over: {why}. Money back: {back and "yes" or no}`)
                notice(source, back and `You can't carry that. You got your ${price} back.` or "That went wrong. Tell the staff.")
            end
        elseif now() >= claim.till then
            log(source, `{claim.count} {entry.item} left in the game's bag: ${price} was not paid`)
            giveBack(source, { claim })
        else
            table.insert(open, claim)
        end
    end
    s.claims = open
end

-- What the game may take out of its own bag: only what the inventory can hold now.
local listed, listedText = {}, nil

local function makeList()
    local list, text = {}, {}
    if Onyx.KeepsMoney() then
        for code, entry in wanted do
            if Onyx.GetItem(entry.item) then
                list[code] = true
                table.insert(text, code)
            end
        end
    end
    table.sort(text)
    listed = list
    return table.concat(text, " ")
end

-- ------------------------------------------------- what the games tell us
local wallet, waiting = false, false   -- has any game's wallet said hello, and do we wait for it

local function onHello(source)
    wallet = true
    if Onyx.KeepsMoney() then
        send(source, true)
        net.emit(source, "wallet:prices", prices)
    end
end

local function onGame(source, cash, bank, what)
    if not Onyx.KeepsMoney() then
        return
    end
    local p = Onyx.GetPlayer(source)
    if not p or now() < state(source).settled or not whole(cash) or not whole(bank) then
        return send(source, true)
    end
    if cash ~= 0 or bank ~= 0 then
        local ok, why = book(p, cash, bank, what)
        if not ok then
            log(source, `Refused: cash {cash}, bank {bank}: {why}`)
        end
        handOver(source)
    end
    send(source, true)
end

local function onBought(source, code, count)
    if not goodCode(code) or not whole(count) or count < 1 then
        return
    end
    code = string.lower(code)
    local s = state(source)
    local claim = { code = code, count = count, till = now() + WAIT }
    if not listed[code] or count > Config.most or #s.claims >= 20 or not Onyx.GetPlayer(source) then
        return giveBack(source, { claim })
    end
    table.insert(s.claims, claim)
    handOver(source)
end

net.on("wallet:hello", onHello)
net.limit("wallet:hello", 2, 10000)
net.on("wallet:game", onGame)
net.limit("wallet:game", 30, 10000)
net.on("wallet:stuck", function(source)
    log(source, "Their game doesn't take the bank's money. It is right again when they rejoin")
end)
net.limit("wallet:stuck", 2, 60000)
net.on("wallet:prices_changed", function(source)
    log(source, "Something in their game changed the prices of the stores. They are set right again")
end)
net.limit("wallet:prices_changed", 1, 60000)
net.on("onyx_stores:bought", onBought)
net.limit("onyx_stores:bought", 20, 10000)
net.on("onyx_stores:hello", function(source)
    net.emit(source, "onyx_stores:list", listed)
    if not wallet and not waiting then
        waiting = true
        set_timeout(QUIET, function()
            if not wallet then
                print("onyx_stores hears nothing from FasterMP's own script `wallet`, so the money in the game isn't Onyx's. Is it in resources, and started? See Onyx's README.")
            end
        end)
    end
end)
net.limit("onyx_stores:hello", 3, 10000)

-- ----------------------------------------------------- who comes and goes
local function forget(source)
    if here[source] then
        giveBack(source, here[source].claims)
        here[source] = nil
    end
end

local function fresh(source)
    forget(source)
    state(source).settled = now() + SETTLE
    send(source, true)
end

Onyx.OnPlayerLoaded(function(p)
    fresh(p.source)
end)
Onyx.OnChoosing(function(source)
    if table.find(Onyx.GetChoosing(), source) then
        forget(source)
        send(source, true)
    end
end)
Onyx.OnPlayerReturned(function(p)
    send(p.source, true)
end)
Onyx.OnMoneyChanged(function(source)
    if type(source) == "number" and here[source] then
        send(source)
    end
end)
on("player_left", function(p)
    if type(p) == "table" and p.id then
        here[p.id] = nil
    end
end)

local function allowed()
    Onyx.IsAllowed("money")
    Onyx.IsAllowed("items")
    if Onyx.KeepsMoney() then
        net.emit(-1, "wallet:prices", prices)
    end
end
on("resource_started", allowed)
on("onyx:ready", allowed)

set_interval(1000, function()
    for source in table.clone(here) do
        handOver(source)
    end
end)

set_interval(3000, function()   -- the inventory can come and go
    local text = makeList()
    if text ~= listedText then
        listedText = text
        net.emit(-1, "onyx_stores:list", listed)
    end
end)

-- ----------------------------------------------------- finding the codes
local watching = {}   -- [source] = true, for staff who typed /bought

register_command("bought", function(source)
    if source == 0 then
        return print("This one is for the game: type /bought there, then buy something.")
    elseif not Onyx.IsStaff(source, Config.staff) then
        return notice(source, "You can't use that.")
    end
    watching[source] = not watching[source] or nil
    net.emit(source, "onyx_stores:watch", watching[source] == true)
    notice(source, watching[source] and "Buy something now, one thing at a time. /bought again stops it."
        or "No longer looking at what you buy.")
end, { help = "Staff: show the code of what you buy in a store" })

-- Only for the console, so the line can be copied into config.luau.
net.on("onyx_stores:found", function(source, code, count, price)
    if not watching[source] or not Onyx.IsStaff(source, Config.staff) or not goodCode(code) or not whole(count) then
        return
    end
    code = string.lower(code)
    local entry = wanted[code]
    local cost = if whole(price) and price >= 1 then price else 1
    print(`bought: ["{code}"] = \{ item = "{entry and entry.item or "NAME"}", price = {entry and entry.price or cost} },   -- {count} of it`)
end)
net.limit("onyx_stores:found", 20, 10000)

on("player_left", function(p)
    if type(p) == "table" and p.id then
        watching[p.id] = nil
    end
end)
