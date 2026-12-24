-- Everything staff can do. The menu and the commands both end up in Admin.run, so
-- there is one place that checks, and one that writes it down.
--
--   what    the name in Config.ranks that is needed
--   target  it is about a player
--   above   only for a player of a lower rank
--   run     fn(ctx) gives true and what to say, or false and why not
local actions = Admin.actions

local function whole(n, least, most)
    return type(n) == "number" and n % 1 == 0 and n >= least and n <= most
end

-- ------------------------------------------------- what a game is asked to do
-- Moving, healing and so on happen in the player's own game. Each ask has a number,
-- and the answer goes to whoever asked, so that a refusal never goes unseen.
local asks, asked = {}, 0

local function ask(target, kind, data, by)
    asked += 1
    data = data or {}
    data.kind, data.n = kind, asked
    asks[asked] = { by = by, target = target, name = Admin.name(target), kind = kind, at = now() }
    net.emit(target, "onyx_admin:do", data)
end

Admin.ask = ask

local function answer(a, ok, text)
    if a.by and a.by ~= 0 and player(a.by) then
        net.emit(a.by, "onyx_admin:result", { ok = ok, text = text })
    elseif a.by == 0 and not ok then
        print(text)
    end
end

net.on("onyx_admin:done", function(sender, n, ok, why)
    local a = type(n) == "number" and asks[n]
    if not a or a.target ~= sender then
        return
    end
    asks[n] = nil
    if ok ~= true then
        answer(a, false, `{a.name}'s game didn't do it ({a.kind}): {Admin.clean(why, 100)}`)
    end
end)
net.limit("onyx_admin:done", 30, 10000)

-- ------------------------------------------------------------ powers of staff
local function tellHidden(source, on, to)
    for _, p in to and { { id = to } } or players() do
        if p.id ~= source then
            net.emit(p.id, "onyx_admin:hide", source, on)
        end
    end
end

function Admin.sendHidden(to)
    for source, state in Admin.states do
        if state.invisible then
            tellHidden(source, true, to)
        end
    end
end

function Admin.dropPowers(source)
    local state = Admin.state(source)
    net.emit(source, "onyx_admin:found", false)     -- the radar goes dark
    if state.godmode then
        state.godmode = nil
        anticheat.exempt(source, false)
        ask(source, "godmode", { on = false })
    end
    if state.noclip then
        state.noclip = nil
        ask(source, "noclip", { on = false })
    end
    if state.invisible then
        state.invisible = nil
        tellHidden(source, false)
    end
    if spectating(source) then
        spectate(source, nil)
    end
end

actions.duty = {
    what = "players", noDuty = true,
    run = function(ctx)
        if ctx.source == 0 then
            return false, "The console is always on duty."
        end
        local state = Admin.state(ctx.source)
        local on = ctx.data.on
        if type(on) ~= "boolean" then
            on = not state.duty
        end
        if not on then
            Admin.dropPowers(ctx.source)
        end
        state.duty = on or nil
        return true, on and "You are on duty." or "You are off duty."
    end,
}

actions.noclip = {
    what = "noclip",
    run = function(ctx)
        if ctx.source == 0 then
            return false, "The console can't fly."
        end
        local state = Admin.state(ctx.source)
        state.noclip = not state.noclip or nil
        ask(ctx.source, "noclip", { on = state.noclip == true }, ctx.source)
        return true, state.noclip and "Noclip on. Space goes up, Ctrl down." or "Noclip off."
    end,
}

actions.invisible = {
    what = "invisible",
    run = function(ctx)
        if ctx.source == 0 then
            return false, "Nobody sees the console."
        end
        local state = Admin.state(ctx.source)
        state.invisible = not state.invisible or nil
        tellHidden(ctx.source, state.invisible == true)
        return true, state.invisible and "The others can't see you now." or "The others see you again."
    end,
}

