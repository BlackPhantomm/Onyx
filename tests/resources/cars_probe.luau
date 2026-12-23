-- Put into onyx_cars by tests/cars.test.mjs. It prints what goes to the games, and sits
-- people in cars, which test bots can't do: `ride 1 1 driver`, `ride 1 1 seat`, `ride 1`.
local real, sits = { player = player, object = object, net = net }, {}

net = setmetatable({
    emit = function(source, name, ...)
        print(`SENT {string.gsub(name, "onyx_cars:", "")} {source} {json.encode({ ... })}`)
        return real.net.emit(source, name, ...)
    end,
}, { __index = real.net })

player = function(source)
    local p = real.player(source)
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
    sits[who] = car and { object = car.object, driver = args[3] == "driver" } or nil
    Keys.moved(who)
    print(`RIDE {who}`)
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
