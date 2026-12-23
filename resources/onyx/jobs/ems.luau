JobSection("ems", {
    label = "EMS",
    enabled = true,
    jobs = {
        {
            name = "ambulance", label = "EMS",
            grades = {
                { label = "Trainee", pay = 150 },
                { label = "Paramedic", pay = 250 },
                { label = "Doctor", pay = 400 },
                { label = "Chief", pay = 600, boss = true },
            },
        },
    },
})
