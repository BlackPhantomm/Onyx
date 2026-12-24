-- Jobs. What is saved is only the name, the grade and the duty ("job.saved").
-- Everything else comes from the jobs/ folder each time, so a change of a label or
-- of the pay counts for everybody at once.
Jobs = { byName = {}, order = {}, problems = {} }

local function problem(text)
    table.insert(Jobs.problems, text)
end

local function readJob(section, i, job)
    if type(job) ~= "table" or not Core.goodKey(job.name) then
        return problem(`{section}: job {i} needs a name of letters, digits, _ . or -`)
    end
    if Jobs.byName[job.name] then
        return problem(`{section}: "{job.name}" is already in {Jobs.byName[job.name].section}`)
    end
    if type(job.grades) ~= "table" or #job.grades == 0 then
        return problem(`{section}: "{job.name}" needs at least one grade`)
    end
    local grades = {}
    for n, grade in job.grades do
        local pay = type(grade) == "table" and (grade.pay or 0)
        if not pay or (pay ~= 0 and not Core.goodAmount(pay)) then
            return problem(`{section}: "{job.name}", grade {n - 1}: the pay must be a whole number, 0 or more`)
        end
        grades[n] = { level = n - 1, label = grade.label or `Grade {n - 1}`, pay = pay, boss = grade.boss == true }
    end
    return {
        name = job.name,
        label = job.label or job.name,
        section = section,
        hasDuty = job.duty ~= false,
        account = job.account == true,   -- a company account, server/companies.luau
        grades = grades,
    }
end

function JobSection(name, spec)
    if type(name) ~= "string" or type(spec) ~= "table" or type(spec.jobs) ~= "table" then
        return problem(`a section needs a name and a list of jobs ({tostring(name)})`)
    end
    if spec.enabled == false then
        return
    end
    for i, job in spec.jobs do
        local good = readJob(name, i, job)
        if good then
            Jobs.byName[good.name] = good
            table.insert(Jobs.order, good)
        end
    end
end

function Jobs.check()
    for _, text in Jobs.problems do
        Core.say(`LEFT OUT: {text}`)
    end
    if not Jobs.byName[Config.jobs.default] then
        error(`config/jobs.luau: the default job "{Config.jobs.default}" isn't in the jobs folder, or its section is off`)
    end
    if not ({ server = true, owner = true, all = true })[Config.jobs.sync] then
        error('config/jobs.luau: sync must be "server", "owner" or "all"')
    end
    if Config.pay.enabled and not (Core.goodNumber(Config.pay.minutes) and Config.pay.minutes > 0) then
        error("config/jobs.luau: pay.minutes must be more than 0")
    end
end

