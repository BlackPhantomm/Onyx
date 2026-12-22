-- Who is staff. FasterMP's permissions are the only list, and they are asked
-- every time, so a change counts at once.
Staff = { levels = {} }

function Staff.setup()
    if type(Config.ranks) ~= "table" or #Config.ranks == 0 then
        error("config/staff.luau: Config.ranks needs at least one rank")
    end
    for level, rank in Config.ranks do
        if type(rank) ~= "table" or not Core.goodKey(rank.name) then
            error(`config/staff.luau: rank {level} needs a name of letters, digits, _ . or -`)
        end
        if Staff.levels[rank.name] then
            error(`config/staff.luau: the rank "{rank.name}" is there twice`)
        end
        Staff.levels[rank.name] = level
    end
    if not Staff.levels[Config.command_rank] then
        error(`config/staff.luau: command_rank "{Config.command_rank}" is not one of the ranks`)
    end
end

-- The number of the player's rank, 0 for someone who isn't staff.
function Staff.level(source)
    if source == 0 then
        return #Config.ranks
    end
    if type(source) ~= "number" or not player(source) then
        return 0
    end
    if is_admin(source) then
        return #Config.ranks
    end
    for level = #Config.ranks, 1, -1 do
        if permission.allowed(source, "onyx.rank." .. Config.ranks[level].name) then
            return level
        end
    end
    return 0
end

function Staff.rank(source)
    local rank = Config.ranks[Staff.level(source)]
    return rank and rank.name or nil
end

-- Is this player staff, of at least `rank` when one is given?
function Staff.is(source, rank)
    local need = 1
    if rank ~= nil then
        need = Staff.levels[rank]
        if not need then
            -- A misspelled rank must never let somebody in.
            return false, "no_such_rank"
        end
    end
    return Staff.level(source) >= need
end
