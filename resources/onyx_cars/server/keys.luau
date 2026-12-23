-- Who can open which car. A key is a record here, not a thing in a pocket: the owner
-- always has one, and can hand them out and take them back.
-- Created by BlckPhantom
Keys = { inside = {}, held = {}, drives = {}, telling = {} }

local MOST_KEYS = 20   -- given out for one car

function Keys.can(source, car)
    local who = Owned.people[source]
    return who ~= nil and (car.owner == who.holder or car.keys[who.holder] ~= nil)
end

function Keys.owns(source, car)
    local who = Owned.people[source]
    return who ~= nil and car.owner == who.holder
end

-- A game is told which cars in the world it has a key for, for what Left Alt shows.
-- Several changes at once are told as one.
function Keys.tell(source)
    if Keys.telling[source] then
        return
    end
    Keys.telling[source] = true
    set_timeout(50, function()
        Keys.telling[source] = nil
        if player(source) then
            Keys.send(source)
        end
    end)
end

function Keys.send(source)
    local list = {}
    for _, car in Owned.list do
        if car.object and Keys.can(source, car) then
            table.insert(list, { car.object, Keys.owns(source, car) })
        end
    end
    net.emit(source, "onyx_cars:mine", list)
    Page.refresh(source)
end

-- Something about the car changed: everybody who has a key hears it.
function Keys.changed(car)
    for _, person in Owned.holdersHere(car) do
        Keys.tell(person.source)
    end
end

-- ------------------------------------------------------------- the lock

local function metres(p, car)
    if not car.object or not p.pos then
        return nil
    end
    -- FasterMP says nothing of a car it was only just asked for.
    local o = object(car.object)
    local pos, zone = o and o.pos or car.place, o and o.zone or car.place.zone
    return zone == p.zone and Owned.apart(p.pos, pos) or nil
end

-- `id` is the car in the world they looked at, or nil for the nearest one of theirs.
function Keys.toggle(source, id)
    local p = player(source)
    if not p or not p.pos then
        return
    end
    local car
    if id then
        car = Owned.byObject[id]
        if car and not Keys.can(source, car) then
            return Say(source, "bad", "You don't have a key for this car.")
        end
        local far = car and metres(p, car)
        if not far or far > Config.lock_distance then
            car = nil
        end
    else
        local nearest = Config.lock_distance
        for _, one in Owned.list do
            if one.object and Keys.can(source, one) then
                local far = metres(p, one)
                if far and far <= nearest then
                    car, nearest = one, far
                end
            end
        end
    end
    if not car then
        return Say(source, "bad", "No car of yours is close enough.")
    end
    local ok, why = Keys.lock(car, not car.locked)
    if not ok then
        return Say(source, "bad", `That didn't work: {why}`)
    end
    Say(source, "ok", `{car.label} {car.locked and "locked" or "unlocked"}.`)
end

function Keys.lock(car, locked)
    if Owned.away(car) then
        return nil, Owned.away(car)
    end
    if car.object then
        local ok, why = car_lock(car.object, locked)
        if not ok then
            return nil, why or "no_such_car"
        end
    end
    car.locked = locked
    if car.object and locked and Owned.riders(car) == 0 then
        Owned.read(car, true)
        Owned.parkedHere(car, true)
        car.leftAt = nil
    end
    Store.save(car)
    Keys.changed(car)
    return true
end

-- ------------------------------------------------------------- handing them out

-- Who stands close enough to be given one: { { id, name, metres }, ... }, nearest first.
function Keys.near(source, car)
    local p, list = player(source), {}
    if not p or not p.pos then
        return list
    end
    for other, person in Owned.people do
        local o = other ~= source and player(other)
        if o and o.pos and o.zone == p.zone and not Keys.can(other, car) then
            local far = Owned.apart(p.pos, o.pos)
            if far <= Config.give_distance then
                table.insert(list, { id = other, name = person.name, metres = math.floor(far + 0.5), far = far })
            end
        end
    end
    table.sort(list, function(a, b)
        return a.far < b.far
    end)
    for _, person in list do
        person.far = nil
    end
    return list
end

function Keys.add(car, person)
    if car.owner == person.holder then
        return nil, "is_owner"
    elseif car.keys[person.holder] then
        return nil, "has_key"
    end
    local count = 0
    for _ in car.keys do
        count += 1
    end
    if count >= MOST_KEYS then
        return nil, "too_many_keys"
    end
    car.keys[person.holder] = { name = person.name, since = os.time() }
    Store.save(car, true)
    Keys.changed(car)
    -- They may be sitting in it already.
    local p = player(person.source)
    if p and p.car and car.object and p.car.object == car.object then
        Keys.engine(person.source, false)
    end
    return true
