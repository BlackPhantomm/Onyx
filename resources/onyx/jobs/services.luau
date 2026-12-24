-- Taxi, fisher, courier and car dealer. Each has a company account.
-- enabled = false turns this file off. A job of the same name in your own file,
-- listed above this one in resource.toml, wins.
JobSection("services", {
    label = "Services",
    enabled = true,
    jobs = {
        {
            name = "taxi", label = "Taxi", account = true,
            grades = {
                { label = "Driver", pay = 150 },
                { label = "Owner", pay = 350, boss = true },
            },
        },
        {
            name = "fisher", label = "Fisher", account = true,
            grades = {
                { label = "Deckhand", pay = 100 },
                { label = "Owner", pay = 300, boss = true },
            },
        },
        {
            name = "courier", label = "Courier", account = true,
            grades = {
                { label = "Courier", pay = 125 },
                { label = "Owner", pay = 325, boss = true },
            },
        },
        {
            name = "cardealer", label = "Car dealer", account = true,
            grades = {
                { label = "Salesperson", pay = 150 },
                { label = "Owner", pay = 450, boss = true },
            },
        },
    },
})
