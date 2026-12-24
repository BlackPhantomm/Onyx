-- The stand-in's part in the game. A script of XEL sends its menus, forms and bars to the
-- game, where XEL's core would show them. Here they go on to the stand-in's server, which
-- shows them as the screens of Onyx, and the answer goes back as from the game.
for event, kind in { ["xel:ui:menu"] = "menu", ["xel:ui:dialog"] = "dialog", ["xel:ui:progress"] = "progress" } do
    net.on(event, function(id, def)
        net.emit("xel_core:ask", kind, id, def)
    end)
end

net.on("xel:ui:notify", function(def)
    net.emit("xel_core:notify", def)
end)

net.on("xel:ui:close", function(id)
    net.emit("xel_core:close", id)
end)

net.on("xel_core:answer", function(id, value)
    if value == nil then
        value = false
    end
    net.emit("xel:ui:result", id, value)
end)

-- The prompt by a key and the small sheet of what there is to do are Onyx's own. The
-- script that asks is known from the call, not from the name it gives.
provide("prompt", function(_, text)
    return call("onyx_ui", "Prompt", type(text) == "string" and text or "", invoking()) == true
end)

provide("task", function(_, values)
    local sheet = false
    if type(values) == "table" then
        sheet = { title = values.title, text = values.text or values.note, done = values.done, count = values.count }
    end
    return call("onyx_ui", "Task", sheet, invoking()) == true
end)
