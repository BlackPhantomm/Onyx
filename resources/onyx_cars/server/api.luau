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
            Say(source, "ok", `You own a {car.label} now. Plate {car.plate}.`)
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

    -- Next to somebody. Not while someone is in it.
    provide("BringCar", withCar(function(car, source)
        local p = by(source) and player(source)
        if not p or not p.pos then
            return nil, "not_loaded"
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
    -- Back to where it was last parked, also with somebody in it.
    provide("SendHome", withCar(function(car)
        if car.state ~= "out" then
            return nil, "in_repair"
        end
        if not Owned.sendHome(car) then
            return nil, "no_place"
        end
        return true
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
        return Owned.tow(car, nil, minutes)
    end))
end
