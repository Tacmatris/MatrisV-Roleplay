-- /stationcreator: Wachen und Brandmeldeanlagen im Spiel einrichten. Die Oberfläche ist web/creator.js, gezielt wird in client/pick.lua.
-- Jede Änderung gilt sofort: der Server prüft das Recht, speichert data/stations.json und schickt allen den neuen Stand.
local data = { stations = {}, bma = {} }
local open, placing, preview = false, false, false

-- pick = was sich für diese Zone hinstellen lässt
local KINDS = {
    { key = 'garages', one = 'Garage', many = 'Garagen', hint = 'Hier parkt man Fahrzeuge aus und ein.' },
    { key = 'spawnPoints', one = 'Ausparkpunkt', many = 'Ausparkpunkte', hint = 'Hier erscheint das ausgeparkte Fahrzeug. Beim Setzen siehst du ein Löschfahrzeug als Vorschau.', pick = 'vehicle' },
    { key = 'lockers', one = 'Spind', many = 'Spinde', hint = 'Kleidung, Ausrüstung und PA-Flaschen.' },
    { key = 'alarms', one = 'Alarm-Terminal', many = 'Alarm-Terminals', hint = 'Löschzug A, B oder Vollalarm auslösen, dazu Einsatzliste und Berichte.' },
    { key = 'decor', one = 'Deko', many = 'Deko', hint = 'NPCs und Props ohne Funktion, nur zum Einrichten.', pick = 'decor' },
}

local function kindOf(key)
    for _, kind in ipairs(KINDS) do if kind.key == key then return kind end end
end

local function here()
    local entity = cache.vehicle or cache.ped
    local c = GetEntityCoords(entity)
    return { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(entity) }
end

local function post(message)
    message.type = 'creator'
    SendNUIMessage(message)
end

local function show(visible)
    SetNuiFocus(visible, visible)
    post({ visible = visible })
end

-- Änderung an den Server. Gibt zurück, was die Oberfläche braucht.
local function send(action, d)
    -- Antwortet der Server nicht, wirft ox_lib einen Fehler. Das Fenster muss trotzdem bedienbar bleiben.
    local answered, ok, result, fresh = pcall(lib.callback.await, 'ms_firejob:creator', false, action, d)
    if not answered then return { ok = false, error = 'Der Server hat nicht geantwortet.', data = data } end
    if fresh then data = fresh end
    return { ok = ok == true, id = ok and result or nil, error = not ok and (result or 'Das hat nicht geklappt.') or nil, data = data }
end

RegisterNetEvent('ms_firejob:creator', function(fresh)
    if open or placing then return end
    data, open = fresh, true
    local groups = {}
    for key, label in pairs(Config.Alarm.groups) do groups[#groups + 1] = { key = key, label = label } end
    table.sort(groups, function(a, b) return a.label < b.label end)
    SetNuiFocus(true, true)
    post({
        open = true, data = data, kinds = KINDS, groups = groups, defaultGroup = Config.Alarm.defaultGroup, preview = preview,
        npcs = Config.Creator.npcs, objects = Config.Creator.objects, poses = Config.Creator.poses,
    })
end)

RegisterNUICallback('creatorClose', function(_, cb)
    cb(1)
    if not open then return end
    open = false
    SetNuiFocus(false, false)
end)

RegisterNUICallback('creatorSend', function(d, cb)
    if not open or type(d.data) ~= 'table' then return cb({ ok = false, error = 'Der Creator ist nicht offen.' }) end
    if d.here then d.data.coords = here() end
    cb(send(d.action, d.data))
end)

RegisterNUICallback('creatorTeleport', function(p, cb)
    cb(1)
    if not open then return end
    local entity = cache.vehicle or cache.ped
    SetEntityCoords(entity, p.x + 0.0, p.y + 0.0, p.z - (cache.vehicle and 0.0 or 1.0), false, false, false, false)
    if p.h then SetEntityHeading(entity, p.h + 0.0) end
end)

-- Die Oberfläche kennt alle Modellnamen, aber nicht jeder Server läuft auf dem neuesten Spielstand
RegisterNUICallback('creatorModels', function(d, cb)
    local missing = {}
    for kind, list in pairs({ npc = d.npc, object = d.object }) do
        for _, model in ipairs(list) do if not Pick.valid(kind, model) then missing[#missing + 1] = model end end
    end
    cb(missing)
end)

-- ---------------------------------------------------------------------------
-- In der Welt auswählen und hinstellen
-- ---------------------------------------------------------------------------
-- d = { type = 'npc' | 'object' | 'world' | 'point', models, index, heading, scenario } für eine Zone { id, kind, slot } oder eine Anlage { bma }
local function pick(d)
    local models, index = d.models or {}, math.floor(tonumber(d.index) or 1)
    index = math.max(1, math.min(index, math.max(#models, 1)))
    if d.bma then
        local title = 'Brandmeldeanlage'
        if d.type ~= 'world' then return Pick.place(title, 'point', {}, 1) end
        local hit = Pick.choose(title, 'use')
        if hit then return hit.coords, hit.look end
        return nil
    end

    local kind = kindOf(d.kind)
    if not kind then return nil end
    local heading = tonumber(d.heading)
    if kind.pick == 'vehicle' then
        local first = Config.Garage.vehicles[1]
        return Pick.place(kind.one, 'vehicle', { first and first.model or 'firetruk', 'firetruk' }, 1, heading)
    end
    local what, scenario = d.type, d.scenario
    if what == 'world' then
        local hit = Pick.choose(kind.one, kind.pick == 'decor' and 'copy' or nil)
        if not hit then return nil end
        if not hit.copy then return hit.coords, hit.look end
        what, models, index, heading = hit.copy, { hit.model }, 1, hit.h
    end
    if what ~= 'npc' and what ~= 'object' then return Pick.place(kind.one, 'point', {}, 1, heading) end
    local coords, look = Pick.place(kind.one, what, models, index, heading)
    if look and what == 'npc' then look.scenario = scenario or Config.Creator.poses[1] and Config.Creator.poses[1].scenario end
    return coords, look
end

RegisterNUICallback('creatorPlace', function(d, cb)
    cb(1)
    if not open or placing then return end
    placing = true
    show(false)
    local coords, look = pick(d)
    local result
    if coords and d.bma then
        result = send('saveBMA', { id = d.bma.id, label = d.bma.label, radius = d.bma.radius, coords = coords, r = look and look.r or nil })
    elseif coords then
        result = send('setPoint', { id = d.id, kind = d.kind, index = d.slot, coords = coords, look = look })
    end
    -- Sonst öffnet die Rücktaste direkt das Pausenmenü
    Wait(150)
    placing = false
    show(true)
    post({ placed = result or false })
end)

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

local function drawPreview()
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
end

RegisterNUICallback('creatorPreview', function(d, cb)
    cb(1)
    local was = preview
    preview = d.on == true
    if preview and not was then CreateThread(drawPreview) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == RESOURCE and open then SetNuiFocus(false, false) end
end)
