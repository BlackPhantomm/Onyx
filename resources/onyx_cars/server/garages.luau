-- Garages, the impound lot, and the tow truck for a car left outside.
-- Staff make them in the game. A car in one is only a record: nothing stands there.
-- Created by BlckPhantom
Garages = {
    list = {},       -- [id] = { id, kind = "garage" or "impound", name, spots = { { x, y, z, heading, zone } } }
    byPerson = {},   -- [the person who stands there] = garage
    games = {},      -- [source] = true: their game listens
    highest = 0,
}

local REACH = 8       -- metres from its person or a spot, to be "at" a garage
local ON_SPOT = 6     -- metres from a spot, for the car that is put away
local ROOM = 3.5      -- metres a spot needs free around it
local SPOT_APART = 3
local SPOT_FAR = 100  -- a spot this far from its garage is a mistake

local apart = Owned.apart

function Garages.lot()
    for _, garage in Garages.list do
        if garage.kind == "impound" then
            return garage
        end
    end
    return nil
end

local function sorted(kind)
    local list = {}
    for _, garage in Garages.list do
        if garage.kind == kind then
            table.insert(list, garage)
        end
    end
    table.sort(list, function(a, b)
        return a.id < b.id
    end)
    return list
end

-- Without both, everything stays as it was before there were garages.
function Garages.active()
    return Garages.lot() ~= nil and #sorted("garage") > 0
end

function Garages.nearest(place, except)
    local best, distance
    for _, garage in sorted("garage") do
        local spot = garage.spots[1]
        -- One in another zone only when there is no other.
        local far = apart(place, spot) + ((place.zone or 0) == (spot.zone or 0) and 0 or 1e6)
        if garage.id ~= except and (not distance or far < distance) then
            best, distance = garage, far
        end
    end
    return best
end

-- The one it was in last, or else the nearest.
function Garages.home(car)
    local last = Garages.list[car.place.garage or 0]
    return last and last.kind == "garage" and last or Garages.nearest(car.place)
end

-- Where it is now, when it is in one.
function Garages.of(car)
    if car.state == "garage" then
        return Garages.home(car)
    elseif car.state == "impound" then
        return Garages.lot()
    end
    return nil
end

function Garages.count(garage)
    local inside = 0
    for _, car in Owned.list do
        if car.owner ~= "" and Garages.of(car) == garage then
            inside += 1
        end
    end
    return inside
end

-- Its person stands to the right of the first spot and looks at it.
local function person(garage)
    local spot = garage.spots[1]
    local heading = math.rad(spot.heading)
    return {
        x = spot.x + math.cos(heading) * 3, y = spot.y + math.sin(heading) * 3, z = spot.z,
        heading = (spot.heading + 90) % 360, zone = spot.zone,
    }
end

-- The garage or lot somebody stands at.
function Garages.at(source, kind)
    local p = player(source)
    if not p or not p.pos then
        return nil
    end
    local best, distance
    for _, garage in sorted(kind) do
        for i = 0, #garage.spots do
            local spot = garage.spots[i] or person(garage)
            local far = apart(p.pos, spot)
            if (p.zone or 0) == spot.zone and far <= REACH and (not distance or far < distance) then
                best, distance = garage, far
            end
        end
    end
    return best
end

local function isFree(spot)
    for _, o in objects() do
        if o.kind == "vehicle" and o.zone == spot.zone and o.pos and apart(o.pos, spot) < ROOM then
            return false
        end
    end
    -- One that was made just now isn't among those yet.
    for _, car in Owned.byObject do
        if (car.place.zone or 0) == spot.zone and not object(car.object) and apart(car.place, spot) < ROOM then
            return false
        end
    end
    return true
end

function Garages.free(garage)
    for _, spot in garage.spots do
        if isFree(spot) then
            return spot
        end
    end
    return nil
end

-- ------------------------------------------------------------- telling people

-- To the owner. With `keep` also when they aren't here now, as soon as they are.
local function tell(car, tone, text, keep)
    local owner = Owned.online[car.owner]
    if owner and Garages.games[owner.source] then
        Say(owner.source, tone, text)
    elseif keep then
        car.place.tell = { tone, text }
        Store.save(car)
    end
