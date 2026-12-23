-- Every owned car: whose it is, where it stands, and what happens when it is wrecked.
-- The record is never deleted. Only the car in the world comes and goes.
-- Created by BlckPhantom
Owned = {
    ready = false,
    list = {},       -- [id] = car
    byObject = {},   -- [the car in the world] = car
    byPlate = {},
    people = {},     -- [source] = { source, holder, name }: who plays now
    online = {},     -- [holder] = the same
    wrecks = {},     -- [object] = when the wreck is cleared away
    highest = 0,
}

local PARKED_AFTER = 30   -- seconds nobody sits in it
local SAME_SPOT = 15      -- metres

local function plateKey(plate)
    return (string.gsub(plate, " ", ""))
end

local function apart(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end
Owned.apart = apart

local function at(place, locked)
    return { x = place.x, y = place.y, z = place.z, heading = place.heading, zone = place.zone, locked = locked }
end

-- Owned cars are Onyx's to keep. With XEL on the server they are off.
function Owned.why()
    if not Owned.ready then
        return "loading"
    elseif not Onyx.IsReady() then
        return "loading"
    elseif not Onyx.KeepsMoney() then
        return "xel_keeps_it"
    end
    return nil
end

function Owned.holder(snapshot)
    if snapshot.character then
        return "c" .. snapshot.character.id, snapshot.character.name
    elseif snapshot.id then
        return "p" .. snapshot.id, snapshot.name
    end
    return nil   -- a guest: nothing of them is saved
end

function Owned.def(car)
    return Cars.byName[car.name]
end

function Owned.count(car)
    local def = Owned.def(car)
    return car.number > 0 and def and def.count or nil
end

function Owned.minutes(car)
    local def = Owned.def(car)
    if def and def.repair then
        return def.repair
    end
    return Owned.count(car) == 1 and Config.one_of_one_minutes or Config.repair_minutes
end

function Owned.log(text, source, car, data)
    data = data or {}
    data.car, data.plate = car.id, car.plate
    Onyx.Log("cars", text, source, data)
end

-- Tells the owner, when they are here.
function Owned.tellOwner(car, tone, text)
    local owner = Owned.online[car.owner]
    if owner then
        Say(owner.source, tone, text)
    end
end

function Owned.riders(car)
    local o = car.object and object(car.object)
    return o and o.riders or 0
end

-- ------------------------------------------------------------- in the world

-- Where it is and what it looks like now, from FasterMP.
function Owned.read(car, looks)
    local here = car.object and world_car.get(car.object)
    if not here then
        return false
    end
    local place = car.place
    local moved = apart(place, here) > 0.5 or place.zone ~= here.zone or math.abs((place.heading or 0) - here.heading) > 3
    if moved then
        place.x, place.y, place.z, place.heading, place.zone = here.x, here.y, here.z, here.heading, here.zone
    end
    if looks then
        local props = car_props(car.object)
        if props then
            car.look.fuel = props.fuel or car.look.fuel
            if props.kit then
                car.look.kit, car.look.parts, car.look.dirt = props.kit, props.parts, props.dirt
            end
        end
    end
    if moved or looks then
        Store.save(car)
    end
    return true
end

-- This is where it was parked. Locking it says so for sure; just walking away from it
-- may also mean it is stuck there, so then the place before that is remembered too.
function Owned.parkedHere(car, locked)
    local place = car.place
    if place.spot and apart(place.spot, place) > SAME_SPOT then
        place.earlier = place.spot
    end
    place.spot = at(place, locked or (place.spot and place.spot.locked and apart(place.spot, place) <= SAME_SPOT) or false)
    Store.save(car)
end

local function home(car)
    local place = car.place
    local spot = place.spot or at(place)
    if not spot.locked and place.earlier and apart(spot, place) <= SAME_SPOT then
        spot = place.earlier
    end
    return spot
end

local function forget(car)
    if car.object then
        Owned.byObject[car.object] = nil
        car.object = nil
        car.driver, car.leftAt = nil, nil
        car.emptyAt, car.warned = nil, nil
        Garages.truckGone(car)
    end
end

local function lift(car)
    local id = car.object
    forget(car)
    if id then
        world_car.remove(id)
    end
end
Owned.lift = lift

-- Why nothing can be done with it in the world, or nil when it is there.
function Owned.away(car)
    if car.state == "out" then
        return nil
    end
    return car.state == "garage" and "in_garage" or car.state == "impound" and "impounded" or "in_repair"
end

-- Whoever is here and has a key for it.
function Owned.holdersHere(car)
    local list = {}
    if Owned.online[car.owner] then
        table.insert(list, Owned.online[car.owner])
    end
    for holder in car.keys do
        if Owned.online[holder] then
            table.insert(list, Owned.online[holder])
        end
    end
    return list
end

-- FasterMP keeps 1024 cars for one script. When it is full, the one used longest ago
-- by people who aren't here makes room. It is put back when they are.
local function makeRoom()
    local oldest
    for _, car in Owned.list do
        if car.object and (not oldest or car.used < oldest.used) and #Owned.holdersHere(car) == 0 and Owned.riders(car) == 0 then
            oldest = car
        end
    end
    if oldest then
        Owned.read(oldest, true)
        lift(oldest)
    end
    return oldest ~= nil
end

local function make(car)
    local place, look = car.place, car.look
    local function try(kit, parts, dirt)
        local ok, id, why = pcall(world_car.create, {
            model = car.model, x = place.x, y = place.y, z = place.z, heading = place.heading or 0, zone = place.zone or 0,
            props = { plate = car.plate, fuel = look.fuel, kit = kit, parts = parts, dirt = dirt },
        })
        if not ok then
            return nil, id
        end
        return id, why
    end
    local id, why = try(look.kit, look.parts, look.kit and look.dirt)
    if not id and look.kit and not string.find(tostring(why), "at most", 1, true) then
        id, why = try()   -- better without its look than not at all
    end
    return id, why
end

-- Puts it where its place says. Quiet when it is there already, or in the shop or a garage.
function Owned.put(car)
    if car.object or car.state ~= "out" or car.owner == "" then
        return car.object ~= nil
    end
    local id, why = make(car)
    if not id and string.find(tostring(why), "at most", 1, true) and makeRoom() then
        id, why = make(car)
    end
    if not id then
        if car.trouble ~= why then
            car.trouble = why
            print(`couldn't put the {car.label} {car.plate} in the world: {why}`)
        end
        return false
    end
    car.trouble = nil
    car.object = id
    Owned.byObject[id] = car
    entity_data.set(id, "onyx_owned", true)
    if car.locked then
        car_lock(id, true)
    end
    Keys.changed(car)
    return true
end

-- To another place: FasterMP can't move a car, so it is made again there.
function Owned.move(car, place)
    lift(car)
    local spot = at(place, place.locked)
    car.place = { x = place.x, y = place.y, z = place.z, heading = place.heading, zone = place.zone, spot = spot, earlier = car.place.earlier, garage = car.place.garage, tell = car.place.tell }
    Store.save(car)
    local ok = Owned.put(car)
    Keys.changed(car)
    return ok
end

-- To its garage. Before there are garages: to where it was last parked.
function Owned.sendHome(car)
    if Garages.active() then
        Garages.store(car, Garages.home(car))
        return true
    end
    Owned.read(car, true)
    return Owned.move(car, home(car))
end

-- ------------------------------------------------------------- the repair shop

local function toShop(car, state, minutes)
    car.state = state
    car.since = os.time()
    car.ready = car.since + math.ceil(minutes * 60)
    car.locked = true
    Store.save(car)
end

function Owned.wreck(car, source)
    local minutes = Owned.minutes(car)
    Owned.read(car)
    local id = car.object
    -- It lies there for a moment. After that it is cleared away.
    Owned.wrecks[id] = now() + Config.wreck_stays
    local spot = car.place.spot or at(car.place)
    forget(car)
    car.place.spot = spot
    toShop(car, "wreck", minutes)
    Owned.log(`the {car.label} {car.plate} of {car.ownerName} was wrecked, {minutes} minutes in repair`, source, car)
    Owned.tellOwner(car, "warn", `Your {car.label} is wrecked. It is in repair for {Minutes(minutes)}.`)
    Keys.changed(car)
end

-- Without `minutes` it goes to the impound lot, once there is one.
function Owned.tow(car, source, minutes)
    if Owned.away(car) then
        return nil, Owned.away(car)
    elseif Owned.riders(car) > 0 then
        return nil, "somebody_inside"
    elseif not minutes and Garages.active() then
        Garages.impound(car, source)
        return true
    end
    minutes = minutes or Config.tow_minutes
    Owned.read(car, true)
    car.place.spot = home(car)
    lift(car)
    toShop(car, "tow", minutes)
    Owned.log(`the tow truck took the {car.label} {car.plate} of {car.ownerName}`, source, car)
    Owned.tellOwner(car, "warn", `The tow truck took the {car.label}. Ready in {Minutes(minutes)}.`)
    Keys.changed(car)
    return true
end

function Owned.fixed(car)
    if car.state ~= "wreck" and car.state ~= "tow" then
        return nil, "not_in_repair"
    elseif Garages.active() then
        local garage = Garages.home(car)
        Garages.store(car, garage, "ok", `Your {car.label} is fixed. It's in {garage.name}.`)
        return true
    end
    car.state, car.ready = "out", 0
    Owned.move(car, car.place.spot or at(car.place))
    Owned.tellOwner(car, "ok", `Your {car.label} is fixed and back where you last parked it.`)
    return true
end

-- ------------------------------------------------------------- owning one

function Owned.freePlate()
    if Owned.nextPlate and not Owned.byPlate[plateKey(Owned.nextPlate)] then
        return Owned.nextPlate
    end
    for _ = 1, 200 do
        local plate = string.format("%s %04d", Config.plate, math.random(0, 9999))
        if not Owned.byPlate[plateKey(plate)] then
            Owned.nextPlate = plate
            return plate
        end
    end
    return nil
end

-- How many of a numbered car are still free. nil for one that isn't numbered.
function Owned.left(name)
    local def = Cars.byName[name]
    if not def or not def.count then
        return nil
    end
    local taken = 0
    for _, car in Owned.list do
        if car.name == name and car.owner ~= "" and car.number > 0 then
            taken += 1
        end
    end
    return math.max(def.count - taken, 0)
end

-- The lowest free number, and the car that had it before when there was one.
local function freeNumber(def)
    local has = {}
    for _, car in Owned.list do
        if car.name == def.name and car.number > 0 then
            has[car.number] = car
        end
    end
    for number = 1, def.count do
        if not has[number] or has[number].owner == "" then
            return number, has[number]
        end
    end
    return nil
end

-- In front of them, across, so it can be got into.
function Owned.before(p)
    local heading = math.rad(p.heading or 0)
    return {
        x = p.pos.x - math.sin(heading) * 5, y = p.pos.y + math.cos(heading) * 5, z = p.pos.z,
        heading = ((p.heading or 0) + 90) % 360, zone = p.zone or 0,
    }
end

-- For somebody who is playing. `plate` and `place` are optional.
function Owned.give(source, name, plate, place)
    local wrong = Owned.why()
    if wrong then
        return nil, wrong
    end
    local def = Cars.byName[name]
    if not def then
        return nil, "no_such_car"
    end
    local who, p = Owned.people[source], player(source)
    if not who or not p then
        local snapshot = Onyx.GetPlayer(source)
        return nil, snapshot and "not_saved" or "not_loaded"
    end
    if not place then
        if not p.pos then
            return nil, "no_place"
        end
        place = Owned.before(p)
    end
    local number, old = 0, nil
    if def.count then
        number, old = freeNumber(def)
        if not number then
            return nil, "none_left"
        end
    end
    if plate then
        plate = Cars.plate(plate)
        if not plate then
            return nil, "bad_plate"
        end
        local has = Owned.byPlate[plateKey(plate)]
        if has and has ~= old then
            return nil, "plate_taken"
        end
    else
        plate = old and old.plate or (number == 1 and def.plate) or nil
        local has = plate and Owned.byPlate[plateKey(plate)]
        if not plate or (has and has ~= old) then
            plate = Owned.freePlate()
        end
        if not plate then
            return nil, "no_plates_left"
        end
    end
    local car = old
    if car then
        Owned.byPlate[plateKey(car.plate)] = nil
    else
        Owned.highest += 1
        car = {
            id = Owned.highest, name = def.name, number = number, created = os.time(),
            look = { kit = def.kit, parts = def.parts },
        }
        Owned.list[car.id] = car
    end
    if car.model ~= def.model then
        car.look = { kit = def.kit, parts = def.parts }   -- it is another car in sections/ now
    end
    car.label, car.model, car.section, car.plate = def.label, def.model, def.section, plate
    car.owner, car.ownerName, car.keys = who.holder, who.name, {}
    car.place = at(place)
    car.place.spot = at(place)
    car.locked, car.state, car.since, car.ready, car.used = false, "out", 0, 0, os.time()
    Owned.byPlate[plateKey(plate)] = car
    Store.save(car, true)
    Owned.put(car)
    Keys.changed(car)
    return car
end

-- They stop owning it. The record stays, and a numbered one can go to somebody else.
function Owned.take(car)
    Owned.read(car, true)
    local had = Owned.holdersHere(car)
    lift(car)
    car.owner, car.ownerName, car.keys = "", "", {}
    car.state, car.since, car.ready, car.locked = "out", 0, 0, false
    car.place.garage, car.place.tell = nil, nil
    Store.save(car, true)
    if car.number == 0 then
        Owned.byPlate[plateKey(car.plate)] = nil
        Owned.list[car.id] = nil
    end
    for _, person in had do
        Keys.tell(person.source)
    end
end

-- ------------------------------------------------------------- as time goes by

function Owned.tick()
    if Owned.why() then
        return
    end
    for id, clear in Owned.wrecks do
        if now() >= clear then
            Owned.wrecks[id] = nil
            world_car.remove(id)
        end
    end
    local time = os.time()
    for _, car in table.clone(Owned.list) do
        if car.state == "wreck" or car.state == "tow" then
            if time >= car.ready and car.owner ~= "" then
                Owned.fixed(car)
            end
        elseif car.object then
            if not Owned.read(car) then
                forget(car)   -- it went, and nobody took it away: put it back
                Owned.put(car)
            elseif car.leftAt and now() - car.leftAt >= PARKED_AFTER and Owned.riders(car) == 0 then
                car.leftAt = nil
                Owned.read(car, true)
                Owned.parkedHere(car, false)
            end
            if car.object then
                Garages.watch(car)
            end
        end
    end
end

-- All of them at the start, those used last first. With garages, a car that was left
-- out is in its garage again, and nobody pays for that.
function Owned.placeAll()
    if Garages.active() then
        for _, car in Owned.list do
            if car.owner ~= "" and car.state == "out" then
                local garage = Garages.home(car)
                Garages.store(car, garage, "ok", `The server restarted. Your {car.label} is back in {garage.name}.`)
            end
        end
        return
    end
    local list = {}
    for _, car in Owned.list do
        if car.owner ~= "" and car.state == "out" and not car.object then
            table.insert(list, car)
        end
    end
    table.sort(list, function(a, b)
        return a.used > b.used
    end)
    for i, car in list do
        if i > 1000 then
            break
        end
        Owned.put(car)
    end
end

function Owned.load(cars, keys, highest)
    Owned.highest = highest
    for _, car in cars do
        Owned.list[car.id] = car
        Owned.byPlate[plateKey(car.plate)] = car
    end
    for _, key in keys do
        local car = Owned.list[key.car]
        if car then
            car.keys[key.holder] = { name = key.name, since = key.since }
        end
    end
    Owned.ready = true
end