actions.spectate = {
    what = "spectate", target = true, above = true,
    run = function(ctx)
        if ctx.source == 0 then
            return false, "The console can't watch."
        end
        local ok, why = spectate(ctx.source, ctx.target)
        if ok ~= true then
            return false, `Can't watch {ctx.name}: {why}.`
        end
        return true, `Watching {ctx.name}. /aspectate stops it.`
    end,
}

actions.unspectate = {
    what = "spectate",
    run = function(ctx)
        if ctx.source == 0 or not spectating(ctx.source) then
            return false, "You aren't watching anybody."
        end
        spectate(ctx.source, nil)
        return true, "You stopped watching."
    end,
}

-- ------------------------------------------------------------ about a player
local function place(source)
    local p = source ~= 0 and player(source)
    local pos = p and p.pos
    return pos and { x = pos.x, y = pos.y, z = pos.z }, p and p.zone
end
Admin.place = place

actions["goto"] = {
    what = "goto", target = true,
    run = function(ctx)
        if ctx.source == ctx.target then
            return false, "That is you."
        end
        local at, zone = place(ctx.target)
        local _, mine = place(ctx.source)
        if ctx.source == 0 or not at then
            return false, `Nobody knows yet where {ctx.name} is.`
        end
        if zone ~= mine then
            return false, `{ctx.name} is in another zone ({zone}).`
        end
        ask(ctx.source, "teleport", at, ctx.source)
        return true, `Going to {ctx.name}.`
    end,
}

actions.bring = {
    what = "bring", target = true, above = true,
    run = function(ctx)
        if ctx.source == ctx.target then
            return false, "That is you."
        end
        local at, zone = place(ctx.source)
        local _, theirs = place(ctx.target)
        if not at then
            return false, "Nobody knows yet where you are."
        end
        if zone ~= theirs then
            return false, `{ctx.name} is in another zone ({theirs}).`
        end
        ask(ctx.target, "teleport", at, ctx.source)
        notice(ctx.target, `Staff moved you: {ctx.reason}`)
        return true, `Bringing {ctx.name} to you.`
    end,
}

actions.message = {
    what = "message", target = true,
    run = function(ctx)
        if ctx.reason == "" then
            return false, "What do you want to say?"
        end
        notice(ctx.target, `[Staff] {ctx.reason}`)
        return true, `Told {ctx.name}.`
    end,
}

actions.freeze = {
    what = "freeze", target = true, above = true,
    run = function(ctx)
        local state = Admin.state(ctx.target)
        state.frozen = true
        ask(ctx.target, "freeze", { on = true }, ctx.source)
        return true, `Asked {ctx.name}'s game to hold them still.`
    end,
}

actions.unfreeze = {
    what = "freeze", target = true, above = true, free = true,
    run = function(ctx)
        Admin.state(ctx.target).frozen = nil
        ask(ctx.target, "freeze", { on = false }, ctx.source)
        return true, `{ctx.name} can move again.`
    end,
}

actions.heal = {
    what = "heal", target = true,
    run = function(ctx)
        anticheat.note_heal(ctx.target)
        ask(ctx.target, "heal", nil, ctx.source)
        return true, `Asked {ctx.name}'s game to heal them.`
    end,
}

actions.godmode = {
    what = "godmode", target = true, above = true,
    run = function(ctx)
        local state = Admin.state(ctx.target)
        state.godmode = not state.godmode or nil
        local on = state.godmode == true
        anticheat.exempt(ctx.target, on)
        ask(ctx.target, "godmode", { on = on }, ctx.source)
        return true, on and `Nothing hurts {ctx.name} now.` or `{ctx.name} can be hurt again.`
    end,
}

actions.disarm = {
    what = "disarm", target = true, above = true,
    run = function(ctx)
        ask(ctx.target, "disarm", nil, ctx.source)
        return true, `Asked {ctx.name}'s game to take the weapon in their hand.`
    end,
}

