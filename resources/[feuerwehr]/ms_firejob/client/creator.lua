-- /stationcreator: Wachen und Brandmeldeanlagen im Spiel einrichten. Punkte entstehen an der eigenen Position mit Blickrichtung.
-- Der Server prüft das Recht bei jeder Änderung, speichert data/stations.json und schickt allen sofort den neuen Stand.
local data = { stations = {}, bma = {} }
local preview = false

local KINDS = {
    { key = 'garages', one = 'Garage', many = 'Garagen', icon = 'warehouse', hint = 'Hier parkt man aus und ein' },
    { key = 'spawnPoints', one = 'Ausparkpunkt', many = 'Ausparkpunkte', icon = 'square-parking', hint = 'Hier erscheint das Fahrzeug. Am besten im Fahrzeug sitzend setzen.' },
    { key = 'lockers', one = 'Spind', many = 'Spinde', icon = 'shirt', hint = 'Kleidung, Ausrüstung und PA-Flaschen' },
    { key = 'alarms', one = 'Alarm-Terminal', many = 'Alarm-Terminals', icon = 'bell', hint = 'Löschzug A, B oder Vollalarm auslösen' },
}

local mainMenu, stationMenu, pointsMenu, bmaMenu

local function here()
    local entity = cache.vehicle or cache.ped
    local c = GetEntityCoords(entity)
    return { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(entity) }
end

local function send(action, d, success)
    local ok, result, fresh = lib.callback.await('ms_firejob:creator', false, action, d)
    if fresh then data = fresh end
    FW.notify(ok and 'success' or 'error', ok and success or result or 'Das hat nicht geklappt.')
    return ok, result
end

local function find(list, id)
    for _, entry in ipairs(list) do if entry.id == id then return entry end end
end

local function confirm(text)
    return lib.alertDialog({ header = 'Wirklich löschen?', content = text, centered = true, cancel = true, labels = { confirm = 'Löschen', cancel = 'Abbrechen' } }) == 'confirm'
end

