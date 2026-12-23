-- Gangs. Like jobs, but without pay and duty, and next to the job. What is saved is
-- only the name and the grade ("gang.saved"). Everything else comes from the gangs/
-- folder each time.
Gangs = { byName = {}, order = {}, problems = {} }

local NONE = "none"

local function problem(text)
    table.insert(Gangs.problems, text)
end

local function add(gang)
    Gangs.byName[gang.name] = gang
    table.insert(Gangs.order, gang)
end

-- Being in no gang is one as well, so scripts always get an answer.
add({
    name = NONE, label = Config.gangs.none or "No gang", section = NONE,
    grades = { { level = 0, label = "None", boss = false } },
})

local function readGang(section, i, gang)
    if type(gang) ~= "table" or not Core.goodKey(gang.name) then
        return problem(`{section}: gang {i} needs a name of letters, digits, _ . or -`)
    end
    if Gangs.byName[gang.name] then
        return problem(`{section}: "{gang.name}" is already in {Gangs.byName[gang.name].section}`)
    end
    if type(gang.grades) ~= "table" or #gang.grades == 0 then
        return problem(`{section}: "{gang.name}" needs at least one grade`)
    end
    local grades = {}
    for n, grade in ipairs(gang.grades) do
        if type(grade) ~= "table" then
            return problem(`{section}: "{gang.name}", grade {n - 1} must look like \{ label = "Member" }`)
        end
        grades[n] = { level = n - 1, label = grade.label or `Grade {n - 1}`, boss = grade.boss == true }
    end
    add({ name = gang.name, label = gang.label or gang.name, section = section, grades = grades })
end

function GangSection(name, spec)
    if type(name) ~= "string" or type(spec) ~= "table" or type(spec.gangs) ~= "table" then
        return problem(`a section needs a name and a list of gangs ({tostring(name)})`)
    end
    if spec.enabled == false then
        return
    end
    for i, gang in spec.gangs do
        readGang(name, i, gang)
    end
end

function Gangs.check()
    for _, text in Gangs.problems do
        Core.say(`LEFT OUT: {text}`)
    end
    if not ({ server = true, owner = true, all = true })[Config.gangs.sync] then
        error('config/gangs.luau: sync must be "server", "owner" or "all"')
    end
end

-- The gang as scripts see it.
function Gangs.describe(name, level)
    local gang = Gangs.byName[name]
    if not gang then
        gang, level = Gangs.byName[NONE], 0
    end
    -- Fewer grades than there were: the highest that is left.
    local grade = gang.grades[level + 1] or gang.grades[#gang.grades]
    return { name = gang.name, label = gang.label, section = gang.section, grade = table.clone(grade) }
end

local function show(record, saved)
    Data.setOwn(record, "gang", Gangs.describe(saved.name, saved.grade), { sync = Config.gangs.sync, save = false })
end

-- With XEL the characters are XEL's, so there is nobody to keep a gang for.
function Gangs.setup(record)
    if Xel.here then
        Data.setOwn(record, "gang", nil)
        return
    end
    local entry = record.data["gang.saved"]
    show(record, entry and entry.v or { name = NONE, grade = 0 })
end

function Gangs.get(record)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    return record.data.gang.v
end

function Gangs.has(record, name, level)
    local gang, why = Gangs.get(record)
    if not gang then
        return false, why
    end
    return gang.name == name and gang.grade.level >= (level or 0)
end

function Gangs.set(record, name, level, script)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    local gang = Gangs.byName[name]
    if not gang then
        return nil, "no_such_gang"
    end
    level = level or 0
    if type(level) ~= "number" or not gang.grades[level + 1] then
        return nil, "no_such_grade"
    end
    local before = record.data.gang.v
    local saved = { name = name, grade = level }
    Data.setOwn(record, "gang.saved", saved, { save = true })
    show(record, saved)
    local now = record.data.gang.v
    Log.add("gangs", `is now in {Gangs.say(now)} (was in {Gangs.say(before)})`, { source = record.source, script = script })
    emit("onyx:gangChanged", record.source, now, before)
    return true
end

-- "Vipers, Leader", or "no gang".
function Gangs.say(gang)
    return gang.name == NONE and "no gang" or `{gang.label}, {gang.grade.label}`
end

-- "none" is the first one.
function Gangs.list()
    return Xel.check() and {} or Gangs.order
end

function Gangs.players(name)
    local list = {}
    for _, record in Players.bySource do
        if Gangs.has(record, name) then
            table.insert(list, Players.snapshot(record))
        end
    end
    return list
end