end

-- What happened to their cars while they were away.
function Garages.news(source)
    local who = Owned.people[source]
    if not who or not Garages.games[source] or Owned.why() then
        return
    end
    local told, more = 0, 0
    for _, car in Page.list(source) do
        local news = car.owner == who.holder and car.place.tell
        if news then
            car.place.tell = nil
            Store.save(car)
            if told < 3 then
                told += 1
                Say(source, news[1], news[2])
            else
                more += 1
            end
        end
    end
    if more > 0 then
        Say(source, "warn", `And {more} more. My cars shows where they are.`)
    end
end

-- For the signs, the map and the prompts.
local function shown()
    local list = {}
    for _, kind in { "garage", "impound" } do
        for _, garage in sorted(kind) do
            local at = person(garage)
            table.insert(list, { id = garage.id, kind = kind, name = garage.name, x = at.x, y = at.y, z = at.z, spots = garage.spots })
        end
    end
    return list
end

function Garages.tellAll()
    for source in Garages.games do
        net.emit(source, "onyx_cars:garages", shown())
    end
end

function Garages.hello(source)
    Garages.games[source] = true
    net.emit(source, "onyx_cars:garages", shown())
    Garages.news(source)
end

local function stand(garage)
    if garage.person then
        Garages.byPerson[garage.person] = nil
        npc.remove(garage.person)
        garage.person = nil
    end
    if not Garages.list[garage.id] then
        return
    end
    local at = person(garage)
    local lot = garage.kind == "impound"
    local ok, id, why = pcall(npc.create, {
        model = lot and Config.impound_person or Config.garage_person,
        x = at.x, y = at.y, z = at.z, heading = at.heading, zone = at.zone,
        interact = lot and "Open the impound lot" or `Open {garage.name}`, name = "onyx_garage",
    })
    if ok and id then
        garage.person = id
        Garages.byPerson[id] = garage
    else
        print(`nobody could be put at {garage.name}: {ok and why or id}`)
    end
end

-- After staff changed something.
local function changed(garage)
    Store.saveGarage(garage.id)
    stand(garage)
    Garages.tellAll()
    Page.refreshAll()
end

-- ------------------------------------------------------------- the tow truck

function Garages.truckGone(car)
    local truck = car.truck
    car.truck = nil
    if truck then
        if truck.object then
            world_car.remove(truck.object)
        end
        if truck.person then
            npc.remove(truck.person)
        end
    end
end

-- It stands behind the car, its driver to the left. The tow goes on without them when
-- FasterMP has no room for them.
local function truckComes(car)
    local place = car.place
    local heading, zone = place.heading or 0, place.zone or 0
    local x, y = math.sin(math.rad(heading)), math.cos(math.rad(heading))
    local truck = { till = now() + Config.tow_waits }
    car.truck = truck
    local ok, id = pcall(world_car.create, {
        model = Config.tow_truck, x = place.x + x * 9, y = place.y - y * 9, z = place.z, heading = heading, zone = zone,
    })
    if ok and id then
        truck.object = id
        car_lock(id, true)
    end
    ok, id = pcall(npc.create, {
        model = Config.impound_person, x = place.x - y * 2.5, y = place.y - x * 2.5, z = place.z,
        heading = (heading - 90) % 360, zone = zone, name = "onyx_tow",
    })
    if ok and id then
        truck.person = id
    end
end

-- Seconds until the truck comes. nil when it doesn't.
function Garages.towIn(car)
    if car.state ~= "out" or not Garages.active() then
        return nil
    elseif car.truck then
        return 0
    end
    return car.emptyAt and math.max(math.ceil(car.emptyAt + Config.tow_after * 60 - now()), 0) or nil
end

-- Somebody sat down in it. With the truck there only a key saves it.
function Garages.sat(car, source)
    if not car.truck then
        car.emptyAt, car.warned = nil, nil
    elseif Keys.can(source, car) then
        car.emptyAt, car.warned = nil, nil
        Garages.truckGone(car)
    end
