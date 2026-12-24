-- The job menu: one key, and on it the lines that scripts add for a job, a section or
-- everyone. The game only shows them. Who sees a line, whether it can be done now and
-- who it is done to are worked out here, and once more when a line is picked.
-- Created by BlckPhantom
Actions = {}

local E = "onyx_ui:"
local words, number = Screens.words, Screens.number
local MOST = 40                   -- lines of one script
local NAMES = 20                  -- jobs or sections on one line
local REACH, NEAR, FAR = 3, 1, 15 -- metres to the person a line is done to
local STEP = 1.5                  -- who was in reach may have walked a step since
local PEOPLE = 10                 -- the nearest ones that the game hears of
local ASK_EVERY = 1               -- seconds between two openings by one player
local LOOK_EVERY = 2              -- seconds between two looks whether a script still runs
local TONES = { police = "blue", ems = "rose" }
local OFF_DUTY, NOBODY = "Go on duty first.", "Nobody is close enough."
local GONE, WALKED = "You can't do that any more.", "They are too far away now."

local lines = {}                  -- "<owner>/<name>" -> line
local count = {}                  -- owner -> how many lines it has
local made = 0                    -- lines ever made, for their order
local open = {}                   -- source -> { id, me }: what their game shows now
local asked = {}                  -- source -> when
local looked = {}                 -- script -> when it was last seen to run
local last = 0

local function enabled()
    return type(Config) == "table" and type(Config.actions_key) == "string" and Config.actions_key ~= ""
end

local function plain(value, most)
    return type(value) == "string" and #value <= most and string.match(value, "^[%w_.:-]+$") ~= nil
end

-- A list of job or section names, or nil for anything else.
local function named(list)
    if type(list) ~= "table" or #list == 0 or #list > NAMES then
        return nil
    end
    local out = {}
    for i, name in ipairs(list) do
        if not plain(name, 40) then
            return nil
        end
        out[i] = name
    end
    return out
end

-- Whose line it is: the script that asks. A stand-in for another framework asks for the
-- script it answers, and only one that Onyx lists is believed (config/access.luau).
local function owner(by)
    local script = invoking() or "onyx_ui"
    if by ~= nil and call("onyx", "IsGoBetween", script) == true then
        return plain(by, 64) and by or nil, script
    end
    return script, script
end

local function drop(key)
    local line = lines[key]
    if line then
        lines[key] = nil
        count[line.by] = count[line.by] > 1 and count[line.by] - 1 or nil
    end
end

local function dropAll(script)
    for key, line in lines do
        if line.by == script or line.via == script then
            drop(key)
        end
    end
end

-- { label, description, icon, jobs or sections or everyone, grade, target, reach, order }
-- fn(source, target, name, by)
function Actions.register(name, def, fn)
    if not plain(name, 40) or type(def) ~= "table" or not words(def.label, 60) or type(fn) ~= "function" then
        return nil, "bad_value"
    end
    local by, via = owner(def.by)
    local jobs, sections = named(def.jobs), named(def.sections)
    local some = jobs ~= nil or sections ~= nil
    -- Nothing said about who, or both: no line. A forgotten job list never becomes a
    -- line for everyone.
    if not by or (def.jobs ~= nil and not jobs) or (def.sections ~= nil and not sections) or (def.everyone == true) == some then
        return nil, "bad_value"
    end
    local grade, target, order = def.grade, def.target, def.order
    if grade ~= nil and not (number(grade) and grade >= 0 and grade % 1 == 0)
        or target ~= nil and target ~= "player"
        or order ~= nil and not number(order)
        or def.reach ~= nil and not number(def.reach)
    then
        return nil, "bad_value"
    end
    local key = by .. "/" .. name
    local older = lines[key]
    if not older then
        if (count[by] or 0) >= MOST then
            return nil, "too_many"
        end
        count[by] = (count[by] or 0) + 1
        made += 1
    end
    lines[key] = {
        key = key, name = name, by = by, via = via, fn = fn,
        label = words(def.label, 60),
        description = words(def.description, 120),
        icon = plain(def.icon, 40) and def.icon or nil,
        jobs = jobs, sections = sections,
        grade = some and grade or 0,
        target = target,
        reach = target and math.clamp(def.reach or REACH, NEAR, FAR) or nil,
        order = order and math.clamp(order, -1000, 1000) or 0,
        made = older and older.made or made,
    }
    looked[by], looked[via] = now(), now()
    return true
end

-- `by`: only from a stand-in, the script it answers for.
function Actions.remove(name, by)
    local script = owner(by)
    local key = script and plain(name, 40) and script .. "/" .. name
    if not key or not lines[key] then
        return false
    end
    drop(key)
    return true
end

-- Nothing tells that another script stopped, so it is asked: nobody answers there.
local function runs(script)
    if now() - (looked[script] or -LOOK_EVERY) < LOOK_EVERY then
        return true
    end
    local _, why = call(script, "onyx_ui:runs")
    if type(why) == "string" and string.find(why, "is not running", 1, true) then
        looked[script] = nil
        dropAll(script)
        return false
    end
    looked[script] = now()
    return true
