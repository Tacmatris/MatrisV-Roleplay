-- /policecreator: Jobs, Garagen, Labore und feste Blitzer im Spiel einrichten. Nur für Admins, geprüft wird jede Änderung in
-- server/setup.lua. Jede Änderung gilt sofort für alle.
local TITLE = 'Police Creator'
local state            -- Stand vom Server: jobs, garages, labs, cams, esx, stored
local placing = false
local ghost

local views = {}       -- [Name] = function(arg) gibt Titel, Einträge, Name und Argument der Seite darüber zurück
local VEHICLE_TYPES = {
    { value = 'automobile', label = 'Auto' }, { value = 'bike', label = 'Motorrad' }, { value = 'heli', label = 'Hubschrauber' },
    { value = 'boat', label = 'Boot' }, { value = 'plane', label = 'Flugzeug' }, { value = 'submarine', label = 'U-Boot' },
    { value = 'trailer', label = 'Anhänger' },
}
local CLASS_TYPES = { [8] = 'bike', [14] = 'boat', [15] = 'heli', [16] = 'plane' }

local function register(name, arg)
    local title, options, parent, parentArg = views[name](arg)
    if not title then return register('main') end
    local id = 'ms_police_creator_' .. name
    lib.registerContext({
        id = id, title = title, options = options,
        menu = parent and 'ms_police_creator_' .. parent or nil,
        onBack = parent and function() register(parent, parentArg) end or nil, -- frisch aufbauen, sonst steht dort der alte Stand
    })
    return id
end

local function open(name, arg)
    lib.showContext(register(name, arg))
end

-- Änderung an den Server schicken. Gibt Erfolg und Meldung zurück, state ist danach aktuell.
local function send(action, data, success)
    local ok, message, new = lib.callback.await('ms_police:creator', false, action, data)
    state = new or state
    if not ok then
        Police.notify('error', message or 'Das hat nicht geklappt.', TITLE)
    elseif success then
        Police.notify('success', success, TITLE)
    end
    return ok, message
end

local function confirm(header, content, label)
    return lib.alertDialog({
        header = header, content = content, centered = true, cancel = true,
        labels = { confirm = label, cancel = 'Abbrechen' },
    }) == 'confirm'
end

local function garageBy(id)
    for _, garage in ipairs(state.garages) do
        if garage.id == id then return garage end
    end
end

local function sorted(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

local function jobLabel(name)
    return state.esx[name] and state.esx[name].label or name
end

local function gradeOptions(name)
    local out = {}
    for _, grade in ipairs(state.esx[name] and state.esx[name].grades or {}) do
        out[#out + 1] = { value = tostring(grade.grade), label = ('%d: %s'):format(grade.grade, grade.label) }
    end
    if #out == 0 then out[1] = { value = '0', label = '0' } end
    return out
end

local function trimmed(value)
    value = Util.trim(value)
    return value ~= '' and value or nil
end

-- ---------------------------------------------------------------------------
-- In der Welt platzieren
-- ---------------------------------------------------------------------------
local BLOCKED = { 14, 15, 16, 17, 24, 25, 37, 38, 47, 140, 141, 142, 174, 175, 177, 200, 257 }

local function removeGhost()
    if ghost then DeleteEntity(ghost) end
    ghost = nil
end

local function aim()
    local from, rot = GetGameplayCamCoord(), GetGameplayCamRot(2)
    local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
    local to = from + vec3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch)) * 40.0
    -- 1 = Welt, 16 = Objekte
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 17, cache.ped, 4)
    local _, hit, coords = GetShapeTestResult(handle)
    return (hit == true or hit == 1) and coords or nil
end

