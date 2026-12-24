-- Put into onyx_ui by the tests. It prints what goes to the games, and answers for them,
-- which test bots can't: `act 1 answer [3, 2]` is what the game of player 1 sends, and
-- `at 1 10 20 5` puts them somewhere.
local real, spots, hears = { player = player, net = net, register = register_command }, {}, {}
local commands = {}

net = setmetatable({
    emit = function(source, name, ...)
        print(`SENT {string.gsub(name, "onyx_ui:", "")} {source} {json.encode({ ... })}`)
        return real.net.emit(source, name, ...)
    end,
    on = function(name, fn)
        hears[name] = fn
        return real.net.on(name, fn)
    end,
}, { __index = real.net })

player = function(source)
    local p = real.player(source)
    if p and spots[source] then
        p.pos, p.heading = spots[source], 90
    end
    return p
end

register_command = function(name, fn, more)
    commands[name] = fn
    return real.register(name, fn, more)
end

-- `cmd 1 place shop` is player 1 typing /place shop.
register_command("cmd", function(_, args)
    commands[args[2]](tonumber(args[1]), { table.unpack(args, 3) })
end)
register_command("rank", function(_, args)
    execute(`add_ace identifier.{real.player(tonumber(args[1])).key} onyx.rank.{args[2]} allow`)
end)
register_command("norank", function(_, args)
    execute(`remove_ace identifier.{real.player(tonumber(args[1])).key} onyx.rank.{args[2]} allow`)
end)
register_command("act", function(_, args, raw)
    local list = json.decode(string.match(raw, "^act %S+ %S+ (.+)$") or "[]")
    hears[`onyx_ui:{args[2]}`](tonumber(args[1]), table.unpack(list, 1, 4))
end)
register_command("at", function(_, args)
    spots[tonumber(args[1])] = { x = tonumber(args[2]), y = tonumber(args[3]), z = tonumber(args[4]) }
end)
