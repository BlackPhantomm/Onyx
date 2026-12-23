-- What My cars shows, what its buttons do, and the same by chat.
-- Created by BlckPhantom
Page = { open = {} }   -- [source] = { view = "cars", "garage" or "impound", garage = its id }

-- A short word at the bottom of the screen. tone is "ok", "warn" or "bad".
function Say(source, tone, text)
    net.emit(source, "onyx_cars:say", tone, text)
end

function Minutes(minutes)
    return `{minutes} minute{minutes == 1 and "" or "s"}`
end

-- The cars somebody can open, their own first: the numbers in chat go by this too.
function Page.list(source)
    local who, list = Owned.people[source], {}
    if who then
        for _, car in Owned.list do
            if car.owner ~= "" and Keys.can(source, car) then
                table.insert(list, car)
            end
        end
        table.sort(list, function(a, b)
            local mineA, mineB = a.owner == who.holder, b.owner == who.holder
            if mineA ~= mineB then
                return mineA
            end
            return a.id < b.id
        end)
    end
    return list
end

-- Where to go for it: the car, or the garage it is in. nil in the shop.
function Page.where(car)
    local garage = Garages.of(car)
    if garage then
        return Garages.person(garage)
    elseif car.state ~= "out" then
        return nil
    end
    local o = car.object and object(car.object)
    return o and o.pos or car.place
end

function Page.metres(source, car)
    local p, pos = player(source), Page.where(car)
    return p and p.pos and pos and math.floor(Owned.apart(p.pos, pos) + 0.5) or nil
end

-- One car as another script or the staff menu sees it.
function Page.view(car)
    local section, garage = Cars.sections[car.section], Garages.of(car)
    local shop = car.state == "wreck" or car.state == "tow"
    return {
        id = car.id, name = car.name, label = car.label, plate = car.plate, model = car.model,
        section = car.section, section_label = section and section.label or car.section,
        number = car.number > 0 and car.number or nil, count = Owned.count(car),
        owner = car.owner, owner_name = car.ownerName,
        state = car.state, locked = car.locked, object = car.object,
        since = car.state ~= "out" and car.since or nil,
        ready_in = shop and math.max(car.ready - os.time(), 0) or nil,
        garage = garage and garage.id, garage_name = garage and garage.name, tow_in = Garages.towIn(car),
    }
end

function Page.data(source)
    local cars, page = {}, Page.open[source] or { view = "cars" }
    local player, garage = Onyx.GetPlayer(source), Garages.list[page.garage or 0]
    for _, car in Page.list(source) do
        local view = Page.view(car)
        view.owner, view.model = nil, nil
        view.mine = Keys.owns(source, car)
        view.metres = Page.metres(source, car)
        view.takes = view.ready_in and car.ready - car.since or nil
        view.ready_at = view.ready_in and car.ready or nil
        view.fuel = car.look.fuel
        view.keys = {}
        if view.mine then
            for holder, key in car.keys do
                table.insert(view.keys, { holder = holder, name = key.name, since = key.since })
            end
            table.sort(view.keys, function(a, b)
                return a.since < b.since or (a.since == b.since and a.name < b.name)
            end)
        end
        table.insert(cars, view)
    end
    return {
        cars = cars, give = Config.give_distance, tow = Config.tow_minutes, now = os.time(),
        off = Owned.why(), view = page.view, garage = garage and { id = garage.id, name = garage.name },
        towing = Garages.active(), tow_after = Config.tow_after, price = Config.impound_price,
        cash = player and player:GetMoney("cash") or 0, bank = player and player:GetMoney("bank") or 0,
    }
end

function Page.refresh(source)
    if Page.open[source] then
        net.emit(source, "onyx_cars:data", Page.data(source))
    end
end

function Page.refreshAll()
    for source in Page.open do
        Page.refresh(source)
    end
end

-- ------------------------------------------------------------- the buttons

-- The car with this record number, when they may do that with it.
local function theirs(source, id, own)
    local car = type(id) == "number" and Owned.list[id]
    if not car or Owned.why() or not Keys.can(source, car) or (own and not Keys.owns(source, car)) then
        return nil
    end
    return car
