JobSection("trucking", {
    label = "Trucking",
    enabled = true,
    jobs = {
        {
            name = "trucker", label = "Trucker",
            grades = {
                { label = "Driver", pay = 100 },
                { label = "Long haul", pay = 175 },
                { label = "Dispatcher", pay = 300, boss = true },
            },
        },
    },
})
