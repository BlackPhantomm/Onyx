-- What My cars shows, what its buttons do, and the same by chat.
-- Created by BlckPhantom
Page = { open = {} }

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

function Page.metres(source, car)
    local p = player(source)
    if car.state ~= "out" or not p or not p.pos then
        return nil
    end
    local o = car.object and object(car.object)
    return math.floor(Owned.apart(p.pos, o and o.pos or car.place) + 0.5)
end

-- One car as another script or the staff menu sees it.
function Page.view(car)
    local section = Cars.sections[car.section]
    return {
        id = car.id, name = car.name, label = car.label, plate = car.plate, model = car.model,
        section = car.section, section_label = section and section.label or car.section,
        number = car.number > 0 and car.number or nil, count = Owned.count(car),
        owner = car.owner, owner_name = car.ownerName,
        state = car.state, locked = car.locked, object = car.object,
        since = car.state ~= "out" and car.since or nil,
        ready_in = car.state ~= "out" and math.max(car.ready - os.time(), 0) or nil,
    }
end

function Page.data(source)
    local cars = {}
    for _, car in Page.list(source) do
        local view = Page.view(car)
        view.owner, view.model = nil, nil
        view.mine = Keys.owns(source, car)
        view.metres = Page.metres(source, car)
        view.takes = car.state ~= "out" and car.ready - car.since or nil
        view.ready_at = car.state ~= "out" and car.ready or nil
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
        off = Owned.why(),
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
            Say(source, "bad", why == "somebody_inside" and "Someone is in the car." or "It is in the shop already.")
        end
    end
end

function acts.map(source, data)
    local car = theirs(source, data.id)
    if car and car.state == "out" then
        local o = car.object and object(car.object)
        local pos = o and o.pos or car.place
        net.emit(source, "onyx_cars:map", pos.x, pos.y, pos.z)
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

function Page.show(source)
    local why = Owned.why()
    if why == "xel_keeps_it" then
        return Say(source, "bad", "Owned cars are off while XEL is on this server.")
    elseif why or not Onyx.GetPlayer(source) then
        return Say(source, "bad", "Your cars aren't loaded yet. Try again in a moment.")
    end
    Page.open[source] = true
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
        if car.state ~= "out" then
            about = `in repair, {math.ceil(math.max(car.ready - os.time(), 0) / 60)} min left`
        else
            about = car.locked and "locked" or "unlocked"
            local metres = Page.metres(source, car)
            if metres then
                about ..= metres >= 1000 and string.format(", %.1f km away", metres / 1000) or `, {metres} m away`
            end
        end
        notice(source, `{i}  {car.label}  {car.plate}  {count and `{car.number} of {count}, ` or ""}{about}`)
    end
    notice(source, "/givekey 1 12   /takekey 1 12   /tow 1   /lock")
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
end
