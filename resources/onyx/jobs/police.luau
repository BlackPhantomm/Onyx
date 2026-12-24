JobSection("police", {
    label = "Police",
    enabled = true,
    jobs = {
        {
            name = "police", label = "Police", account = true,
            grades = {
                { label = "Recruit", pay = 150 },
                { label = "Officer", pay = 250 },
                { label = "Sergeant", pay = 350 },
                { label = "Lieutenant", pay = 450 },
                { label = "Chief", pay = 600, boss = true },
            },
        },
    },
})
