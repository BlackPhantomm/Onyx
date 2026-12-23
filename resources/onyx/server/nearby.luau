-- Who is near somebody or something. One check for every script, so the answer is
-- the same everywhere: in the same zone, height counted, only people who play, and
-- never staff who made themselves invisible.
Nearby = {}

-- A player's number, or a place { x, y, z, zone }. Gives the position and the zone.
local function place(at)
    if type(at) == "number" then
        local record, why = Players.find(at)
        if not record then
            return nil, why
        end
        local p = player(at)
        if not p or not p.pos then
            return nil, "no_place"
        end
        return p.pos, p.zone or 0
    end
    if type(at) ~= "table" or not Core.goodNumber(at.x) or not Core.goodNumber(at.y) or not Core.goodNumber(at.z)
        or (at.zone ~= nil and not Core.goodNumber(at.zone)) then
        return nil, "bad_place"
    end
    return at, at.zone or 0
end

local function metres(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

local function goodReach(reach)
    return Core.goodNumber(reach) and reach > 0
end

-- The admin menu knows who is invisible. Without it nobody is.
local function hidden(source)
    return call("onyx_admin", "IsHidden", source) == true
end

-- The players within `reach` metres, the nearest first, each with `metres`. Around
-- a player, that player is left out.
function Nearby.list(at, reach)
    if not Core.ready then
        return nil, "loading"
    end
    local pos, zone = place(at)
    if not pos then
        return nil, zone
    elseif not goodReach(reach) then
        return nil, "bad_value"
    end
    local list = {}
    for source, record in Players.bySource do
        local p = source ~= at and player(source)
        if p and p.pos and (p.zone or 0) == zone then
            local far = metres(pos, p.pos)
            if far <= reach and not hidden(source) then
                local entry = Players.snapshot(record)
                entry.metres = far
                table.insert(list, entry)
            end
        end
    end
    table.sort(list, function(a, b)
        if a.metres ~= b.metres then
            return a.metres < b.metres
        end
        return a.source < b.source
    end)
    return list
end

-- true or false. This one is about a player you know already, so it counts for
-- invisible staff too: it is for "are they close enough to do this?".
function Nearby.is(source, at, reach)
    if not Core.ready then
        return nil, "loading"
    end
    if type(source) ~= "number" then
        return nil, "no_such_player"
    end
    local pos, zone = place(source)
    if not pos then
        return nil, zone
    end
    local other, otherZone = place(at)
    if not other then
        return nil, otherZone
    elseif not goodReach(reach) then
        return nil, "bad_value"
    end
    return zone == otherZone and metres(pos, other) <= reach
end
