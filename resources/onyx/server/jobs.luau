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
