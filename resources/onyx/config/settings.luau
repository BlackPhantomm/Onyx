-- Onyx settings. Edit, then `restart onyx` in the server console.
-- Created by BlckPhantom
Config = {
    -- How long a change may wait before it is saved, in seconds. Changes made
    -- in that time are saved together. If the server crashes, this is the most
    -- that can be lost. A normal stop or restart saves everything.
    save_seconds = 3,

    -- Days that log lines are kept. 0 keeps them forever.
    log_days = 30,

    -- true: log lines also show in the server console.
    log_to_console = false,

    -- When XEL is on the server, it keeps the money and the jobs, and Onyx only
    -- reads them, so that nothing is counted twice. Gangs are off with XEL for now.
    -- "auto": look for XEL. "yes": it is there. "no": Onyx keeps them itself.
    xel = "auto",

    -- What players type. "" turns one off.
    commands = {
        money = "money",   -- what they have
        job = "job",       -- their job and grade
        duty = "duty",     -- go on or off duty
        gang = "gang",     -- their gang and rank
    },
}
