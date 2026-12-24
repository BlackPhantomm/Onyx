-- Put by the tests into a script written for XEL, first in its list, so not a line of the
-- script changes. It prints what the script sends to the games, and types and answers for
-- them, which test bots can't: `p_xel_dice cmd 1 roll 2d6` is player 1 typing /roll 2d6,
-- `p_xel_dice act 1 xel:ui:result [3, 2]` is what the game of player 1 sends.
local NAME = "__NAME__"
local real, hears, commands = { net = net, register = register_command }, {}, {}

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
    elseif args[1] == "act" then
        local list = json.decode(string.match(raw, "^%S+ act %S+ %S+ (.+)$") or "[]")
        hears[args[3]](source, table.unpack(list, 1, 6))
    end
end)