-- The job as scripts see it.
function Jobs.describe(name, level, onDuty)
    local job = Jobs.byName[name]
    if not job then
        job, level = Jobs.byName[Config.jobs.default], 0
    end
    -- Fewer grades than there were: the highest that is left.
    local grade = job.grades[level + 1] or job.grades[#job.grades]
    return {
        name = job.name,
        label = job.label,
        section = job.section,
        hasDuty = job.hasDuty,
        onDuty = not job.hasDuty or onDuty == true,
        grade = table.clone(grade),
    }
end

local function store(record, saved)
    Data.setOwn(record, "job.saved", saved, { save = true })
    Data.setOwn(record, "job", Jobs.describe(saved.name, saved.grade, saved.duty), { sync = Config.jobs.sync, save = false })
end

function Jobs.setup(record, isJoin)
    if Xel.here then
        Data.setOwn(record, "job", nil)
        return
    end
    local entry = record.data["job.saved"]
    local saved = entry and entry.v or { name = Config.jobs.default, grade = 0 }
    -- After a restart of Onyx, who was on duty still is.
    local duty = saved.duty == true
    if isJoin then
        duty = Config.jobs.duty_on_join == true
    end
    record.worked = 0
    store(record, { name = saved.name, grade = saved.grade, duty = duty })
end

function Jobs.get(record)
    if not Xel.check() then
        return record.data.job.v
    end
    local p, why = Xel.player(record.source)
    if not p then
        return nil, why
    end
    local grade = p.job.grade
    return {
        name = p.job.name,
        label = p.job.label,
        section = p.job.type,
        hasDuty = true,
        onDuty = p.job.onDuty == true,
        grade = { level = grade.level, label = grade.label, pay = grade.salary, boss = grade.isBoss == true },
    }
end

function Jobs.has(record, name, level, onDuty)
    local job, why = Jobs.get(record)
    if not job then
        return false, why
    end
    return job.name == name and job.grade.level >= (level or 0) and (not onDuty or job.onDuty)
end

local function change(record, saved)
    local before = record.data.job.v
    store(record, saved)
    emit("onyx:jobChanged", record.source, record.data.job.v, before)
end

function Jobs.set(record, name, level, script)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    local job = Jobs.byName[name]
    if not job then
        return nil, "no_such_job"
    end
    level = level or 0
    if type(level) ~= "number" or not job.grades[level + 1] then
        return nil, "no_such_grade"
    end
    local now = record.data.job.v
    if now.name ~= name then
        record.worked = 0
    end
    -- A new job starts off duty. A new grade changes nothing about the duty.
    change(record, { name = name, grade = level, duty = now.name == name and now.onDuty })
    Log.add("jobs", `is now {job.label}, {job.grades[level + 1].label} (was {now.label}, {now.grade.label})`,
        { source = record.source, script = script })
    return true
end

function Jobs.setDuty(record, onDuty, script)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    if type(onDuty) ~= "boolean" then
        return nil, "bad_value"
    end
    local now = record.data.job.v
    if not now.hasDuty then
        return nil, "no_duty"
    end
    if now.onDuty ~= onDuty then
        local saved = record.data["job.saved"].v
        change(record, { name = saved.name, grade = saved.grade, duty = onDuty })
        Log.add("jobs", onDuty and `on duty as {now.label}` or `off duty as {now.label}`, { source = record.source, script = script or "onyx" })
    end
    return true
end

function Jobs.list()
    return Jobs.order
end

function Jobs.players(name, onDuty)
    local list = {}
    for _, record in Players.bySource do
        if Jobs.has(record, name, 0, onDuty) then
            table.insert(list, Players.snapshot(record))
        end
    end
    return list
end

-- ---------------------------------------------------------------- those who are away
-- A job belongs to a character, or to the player on a server without characters. What
-- follows works on somebody who isn't here too, by that id. The database takes a
-- moment, so `fn` hears the answer later.
local MEMBERS = 500
Jobs.asking = {}   -- [job name] = the functions that wait for the same list

local function kind()
    return Characters.on() and "c" or "p"
end

local function goodId(id)
    return type(id) == "number" and id >= 1 and id % 1 == 0 and id < 2 ^ 53
end

local function later(fn, ...)
    local values = table.pack(...)
    set_timeout(0, function()
        pcall(fn, table.unpack(values, 1, values.n))   -- they may have stopped meanwhile
    end)
end

-- The record Onyx has in its memory for this row, and whether they are here. Somebody
-- who left stays until the disk has what they had: until then the disk is behind.
local function remembered(row)
    for _, record in Players.bySource do
        if record.row == row then
            return record, true
        end
    end
    return Store.unwritten(row), false
end

local function savedJob(record)
    local entry = record.data["job.saved"]
    return entry and entry.v or { name = Config.jobs.default, grade = 0 }
end

local function nameOf(record)
    return record.character and record.character.name or record.name
end

local function level(grade)
    return type(grade) == "number" and math.floor(grade) or 0
end

-- Everybody in memory who is kept as this kind: [row] = their line in the list of this
-- job, or false when they have another job.
local function staff(name, k)
    local found = {}
    local function add(row, record, here)
        if string.sub(row, 1, 1) ~= k then
            return
        end
        local saved = savedJob(record)
        local line = false
        if saved.name == name then
            local grade = Jobs.describe(name, level(saved.grade)).grade
            line = { character = tonumber(string.sub(row, 2)), name = nameOf(record), grade = grade.level, gradeLabel = grade.label, here = here }
        end
        found[row] = line
    end
    for _, records in { Store.writing, Store.players } do
        for row, record in records do
            add(row, record, false)
        end
    end
    for _, record in Players.bySource do
        if record.row then
            add(record.row, record, true)
        end
    end
    return found
end

-- Everybody who has this job, the highest grades first, 500 at most:
-- { { character, name, grade, gradeLabel, here }, ... }
function Jobs.members(name, fn)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    if type(fn) ~= "function" then
        return nil, "bad_value"
    end
    if type(name) ~= "string" or not Jobs.byName[name] or name == Config.jobs.default then
        return nil, "no_such_job"
    end
    -- One question at a time for a job: who asks meanwhile gets the same answer.
    if Jobs.asking[name] then
        table.insert(Jobs.asking[name], fn)
        return true
    end
    Jobs.asking[name] = { fn }
    local k = kind()
    -- The disk is read from now on. Who is in memory now may be written and gone when
    -- the answer comes, and the answer may be from before that.
    local before = staff(name, k)
    Store.readMembers(k, name, MEMBERS, function(rows, err)
        local asked = Jobs.asking[name]
        Jobs.asking[name] = nil
        local list
        if rows then
            local now = staff(name, k)
            list = {}
            for _, line in now do
                if line then
                    table.insert(list, line)
                end
            end
            for row, line in before do
                if line and now[row] == nil then
                    table.insert(list, line)
                end
            end
            for _, saved in rows do
                local row = k .. saved.id
                if now[row] == nil and before[row] == nil then
                    local grade = Jobs.describe(name, level(saved.grade)).grade
                    table.insert(list, { character = saved.id, name = saved.name, grade = grade.level, gradeLabel = grade.label, here = false })
                end
            end
            table.sort(list, function(a, b)
                if a.grade ~= b.grade then
                    return a.grade > b.grade
                elseif a.name ~= b.name then
                    return a.name < b.name
                end
                return a.character < b.character
            end)
            if #list > MEMBERS then
                list = table.move(list, 1, MEMBERS, 1, {})
            end
        else
            Core.say(`the members of "{name}" can't be read: {err or "unknown reason"}`)
        end
        for _, waiting in asked do
            pcall(waiting, list, not list and "not_loaded" or nil)   -- they may have stopped meanwhile
        end
    end)
    return true
end

-- One of them: { character, name, here, source, job }, with the job as GetJob has it.
function Jobs.character(id, fn)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    if not goodId(id) or type(fn) ~= "function" then
        return nil, "bad_value"
    end
    local k = kind()
    local row = k .. id
    local function known(record, here)
        local saved = savedJob(record)
        return {
            character = id, name = nameOf(record), here = here, source = here and record.source or nil,
            job = here and record.data.job.v or Jobs.describe(saved.name, level(saved.grade), false),
        }
    end
    local record, here = remembered(row)
    if record then
        later(fn, known(record, here))
        return true
    end
    Store.readJob(k, id, function(saved, err)
        -- Back meanwhile: what they have now.
        local back, there = remembered(row)
        if back then
            pcall(fn, known(back, there))
        elseif saved then
            pcall(fn, { character = id, name = saved.name, here = false, job = Jobs.describe(saved.job, level(saved.grade), false) })
        else
            pcall(fn, nil, saved == false and "no_such_character" or "not_loaded")
        end
    end)
    return true
end

-- The job of somebody who left a moment ago: their record is still to be written, so
-- the change goes in there.
local function setLeft(record, name, grade)
    local entry = record.data["job.saved"]
    local was = entry and entry.v
    local saved = { name = name, grade = grade, duty = was ~= nil and was.name == name and was.duty == true }
    if entry then
        entry.v = saved
    else
        record.data["job.saved"] = { v = saved, sync = "server", save = true }
    end
    if record.data.job then
        record.data.job.v = Jobs.describe(name, grade, saved.duty)
    end
    Store.playerChanged(record)
end

-- Gives somebody a job, here or not. `fn` gets true, or nil and why.
function Jobs.setFor(id, name, grade, fn, script)
    if Xel.check() then
        return nil, "xel_keeps_it"
    end
    if not goodId(id) or (fn ~= nil and type(fn) ~= "function") then
        return nil, "bad_value"
    end
    local job = name ~= nil and Jobs.byName[name]
    if not job then
        return nil, "no_such_job"
    end
    grade = grade or 0
    if type(grade) ~= "number" or not job.grades[grade + 1] then
        return nil, "no_such_grade"
    end
    fn = fn or function() end
    local k = kind()
    local row = k .. id
    local function away(who)
        Log.add("jobs", `{who} is now {job.label}, {job.grades[grade + 1].label}, while away`, { script = script })
    end
    -- In memory first. Only a row that nobody holds is changed on the disk: a record
    -- that is written later would put the old job back.
    local record, here = remembered(row)
    if here then
        later(fn, Jobs.set(record, name, grade, script))
        return true
    elseif record then
        setLeft(record, name, grade)
        away(nameOf(record))
        later(fn, true)
        return true
    elseif k == "c" and Characters.opening[id] then
        return nil, "busy"
    end
    Store.patchJob(k, id, name, grade, function(changed, err)
        if not changed then
            Core.say(`CAN'T SAVE the job of {k == "c" and "character" or "player"} {id}: {err or "unknown reason"}`)
            return pcall(fn, nil, "not_saved")
        elseif changed == 0 then
            return pcall(fn, nil, "no_such_character")
        end
        -- Somebody whose data was read while this was on its way has the old job.
        local back, there = remembered(row)
        if back and (savedJob(back).name ~= name or savedJob(back).grade ~= grade) then
            if there then
                return pcall(fn, Jobs.set(back, name, grade, script))
            end
            setLeft(back, name, grade)
        end
        away(back and nameOf(back) or `{k == "c" and "character" or "player"} {id}`)
        pcall(fn, true)
    end)
    return true
end

-- One timer for everybody's pay.
function Jobs.startPay()
    if not Config.pay.enabled then
        return
    end
    local due = Config.pay.minutes * 60
    local step = math.min(60, due)
    set_interval(step * 1000, function()
        if Xel.check() then
            return
        end
        for _, record in Players.bySource do
            local job = record.data.job.v
            if job.onDuty and job.grade.pay > 0 then
                record.worked += step
                if record.worked >= due then
                    record.worked = 0
                    local now = Money.add(record, Config.pay.account, job.grade.pay, `pay: {job.label}, {job.grade.label}`, "onyx")
                    if now and Config.pay.tell then
                        notice(record.source, `Payday: {Core.dollars(job.grade.pay)} for your work as {job.label}.`)
                    end
                end
            end
        end
    end)
end