end

function Garages.watch(car)
    if not Garages.active() then
        car.emptyAt, car.warned = nil, nil
        return Garages.truckGone(car)
    elseif car.truck then
        if now() >= car.truck.till then
            Garages.impound(car)
        end
        return
    elseif Owned.riders(car) > 0 then
        car.emptyAt, car.warned = nil, nil
        return
    end
    car.emptyAt = car.emptyAt or now()
    local left = car.emptyAt + Config.tow_after * 60 - now()
    if left <= 0 then
        truckComes(car)
        Owned.tellOwner(car, "warn", `The tow truck is here for your {car.label}. {Config.tow_waits} seconds left.`)
    elseif left <= Config.tow_warning * 60 and not car.warned then
        car.warned = true
        if Config.tow_warning < Config.tow_after then
            Owned.tellOwner(car, "warn", `Your {car.label} gets towed in {Minutes(Config.tow_warning)}. Drive it or put it in a garage.`)
        end
    end
end

-- ------------------------------------------------------------- in and out

local function into(car, state, garage)
    Owned.read(car, true)
    -- Whoever still sits in it gets out, or their game keeps them in a car that is gone.
    for source, inside in Keys.inside do
        if inside == car then
            net.emit(source, "onyx_cars:leave")
        end
    end
    Owned.lift(car)
    local spot, last = garage.spots[1], car.place
    car.state, car.since, car.ready, car.locked = state, os.time(), 0, true
    car.place = {
        x = spot.x, y = spot.y, z = spot.z, heading = spot.heading, zone = spot.zone,
        garage = state == "garage" and garage.id or last.garage, tell = last.tell,
    }
    Store.save(car)
    Keys.changed(car)
end

function Garages.store(car, garage, tone, text)
    into(car, "garage", garage)
    if text then
        tell(car, tone, text, true)
    end
end

function Garages.impound(car, source)
    into(car, "impound", Garages.lot())
    Owned.log(`the {car.label} {car.plate} of {car.ownerName} was towed to the impound lot`, source, car)
    tell(car, "bad", `Your {car.label} was towed. Get it back at the impound lot for ${Config.impound_price}.`, true)
end

-- Out of a garage or the lot, to this place, unlocked. Nothing changes when it can't.
function Garages.release(car, spot)
    local state, since, place = car.state, car.since, car.place
    car.state, car.since, car.ready, car.locked, car.used = "out", 0, 0, false, os.time()
    local ok, made = pcall(Owned.move, car, spot)
    if ok and made then
        return true
    end
    if not ok then
        print(`{car.label} {car.plate} couldn't come out: {made}`)
    end
    pcall(Owned.lift, car)
    car.state, car.since, car.place, car.locked = state, since, place, true
    Store.save(car)
    Keys.changed(car)
    return nil, "no_place"
end

function Garages.out(source, car)
    local garage = Garages.at(source, "garage")
    if car.state ~= "garage" then
        return nil, "not_inside"
    elseif not garage or Garages.of(car) ~= garage then
        return nil, "not_here"
    elseif not Keys.can(source, car) then
        return nil, "no_key"
    end
    local spot = Garages.free(garage)
    if not spot then
        return nil, "spot_taken"
    end
    return Garages.release(car, spot)
end

-- The garage whose spot this car stands on.
local function onSpot(car)
    local o = object(car.object)
    local pos, zone = o and o.pos or car.place, o and o.zone or car.place.zone or 0
    for _, garage in sorted("garage") do
        for _, spot in garage.spots do
            if spot.zone == zone and apart(pos, spot) <= ON_SPOT then
                return garage
            end
        end
    end
    return nil
end

-- The car they drive, on a spot. The garage, or nil and why.
local function parking(source)
    local p = player(source)
    local car = p and p.car and Owned.byObject[p.car.object]
    if not car or not p.car.driver then
        return nil, "not_driving"
    elseif not Keys.can(source, car) then
        return nil, "no_key"
    end
    local at = onSpot(car)
    if not at then
        return nil, "not_on_spot"
    end
    for other, inside in Keys.inside do
        if inside == car and other ~= source then
            return nil, "somebody_inside"
        end
    end
    if Owned.riders(car) > 1 then
        return nil, "somebody_inside"
    end
    return at, car
