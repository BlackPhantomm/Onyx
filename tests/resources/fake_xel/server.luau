-- The shapes are those of XEL 1.0.1 (docs/xel_core/shared/data.md).
provide("isReady", function() return true end)
provide("getPlayer", function(source)
    return {
        source = source,
        money = { cash = 11, bank = 22, dirty = 33 },
        job = { name = "taxi", label = "Taxi", type = "service", onDuty = true,
            grade = { level = 1, name = "driver", label = "Driver", salary = 40, isBoss = false } },
    }
end)
