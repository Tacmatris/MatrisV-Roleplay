-- Fuhrpark: gekaufte Fahrzeuge je Job mit festem Kennzeichen und Tuning. Was gerade draußen steht, weiß server/garage.lua.
Fleet = {}

local cfg = Config.Fleet
local units, dirty = {}, {}     -- [id] = Fahrzeug, dirty = Tuning noch nicht gespeichert
local loaded, broken = false, false

-- Ohne Kauf (oder ohne Datenbank) stehen die Fahrzeuge aus der Config für alle bereit
function Fleet.active() return cfg.enabled and DB.available() end

local function unpackProps(text)
    local ok, props = pcall(json.decode, text)
    return ok and type(props) == 'table' and props or {}
end

CreateThread(function()
    if cfg.enabled and not DB.available() then
        print('^3[ms_firejob] oxmysql läuft nicht: kein Fahrzeugkauf, alle Fahrzeuge der Liste stehen bereit.^0')
    end
    if Fleet.active() then
        local made = DB.run('query', [[
            CREATE TABLE IF NOT EXISTS `ms_firejob_vehicles` (
                `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
                `plate` VARCHAR(8) NOT NULL,
                `job` VARCHAR(50) NOT NULL,
                `station` VARCHAR(40) NOT NULL,
                `model` VARCHAR(60) NOT NULL,
                `label` VARCHAR(60) NOT NULL,
                `grade` INT NOT NULL DEFAULT 0,
                `type` VARCHAR(20) NOT NULL DEFAULT 'automobile',
                `price` INT NOT NULL DEFAULT 0,
                `props` LONGTEXT NOT NULL,
                `bought_by` VARCHAR(80) NOT NULL,
                `bought_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `plate` (`plate`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
        ]])
        local rows = made and DB.run('query', 'SELECT * FROM `ms_firejob_vehicles`')
        broken = not rows
        for _, r in ipairs(rows or {}) do
            units[r.id] = { id = r.id, plate = r.plate, job = r.job, station = r.station, model = r.model, label = r.label, grade = r.grade, type = r.type, price = r.price, props = unpackProps(r.props) }
        end
    end
    loaded = true
end)

local function wait() while not loaded do Wait(50) end end
Fleet.wait = wait

function Fleet.byPlate(plate)
    for _, unit in pairs(units) do if unit.plate == plate then return unit end end
end

-- Steht das Fahrzeug an dieser Wache? Wurde seine Wache gelöscht, taucht es an jeder auf.
function Fleet.isIn(unit, station)
    return unit.station == station.id or Stations.get(unit.station) == nil
end

function Fleet.unit(id, job, station)
    wait()
    local unit = units[math.tointeger(tonumber(id) or 0)]
    if unit and unit.job == job and Fleet.isIn(unit, station) then return unit end
end

function Fleet.list(job, station)
    wait()
    local out = {}
    for _, unit in pairs(units) do if unit.job == job and Fleet.isIn(unit, station) then out[#out + 1] = unit end end
    table.sort(out, function(a, b)
        if a.label ~= b.label then return a.label < b.label end
        return a.plate < b.plate
    end)
    return out
end

function Fleet.newPlate(taken)
    local prefix = Config.Garage.platePrefix:sub(1, 5):upper()
    for _ = 1, 50 do
        local plate = prefix
        for _ = 1, 8 - #prefix do plate = plate .. math.random(0, 9) end
        if not Fleet.byPlate(plate) and not (taken and taken[plate]) then return plate end
    end
end

-- Lackierung und Extras aus der Config als Startwert, im Format von ox_lib
local function startProps(entry)
    local props = { livery = entry.livery }
    if entry.extras then
        props.extras = {}
        for id, on in pairs(entry.extras) do props.extras[tostring(id)] = on and 0 or 1 end
    end
    return props
end

-- Fahrzeug in der Datenbank anlegen. Gibt es zurück, nil wenn es nicht geklappt hat.
local function create(job, station, entry, price, by)
    local plate = Fleet.newPlate()
    if not plate then return nil end
    local new = {
        plate = plate, job = job, station = station.id, model = entry.model, label = entry.label, grade = entry.grade or 0, type = entry.type or 'automobile',
        price = price, props = startProps(entry),
    }
    new.id = DB.run('insert', 'INSERT INTO `ms_firejob_vehicles` (`plate`, `job`, `station`, `model`, `label`, `grade`, `type`, `price`, `props`, `bought_by`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { new.plate, new.job, new.station, new.model, new.label, new.grade, new.type, new.price, json.encode(new.props), Util.text(by, 80) or 'Unbekannt' })
    if not new.id then return nil end
    units[new.id] = new
    return new
end

local buying = {}      -- [job] = true: immer nur ein Kauf gleichzeitig

-- id, model und price stehen so im Angebot, das die Person gesehen hat
function Fleet.buy(source, player, station, id, model, price)
    wait()
    if broken then return false, 'Die Datenbank war beim Start nicht erreichbar.' end
    local entry, job = Stations.vehicle(id), player.job.name
    if not entry or entry.model ~= model or entry.price ~= price then return false, 'Das Angebot hat sich geändert, öffne die Garage noch einmal.' end
    if buying[job] then return false, 'Einen Moment bitte.' end
    buying[job] = true
    local paid, reason, unit
    local ok, err = pcall(function()
        paid, reason = Treasury.take(job, price)
        if paid then unit = create(job, station, entry, price, player.name) end
    end)
    buying[job] = nil
    if not ok then print(('^1[ms_firejob] Fahrzeugkauf: %s^0'):format(err)) end
    if unit then
        print(('[ms_firejob] %s hat %s (%s) für %s gekauft: %d $'):format(GetPlayerName(source), unit.label, unit.plate, job, price))
        return true, ('%s gekauft, Kennzeichen %s.'):format(unit.label, unit.plate)
    end
    if paid then Treasury.add(job, price) end      -- nicht gespeichert: Geld zurück
    return false, not paid and reason or 'Der Kauf hat nicht geklappt.'
end

function Fleet.sellPrice(unit) return math.floor(unit.price * cfg.sellShare) end

local function drop(unit)
    if broken or units[unit.id] ~= unit then return false end
    units[unit.id], dirty[unit.id] = nil, nil      -- sofort weg, damit niemand zweimal verkauft
    if (DB.run('update', 'DELETE FROM `ms_firejob_vehicles` WHERE `id` = ?', { unit.id }) or 0) > 0 then return true end
    units[unit.id] = unit
    return false
end

function Fleet.sell(source, unit)
    if not drop(unit) then return false, 'Der Verkauf hat nicht geklappt.' end
    local amount = Fleet.sellPrice(unit)
    local credited = Treasury.add(unit.job, amount)
    print(('[ms_firejob] %s hat %s (%s) von %s verkauft: %d $'):format(GetPlayerName(source), unit.label, unit.plate, unit.job, credited and amount or 0))
    return true, ('%s verkauft.'):format(unit.label)
end

-- ---------------------------------------------------------------------------
-- Für den /stationcreator
-- ---------------------------------------------------------------------------
function Fleet.overview()
    wait()
    local out = {}
    for _, unit in pairs(units) do
        out[#out + 1] = { id = unit.id, plate = unit.plate, job = unit.job, station = unit.station, model = unit.model, label = unit.label, grade = unit.grade, out = Garage.outside(unit.plate) ~= nil }
    end
    table.sort(out, function(a, b)
        if a.label ~= b.label then return a.label < b.label end
        return a.plate < b.plate
    end)
    return out
end

-- Kaufpreis 0, damit niemand ein geschenktes Fahrzeug zu Geld macht
function Fleet.grant(job, station, entry, by)
    wait()
    if broken then return false, 'Die Datenbank war beim Start nicht erreichbar.' end
    local unit = create(job, station, entry, 0, by)
    if not unit then return false, 'Das Fahrzeug ließ sich nicht speichern.' end
    return true, unit.plate
end

function Fleet.remove(id)
    wait()
    local unit = units[math.tointeger(tonumber(id) or 0)]
    if not unit then return false, 'Dieses Fahrzeug gibt es nicht mehr.' end
    if Garage.outside(unit.plate) then return false, 'Das Fahrzeug ist gerade unterwegs.' end
    if not drop(unit) then return false, 'Das hat nicht geklappt.' end
    return true, unit.plate
end

function Fleet.edit(unit, label, grade)
    label, grade = Util.text(label, 60), Util.number(grade, 0, 1000)
    if not label or not grade then return false, 'Bezeichnung oder Rang stimmt nicht.' end
    unit.label, unit.grade = label, math.floor(grade)
    DB.run('update', 'UPDATE `ms_firejob_vehicles` SET `label` = ?, `grade` = ? WHERE `id` = ?', { unit.label, unit.grade, unit.id })
    return true, 'Gespeichert.'
end

function Fleet.move(unit, stationId)
    if unit.station == stationId then return end
    unit.station = stationId
    DB.run('update', 'UPDATE `ms_firejob_vehicles` SET `station` = ? WHERE `id` = ?', { stationId, unit.id })
end

-- ---------------------------------------------------------------------------
-- Tuning. Der Client liest es am Fahrzeug aus, hier kommt nur durch, was zum Tuning gehört.
-- Schaden, Schmutz, Tank, Kennzeichen und Modell bleiben draußen.
-- ---------------------------------------------------------------------------
local TUNING = {}
for name in ([[plateIndex paintType1 paintType2 color1 color2 pearlescentColor interiorColor dashboardColor wheelColor wheelWidth wheelSize wheels
    windowTint xenonColor neonEnabled neonColor tyreSmokeColor livery bulletProofTyres driftTyres]]):gmatch('%S+') do TUNING[name] = true end

local function simple(value)
    return type(value) == 'boolean' or type(value) == 'number' and value == value and math.abs(value) < 1e9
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
    props.extras = props.extras or unit.props.extras      -- fehlen, solange das Blaulicht an ist
    if same(props, unit.props) then return end
    unit.props, dirty[unit.id] = props, true
end

local SAVE = 'UPDATE `ms_firejob_vehicles` SET `props` = ? WHERE `id` = ?'
CreateThread(function()
    while true do
        Wait(5000)
        for id in pairs(dirty) do
            dirty[id] = nil
            if units[id] and not DB.run('update', SAVE, { json.encode(units[id].props), id }) then dirty[id] = true break end
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE or not DB.available() then return end
    for id in pairs(dirty) do if units[id] then exports.oxmysql:update(SAVE, { json.encode(units[id].props), id }) end end
end)
