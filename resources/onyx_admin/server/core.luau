-- Who may do what, and what each member of staff has switched on.
-- Ranks, saving and the log are Onyx's. Created by BlckPhantom
Admin = {
    actions = {},    -- [name] = { need, target, above, run }, see actions.luau
    states = {},     -- [source] = { duty, noclip, godmode, invisible, frozen }
}

local levels, labels = {}, {}

local function readRanks()
    levels, labels = {}, {}
    for level, rank in Onyx.GetRanks() do
        levels[rank.name], labels[rank.name] = level, rank.label
    end
    if next(levels) == nil then
        return
    end
    for what, rank in Config.ranks do
        if rank ~= "" and not levels[rank] then
            print(`config.luau: "{what}" needs the rank "{rank}", which doesn't exist. Nobody can do it.`)
        end
    end
end
on("onyx:ready", readRanks)
on("resource_started", readRanks)

function Admin.clean(text, most)
    text = type(text) == "string" and text or ""
    text = string.gsub(text, "[%z\1-\31\127]", " ")
    text = string.match(text, "^%s*(.-)%s*$")
    if #text > most then
        -- Not in the middle of a letter.
        text = string.sub(text, 1, (utf8.offset(text, 0, most + 1) or most + 1) - 1)
    end
    return text
end

function Admin.state(source)
    local state = Admin.states[source]
    if not state then
        state = {}
        Admin.states[source] = state
    end
    return state
end

-- 0 for someone who isn't staff. The console is above everybody.
function Admin.level(source)
    if source == 0 then
        return math.huge
    end
    return levels[call("onyx", "GetRank", source) or ""] or 0
end

function Admin.rank(source)
    if source == 0 then
        return nil, "Console"
    end
    local rank = call("onyx", "GetRank", source)
    return rank, rank and labels[rank]
end

function Admin.name(source)
    local p = source ~= 0 and player(source)
    return source == 0 and "The console" or p and Admin.clean(p.name, 48) or `#{source}`
end

-- Is their rank high enough? Duty is asked apart.
function Admin.can(source, what)
    local rank = Config.ranks[what]
    local need = rank and levels[rank]
    return need ~= nil and Admin.level(source) >= need
end

function Admin.onDuty(source)
    return source == 0 or not Config.require_duty or Admin.state(source).duty == true
end

-- May they, now? Asked again right before anything happens.
function Admin.may(source, what)
    if source ~= 0 and Admin.level(source) == 0 then
        return false, "You are not staff here."
    end
    if not Admin.can(source, what) then
        local rank = Config.ranks[what]
        return false, if rank and rank ~= "" then `You need to be {labels[rank] or rank} for that.` else "That is turned off here."
    end
    if not Admin.onDuty(source) then
        return false, "You are off duty. Go on duty first: /aduty"
    end
    return true
end

-- What one player may do to another.
function Admin.above(source, target)
    if source == target then
        return true
    end
    if Admin.level(target) >= Admin.level(source) then
        return false, `{Admin.name(target)} has your rank or a higher one.`
    end
    return true
end

function Admin.tell(source, text)
    if source == 0 then
        print(text)
    else
        notice(source, text)
    end
end

function Admin.log(source, text, target, data)
    local _, label = Admin.rank(source)
    Onyx.Log("admin", `{Admin.name(source)} ({label or "staff"}): {text}`, target, data)
end

-- The player a command is about: a number, a name, or the start of a name that
-- fits only one.
function Admin.find(text)
    if not text or text == "" then
        return nil, "Which player?"
    end
    local id = tonumber(string.match(text, "^#?(%d+)$"))
    if id then
        for _, p in players() do
            if p.id == id then
                return p
            end
        end
        return nil, `There is no player #{id}.`
    end
    text = string.lower(text)
    local found = {}
    for _, p in players() do
        local name = string.lower(p.name or "")
        if name == text then
            table.insert(found, 1, p)
            found.exact = (found.exact or 0) + 1
        elseif string.sub(name, 1, #text) == text then
            table.insert(found, p)
        end
    end
    -- Two people can have one name: then only the number will do.
    if #found == 1 or found.exact == 1 then
        return found[1]
    elseif #found > 1 then
        local names = {}
        for _, p in found do
            table.insert(names, `{p.name} #{p.id}`)
        end
        return nil, `Which one? {table.concat(names, ", ")}`
    end
    return nil, `Nobody called "{Admin.clean(text, 32)}" is here.`
end