end

-- They get out first, then it goes. done(car, garage), or done(nil, why).
function Garages.putAway(source, done)
    local garage, car = parking(source)
    if not garage then
        return done(nil, car)
    elseif car.going then
        return
    end
    car.going = true
    net.emit(source, "onyx_cars:leave")
    local id, tries = car.object, 0
    local function look()
        tries += 1
        if car.object ~= id or car.state ~= "out" or not Garages.list[garage.id] then
            car.going = nil
            return
        end
        local empty = Owned.riders(car) == 0
        if not empty and tries < 10 then
            return set_timeout(500, look)
        end
        car.going = nil
        if not empty then
            return done(nil, "still_inside")
        elseif onSpot(car) ~= garage then
            return done(nil, "not_on_spot")
        elseif not Keys.can(source, car) then
            return done(nil, "no_key")
        end
        Garages.store(car, garage)
        done(car, garage)
    end
    set_timeout(500, look)
end

Garages.person = person

-- Only the owner, at the lot. The money goes first and comes back when the car can't.
function Garages.pay(source, car, account)
    local lot, price = Garages.at(source, "impound"), Config.impound_price
    if car.state ~= "impound" then
        return nil, "not_inside"
    elseif not lot then
        return nil, "not_here"
    elseif not Keys.owns(source, car) then
        return nil, "not_yours"
    elseif account ~= "cash" and account ~= "bank" then
        return nil, "bad_value"
    end
    local spot = Garages.free(lot)
    if not spot then
        return nil, "spot_taken"
    end
    local payer = Onyx.GetPlayer(source)
    if not payer then
        return nil, "not_loaded"
    end
    local reason = `impound lot, {car.label} {car.plate}`
    if price > 0 then
        local left, why = payer:RemoveMoney(account, price, reason)
        if not left then
            return nil, why or "not_enough"
        end
    end
    local ok, why = Garages.release(car, spot)
    if not ok then
        if price > 0 then
            local back, wrong = payer:AddMoney(account, price, `{reason}, given back`)
            if not back then
                Owned.log(`couldn't give {car.ownerName} ${price} back for the {car.label} {car.plate}: {wrong}`, source, car)
            end
        end
        return nil, why
    end
    Owned.log(`{car.ownerName} paid ${price} from {account} for the {car.label} {car.plate} at the impound lot`, source, car)
    return true
end

-- ------------------------------------------------------------- what staff do

-- Where they stand, or where the car they sit in stands.
local function standing(source)
    local p = type(source) == "number" and player(source)
    if not p or not p.pos then
        return nil
    end
    local o = p.car and object(p.car.object)
    local pos = o and o.pos or p.pos
    return { x = pos.x, y = pos.y, z = pos.z, heading = (o and o.heading or p.heading or 0) % 360, zone = p.zone or 0 }
end

local function clean(name, except)
    if type(name) ~= "string" then
        return nil, "bad_name"
    end
    name = string.gsub(string.gsub(string.gsub(name, "%c", " "), "%s+", " "), "^ ?(.-) ?$", "%1")
    if name == "" or #name > 32 or not utf8.len(name) then
        return nil, "bad_name"
    end
    for _, garage in Garages.list do
        if garage.id ~= except and string.lower(garage.name) == string.lower(name) then
            return nil, "name_taken"
        end
    end
    return name
end

-- `nearest` is where its cars would go if it were removed.
function Garages.view(garage, inside)
    local spot = garage.spots[1]
    local other = garage.kind == "garage" and Garages.nearest(spot, garage.id)
    return {
        id = garage.id, kind = garage.kind, name = garage.name, spots = #garage.spots, cars = inside or Garages.count(garage),
        nearest = other and other.name or nil,
        x = spot.x, y = spot.y, z = spot.z, heading = spot.heading, zone = spot.zone,
    }
end

