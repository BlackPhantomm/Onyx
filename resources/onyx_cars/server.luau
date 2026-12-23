-- call("onyx_cars", "GetCar", "ambulance") and so on, from any script.
provide("GetSections", function()
    local list = {}
    for _, name in Cars.order do
        local section = Cars.sections[name]
        table.insert(list, { name = name, label = section.label, count = #section.cars })
    end
    return list
end)

provide("GetSection", function(name)
    local section = Cars.sections[name]
    if not section then
        return nil, "no_such_section"
    end
    return section.cars
end)

provide("GetCar", function(name)
    local car = Cars.byName[name]
    if not car then
        return nil, "no_such_car"
    end
    return car
end)

on("resource_started", function()
    local count = 0
    for _ in Cars.byName do
        count += 1
    end
    print(`{count} cars in {#Cars.order} sections`)
    for _, text in Cars.problems do
        print(`LEFT OUT: {text}`)
    end
end)
