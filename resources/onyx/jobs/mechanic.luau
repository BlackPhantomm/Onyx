-- The mechanic. It has a company account.
-- enabled = false turns this file off. A job of the same name in your own file,
-- listed above this one in resource.toml, wins.
JobSection("mechanic", {
    label = "Mechanic",
    enabled = true,
    jobs = {
        {
            name = "mechanic", label = "Mechanic", account = true,
            grades = {
                { label = "Apprentice", pay = 150 },
                { label = "Mechanic", pay = 250 },
                { label = "Garage owner", pay = 450, boss = true },
            },
        },
    },
})
