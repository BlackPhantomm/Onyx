-- Shows the choice to who has to make it, and passes on what they pick. Onyx checks
-- all of it. While they choose, each of them is alone in a zone.
-- Created by BlckPhantom
local ZONE = 900000   -- and the player's number

local TEXT = {
    bad_name = "A name has 2 to 20 letters.",
    bad_birth = "That day isn't in the calendar.",
    no_free_slot = "There is no free slot.",
    no_such_character = "That character isn't there any more.",
    too_many_today = "That was the last new one for today. Try again tomorrow.",
    not_loaded = "That character can't be loaded. Pick another one and tell the staff.",
    not_saved = "That couldn't be saved. Try again in a moment.",
    cant_delete = "Characters can't be deleted here.",
    busy = "One moment.",
}

local since = {}   -- [source] = when they began to play

local function say(why)
    if why == "bad_age" then
        local rules = Onyx.GetCharacterRules()
        return `A character is {rules.youngest} to {rules.oldest} years old.`
    end
    return TEXT[why] or `That didn't work: {why}`
end

local function isChoosing(source)
    return table.find(Onyx.GetChoosing(), source) ~= nil
end

local function open(source)
    local list = isChoosing(source) and Onyx.GetCharacters(source)
    if not list then
        return
    end
    set_zone(source, ZONE + source)
    net.emit(source, "onyx_characters:open", {
        list = list, rules = Onyx.GetCharacterRules(), title = Config.title, colours = Config.colours,
    })
end

Onyx.OnChoosing(open)

Onyx.OnPlayerLoaded(function(p)
    if isChoosing(p.source) then
        return   -- a script made that up
    end
    since[p.source] = now()
    net.emit(p.source, "onyx_characters:close")
    local there = player(p.source)
    if there and there.zone == ZONE + p.source then
        set_zone(p.source, 0)
    end
end)

-- New players start alone, so that nobody sees them before they have picked one.
local function joinZone()
    if set_join_zone then
        local rules = Onyx.GetCharacterRules()
        if rules and rules.on then
            set_join_zone(ZONE, true)
        else
            set_join_zone(0)
        end
    end
end
on("onyx:ready", joinZone)
on("resource_started", joinZone)

on("player_joined", function(p)
    -- Without Onyx there is no choice, and nobody to bring them back from there.
    if type(p) == "table" and not Onyx.IsReady() then
        set_zone(p.id, 0)
    end
end)
on("player_left", function(p)
    if type(p) == "table" and p.id then
        since[p.id] = nil
    end
end)
on("resource_stopping", function()
    for _, p in players() do
        if p.zone == ZONE + p.id then
            set_zone(p.id, 0)
        end
    end
end)

-- ---------------------------------------------------------- what they click
local acts = {}

function acts.pick(source, data, done)
    return Onyx.PickCharacter(source, data.id, done)
end
function acts.create(source, data, done)
    return Onyx.CreateCharacter(source, { first = data.first, last = data.last, birth = data.birth, slot = data.slot }, done)
end
function acts.delete(source, data, done)
    return Onyx.DeleteCharacter(source, data.id, done)
end

-- data comes from a player's game: nothing in it is to be believed.
local function act(source, name, data)
    local run = type(name) == "string" and acts[name]
    if not run or not isChoosing(source) then
        return
    end
    local function done(result, why)
        if not player(source) then
            return
        end
        if name ~= "pick" or not result then
            open(source)   -- the list as it is now
        end
        if not result then
            net.emit(source, "onyx_characters:refused", say(why))
        elseif name == "create" then
            net.emit(source, "onyx_characters:made", result.id)
        end
    end
    local ok, why = run(source, type(data) == "table" and data or {}, done)
    if not ok then
        net.emit(source, "onyx_characters:refused", say(why))
    end
end

net.on("onyx_characters:act", act)
-- A game that just loaded this script.
net.on("onyx_characters:hello", open)
net.limit("onyx_characters:act", 10, 10000)
net.limit("onyx_characters:hello", 5, 10000)

-- ------------------------------------------------------------- the command
-- Also for a PC that can't show the page.
local function byCommand(source, args)
    local list = Onyx.GetCharacters(source) or {}
    if args[1] == "new" then
        return act(source, "create", { first = args[2], last = args[3], birth = args[4] })
    end
    local slot = tonumber(args[1])
    for _, row in list do
        if row.slot == slot then
            return act(source, "pick", { id = row.id })
        end
        notice(source, `{row.slot}: {row.name}`)
    end
    notice(source, `/{Config.command} <number> plays one. /{Config.command} new <first> <last> <1990-01-31> makes one.`)
end

if Config.command ~= "" then
    register_command(Config.command, function(source, args)
        if source == 0 then
            return print("This one is for players. For staff: onyx characters <number>")
        end
        if isChoosing(source) then
            return byCommand(source, args)
        end
        local p, there = Onyx.GetPlayer(source), player(source)
        if not p or not there then
            return notice(source, "You are still loading, try again in a moment.")
        elseif not p.character then
            return notice(source, "There are no characters to pick here.")
        elseif there.car or there.health == 0 then
            return notice(source, "Only on foot and alive.")
        end
        local left = math.ceil((since[source] or 0) + Config.wait - now())
        if left > 0 then
            return notice(source, `You can change in {left} seconds.`)
        end
        local ok, why = Onyx.LeaveCharacter(source)
        if not ok then
            notice(source, say(why))
        end
    end, { help = "Pick another character" })
end

on("resource_started", function() Onyx.IsAllowed("characters") end)
on("onyx:ready", function() Onyx.IsAllowed("characters") end)
