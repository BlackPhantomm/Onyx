-- The places on the map: counters, desks, stands. A script says what kinds there are,
-- an admin puts them down with /place, and the script hears who uses one. What a game
-- asks for is checked here: who it is, how far away, and which job they have.
-- Created by BlckPhantom
Places = {}

local E = "onyx_ui:"
local words, number = Screens.words, Screens.number
local POSES = { hands_up = true, cower = true, stand = true }
local FIELDS = { text = true, number = true, select = true, check = true }
local OWN = { name = true, sign = true, radius = true }   -- what the form of /place asks itself
local REACH, AIM = 3, 15          -- metres beyond the radius; metres for a gun pointed at them
local USE_EVERY, AIM_EVERY = 0.7, 0.5
local PART = 50                   -- places in one message to a game
local BATCH = 40                  -- FasterMP takes 64 statements at once
local LOOK_EVERY = 4000           -- how often to look which scripts still run, in ms
local STAFF = "admin"

local kinds = {}                  -- type -> what its script said about it
local places = {}                 -- id -> place
local last = 0                    -- the highest id ever, so that none comes back
local loaded = false
local games = {}                  -- source -> the list their game has, as text
local used, aimed = {}, {}        -- source -> when

local function plain(value, most)
    return type(value) == "string" and #value <= most and string.match(value, "^[%w_-]+$") ~= nil
end

-- A name as it is, not cut off: two long ones could become the same.
local function named(value, most)
    return type(value) == "string" and string.find(value, "%S") and (utf8.len(value) or 1e9) <= most
end

local function spot(x, y, z)
    for _, value in { x or "", y or "", z or "" } do
        if not number(value) or math.abs(value) > 1e5 then
            return false
        end
    end
    return true
end

-- A copy of the data and nothing else, or nil when it can't be kept.
local function data(value)
    if value == nil then
        return {}
    end
    if type(value) ~= "table" then
        return nil
    end
    local ok, text = pcall(json.encode, value)
    return ok and #text <= 8192 and json.decode(text) or nil
end

-- Whoever stands at a place, as the number a game knows the model by: a place names a model
-- ("s_m_x_aa_shopkeeperbodega_00"), gives the number itself, or says "random" for somebody
-- ordinary, the same one in every game. Nil for nobody, and for a name the game doesn't have.
local ANYBODY = {
    "a_m_y_aa_genpop_casual_mixed_mid_00", "a_f_y_aa_genpop_casual_mixed_mid_00",
    "a_m_y_aa_streetwear_casual_mixed_mid_00", "a_f_y_aa_streetwear_casual_mixed_mid_00",
    "a_m_y_aa_hipsterarty_casual_mixed_mid_00", "a_f_y_aa_hipsterarty_casual_mixed_mid_00",
    "a_m_y_aa_tourist_casual_mixed_mid_00", "a_m_y_aa_genpopcuban_casual_mixed_mid_00",
}

