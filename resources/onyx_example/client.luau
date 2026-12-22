-- The half that runs in each player's game. It only reads: the server decides.
Onyx.OnGlobalChange(function(key, value)
    if key == "example.motd" and value then
        ui.notify(value, 6000)
    end
end)