-- kind: 'ped', 'vehicle' und 'object' zeigen eine Vorschau, 'spot' ist ein Punkt am Boden, 'point' genau die Stelle im Visier.
-- Gespeichert wird wie bei /polpos die Höhe eines stehenden Spielers, nur bei 'point' die Stelle selbst.
local function place(label, kind, modelName, heading, others, turn)
    if placing then return nil end
    placing = true

    local lift = 0.0
    local model = modelName and Police.model(modelName)
    if model then
        local c = GetEntityCoords(cache.ped)
        if kind == 'ped' then
            ghost, lift = CreatePed(4, model, c.x, c.y, c.z - 20.0, 0.0, false, false), 1.0
        elseif kind == 'vehicle' then
            ghost, lift = CreateVehicle(model, c.x, c.y, c.z - 20.0, 0.0, false, false), -GetModelDimensions(model).z
        else
            ghost, lift = CreateObjectNoOffset(model, c.x, c.y, c.z - 20.0, false, false, false), -GetModelDimensions(model).z
        end
        SetModelAsNoLongerNeeded(model)
        FreezeEntityPosition(ghost, true)
        SetEntityCollision(ghost, false, false)
        SetEntityAlpha(ghost, 190, false)
        if kind == 'ped' then SetBlockingOfNonTemporaryEvents(ghost, true) end
    end

    local turns = kind ~= 'spot' and kind ~= 'point'
    heading = heading or GetEntityHeading(cache.ped)
    Police.hint(('%s  \n[E] Setzen%s  \n[G] Meine Position nehmen  \n[Rücktaste] Fertig'):format(label,
        turns and '  \n[Mausrad] oder [Pfeiltasten] Drehen' or ''))

    local result
    while not result do
        Wait(0)
        for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
        if IsEntityDead(cache.ped) or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then break end

        if IsDisabledControlJustPressed(0, 15) then heading = heading + 10.0 end
        if IsDisabledControlJustPressed(0, 14) then heading = heading - 10.0 end
        if IsDisabledControlPressed(0, 174) then heading = heading + 1.0 end
        if IsDisabledControlPressed(0, 175) then heading = heading - 1.0 end
        heading = heading % 360.0

        for _, other in ipairs(others or {}) do
            DrawMarker(1, other.x, other.y, other.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.5, 1.5, 0.6, 240, 160, 40, 120, false, false, 2, false, nil, nil, false)
        end

        local at = aim()
        if at then
            if ghost then
                SetEntityCoordsNoOffset(ghost, at.x, at.y, at.z + lift, false, false, false)
                SetEntityHeading(ghost, heading + (turn or 0.0))
            end
            if kind == 'point' then
                DrawMarker(28, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.15, 0.15, 0.15, 40, 110, 220, 160, false, false, 2, false, nil, nil, false)
            else
                DrawMarker(1, at.x, at.y, at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.5, 1.5, 0.4, 40, 110, 220, 140, false, false, 2, false, nil, nil, false)
            end
            if turns then
                -- Strich in Blickrichtung
                local rad = math.rad(heading)
                DrawLine(at.x, at.y, at.z + 0.3, at.x - math.sin(rad) * 4.0, at.y + math.cos(rad) * 4.0, at.z + 0.3, 40, 110, 220, 255)
            end
            if IsDisabledControlJustPressed(0, 38) then
                result = vec4(at.x, at.y, at.z + (kind == 'point' and 0.0 or 1.0), heading)
            end
        end
        if IsDisabledControlJustPressed(0, 47) then
            local entity = cache.vehicle or cache.ped
            local c = GetEntityCoords(entity)
            result = vec4(c.x, c.y, c.z, GetEntityHeading(entity))
        end
    end

    removeGhost()
    Police.hint(nil)
    placing = false
    return result
end

local function teleport(coords)
    send('teleport', { coords = coords })
end

