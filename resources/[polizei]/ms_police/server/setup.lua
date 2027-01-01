-- Jobs, Garagen, Labore, feste Blitzer und Bußgelder. Startwerte kommen aus der config.lua. Sobald im /policecreator etwas gespeichert
-- wurde, gilt der Stand aus der Datenbank. Alle anderen Dateien lesen weiter Config.*, die Tabellen werden hier nur neu gefüllt.
local COMMAND = 'policecreator'
local TYPES = { automobile = true, bike = true, heli = true, boat = true, plane = true, submarine = true, trailer = true }
local loaded, stored, broken = false, false, false

-- ---------------------------------------------------------------------------
-- Prüfen und aufräumen. Dieselben Funktionen für die config.lua, die Datenbank und Eingaben aus dem Creator.
-- ---------------------------------------------------------------------------
local function number(value, min, max)
    value = tonumber(value)
    return value and value == value and value >= min and value <= max and value or nil
end

local function int(value, min, max)
    value = number(value, min, max)
    return value and math.floor(value)
end

local function text(value, max)
    value = type(value) == 'string' and Util.trim(value) or ''
    return value ~= '' and #value <= max and value or nil
end

local function point(value, withHeading)
    local kind = type(value)
    if kind ~= 'vector3' and kind ~= 'vector4' and kind ~= 'table' then return nil end
    local x, y, z = number(value.x, -20000, 20000), number(value.y, -20000, 20000), number(value.z, -5000, 5000)
    if not x or not y or not z then return nil end
    if not withHeading then return vec3(x + 0.0, y + 0.0, z + 0.0) end
    local w = kind ~= 'vector3' and number(value.w, -720, 720) or 0.0
    return vec4(x + 0.0, y + 0.0, z + 0.0, w % 360 + 0.0)
end