local function distance(p) return ('%.0f m entfernt'):format(#(GetEntityCoords(cache.ped) - vec3(p.x, p.y, p.z))) end

local function show(id, title, parent, options)
    lib.registerContext({ id = id, title = title, menu = parent, options = options })
    lib.showContext(id)
end

local function teleport(p)
    local entity = cache.vehicle or cache.ped
    SetEntityCoords(entity, p.x, p.y, p.z - (cache.vehicle and 0.0 or 1.0), false, false, false, false)
    if p.h then SetEntityHeading(entity, p.h) end
end

-- ---------------------------------------------------------------------------
-- Wachen
-- ---------------------------------------------------------------------------
local function stationDialog(title, station)
    local groups = {}
    for key, label in pairs(Config.Alarm.groups) do groups[#groups + 1] = { value = key, label = label } end
    table.sort(groups, function(a, b) return a.label < b.label end)
    return lib.inputDialog(title, {
        { type = 'input', label = 'Name', required = true, max = 50, default = station and station.label },
        { type = 'select', label = 'Löschzug', options = groups, required = true, default = station and station.group or Config.Alarm.defaultGroup },
    })
end

function pointsMenu(id, kind)
    local station = find(data.stations, id)
    if not station then return mainMenu() end
    local options = {
        { title = ('%s an meiner Position hinzufügen'):format(kind.one), icon = 'plus', description = kind.hint, onSelect = function()
            send('setPoint', { id = id, kind = kind.key, coords = here() }, ('%s hinzugefügt.'):format(kind.one))
            pointsMenu(id, kind)
        end },
    }
    for i, p in ipairs(station[kind.key]) do
        options[#options + 1] = { title = ('%s %d'):format(kind.one, i), icon = kind.icon, description = distance(p), arrow = true, onSelect = function()
            show('ms_firejob_creator_point', ('%s %d'):format(kind.one, i), 'ms_firejob_creator_points', {
                { title = 'An meine Position versetzen', icon = 'location-crosshairs', onSelect = function()
                    send('setPoint', { id = id, kind = kind.key, index = i, coords = here() }, 'Versetzt.')
                    pointsMenu(id, kind)
                end },
                { title = 'Hinteleportieren', icon = 'person-walking-arrow-right', onSelect = function() teleport(p) end },
                { title = 'Löschen', icon = 'trash', iconColor = '#e03131', onSelect = function()
                    send('deletePoint', { id = id, kind = kind.key, index = i }, 'Gelöscht.')
                    pointsMenu(id, kind)
                end },
            })
        end }
    end
    show('ms_firejob_creator_points', kind.many, 'ms_firejob_creator_station', options)
end

function stationMenu(id)
    local station = find(data.stations, id)
    if not station then return mainMenu() end
    local options = {}
    for _, kind in ipairs(KINDS) do
        options[#options + 1] = { title = kind.many, icon = kind.icon, arrow = true, description = ('%d eingerichtet'):format(#station[kind.key]), onSelect = function() pointsMenu(id, kind) end }
    end
    options[#options + 1] = { title = 'Name und Löschzug ändern', icon = 'pen', description = Config.Alarm.groups[station.group], onSelect = function()
        local input = stationDialog('Wache bearbeiten', station)
        if input then send('editStation', { id = id, label = input[1], group = input[2] }, 'Gespeichert.') end
        stationMenu(id)
    end }
    options[#options + 1] = { title = 'Wache an meine Position versetzen', icon = 'location-crosshairs', description = 'Mittelpunkt für Blip und Alarmgong', onSelect = function()
        send('editStation', { id = id, coords = here() }, 'Wache versetzt.')
        stationMenu(id)
    end }
    options[#options + 1] = { title = 'Hinteleportieren', icon = 'person-walking-arrow-right', onSelect = function() teleport(station) end }
    options[#options + 1] = { title = 'Wache löschen', icon = 'trash', iconColor = '#e03131', onSelect = function()
        if confirm(('Wache "%s" mit allen Punkten löschen?'):format(station.label)) then
            send('deleteStation', { id = id }, 'Wache gelöscht.')
            return mainMenu()
        end
        stationMenu(id)
    end }
    show('ms_firejob_creator_station', station.label, 'ms_firejob_creator', options)
end

-- ---------------------------------------------------------------------------
-- Brandmeldeanlagen
-- ---------------------------------------------------------------------------
local function bmaDialog(title, b)
    return lib.inputDialog(title, {
        { type = 'input', label = 'Objekt', required = true, max = 60, default = b and b.label },
        { type = 'slider', label = 'Überwachter Umkreis in Metern', min = 5, max = 100, step = 5, default = b and b.radius or 25 },
    })
end

function bmaMenu()
    local options = {
        { title = 'Anlage an meiner Position hinzufügen', icon = 'plus', description = 'Hier steht das Bedienfeld', onSelect = function()
            local input = bmaDialog('Neue Brandmeldeanlage')
            if input then send('saveBMA', { label = input[1], radius = input[2], coords = here() }, 'Anlage eingerichtet.') end
            bmaMenu()
        end },
    }
    for _, b in ipairs(data.bma) do
        options[#options + 1] = { title = b.label, icon = 'bell', arrow = true, description = ('%d m Umkreis, %s'):format(b.radius, distance(b)), onSelect = function()
            show('ms_firejob_creator_bma_one', b.label, 'ms_firejob_creator_bma', {
                { title = 'Name und Umkreis ändern', icon = 'pen', onSelect = function()
                    local input = bmaDialog('Anlage bearbeiten', b)
                    if input then send('saveBMA', { id = b.id, label = input[1], radius = input[2] }, 'Gespeichert.') end
                    bmaMenu()
                end },
                { title = 'An meine Position versetzen', icon = 'location-crosshairs', onSelect = function()
                    send('saveBMA', { id = b.id, label = b.label, radius = b.radius, coords = here() }, 'Anlage versetzt.')
                    bmaMenu()
                end },
                { title = 'Hinteleportieren', icon = 'person-walking-arrow-right', onSelect = function() teleport(b) end },
                { title = 'Löschen', icon = 'trash', iconColor = '#e03131', onSelect = function()
                    if confirm(('Brandmeldeanlage "%s" löschen?'):format(b.label)) then send('deleteBMA', { id = b.id }, 'Anlage gelöscht.') end
                    bmaMenu()
                end },
            })
        end }
    end
    show('ms_firejob_creator_bma', 'Brandmeldeanlagen', 'ms_firejob_creator', options)
end

-- ---------------------------------------------------------------------------
-- Alle Punkte in der Umgebung einblenden
-- ---------------------------------------------------------------------------
local function label3d(p, text)
    SetDrawOrigin(p.x, p.y, p.z + 0.4, 0)
    SetTextScale(0.0, 0.32)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

local function togglePreview()
    preview = not preview
    if not preview then return end
    CreateThread(function()
        while preview do
            Wait(0)
            local me = GetEntityCoords(cache.ped)
            local function draw(p, text, r, g, b)
                if #(me - vec3(p.x, p.y, p.z)) > 60.0 then return end
                DrawMarker(1, p.x, p.y, p.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.4, r, g, b, 140, false, false, 2, false, nil, nil, false)
                if p.h then
                    local a = math.rad(p.h)
                    DrawLine(p.x, p.y, p.z - 0.6, p.x - math.sin(a) * 2.5, p.y + math.cos(a) * 2.5, p.z - 0.6, r, g, b, 255)
                end
                label3d(p, text)
            end
            for _, s in ipairs(data.stations) do
                draw(s, s.label, 230, 60, 50)
                for _, kind in ipairs(KINDS) do
                    for i, p in ipairs(s[kind.key]) do draw(p, ('%s %d'):format(kind.one, i), 50, 130, 230) end
                end
            end
            for _, b in ipairs(data.bma) do draw(b, ('BMA %s'):format(b.label), 240, 170, 40) end
        end
    end)
end

function mainMenu()
    local options = {
        { title = 'Neue Wache an meiner Position', icon = 'plus', onSelect = function()
            local input = stationDialog('Neue Feuerwache')
            if not input then return mainMenu() end
            local ok, id = send('addStation', { label = input[1], group = input[2], coords = here() }, 'Wache angelegt. Jetzt Garage, Ausparkpunkt, Spind und Terminal setzen.')
            if ok then stationMenu(id) else mainMenu() end
        end },
    }
    for _, s in ipairs(data.stations) do
        options[#options + 1] = { title = s.label, icon = 'house-fire', arrow = true, description = ('%s, %s'):format(Config.Alarm.groups[s.group], distance(s)), onSelect = function() stationMenu(s.id) end }
    end
    options[#options + 1] = { title = 'Brandmeldeanlagen', icon = 'bell', arrow = true, description = ('%d eingerichtet'):format(#data.bma), onSelect = function() bmaMenu() end }
    options[#options + 1] = { title = preview and 'Punkte ausblenden' or 'Punkte einblenden', icon = 'eye', onSelect = function() togglePreview() mainMenu() end }
    show('ms_firejob_creator', 'Feuerwachen einrichten', nil, options)
end

RegisterNetEvent('ms_firejob:creator', function(fresh)
    data = fresh
    mainMenu()
end)