end

-- Who they are now: the player, the job, and the character that the lines were for.
local function person(source)
    local who = Onyx.GetPlayer(source)
    local job = who and who:GetJob()
    if type(job) ~= "table" or type(job.grade) ~= "table" then
        return nil
    end
    return who, job, who.character and who.character.id or who.id or 0
end

local function sees(line, job)
    if not line.jobs and not line.sections then
        return true
    end
    return (line.jobs ~= nil and table.find(line.jobs, job.name) ~= nil
        or line.sections ~= nil and table.find(line.sections, job.section) ~= nil)
        and (tonumber(job.grade.level) or 0) >= line.grade
end

-- A line of a job waits for duty. One for everyone never does.
local function offDuty(line, job)
    return (line.jobs ~= nil or line.sections ~= nil) and job.onDuty ~= true
end

local function sorted(job)
    local list = {}
    for _, line in lines do
        if sees(line, job) then
            table.insert(list, line)
        end
    end
    -- After the looks: a script that stopped takes all its lines with it.
    for i = #list, 1, -1 do
        if not runs(list[i].by) or not runs(list[i].via) then
            table.remove(list, i)
        end
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then
            return a.order < b.order
        end
        return a.made < b.made
    end)
    return list
end

local function how()
    local names = call("onyx", "GetCommands")
    local duty = type(names) == "table" and names.duty
    return type(duty) == "string" and duty ~= "" and `Type /{duty} to go on duty.` or nil
end

net.on(E .. "wheel", function(source)
    if not enabled() or type(source) ~= "number" or now() - (asked[source] or -ASK_EVERY) < ASK_EVERY then
        return
    end
    asked[source], open[source] = now(), nil
    local who, job, me = person(source)
    if not who then
        return
    end
    local list, far, mine = sorted(job), 0, false
    for _, line in list do
        far = math.max(far, line.reach or 0)
        mine = mine or line.jobs ~= nil or line.sections ~= nil
    end
    -- No lines at all: the key does nothing.
    if #list == 0 then
        return
    end
    local people, nearest = {}, nil
    if far > 0 then
        for i, other in Onyx.GetNearby(source, far) do
            if i > PEOPLE then
                break
            end
            nearest = nearest or other.metres
            people[i] = { source = other.source, name = words(other.name, 60) or "Somebody", far = other.metres }
        end
    end
    local actions = {}
    for i, line in list do
        actions[i] = {
            key = line.key, label = line.label, description = line.description, icon = line.icon,
            target = line.target, reach = line.reach,
            job = (line.jobs ~= nil or line.sections ~= nil) or nil,
            no = offDuty(line, job) and OFF_DUTY or line.target and not (nearest and nearest <= line.reach) and NOBODY or nil,
        }
    end
    last += 1
    open[source] = { id = last, me = me }
    local duty = nil
    if mine and job.hasDuty then
        duty = job.onDuty == true
    end
    net.emit(source, E .. "wheel", {
        id = last,
        tab = mine and words(job.label, 60) or nil,
        grade = mine and words(job.grade.label, 60) or nil,
        duty = duty,
        how = duty == false and how() or nil,
        tone = TONES[job.section] or "teal",
        people = people,
        actions = actions,
    })
end)

local function say(source, text)
    Screens.notify(source, text, "error")
end

-- What a game sends is only a wish: the line is read again, and so are the job, the
-- grade, the duty and how far away the other one is.
net.on(E .. "pick", function(source, id, key, target)
    local shown = type(source) == "number" and open[source]
    if not shown or id ~= shown.id or type(key) ~= "string" then
        return
    end
    open[source] = nil
    local line = enabled() and lines[key]
    local who, job, me = person(source)
    if not line or not who or me ~= shown.me or not sees(line, job) or not runs(line.by) or not runs(line.via) then
        return say(source, GONE)
    elseif offDuty(line, job) then
        return say(source, OFF_DUTY)
    end
    if line.target then
        local there = false
        if number(target) and target ~= source then
            for _, other in Onyx.GetNearby(source, line.reach + STEP) do
                there = there or other.source == target
            end
        end
        if not there then
            return say(source, WALKED)
        end
    else
        target = nil
    end
    local ok, why = pcall(line.fn, source, target, line.name, line.by)
    if ok then
        return
    end
    if string.find(tostring(why), "is not running", 1, true) then
        dropAll(line.via)
        return say(source, GONE)
    end
    print(`[onyx_ui] {line.by}: its action "{line.name}" went wrong: {why}`)
end)

local function gone(source)
    open[source], asked[source] = nil, nil
end
on("onyx:playerLeft", gone)
on("player_left", function(p)
    -- Any script can send an event with this name, with nothing in it.
    if type(p) == "table" and p.id then
        gone(p.id)
    end
end)

provide("RegisterAction", Actions.register)
provide("RemoveAction", Actions.remove)