function Garages.all()
    local list, inside = {}, {}
    for _, car in Owned.list do
        local garage = car.owner ~= "" and Garages.of(car)
        if garage then
            inside[garage] = (inside[garage] or 0) + 1
        end
    end
    for _, kind in { "garage", "impound" } do
        for _, garage in sorted(kind) do
            table.insert(list, Garages.view(garage, inside[garage] or 0))
        end
    end
    return list
end

local function add(kind, name, spot)
    Garages.highest += 1
    local garage = { id = Garages.highest, kind = kind, name = name, spots = { spot } }
    Garages.list[garage.id] = garage
    changed(garage)
    return garage
end

function Garages.make(source, name)
    local spot = standing(source)
    if not spot then
        return nil, "not_loaded"
    end
    local good, why = clean(name)
    if not good then
        return nil, why
    end
    for _, garage in Garages.list do
        for _, other in garage.spots do
            if other.zone == spot.zone and apart(other, spot) < Config.garage_apart then
                return nil, "too_near"
            end
        end
    end
    return add("garage", good, spot)
end

-- There is one lot. Made again, it moves here with only this spot.
function Garages.makeLot(source)
    local spot = standing(source)
    if not spot then
        return nil, "not_loaded"
    end
    for _, garage in sorted("garage") do
        for _, other in garage.spots do
            if other.zone == spot.zone and apart(other, spot) < Config.garage_apart then
                return nil, "too_near"
            end
        end
    end
    local lot = Garages.lot()
    if not lot then
        return add("impound", "Impound lot", spot)
    end
    lot.spots = { spot }
    changed(lot)
    return lot
end

function Garages.addSpot(source, garage)
    local spot = standing(source)
    if not spot then
        return nil, "not_loaded"
    end
    if garage.spots[1].zone ~= spot.zone or apart(garage.spots[1], spot) > SPOT_FAR then
        return nil, "too_far"
    end
    for _, any in Garages.list do
        for _, other in any.spots do
            if other.zone == spot.zone and apart(other, spot) < SPOT_APART then
                return nil, "spot_there"
            end
        end
    end
    if #garage.spots >= 30 then
        return nil, "too_many"
    end
    table.insert(garage.spots, spot)
    changed(garage)
    return garage
end

function Garages.rename(garage, name)
    if garage.kind ~= "garage" then
        return nil, "bad_value"
    end
    local good, why = clean(name, garage.id)
    if not good then
        return nil, why
    end
    garage.name = good
    changed(garage)
    return garage
end

-- Its cars go to the nearest other one: how many, and which.
function Garages.remove(garage)
    if garage.kind ~= "garage" then
        return nil, "bad_value"
    end
    local cars = {}
    for _, car in Owned.list do
        if car.owner ~= "" and car.state == "garage" and Garages.of(car) == garage then
            table.insert(cars, car)
        end
    end
    local to = Garages.nearest(garage.spots[1], garage.id)
    if not to and #cars > 0 then
        return nil, "last_garage"
    end
    Garages.list[garage.id] = nil
    for _, car in cars do
        local since = car.since
        Garages.store(car, to, "warn", `{garage.name} is gone. Your {car.label} is in {to.name} now.`)
        car.since = since
    end
    changed(garage)
    return #cars, to
end

-- ------------------------------------------------------------- at the start

function Garages.load(rows)
    for _, row in rows do
        Garages.highest = math.max(Garages.highest, row.id)
        local spots = {}
        for _, spot in row.spots do
            if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" and type(spot.z) == "number" then
                spot.heading, spot.zone = tonumber(spot.heading) or 0, tonumber(spot.zone) or 0
                table.insert(spots, spot)
            end
        end
        if #spots > 0 then
            row.spots = spots
            Garages.list[row.id] = row
        else
            print(`garage {row.id}, {row.name}, has no spots and is left out`)
        end
    end
    -- A number is never used again while a car still remembers it.
    for _, car in Owned.list do
        Garages.highest = math.max(Garages.highest, tonumber(car.place.garage) or 0)
    end
    for _, garage in Garages.list do
        stand(garage)
    end
end
