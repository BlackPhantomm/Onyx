-- Where it all comes together: who is here, what the games send, and the clock.
-- Created by BlckPhantom
local placed, started = false, false

-- A player's number, or nil. Any script can send out an event with rubbish in it.
local function number(value)
    if type(value) == "number" and value % 1 == 0 and value > 0 and value < 4294967296 then
        return value
    end
    return nil
end

-- Who plays with this number now. Asked of Onyx each time: any script can send out an
-- event that says somebody came or left.
local function sync(source)
    if not number(source) then
        return
    end
    local snapshot = Onyx.GetPlayer(source)
    local before = Owned.people[source]
    local holder, name
    if snapshot then
        holder, name = Owned.holder(snapshot)
    end
    if before and before.holder == holder and before.name == name then
        return
    end
    if before then
        Owned.people[source] = nil
        if Owned.online[before.holder] == before then
            Owned.online[before.holder] = nil
        end
    end
    if not holder then
        if before then
            Keys.left(source)
            Keys.held[source] = nil
            Keys.drives[source] = nil
            Page.open[source] = nil
            if player(source) then
                net.emit(source, "onyx_cars:close")
                net.emit(source, "onyx_cars:mine", {})
                net.emit(source, "onyx_cars:drives")
            end
        end
        return
    end
    local who = { source = source, holder = holder, name = name }
    Owned.people[source], Owned.online[holder] = who, who
    if Owned.why() then
        return
    end
    for _, car in Owned.list do
        if car.owner == holder then
            if car.ownerName ~= name then
                car.ownerName = name
                Store.save(car)
            end
            Owned.put(car)   -- there may have been no room for it while they were away
        elseif car.keys[holder] and car.keys[holder].name ~= name then
            car.keys[holder].name = name
            Store.save(car, true)
        end
    end
    Keys.tell(source)
    Keys.moved(source)
    Garages.news(source)
end

local function begin()
    if placed or Owned.why() then
        return
    end
    placed = true
    Owned.placeAll()
    for source in Owned.people do
        Keys.tell(source)
        Keys.moved(source)
    end
    -- Games that said hello before the garages were read got an empty list.
    Garages.tellAll()
    for source in Garages.games do
        Garages.news(source)
    end
end

Onyx.OnPlayerLoaded(function(who)
    begin()
    sync(type(who) == "table" and who.source)
end)
Onyx.OnPlayerLeft(function(who)
    sync(type(who) == "table" and who.source)
end)
Onyx.OnPlayerReturned(function(who)
    sync(type(who) == "table" and who.source)
end)
on("onyx:ready", function()
    begin()
end)

on("player_car", function(who)
    local source = type(who) == "table" and number(who.id)
    if source and player(source) then
        Keys.moved(source)
    end
end)
on("player_left", function(who)
    local source = type(who) == "table" and number(who.id)
    set_timeout(0, function()
        if source and not player(source) then
            Keys.left(source)
            Keys.held[source] = nil
            Keys.drives[source] = nil
            Garages.games[source] = nil
        end
    end)
end)

-- ------------------------------------------------------------- from the games

for name, most in { act = 12, lock = 6, open = 6, wrecked = 6, hello = 6 } do
    net.limit("onyx_cars:" .. name, most, 5000)
end

local function playing(source)
    return not Owned.why() and Owned.people[source] ~= nil
end

net.on("onyx_cars:hello", function(source)
    net.emit(source, "onyx_cars:setup", { key = Config.key, lock = Config.lock_key, park = Config.park_key, command = Config.command, distance = Config.lock_distance })
    if playing(source) then
        Keys.tell(source)
        -- Their game started afresh: it has to hear about the engine again.
        Keys.held[source] = nil
        Keys.drives[source] = nil
        local car = Keys.inside[source]
        if car then
            car.driver = nil
        end
        Keys.moved(source)
    end
    Garages.hello(source)
end)
net.on("onyx_cars:open", function(source)
    Page.show(source)
end)
net.on("onyx_cars:chat", function(source)
    Page.open[source] = nil
    if playing(source) then
        Page.chat(source)
    end
end)
net.limit("onyx_cars:chat", 3, 5000)
net.on("onyx_cars:act", function(source, name, data)
    if playing(source) then
        Page.act(source, name, data)
    end
end)
net.on("onyx_cars:lock", function(source, id)
    if playing(source) and (id == nil or type(id) == "number") then
        Keys.toggle(source, id)
    end
end)
net.on("onyx_cars:wrecked", function(source, id)
    if type(id) == "number" and not Owned.why() then
        Keys.wrecked(source, id)
    end
end)

-- Any script can send this out: what counts is where they stand.
on("npc_interact", function(source, id)
    local garage = type(id) == "number" and Garages.byPerson[id]
    if garage and number(source) and Garages.at(source, garage.kind) == garage then
        Page.show(source, garage.kind)
    end
end)

-- ------------------------------------------------------------- the clock

set_interval(5000, function()
    begin()
    for source in table.clone(Owned.people) do
        sync(source)
    end
    if placed then
        Owned.tick()
        Page.refreshAll()
    end
end)

on("resource_started", function()
    if started then
        return   -- a script made it up: reading the cars again would put each there twice
    end
    started = true
    Page.commands()
    Store.open(function(cars, keys, highest, garages)
        if not cars then
            return print(`OWNED CARS ARE OFF: {keys}`)
        end
        Owned.load(cars, keys, highest)
        Garages.load(garages)
        print(`{#cars} owned cars`)
        begin()
    end)
end)

on("resource_stopping", function()
    if not Owned.ready then
        return
    end
    for _, car in Owned.list do
        if car.object then
            Owned.read(car, true)
        end
    end
    Store.last()
    -- A wreck that still lies there goes with the script, and is in repair already.
end)

Api()