local function person(name, id)
    if type(name) ~= "string" or name == "" or name == "none" then
        return nil
    end
    name = string.lower(name)
    if name == "random" then
        name = ANYBODY[(id or 0) % #ANYBODY + 1]
    end
    if People[name] then
        return People[name]
    end
    if #name <= 16 and string.match(name, "^%x+$") then
        return string.rep("0", 16 - #name) .. name
    end
    return nil
end

local function radius(place)
    local own, kind = place.data.radius, kinds[place.type]
    return number(own) and math.clamp(own, 0.5, 50) or kind and kind.radius or 2
end

-- What a script gets to see of a place.
local function public(place)
    local kind = kinds[place.type]
    return {
        id = place.id, type = place.type, name = place.name, sign = place.sign,
        label = place.sign or kind and kind.label or place.type,
        x = place.x, y = place.y, z = place.z, heading = place.heading,
        radius = radius(place), data = place.data,
    }
end

local function sorted(kind)
    local list = {}
    for _, place in places do
        if not kind or place.type == kind then
            table.insert(list, place)
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- Saving ---------------------------------------------------------------------------------

local dirty, writing, waiting = {}, false, false

local function statements()
    local list, ids = {}, {}
    for id in dirty do
        local p = places[id]
        if p then
            table.insert(list, { [[INSERT INTO places(id, type, name, sign, x, y, z, heading, data) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET name = excluded.name, sign = excluded.sign, x = excluded.x, y = excluded.y,
                z = excluded.z, heading = excluded.heading, data = excluded.data]],
                { p.id, p.type, p.name, p.sign or "", p.x, p.y, p.z, p.heading, json.encode(p.data) } })
        else
            table.insert(list, { "DELETE FROM places WHERE id = ?", { id } })
        end
        table.insert(ids, id)
        if #ids == BATCH then
            break
        end
    end
    table.insert(list, { "INSERT INTO numbers(name, value) VALUES('last', ?) ON CONFLICT(name) DO UPDATE SET value = excluded.value", { last } })
    return list, ids
end

local function save()
    if writing or not next(dirty) then
        return
    end
    writing = true
    local list, ids = statements()
    for _, id in ids do
        dirty[id] = nil
    end
    db.transaction(list, function(ok, why)
        writing = false
        if not ok then
            for _, id in ids do
                dirty[id] = true
            end
            print(`[onyx_ui] CAN'T SAVE the places: {why}. Trying again.`)
            set_timeout(5000, save)
            return
        end
        save()
    end)
end

-- What the games show --------------------------------------------------------------------

local function mayUse(place, kind, job)
    if not kind.jobs then
        return true
    end
    if type(kind.jobs) == "table" then
        return job ~= nil and table.find(kind.jobs, job) ~= nil
    end
    local wanted = place.data.job
    if wanted == nil or wanted == "" then
        return kind.jobs == "optional"
    end
    return wanted == job
end

local function jobOf(source)
    local who = Onyx.GetPlayer(source)
    local job = who and who:GetJob()
    return job and job.name or nil
end

local function listFor(job)
    local list = {}
    for _, place in sorted() do
        local kind = kinds[place.type]
        if kind and not kind.hidden and mayUse(place, kind, job) then
            table.insert(list, {
                id = place.id, label = place.sign or kind.label, prompt = kind.prompt,
                x = place.x, y = place.y, z = place.z, heading = place.heading,
                radius = radius(place), ped = person(kind.ped, place.id), blip = kind.blip,
                quiet = (kind.quiet or not kind.fn) and true or nil, aim = kind.aim, pose = place.pose,
            })
        end
    end
    return list
end

local function tellGame(source, made)
    local job = jobOf(source)
    local key = job or ""
    if not made[key] then
        local list = listFor(job)
        made[key] = { list = list, text = json.encode(list) }
    end
    local now = made[key]
    if games[source] == now.text then
        return
    end
    games[source] = now.text
    local first = true
    for from = 1, math.max(#now.list, 1), PART do
        net.emit(source, E .. "places", table.move(now.list, from, math.min(from + PART - 1, #now.list), 1, {}), first)
        first = false
    end
end

-- A moment later, so that a script that puts down a hundred sends one list.
local telling = false
local function changed()
    if telling then
        return
    end
    telling = true
    set_timeout(100, function()
        telling = false
        local made = {}
        for source in games do
            tellGame(source, made)
        end
    end)
end

net.on(E .. "hello", function(source)
    games[source] = ""
    tellGame(source, {})
end)

Onyx.OnPlayerLoaded(changed)
Onyx.OnJobChanged(changed)
on("player_left", function(p)
    if type(p) == "table" and p.id then
        games[p.id], used[p.id], aimed[p.id] = nil, nil, nil
    end
end)

-- The kinds ------------------------------------------------------------------------------

local function runs(script)
    local _, why = call(script, "onyx_ui:runs")
    return not (type(why) == "string" and string.find(why, "is not running", 1, true))
end

local function fieldsOf(list)
    local out, known = {}, {}
    if list == nil then
        return out
    end
    if type(list) ~= "table" then
        return nil
    end
    for i, field in ipairs(list) do
        if type(field) ~= "table" or not plain(field.name, 40) or OWN[field.name] or known[field.name]
            or not FIELDS[field.type or "text"]
            or field.type == "select" and (type(field.options) ~= "table" or #field.options == 0)
        then
            return nil
        end
        known[field.name] = true
        out[i] = field
    end
    return out
end

-- { label, prompt, description, radius, ped, blip, quiet, hidden, jobs, aim, need, next, fields }
-- fn(source, place, "use" or "aim")
function Places.register(name, def, fn)
    if not plain(name, 40) or type(def) ~= "table" or not words(def.label, 60) or fn ~= nil and type(fn) ~= "function" then
        return nil, "bad_value"
    end
    local fields, by = fieldsOf(def.fields), invoking() or "onyx_ui"
    if not fields then
        return nil, "bad_value"
    end
    -- A stand-in for another framework registers for the script it answers. Only one that
    -- Onyx lists is believed (config/access.luau).
    if def.by ~= nil and call("onyx", "IsGoBetween", by) == true then
        if not plain(def.by, 64) then
            return nil, "bad_value"
        end
        by = def.by
    end
    local older = kinds[name]
    if older and older.by ~= by and runs(older.by) then
        return nil, "taken"
    end
    local jobs = def.jobs
    kinds[name] = {
        by = by, fn = fn,
        label = words(def.label, 60),
        prompt = words(def.prompt, 80) or words(def.label, 60),
        description = words(def.description, 400),
        radius = number(def.radius) and math.clamp(def.radius, 0.5, 50) or 2,
        ped = words(def.ped, 80),
        blip = def.blip ~= false and (words(def.blip, 40) or "place") or nil,
        quiet = def.quiet == true or nil,
        hidden = def.hidden == true or nil,
        aim = def.aim == true or nil,
        need = def.need == true,
        next = plain(def.next, 40) and def.next or nil,
        jobs = (type(jobs) == "table" or jobs == true or jobs == "optional") and jobs or nil,
        fields = fields,
    }
    local who = kinds[name].ped
    if who and string.lower(who) ~= "none" and not person(who, 0) then
        print(`[onyx_ui] {by}: nobody stands at its place "{name}". The game has no person called {who}.`)
    end
    changed()
    return true
end

-- Nothing tells that another script stopped, so its places go when nobody answers there.
local function look()
    local gone = false
    for name, kind in table.clone(kinds) do
        if not runs(kind.by) then
            kinds[name], gone = nil, true
        end
    end
    if gone then
        changed()
    end
    set_timeout(LOOK_EVERY, look)
end
set_timeout(LOOK_EVERY, look)

-- The places -----------------------------------------------------------------------------

local function taken(kind, name, but)
    for id, place in places do
        if place.type == kind and place.name == name and id ~= but then
            return true
        end
    end
    return false
end

local function keep(id)
    dirty[id] = true
    save()
    changed()
end

-- { type, name, x, y, z, heading, sign, data }
function Places.add(def)
    if not loaded then
        return nil, "loading"
    end
    local extra = type(def) == "table" and data(def.data)
    if not extra or not plain(def.type, 40) or not named(def.name, 40) or not spot(def.x, def.y, def.z) then
        return nil, "bad_value"
    end
    if taken(def.type, def.name) then
        return nil, "name_taken"
    end
    last += 1
    places[last] = {
        id = last, type = def.type, name = def.name, sign = words(def.sign, 60),
        x = def.x, y = def.y, z = def.z, heading = number(def.heading) and def.heading % 360 or 0, data = extra,
    }
    keep(last)
    return public(places[last])
end

function Places.remove(id)
    if not places[id or 0] then
        return nil, "not_found"
    end
    places[id] = nil
    keep(id)
    return true
end

function Places.list(kind)
    local list = sorted(kind)
    for i, place in list do
        list[i] = public(place)
    end
    return list
end

-- How its person stands. Not saved: after a restart everybody just stands there.
function Places.pose(id, pose)
    local place = places[id or 0]
    if not place then
        return nil, "not_found"
    end
    if not POSES[pose or ""] then
        return nil, "bad_value"
    end
    place.pose = pose ~= "stand" and pose or nil
    net.emit(-1, E .. "pose", id, pose)
    return true
end

-- Somebody uses one ----------------------------------------------------------------------

local function use(source, id, how, when, every, reach)
    local place = type(id) == "number" and places[id]
    local kind = place and kinds[place.type]
    if not kind or not kind.fn or kind.hidden or now() - (when[source] or -every) < every then
        return
    end
    if how == "use" and kind.quiet or how == "aim" and not kind.aim then
        return
    end
    local body = player(source)
    if not body or not body.pos or not Onyx.GetPlayer(source)
        or Onyx.Metres(body.pos, place) > (reach or radius(place) + REACH)
        or not mayUse(place, kind, kind.jobs and jobOf(source))
    then
        return
    end
    when[source] = now()
    local ok, why = pcall(kind.fn, source, public(place), how)
    if ok then
        return
    end
    -- Its script started again and doesn't have this kind any more.
    if string.find(tostring(why), "is not running", 1, true) then
        if kinds[place.type] == kind then
            kinds[place.type] = nil
            changed()
        end
    else
        print(`[onyx_ui] {kind.by}: {why}`)
    end
end

net.on(E .. "use", function(source, id)
    use(source, id, "use", used, USE_EVERY)
end)
net.on(E .. "aim", function(source, id)
    use(source, id, "aim", aimed, AIM_EVERY, AIM)
end)

-- /place ---------------------------------------------------------------------------------

local showKinds, showKind, showPlace

local function far(metres)
    return metres < 1000 and `{math.round(metres)} m` or string.format("%.1f km", metres / 1000)
end

local function from(source, place)
    local body = player(source)
    return body and body.pos and Onyx.Metres(body.pos, place) or 0
end

local function say(source, text, kind)
    Screens.notify(source, text, kind or "success")
end

-- Every answer asks again whether they are staff: a menu can stay open for long.
local function staff(source, fn)
    return function(answer, value)
        if answer ~= nil and Onyx.IsStaff(source, STAFF) then
            fn(answer, value)
        end
    end
end

local function title(place)
    return place.sign or place.name
end

local function details(place, kind)
    local out = {}
    for _, field in kind and kind.fields or {} do
        local value = place.data[field.name]
        if value ~= nil and type(value) ~= "table" then
            table.insert(out, `{field.name}: {tostring(value)}`)
        end
    end
    return #out > 0 and table.concat(out, ", ") or nil
end

function showKinds(source)
    local seen, rows, total = {}, {}, 0
    for name, kind in kinds do
        seen[name] = { count = 0, label = kind.label, order = 2 }
    end
    for _, place in places do
        local one = seen[place.type]
        if not one then
            one = { count = 0, label = place.type, order = 3 }
            seen[place.type] = one
        end
        total += 1
        one.count += 1
        one.nearest = math.min(one.nearest or math.huge, from(source, place))
    end
    for name, one in seen do
        local text, tone = one.nearest and `Nearest {far(one.nearest)}` or "None yet", nil
        if one.order == 3 then
            text, tone = "Its script isn't running", "amber"
        elseif one.count == 0 and kinds[name].need then
            one.order, text, tone = 1, "Needed, none yet", "rose"
        end
        table.insert(rows, { label = one.label, description = text, right = tostring(one.count), tone = tone, value = name, order = one.order })
    end
    table.sort(rows, function(a, b)
        if a.order ~= b.order then
            return a.order < b.order
        end
        if a.label ~= b.label then
            return a.label < b.label
        end
        return a.value < b.value
    end)
    if #rows == 0 then
        return say(source, "No script here has places to put down", "info")
    end
    Screens.menu(source, { title = "Places", subtitle = `{total} on this server`, items = rows }, staff(source, function(_, name)
        showKind(source, name)
    end))
end

-- The form for a new place, or for one that is there. `typed` is what they had filled in.
local function ask(source, name, place, typed)
    local kind = kinds[name]
    if not kind then
        return say(source, "The script of these places isn't running", "error")
    end
    local mine = typed or place and table.clone(place.data) or {}
    if place and not typed then
        mine.name, mine.sign = place.name, place.sign
    end
    local first = #sorted(name)
    repeat
        first += 1
    until not taken(name, `{kind.label} {first}`)
    local fields = {
        { name = "name", label = "Name, for you and the scripts", required = true, max = 40, default = mine.name or `{kind.label} {first}` },
        { name = "sign", label = "On the sign", max = 60, placeholder = kind.label, default = mine.sign },
    }
    local function add(field)
        local one = table.clone(field)
        if mine[field.name] ~= nil then
            one.default = mine[field.name]
        elseif place or typed then
            one.default = nil
        elseif field.count then
            local highest = 0
            for _, other in sorted(name) do
                local value = other.data[field.name]
                highest = number(value) and math.max(highest, value) or highest
            end
            one.default = highest + 1
        end
        table.insert(fields, one)
    end
    local asksJob = false
    for _, field in kind.fields do
        asksJob = asksJob or field.name == "job"
        add(field)
    end
    if (kind.jobs == true or kind.jobs == "optional") and not asksJob then
        add({ name = "job", label = "For this job", required = kind.jobs == true, max = 48 })
    end
    table.insert(fields, { name = "radius", label = "How close to stand, in metres", type = "number", min = 0.5, max = 50, decimals = true,
        default = mine.radius or not (place or typed) and kind.radius or nil })

    local ok, why = Screens.form(source, {
        title = place and title(place) or kind.label, text = kind.description,
        yes = place and "Save" or "Put it here", no = "Back", fields = fields,
    }, function(values)
        if not Onyx.IsStaff(source, STAFF) then
            return
        end
        if values == nil then
            return
        end
        local kept = place and table.clone(place.data) or {}
        for i = 3, #fields do
            kept[fields[i].name] = values[fields[i].name]
        end
        if not named(values.name, 40) or not data(kept) then
            return say(source, "That can't be kept", "error")
        end
        if taken(name, values.name, place and place.id) then
            say(source, `There is already one called {values.name}`, "error")
            return ask(source, name, place, values)
        end
        if place then
            if places[place.id] ~= place then
                return say(source, "It was taken away meanwhile", "error")
            end
            place.name, place.sign, place.data = values.name, words(values.sign, 60), kept
            keep(place.id)
            say(source, `{title(place)} is changed`)
            return showPlace(source, place.id)
        end
        local body = player(source)
        if not body or not body.pos then
            return
        end
        local made, wrong = Places.add({ type = name, name = values.name, sign = values.sign, data = kept,
            x = body.pos.x, y = body.pos.y, z = body.pos.z, heading = body.heading })
        if not made then
            return say(source, `That didn't work: {wrong}`, "error")
        end
        local after = kind.next and kinds[kind.next] and `. Next: /place {kind.next}` or ""
        say(source, `{made.name} is on the map{after}`)
        showKind(source, name)
    end)
    if not ok then
        print(`[onyx_ui] {kind.by}: the fields of its place "{name}" can't be asked for ({why})`)
        say(source, "The script of these places asks for something odd. See the server window", "error")
    end
end

function showKind(source, name)
    local kind, rows = kinds[name], {}
    for _, place in sorted(name) do
        local metres = from(source, place)
        table.insert(rows, { label = title(place), description = details(place, kind) or place.sign and place.name, right = far(metres), value = place.id, metres = metres })
    end
    table.sort(rows, function(a, b)
        if a.metres ~= b.metres then
            return a.metres < b.metres
        end
        return a.value < b.value
    end)
    local subtitle = #rows > 0 and `{#rows} on the map` or "None on the map yet"
    -- A menu has 200 rows at most. The nearest ones are what somebody standing here is after.
    for i = #rows, 200, -1 do
        rows[i] = nil
    end
    if kind then
        table.insert(rows, 1, { label = "Put one here", description = "Where you stand, facing your way", value = 0 })
    end
    Screens.menu(source, { title = kind and kind.label or name, subtitle = subtitle, items = rows, back = true }, staff(source, function(row, id)
        if row == "back" then
            showKinds(source)
        elseif id == 0 then
            ask(source, name)
        else
            showPlace(source, id)
        end
    end))
end

function showPlace(source, id)
    local place = places[id]
    if not place then
        return say(source, "It isn't there any more", "error")
    end
    Screens.menu(source, {
        title = title(place), subtitle = `{kinds[place.type] and kinds[place.type].label or place.type}, {far(from(source, place))} away`, back = true,
        items = {
            { label = "Go there", value = "go" },
            { label = "Change it", description = "Its name, its sign and what the script asks", value = "change", disabled = not kinds[place.type] },
            { label = "Move it here", description = "Where you stand, facing your way", value = "move" },
            { label = "Remove it", value = "remove", tone = "rose" },
        },
    }, staff(source, function(row, what)
        if row == "back" then
            return showKind(source, place.type)
        end
        if places[id] ~= place then
            return say(source, "It isn't there any more", "error")
        end
        if what == "go" then
            net.emit(source, E .. "go", place.x, place.y, place.z)
        elseif what == "change" then
            ask(source, place.type, place)
        elseif what == "move" then
            local body = player(source)
            if body and body.pos then
                place.x, place.y, place.z, place.heading = body.pos.x, body.pos.y, body.pos.z, (body.heading or 0) % 360
                keep(id)
                say(source, `{title(place)} is here now`)
                showPlace(source, id)
            end
        else
            Screens.confirm(source, { title = `Remove {title(place)}?`, text = "It goes from the map for everybody.", yes = "Remove it", no = "Keep it" }, staff(source, function(yes)
                if yes == true then
                    Places.remove(id)
                    showKind(source, place.type)
                else
                    showPlace(source, id)
                end
            end))
        end
    end))
end

register_command("place", function(source, args)
    if source == 0 then
        return print("[onyx_ui] /place is for an admin who is in the game")
    end
    if not Onyx.IsStaff(source, STAFF) then
        return say(source, "Only admins put places on the map", "error")
    end
    local name = args[1]
    if not name then
        return showKinds(source)
    end
    if not kinds[name] and #sorted(name) == 0 then
        return say(source, `No script here has places called {string.sub(name, 1, 40)}`, "error")
    end
    showKind(source, name)
end, { help = "Put the counters, desks and stands of the scripts on the map", usage = "[kind]" })

-- Starting -------------------------------------------------------------------------------

provide("RegisterPlace", Places.register)
provide("AddPlace", Places.add)
provide("GetPlaces", Places.list)
provide("RemovePlace", Places.remove)
provide("PosePlace", Places.pose)

local function broken(why)
    print(`[onyx_ui] COULDN'T LOAD the places: {why}. There are none until the next restart.`)
end

local function ready()
    loaded = true
    changed()
    -- The scripts tell their kinds again: these are gone when only this one restarts.
    emit("onyx_ui:ready")
end

local function read(after)
    db.all("SELECT id, type, name, sign, x, y, z, heading, data FROM places WHERE id > ? ORDER BY id LIMIT 100", { after }, function(rows, why)
        if not rows then
            return broken(why)
        end
        for _, row in rows do
            local ok, extra = pcall(json.decode, row.data)
            places[row.id] = {
                id = row.id, type = row.type, name = row.name, sign = row.sign ~= "" and row.sign or nil,
                x = row.x, y = row.y, z = row.z, heading = row.heading, data = ok and type(extra) == "table" and extra or {},
            }
            last, after = math.max(last, row.id), row.id
        end
        if #rows == 100 then
            return read(after)
        end
        ready()
    end)
end

db.transaction({
    [[CREATE TABLE IF NOT EXISTS places(
        id INTEGER PRIMARY KEY,
        type TEXT NOT NULL,
        name TEXT NOT NULL,
        sign TEXT NOT NULL,
        x REAL NOT NULL,
        y REAL NOT NULL,
        z REAL NOT NULL,
        heading REAL NOT NULL,
        data TEXT NOT NULL)]],
    "CREATE TABLE IF NOT EXISTS numbers(name TEXT PRIMARY KEY, value INTEGER NOT NULL)",
}, function(ok, why)
    if not ok then
        return broken(why)
    end
    db.scalar("SELECT value FROM numbers WHERE name = 'last'", {}, function(value, wrong)
        if wrong then
            return broken(wrong)
        end
        -- Nothing kept yet comes as a null that isn't nil.
        last = type(value) == "number" and value or 0
        read(0)
    end)
end)

on("resource_stopping", function()
    while next(dirty) do
        local list, ids = statements()
        for _, id in ids do
            dirty[id] = nil
        end
        db.transaction(list)
    end
end)
