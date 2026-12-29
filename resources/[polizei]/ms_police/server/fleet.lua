-- Fuhrpark: gekaufte Dienstfahrzeuge je Job mit festem Kennzeichen und Tuning. Was gerade draußen steht, weiß server/garage.lua.
Fleet = {}

local cfg = Config.Fleet
local units = {}               -- [id] = { id, plate, job, garage, model, label, grade, type, category, price, props }
local dirty = {}               -- [id] = true: Tuning geändert, noch nicht in der Datenbank
local loaded, broken = false, false

local function load()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `ms_police_vehicles` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `plate` VARCHAR(8) NOT NULL,
            `job` VARCHAR(50) NOT NULL,
            `garage` VARCHAR(40) NOT NULL,
            `model` VARCHAR(60) NOT NULL,
            `label` VARCHAR(60) NOT NULL,
            `grade` INT NOT NULL DEFAULT 0,
            `type` VARCHAR(20) NOT NULL DEFAULT 'automobile',
            `category` VARCHAR(40) NOT NULL DEFAULT '',
            `price` INT NOT NULL DEFAULT 0,
            `props` LONGTEXT NOT NULL,
            `bought_by` VARCHAR(80) NOT NULL,
            `bought_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `plate` (`plate`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    for _, row in ipairs(MySQL.query.await('SELECT * FROM `ms_police_vehicles`') or {}) do
        units[row.id] = {
            id = row.id, plate = row.plate, job = row.job, garage = row.garage, model = row.model, label = row.label, grade = row.grade,
            type = row.type, category = row.category ~= '' and row.category or nil, price = row.price, props = json.decode(row.props) or {},
        }
    end
end

CreateThread(function()
    local ok, err = pcall(load)
    if not ok then
        broken = true
        print(('[ms_police] Der Fuhrpark konnte nicht geladen werden: %s'):format(err))
    end
    loaded = true
end)

local function wait()
    while not loaded do Wait(50) end
end

function Fleet.unit(id)
    wait()
    return units[id]
end

function Fleet.byPlate(plate)
    for _, unit in pairs(units) do
        if unit.plate == plate then return unit end
    end
end

-- Steht die Einheit in dieser Garage? Wurde ihre Garage gelöscht, taucht sie in jeder Garage des Jobs auf.
function Fleet.isIn(unit, garage)
    if not garage.jobs[unit.job] then return false end
    if unit.garage == garage.id then return true end
    for _, other in ipairs(Config.Garages) do
        if other.id == unit.garage then return other.jg ~= nil or other.jobs[unit.job] == nil end
    end
    return true
end

function Fleet.list(garage, job)
    wait()
    local out = {}
    for _, unit in pairs(units) do
        if unit.job == job and Fleet.isIn(unit, garage) then out[#out + 1] = unit end
    end
    table.sort(out, function(a, b)
        if a.label ~= b.label then return a.label < b.label end
        return a.plate < b.plate
    end)
    return out
end

-- Wer für seinen Job kaufen und verkaufen darf: Rang aus dem /policecreator, sonst Chef-Ränge und der höchste Rang
function Fleet.isBuyer(xPlayer)
    local grade = tonumber(xPlayer.job.grade) or 0
    local min = cfg.buyers[xPlayer.job.name]
    if min then return grade >= min end
    if Util.has(cfg.bossGrades, xPlayer.job.grade_name) then return true end
    local job, highest = (ESX.GetJobs() or {})[xPlayer.job.name], nil
    for _, row in pairs(job and job.grades or {}) do highest = math.max(highest or 0, tonumber(row.grade) or 0) end
    return highest ~= nil and grade >= highest
end

local function newPlate()
    local prefix = Config.Garage.platePrefix:sub(1, 5):upper()
    for _ = 1, 50 do
        local plate = prefix
        for _ = 1, 8 - #prefix do plate = plate .. math.random(0, 9) end
        if not Fleet.byPlate(plate) then
            local ok, taken = pcall(MySQL.scalar.await, 'SELECT 1 FROM `owned_vehicles` WHERE `plate` = ?', { plate })
            if not ok or not taken then return plate end
        end
    end
end

-- Aussehen aus dem /policecreator als Startwert, im Format von ox_lib
local function startProps(vehicle)
    local props = { livery = vehicle.livery }
    if vehicle.colours then props.color1, props.color2 = vehicle.colours[1], vehicle.colours[2] end
    if vehicle.extras then
        props.extras = {}
        for id, on in pairs(vehicle.extras) do props.extras[tostring(id)] = on and 0 or 1 end
    end
    return props
end

-- Wer kaufen darf und ob er an der Garage steht, prüft server/garage.lua
function Fleet.buy(source, xPlayer, garage, index, model, price)
    wait()
    if broken then return false, 'Die Datenbank war beim Start nicht erreichbar.' end
    local vehicle, job = garage.vehicles[index], xPlayer.job.name
    if not vehicle or vehicle.model ~= model or (vehicle.price or 0) ~= price then return false, 'Das Angebot hat sich geändert, öffne die Garage noch einmal.' end

    local paid, unit
    local ok, err = pcall(function()
        local plate = newPlate()
        if not plate then return end
        local reason
        paid, reason = Treasury.take(job, price)
        if not paid then unit = reason return end
        local new = {
            plate = plate, job = job, garage = garage.id, model = vehicle.model, label = vehicle.label, grade = vehicle.grade or 0,
            type = vehicle.type or 'automobile', category = vehicle.category, price = price, props = startProps(vehicle),
        }
        new.id = MySQL.insert.await(
            'INSERT INTO `ms_police_vehicles` (`plate`, `job`, `garage`, `model`, `label`, `grade`, `type`, `category`, `price`, `props`, `bought_by`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { new.plate, new.job, new.garage, new.model, new.label, new.grade, new.type, new.category or '', new.price, json.encode(new.props), xPlayer.getName():sub(1, 80) })
        if new.id then
            units[new.id] = new
            unit = new
        end
    end)

    if type(unit) == 'table' then
        print(('[ms_police] %s hat %s (%s) für %s gekauft: %d $'):format(GetPlayerName(source) or source, unit.label, unit.plate, job, price))
        return true, unit.plate
    end
    if paid then Treasury.add(job, price) end -- Kauf nicht gespeichert: Geld zurück
    if not ok then print(('[ms_police] Fahrzeugkauf: %s'):format(err)) end
    return false, unit or 'Der Kauf hat nicht geklappt.'
end

function Fleet.sellPrice(unit)
    return math.floor(unit.price * cfg.sellShare)
end

function Fleet.sell(source, unit)
    if broken or not units[unit.id] then return false, 'Dieses Fahrzeug gibt es nicht mehr.' end
    units[unit.id], dirty[unit.id] = nil, nil
    local ok, count = pcall(MySQL.update.await, 'DELETE FROM `ms_police_vehicles` WHERE `id` = ?', { unit.id })
    if not ok or count == 0 then
        units[unit.id] = unit
        return false, 'Der Verkauf hat nicht geklappt.'
    end
    local amount = Fleet.sellPrice(unit)
    local credited = Treasury.add(unit.job, amount)
    print(('[ms_police] %s hat %s (%s) von %s verkauft: %d $'):format(GetPlayerName(source) or source, unit.label, unit.plate, unit.job, credited and amount or 0))
    return true, credited and amount or 0
end

function Fleet.edit(unit, label, grade)
    label = type(label) == 'string' and Util.trim(label) or ''
    grade = tonumber(grade)
    if label == '' or #label > 60 or not grade or not (grade >= 0 and grade <= 1000) then return false, 'Bezeichnung oder Rang stimmt nicht.' end
    unit.label, unit.grade = label, math.floor(grade)
    MySQL.update.await('UPDATE `ms_police_vehicles` SET `label` = ?, `grade` = ? WHERE `id` = ?', { unit.label, unit.grade, unit.id })
    return true
end

function Fleet.move(unit, garageId)
    if unit.garage == garageId then return end
    unit.garage = garageId
    MySQL.update.await('UPDATE `ms_police_vehicles` SET `garage` = ? WHERE `id` = ?', { garageId, unit.id })
end

-- ---------------------------------------------------------------------------
-- Tuning. Der Client liest es am Fahrzeug aus, hier kommt nur durch, was zum Tuning gehört.
-- Schaden, Schmutz, Tank, Kennzeichen und Modell bleiben draußen.
-- ---------------------------------------------------------------------------
local TUNING = {}
for name in ([[plateIndex paintType1 paintType2 color1 color2 pearlescentColor interiorColor dashboardColor wheelColor wheelWidth wheelSize wheels
    windowTint xenonColor neonEnabled neonColor tyreSmokeColor livery bulletProofTyres driftTyres]]):gmatch('%S+') do TUNING[name] = true end

local function simple(value)
    if type(value) == 'boolean' then return true end
    return type(value) == 'number' and value == value and math.abs(value) < 1e9
end

local function cleanProps(raw)
    local out, count = {}, 0
    for key, value in pairs(raw) do
        if type(key) == 'string' and #key <= 30 and (TUNING[key] or key:find('^mod%u%a+$')) and count < 120 then
            if type(value) == 'table' then
                local list = {}
                for i = 1, 4 do
                    if value[i] == nil or not simple(value[i]) then break end
                    list[i] = value[i]
                end
                if #list > 0 then out[key] = list end
            elseif simple(value) then
                out[key] = value
            end
            count = count + 1
        end
    end
    if type(raw.extras) == 'table' then
        out.extras = {}
        for id, off in pairs(raw.extras) do
            id = tonumber(id)
            if id and id >= 0 and id <= 30 then out.extras[tostring(math.floor(id))] = (off == 1 or off == true) and 1 or 0 end
        end
    end
    return out
end

local function same(a, b)
    if type(a) ~= 'table' or type(b) ~= 'table' then return a == b end
    for key, value in pairs(a) do if not same(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

function Fleet.saveTuning(unit, raw)
    if type(raw) ~= 'table' then return end
    local props = cleanProps(raw)
    if next(props) == nil then return end
    props.extras = props.extras or unit.props.extras -- fehlen, solange das Blaulicht an ist
    if same(props, unit.props) then return end
    unit.props = props
    dirty[unit.id] = true
end

local function flush(await)
    for id in pairs(dirty) do
        dirty[id] = nil
        local unit = units[id]
        if unit then
            local query, values = 'UPDATE `ms_police_vehicles` SET `props` = ? WHERE `id` = ?', { json.encode(unit.props), id }
            if not await then
                MySQL.update(query, values)
            elseif not pcall(MySQL.update.await, query, values) then
                dirty[id] = true
                return
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(5000)
        flush(true)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then flush(false) end
end)
