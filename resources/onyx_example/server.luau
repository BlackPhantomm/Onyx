-- An example to copy. It counts visits, keeps the number for good, and lets
-- staff set a message that everybody's game knows.

Onyx.OnPlayerLoaded(function(player, isJoin)
    -- isJoin is false for people who were already here when this script started.
    if not isJoin then
        return
    end
    -- save: kept for their next visit. sync "owner": their own game knows it too.
    local visits, why = player:Add("example.visits", 1, { save = true, sync = "owner" })
    if not visits then
        return print(`no visit counted for {player.name}: {why}`)
    end
    player:Notify(`Welcome, {player.name}. Visit number {visits}.`)
    player:Log("visits", `visit number {visits}`)
end)

register_command("motd", function(source, args)
    if not Onyx.IsStaff(source, "mod") then
        return source ~= 0 and notice(source, "Staff only.")
    end
    local text = table.concat(args, " ")
    local ok, why = Onyx.SetGlobal("example.motd", text ~= "" and text or nil, { save = true, sync = "all" })
    if not ok then
        print(`the message wasn't set: {why}`)
    end
end, { help = "Staff: set the message of the day" })
