-- /stationcreator: Wachen und Brandmeldeanlagen im Spiel einrichten. Punkte entstehen an der eigenen Position,
-- an einem anvisierten Objekt oder als NPC oder Objekt, das man mit Vorschau hinstellt (client/pick.lua).
-- Der Server prüft das Recht bei jeder Änderung, speichert data/stations.json und schickt allen sofort den neuen Stand.
local data = { stations = {}, bma = {} }
local preview = false

local KINDS = {
    { key = 'garages', one = 'Garage', many = 'Garagen', icon = 'warehouse', hint = 'Hier parkt man aus und ein' },
    { key = 'spawnPoints', one = 'Ausparkpunkt', many = 'Ausparkpunkte', icon = 'square-parking', hint = 'Hier erscheint das Fahrzeug. Am besten im Fahrzeug sitzend setzen.' },
    { key = 'lockers', one = 'Spind', many = 'Spinde', icon = 'shirt', hint = 'Kleidung, Ausrüstung und PA-Flaschen' },
    { key = 'alarms', one = 'Alarm-Terminal', many = 'Alarm-Terminals', icon = 'bell', hint = 'Löschzug A, B oder Vollalarm auslösen' },
    { key = 'decor', one = 'Deko', many = 'Deko: NPCs und Objekte', icon = 'couch', hint = 'Ohne Funktion, nur zum Einrichten' },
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

-- Auswahlliste mit dem, was es auf diesem Server gibt
local function models(list, check)
    local out = {}
    for _, entry in ipairs(list) do
        local hash = joaat(entry.model)
        if IsModelInCdimage(hash) and check(hash) then out[#out + 1] = { value = entry.model, label = entry.label } end
    end
    return out
end

local function isPed(hash) return IsModelAPed(hash) end
local function isObject(hash) return not IsModelAPed(hash) and not IsModelAVehicle(hash) end

-- Modell aus der Liste oder selbst eingetippt. Gibt das Aussehen für den Punkt zurück.
local function askLook(kind)
    local npc = kind == 'npc'
    local list, check = models(npc and Config.Creator.npcs or Config.Creator.objects, npc and isPed or isObject), npc and isPed or isObject
    local rows = {
        { type = 'select', label = npc and 'NPC' or 'Objekt', options = list, searchable = true, clearable = true, default = list[1] and list[1].value },
        { type = 'input', label = 'Oder eigenes Modell', description = 'Hat Vorrang vor der Liste', placeholder = npc and 's_m_y_fireman_01' or 'prop_laptop_01a', max = 60 },
    }
    if npc then
        local poses = { { value = 'none', label = 'Nur dastehen' } }
        for _, pose in ipairs(Config.Creator.poses) do poses[#poses + 1] = { value = pose.scenario, label = pose.label } end
        rows[3] = { type = 'select', label = 'Haltung', options = poses, required = true, default = poses[2] and poses[2].value or 'none' }
    end
    local input = lib.inputDialog(npc and 'NPC hinstellen' or 'Objekt hinstellen', rows)
    if not input then return nil end
    local own = Util.trim(input[2] or '')
    local model = own ~= '' and own or input[1]
    if not model then return nil end
    if not IsModelInCdimage(joaat(model)) or not check(joaat(model)) then return FW.notify('error', ('%s ist kein %s auf diesem Server.'):format(model, npc and 'NPC-Modell' or 'Objekt')) end
    return { kind = kind, model = model, scenario = npc and input[3] ~= 'none' and input[3] or nil }
end

-- Alle Wege, einen Punkt zu setzen. done(coords, look) speichert, ohne coords wurde abgebrochen
local function ways(kind, done)
    if kind.key == 'spawnPoints' then
        return {
            { title = 'Stelle anvisieren', icon = 'crosshairs', description = 'Mit einem Löschfahrzeug als Vorschau', onSelect = function()
                done(Pick.place(kind.one, 'vehicle', Config.Garage.vehicles[1] and Config.Garage.vehicles[1].model or 'firetruk'))
            end },
        }
    end
    local decor = kind.key == 'decor'
    local function put(look, heading)
        if not look then return done() end
        done(Pick.place(kind.one, look.kind, look.model, heading), look)
    end
    return {
        { title = 'In der Umgebung auswählen', icon = 'crosshairs', description = decor and 'Objekt oder NPC anvisieren und kopieren' or 'Objekt oder Wand anvisieren, oder ein Objekt oder einen NPC kopieren', onSelect = function()
            local hit = Pick.choose(kind.one, { decor = decor })
            if not hit then return done() end
            if not hit.copy then return done(hit.coords, hit.look) end
            put({ kind = hit.copy, model = hit.model, scenario = hit.copy == 'npc' and Config.Creator.poses[1] and Config.Creator.poses[1].scenario or nil }, hit.h)
        end },
        { title = 'NPC hinstellen', icon = 'person', onSelect = function() put(askLook('npc')) end },
        { title = 'Objekt hinstellen', icon = 'cube', onSelect = function() put(askLook('object')) end },
    }
end

local function describe(p)
    local look = p.look
    if not look then return distance(p) end
    local what = look.kind == 'npc' and 'NPC' or look.kind == 'object' and 'Objekt' or look.model and 'An' or 'An der Wand'
    return ('%s%s, %s'):format(what, look.model and ' ' .. look.model or '', distance(p))
end

local function pointMenu(id, kind, i, p)
    local function change(coords, look)
        if coords then send('setPoint', { id = id, kind = kind.key, index = i, coords = coords, look = look }, 'Gespeichert.') end
        pointsMenu(id, kind)
    end
    local own = p.look and p.look.kind ~= 'world' and p.look or nil      -- selbst hingestellt
    local options = {
        { title = 'An meine Position versetzen', icon = 'location-crosshairs', onSelect = function() change(here(), own) end },
    }
    if own then
        options[#options + 1] = { title = 'Verschieben und drehen', icon = 'up-down-left-right', onSelect = function() change(Pick.place(kind.one, own.kind, own.model, p.h), own) end }
    end
    for _, way in ipairs(ways(kind, change)) do options[#options + 1] = way end
    if p.look and kind.key ~= 'decor' then
        options[#options + 1] = { title = 'Nur Kreis am Boden', icon = 'circle-dot', description = 'Ohne NPC und Objekt, an deiner Position', onSelect = function() change(here()) end }
    end
    options[#options + 1] = { title = 'Hinteleportieren', icon = 'person-walking-arrow-right', onSelect = function() teleport(p) end }
    options[#options + 1] = { title = 'Löschen', icon = 'trash', iconColor = '#e03131', onSelect = function()
        send('deletePoint', { id = id, kind = kind.key, index = i }, 'Gelöscht.')
        pointsMenu(id, kind)
    end }
    show('ms_firejob_creator_point', ('%s %d'):format(kind.one, i), 'ms_firejob_creator_points', options)
end

function pointsMenu(id, kind)
    local station = find(data.stations, id)
    if not station then return mainMenu() end
    local function add(coords, look)
        if coords then send('setPoint', { id = id, kind = kind.key, coords = coords, look = look }, ('%s hinzugefügt.'):format(kind.one)) end
        pointsMenu(id, kind)
    end
    local options = ways(kind, add)
    if kind.key ~= 'decor' then
        options[#options + 1] = { title = ('%s an meiner Position hinzufügen'):format(kind.one), icon = 'plus', description = kind.hint, onSelect = function() add(here()) end }
    end
    for i, p in ipairs(station[kind.key]) do
        options[#options + 1] = { title = ('%s %d'):format(kind.one, i), icon = kind.icon, description = describe(p), arrow = true, onSelect = function() pointMenu(id, kind, i, p) end }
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
        { title = 'Bedienfeld in der Umgebung auswählen', icon = 'crosshairs', description = 'Objekt oder Wand anvisieren', onSelect = function()
            local hit = Pick.choose('Brandmeldeanlage', { still = true })
            local input = hit and bmaDialog('Neue Brandmeldeanlage')
            if input then send('saveBMA', { label = input[1], radius = input[2], coords = hit.coords }, 'Anlage eingerichtet.') end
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
                { title = 'In der Umgebung auswählen', icon = 'crosshairs', onSelect = function()
                    local hit = Pick.choose(b.label, { still = true })
                    if hit then send('saveBMA', { id = b.id, label = b.label, radius = b.radius, coords = hit.coords }, 'Anlage versetzt.') end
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
