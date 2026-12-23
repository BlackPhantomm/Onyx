-- Ranks count from 0, the lowest. A character has one gang, next to their job.
-- boss = true marks a rank that scripts may let bring people in and throw them out.
-- enabled = false turns a whole section off. Who is in one of its gangs is in none
-- until it is on again, and then is back in it.
GangSection("street", {
    label = "Street",
    enabled = true,
    gangs = {
        {
            name = "vipers", label = "Vipers",
            grades = {
                { label = "Prospect" },
                { label = "Member" },
                { label = "Enforcer" },
                { label = "Leader", boss = true },
            },
        },
        {
            name = "kings", label = "Kings",
            grades = {
                { label = "Prospect" },
                { label = "Member" },
                { label = "Enforcer" },
                { label = "Leader", boss = true },
            },
        },
    },
})
