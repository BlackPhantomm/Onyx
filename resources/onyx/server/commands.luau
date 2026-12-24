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
    local number = tonumber(text) or -1
    local record, why = Players.find(number)
    if not record then
        reply(source, Players.choosing[number] and "They are picking a character."
            or why == "loading" and "Still loading." or "No such player. Use their number.")
    end
    return record
end

function actions.status(source)
    local state = Core.ready and "ready" or "not ready"
    local saving = Store.waiting() and "changes waiting to be saved" or "everything saved"
    local choosing = size(Players.choosing)
    reply(source, `Onyx {Core.version}: {state}, {size(Players.bySource)} players, {size(Players.loading)} loading, {choosing > 0 and `{choosing} picking a character, ` or ""}{saving}`)
    if Log.dropped > 0 then
        reply(source, `{Log.dropped} log lines were lost because they couldn't be saved`)
    end
end

function actions.player(source, args)
    local record = target(source, args[2])
    if not record then
        return
    end
    local rank = Staff.rank(record.source) or "none"
    reply(source, `#{record.source} {record.name}, Onyx id {record.id or "none (guest)"}, rank {rank}`)
    if record.character then
        reply(source, `  plays {record.character.name}, character {record.character.id}`)
    end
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

-- /onyx gang 3 vipers 2, and /onyx gang 3 none
function actions.gang(source, args)
    if not args[3] then
        return reply(source, "Use: /onyx gang <number> <gang | none> [grade]")
    end
    local record = target(source, args[2])
    if not record then
        return
    end
    local ok, why = Gangs.set(record, args[3], tonumber(args[4] or 0), `staff: {who(source)}`)
    reply(source, ok and `{record.name} is now in {Gangs.say(Gangs.get(record))}.` or `Not done: {why}`)
end

function actions.gangs(source)
    local list = Gangs.list()
    if #list < 2 then
        return reply(source, Xel.check() and "Gangs are off with XEL." or "There are no gangs. They are in onyx/gangs/.")
    end
    for _, gang in list do
        if gang.name ~= "none" then
            reply(source, `{gang.name} ({gang.section}): grades 0 to {#gang.grades - 1}`)
        end
    end
end

function actions.characters(source, args)
    local account, why = Players.account(tonumber(args[2]) or -1)
    if not account then
        return reply(source, why == "no_characters" and "They have no characters: a guest, or characters are off."
            or why == "loading" and "Still loading." or "No such player. Use their number: /onyx characters 3")
    end
    local list = Characters.list(account)
    reply(source, `{account.name} has {#list} of {Config.characters.slots}.`)
    for _, row in list do
        reply(source, `  slot {row.slot}: {row.name}, character {row.id}, born {row.birth}`)
    end
end

-- /onyx restore 12, the number is in the log
function actions.restore(source, args)
    local id = tonumber(args[2])
    if not id or id % 1 ~= 0 then
        return reply(source, "Use: /onyx restore <character number>. The log has it: /onyx logs")
    end
    Characters.restore(id, function(name, why)
        if not name then
            return reply(source, why == "no_such_character" and "No deleted character has that number."
                or why == "no_free_slot" and "They have no free slot for it." or `Not done: {why}`)
        end
        Log.add("characters", `{name} (character {id}) is back, says {who(source)}`, { source = source, script = "onyx" })
        reply(source, `{name} is back.`)
    end)
end

-- `onyx allow xel_shops money items`: several rights in one go, each answered.
local function decide(allowed)
    return function(source, args)
        local script = args[2]
        if not script or not args[3] then
            return reply(source, `Use: /onyx {args[1]} <script> money|jobs|gangs|items|characters|cars|doors`)
        end
        for i = 3, math.min(#args, 12) do
            local right = args[i]
            local ok, why = Access.set(script, right, allowed)
            if not ok then
                return reply(source, why == "in_config" and "That one is set in config/access.luau. Change it there."
                    or why == "no_such_right" and "It is money, jobs, gangs, items, characters, cars or doors." or `Not done: {why}`)
            end
            local text = `{script} {allowed and "may now" or "may no longer"} {right == "characters" and "pick" or right == "doors" and "lock and unlock" or "change"} {right}`
            Log.add("access", `{text}, says {who(source)}`, { source = source, script = "onyx" })
            reply(source, `{text}.`)
        end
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
        local parts = {}
        for _, right in Access.rights do
            table.insert(parts, `{right} {script[right] and "yes" or "no"}`)
        end
        reply(source, `{script.name}: {table.concat(parts, ", ")}`)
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
            local who = row.name and ` {row.name}{row.character and ` ({row.character})` or ""}:` or ""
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
        return reply(source, "Use: /onyx status, player, money, job, jobs, gang, gangs, characters, restore, scripts, allow, deny or logs")
    end
    action(source, args)
end, {
    help = "Onyx: state, a player's data, the log",
    usage = "/onyx [status | player | money | job | jobs | gang | gangs | characters | restore | scripts | allow | deny | logs]",
    details = {
        "status: how Onyx is doing",
        "player <number>: what is kept about them",
        "money <number> add|remove|set <account> <amount>",
        "job <number> <job> [grade]",
        "jobs: every job there is",
        "gang <number> <gang | none> [grade]",
        "gangs: every gang there is",
        "characters <number>: the characters of a player",
        "restore <character number>: bring a deleted one back",
        "scripts: which scripts may change money, jobs, gangs, items and characters",
        "allow <script> money|jobs|gangs|items|characters|cars|doors (one or more), and deny: decide that",
        "logs [how many]: the last lines of the log",
    },
    complete = { { "status", "player", "money", "job", "jobs", "gang", "gangs", "characters", "restore", "scripts", "allow", "deny", "logs" } },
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
    forPlayer(names.gang, "Your gang", function(record)
        local gang = Gangs.get(record)
        reply(record.source, gang.name == "none" and "You are in no gang." or Gangs.say(gang))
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
