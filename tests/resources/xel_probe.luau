-- Put by the tests into a script written for XEL, first in its list, so not a line of the
-- script changes. It prints what the script sends to the games, and types and answers for
-- them, which test bots can't: `p_xel_dice cmd 1 roll 2d6` is player 1 typing /roll 2d6,
-- `p_xel_dice act 1 xel:ui:result [3, 2]` is what the game of player 1 sends.
local NAME = "__NAME__"
local real, hears, commands, spots = { net = net, register = register_command, player = player }, {}, {}, {}
local asked = 0

-- `p_xel_dice at 1 10 10 5` puts player 1 there, for this script.
player = function(source)
    local p = real.player(source)
    if p and spots[source] then
        p.pos, p.heading = spots[source], 90
    end
    return p
end

net = setmetatable({
    emit = function(source, name, ...)
        print(`SENT {name} {source} {json.encode({ ... })}`)
        return real.net.emit(source, name, ...)
    end,
    on = function(name, fn)
        hears[name] = fn
        return real.net.on(name, fn)
    end,
}, { __index = real.net })

register_command = function(name, fn, more)
    commands[name] = fn
    return real.register(name, fn, more)
end

real.register("p_" .. NAME, function(_, args, raw)
    local source = tonumber(args[2])
    if args[1] == "cmd" then
        local typed = string.match(raw, "^%S+ cmd %S+ (.+)$")
        if not commands[args[3]] then
            return print(`NO COMMAND {args[3]}`)
        end
        commands[args[3]](source, { table.unpack(args, 4) }, typed)
    elseif args[1] == "at" then
        spots[source] = { x = tonumber(args[3]), y = tonumber(args[4]), z = tonumber(args[5]) }
    elseif args[1] == "rpc" then
        -- `p_xel_dice rpc money.add ["@1", "cash", 5]`: the script asks the core, as XEL's
        -- kit does. @1 is how XEL scripts name player 1.
        local as = args[3] == "as" and args[4]
        local text = string.gsub(string.match(raw, as and "^%S+ rpc %S+ as %S+ (.+)$" or "^%S+ rpc %S+ (.+)$") or "[]", "@(%d+)", function(n)
            local p = XEL.getPlayer(tonumber(n))
            return p and p.citizenid or "@" .. n
        end)
        asked += 1
        local out = table.pack(pcall(call, "xel_core", "rpc", as or NAME, "t" .. asked, args[2], table.unpack(json.decode(text), 1, 6)))
        print("RPC", json.encode({ table.unpack(out, 2, out.n) }))
    elseif args[1] == "emit" then
        -- `p_xel_core emit onyx:choosing [1]`: an event between scripts.
        emit(args[2], table.unpack(json.decode(string.match(raw, "^%S+ emit %S+ (.+)$") or "[]"), 1, 6))
    elseif args[1] == "ask" then
        local out = table.pack(pcall(call, args[2], args[3], NAME, ""))
        print("ASKED", json.encode({ out[1], out[2] == nil and "nothing" or out[2] }))
    elseif args[1] == "act" then
        local list = json.decode(string.match(raw, "^%S+ act %S+ %S+ (.+)$") or "[]")
        hears[args[3]](source, table.unpack(list, 1, 6))
    end
end)
