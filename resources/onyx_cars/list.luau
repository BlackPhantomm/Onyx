-- Reads the sections. A bad line is left out and named in the console, and the
-- rest still works.
Cars = { sections = {}, order = {}, byName = {}, problems = {} }

local function problem(text)
    table.insert(Cars.problems, text)
end

-- A plate as it is kept: capitals, no spaces around it. nil when it can't be one.
function Cars.plate(text)
    if type(text) ~= "string" or #text > 32 then
        return nil
    end
    local plate = string.upper(string.match(text, "^%s*(.-)%s*$"))
    if #plate >= 1 and #plate <= 8 and string.match(plate, "^[A-Z0-9 ]+$") then
        return plate
    end
    return nil
end

local function hex(value)
    return type(value) == "string" and #value <= 16 and string.match(value, "^%x+$") ~= nil
end

-- The look as car_props gives it: a kit, and parts of {slot, item}.
local function goodLook(kit, parts)
    if kit ~= nil and not hex(kit) then
        return false
    end
    if parts == nil then
        return true
    end
    if kit == nil or type(parts) ~= "table" then
        return false
    end
    for i, part in parts do
        if type(i) ~= "number" or type(part) ~= "table" or not hex(part[1]) or not hex(part[2]) then
            return false
        end
    end
    return true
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
    local count, repair = car.count, car.repair
    if count ~= nil and (type(count) ~= "number" or count < 1 or count > 1000 or count % 1 ~= 0) then
        return problem(`{section}: "{name}" needs a whole count, 1 to 1000, or none`)
    end
    if repair ~= nil and (type(repair) ~= "number" or repair < 0 or repair > 10080) then
        return problem(`{section}: "{name}" needs a repair time in minutes, 0 to 10080, or none`)
    end
    local plate = car.plate
    if plate ~= nil then
        plate = Cars.plate(plate)
        if not plate then
            return problem(`{section}: "{name}" needs a plate of 1 to 8 letters, digits and spaces, or none`)
        end
    end
    if not goodLook(car.kit, car.parts) then
        return problem(`{section}: "{name}" has a look that can't be read. Paste it from the server log again`)
    end
    return {
        name = name,
        label = type(car.label) == "string" and car.label or name,
        model = string.lower(car.model),
        price = price,
        section = section,
        count = count,
        repair = repair,
        plate = plate,
        kit = car.kit,
        parts = car.parts,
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
