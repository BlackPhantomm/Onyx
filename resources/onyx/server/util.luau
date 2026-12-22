-- Shared by the other server files. Everything internal lives in Core.
Core = {
    version = "0.1.0",
    ready = false,
    stopping = false,
}

Core.LIMITS = {
    key = 48,             -- "onyx:" is added in front, FasterMP allows 64
    value = 8 * 1024,     -- FasterMP's own limit for a value players get
    keys = 64,            -- for one player
    global_keys = 256,
    log_text = 500,
    log_data = 2048,
    log_waiting = 2000,
}

function Core.say(text)
    print(text)
end

-- A copy as another script would get it, and its size. nil when it can't be sent.
function Core.copy(value)
    local ok, text = pcall(json.encode, value)
    if not ok or type(text) ~= "string" then
        return nil
    end
    local read, copy = pcall(json.decode, text)
    if not read then
        return nil
    end
    return copy, #text
end

function Core.goodKey(key)
    return type(key) == "string" and #key >= 1 and #key <= Core.LIMITS.key
        and string.match(key, "^[%w_%.%-]+$") ~= nil
end

function Core.goodNumber(n)
    return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end
