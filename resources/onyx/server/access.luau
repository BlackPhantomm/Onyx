-- Which script may change what. FasterMP says which script is calling, so a
-- script can't give another one's name.
Access = { rights = { "money", "jobs", "gangs", "items", "characters", "cars", "doors" } }
local WHAT = { money = "change money", jobs = "change jobs", gangs = "change gangs", items = "give and take items",
    characters = "pick and make characters for players", cars = "give and take owned cars and keys",
    doors = "lock and unlock doors" }

local KEY = "access"   -- among the globals: { [script] = { money = true } }
local told = {}

local function known(right)
    return table.find(Access.rights, right) ~= nil
end

function Access.check()
    local access = Config.access
    if type(access) ~= "table" or type(access.scripts) ~= "table"
        or (access.new_scripts ~= "ask" and access.new_scripts ~= "allow") then
        error(`config/access.luau: new_scripts must be "ask" or "allow", and scripts a list`)
    end
    if type(access.go_betweens) ~= "table" then
        error("config/access.luau: go_betweens must be a list of names")
    end
    for i, script in access.go_betweens do
        if type(i) ~= "number" or type(script) ~= "string" then
            error('config/access.luau: go_betweens must be a list of names, like { "xel_core" }')
        end
    end
    for script, rights in access.scripts do
        if type(rights) ~= "table" then
            error(`config/access.luau: {script} must look like \{ money = true, jobs = false }`)
        end
        for right, allowed in rights do
            if not known(right) or type(allowed) ~= "boolean" then
                error(`config/access.luau: {script} has "{right}", but only money, jobs, gangs, items, characters, cars and doors exist, with true or false`)
            end
        end
    end
end

local function saved()
    local entry = Data.globals[KEY]
    return entry and entry.v or {}
end

-- true or false, and whether that is written in the config.
function Access.get(script, right)
    local fixed = Config.access.scripts[script]
    if fixed and fixed[right] ~= nil then
        return fixed[right], true
    end
    local chosen = saved()[script]
    if chosen and chosen[right] ~= nil then
        return chosen[right], false
    end
    return Config.access.new_scripts == "allow", false
end

function Access.set(script, right, allowed)
    if not known(right) then
        return nil, "no_such_right"
    end
    if type(script) ~= "string" or script == "" or #script > 64 then
        return nil, "bad_script"
    end
    local _, fixed = Access.get(script, right)
    if fixed then
        return nil, "in_config"
    end
    local all = table.clone(saved())
    all[script] = table.clone(all[script] or {})
    all[script][right] = allowed
    local ok, why = Data.setOwnGlobal(KEY, all)
    if not ok then
        return nil, why
    end
    told[`{script} {right}`] = nil
    return true
end

-- Every script somebody decided about, or that asked: { name, money, jobs, gangs, items, characters, cars, doors }.
function Access.list()
    local names = {}
    for script in Config.access.scripts do
        names[script] = true
    end
    for script in saved() do
        names[script] = true
    end
    for ask in told do
        names[string.match(ask, "^(.*) %S+$")] = true
    end
    local list = {}
    for script in names do
        local entry = { name = script }
        for _, right in Access.rights do
            entry[right] = (Access.get(script, right))
        end
        table.insert(list, entry)
    end
    table.sort(list, function(a, b)
        return a.name < b.name
    end)
    return list
end

-- May this script? If not, whoever runs the server hears it, once.
function Access.allows(script, right)
    if script and Access.get(script, right) then
        return true
    end
    local ask = `{script or "unknown"} {right}`
    if not told[ask] then
        told[ask] = true
        local what = WHAT[right] or right
        Core.say(`"{script}" wants to {what} and may not. To allow it, type: onyx allow {ask}`)
        Log.add("access", `may not {what}`, { script = script })
        for source in Players.bySource do
            if Staff.is(source, Config.command_rank) then
                notice(source, `"{script}" wants to {what}. To allow it: /onyx allow {ask}`)
            end
        end
    end
    return false
end
