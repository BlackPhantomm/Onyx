-- The characters of a player: making one, picking one, putting one away.
-- An `account` is a player who is here (players.luau). `account.list` holds their
-- characters. It is nil when they have none to pick: a guest, or characters are off.
Characters = {
    opening = {},   -- [character id] = how many are being read from the disk right now
}

local MOST_A_DAY = 10       -- new ones for one player, or they could fill the database
local NOBODY_SHOWS = 10000  -- ms until we say that no script shows the choice

function Characters.check()
    local c = Config.characters
    local function whole(n, least, most)
        return Core.goodNumber(n) and n % 1 == 0 and n >= least and n <= most
    end
    if type(c) ~= "table" or not whole(c.slots, 1, 20) then
        error("config/characters.luau: slots must be a whole number from 1 to 20")
    end
    if type(c.ages) ~= "table" or not whole(c.ages[1], 0, 120) or not whole(c.ages[2], c.ages[1], 120) then
        error("config/characters.luau: ages must be two whole numbers, such as { 18, 90 }")
    end
    if c.letters ~= "latin" and c.letters ~= "any" then
        error('config/characters.luau: letters must be "latin" or "any"')
    end
end

function Characters.on()
    return Config.characters.enabled == true and not Xel.check()
end

-- ------------------------------------------------------------ what is typed
local function isLetter(code)
    if code < 0xC0 then
        return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
    elseif code <= 0x24F then
        return code ~= 0xD7 and code ~= 0xF7   -- the signs for times and divided by
    end
    -- Other alphabets, without signs, pictures and what can't be seen.
    return Config.characters.letters == "any" and code >= 0x370 and code < 0x1F000
        and not (code >= 0x2000 and code < 0x2C00) and not (code >= 0x3000 and code < 0x3040)
        and not (code >= 0xE000 and code < 0xF900) and not (code >= 0xFE00 and code < 0xFE70)
        and not (code >= 0xFFF0 and code < 0x10000)
end

-- 2 to 20 letters, with a space, ' or - only between two of them.
local function cleanName(text)
    if type(text) ~= "string" or #text > 100 then
        return nil
    end
    text = string.gsub(string.match(text, "^%s*(.-)%s*$"), "%s+", " ")
    local length = utf8.len(text)
    if not length or length < 2 or length > 20 then
        return nil
    end
    local letter = false
    for _, code in utf8.codes(text) do
        local between = code == 32 or code == 39 or code == 45
        if not isLetter(code) and not (between and letter) then
            return nil
        end
        letter = not between
    end
    if not letter then
        return nil
    end
    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

