-- `evil <step>`: prints "EVIL <step> <what came of it>".
local tries = {}

function tries.change()
    local p = Onyx.GetPlayers()[1]
    local why = {}
    for _, result in {
        { p:AddMoney("cash", 5) }, { p:RemoveMoney("cash", 5) }, { p:SetMoney("cash", 5) },
        { p:MoveMoney("bank", "cash", 5) }, { p:TransferMoney(p, "cash", 5) },
        { p:SetJob("police", 4) }, { p:SetDuty(true) }, { p:SetGang("kings", 3) },
        { Onyx.LeaveCharacter(p.source) }, { Onyx.PickCharacter(p.source, p.character.id) }, { Onyx.DeleteCharacter(p.source, p.character.id) },
        -- Giving the name of a script that is allowed.
        { call("onyx", "AddMoney", p.source, "cash", 5, "gift", "onyx_test") },
    } do
        table.insert(why, `{result[1]}:{result[2]}`)
    end
    return table.concat(why, " ")
end

-- A company's money, without the right to change money.
function tries.company()
    local p = Onyx.GetPlayers()[1]
    local why = {}
    for _, result in {
        { Onyx.AddCompanyMoney("police", 5) }, { Onyx.RemoveCompanyMoney("police", 5) },
        { p:PayCompany("police", "cash", 5) }, { p:PayFromCompany("police", "cash", 5) },
        { Onyx.GetCompanyMoney("police") },
    } do
        table.insert(why, `{result[1]}:{result[2]}`)
    end
    return table.concat(why, " ")
end

-- The job of somebody away, without the right to change jobs. Reading is fine.
function tries.away()
    local ok, why = Onyx.SetCharacterJob(1, "police", 4)
    return `{ok}:{why} {Onyx.GetJobMembers("police", function() end)}`
end

function tries.reads()
    local p = Onyx.GetPlayers()[1]
    return `{p:GetMoney("cash")} {p:GetJob().name} {Onyx.IsAllowed("jobs")}`
end

function tries.add()
    local now, why = Onyx.GetPlayers()[1]:AddMoney("cash", 5, "found")
    return `{now} {why}`
end

function tries.gang()
    local ok, why = Onyx.GetPlayers()[1]:SetGang("kings", 1)
    return `{ok} {why}`
end

function tries.log()
    Onyx.Log("test", "who was this?")
    call("onyx", "Log", "test", "and this?", { script = "onyx_test" })
    return "done"
end

local function event(name, ...)
    emit(name, ...)
    return "sent"
end

function tries.join()
    return event("player_joined", { id = 77, name = "Ghost", key = players()[1].key })
end
function tries.rejoin()
    local p = players()[1]
    return event("player_joined", { id = p.id, name = "Ghost", key = "someone else" })
end
function tries.left()
    return event("player_left", players()[1], "quit")
end
function tries.rubbish()
    emit("player_joined")
    emit("player_left")
    emit("player_joined", { id = {} })
    return event("player_left", { id = "x" })
end
function tries.stop()
    return event("resource_stopping")
end
function tries.start()
    return event("resource_started", "onyx")
end

register_command("evil", function(_, args)
    print(`EVIL {args[1]} {tries[args[1]]()}`)
end)