end

local WORDS = {
    in_repair = "It is in the shop already.",
    in_garage = "It is in a garage.",
    impounded = "It is at the impound lot already.",
    not_driving = "Sit at the wheel of the car you want to put away.",
    no_key = "You don't have a key for this car.",
    not_on_spot = "Drive onto a garage spot first.",
    still_inside = "Get out of the car first.",
    spot_taken = "Something is parked on the spot. Move it first.",
    not_inside = "It isn't in there.",
    not_here = "Go to where the car is first.",
    not_yours = "Only the owner can get a car out of the impound lot.",
    not_enough = "You don't have enough money there.",
    bad_value = "Pay with cash or from the bank.",
    no_place = "There is no room for it right now. Try again in a moment.",
}

function Page.words(why)
    if why == "somebody_inside" then
        return "Someone else is still in the car."
    end
    return WORDS[why] or "That didn't work. Try again in a moment."
end

local acts = {}

function acts.near(source, data)
    local car = theirs(source, data.id, true)
    if car then
        net.emit(source, "onyx_cars:near", car.id, Keys.near(source, car))
    end
end

function acts.give(source, data)
    local car = theirs(source, data.id, true)
    if car and type(data.to) == "number" then
        Keys.give(source, car, data.to)
    end
end

function acts.take(source, data)
    local car = theirs(source, data.id, true)
    if car and type(data.holder) == "string" then
        Keys.takeBack(source, car, data.holder)
    end
end

function acts.back(source, data)
    local car = theirs(source, data.id)
    if car and not Keys.owns(source, car) then
        Keys.giveBack(source, car)
    end
end

function acts.tow(source, data)
    local car = theirs(source, data.id, true)
    if car then
        local ok, why = Owned.tow(car, source)
        if not ok then
            Say(source, "bad", why == "somebody_inside" and "Someone is in the car." or Page.words(why))
        end
    end
end

function acts.map(source, data)
    local car = theirs(source, data.id)
    local pos = car and Page.where(car)
    if pos then
        net.emit(source, "onyx_cars:map", pos.x, pos.y, pos.z)
    end
end

function acts.park(source)
    if Owned.why() then
        return
    end
    Garages.putAway(source, function(car, garage)
        if car then
            Say(source, "ok", `{car.label} put away in {garage.name}.`)
            Page.refresh(source)
        else
            Say(source, "bad", Page.words(garage))
        end
    end)
end

-- Both close the page: the car stands outside.
local function outside(source, car, ok, why, text)
    if not ok and why == "not_inside" and car.state == "out" and not Page.open[source] then
        return   -- the second click of a double click: it just came out
    elseif not ok then
        Say(source, "bad", Page.words(why))
        return Page.refresh(source)
    end
    Page.open[source] = nil
    net.emit(source, "onyx_cars:close")
    Say(source, "ok", text)
end

function acts.out(source, data)
    local car = theirs(source, data.id)
    if car then
        local ok, why = Garages.out(source, car)
        outside(source, car, ok, why, `Your {car.label} is outside.`)
    end
end

function acts.pay(source, data)
    local car = theirs(source, data.id, true)
    if car then
        local ok, why = Garages.pay(source, car, data.account)
        outside(source, car, ok, why, `You paid ${Config.impound_price}. Your {car.label} is outside.`)
    end
end

function acts.close(source)
    Page.open[source] = nil
end

function Page.act(source, name, data)
    local act = type(name) == "string" and rawget(acts, name)
    if act then
        act(source, type(data) == "table" and data or {})
    end
end

-- kind is "garage" or "impound" for somebody who stands at one.
function Page.show(source, kind)
    local why = Owned.why()
    if why == "xel_keeps_it" then
        return Say(source, "bad", "Owned cars are off while XEL is on this server.")
    elseif why or not Onyx.GetPlayer(source) then
        return Say(source, "bad", "Your cars aren't loaded yet. Try again in a moment.")
    end
    local garage = kind and Garages.at(source, kind)
    if kind and not garage then
        return
    end
    Page.open[source] = { view = kind or "cars", garage = garage and garage.id }
    net.emit(source, "onyx_cars:open", Page.data(source))
