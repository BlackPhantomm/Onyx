-- Keeps every owned car in the database. In memory they are all there from the start,
-- and what changed is written together a little later.
Store = { dirty = {}, keysDirty = {}, busy = false, timer = false }

local BATCH = 40   -- FasterMP takes 64 statements at once

local function read(text)
    local ok, value = pcall(json.decode, text)
    return ok and type(value) == "table" and value or nil
end

-- done(cars, keys, highest number, garages), or done(nil, why).
function Store.open(done)
    db.transaction({
        -- owner is "c12" for character 12, "p3" for player 3 when there are no
        -- characters, and "" when nobody owns it. Cars are never deleted.
        [[CREATE TABLE IF NOT EXISTS cars(
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,
            label TEXT NOT NULL,
            model TEXT NOT NULL,
            section TEXT NOT NULL,
            number INTEGER NOT NULL,
            plate TEXT NOT NULL,
            owner TEXT NOT NULL,
            owner_name TEXT NOT NULL,
            look TEXT NOT NULL,
            place TEXT NOT NULL,
            locked INTEGER NOT NULL,
            state TEXT NOT NULL,
            since INTEGER NOT NULL,
            ready INTEGER NOT NULL,
            used INTEGER NOT NULL,
            created INTEGER NOT NULL)]],
        [[CREATE TABLE IF NOT EXISTS car_keys(
            car INTEGER NOT NULL,
            holder TEXT NOT NULL,
            name TEXT NOT NULL,
            since INTEGER NOT NULL,
            PRIMARY KEY(car, holder))]],
        -- kind is "garage" or "impound". The first spot is where its person stands.
        [[CREATE TABLE IF NOT EXISTS garages(
            id INTEGER PRIMARY KEY,
            kind TEXT NOT NULL,
            name TEXT NOT NULL,
            spots TEXT NOT NULL)]],
    }, function(ok, err)
        if not ok then
            return done(nil, err)
        end
        local cars, keys = {}, {}
        local function readKeys()
            db.all("SELECT car, holder, name, since FROM car_keys ORDER BY car, holder LIMIT 1000 OFFSET ?", { #keys }, function(rows, why)
                if not rows then
                    return done(nil, why)
                end
                for _, row in rows do
                    table.insert(keys, row)
                end
                if #rows == 1000 then
                    return readKeys()
                end
                db.scalar("SELECT COALESCE(MAX(id), 0) FROM cars", function(highest, wrong)
                    if wrong then
                        return done(nil, wrong)
                    end
                    db.all("SELECT * FROM garages ORDER BY id LIMIT 1000", {}, function(garages, reason)
                        if not garages then
                            return done(nil, reason)
                        end
                        for _, garage in garages do
                            garage.spots = read(garage.spots) or {}
                        end
                        done(cars, keys, highest, garages)
                    end)
                end)
            end)
        end
        -- Read in parts: an answer is at most 1 MiB. A car nobody owns is only
        -- needed when it has a number to give to somebody else.
        local function readCars(from)
            db.all("SELECT * FROM cars WHERE id > ? AND (owner <> '' OR number > 0) ORDER BY id LIMIT 200", { from }, function(rows, why)
                if not rows then
                    return done(nil, why)
                end
                for _, row in rows do
                    row.look = read(row.look) or {}
                    row.place = read(row.place) or {}
                    row.locked = row.locked == 1
                    row.ownerName, row.owner_name = row.owner_name, nil
                    row.keys = {}
                    table.insert(cars, row)
                end
                if #rows == 200 then
                    return readCars(rows[200].id)
                end
                readKeys()
            end)
        end
        readCars(0)
    end)
end

local SAVE = [[INSERT INTO cars(id, name, label, model, section, number, plate, owner, owner_name, look, place, locked, state, since, ready, used, created)
    VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET label = excluded.label, section = excluded.section, plate = excluded.plate, owner = excluded.owner,
    owner_name = excluded.owner_name, look = excluded.look, place = excluded.place, locked = excluded.locked,
    state = excluded.state, since = excluded.since, ready = excluded.ready, used = excluded.used]]

-- One car's statements: the car, and its keys when those changed.
local function statements(car, keysToo, into)
    table.insert(into, { query = SAVE, values = {
        car.id, car.name, car.label, car.model, car.section, car.number, car.plate, car.owner, car.ownerName,
        json.encode(car.look), json.encode(car.place), car.locked and 1 or 0,
        car.state, car.since, car.ready, car.used, car.created,
    } })
    if keysToo then
        table.insert(into, { query = "DELETE FROM car_keys WHERE car = ?", values = { car.id } })
        local rows, values = {}, {}
        for holder, key in car.keys do
            table.insert(rows, "(?, ?, ?, ?)")
            for _, value in { car.id, holder, key.name, key.since } do
                table.insert(values, value)
            end
        end
        if #rows > 0 then
            table.insert(into, { query = "INSERT INTO car_keys(car, holder, name, since) VALUES " .. table.concat(rows, ", "), values = values })
        end
    end
end

local function write(done)
    local list, cars, keys = {}, {}, {}
    for id, car in Store.dirty do
        if #list + 3 > BATCH then
            break
        end
        statements(car, Store.keysDirty[id], list)
        cars[id], keys[id] = car, Store.keysDirty[id]
        Store.dirty[id], Store.keysDirty[id] = nil, nil
    end
    if #list == 0 then
        return done and done(true)
    end
    db.transaction(list, function(ok, err)
        if not ok then
            -- Nothing is lost: it is all tried again.
            for id, car in cars do
                Store.dirty[id] = car
                Store.keysDirty[id] = Store.keysDirty[id] or keys[id]
            end
        end
        if done then
            done(ok, err)
        end
    end)
end

-- A garage is written at once, as it is now. When that fails it is tried again.
Store.garages = {}

local function writeGarages()
    local list, ids = {}, {}
    for id in Store.garages do
        if #list == BATCH then
            break
        end
        local garage = Garages.list[id]
        if garage then
            table.insert(list, { query = [[INSERT INTO garages(id, kind, name, spots) VALUES(?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET kind = excluded.kind, name = excluded.name, spots = excluded.spots]],
                values = { id, garage.kind, garage.name, json.encode(garage.spots) } })
        else
            table.insert(list, { query = "DELETE FROM garages WHERE id = ?", values = { id } })
        end
        table.insert(ids, id)
    end
    if #list == 0 then
        return
    end
    for _, id in ids do
        Store.garages[id] = nil
    end
    db.transaction(list, function(ok, err)
        if not ok then
            print(`CAN'T SAVE the garages: {err}. Trying again.`)
            for _, id in ids do
                Store.garages[id] = true
            end
            set_timeout(5000, writeGarages)
        end
    end)
end

function Store.saveGarage(id)
    Store.garages[id] = true
    writeGarages()
end

local function run()
    Store.timer = false
    if Store.busy then
        return
    end
    Store.busy = true
    write(function(ok, err)
        Store.busy = false
        if not ok then
            print(`CAN'T SAVE the owned cars: {err}. Trying again.`)
        end
        if next(Store.dirty) then
            Store.soon(ok and 50 or 5000)
        end
    end)
end

function Store.soon(ms)
    if not Store.timer then
        Store.timer = true
        set_timeout(ms or 500, run)
    end
end

function Store.save(car, keysToo)
    Store.dirty[car.id] = car
    if keysToo then
        Store.keysDirty[car.id] = true
    end
    Store.soon()
end

-- The resource stops: everything at once, without waiting for an answer.
function Store.last()
    writeGarages()
    while next(Store.dirty) do
        write()
    end
end
