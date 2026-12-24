-- Grades count from 0, the lowest. `pay` is for each payday (config/jobs.luau).
-- boss = true marks a grade that scripts may let hire and fire.
-- duty = false: a job without duty. It counts as always on duty.
-- account = true: the job has a company account, shared money that scripts pay
-- into and out of (docs/api.md, "Company accounts").
-- enabled = false turns a whole section off. Who has one of its jobs is without
-- a job until it is on again, and then has it back.
JobSection("civilian", {
    label = "Civilian",
    enabled = true,
    jobs = {
        {
            name = "unemployed", label = "Unemployed", duty = false,
            grades = {
                { label = "Freelancer", pay = 0 },
            },
        },
    },
})