-- Jeder Eintrag durch check, ungültige fallen weg
local function list(values, max, check)
    local out = {}
    for _, value in ipairs(type(values) == 'table' and values or {}) do
        local clean = #out < max and check(value)
        if clean then out[#out + 1] = clean end
    end
    return out
end

local function jobMap(values)
    local out = {}
    for name, grade in pairs(type(values) == 'table' and values or {}) do
        local clean = type(name) == 'string' and #name <= 50 and int(grade, 0, 1000)
        if clean then out[name] = clean end
    end
    return out
end

-- extras: { [1] = true, [2] = false } oder aus der Datenbank { { 1, true }, { 2, false } }
local function extrasOf(values)
    local out = {}
    for key, value in pairs(type(values) == 'table' and values or {}) do
        local id, on = key, value
        if type(value) == 'table' then id, on = value[1], value[2] end
        id = int(id, 0, 20)
        if id then out[id] = on == true end
    end
    return next(out) and out or nil
end

local function vehicleOf(value)
    local model = type(value) == 'table' and text(value.model, 60)
    if not model then return nil end
    local colours = type(value.colours) == 'table' and { int(value.colours[1], 0, 255), int(value.colours[2], 0, 255) } or {}
    return {
        model = model, label = text(value.label, 60) or model, grade = int(value.grade, 0, 1000) or 0,
        type = TYPES[value.type] and value.type or 'automobile', category = text(value.category, 40),
        price = int(value.price, 0, 100000000) or 0,
        livery = int(value.livery, 0, 200), extras = extrasOf(value.extras), colours = colours[1] and colours[2] and colours or nil,
    }
end

local function garageOf(value)
    if type(value) ~= 'table' or type(value.ped) ~= 'table' then return nil end
    local id, label, coords = text(value.id, 40), text(value.label, 60), point(value.ped.coords, true)
    if not id or not label or not coords then return nil end
    local blip, jg = type(value.blip) == 'table' and value.blip, type(value.jg) == 'table' and value.jg
    return {
        id = id, label = label, jobs = jobMap(value.jobs),
        ped = { model = text(value.ped.model, 60) or false, coords = coords },
        blip = blip and { sprite = int(blip.sprite, 1, 2000) or 357, colour = int(blip.colour, 0, 100) or 38, scale = number(blip.scale, 0.1, 2.0) or 0.7 } or nil,
        jg = jg and text(jg.id, 60) and { id = text(jg.id, 60), type = (jg.type == 'air' or jg.type == 'sea') and jg.type or 'car' } or nil,
        spawns = list(value.spawns, 60, function(v) return point(v, true) end),
        returns = list(value.returns, 30, point),
        vehicles = list(value.vehicles, 150, vehicleOf),
    }
end

local function labOf(value)
    local coords = type(value) == 'table' and point(value.coords)
    return coords and { coords = coords, radius = number(value.radius, 0.3, 10) or 1.2 }
end

local function camOf(value)
    local coords = type(value) == 'table' and point(value.coords, true)
    local limit = coords and int(value.limit, 5, 500)
    return limit and { name = text(value.name, 60) or 'Blitzer', coords = coords, limit = limit, job = text(value.job, 50) }
end

-- Nach Überschreitung sortiert, jede Grenze nur einmal
local function finesOf(values)
    local out, used, last = {}, {}, 0
    for _, value in ipairs(type(values) == 'table' and values or {}) do
        if type(value) == 'table' and #out < 30 then
            if value[1] then -- so sah die config.lua bis 1.8.2 aus: { bis km/h zu schnell, Bußgeld }
                value, last = { from = last + 1, fine = value[2] }, tonumber(value[1]) or last
            end
            local from, fine = int(value.from, 1, 500), int(value.fine, 0, 100000000)
            if from and fine and not used[from] then
                used[from] = true
                out[#out + 1] = { from = from, fine = fine, licence = value.licence == true }
            end
        end
    end
    table.sort(out, function(a, b) return a.from < b.from end)
    return out
end

-- { jobs, buyers, garages, labs, cams, fines }: check macht aus Rohdaten saubere Daten, where ist die Tabelle in der Config
local PARTS = {
    jobs = { check = jobMap, where = Config.Jobs },
    buyers = { check = jobMap, where = Config.Fleet.buyers },
    garages = { check = function(v) return list(v, 200, garageOf) end, where = Config.Garages },
    labs = { check = function(v) return list(v, 100, labOf) end, where = Config.Lab.locations },
    cams = { check = function(v) return list(v, 100, camOf) end, where = Config.SpeedCamera.fixed },
    fines = { check = finesOf, where = Config.SpeedCamera.fines },
}

-- Vektoren und Tabellen mit Zahlen als Schlüssel übersteht JSON nicht
local function plain(value, key)
    local kind = type(value)
    if kind == 'vector4' or kind == 'vector3' then
        return { x = value.x, y = value.y, z = value.z, w = kind == 'vector4' and value.w or nil }
    elseif kind ~= 'table' then
        return value
    end
    local out = {}
    for k, v in pairs(value) do
        if key == 'extras' then out[#out + 1] = { k, v } else out[k] = plain(v, k) end
    end
    return out
end

local function current()
    local data = {}
    for name, part in pairs(PARTS) do data[name] = part.where end
    return data
end

-- Tabelle austauschen, ohne dass jemand eine alte in der Hand behält
local function fill(name, values)
    local part = PARTS[name]
    local clean = part.check(values)
    for key in pairs(part.where) do part.where[key] = nil end
    for key, value in pairs(clean) do part.where[key] = value end
end

local defaults = plain(current())
for name in pairs(PARTS) do fill(name, defaults[name]) end

-- Vor 1.7.0 gespeicherte Fahrzeuge haben noch keinen Preis: den aus der config.lua nehmen
local function addPrices(garages)
    local prices = {}
    for _, garage in ipairs(defaults.garages) do
        for _, vehicle in ipairs(garage.vehicles) do prices[vehicle.model] = vehicle.price end
    end
    for _, garage in ipairs(type(garages) == 'table' and garages or {}) do
        for _, vehicle in ipairs(type(garage.vehicles) == 'table' and garage.vehicles or {}) do
            if vehicle.price == nil then vehicle.price = prices[vehicle.model] end
        end
    end
end

local function load()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `ms_police_setup` (
            `id` TINYINT UNSIGNED NOT NULL,
            `data` LONGTEXT NOT NULL,
            `changed_by` VARCHAR(80) NOT NULL,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    local row = MySQL.single.await('SELECT `data` FROM `ms_police_setup` WHERE `id` = 1')
    local data = row and json.decode(row.data)
    if type(data) == 'table' then
        addPrices(data.garages)
        for name in pairs(PARTS) do
            if data[name] then fill(name, data[name]) end
        end
        stored = true
        print(('[ms_police] Jobs, Garagen, Labore, feste Blitzer und Bußgelder kommen aus dem /%s, nicht aus der config.lua.'):format(COMMAND))
    end
end

CreateThread(function()
    local ok, err = pcall(load)
    if not ok then
        broken = true -- nichts speichern, sonst überschreibt die config.lua den Stand in der Datenbank
        print(('[ms_police] Die Datenbank hat nicht geantwortet, es gilt die config.lua: %s'):format(err))
    end
    loaded = true
    TriggerEvent('ms_police:setupChanged', 'cams')
end)

local function waitLoaded()
    while not loaded do Wait(50) end
end

-- Feste Blitzer verschickt server/speedcam.lua selbst
lib.callback.register('ms_police:setup', function()
    waitLoaded()
    return { jobs = Config.Jobs, garages = Config.Garages, labs = Config.Lab.locations }
end)

-- ---------------------------------------------------------------------------
-- Creator
-- ---------------------------------------------------------------------------
local function admin(source)
    return IsPlayerAceAllowed(source, ('command.%s'):format(COMMAND))
end

lib.addCommand(COMMAND, {
    help = 'Polizeijobs, Garagen, Labore und Blitzer im Spiel einrichten',
    restricted = 'group.admin',
}, function(source)
    if source > 0 then TriggerClientEvent('ms_police:creator:open', source) end
end)

local function changed(name)
    if name == 'cams' then return TriggerEvent('ms_police:setupChanged', 'cams') end
    if name == 'buyers' or name == 'fines' then return end -- prüft nur der Server
    TriggerClientEvent('ms_police:setup', -1, { [name] = PARTS[name].where })
end

local function save(source, ...)
    local ok, err = pcall(MySQL.query.await,
        'INSERT INTO `ms_police_setup` (`id`, `data`, `changed_by`) VALUES (1, ?, ?) ON DUPLICATE KEY UPDATE `data` = VALUES(`data`), `changed_by` = VALUES(`changed_by`)',
        { json.encode(plain(current())), (GetPlayerName(source) or 'Unbekannt'):sub(1, 80) })
    for _, name in ipairs({ ... }) do changed(name) end
    if ok then stored = true return true end
    print(('[ms_police] /%s konnte nicht speichern: %s'):format(COMMAND, err))
    return false, 'Gilt nur bis zum Neustart, die Datenbank hat nicht gespeichert.'
end

local function garageIndex(id)
    for i, garage in ipairs(Config.Garages) do
        if garage.id == id then return i end
    end
end

-- Alle ESX-Jobs mit Rängen, nach Rang sortiert
local function esxJobs()
    local out = {}
    for name, job in pairs(ESX.GetJobs() or {}) do
        local grades = {}
        for _, grade in pairs(job.grades or {}) do
            grades[#grades + 1] = { grade = tonumber(grade.grade), label = grade.label, salary = grade.salary }
        end
        table.sort(grades, function(a, b) return a.grade < b.grade end)
        out[name] = { label = job.label or name, grades = grades }
    end
    return out
end

local function gradeRow(value)
    local label, salary = text(value.label, 50), int(value.salary, 0, 1000000)
    return label and salary and { label = label, salary = salary }
end

local actions = {}

-- Vorhandenen ESX-Job als Polizei eintragen oder den Mindestrang ändern
function actions.saveJob(source, data)
    local grade = int(data.grade, 0, 1000)
    if not grade or type(data.name) ~= 'string' or not (ESX.GetJobs()[data.name] or Config.Jobs[data.name]) then
        return false, 'Diesen Job gibt es nicht.'
    end
    Config.Jobs[data.name] = grade
    return save(source, 'jobs')
end

-- Der Job selbst bleibt in ESX bestehen, er ist nur keine Polizei mehr
function actions.removeJob(source, data)
    if not Config.Jobs[data.name or ''] then return false, 'Diesen Job gibt es nicht.' end
    Config.Jobs[data.name], Config.Fleet.buyers[data.name] = nil, nil
    for _, garage in ipairs(Config.Garages) do garage.jobs[data.name] = nil end
    return save(source, 'jobs', 'garages')
end

-- Wer für den Job Dienstfahrzeuge kauft und verkauft. Ohne grade nur die Leitung.
function actions.saveBuyer(source, data)
    if not Config.Jobs[data.name or ''] then return false, 'Diesen Job gibt es nicht.' end
    Config.Fleet.buyers[data.name] = int(data.grade, 0, 1000)
    return save(source, 'buyers')
end

function actions.createJob(source, data)
    local name, label = text(data.name, 30), text(data.label, 50)
    if not name or not name:match('^[a-z][a-z0-9_]+$') then return false, 'Der Name darf nur kleine Buchstaben, Zahlen und _ enthalten.' end
    if not label then return false, 'Die Bezeichnung fehlt.' end
    if ESX.GetJobs()[name] then return false, 'Diesen Job gibt es schon.' end
    if not ESX.CreateJob then return false, 'Deine ESX-Version kann keine Jobs anlegen.' end

    local grades = {}
    for i, row in ipairs(list(data.grades, 50, gradeRow)) do
        grades[i] = { grade = i - 1, name = ('grade_%d'):format(i - 1), label = row.label, salary = row.salary }
    end
    if #grades == 0 then return false, 'Mindestens ein Rang fehlt.' end
    ESX.CreateJob(name, label, grades)
    if ESX.RefreshJobs then ESX.RefreshJobs() end
    if not ESX.GetJobs()[name] then return false, 'ESX hat den Job nicht angelegt.' end
    Config.Jobs[name] = 0
    return save(source, 'jobs')
end

-- Rang ändern, ohne grade ein neuer Rang über dem höchsten
function actions.saveGrade(_, data)
    local job, row = type(data.job) == 'string' and esxJobs()[data.job], gradeRow(data)
    if not job or not Config.Jobs[data.job] then return false, 'Diesen Job gibt es nicht.' end
    if not row then return false, 'Bezeichnung oder Gehalt stimmt nicht.' end
    if not ESX.RefreshJobs then return false, 'Deine ESX-Version kann keine Ränge ändern.' end

    local grade = int(data.grade, 0, 1000)
    if grade then
        MySQL.update.await('UPDATE `job_grades` SET `label` = ?, `salary` = ? WHERE `job_name` = ? AND `grade` = ?', { row.label, row.salary, data.job, grade })
    else
        grade = #job.grades > 0 and job.grades[#job.grades].grade + 1 or 0
        MySQL.insert.await('INSERT INTO `job_grades` (`job_name`, `grade`, `name`, `label`, `salary`, `skin_male`, `skin_female`) VALUES (?, ?, ?, ?, ?, ?, ?)',
            { data.job, grade, ('grade_%d'):format(grade), row.label, row.salary, '{}', '{}' })
    end
    ESX.RefreshJobs()
    return true
end

-- Ohne id eine neue Garage. Gibt als Meldung die id zurück.
function actions.saveGarage(source, data)
    local index = garageIndex(data.id)
    if data.id and not index then return false, 'Diese Garage gibt es nicht mehr.' end
    if not data.id then
        repeat data.id = ('garage_%d'):format(math.random(10000, 99999)) until not garageIndex(data.id)
    end
    local garage = garageOf(data)
    if not garage then return false, 'Name oder NPC der Garage fehlt.' end
    Config.Garages[index or #Config.Garages + 1] = garage
    local ok, err = save(source, 'garages')
    return ok, ok and garage.id or err
end

function actions.deleteGarage(source, data)
    local index = garageIndex(data.id)
    if not index then return false, 'Diese Garage gibt es nicht mehr.' end
    table.remove(Config.Garages, index)
    return save(source, 'garages')
end

function actions.saveLabs(source, data)
    fill('labs', data.list)
    return save(source, 'labs')
end

function actions.saveCams(source, data)
    fill('cams', data.list)
    return save(source, 'cams')
end

function actions.saveFines(source, data)
    fill('fines', data.list)
    return save(source, 'fines')
end

function actions.reset(source)
    for name in pairs(PARTS) do fill(name, defaults[name]) end
    MySQL.update.await('DELETE FROM `ms_police_setup` WHERE `id` = 1')
    stored = false
    for name in pairs(PARTS) do changed(name) end
    print(('[ms_police] %s hat den /%s auf die config.lua zurückgesetzt.'):format(GetPlayerName(source) or 'Unbekannt', COMMAND))
    return true
end

function actions.teleport(source, data)
    local at, _, ped = point(data.coords), Police.coords(source)
    if not at or not ped then return false, 'Dieser Ort stimmt nicht.' end
    local vehicle = GetVehiclePedIsIn(ped, false)
    SetEntityCoords(vehicle ~= 0 and vehicle or ped, at.x, at.y, at.z, false, false, false, false)
    return true
end

function actions.data() return true end

-- Antwort: Erfolg, Meldung und der neue Stand für das Menü
lib.callback.register('ms_police:creator', function(source, action, data)
    if not admin(source) or type(action) ~= 'string' or not actions[action] then return false, 'Dafür hast du keine Rechte.' end
    waitLoaded()
    if broken and action ~= 'data' and action ~= 'teleport' then return false, 'Die Datenbank war beim Start nicht erreichbar. Starte ms_police neu.' end
    local ok, message = actions[action](source, type(data) == 'table' and data or {})
    if ok and action ~= 'data' and action ~= 'teleport' then
        print(('[ms_police] %s: /%s %s'):format(GetPlayerName(source) or 'Unbekannt', COMMAND, action))
    end
    return ok, message, {
        jobs = Config.Jobs, garages = Config.Garages, labs = Config.Lab.locations, cams = Config.SpeedCamera.fixed,
        fines = Config.SpeedCamera.fines, buyers = Config.Fleet.buyers, esx = esxJobs(), stored = stored,
    }
end)
