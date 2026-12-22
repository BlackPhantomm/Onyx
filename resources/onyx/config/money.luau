-- The accounts players have. Add your own, such as { name = "dirty", label = "Dirty money" }.
-- `start` is what a new player gets. Someone who was here before a new account was
-- added has 0 in it. Guests get nothing: they could come back for more every time.
Config.accounts = {
    { name = "cash", label = "Cash", start = 500 },
    { name = "bank", label = "Bank", start = 2500 },
}
