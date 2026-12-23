-- The bans, in this resource's own database. A ban is on the player's key, and on
-- their Fluxer account if the server knows it, never on a name: names can be taken.
Bans = { list = {}, recent = {} }

local here = {}      -- [source] = who they are, for when they have left
local waiting = {}   -- joins that came before the bans were read
local loaded = false

local function fluxerOf(p)
    local f = p.fluxer
    if type(f) == "table" then
        f = f.id
    end
    return f and tostring(f) or nil
end

function Bans.who(p, level)
    return { name = Admin.clean(p.name, 48), key = p.key, fluxer = fluxerOf(p), level = level or 0 }
end

local function over(ban)
    return ban.ends ~= 0 and ban.ends <= os.time()
end

local function find(who)
    for _, ban in Bans.list do
        if not over(ban) and ((who.key and ban.key == who.key) or (who.fluxer and ban.fluxer == who.fluxer)) then
            return ban
        end
    end
    return nil
end

function Bans.text(ban)
    return ban.ends == 0 and "for good" or `until {os.date("!%Y-%m-%d %H:%M", ban.ends)} UTC`
end

local function refusal(p)
    local ban = find(Bans.who(p))
    return ban and Admin.clean(`Banned {Bans.text(ban)}: {ban.reason}`, 190)
end

-- hours: 0 is for good.
function Bans.add(who, hours, reason, by)
    if not who.key and not who.fluxer then
        return nil, "They are a guest without a key, so a ban can't hold. Kick them."
    end
    if not db or not loaded then
        return nil, "The bans can't be saved right now."
    end
    local ban = {
        id = (Bans.last or 0) + 1,
        key = who.key or "", fluxer = who.fluxer or "", name = who.name, reason = reason, by = by,
        at = os.time(), ends = hours == 0 and 0 or os.time() + math.floor(hours * 3600),
    }
    Bans.last = ban.id
    table.insert(Bans.list, ban)
    db.run("INSERT INTO bans(id, key, fluxer, name, reason, staff, at, ends) VALUES(?, ?, ?, ?, ?, ?, ?, ?)",
        { ban.id, ban.key, ban.fluxer, ban.name, ban.reason, ban.by, ban.at, ban.ends }, function(ok, err)
            if not ok then
                print(`CAN'T SAVE the ban of {ban.name}, it only holds until a restart: {err}`)
            end
        end)
    return ban
end

function Bans.remove(id)
    for i, ban in Bans.list do
        if ban.id == id and not over(ban) then
            table.remove(Bans.list, i)
            db.run("DELETE FROM bans WHERE id = ?", { id }, function(ok, err)
                if not ok then
                    print(`CAN'T SAVE that {ban.name} isn't banned any more: {err}`)
                end
            end)
            return ban
        end
    end
    return nil
end

-- The newest first, without anybody's key.
function Bans.show()
    local list = {}
    for i = #Bans.list, 1, -1 do
        local ban = Bans.list[i]
        if not over(ban) then
            table.insert(list, { id = ban.id, name = ban.name, reason = ban.reason, by = ban.by, ends = ban.ends, text = Bans.text(ban) })
        end
    end
    return list
end

local function ready()
    loaded = true
    for _, p in waiting do
        connecting.done(p, refusal(p))
    end
    waiting = {}
end

local function start()
    if not db then
        return print("BANS ARE OFF: they need FasterMP's database. In server.toml: [database] enabled = true")
    end
    db.run([[CREATE TABLE IF NOT EXISTS bans(id INTEGER PRIMARY KEY, key TEXT NOT NULL, fluxer TEXT NOT NULL,
        name TEXT NOT NULL, reason TEXT NOT NULL, staff TEXT NOT NULL, at INTEGER NOT NULL, ends INTEGER NOT NULL)]], {}, function(ok, err)
        if not ok then
            return print(`BANS CAN'T BE USED: {err}`)
        end
        db.all("SELECT id, key, fluxer, name, reason, staff AS by, at, ends FROM bans ORDER BY id", {}, function(rows, why)
            if not rows then
                return print(`BANS CAN'T BE READ: {why}`)
            end
            for _, row in rows do
                Bans.last = row.id
                -- An empty one must never fit somebody.
                row.key = row.key ~= "" and row.key or nil
                row.fluxer = row.fluxer ~= "" and row.fluxer or nil
                table.insert(Bans.list, row)
            end
            ready()
        end)
    end)
end
on("resource_started", start)

on("player_connecting", function(p)
    if db and not loaded then
        table.insert(waiting, p)
        connecting.hold(p)
        return
    end
    local why = refusal(p)
    if why then
        return false, why
    end
end)

-- Who left lately can still be banned.
local function arrived(source)
    local p = player(source)
    if p then
        here[source] = Bans.who(p, Admin.level(source))
    end
end
Onyx.OnPlayerLoaded(function(p)
    arrived(p.source)
end)

on("player_left", function(p)
    -- Any script can send this event with rubbish in it.
    local source = type(p) == "table" and p.id
    local who = type(source) == "number" and here[source]
    if not who or player(source) then
        return
    end
    here[source] = nil
    if not who.key and not who.fluxer then
        return
    end
    for i, other in Bans.recent do
        if other.key == who.key and other.fluxer == who.fluxer then
            table.remove(Bans.recent, i)
            break
        end
    end
    Bans.seq = (Bans.seq or 0) + 1
    who.id = Bans.seq
    table.insert(Bans.recent, 1, who)
    Bans.recent[31] = nil
end)