end

-- ------------------------------------------------------------- by chat

-- For a game without the page.
function Page.chat(source)
    local cars = Page.list(source)
    if #cars == 0 then
        return notice(source, "You don't own a car yet.")
    end
    for i, car in cars do
        local count, about = Owned.count(car), nil
        if car.state == "garage" then
            about = `in {Garages.of(car).name}`
        elseif car.state == "impound" then
            about = `impounded, ${Config.impound_price}`
        elseif car.state ~= "out" then
            about = `in repair, {math.ceil(math.max(car.ready - os.time(), 0) / 60)} min left`
        else
            about = car.locked and "locked" or "unlocked"
            local metres, tow = Page.metres(source, car), Garages.towIn(car)
            if metres then
                about ..= metres >= 1000 and string.format(", %.1f km away", metres / 1000) or `, {metres} m away`
            end
            if tow then
                about ..= `, towed in {math.ceil(tow / 60)} min`
            end
        end
        notice(source, `{i}  {car.label}  {car.plate}  {count and `{car.number} of {count}, ` or ""}{about}`)
    end
    notice(source, "/givekey 1 12   /takekey 1 12   /tow 1   /lock")
    if next(Garages.list) then
        notice(source, "/garage   /garage in   /garage out 2   /impound pay 3 cash   (standing at the garage or the lot)")
    end
end

local function numbered(source, args, own)
    local car = Page.list(source)[tonumber(args[1]) or 0]
    if not car or (own and not Keys.owns(source, car)) then
        notice(source, `You have no car with that number. /{Config.command ~= "" and Config.command or "lock"} shows them.`)
        return nil
    end
    return car
end

function Page.commands()
    if Config.command ~= "" then
        register_command(Config.command, function(source)
            if source ~= 0 then
                Page.show(source)
            end
        end, { help = "Your cars and their keys" })
    end
    register_command("lock", function(source)
        if source ~= 0 then
            Keys.toggle(source)
        end
    end, { help = "Lock or unlock your nearest car" })
    register_command("givekey", function(source, args)
        local car = source ~= 0 and numbered(source, args, true)
        if car then
            Keys.give(source, car, tonumber(args[2]) or -1)
        end
    end, { help = "Give somebody next to you a key", usage = "/givekey <car> <player number>" })
    register_command("takekey", function(source, args)
        local car = source ~= 0 and numbered(source, args, true)
        if car then
            local person = Owned.people[tonumber(args[2]) or -1]
            Keys.takeBack(source, car, person and person.holder or "")
        end
    end, { help = "Take a key back", usage = "/takekey <car> <player number>" })
    register_command("tow", function(source, args)
        local car = source ~= 0 and numbered(source, args, true)
        if car then
            acts.tow(source, { id = car.id })
        end
    end, { help = "Send a tow truck for your car", usage = "/tow <car>" })
    register_command("garage", function(source, args)
        if source == 0 then
            return
        elseif args[1] == "in" then
            acts.park(source)
        elseif args[1] == "out" then
            local car = numbered(source, { args[2] })
            if car then
                acts.out(source, { id = car.id })
            end
        elseif Garages.at(source, "garage") then
            Page.show(source, "garage")
        else
            Page.chat(source)
        end
    end, { help = "Put a car away or pull it out, at a garage", usage = "/garage [in | out <car>]" })
    register_command("impound", function(source, args)
        if source == 0 then
            return
        elseif args[1] == "pay" then
            local car = numbered(source, { args[2] }, true)
            if car then
                acts.pay(source, { id = car.id, account = args[3] or "cash" })
            end
        elseif Garages.at(source, "impound") then
            Page.show(source, "impound")
        else
            Page.chat(source)
        end
    end, { help = "Pay for a car at the impound lot", usage = "/impound [pay <car> cash|bank]" })
end