actions.skin = {
    what = "skin", target = true, above = true,
    run = function(ctx)
        local model = ctx.data.model
        if model ~= "reset" and not (type(model) == "string" and #model <= 16 and string.match(model, "^%x+$")) then
            return false, `A model is up to 16 letters a-f and digits, or "reset".`
        end
        ask(ctx.target, "skin", { model = model }, ctx.source)
        return true, `Asked {ctx.name}'s game to change how they look.`
    end,
}

actions.wanted = {
    what = "wanted", target = true, above = true,
    run = function(ctx)
        local level = ctx.data.level
        if not whole(level, 0, 6) then
            return false, "Wanted goes from 0 to 6."
        end
        if not wanted.set(ctx.target, level) then
            return false, "It wasn't taken. Wanted levels may be off here."
        end
        return true, level == 0 and `{ctx.name} isn't wanted any more.` or `{ctx.name} has {level} stars.`
    end,
}

actions.money = {
    what = "money", target = true, above = true,
    run = function(ctx)
        local p, why = Onyx.GetPlayer(ctx.target)
        local change = ({ add = "AddMoney", remove = "RemoveMoney", set = "SetMoney" })[ctx.data.how or ""]
        if not p then
            return false, `Not done: {why}`
        end
        if not change then
            return false, "Add, remove or set?"
        end
        local now, refused = p[change](p, ctx.data.account, ctx.data.amount, `{Admin.name(ctx.source)}: {ctx.reason}`)
        if not now then
            return false, ({
                not_enough = `{ctx.name} doesn't have that much.`,
                bad_amount = "The amount has to be a whole number.",
                xel_keeps_it = "XEL keeps the money here. Use XEL's own commands.",
                not_allowed = "This menu may not change money: onyx allow onyx_admin money",
            })[refused] or `Not done: {refused}`
        end
        return true, `{ctx.name} now has ${now} in {ctx.data.account}.`
    end,
}

actions.job = {
    what = "job", target = true, above = true,
    run = function(ctx)
        local p, why = Onyx.GetPlayer(ctx.target)
        if not p then
            return false, `Not done: {why}`
        end
        local ok, refused = p:SetJob(ctx.data.job, ctx.data.grade)
        if not ok then
            return false, ({
                no_such_job = "There is no such job.",
                no_such_grade = "That job has no such grade.",
                xel_keeps_it = "XEL keeps the jobs here. Use XEL's own commands.",
                not_allowed = "This menu may not change jobs: onyx allow onyx_admin jobs",
            })[refused] or `Not done: {refused}`
        end
        local job = p:GetJob()
        return true, `{ctx.name} is now {job.label}, {job.grade.label}.`
    end,
}

actions.gang = {
    what = "gang", target = true, above = true,
    run = function(ctx)
        local p, why = Onyx.GetPlayer(ctx.target)
        if not p then
            return false, `Not done: {why}`
        end
        local ok, refused = p:SetGang(ctx.data.gang, ctx.data.grade)
        if not ok then
            return false, ({
                no_such_gang = "There is no such gang.",
                no_such_grade = "That gang has no such grade.",
                xel_keeps_it = "Gangs are off with XEL.",
                not_allowed = "This menu may not change gangs: onyx allow onyx_admin gangs",
            })[refused] or `Not done: {refused}`
        end
        local gang = p:GetGang()
        return true, gang.name == "none" and `{ctx.name} is in no gang now.` or `{ctx.name} is now in {gang.label}, {gang.grade.label}.`
    end,
}

actions.kick = {
    what = "kick", target = true, above = true,
    run = function(ctx)
        if not kick(ctx.target, ctx.reason) then
            return false, "The kick didn't go through."
        end
        return true, `{ctx.name} was kicked.`
    end,
}

-- For someone who is here (target) or who left lately (data.recent).
actions.ban = {
    what = "ban",
    run = function(ctx)
        local who
        if ctx.data.recent ~= nil then
            for _, left in Bans.recent do
                if left.id == ctx.data.recent then
                    who = left
                end
            end
        elseif type(ctx.data.target) == "number" then
            local p = player(ctx.data.target)
            who = p and Bans.who(p, Admin.level(p.id))
        end
        if not who then
            return false, "They aren't here any more. Look under \"Left lately\"."
        end
        ctx.name = who.name
        if who.level >= Admin.level(ctx.source) then
            return false, `{who.name} has your rank or a higher one.`
        end
        local hours = ctx.data.hours
        if type(hours) ~= "number" or hours ~= hours or hours < 0 or hours > 876000 or (hours > 0 and hours < 0.01) then
            return false, "How many hours? 0 is for good."
        end
        if ctx.source ~= 0 then
            local most = Config.max_ban_hours[Admin.rank(ctx.source) or ""]
            if not most then
                return false, "Your rank can't ban."
            elseif most ~= "forever" and (hours == 0 or hours > most) then
                return false, `Your rank can ban for {most} hours at most.`
            end
        end
        local ban, why = Bans.add(who, hours, ctx.reason, Admin.name(ctx.source))
        if not ban then
            return false, why
        end
        -- Everyone here with that key or account.
        for _, p in players() do
            local other = Bans.who(p)
            if (who.key and other.key == who.key) or (who.fluxer and other.fluxer == who.fluxer) then
                kick(p.id, `Banned {Bans.text(ban)}: {ctx.reason}`)
            end
        end
        return true, `{who.name} is banned {Bans.text(ban)}.`
    end,
}

actions.unban = {
    what = "ban",
    run = function(ctx)
        local ban = Bans.remove(ctx.data.id)
        if not ban then
            return false, "There is no such ban."
        end
        ctx.name = ban.name
        return true, `{ban.name} isn't banned any more.`
    end,
}

-- ---------------------------------------------------------------------- cars
local CAR_SAYS = {
    no_such_car = "There is no such car.",
    not_loaded = "They have to be playing first.",
    not_saved = "Nothing is saved for them now, so they can't own a car.",
    no_place = "There is no room for a car there.",
    bad_plate = "A plate is 1 to 8 letters, digits and spaces.",
    plate_taken = "Another car has that plate.",
    no_plates_left = "There are no free plates left.",
    in_repair = "That car is in repair.",
    not_in_repair = "That car isn't in repair.",
    somebody_inside = "Somebody is in that car.",
    in_garage = "That car is in a garage already.",
    impounded = "That car is at the impound lot. Free it first.",
    not_impounded = "That car isn't at the impound lot.",
    no_garage = "There is no garage yet.",
    not_allowed = "onyx_admin may not change owned cars. In the console: onyx allow onyx_admin cars",
}
local function carSays(why)
    return CAR_SAYS[why] or `Not done: {why or "the car script isn't running"}.`
end
Admin.carSays = carSays

-- "a Benson", "an Ambulance"
local function a(label)
    return (string.match(label, "^[AEIOUaeiou]") and "an " or "a ") .. label
end

-- The car they own that the menu named by its record, or a command by its plate.
local function theirs(ctx)
    local id, plate, why = ctx.data.id, ctx.data.plate, nil
    local car
    if whole(id, 1, 2 ^ 53) then
        car, why = call("onyx_cars", "GetOwnedCar", id)
    elseif type(plate) == "string" then
        car, why = call("onyx_cars", "GetCarByPlate", plate)
    else
        why = "no_such_car"
    end
    if not car then
        return nil, carSays(why)
    end
    for _, own in call("onyx_cars", "GetCars", ctx.target) or {} do
        if own.id == car.id then
            ctx.text = `{car.label} {car.plate}`
            return car
        end
    end
    return nil, `{ctx.name} doesn't own that car.`
end

actions.car_keep = {
    what = "own_car", target = true, above = true,
    run = function(ctx)
        local name, plate = ctx.data.model, ctx.data.plate
        local def = type(name) == "string" and call("onyx_cars", "GetCar", name)
        if not def then
            return false, CAR_SAYS.no_such_car
        end
        ctx.text = def.label
        if plate ~= nil and type(plate) ~= "string" then
            return false, CAR_SAYS.bad_plate
        elseif plate and string.match(plate, "^%s*$") then
            plate = nil
        end
        local car, why = call("onyx_cars", "GiveCar", ctx.target, name, { plate = plate })
        if not car then
            if why == "none_left" then
                return false, if def.count == 1 then `Someone already owns the {def.label}.` else `All {def.count} of the {def.label} are taken.`
            end
            return false, carSays(why)
        end
        return true, `{ctx.name} owns {a(car.label)} now. Plate {car.plate}.`
    end,
}

actions.car_take = {
    what = "own_car", target = true, above = true,
    run = function(ctx)
        local car, why = theirs(ctx)
        if not car then
            return false, why
        end
        car, why = call("onyx_cars", "TakeCar", car.id, { text = `Staff took away your {car.label}.` })
        if not car then
            return false, carSays(why)
        end
        return true, `{ctx.name} doesn't own the {car.label} any more.`
    end,
}

actions.car_fix = {
    what = "own_car", target = true,
    run = function(ctx)
        local car, why = theirs(ctx)
        if not car then
            return false, why
        end
        local ok, wrong = call("onyx_cars", "RepairCar", car.id)
        if not ok then
            return false, carSays(wrong)
        end
        return true, `The {car.label} is ready again.`
    end,
}

actions.car_bring = {
    what = "car", target = true,
    run = function(ctx)
        local car, why = theirs(ctx)
        if not car then
            return false, why
        end
        local ok, wrong = call("onyx_cars", "BringCar", car.id, ctx.target)
        if not ok then
            return false, carSays(wrong)
        end
        return true, `The {car.label} is next to {ctx.name} now.`
    end,
}

-- Into its garage, or while there are none, to where it was parked.
actions.car_home = {
    what = "car", target = true, above = true,
    run = function(ctx)
        local car, why = theirs(ctx)
        if not car then
            return false, why
        end
        local ok, where = call("onyx_cars", "SendHome", car.id)
        if not ok then
            return false, carSays(where)
        end
        return true, `The {car.label} is back {if where then `in {where}` else "where it was parked"}.`
    end,
}

-- Out of the impound lot without paying.
actions.car_free = {
    what = "own_car", target = true,
    run = function(ctx)
        local car, why = theirs(ctx)
        if not car then
            return false, why
        end
        local ok, where = call("onyx_cars", "FreeCar", car.id)
        if not ok then
            return false, carSays(where)
        end
        return true, `The {car.label} is back in {where}. Nothing was charged.`
    end,
}

-- The car they are in, as a line for onyx_cars/sections/custom.luau.
actions.car_look = {
    what = "car", target = true,
    run = function(ctx)
        local p = player(ctx.target)
        local object = p and type(p.car) == "table" and p.car.object
        if not object then
            return false, `{ctx.name} isn't in a shared car.`
        end
        local look = car_props(object)
        if not look or not look.kit or not look.parts then
            return false, "The game hasn't read that car's look yet. Try again in a moment."
        end
        local parts = {}
        for _, part in look.parts do
            table.insert(parts, string.format("{ %q, %q }", tostring(part[1]), tostring(part[2])))
        end
        print("A car for resources/onyx_cars/sections/custom.luau. Give it a name, a label and a plate of its own:")
        print(string.format('{ name = "my_car", label = "My Car", model = %q, count = 1, kit = %q, parts = { %s } },',
            tostring(look.model), tostring(look.kit), table.concat(parts, ", ")))
        return true, "The look is in the server log. Paste it into sections/custom.luau."
    end,
}

actions.car_repair = {
    what = "car", target = true,
    run = function(ctx)
        ask(ctx.target, "car_repair", nil, ctx.source)
        return true, `Asked {ctx.name}'s game to repair their car.`
    end,
}
actions.car_flip = {
    what = "car", target = true,
    run = function(ctx)
        ask(ctx.target, "car_flip", nil, ctx.source)
        return true, `Asked {ctx.name}'s game to put their car on its wheels.`
    end,
}
actions.car_delete = {
    what = "car", target = true, above = true,
    run = function(ctx)
        local p = player(ctx.target)
        local object = p and type(p.car) == "table" and p.car.object
        if not object then
            return false, `{ctx.name} isn't in a shared car.`
        end
        -- One that somebody owns is never deleted. It goes back to where it was parked.
        local owned = call("onyx_cars", "GetCarByObject", object)
        if owned then
            ctx.text = owned.plate
            local ok, where = call("onyx_cars", "SendHome", owned.id)
            if not ok then
                return false, carSays(where)
            end
            return true, `{owned.owner_name} owns that {owned.label}, so it went back to {where or "where it was parked"}.`
        end
        if not remove_object(object) then
            return false, "The server wouldn't take that car away. It may belong to another script."
        end
        return true, `{ctx.name}'s car is gone.`
    end,
}
actions.car_spawn = {
    what = "car", target = true,
    run = function(ctx)
        -- A name from onyx_cars, or a model.
        local car = type(ctx.data.model) == "string" and call("onyx_cars", "GetCar", ctx.data.model)
        local model = car and car.model or ctx.data.model
        if type(model) ~= "string" or #model > 16 or not string.match(model, "^%x+$") then
            return false, "There is no such car."
        end
        -- One from the custom list comes with its saved look.
        local options = car and car.kit and { handoff = true, props = { kit = car.kit, parts = car.parts } } or nil
        if not spawn_car(ctx.target, string.lower(model), options) then
            return false, `The car didn't come. {ctx.name} may have too many, or isn't in the world yet.`
        end
        return true, `A {car and car.label or "car"} for {ctx.name}.`
    end,
}

-- ----------------------------------------------------------- the whole server
local SWITCHES = { cops = "set_cops", nameplates = "set_nameplates" }
local AMOUNTS = { traffic = "set_traffic", people = "set_people" }
local WEATHERS = { "sunny", "clear", "clouds", "overcast", "fog", "drizzle", "rain", "thunder", "hurricane", "none", "cycle" }
Admin.weathers = WEATHERS

actions.world = {
    what = "world",
    run = function(ctx)
        local set, value = ctx.data.set, ctx.data.value
        local ok, why
        if set == "time" then
            local h, m = string.match(type(value) == "string" and value or "", "^(%d%d):(%d%d)$")
            if not h or tonumber(h) > 23 or tonumber(m) > 59 then
                return false, "The time looks like 21:30."
            end
            ok, why = world.set_time(value)
        elseif set == "weather" then
            if not table.find(WEATHERS, value) then
                return false, `The weather is one of: {table.concat(WEATHERS, ", ")}.`
            end
            ok, why = world.set_weather(value)
        elseif AMOUNTS[set] then
            if type(value) ~= "number" or not (value >= 0 and value <= 1) then
                return false, "That goes from 0 to 1."
            end
            ok, why = world[AMOUNTS[set]](value)
        elseif SWITCHES[set] then
            if type(value) ~= "boolean" then
                return false, "On or off?"
            end
            ok, why = world[SWITCHES[set]](value)
        else
            return false, "Use time, weather, traffic, people, cops or nameplates."
        end
        if ok ~= true then
            return false, `Not done: {why or "the server refused"}`
        end
        ctx.text = `{set} {value}`
        return true, `Set {set} to {if value == true then "on" elseif value == false then "off" else value}.`
    end,
}

-- ------------------------------------------------- garages and the impound lot
-- onyx_cars keeps them. Cars come out where staff stand, or where the car they sit
-- in stands, facing the same way.
local function count(n, word)
    return `{n} {word}{n == 1 and "" or "s"}`
end

local function garageSays(why, garage)
    local _, _, apart = call("onyx_cars", "GetGarages")
    local SAYS = {
        not_loaded = "Nobody knows yet where you are.",
        no_such_garage = "That garage isn't there any more.",
        bad_name = "A name is 1 to 32 letters.",
        name_taken = "Another place has that name.",
        too_near = `There is {garage or "a garage"} within {apart or 30} m already.`,
        too_far = `That is too far from {garage}. All its spots are close together.`,
        spot_there = "There is a spot right here already.",
        too_many = `{garage} has as many spots as it can have.`,
        not_saved = "Nothing is saved now, so there can be no garages.",
        not_allowed = CAR_SAYS.not_allowed,
    }
    return SAYS[why] or `Not done: {why or "the car script isn't running"}.`
end

-- The one the menu named by its number, or a command by its name.
local function garageOf(ctx, kind)
    local id, name = ctx.data.id, ctx.data.name
    local list, why = call("onyx_cars", "GetGarages")
    if not list then
        return nil, garageSays(why)
    end
    for _, garage in list do
        local named = id == nil and type(name) == "string" and string.lower(name) == string.lower(garage.name)
        if (garage.id == id or named) and (not kind or garage.kind == kind) then
            ctx.text = garage.name
            return garage
        end
    end
    return nil, garageSays("no_such_garage")
end

actions.garage_make = {
    what = "world",
    run = function(ctx)
        local garage, why = call("onyx_cars", "MakeGarage", ctx.source, ctx.data.label)
        if not garage then
            return false, garageSays(why, "a garage or the impound lot")
        end
        return true, `{garage.name} is on the map.`
    end,
}

actions.garage_spot = {
    what = "world",
    run = function(ctx)
        local garage, why = garageOf(ctx)
        if not garage then
            return false, why
        end
        local now, wrong = call("onyx_cars", "AddGarageSpot", garage.id, ctx.source)
        if not now then
            return false, garageSays(wrong, garage.name)
        end
        return true, `Spot added. {garage.name} has {now.spots} now.`
    end,
}

actions.garage_name = {
    what = "world",
    run = function(ctx)
        local garage, why = garageOf(ctx, "garage")
        if not garage then
            return false, why
        end
        local now, wrong = call("onyx_cars", "RenameGarage", garage.id, ctx.data.label)
        if not now then
            return false, garageSays(wrong)
        end
        return true, `{garage.name} is called {now.name} now.`
    end,
}

actions.garage_remove = {
    what = "world",
    run = function(ctx)
        local garage, why = garageOf(ctx, "garage")
        if not garage then
            return false, why
        end
        local cars, to = call("onyx_cars", "RemoveGarage", garage.id)
        if not cars then
            if to == "last_garage" then
                return false, `That's the last garage, and {count(garage.cars, "car")} {garage.cars == 1 and "is" or "are"} inside. Make another one first.`
            end
            return false, garageSays(to)
        end
        return true, `{garage.name} removed.{if cars > 0 then ` {count(cars, "car")} moved to {to}.` else ""}`
    end,
}

actions.garage_go = {
    what = "world",
    run = function(ctx)
        local garage, why = garageOf(ctx)
        if not garage then
            return false, why
        end
        local at, zone = place(ctx.source)
        if not at then
            return false, garageSays("not_loaded")
        elseif (zone or 0) ~= garage.zone then
            return false, `{garage.name} is in another zone ({garage.zone}).`
        end
        ask(ctx.source, "teleport", { x = garage.x, y = garage.y, z = garage.z }, ctx.source)
        return true, `Going to {garage.name}.`
    end,
}

-- There is one lot. Made again, it moves here.
actions.impound_put = {
    what = "world",
    run = function(ctx)
        local lot, why = call("onyx_cars", "PutImpound", ctx.source)
        if not lot then
            return false, garageSays(why)
        end
        return true, "The impound lot is here now."
    end,
}

-- Phantom Doorlock's own editor. This menu closes first, so both don't want the mouse.
actions.doors_open = {
    what = "world",
    quiet = true,    -- the editor itself is the answer
    run = function(ctx)
        if not call("phantomdoorlock", "GetStatus") then
            return false, "Phantom Doorlock isn't running."
        end
        ask(ctx.source, "close", {})
        local ok, why = call("phantomdoorlock", "OpenEditor", ctx.source)
        if not ok then
            return false, why == "not_allowed" and "Phantom Doorlock doesn't let you change doors." or "The door editor couldn't open."
        end
        return true, "opened the door editor"
    end,
}

actions.announce = {
    what = "announce",
    run = function(ctx)
        if ctx.reason == "" then
            return false, "What do you want to say?"
        end
        for _, p in players() do
            net.emit(p.id, "onyx_admin:announce", ctx.reason)
        end
        return true, "Everybody was told."
    end,
}

actions.restart = {
    what = "restart",
    run = function(ctx)
        local name = ctx.data.name
        -- It goes into a console line, so nothing but a plain name.
        if type(name) ~= "string" or #name > 64 or not string.match(name, "^[%w_%-]+$") then
            return false, "Which script? Only its name."
        end
        if table.find(Config.protected, name) then
            return false, `{name} is protected. Restart it from the server console.`
        end
        ctx.text = name
        execute(`restart {name}`)
        return true, `Restarting {name}. The server console says how it went.`
    end,
}

-- ------------------------------------------------------------- one way in
-- data comes from a player's game: nothing in it is to be believed.
function Admin.run(source, name, data)
    local action = type(name) == "string" and actions[name]
    if not action then
        return false, "There is no such thing to do."
    end
    data = type(data) == "table" and data or {}
    if action.noDuty then
        if source ~= 0 and not Admin.can(source, action.what) then
            return false, "You are not staff here."
        end
    else
        local ok, why = Admin.may(source, action.what)
        if not ok then
            return false, why
        end
    end
    local ctx = { source = source, data = data, reason = Admin.clean(data.reason, 160) }
    if action.target then
        ctx.target = data.target
        local p = type(ctx.target) == "number" and ctx.target % 1 == 0 and ctx.target > 0 and ctx.target < 4294967296 and player(ctx.target)
        if not p then
            return false, "They aren't here any more."
        end
        ctx.name = Admin.clean(p.name, 48)
        if action.above then
            local ok, why = Admin.above(source, ctx.target)
            if not ok then
                return false, why
            end
        end
    end
    if Config.reason[name] and ctx.reason == "" then
        return false, "Say why first. It goes in the log."
    end

    local ran, ok, text = pcall(action.run, ctx)
    if not ran then
        print(`error in {name}: {ok}`)
        ok, text = false, "Something went wrong. The server console has it."
    end
    -- What was tried and refused is written down too.
    local about = (ctx.name and ` {ctx.name}` or "") .. (ctx.text and ` {ctx.text}` or "")
    local why = ctx.reason ~= "" and ` ({ctx.reason})` or ""
    Admin.log(source, `{name}{about}{why}: {text}`, ctx.target, { action = name, ok = ok == true })
    return ok == true, text
end

set_interval(5000, function()
    for n, a in asks do
        if now() - a.at > 10 then
            asks[n] = nil
            if player(a.target) then
                answer(a, false, `{a.name}'s game didn't answer ({a.kind}).`)
            end
        end
    end
    -- Not staff any more: nothing stays switched on.
    for source, state in Admin.states do
        if state.duty and Admin.level(source) == 0 and call("onyx", "IsReady") then
            Admin.dropPowers(source)
            state.duty = nil
        end
    end
end)

on("player_left", function(p)
    local source = type(p) == "table" and p.id
    if type(source) == "number" and Admin.states[source] and not player(source) then
        if Admin.states[source].invisible then
            tellHidden(source, false)   -- the next one with this number is seen
        end
        Admin.states[source] = nil
    end
end)
