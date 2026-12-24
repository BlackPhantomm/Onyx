register_command("two", function(_, args)
    print("TWO", json.encode({ call("onyx_ui", "RegisterPlace", args[1], { label = "Second", by = args[2] }, function() end) }))
end)
