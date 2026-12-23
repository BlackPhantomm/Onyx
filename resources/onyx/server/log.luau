-- One log for every script. Lines are saved in Onyx's database, and each one is
-- also sent out as the event "onyx:log", for scripts that show or forward them.
Log = { dropped = 0 }

function Log.add(category, text, info)
    if not Core.goodKey(category) then
        return nil, "bad_category"
    end
    if type(text) ~= "string" or text == "" then
        return nil, "bad_text"
    end
    info = type(info) == "table" and info or {}

    local extra
    if info.data ~= nil then
        local copy, size = Core.copy(info.data)
        if copy == nil then
            return nil, "bad_value"
        end
        if size > Core.LIMITS.log_data then
            return nil, "too_big"
        end
        extra = json.encode(copy)
    end

    -- Somebody who is still picking a character counts too.
    local source = info.source
    local record = source and (Players.bySource[source] or Players.choosing[source] or Players.loading[source])
    local character = record and record.character
    local line = {
        at = os.time(),
        category = category,
        script = type(info.script) == "string" and string.sub(info.script, 1, 48) or "unknown",
        player = record and record.id or nil,
        character = character and character.id or nil,
        text = string.sub(text, 1, Core.LIMITS.log_text),
        data = extra,
    }

    -- The database has been refusing for a long time: keep the newest.
    if #Store.logs >= Core.LIMITS.log_waiting then
        table.remove(Store.logs, 1)
        Log.dropped += 1
    end
    table.insert(Store.logs, line)
    Store.soon()

    if Config.log_to_console then
        Core.say(`[{line.category}] {line.text}`)
    end
    emit("onyx:log", {
        at = line.at,
        category = line.category,
        script = line.script,
        source = record and record.source or nil,
        name = record and record.name or nil,
        character = character and character.name or nil,
        text = line.text,
        data = info.data,
    })
    return true
end