end

function Keys.remove(car, holder)
    local key = car.keys[holder]
    if not key then
        return nil, "no_key"
    end
    car.keys[holder] = nil
    Store.save(car, true)
    Keys.changed(car)
    local person = Owned.online[holder]
    if person then
        Keys.tell(person.source)
    end
    return key
end

function Keys.give(source, car, target)
    local to = Owned.people[target]
    local near = false
    for _, person in Keys.near(source, car) do
        near = near or person.id == target
    end
    if not to or not near then
        return Say(source, "bad", to and Keys.can(target, car) and `{to.name} has a key already.` or "They aren't close enough.")
    end
    local ok, why = Keys.add(car, to)
    if not ok then
        return Say(source, "bad", why == "too_many_keys" and `There are {MOST_KEYS} keys out already. Take one back first.` or "That didn't work.")
    end
    Owned.log(`{car.ownerName} gave {to.name} a key to the {car.label} {car.plate}`, source, car, { to = to.holder })
    Say(source, "ok", `You gave {to.name} a key to the {car.label}.`)
    Say(target, "ok", `{car.ownerName} gave you a key to the {car.label}.` .. (Config.command ~= "" and ` /{Config.command} shows it.` or ""))
end

function Keys.takeBack(source, car, holder)
    local key = Keys.remove(car, holder)
    if not key then
        return Say(source, "bad", "They don't have a key.")
    end
    Owned.log(`{car.ownerName} took back the key to the {car.label} {car.plate} from {key.name}`, source, car, { from = holder })
    Say(source, "ok", `You took the key back from {key.name}.`)
    local person = Owned.online[holder]
    if person then
        Say(person.source, "bad", `{car.ownerName} took back the key to the {car.label}.`)
    end
end

-- Somebody who was given a key doesn't want it any more.
function Keys.giveBack(source, car)
    local who = Owned.people[source]
    if who and Keys.remove(car, who.holder) then
        Owned.log(`{who.name} gave back the key to the {car.label} {car.plate}`, source, car)
        Say(source, "ok", `You gave back the key to the {car.label}.`)
    end
end

-- ------------------------------------------------------------- at the wheel

-- Their game keeps the engine off, or lets go of it again.
function Keys.engine(source, off)
    if off or Keys.held[source] then
        Keys.held[source] = off and true or nil
        net.emit(source, "onyx_cars:engine", not off)
    end
end

-- Their game shows how to put the car away while they drive one.
local function drives(source, car)
    if Keys.drives[source] ~= car then
        Keys.drives[source] = car
        net.emit(source, "onyx_cars:drives", car and car.object, car and car.label)
    end
end

-- They got in, out or to another seat. Any script can send out an event that looks like
-- this, so what counts is what FasterMP says of them now.
function Keys.moved(source)
    local p = player(source)
    local id = p and p.car and p.car.object
    local car = id and Owned.byObject[id] or nil
    local was = Keys.inside[source]
    if was and was ~= car then
        Keys.left(source)
    end
    Keys.inside[source] = car
    drives(source, p and p.car and p.car.driver and car or nil)
    if car then
        car.leftAt = nil
        Garages.sat(car, source)
        if p.car.driver then
            car.used = os.time()
            if car.driver ~= source or not Keys.held[source] then
                car.driver = source
                if Keys.can(source, car) then
                    Keys.engine(source, false)
                else
                    Keys.engine(source, true)
                    Say(source, "bad", "You don't have a key for this car. The engine won't start.")
                end
            end
            return
        elseif car.driver == source then
            car.lastDriver, car.driver = { source, now() }, nil
        end
    end
    Keys.engine(source, false)
end

function Keys.left(source)
    local car = Keys.inside[source]
    Keys.inside[source] = nil
    if car then
        car.leftAt = now()
        if car.driver == source then
            car.lastDriver, car.driver = { source, now() }, nil
        end
        Owned.read(car, true)
    end
end

-- ------------------------------------------------------------- a wreck

-- Only a game can see that a car is wrecked. It is believed when it runs that car, or
-- when its player drives it or just did.
function Keys.wrecked(source, id)
    local car = Owned.byObject[id]
    local o = car and object(id)
    if not o then
        return
    end
    local p = player(source)
    local drives = p and p.car and p.car.object == id and p.car.driver
    local drove = car.lastDriver and car.lastDriver[1] == source and now() - car.lastDriver[2] < 10
    if o.owner == source or drives or drove then
        Owned.wreck(car, source)
    end
end
