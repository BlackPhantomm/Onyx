-- The game puts what you buy in its own bag. This looks for it right after you paid,
-- takes it out, and tells the server, which hands it over in the inventory if the money
-- was really booked. Nothing here decides anything.
-- Created by BlckPhantom
local EVERY = 3    -- seconds between two looks at the bag. One costs about 4 ms
local AFTER = 3    -- seconds to look for what was bought, after money went

local listed, watching = {}, false
local before, last = nil, nil    -- the bag as it was: before the last look, and at it
local base, till = nil, 0        -- while something may have been bought: the bag before that
local looked = 0
local found = {}                 -- while watching: [code] = how many

local function bag()
    local rows = items.list(0)
    if not rows then
        return nil
    end
    local all = {}
    for _, row in rows do
        all[row.item] = (all[row.item] or 0) + row.n
    end
    return all
end

local function forget()
    before, last, base, found = nil, nil, nil, {}
end

local function look()
    local all = bag()
    if not all then
        return forget()   -- out of free roam
    end
    for code, n in all do
        local more = n - (base[code] or 0)
        if more > 0 then
            if watching and (found[code] or 0) < more then
                found[code] = more
            end
            if listed[code] then
                local taken = items.take(code, more)
                if type(taken) == "number" and taken > 0 then
                    net.emit("onyx_stores:bought", code, taken)
                end
            end
        end
    end
end

local function tell()
    for code, n in found do
        local price = shop.price_of(code)
        ui.notify(`{code}: {n} of it{price and `, ${price}` or ""}`, 10000)
        net.emit("onyx_stores:found", code, n, price)
    end
    found = {}
end

local function tick()
    if not watching and not next(listed) then
        return forget()
    end
    if base then
        look()
        if base and now() >= till then
            tell()
            forget()
            last, looked = bag(), now()
        end
    elseif now() - looked >= EVERY then
        before, last, looked = last, bag(), now()
        if not last then
            before = nil
        end
    end
end
set_interval(500, tick)

on("money_changed", function(is, was)
    if not was or is.cash + is.bank >= was.cash + was.bank then
        return
    end
    -- The thing can be in the bag before the money is gone, so the older look counts.
    base = base or before or last
    if base then
        till = now() + AFTER
    end
end)

net.on("onyx_stores:list", function(list)
    listed = type(list) == "table" and list or {}
end)

net.on("onyx_stores:watch", function(on_)
    watching, found = on_ == true, {}
end)

-- It wasn't paid for, so it isn't ours: back in the game's own bag.
net.on("onyx_stores:back", function(code, count)
    if type(code) ~= "string" or type(count) ~= "number" then
        return
    end
    local all = bag()
    if all then
        items.set(code, (all[code] or 0) + count)
        for _, was in { before or false, last or false, base or false } do
            if was then
                was[code] = (was[code] or 0) + count
            end
        end
    end
end)

net.emit("onyx_stores:hello")
