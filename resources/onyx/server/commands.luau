-- /onyx, for staff in game and for the console (without the slash).
local function reply(source, text)
    if source == 0 then
        print(text)
    else
        notice(source, text)
    end
end

local function size(t)
    local n = 0
    for _ in t do
        n += 1
    end
    return n
end

local actions = {}
Commands = {}

local function who(source)
    local record = Players.bySource[source]
    return source == 0 and "the console, or a script using it" or record and record.name or `#{source}`
end

local function target(source, text)
    local record, why = Players.find(tonumber(text) or -1)
    if not record then
        reply(source, why == "loading" and "Still loading." or "No such player. Use their number.")
    end
    return record
end

function actions.status(source)
    local state = Core.ready and "ready" or "not ready"
    local saving = Store.waiting() and "changes waiting to be saved" or "everything saved"
    reply(source, `Onyx {Core.version}: {state}, {size(Players.bySource)} players, {size(Players.loading)} loading, {saving}`)
    if Log.dropped > 0 then
        reply(source, `{Log.dropped} log lines were lost because they couldn't be saved`)
    end
end

function actions.player(source, args)
    local record, why = Players.find(tonumber(args[2]) or -1)
    if not record then
        return reply(source, why == "loading" and "Still loading." or "No such player. Use their number: /onyx player 3")
    end
    local rank = Staff.rank(record.source) or "none"
    reply(source, `#{record.source} {record.name}, Onyx id {record.id or "none (guest)"}, rank {rank}`)
    local keys = {}
    for key in record.data do
        table.insert(keys, key)
    end
    table.sort(keys)
    for _, key in keys do
        local entry = record.data[key]
        local text = string.sub(json.encode(entry.v), 1, 120)
        reply(source, `  {key} = {text} ({entry.sync}{entry.save and ", saved" or ""})`)
    end
end

-- /onyx money 3 add cash 500
function actions.money(source, args)
    local change = ({ add = Money.add, remove = Money.remove, set = Money.set })[args[3] or ""]
    local amount = tonumber(args[5])
    if not change or not amount then
        return reply(source, "Use: /onyx money <number> add|remove|set <account> <amount>")
    end
    local record = target(source, args[2])
    if not record then
        return
    end
    local now, why = change(record, args[4], amount, `staff: {who(source)}`, "onyx")
    reply(source, now and `{record.name} now has {Core.dollars(now)} in {args[4]}.` or `Not done: {why}`)
end

-- /onyx job 3 police 2
function actions.job(source, args)
    if not args[3] then
        return reply(source, "Use: /onyx job <number> <job> [grade]")
    end
    local record = target(source, args[2])
    if not record then
        return
    end
    local ok, why = Jobs.set(record, args[3], tonumber(args[4] or 0), `staff: {who(source)}`)
    local job = ok and Jobs.get(record)
    reply(source, job and `{record.name} is now {job.label}, {job.grade.label}.` or `Not done: {why}`)
end

function actions.jobs(source)
    for _, job in Jobs.list() do
        reply(source, `{job.name} ({job.section}): grades 0 to {#job.grades - 1}`)
    end
end

local function decide(allowed)
    return function(source, args)
        local script, right = args[2], args[3]
        if not script or not right then
            return reply(source, `Use: /onyx {args[1]} <script> money|jobs`)
        end
        local ok, why = Access.set(script, right, allowed)
        if not ok then
            return reply(source, why == "in_config" and "That one is set in config/access.luau. Change it there."
                or why == "no_such_right" and "It is money or jobs." or `Not done: {why}`)
        end
        local text = `{script} {allowed and "may now" or "may no longer"} change {right}`
        Log.add("access", `{text}, says {who(source)}`, { source = source, script = "onyx" })
        reply(source, `{text}.`)
    end
end

actions.allow = decide(true)
actions.deny = decide(false)

function actions.scripts(source)
    local list = Access.list()
    if #list == 0 then
        return reply(source, "No script has asked yet.")
    end
    for _, script in list do
        reply(source, `{script.name}: money {script.money and "yes" or "no"}, jobs {script.jobs and "yes" or "no"}`)
    end
end

function actions.logs(source, args)
    local count = math.clamp(math.floor(tonumber(args[2]) or 10), 1, 30)
    Store.readLogs(count, function(rows, err)
        if not rows then
            return reply(source, `Couldn't read the log: {err}`)
        end
        if #rows == 0 then
            return reply(source, "The log is empty.")
        end
        for i = #rows, 1, -1 do
            local row = rows[i]
            local who = row.name and ` {row.name}:` or ""
            reply(source, `{os.date("!%m-%d %H:%M", row.at)} [{row.category}]{who} {row.text}`)
        end
    end)
end

register_command("onyx", function(source, args)
    if not Staff.is(source, Config.command_rank) then
        return reply(source, "You can't use this.")
    end
    local action = actions[args[1] or "status"]
    if not action then
        return reply(source, "Use: /onyx status, player, money, job, jobs, scripts, allow, deny or logs")
    end
    action(source, args)
end, {
    help = "Onyx: state, a player's data, the log",
    usage = "/onyx [status | player | money | job | jobs | scripts | allow | deny | logs]",
    details = {
        "status: how Onyx is doing",
        "player <number>: what is kept about them",
        "money <number> add|remove|set <account> <amount>",
        "job <number> <job> [grade]",
        "jobs: every job there is",
        "scripts: which scripts may change money and jobs",
        "allow <script> money|jobs, and deny: decide that",
        "logs [how many]: the last lines of the log",
    },
    complete = { { "status", "player", "money", "job", "jobs", "scripts", "allow", "deny", "logs" } },
})

local function forPlayer(name, help, fn)
    if not name or name == "" then
        return
    end
    register_command(name, function(source)
        if source == 0 then
            return print("This one is for players.")
        end
        local record = Players.find(source)
        if not record then
            return reply(source, "You are still loading, try again in a moment.")
        end
        fn(record)
    end, { help = help })
end

-- Not with XEL: it has its own.
function Commands.forPlayers()
    if Xel.here then
        return
    end
    local names = Config.commands or {}
    forPlayer(names.money, "What you have", function(record)
        local money = Money.get(record)
        local parts = {}
        for _, account in Config.accounts do
            table.insert(parts, `{account.label or account.name}: {Core.dollars(money[account.name])}`)
        end
        reply(record.source, table.concat(parts, ", "))
    end)
    forPlayer(names.job, "Your job", function(record)
        local job = Jobs.get(record)
        local duty = if job.hasDuty then (job.onDuty and ", on duty" or ", off duty") else ""
        reply(record.source, `{job.label}, {job.grade.label}{duty}`)
    end)
    forPlayer(names.duty, "Go on or off duty", function(record)
        local ok, why = Jobs.setDuty(record, not Jobs.get(record).onDuty)
        if ok then
            reply(record.source, Jobs.get(record).onDuty and "You are on duty." or "You are off duty.")
        else
            reply(record.source, why == "no_duty" and "Your job has no duty." or `Not done: {why}`)
        end
    end)
end
