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
        return reply(source, "Use: /onyx status, /onyx player <number>, /onyx logs [how many]")
    end
    action(source, args)
end, {
    help = "Onyx: state, a player's data, the log",
    usage = "/onyx [status | player <number> | logs [how many]]",
    complete = { { "status", "player", "logs" } },
})
