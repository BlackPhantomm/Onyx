-- Put into onyx_cars by tests/cars.test.mjs. It prints what goes to the games, and sits
-- people in cars, which test bots can't do: `ride 1 1 driver`, `ride 1 1 seat`, `ride 1`.
-- For garages: `stand 1 100 200 5 90` puts them somewhere, `clock 600` lets ten minutes
-- pass, `staff 1 make Harbor Garage` is the staff menu, `talk 1 2` is the F key.
local real, sits, stands, later = { player = player, object = object, net = net, now = now }, {}, {}, 0

now = function()
    return real.now() + later
end

net = setmetatable({
    emit = function(source, name, ...)
        print(`SENT {string.gsub(name, "onyx_cars:", "")} {source} {json.encode({ ... })}`)
        -- Their game gets them out, unless `stuck` said it doesn't.
        if name == "onyx_cars:leave" and sits[source] and not sits[source].stuck then
            sits[source] = nil
            Keys.moved(source)
        end
        return real.net.emit(source, name, ...)
    end,
}, { __index = real.net })

player = function(source)
    local p = real.player(source)
    if p and stands[source] then
        p.pos, p.heading = stands[source], stands[source].heading
    end
    if p and sits[source] then
        p.car = sits[source]
    end
    return p
end

object = function(id)
    local o = real.object(id)
    if o then
        for _, seat in sits do
            if seat.object == id then
                o.riders = (o.riders or 0) + 1
            end
        end
    end
    return o
end

register_command("ride", function(source, args)
    local who, car = tonumber(args[1]), Owned.list[tonumber(args[2]) or 0]
    sits[who] = car and { object = car.object, driver = args[3] == "driver", stuck = args[4] == "stuck" } or nil
    Keys.moved(who)
    print(`RIDE {who}`)
end)
register_command("stand", function(source, args)
    local at = {}
    for i, key in { "x", "y", "z", "heading" } do
        at[key] = tonumber(args[i + 1])
    end
    stands[tonumber(args[1])] = at.x and at or nil
    print("STANDS")
end)
register_command("clock", function(source, args)
    later += tonumber(args[1])
    Owned.tick()
    print("TICKED")
end)
register_command("staff", function(source, args)
    local who, rest = tonumber(args[1]), table.concat(args, " ", 3)
    local garage, a, b = Garages.list[tonumber(args[3]) or 0], nil, nil
    if args[2] == "make" then
        a, b = Garages.make(who, rest)
    elseif args[2] == "lot" then
        a, b = Garages.makeLot(who)
    elseif args[2] == "spot" then
        a, b = Garages.addSpot(who, garage)
    elseif args[2] == "rename" then
        a, b = Garages.rename(garage, table.concat(args, " ", 4))
    elseif args[2] == "remove" then
        a, b = Garages.remove(garage)
    end
    if type(a) == "table" then
        a = json.encode(Garages.view(a))
    end
    print(`STAFF {a} {type(b) == "table" and b.name or b}`)
end)
register_command("talk", function(source, args)
    emit("npc_interact", tonumber(args[1]), Garages.list[tonumber(args[2])].person)
    print("TALKED")
end)
register_command("garages", function()
    local list = {}
    for _, g in Garages.all() do
        table.insert(list, `{g.id} {g.name} {g.spots}/{g.cars} {Garages.list[g.id].person and "manned" or "empty"}`)
    end
    print(`GARAGES {table.concat(list, ", ")}`)
end)
-- FasterMP has no room for another car from now on.
register_command("break_world", function(source, args)
    world_car = setmetatable({ create = function() return nil, "full" end }, { __index = world_car })
    print("BROKEN")
end)
-- What the game of a player sends.
register_command("from", function(source, args)
    local who = tonumber(args[1])
    if args[2] == "lock" then
        Keys.toggle(who, args[3] and Owned.list[tonumber(args[3])].object)
    elseif args[2] == "wrecked" then
        Keys.wrecked(who, Owned.list[tonumber(args[3])].object or 0)
    elseif args[2] == "chat" then
        Page.chat(who)
    elseif args[2] == "open" then
        Page.show(who)
    else
        Page.act(who, args[2], json.decode(table.concat(args, " ", 3)))
    end
    print("DONE")
end)
register_command("carnow", function(source, args)
    local car = Owned.list[tonumber(args[1])]
    if not car then
        return print("CAR none")
    end
    local here = car.object and world_car.get(car.object)
    print(`CAR {car.owner == "" and "nobody" or car.ownerName} {car.plate} {car.state} {car.locked and "locked" or "open"} {here and string.format("%.0f,%.0f", here.x, here.y) or "gone"} {car.object and car_locked(car.object) and "shut" or "-"}`)
end)
register_command("pos", function(source, args)
    local p = real.player(tonumber(args[1]))
    print(`POS {p.pos.x} {p.pos.y} {p.pos.z}`)
end)
register_command("purse", function(source, args)
    print(`PURSE {Onyx.GetPlayer(tonumber(args[1])):GetMoney(args[2])}`)
end)
register_command("hello", function(source, args)
    Garages.hello(tonumber(args[1]))
    print("HELLO")
end)
-- Wrecked, and the shop is done at once.
register_command("mend", function(source, args)
    local car = Owned.list[tonumber(args[1])]
    if car.state == "out" then
        Owned.wreck(car)
    end
    Owned.fixed(car)
end)
-- A game that says hello before the cars are read, as after a restart.
on("resource_started", function()
    if Config.early_hello and real.player(1) then
        Garages.hello(1)
    end
end)
