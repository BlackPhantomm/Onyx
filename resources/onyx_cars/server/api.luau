-- What other scripts can ask and do. Reading is open. Giving, taking and changing needs
-- the right "cars", which Onyx keeps: onyx allow my_script cars
-- Created by BlckPhantom
local function guarded(fn)
    return function(...)
        local why = Owned.why()
        if why then
            return nil, why
        end
        local allowed, wrong = call("onyx", "IsAllowed", "cars", invoking())
        if not allowed then
            return nil, wrong or "not_allowed"
        end
        return fn(...)
    end
end

local function withCar(fn)
    return guarded(function(id, ...)
        local car = type(id) == "number" and Owned.list[id]
        if not car or car.owner == "" then
            return nil, "no_such_car"
        end
        return fn(car, ...)
    end)
end

local function reading(find)
    return function(...)
        local why = Owned.why()
        if why then
            return nil, why
        end
        local car = find(...)
        if not car or car.owner == "" then
            return nil, "no_such_car"
        end
        return Page.view(car)
    end
end

local function by(source)
    return type(source) == "number" and Owned.people[source] and source or nil
end

function Api()
    -- One owned car by its number, its plate, or the car in the world.
    provide("GetOwnedCar", reading(function(id)
        return type(id) == "number" and Owned.list[id]
    end))
    provide("GetCarByPlate", reading(function(plate)
        plate = Cars.plate(plate)
        return plate and Owned.byPlate[(string.gsub(plate, " ", ""))]
    end))
    provide("GetCarByObject", reading(function(id)
        return type(id) == "number" and Owned.byObject[id]
    end))

    -- The cars somebody who is playing owns.
    provide("GetCars", function(source)
        local why = Owned.why()
        if why then
            return nil, why
        elseif not by(source) then
            return nil, "not_loaded"
        end
        local list = {}
        for _, car in Page.list(source) do
            if Keys.owns(source, car) then
                local view = Page.view(car)
                view.metres = Page.metres(source, car)
                table.insert(list, view)
            end
        end
        return list
    end)

    -- The car in the world, as in player(source).car.object.
    provide("HasKey", function(source, id)
        local car = type(id) == "number" and Owned.byObject[id]
        return car and by(source) and Keys.can(source, car) or false
    end)

    -- How many of a numbered car are left, or nil when it isn't numbered.
    provide("GetLeft", function(name)
        return Owned.left(name)
    end)
    provide("GetFreePlate", function()
        local why = Owned.why()
        if why then
            return nil, why
        end
        return Owned.freePlate()
    end)

    -- options: plate, and x, y, z, heading and zone for where it is put.
    provide("GiveCar", guarded(function(source, name, options)
        if type(source) ~= "number" or type(name) ~= "string" then
            return nil, "bad_value"
        end
        options = type(options) == "table" and options or {}
        local place
        if options.x ~= nil then
            for _, key in { "x", "y", "z", "heading", "zone" } do
                local value = options[key]
                if value == nil and (key == "heading" or key == "zone") then
                    value = 0
                end
                if type(value) ~= "number" or value ~= value or math.abs(value) > 1e6 then
                    return nil, "bad_place"
                end
                place = place or {}
                place[key] = value
            end
        end
        local car, why = Owned.give(source, name, options.plate, place)
        if not car then
            return nil, why
        end
        Owned.log(`{invoking()} gave {car.ownerName} a {car.label}, plate {car.plate}`, source, car, { script = invoking() })
        if not options.quiet then
            local more = Garages.active() and " Garages are on your map." or ""
            Say(source, "ok", `You own a {car.label} now. Plate {car.plate}.{more}`)
        end
        return Page.view(car)
    end))

    -- They stop owning it. The record stays.
    provide("TakeCar", withCar(function(car, options)
        options = type(options) == "table" and options or {}
        local view, owner = Page.view(car), Owned.online[car.owner]
        Owned.log(`{invoking()} took the {car.label} {car.plate} from {car.ownerName}`, owner and owner.source, car, { script = invoking() })
        Owned.take(car)
        if owner and type(options.text) == "string" then
            Say(owner.source, "bad", string.sub(options.text, 1, 200))
        end
        return view
    end))

    provide("GiveKey", withCar(function(car, source)
        local person = by(source) and Owned.people[source]
        if not person then
            return nil, "not_loaded"
        end
        local ok, why = Keys.add(car, person)
        if ok then
            Owned.log(`{invoking()} gave {person.name} a key to the {car.label} {car.plate}`, source, car, { script = invoking() })
        end
        return ok, why
    end))
    provide("TakeKey", withCar(function(car, source)
        local person = by(source) and Owned.people[source]
        if not person then
            return nil, "not_loaded"
        end
        local key, why = Keys.remove(car, person.holder)
        if key then
            Owned.log(`{invoking()} took {person.name}'s key to the {car.label} {car.plate}`, source, car, { script = invoking() })
        end
        return key and true or nil, why
    end))

    provide("SetLocked", withCar(function(car, locked)
        if type(locked) ~= "boolean" then
            return nil, "bad_value"
        end
        return Keys.lock(car, locked)
    end))

    -- Next to somebody, also out of a garage or the impound lot. Not while someone is in it.
    provide("BringCar", withCar(function(car, source)
        local p = by(source) and player(source)
        if not p or not p.pos then
            return nil, "not_loaded"
        elseif Garages.of(car) then
            return Garages.release(car, Owned.before(p))
        elseif car.state ~= "out" then
            return nil, "in_repair"
        elseif Owned.riders(car) > 0 then
            return nil, "somebody_inside"
        end
        Owned.read(car, true)
        if not Owned.move(car, Owned.before(p)) then
            return nil, "no_place"
        end
        return true
    end))
    -- To its garage, also with somebody in it. Before there are garages and an impound
    -- lot: back to where it was last parked. true, and the garage's name when it is in one.
    provide("SendHome", withCar(function(car)
        if Owned.away(car) then
            return nil, Owned.away(car)
        end
        if not Owned.sendHome(car) then
            return nil, "no_place"
        end
        local garage = Garages.of(car)
        return true, garage and garage.name
    end))
    -- Out of the impound lot to its garage. Nobody pays.
    provide("FreeCar", withCar(function(car)
        if car.state ~= "impound" then
            return nil, "not_impounded"
        end
        local garage = Garages.home(car)
        if not garage then
            return nil, "no_garage"
        end
        Garages.store(car, garage, "ok", `Your {car.label} is back in {garage.name}. Nothing was charged.`)
        return true, garage.name
    end))
    -- Out of the shop at once.
    provide("RepairCar", withCar(function(car)
        return Owned.fixed(car)
    end))
    -- As the tow truck does. Not while someone is in it.
    provide("SendToRepair", withCar(function(car, minutes)
        if minutes ~= nil and (type(minutes) ~= "number" or not (minutes >= 0 and minutes <= 10080)) then
            return nil, "bad_value"
        end
        return Owned.tow(car, nil, minutes or Config.tow_minutes)
    end))

    -- Garages, then the impound lot: id, kind, name, spots, cars, x, y, z, heading, zone.
    provide("GetGarages", function()
        local why = Owned.why()
        if why then
            return nil, why
        end
        return Garages.all(), Garages.active(), Config.garage_apart
    end)

    -- Where somebody stands, or the car they sit in: cars come out there.
    local function made(garage, why)
        return garage and Garages.view(garage), why
    end
    provide("MakeGarage", guarded(function(source, name)
        return made(Garages.make(source, name))
    end))
    -- There is one lot. Called again, it moves here.
    provide("PutImpound", guarded(function(source)
        return made(Garages.makeLot(source))
    end))

    local function withGarage(fn)
        return guarded(function(id, ...)
            local garage = type(id) == "number" and Garages.list[id]
            if not garage then
                return nil, "no_such_garage"
            end
            return fn(garage, ...)
        end)
    end
    provide("AddGarageSpot", withGarage(function(garage, source)
        return made(Garages.addSpot(source, garage))
    end))
    provide("RenameGarage", withGarage(function(garage, name)
        return made(Garages.rename(garage, name))
    end))
    -- Its cars go to the nearest other garage. How many, and that garage's name.
    provide("RemoveGarage", withGarage(function(garage)
        local cars, to = Garages.remove(garage)
        if not cars then
            return nil, to
        end
        return cars, to and to.name
    end))
end
