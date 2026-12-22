-- Saving. Nothing here is asked for while a script waits: everything is kept in
-- memory, and what changed is written together a little later.
Store = {
    players = {},   -- [onyx id] = record that has to be written
    writing = {},   -- [onyx id] = record that is being written
    globals = {},   -- [key] = true
    logs = {},
    busy = false,
    timer = nil,
}

local BATCH_ITEMS = 40            -- FasterMP takes 64 statements at once
local BATCH_BYTES = 400 * 1024    -- and 1 MiB of values

-- Everybody who changed goes in one transaction, so that money that went from one
-- player to another is saved for both or for neither. A statement takes 250
-- values, so 100 players at 2 each.
local PLAYERS_EACH = 100
local function savePlayers(count)
    local rows = table.concat(table.create(count, "(?, ?)"), ", ")
    return `UPDATE players SET data = new.column2, last_seen = unixepoch() FROM (VALUES {rows}) AS new WHERE players.id = new.column1`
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
        [[CREATE TABLE IF NOT EXISTS logs(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            at INTEGER NOT NULL,
            category TEXT NOT NULL,
            script TEXT NOT NULL,
            player INTEGER,
            text TEXT NOT NULL,
            data TEXT)]],
        [[CREATE INDEX IF NOT EXISTS logs_at ON logs(at)]],
    }, function(ok, err)
        if not ok then
            return done(nil, err)
        end
        db.all("SELECT key, entry FROM globals", done)
    end)
end

-- Finds the player's row, or makes it.
function Store.load(key, name, done)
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
            done(rows and rows[1], why or "no row")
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
    local batch = { list = {}, players = {}, globals = {}, logs = {}, bytes = 0 }
    local function full()
        return #batch.list >= BATCH_ITEMS or batch.bytes >= BATCH_BYTES
    end
    local function add(query, values, size)
        table.insert(batch.list, { query = query, values = values })
        batch.bytes += size
    end

    local values, size = {}, 0
    for id, record in Store.players do
        if size >= BATCH_BYTES then
            break
        end
        local text = encodeRecord(record)
        table.insert(values, id)
        table.insert(values, text)
        size += #text
        batch.players[id] = record
        if #values == PLAYERS_EACH * 2 then
            add(savePlayers(PLAYERS_EACH), values, 0)
            values = {}
        end
    end
    if #values > 0 then
        add(savePlayers(#values / 2), values, 0)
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
        add("INSERT INTO logs(at, category, script, player, text, data) VALUES(?, ?, ?, NULLIF(?, 0), ?, NULLIF(?, ''))",
            -- No nil in here: FasterMP counts the values, and a nil isn't one.
            { line.at, line.category, line.script, line.player or 0, line.text, line.data or "" }, #line.text + #(line.data or ""))
        table.insert(batch.logs, line)
    end
    return batch
end

local function send(batch, done)
    for id, record in batch.players do
        Store.players[id] = nil
        Store.writing[id] = record
    end
    for key in batch.globals do
        Store.globals[key] = nil
    end
    if #batch.logs > 0 then
        Store.logs = table.move(Store.logs, #batch.logs + 1, #Store.logs, 1, {})
    end
    db.transaction(batch.list, function(ok, err)
        for id, record in batch.players do
            Store.writing[id] = nil
            if not ok then
                Store.players[id] = Store.players[id] or record
            end
        end
        if not ok then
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
    return next(Store.players) ~= nil or next(Store.globals) ~= nil or #Store.logs > 0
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
    if record.id then
        Store.players[record.id] = record
        Store.soon()
    end
end

function Store.globalChanged(key)
    Store.globals[key] = true
    Store.soon()
end

-- A record that isn't on the disk yet is newer than what the disk says.
function Store.unwritten(id)
    return Store.players[id] or Store.writing[id]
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
    db.all([[SELECT l.at, l.category, l.script, l.text, p.name FROM logs l
        LEFT JOIN players p ON p.id = l.player ORDER BY l.id DESC LIMIT ?]], { count }, done)
end