-- ---------------------------------------------------------------------------
-- Übersicht
-- ---------------------------------------------------------------------------
function views.main()
    return TITLE, {
        { title = 'Jobs', description = ('%d Polizeijobs'):format(#sorted(state.jobs)), icon = 'user-shield', arrow = true, onSelect = function() open('jobs') end },
        { title = 'Garagen', description = ('%d Garagen'):format(#state.garages), icon = 'warehouse', arrow = true, onSelect = function() open('garages') end },
        { title = 'Labore', description = ('%d Auswertungsplätze'):format(#state.labs), icon = 'microscope', arrow = true, onSelect = function() open('labs') end },
        { title = 'Feste Blitzer', description = ('%d Blitzer'):format(#state.cams), icon = 'camera', arrow = true, onSelect = function() open('cams') end },
        {
            title = 'Auf config.lua zurücksetzen',
            description = state.stored and 'Verwirft alles, was hier gespeichert wurde' or 'Es gilt gerade die config.lua',
            icon = 'rotate-left', disabled = not state.stored,
            onSelect = function()
                if confirm('Zurücksetzen', 'Garagen, Labore, Blitzer und die Liste der Polizeijobs kommen dann wieder aus der config.lua. In ESX angelegte Jobs und Ränge bleiben.', 'Zurücksetzen') then
                    send('reset', nil, 'Es gilt wieder die config.lua.')
                end
                open('main')
            end,
        },
    }
end

-- ---------------------------------------------------------------------------
-- Jobs
-- ---------------------------------------------------------------------------
local function newJob(name)
    local input = lib.inputDialog('Neuer Job', {
        { type = 'input', label = 'Name', description = 'Kleine Buchstaben, Zahlen und _, zum Beispiel lspd', default = name, required = true, max = 30 },
        { type = 'input', label = 'Bezeichnung', description = 'So heißt der Job im Spiel', required = true, max = 50 },
        { type = 'textarea', label = 'Ränge', description = 'Einer pro Zeile, der niedrigste zuerst: Bezeichnung = Gehalt', autosize = true, required = true,
            default = 'Anwärter = 400\nOfficer = 600\nSergeant = 800\nLieutenant = 1000\nChief = 1200' },
    })
    if not input then return open('jobs') end

    local grades = {}
    for line in tostring(input[3]):gmatch('[^\r\n]+') do
        local label, salary = line:match('^%s*(.-)%s*=%s*(%d+)%s*$')
        if label and label ~= '' then
            grades[#grades + 1] = { label = label, salary = tonumber(salary) }
        elseif trimmed(line) then
            Police.notify('error', ('Diese Zeile stimmt nicht: %s'):format(line), TITLE)
            return open('jobs')
        end
    end
    local key = Util.trim(input[1])
    if send('createJob', { name = key, label = input[2], grades = grades }, 'Job angelegt. Als Nächstes braucht er eine Garage.') then return open('job', key) end
    open('jobs')
end

function views.jobs()
    local options = {
        {
            title = 'Vorhandenen Job hinzufügen', description = 'Ein Job aus ESX zählt dann als Polizei', icon = 'plus',
            onSelect = function()
                local free = {}
                for _, name in ipairs(sorted(state.esx)) do
                    if not state.jobs[name] then free[#free + 1] = { value = name, label = ('%s (%s)'):format(state.esx[name].label, name) } end
                end
                local input = lib.inputDialog('Job hinzufügen', { { type = 'select', label = 'Job', options = free, searchable = true, required = true } })
                if input and send('saveJob', { name = input[1], grade = 0 }, ('%s ist jetzt Polizei.'):format(jobLabel(input[1]))) then return open('job', input[1]) end
                open('jobs')
            end,
        },
        { title = 'Neuen Job anlegen', description = 'Mit Rängen und Gehältern', icon = 'square-plus', onSelect = function() newJob() end },
    }
    for _, name in ipairs(sorted(state.jobs)) do
        options[#options + 1] = {
            title = jobLabel(name), icon = 'user-shield', arrow = true,
            description = state.esx[name] and ('%s, %d Ränge'):format(name, #state.esx[name].grades) or 'Diesen Job gibt es in ESX noch nicht',
            onSelect = function() open('job', name) end,
        }
    end
    return 'Jobs', options, 'main'
end

local function editGrade(name, grade)
    local input = lib.inputDialog(grade and ('Rang %d'):format(grade.grade) or 'Neuer Rang', {
        { type = 'input', label = 'Bezeichnung', default = grade and grade.label, required = true, max = 50 },
        { type = 'number', label = 'Gehalt', default = grade and grade.salary or 500, min = 0, required = true },
    })
    if input then
        send('saveGrade', { job = name, grade = grade and grade.grade, label = input[1], salary = input[2] }, 'Rang gespeichert.')
    end
    open('job', name)
end

function views.job(name)
    if not state.jobs[name] then return nil end
    local job = state.esx[name]
    local options = {}
    if job then
        options[1] = {
            title = 'Polizei ab Rang', description = ('Ab Rang %d'):format(state.jobs[name]), icon = 'ranking-star',
            onSelect = function()
                local input = lib.inputDialog(job.label, { { type = 'select', label = 'Niedrigster Rang', options = gradeOptions(name), default = tostring(state.jobs[name]), required = true } })
                if input then send('saveJob', { name = name, grade = tonumber(input[1]) }, 'Gespeichert.') end
                open('job', name)
            end,
        }
        for _, grade in ipairs(job.grades) do
            options[#options + 1] = {
                title = ('%d: %s'):format(grade.grade, grade.label), description = ('Gehalt %s $'):format(grade.salary), icon = 'pen',
                onSelect = function() editGrade(name, grade) end,
            }
        end
        options[#options + 1] = { title = 'Rang hinzufügen', icon = 'plus', onSelect = function() editGrade(name) end }
    else
        options[1] = { title = 'In ESX anlegen', description = 'Mit Rängen und Gehältern', icon = 'square-plus', onSelect = function() newJob(name) end }
    end
    options[#options + 1] = {
        title = 'Nicht mehr Polizei', description = 'Der Job bleibt in ESX, verliert aber alle Polizeifunktionen', icon = 'trash', iconColor = '#e03131',
        onSelect = function()
            if confirm(jobLabel(name), 'Der Job verliert den Zugriff auf alle Garagen und Polizei-Items.', 'Entfernen') then
                send('removeJob', { name = name }, 'Entfernt.')
                return open('jobs')
            end
            open('job', name)
        end,
    }
    return jobLabel(name), options, 'jobs'
end

-- ---------------------------------------------------------------------------
-- Garagen
-- ---------------------------------------------------------------------------
local function pedOk(model)
    if not model or IsModelInCdimage(joaat(model)) and IsModelAPed(joaat(model)) then return true end
    Police.notify('error', ('Das NPC-Modell %s gibt es nicht.'):format(model), TITLE)
end

-- Vorschau: das erste Fahrzeug der Garage, das es auf dem Server gibt
local function previewVehicle(garage)
    for _, vehicle in ipairs(garage.vehicles) do
        if IsModelInCdimage(joaat(vehicle.model)) then return vehicle.model end
    end
    return 'police'
end

-- Mehrere Punkte hintereinander setzen, bis man abbricht. field: 'spawns' oder 'returns'
local function placeMany(id, field)
    local count = 0
    while true do
        local garage = garageBy(id)
        if not garage then break end
        local isSpawn = field == 'spawns'
        local at = place(('%s %d'):format(isSpawn and 'Stellplatz' or 'Einparkpunkt', #garage[field] + 1), isSpawn and 'vehicle' or 'spot',
            isSpawn and previewVehicle(garage) or nil, nil, garage[field])
        garage = at and garageBy(id)
        if not garage then break end
        table.insert(garage[field], at)
        if not send('saveGarage', garage) then break end
        count = count + 1
    end
    if count > 0 then Police.notify('success', ('%d gespeichert.'):format(count), TITLE) end
end

local function saveGarage(garage, success)
    return send('saveGarage', garage, success or 'Gespeichert.')
end

local function newGarage()
    local jobs, from = {}, { { value = 'none', label = 'Keine, ich füge sie selbst hinzu' } }
    for _, name in ipairs(sorted(state.jobs)) do jobs[#jobs + 1] = { value = name, label = jobLabel(name) } end
    for _, garage in ipairs(state.garages) do from[#from + 1] = { value = garage.id, label = garage.label } end

    local input = lib.inputDialog('Neue Garage', {
        { type = 'input', label = 'Name', placeholder = 'Fuhrpark Sheriff', required = true, max = 60 },
        { type = 'multi-select', label = 'Jobs', options = jobs, required = true },
        { type = 'input', label = 'NPC-Modell', description = 'Leer lassen: nur ein Zielpunkt ohne NPC', default = 's_m_y_cop_01' },
        { type = 'select', label = 'Fahrzeuge übernehmen aus', options = from, default = 'none' },
        { type = 'checkbox', label = 'Auf der Karte anzeigen', checked = true },
    })
    local model = input and trimmed(input[3])
    if not input or not pedOk(model) then return open('garages') end

    local at = place('NPC der Garage', model and 'ped' or 'spot', model)
    if not at then return open('garages') end

    local garage = {
        label = input[1], jobs = {}, ped = { model = model or false, coords = at }, spawns = {}, returns = {}, vehicles = {},
        blip = input[5] and { sprite = 357, colour = 38, scale = 0.7 } or nil,
    }
    for _, name in ipairs(input[2] or {}) do garage.jobs[name] = state.jobs[name] or 0 end
    local source = input[4] and garageBy(input[4])
    if source then garage.vehicles = source.vehicles end

    local ok, id = saveGarage(garage, 'Garage angelegt. Jetzt die Stellplätze setzen, danach die Einparkpunkte.')
    if not ok then return open('garages') end
    placeMany(id, 'spawns')
    placeMany(id, 'returns')
    open('garage', id)
end

function views.garages()
    local options = { { title = 'Neue Garage', description = 'NPC, Stellplätze und Einparkpunkte direkt platzieren', icon = 'plus', onSelect = newGarage } }
    for _, garage in ipairs(state.garages) do
        local names = {}
        for _, name in ipairs(sorted(garage.jobs)) do names[#names + 1] = jobLabel(name) end
        options[#options + 1] = {
            title = garage.label, description = #names > 0 and table.concat(names, ', ') or 'Kein Job hat Zugriff', icon = 'warehouse', arrow = true,
            onSelect = function() open('garage', garage.id) end,
        }
    end
    return 'Garagen', options, 'main'
end

local function editGarageJobs(garage)
    local names, rows = sorted(state.jobs), {}
    for i, name in ipairs(names) do
        local options = gradeOptions(name)
        table.insert(options, 1, { value = 'none', label = 'Kein Zugriff' })
        rows[i] = { type = 'select', label = jobLabel(name), options = options, default = garage.jobs[name] and tostring(garage.jobs[name]) or 'none' }
    end
    local input = #rows > 0 and lib.inputDialog('Zugriff ab Rang', rows)
    if input then
        for i, name in ipairs(names) do garage.jobs[name] = tonumber(input[i]) end
        saveGarage(garage)
    end
    open('garage', garage.id)
end

function views.garage(id)
    local garage = garageBy(id)
    if not garage then return nil end
    local function back() open('garage', id) end

    return garage.label, {
        {
            title = 'Name und Karte', icon = 'pen',
            onSelect = function()
                local blip = garage.blip
                local input = lib.inputDialog(garage.label, {
                    { type = 'input', label = 'Name', default = garage.label, required = true, max = 60 },
                    { type = 'checkbox', label = 'Auf der Karte anzeigen', checked = blip ~= nil },
                    { type = 'number', label = 'Symbol', default = blip and blip.sprite or 357, min = 1 },
                    { type = 'number', label = 'Farbe', default = blip and blip.colour or 38, min = 0 },
                    { type = 'number', label = 'Größe', default = blip and blip.scale or 0.7, min = 0.1, max = 2.0, step = 0.1, precision = 1 },
                })
                if input then
                    garage.label = input[1]
                    garage.blip = input[2] and { sprite = input[3], colour = input[4], scale = input[5] } or nil
                    saveGarage(garage)
                end
                back()
            end,
        },
        { title = 'Jobs und Ränge', icon = 'user-shield', onSelect = function() editGarageJobs(garage) end },
        {
            title = 'NPC versetzen', icon = 'location-dot',
            onSelect = function()
                local at = place('NPC der Garage', garage.ped.model and 'ped' or 'spot', garage.ped.model or nil, garage.ped.coords.w)
                if at then
                    garage.ped.coords = at
                    saveGarage(garage)
                end
                back()
            end,
        },
        {
            title = 'NPC-Modell', description = garage.ped.model or 'Nur Zielpunkt', icon = 'person',
            onSelect = function()
                local input = lib.inputDialog('NPC-Modell', { { type = 'input', label = 'Modell', description = 'Leer lassen: nur ein Zielpunkt ohne NPC', default = garage.ped.model or nil } })
                local model = input and trimmed(input[1])
                if input and pedOk(model) then
                    garage.ped.model = model or false
                    saveGarage(garage)
                end
                back()
            end,
        },
        { title = 'Stellplätze', description = ('%d gesetzt'):format(#garage.spawns), icon = 'square-parking', arrow = true, onSelect = function() open('points', { id = id, field = 'spawns' }) end },
        { title = 'Einparkpunkte', description = ('%d gesetzt'):format(#garage.returns), icon = 'right-to-bracket', arrow = true, onSelect = function() open('points', { id = id, field = 'returns' }) end },
        { title = 'Fahrzeuge', description = ('%d Fahrzeuge'):format(#garage.vehicles), icon = 'car', arrow = true, onSelect = function() open('vehicles', id) end },
        {
            title = 'jg-advancedgarages', description = garage.jg and ('Öffnet %s'):format(garage.jg.id) or 'Nicht verbunden', icon = 'link',
            onSelect = function()
                local input = lib.inputDialog('jg-advancedgarages', {
                    { type = 'input', label = 'Name der Garage bei jg', description = 'Leer lassen: Fahrzeuge aus dieser Garage verwenden', default = garage.jg and garage.jg.id },
                    { type = 'select', label = 'Art', default = garage.jg and garage.jg.type or 'car',
                        options = { { value = 'car', label = 'Autos' }, { value = 'air', label = 'Luft' }, { value = 'sea', label = 'Wasser' } } },
                })
                if input then
                    local name = trimmed(input[1])
                    garage.jg = name and { id = name, type = input[2] } or nil
                    saveGarage(garage)
                end
                back()
            end,
        },
        { title = 'Hinteleportieren', icon = 'person-walking-arrow-right', onSelect = function() teleport(garage.ped.coords) end },
        {
            title = 'Garage löschen', icon = 'trash', iconColor = '#e03131',
            onSelect = function()
                if confirm(garage.label, 'Die Garage mit allen Stellplätzen und Fahrzeugen wird gelöscht.', 'Löschen') then
                    send('deleteGarage', { id = id }, 'Garage gelöscht.')
                    return open('garages')
                end
                back()
            end,
        },
    }, 'garages'
end

-- Stellplätze oder Einparkpunkte einer Garage
function views.points(arg)
    local garage = garageBy(arg.id)
    if not garage then return nil end
    local isSpawn = arg.field == 'spawns'
    local options = {
        {
            title = isSpawn and 'Stellplätze setzen' or 'Einparkpunkte setzen', description = 'Beliebig viele hintereinander', icon = 'plus',
            onSelect = function()
                placeMany(arg.id, arg.field)
                open('points', arg)
            end,
        },
    }
    for i, at in ipairs(garage[arg.field]) do
        options[#options + 1] = {
            title = ('%s %d'):format(isSpawn and 'Stellplatz' or 'Einparkpunkt', i), icon = 'location-dot', arrow = true,
            description = ('%.1f m entfernt'):format(#(GetEntityCoords(cache.ped) - vec3(at.x, at.y, at.z))),
            onSelect = function() open('point', { id = arg.id, field = arg.field, index = i }) end,
        }
    end
    return isSpawn and 'Stellplätze' or 'Einparkpunkte', options, 'garage', arg.id
end

function views.point(arg)
    local garage = garageBy(arg.id)
    local at = garage and garage[arg.field][arg.index]
    if not at then return nil end
    local isSpawn, list = arg.field == 'spawns', { id = arg.id, field = arg.field }
    return ('%s %d'):format(isSpawn and 'Stellplatz' or 'Einparkpunkt', arg.index), {
        {
            title = 'Versetzen', icon = 'up-down-left-right',
            onSelect = function()
                local new = place('Neue Position', isSpawn and 'vehicle' or 'spot', isSpawn and previewVehicle(garage) or nil, isSpawn and at.w or nil)
                if new then
                    garage[arg.field][arg.index] = new
                    saveGarage(garage)
                end
                open('points', list)
            end,
        },
        { title = 'Hinteleportieren', icon = 'person-walking-arrow-right', onSelect = function() teleport(at) end },
        {
            title = 'Löschen', icon = 'trash', iconColor = '#e03131',
            onSelect = function()
                table.remove(garage[arg.field], arg.index)
                saveGarage(garage, 'Gelöscht.')
                open('points', list)
            end,
        },
    }, 'points', list
end

-- ---------------------------------------------------------------------------
-- Fahrzeuge
-- ---------------------------------------------------------------------------
-- Lackierung, Farben und Extras vom Fahrzeug, in dem man sitzt
local function readLook(vehicle, into)
    local livery = GetVehicleLivery(vehicle)
    into.livery = livery >= 0 and livery or nil
    into.colours = { GetVehicleColours(vehicle) }
    into.extras = nil
    for id = 0, 20 do
        if DoesExtraExist(vehicle, id) then
            into.extras = into.extras or {}
            into.extras[id] = IsVehicleExtraTurnedOn(vehicle, id) == true or IsVehicleExtraTurnedOn(vehicle, id) == 1
        end
    end
end

local function editVehicle(garage, index, preset)
    local vehicle = index and garage.vehicles[index] or preset or {}
    local input = lib.inputDialog(index and vehicle.label or 'Neues Fahrzeug', {
        { type = 'input', label = 'Modell', description = 'Spawnname', default = vehicle.model, required = true, max = 60 },
        { type = 'input', label = 'Bezeichnung', default = vehicle.label, max = 60 },
        { type = 'number', label = 'Ab Rang', default = vehicle.grade or 0, min = 0, required = true },
        { type = 'select', label = 'Art', options = VEHICLE_TYPES, default = vehicle.type or 'automobile', required = true },
        { type = 'input', label = 'Kategorie', description = 'Eigene Seite im Menü, leer lassen für die erste Seite', default = vehicle.category, max = 40 },
        { type = 'number', label = 'Lackierung (Livery)', description = 'Leer lassen für die Standardlackierung', default = vehicle.livery, min = 0 },
    })
    if input then
        local model = Util.trim(input[1]):lower()
        if not IsModelInCdimage(joaat(model)) or not IsModelAVehicle(joaat(model)) then
            Police.notify('error', ('Das Fahrzeug %s gibt es auf dem Server nicht.'):format(model), TITLE)
        else
            vehicle.model, vehicle.label, vehicle.grade = model, trimmed(input[2]) or model, input[3]
            vehicle.type, vehicle.category, vehicle.livery = input[4], trimmed(input[5]), tonumber(input[6])
            if not index then table.insert(garage.vehicles, vehicle) end
            saveGarage(garage)
        end
    end
    open('vehicles', garage.id)
end

function views.vehicles(id)
    local garage = garageBy(id)
    if not garage then return nil end
    local options = {
        { title = 'Fahrzeug hinzufügen', icon = 'plus', onSelect = function() editVehicle(garage) end },
        {
            title = 'Aktuelles Fahrzeug übernehmen', description = 'Mit Farben, Lackierung und Extras', icon = 'car-side', disabled = not cache.vehicle,
            onSelect = function()
                local vehicle = cache.vehicle
                if not vehicle then return open('vehicles', id) end
                local name = GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(vehicle)))
                local new = { model = GetEntityArchetypeName(vehicle), label = name ~= 'NULL' and name or nil, type = CLASS_TYPES[GetVehicleClass(vehicle)] or 'automobile' }
                readLook(vehicle, new)
                editVehicle(garage, nil, new)
            end,
        },
        {
            title = 'Aus anderer Garage kopieren', icon = 'copy', disabled = #state.garages < 2,
            onSelect = function()
                local from = {}
                for _, other in ipairs(state.garages) do
                    if other.id ~= id then from[#from + 1] = { value = other.id, label = ('%s (%d)'):format(other.label, #other.vehicles) } end
                end
                local input = lib.inputDialog('Fahrzeuge kopieren', { { type = 'select', label = 'Garage', options = from, required = true } })
                local source = input and garageBy(input[1])
                if source then
                    for _, vehicle in ipairs(source.vehicles) do table.insert(garage.vehicles, vehicle) end
                    saveGarage(garage, ('%d Fahrzeuge kopiert.'):format(#source.vehicles))
                end
                open('vehicles', id)
            end,
        },
    }
    for i, vehicle in ipairs(garage.vehicles) do
        local text = ('%s, ab Rang %d'):format(vehicle.model, vehicle.grade)
        if vehicle.category then text = ('%s, %s'):format(vehicle.category, text) end
        if not IsModelInCdimage(joaat(vehicle.model)) then text = text .. ', fehlt auf dem Server' end
        options[#options + 1] = {
            title = vehicle.label, description = text, icon = 'car', arrow = true,
            onSelect = function() open('vehicle', { id = id, index = i }) end,
        }
    end
    return 'Fahrzeuge', options, 'garage', id
end

function views.vehicle(arg)
    local garage = garageBy(arg.id)
    local vehicle = garage and garage.vehicles[arg.index]
    if not vehicle then return nil end
    local same = cache.vehicle and GetEntityModel(cache.vehicle) == joaat(vehicle.model)
    return vehicle.label, {
        { title = 'Bearbeiten', description = 'Modell, Name, Rang, Kategorie, Lackierung', icon = 'pen', onSelect = function() editVehicle(garage, arg.index) end },
        {
            title = 'Aussehen übernehmen', icon = 'palette', disabled = not same,
            description = same and 'Farben, Lackierung und Extras vom Fahrzeug, in dem du sitzt' or 'Setz dich dafür in dieses Modell',
            onSelect = function()
                if cache.vehicle then
                    readLook(cache.vehicle, vehicle)
                    saveGarage(garage)
                end
                open('vehicle', arg)
            end,
        },
        {
            title = 'Löschen', icon = 'trash', iconColor = '#e03131',
            onSelect = function()
                table.remove(garage.vehicles, arg.index)
                saveGarage(garage, 'Gelöscht.')
                open('vehicles', arg.id)
            end,
        },
    }, 'vehicles', arg.id
end

-- ---------------------------------------------------------------------------
-- Labore und feste Blitzer: beide sind einfache Listen
-- ---------------------------------------------------------------------------
local LISTS = {
    labs = {
        title = 'Labore', action = 'saveLabs', icon = 'microscope',
        name = function(_, i) return ('Labor %d'):format(i) end,
        text = function(lab) return ('Umkreis %.1f m'):format(lab.radius) end,
        place = function() return place('Stelle, die man anklickt', 'point') end,
        edit = function(lab)
            local input = lib.inputDialog('Labor', { { type = 'number', label = 'Umkreis in Metern', default = lab.radius or 1.2, min = 0.3, max = 10, step = 0.1, precision = 1, required = true } })
            if input then lab.radius = input[1] end
            return input ~= nil
        end,
    },
    cams = {
        title = 'Feste Blitzer', action = 'saveCams', icon = 'camera',
        name = function(cam) return cam.name end,
        text = function(cam) return ('Erlaubt sind %d km/h'):format(cam.limit) end,
        place = function(cam) return place('Blitzer, der Strich zeigt die Messrichtung', 'object', Config.SpeedCamera.model, cam.coords and cam.coords.w, nil, Config.SpeedCamera.turn) end,
        edit = function(cam)
            local input = lib.inputDialog('Blitzer', {
                { type = 'input', label = 'Name', description = 'Steht auf der Rechnung', default = cam.name, required = true, max = 60 },
                { type = 'number', label = 'Erlaubtes Tempo in km/h', default = cam.limit or Config.SpeedCamera.limit, min = 5, max = 500, required = true },
            })
            if input then cam.name, cam.limit = input[1], input[2] end
            return input ~= nil
        end,
    },
}

for key, def in pairs(LISTS) do
    local function save(success) return send(def.action, { list = state[key] }, success or 'Gespeichert.') end

    views[key] = function()
        local options = {
            {
                title = 'Hinzufügen', icon = 'plus',
                onSelect = function()
                    local new = {}
                    if def.edit(new) then
                        new.coords = def.place(new)
                        if new.coords then
                            table.insert(state[key], new)
                            save()
                        end
                    end
                    open(key)
                end,
            },
        }
        for i, entry in ipairs(state[key]) do
            options[#options + 1] = {
                title = def.name(entry, i), description = def.text(entry), icon = def.icon, arrow = true,
                onSelect = function() open(key .. '_entry', i) end,
            }
        end
        return def.title, options, 'main'
    end

    views[key .. '_entry'] = function(index)
        local entry = state[key][index]
        if not entry then return nil end
        return def.name(entry, index), {
            { title = 'Bearbeiten', icon = 'pen', onSelect = function() if def.edit(entry) then save() end open(key) end },
            {
                title = 'Versetzen', icon = 'up-down-left-right',
                onSelect = function()
                    local at = def.place(entry)
                    if at then
                        entry.coords = at
                        save()
                    end
                    open(key)
                end,
            },
            { title = 'Hinteleportieren', icon = 'person-walking-arrow-right', onSelect = function() teleport(entry.coords) end },
            {
                title = 'Löschen', icon = 'trash', iconColor = '#e03131',
                onSelect = function()
                    table.remove(state[key], index)
                    save('Gelöscht.')
                    open(key)
                end,
            },
        }, key
    end
end

RegisterNetEvent('ms_police:creator:open', function()
    if placing or not send('data') then return end
    open('main')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then removeGhost() end
end)
