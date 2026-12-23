-- The same things by typing, in the chat or (without the slash) in the console.
local function rest(args, from)
    return table.concat(args, " ", math.min(from, #args + 1))
end

-- read(args) gives what the action needs, or nil and why not.
local function command(name, action, usage, help, read)
    register_command(name, function(source, args)
        if source ~= 0 and Admin.level(source) == 0 then
            return Admin.tell(source, "You are not staff here.")
        end
        local data, why = {}, nil
        if read then
            data, why = read(args)
        end
        if not data then
            return Admin.tell(source, why or `Use: /{name} {usage}`)
        end
        local _, text = Admin.run(source, action, data)
        Admin.tell(source, text)
    end, { help = help, usage = `/{name} {usage}` })
end

-- A player first, then what `more` reads from the words after it.
local function about(more)
    return function(args)
        local p, why = Admin.find(args[1])
        if not p then
            return nil, why
        end
        local data = more and more(args) or { reason = rest(args, 2) }
        if data then
            data.target = p.id
        end
        return data
    end
end

command("aduty", "duty", "[on | off]", "Staff: go on or off duty", function(args)
    return { on = if args[1] == "on" then true elseif args[1] == "off" then false else nil }
end)
command("anoclip", "noclip", "", "Staff: fly through things")
command("ainvisible", "invisible", "", "Staff: others don't see you")
register_command("aspectate", function(source, args)
    local data, why = {}, nil
    if args[1] and args[1] ~= "off" then
        local p
        p, why = Admin.find(args[1])
        if not p then
            return Admin.tell(source, why)
        end
        data.target = p.id
    end
    local _, text = Admin.run(source, data.target and "spectate" or "unspectate", data)
    Admin.tell(source, text)
end, { help = "Staff: watch a player unseen", usage = "/aspectate <player> | off" })
command("agoto", "goto", "<player>", "Staff: go to a player", about())
command("abring", "bring", "<player> <why>", "Staff: bring a player to you", about())
command("amsg", "message", "<player> <text>", "Staff: tell a player something", about())
command("afreeze", "freeze", "<player> <why>", "Staff: hold a player still", about())
command("aunfreeze", "unfreeze", "<player>", "Staff: let them move again", about())
command("aheal", "heal", "<player>", "Staff: full health", about())
command("agod", "godmode", "<player> <why>", "Staff: nothing hurts them, on or off", about())
command("adisarm", "disarm", "<player> <why>", "Staff: take the weapon in their hand", about())
command("askin", "skin", "<player> <model | reset>", "Staff: change how a player looks", about(function(args)
    return { model = args[2], reason = rest(args, 3) }
end))
command("awanted", "wanted", "<player> <0-6> <why>", "Staff: set a player's stars", about(function(args)
    return { level = tonumber(args[2]), reason = rest(args, 3) }
end))
command("amoney", "money", "<player> add|remove|set <account> <amount> <why>", "Staff: change a player's money", about(function(args)
    return { how = args[2], account = args[3], amount = tonumber(args[4]), reason = rest(args, 5) }
end))
command("ajob", "job", "<player> <job> <grade> <why>", "Staff: change a player's job", about(function(args)
    return { job = args[2], grade = tonumber(args[3]), reason = rest(args, 4) }
end))
command("agang", "gang", "<player> <gang | none> <grade> <why>", "Staff: change a player's gang", about(function(args)
    if args[2] == "none" and not tonumber(args[3]) then
        return { gang = "none", reason = rest(args, 3) }   -- no gang has no grade to give
    end
    return { gang = args[2], grade = tonumber(args[3]), reason = rest(args, 4) }
end))
command("akick", "kick", "<player> <why>", "Staff: kick a player", about())
command("aban", "ban", "<player> <hours, 0 for good> <why>", "Staff: ban a player who is here or left lately", function(args)
    local data = { hours = tonumber(args[2]), reason = rest(args, 3) }
    local p, why = Admin.find(args[1])
    if p then
        data.target = p.id
        return data
    end
    for _, who in Bans.recent do
        if args[1] and string.lower(who.name) == string.lower(args[1]) then
            data.recent = who.id
            return data
        end
    end
    return nil, why
end)
command("aunban", "unban", "<number, see /abans>", "Staff: end a ban", function(args)
    return { id = tonumber(args[1]) }
end)
command("acar", "car_spawn", "<player> <car>", "Staff: a car for a player", about(function(args)
    return { model = args[2] }
end))
command("arepair", "car_repair", "<player>", "Staff: repair their car", about())
command("aflip", "car_flip", "<player>", "Staff: put their car on its wheels", about())
command("alook", "car_look", "<player>", "Staff: write their car's look in the server log", about())
command("akeep", "car_keep", "<player> <car> <why>", "Staff: a car for a player to keep", about(function(args)
    return { model = args[2], reason = rest(args, 3) }
end))
-- The plate without its space: ONX4471.
local function byPlate(args)
    return { plate = args[2], reason = rest(args, 3) }
end
command("atakecar", "car_take", "<player> <plate> <why>", "Staff: take a car they own away", about(byPlate))
command("abringcar", "car_bring", "<player> <plate>", "Staff: bring a car they own to them", about(byPlate))
command("afixcar", "car_fix", "<player> <plate>", "Staff: finish the repair of a car they own", about(byPlate))
command("ahomecar", "car_home", "<player> <plate>", "Staff: put a car they own in its garage", about(byPlate))
command("afreecar", "car_free", "<player> <plate>", "Staff: a car out of the impound lot, for free", about(byPlate))
command("adelcar", "car_delete", "<player>", "Staff: remove their car", about())
command("aworld", "world", "time|weather|traffic|people|cops|nameplates <value>", "Staff: time, weather, crowds", function(args)
    local value = args[2]
    if args[1] == "traffic" or args[1] == "people" then
        value = tonumber(value)
    elseif args[1] == "cops" or args[1] == "nameplates" then
        value = if value == "on" then true elseif value == "off" then false else nil
    end
    return { set = args[1], value = value }
end)
local GARAGE = { make = "garage_make", spot = "garage_spot", remove = "garage_remove", go = "garage_go" }
register_command("agarage", function(source, args)
    if source ~= 0 and Admin.level(source) == 0 then
        return Admin.tell(source, "You are not staff here.")
    end
    local action, name = GARAGE[args[1] or ""], rest(args, 2)
    if not action or name == "" then
        return Admin.tell(source, "Use: /agarage make | spot | remove | go <name>")
    end
    local _, text = Admin.run(source, action, { name = name, label = name })
    Admin.tell(source, text)
end, { help = "Staff: a garage where you stand, another spot for it, remove it, go there", usage = "/agarage make | spot | remove | go <name>" })
command("aimpound", "impound_put", "", "Staff: put the impound lot where you stand")
command("aannounce", "announce", "<text>", "Staff: tell everybody", function(args)
    return { reason = rest(args, 1) }
end)
command("arestart", "restart", "<script> <why>", "Staff: restart a script", function(args)
    return { name = args[1], reason = rest(args, 2) }
end)

register_command("abans", function(source)
    local ok, why = Admin.may(source, "ban")
    if not ok then
        return Admin.tell(source, why)
    end
    local list = Bans.show()
    if #list == 0 then
        return Admin.tell(source, "Nobody is banned.")
    end
    for i, ban in list do
        if i > 10 then
            return Admin.tell(source, `and {#list - 10} more`)
        end
        Admin.tell(source, `{ban.id}: {ban.name}, {ban.text}, by {ban.by}: {ban.reason}`)
    end
end, { help = "Staff: who is banned" })

register_command("admin", function(source)
    if source == 0 then
        return print("The menu is in the game. Here, use the commands: help shows them, they start with a.")
    end
    local ok, why = Admin.open(source)
    if not ok then
        Admin.tell(source, why)
    end
end, { help = "Staff: open the admin menu" })
