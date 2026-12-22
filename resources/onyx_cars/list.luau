-- Reads the sections. A bad line is left out and named in the console, and the
-- rest still works.
Cars = { sections = {}, order = {}, byName = {}, problems = {} }

local function problem(text)
    table.insert(Cars.problems, text)
end

local function readCar(section, i, car)
    if type(car) ~= "table" then
        return problem(`{section}: line {i} is not a car`)
    end
    local name = car.name
    if type(name) ~= "string" or not string.match(name, "^[%w_%-]+$") then
        return problem(`{section}: car {i} needs a name of letters, digits, _ or -`)
    end
    if Cars.byName[name] then
        return problem(`{section}: "{name}" is already in {Cars.byName[name].section}`)
    end
    if type(car.model) ~= "string" or not string.match(car.model, "^%x+$") or #car.model ~= 16 then
        return problem(`{section}: "{name}" needs a model of 16 hex digits`)
    end
    local price = car.price or 0
    if type(price) ~= "number" or price < 0 or price % 1 ~= 0 then
        return problem(`{section}: "{name}" needs a whole price, 0 or more`)
    end
    return {
        name = name,
        label = type(car.label) == "string" and car.label or name,
        model = string.lower(car.model),
        price = price,
        section = section,
    }
end

-- Section("police", { label = "Police", enabled = true, cars = { ... } })
function Section(name, spec)
    if type(name) ~= "string" or type(spec) ~= "table" or type(spec.cars) ~= "table" then
        return problem(`a section needs a name and a list of cars ({tostring(name)})`)
    end
    if Cars.sections[name] then
        return problem(`the section "{name}" is there twice`)
    end
    if spec.enabled == false then
        return
    end
    local section = { name = name, label = spec.label or name, cars = {} }
    Cars.sections[name] = section
    table.insert(Cars.order, name)
    for i, car in spec.cars do
        local good = readCar(name, i, car)
        if good then
            Cars.byName[good.name] = good
            table.insert(section.cars, good)
        end
    end
end
