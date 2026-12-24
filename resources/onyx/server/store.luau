-- Saving. Nothing here is asked for while a script waits: everything is kept in
-- memory, and what changed is written together a little later.
Store = {
    players = {},   -- [row] = record that has to be written, see record.row
    writing = {},   -- [row] = record that is being written
    globals = {},   -- [key] = true
    companies = {}, -- [name] = true: a company account whose balance has to be written
    first = {},     -- [row] = true: written before the others, see Store.together
    logs = {},
    busy = false,
    timer = nil,
}

local BATCH_ITEMS = 40            -- FasterMP takes 64 statements at once
local BATCH_BYTES = 400 * 1024    -- and 1 MiB of values

-- Where a record is kept: "c12" is character 12, "p3" is player 3 when there are
-- no characters.
local TABLES = {
    c = { name = "characters", seen = "played" },
    p = { name = "players", seen = "last_seen" },
}

-- Everybody who changed goes in one transaction, up to 400 KiB of it. The two sides of
-- a payment (Store.together, and a company's account) are written first, so money that
-- went from one to another is saved for both or for neither. Only when more of those
-- wait at once than one transaction takes can the two land in different ones. A
-- statement takes 250 values, so 100 players at 2 each.
local PLAYERS_EACH = 100
local COMPANIES_EACH = 100
local function savePlayers(kind, count)
    local t = TABLES[kind]
    local rows = table.concat(table.create(count, "(?, ?)"), ", ")
    return `UPDATE {t.name} SET data = new.column2, {t.seen} = unixepoch() FROM (VALUES {rows}) AS new WHERE {t.name}.id = new.column1`
end

function Store.open(done)
    db.transaction({
        [[CREATE TABLE IF NOT EXISTS players(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            key TEXT NOT NULL UNIQUE,
            name TEXT NOT NULL,
            data TEXT NOT NULL DEFAULT '{}',
            first_seen INTEGER NOT NULL,
            last_seen INTEGER NOT NULL)]],
        [[CREATE TABLE IF NOT EXISTS globals(key TEXT PRIMARY KEY, entry TEXT NOT NULL)]],
        -- The money of a job. A row is never deleted: a job that is switched off and
        -- comes back finds what it had.
        [[CREATE TABLE IF NOT EXISTS companies(
            name TEXT PRIMARY KEY,
            balance INTEGER NOT NULL DEFAULT 0 CHECK(balance BETWEEN 0 AND 1000000000000))]],
        [[CREATE TABLE IF NOT EXISTS logs(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            at INTEGER NOT NULL,
            category TEXT NOT NULL,
            script TEXT NOT NULL,
            player INTEGER,
            text TEXT NOT NULL,
            data TEXT,
            character INTEGER)]],
        [[CREATE INDEX IF NOT EXISTS logs_at ON logs(at)]],
        -- `deleted` is when, so one can be brought back. `playing` is 1 for the one
        -- that is played now, for a restart of Onyx.
        [[CREATE TABLE IF NOT EXISTS characters(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            player INTEGER NOT NULL,
            slot INTEGER NOT NULL,
            first_name TEXT NOT NULL,
            last_name TEXT NOT NULL,
            birth TEXT NOT NULL,
            data TEXT NOT NULL DEFAULT '{}',
            created INTEGER NOT NULL,
            played INTEGER NOT NULL DEFAULT 0,
            playing INTEGER NOT NULL DEFAULT 0,
            deleted INTEGER)]],
        [[CREATE INDEX IF NOT EXISTS characters_player ON characters(player)]],
        [[CREATE UNIQUE INDEX IF NOT EXISTS characters_slot ON characters(player, slot) WHERE deleted IS NULL]],
    }, function(ok, err)
        if not ok then
            return done(nil, err)
        end
        -- A log from before there were characters.
        db.all("SELECT 1 AS there FROM sqlite_master WHERE type = 'table' AND name = 'logs' AND sql LIKE '%character INTEGER%'", function(rows, why)
            if not rows then
                return done(nil, why)
            end
            local function read(_, wrong)
                if wrong then
                    return done(nil, wrong)
                end
                db.all("SELECT name, balance FROM companies", function(companies, why)
                    if not companies then
                        return done(nil, why)
                    end
                    db.all("SELECT key, entry FROM globals", function(globals, err)
                        done(globals, err, companies)
                    end)
                end)
            end
            if #rows > 0 then
                return read()
            end
            db.run("ALTER TABLE logs ADD COLUMN character INTEGER", read)
        end)
    end)
end

-- A character without its data, but with the few things the choice shows of it.
local CHARACTER = [[SELECT id, player, slot, first_name AS first, last_name AS last, birth, created, played, playing,
    CASE WHEN json_valid(data) THEN json_extract(data, '$.money.v') END AS money,
    CASE WHEN json_valid(data) THEN json_extract(data, '$."job.saved".v') END AS job,
    CASE WHEN json_valid(data) THEN json_extract(data, '$."gang.saved".v') END AS gang
    FROM characters ]]

local function readCharacters(where, values, done)
    db.all(CHARACTER .. where, values, function(rows, err)
        for _, row in rows or {} do
            for _, key in { "money", "job", "gang" } do
                local ok, value = pcall(json.decode, row[key])
                row[key] = ok and type(value) == "table" and value or nil
            end
        end
        done(rows, err)
    end)
end

-- Finds the player's row, or makes it. With `characters`, row.list has theirs.
function Store.load(key, name, characters, done)
    local t = os.time()
    db.transaction({
        {
            query = [[INSERT INTO players(key, name, first_seen, last_seen) VALUES(?, ?, ?, ?)
                ON CONFLICT(key) DO UPDATE SET name = excluded.name, last_seen = excluded.last_seen]],
            values = { key, name, t, t },
        },
    }, function(ok, err)
        if not ok then
            return done(nil, err or "not saved")
        end
        db.all("SELECT id, data FROM players WHERE key = ?", { key }, function(rows, why)
            local row = rows and rows[1]
            if not row or not characters then
                return done(row, why or "no row")
            end
            readCharacters("WHERE player = ? AND deleted IS NULL ORDER BY slot", { row.id }, function(list, wrong)
                row.list = list
                done(list and row, wrong)
            end)
        end)
    end)
end

-- The data of one, and from now on it is the one that is played.
function Store.openCharacter(player, id, done)
    db.transaction({
        { query = "UPDATE characters SET playing = (id = ?), played = CASE id WHEN ? THEN unixepoch() ELSE played END WHERE player = ? AND deleted IS NULL",
            values = { id, id, player } },
    }, function(ok, err)
        if not ok then
            return done(nil, err or "not saved")
        end
        db.all("SELECT data FROM characters WHERE id = ? AND player = ? AND deleted IS NULL", { id, player }, function(rows, why)
            done(rows and rows[1], why or "no row")
        end)
    end)
end

function Store.notPlaying(player)
    db.run("UPDATE characters SET playing = 0 WHERE player = ? AND playing = 1", { player }, function(_, err)
        if err then
            Core.say(`couldn't save that a character isn't played any more: {err}`)
        end
    end)
end

-- c: player, slot, first, last, birth, starts, aDay. Gives the new row, or nil with
-- an error, or only nil when they made too many today.
--
-- What somebody had before there were characters goes to their first one, in the
-- same transaction, so it is never in two places or in none.
function Store.createCharacter(c, done)
    local t = os.time()
    db.transaction({
        {
            query = [[INSERT INTO characters(player, slot, first_name, last_name, birth, created, data)
                SELECT p.id, ?, ?, ?, ?, ?, CASE WHEN n.total = 0 THEN p.data WHEN n.total < ? THEN '{}' ELSE ? END
                FROM players p, (SELECT count(*) AS total, coalesce(sum(created > ?), 0) AS today FROM characters WHERE player = ?) n
                WHERE p.id = ? AND n.today < ?]],
            values = { c.slot, c.first, c.last, c.birth, t, c.starts, '{"money":{"v":{},"s":"owner"}}', t - 86400, c.player, c.player, c.aDay },
        },
        {
            query = "UPDATE players SET data = '{}' WHERE id = ? AND data <> '{}' AND (SELECT count(*) FROM characters WHERE player = ?) = 1",
            values = { c.player, c.player },
        },
    }, function(ok, err)
        if not ok then
            return done(nil, err or "not saved")
        end
        readCharacters("WHERE player = ? AND slot = ? AND deleted IS NULL", { c.player, c.slot }, function(rows, why)
            done(rows and rows[1], why)
        end)
    end)
end

function Store.deleteCharacter(player, id, done)
    db.run("UPDATE characters SET deleted = unixepoch(), playing = 0 WHERE id = ? AND player = ? AND deleted IS NULL", { id, player },
        function(_, err)
            done(err)
        end)
end

-- { player, taken = { [slot] = true } }, or nil.
function Store.findDeleted(id, done)
    db.all([[SELECT gone.player, here.slot FROM characters gone
        LEFT JOIN characters here ON here.player = gone.player AND here.deleted IS NULL
        WHERE gone.id = ? AND gone.deleted IS NOT NULL]], { id }, function(rows, err)
        if not rows or #rows == 0 then
            return done(nil, err)
        end
        local taken = {}
        for _, row in rows do
            if type(row.slot) == "number" then
                taken[row.slot] = true
            end
        end
        done({ player = rows[1].player, taken = taken })
    end)
end

function Store.restoreCharacter(id, slot, done)
    db.run("UPDATE characters SET deleted = NULL, slot = ? WHERE id = ? AND deleted IS NOT NULL", { slot, id }, function(_, err)
        if err then
            return done(nil, err)
        end
        readCharacters("WHERE id = ? AND deleted IS NULL", { id }, function(rows, why)
            done(rows and rows[1], why)
        end)
    end)
end

-- What is saved of a player: only the values marked to be saved.
local function encodeRecord(record)
    local keep = {}
    for key, entry in record.data do
        if entry.save then
            keep[key] = { v = entry.v, s = entry.sync }
        end
    end
    return json.encode(keep)
end

local function nextBatch()
    local batch = { list = {}, players = {}, first = {}, companies = {}, globals = {}, logs = {}, bytes = 0 }
    local function full()
        return #batch.list >= BATCH_ITEMS or batch.bytes >= BATCH_BYTES
    end
    local function add(query, values, size)
        table.insert(batch.list, { query = query, values = values })
        batch.bytes += size
    end

    -- Company accounts first: a few bytes each, and the balance as it is now.
    local names, balances = {}, {}
    for name in Store.companies do
        if #names == COMPANIES_EACH then
            break
        end
        table.insert(names, name)
        table.insert(balances, name)
        table.insert(balances, Companies.balance[name] or 0)
    end
    if #names > 0 then
        local rows = table.concat(table.create(#names, "(?, ?)"), ", ")
        add(`INSERT INTO companies(name, balance) VALUES {rows} ON CONFLICT(name) DO UPDATE SET balance = excluded.balance`, balances, 0)
        batch.companies = names
    end

    local waiting, size = { c = {}, p = {} }, 0
    local function take(row, record)
        local kind, text = string.sub(row, 1, 1), encodeRecord(record)
        local values = waiting[kind]
        table.insert(values, tonumber(string.sub(row, 2)))
        table.insert(values, text)
        size += #text
        batch.players[row] = record
        if #values == PLAYERS_EACH * 2 then
            add(savePlayers(kind, PLAYERS_EACH), values, 0)
            waiting[kind] = {}
        end
    end
    -- Then the players whose money moved together with somebody else's.
    for row in Store.first do
        local record = Store.players[row]
        if not record then
            Store.first[row] = nil
        elseif size < BATCH_BYTES then
            batch.first[row] = true
            take(row, record)
        end
    end
    for row, record in Store.players do
        if size >= BATCH_BYTES then
            break
        end
        if not batch.players[row] then
            take(row, record)
        end
    end
    for kind, values in waiting do
        if #values > 0 then
            add(savePlayers(kind, #values / 2), values, 0)
        end
    end
    batch.bytes = size
    for key in Store.globals do
        if full() then
            return batch
        end
        local entry = Data.globals[key]
        if entry and entry.save then
            local text = json.encode({ v = entry.v, s = entry.sync })
            add("INSERT INTO globals(key, entry) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET entry = excluded.entry",
                { key, text }, #text)
        else
            add("DELETE FROM globals WHERE key = ?", { key }, 0)
        end
        batch.globals[key] = true
    end
    -- Log lines go on their own, so that one that can't be saved never holds up
    -- what players have.
    if #batch.list > 0 then
        return batch
    end
    for _, line in Store.logs do
        if full() then
            return batch
        end
        add("INSERT INTO logs(at, category, script, player, character, text, data) VALUES(?, ?, ?, NULLIF(?, 0), NULLIF(?, 0), ?, NULLIF(?, ''))",
            -- No nil in here: FasterMP counts the values, and a nil isn't one.
            { line.at, line.category, line.script, line.player or 0, line.character or 0, line.text, line.data or "" },
            #line.text + #(line.data or ""))
        table.insert(batch.logs, line)
    end
    return batch
end

local function send(batch, done)
    for row, record in batch.players do
        Store.players[row] = nil
        Store.first[row] = nil
        Store.writing[row] = record
    end
    for _, name in batch.companies do
        Store.companies[name] = nil
    end
    for key in batch.globals do
        Store.globals[key] = nil
    end
    if #batch.logs > 0 then
        Store.logs = table.move(Store.logs, #batch.logs + 1, #Store.logs, 1, {})
    end
    db.transaction(batch.list, function(ok, err)
        for row, record in batch.players do
            Store.writing[row] = nil
            if not ok then
                Store.players[row] = Store.players[row] or record
            end
        end
        if not ok then
            for row in batch.first do
                Store.first[row] = true
            end
            for _, name in batch.companies do
                Store.companies[name] = true
            end
            for key in batch.globals do
                Store.globals[key] = true
            end
            Store.logs = table.move(Store.logs, 1, #Store.logs, #batch.logs + 1, batch.logs)
            Core.say(`CAN'T SAVE, trying again soon: {err or "unknown reason"}`)
        end
        done(ok)
    end)
end

function Store.waiting()
    return next(Store.players) ~= nil or next(Store.companies) ~= nil or next(Store.globals) ~= nil or #Store.logs > 0
end

-- Saves once, a little later, however many changes ask for it.
function Store.soon()
    if Store.timer or Store.busy or Core.stopping then
        return
    end
    Store.timer = set_timeout(math.max(0.1, Config.save_seconds) * 1000, function()
        Store.timer = nil
        Store.flush()
    end)
end

function Store.flush()
    if Store.busy or not Store.waiting() then
        return
    end
    local batch = nextBatch()
    if #batch.list == 0 then
        return
    end
    Store.busy = true
    send(batch, function(ok)
        Store.busy = false
        if not Store.waiting() then
            return
        end
        if ok then
            Store.flush()
        else
            Store.soon()
        end
    end)
end

-- The server is stopping: hand everything over now. The writes are done in order,
-- after anything that is still going.
function Store.last()
    Store.writing = {}
    while Store.waiting() do
        local batch = nextBatch()
        if #batch.list == 0 then
            return
        end
        send(batch, function() end)
        Store.writing = {}
    end
end

function Store.playerChanged(record)
    if record.row then
        Store.players[record.row] = record
        Store.soon()
    end
end

-- A record whose money moved together with another's, or with a company's: it is
-- written before the others, in the same transaction as its other side.
function Store.together(record)
    if record.row then
        Store.first[record.row] = true
    end
end

function Store.companyChanged(name)
    Store.companies[name] = true
    Store.soon()
end

function Store.globalChanged(key)
    Store.globals[key] = true
    Store.soon()
end

-- A record that isn't on the disk yet is newer than what the disk says.
function Store.unwritten(row)
    return Store.players[row] or Store.writing[row]
end

-- ---------------------------------------------------------------- the job of somebody away
-- Only for rows that no record in memory stands for: jobs.luau sees to that. A job
-- belongs to a character ("c"), or to the player ("p") on a server without characters.
local AWAY = {
    c = { table = "characters", name = "first_name || ' ' || last_name", alive = "deleted IS NULL AND " },
    p = { table = "players", name = "name", alive = "" },
}
local SAVED_JOB = [[CASE WHEN json_valid(data) THEN json_extract(data, '$."job.saved".v.name') END AS job,
    CASE WHEN json_valid(data) THEN json_extract(data, '$."job.saved".v.grade') END AS grade]]

-- Who has this job on the disk, the highest grades first: rows of { id, name, grade }.
function Store.readMembers(kind, job, count, done)
    local a = AWAY[kind]
    db.all(`SELECT * FROM (SELECT id, {a.name} AS name, {SAVED_JOB} FROM {a.table} WHERE {a.alive}1) `
        .. "WHERE job = ? ORDER BY grade DESC, id LIMIT ?", { job, count }, done)
end

-- One row of { id, name, job, grade }, false when there is none, nil and why when the
-- database refused. job and grade are db.NULL for somebody who never had one.
function Store.readJob(kind, id, done)
    local a = AWAY[kind]
    db.all(`SELECT id, {a.name} AS name, {SAVED_JOB} FROM {a.table} WHERE {a.alive}id = ?`, { id }, function(rows, err)
        done(rows and (rows[1] or false), err)
    end)
end

-- Changes the job in what is saved and leaves everything else of it alone, in one
-- statement, so nothing can come between reading and writing. The same job keeps its
-- duty. `done` gets how many rows it changed: 0 when there is nobody with this id.
function Store.patchJob(kind, id, job, grade, done)
    local a = AWAY[kind]
    db.run(`UPDATE {a.table} SET data = ` .. [[json_set(data, '$."job.saved".v', json_object('name', ?, 'grade', ?, 'duty',
        json(CASE WHEN json_extract(data, '$."job.saved".v.name') = ? AND json_extract(data, '$."job.saved".v.duty') THEN 'true' ELSE 'false' END)))]]
        .. ` WHERE {a.alive}id = ? AND json_valid(data)`, { job, grade, job, id }, done)
end

function Store.trimLogs()
    if Config.log_days > 0 then
        db.run("DELETE FROM logs WHERE at < ?", { os.time() - Config.log_days * 86400 }, function(_, err)
            if err then
                Core.say(`couldn't remove old log lines: {err}`)
            end
        end)
    end
end

function Store.readLogs(count, done)
    db.all([[SELECT l.at, l.category, l.script, l.text, p.name, c.first_name || ' ' || c.last_name AS character FROM logs l
        LEFT JOIN players p ON p.id = l.player LEFT JOIN characters c ON c.id = l.character
        ORDER BY l.id DESC LIMIT ?]], { count }, done)
end