-- "1990-01-31", a real day, and an age that is allowed.
local function cleanBirth(text)
    local y, m, d = string.match(type(text) == "string" and text or "", "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y then
        return nil, "bad_birth"
    end
    local leap = (y % 4 == 0 and y % 100 ~= 0) or y % 400 == 0
    local days = ({ 31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 })[m]
    if not days or d < 1 or d > days then
        return nil, "bad_birth"
    end
    local today = os.date("!*t")
    local age = today.year - y
    if today.month < m or (today.month == m and today.day < d) then
        age -= 1
    end
    if age < Config.characters.ages[1] or age > Config.characters.ages[2] then
        return nil, "bad_age"
    end
    return text
end

-- ------------------------------------------------------------------ the list
local function find(account, id)
    for i, row in account.list do
        if row.id == id then
            return row, i
        end
    end
    return nil
end

-- Who a character is, as scripts and the player's own game get it.
local function describe(row)
    return {
        id = row.id, slot = row.slot, first = row.first, last = row.last,
        name = `{row.first} {row.last}`, birth = row.birth,
    }
end

local function remember(row, record)
    local money, job, gang = record.data.money, record.data["job.saved"], record.data["gang.saved"]
    row.money, row.job, row.gang = money and money.v, job and job.v, gang and gang.v
end

-- The same, and what the choice shows of them.
function Characters.list(account)
    local list = {}
    for _, row in account.list do
        local shown = describe(row)
        shown.created, shown.played = row.created, row.played
        -- What was just left may not be saved yet, and who plays has it in memory.
        local record = Players.bySource[account.source]
        if not record or not record.character or record.character.id ~= row.id then
            record = Store.unwritten("c" .. row.id)
        end
        if record then
            remember(row, record)
        end
        shown.money = row.money
        shown.job = row.job and Jobs.describe(row.job.name, row.job.grade, row.job.duty) or nil
        local gang = row.gang and Gangs.describe(row.gang.name, row.gang.grade)
        shown.gang = gang and gang.name ~= "none" and gang or nil
        table.insert(list, shown)
    end
    table.sort(list, function(a, b)
        return a.slot < b.slot
    end)
    return list
end

local function freeSlot(account)
    local taken = {}
    for _, row in account.list do
        taken[row.slot] = true
    end
    for slot = 1, Config.characters.slots do
        if not taken[slot] and #account.list < Config.characters.slots then
            return slot
        end
    end
    return nil
end

-- ---------------------------------------------------------------- the choice
-- They have to pick one now. A script that shows it hears "onyx:choosing".
function Characters.choose(account)
    local source = account.source
    Players.loading[source] = nil
    Players.choosing[source] = account
    account.shown = false
    emit("onyx:choosing", source, { source = source, id = account.id, name = account.name })
    set_timeout(NOBODY_SHOWS, function()
        if Players.choosing[source] == account and not account.shown then
            Core.say(`{account.name} (#{source}) can't pick a character: no script shows the choice. Type: start onyx_characters`)
        end
    end)
end

local function ready(account)
    if Players.choosing[account.source] ~= account then
        return nil, "not_choosing"
    elseif account.busy then
        return nil, "busy"
    end
    return true
end

local function nothing() end

-- Goes on as this character. `done` gets true, or nil and why.
function Characters.play(account, id, isJoin, done)
    done = type(done) == "function" and done or nothing
    local row = account.list and find(account, id)
    if not row then
        return nil, "no_such_character"
    end
    local source = account.source
    Players.choosing[source] = nil
    Players.loading[source] = account
    -- Until they play, what is saved of this one must stay as it is being read.
    Characters.opening[id] = (Characters.opening[id] or 0) + 1
    Store.openCharacter(account.id, id, function(saved, err)
        Characters.opening[id] = Characters.opening[id] > 1 and Characters.opening[id] - 1 or nil
        if Players.loading[source] ~= account or Core.stopping then
            return   -- they left meanwhile
        end
        local data = saved and Data.read(saved.data)
        if not data then
            -- Never go on with empty data: scripts would take them for new and
            -- save over what they had.
            Core.say(`COULDN'T LOAD {row.first} {row.last} (character {id}) of {account.name} (#{source}): {err or "their data can't be read"}`)
            Characters.choose(account)
            return pcall(done, nil, "not_loaded")
        end
        row.played = os.time()
        Players.start(account, "c" .. id, data, describe(row), isJoin)
        pcall(done, true)
    end)
    return true
end

function Characters.pick(account, id, done)
    local ok, why = ready(account)
    if not ok then
        return nil, why
    end
    return Characters.play(account, id, true, done)
end

-- info: { first, last, birth, slot? }
function Characters.create(account, info, done)
    done = type(done) == "function" and done or nothing
    local ok, why = ready(account)
    if not ok then
        return nil, why
    end
    if type(info) ~= "table" then
        return nil, "bad_name"
    end
    local first, last = cleanName(info.first), cleanName(info.last)
    if not first or not last then
        return nil, "bad_name"
    end
    local birth, wrong = cleanBirth(info.birth)
    if not birth then
        return nil, wrong
    end
    local slot = freeSlot(account)
    if not slot then
        return nil, "no_free_slot"
    end
    if info.slot ~= nil then
        slot = info.slot
        if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > Config.characters.slots then
            return nil, "no_free_slot"
        end
        for _, row in account.list do
            if row.slot == slot then
                return nil, "no_free_slot"
            end
        end
    end
    account.busy = true
    Store.createCharacter({
        player = account.id, slot = slot, first = first, last = last, birth = birth,
        -- The start money is for the first ones only. Otherwise they could make
        -- one, give it all away, delete it, and do that again.
        starts = Config.characters.slots, aDay = MOST_A_DAY,
    }, function(row, err)
        account.busy = nil
        if not row then
            if err then
                Core.say(`couldn't save a new character of {account.name}: {err}`)
            end
            return pcall(done, nil, err and "not_saved" or "too_many_today")
        end
        table.insert(account.list, row)
        Log.add("characters", `made {first} {last} (character {row.id})`, { source = account.source, script = "onyx" })
        pcall(done, describe(row))
    end)
    return true
end

function Characters.delete(account, id, done)
    done = type(done) == "function" and done or nothing
    local ok, why = ready(account)
    if not ok then
        return nil, why
    elseif not Config.characters.can_delete then
        return nil, "cant_delete"
    end
    local row = find(account, id)
    if not row then
        return nil, "no_such_character"
    end
    account.busy = true
    Store.deleteCharacter(account.id, id, function(err)
        account.busy = nil
        if err then
            Core.say(`couldn't delete a character of {account.name}: {err}`)
            return pcall(done, nil, "not_saved")
        end
        local _, at = find(account, id)
        if at then
            table.remove(account.list, at)
        end
        Log.add("characters", `deleted {row.first} {row.last} (character {id})`, { source = account.source, script = "onyx" })
        pcall(done, true)
    end)
    return true
end

-- Back to the choice. For scripts it is as if they left: "onyx:playerLeft".
function Characters.leave(record)
    local account = record.account
    if not record.character then
        return nil, "no_character"
    end
    local row = find(account, record.character.id)
    if row then
        remember(row, record)
    end
    Players.stop(record, "character")
    Data.clearAll(record.source, record.data)
    Store.notPlaying(account.id)
    Characters.choose(account)
    return true
end

-- Staff: what a player deleted, back in a free slot. `done` gets their name, or
-- nil and why.
function Characters.restore(id, done)
    Store.findDeleted(id, function(row, err)
        if not row then
            return done(nil, err or "no_such_character")
        end
        local slot
        for n = 1, Config.characters.slots do
            if not row.taken[n] then
                slot = n
                break
            end
        end
        if not slot then
            return done(nil, "no_free_slot")
        end
        Store.restoreCharacter(id, slot, function(back, why)
            if not back then
                return done(nil, why or "not_saved")
            end
            local account = Players.byId[row.player]
            if account and account.list and not find(account, id) then
                table.insert(account.list, back)
                if Players.choosing[account.source] == account then
                    Characters.choose(account)   -- so that they see it
                end
            end
            done(`{back.first} {back.last}`)
        end)
    end)
end
