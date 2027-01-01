-- Blitzer. Der Client meldet, dass er durch die Messstelle fährt, der Server prüft Ort, Fahrer und Tempo und schreibt das Bußgeld.
local cfg = Config.SpeedCamera
local cams, nextId = {}, 0   -- [id] = { id, coords, heading, limit, name, job, owner, expires, hits }, ohne owner = fest
local seen = {}              -- [id:Kennzeichen] = Zeitpunkt der letzten Messung

local function public(cam)
    return { id = cam.id, coords = cam.coords, heading = cam.heading, limit = cam.limit, fixed = cam.owner == nil }
end

local function add(cam)
    nextId = nextId + 1
    cam.id, cam.hits = nextId, {}
    cams[nextId] = cam
    return cam
end

local function remove(id)
    cams[id] = nil
    TriggerClientEvent('ms_police:speed:remove', -1, id)
end

local function countOwn(identifier)
    local count = 0
    for _, cam in pairs(cams) do
        if cam.owner == identifier then count = count + 1 end
    end
    return count
end

-- Feste Blitzer neu aufstellen, nach dem Start und nach einer Änderung im /policecreator
AddEventHandler('ms_police:setupChanged', function(part)
    if part ~= 'cams' then return end
    for id, cam in pairs(cams) do
        if not cam.owner then remove(id) end
    end
    for _, fixed in ipairs(cfg.fixed) do
        local c = fixed.coords
        local cam = add({ coords = vec3(c.x, c.y, c.z), heading = c.w, limit = fixed.limit, name = fixed.name, job = fixed.job or cfg.society })
        TriggerClientEvent('ms_police:speed:add', -1, public(cam))
    end
end)

-- Darf dieser Beamte hier einen Blitzer aufstellen? Gibt den xPlayer oder nil und den Grund zurück.
local function placeable(source)
    local xPlayer = Police.officer(source, cfg.jobs)
    if not xPlayer then return nil, 'Damit kannst du nicht umgehen.' end
    local coords, ped = Police.coords(source)
    if not coords or GetVehiclePedIsIn(ped, false) ~= 0 or GetPlayerRoutingBucket(source) ~= 0 then
        return nil, 'Hier kannst du keinen Blitzer aufstellen.'
    end
    if countOwn(xPlayer.identifier) >= cfg.maxPerOfficer then return nil, 'Du hast schon einen Blitzer aufgestellt.' end
    return xPlayer, coords, GetEntityHeading(ped)
end

ESX.RegisterUsableItem(cfg.item, function(source)
    local xPlayer, reason = placeable(source)
    if not xPlayer then return Police.notify(source, 'error', reason, 'Blitzer') end
    TriggerClientEvent('ms_police:speed:deploy', source)
end)

-- Der Name steht auf der Rechnung, deren Menü HTML ausführen würde
local function streetName(street)
    street = type(street) == 'string' and Util.trim((street:gsub('[<>&"]', ''))) or ''
    return street ~= '' and street:sub(1, 60) or 'Unbekannt'
end

lib.callback.register('ms_police:speed:place', function(source, limit, street)
    limit = math.tointeger(tonumber(limit))
    if not limit or limit < cfg.minLimit or limit > cfg.maxLimit then return false, 'Dieses Tempo geht nicht.' end
    local xPlayer, coords, heading = placeable(source)
    if not xPlayer then return false, coords end
    if not exports.ox_inventory:RemoveItem(source, cfg.item, 1) then return false, 'Du hast keinen Blitzer mehr dabei.' end

    local rad = math.rad(heading)
    local cam = add({
        coords = coords + vec3(-math.sin(rad), math.cos(rad), 0.0),
        heading = heading, limit = limit,
        name = streetName(street), job = xPlayer.job.name,
        owner = xPlayer.identifier, expires = os.time() + cfg.lifetime * 60,
    })
    TriggerClientEvent('ms_police:speed:add', -1, public(cam))
    return true, ('Der Blitzer misst jetzt, erlaubt sind %d km/h.'):format(limit)
end)

lib.callback.register('ms_police:speed:pickup', function(source, id)
    local cam = cams[id]
    if not cam or not cam.owner then return false, 'Hier steht kein Blitzer mehr.' end
    if not Police.officer(source, cfg.jobs) or not Police.near(source, cam.coords, 4.0) then return false, 'Das geht gerade nicht.' end
    if not exports.ox_inventory:CanCarryItem(source, cfg.item, 1) then return false, 'Du kannst das nicht mehr tragen.' end
    remove(id)
    exports.ox_inventory:AddItem(source, cfg.item, 1)
    return true
end)

lib.callback.register('ms_police:speed:hits', function(source, id)
    local cam = cams[id]
    if not cam or not Police.officer(source, cfg.jobs) or not Police.near(source, cam.coords, 4.0) then return nil end
    local lines = { ('%s, erlaubt %d km/h'):format(cam.name, cam.limit) }
    for _, hit in ipairs(cam.hits) do
        lines[#lines + 1] = ('%s Uhr: %s mit %d km/h, %d $%s'):format(os.date('%H:%M', hit.time), hit.plate, hit.speed, hit.amount,
            hit.licence and ', Führerschein eingezogen' or '')
    end
    if #cam.hits == 0 then lines[2] = 'Noch niemand war zu schnell.' end
    return lines
end)

lib.callback.register('ms_police:speed:list', function()
    local list = {}
    for _, cam in pairs(cams) do list[#list + 1] = public(cam) end
    return list
end)

-- Die höchste Zeile, die erreicht ist. cfg.fines ist nach from sortiert (server/setup.lua).
local function fineFor(over)
    local found
    for _, step in ipairs(cfg.fines) do
        if over >= step.from then found = step end
    end
    return found or { fine = 0 }
end

-- Löscht die Führerscheine des Fahrers. Gibt zurück, ob er überhaupt einen hatte.
local function takeLicences(source, identifier)
    local rows = MySQL.query.await('SELECT `type` FROM `user_licenses` WHERE `owner` = ? AND `type` IN (?)', { identifier, cfg.licences }) or {}
    if #rows == 0 then return false end
    for _, row in ipairs(rows) do TriggerEvent('esx_license:removeLicense', source, row.type, function() end) end -- so erfahren es auch andere Scripts
    MySQL.update.await('DELETE FROM `user_licenses` WHERE `owner` = ? AND `type` IN (?)', { identifier, cfg.licences })
    return true
end

-- Das CAD (ms_cad) ist freiwillig. Ohne CAD gibt es nur Rechnung und Hinweise.
local function cad(name, ...)
    if GetResourceState('ms_cad') ~= 'started' then return nil end
    local args = table.pack(...)
    local ok, result = pcall(function() return exports.ms_cad[name](exports.ms_cad, table.unpack(args, 1, args.n)) end)
    if ok then return result end
    print(('[ms_police] ms_cad kennt den Blitzer nicht, ist es die neue Fassung? %s'):format(result))
end

-- Halter des Fahrzeugs. Fahrzeuge ohne Halter und Firmenwagen gehen auf den Fahrer.
local function holder(plate, driver)
    local owner = MySQL.scalar.await('SELECT `owner` FROM `owned_vehicles` WHERE TRIM(`plate`) = ? LIMIT 1', { plate })
    if owner and owner ~= driver and MySQL.scalar.await('SELECT 1 FROM `users` WHERE `identifier` = ?', { owner }) then return owner end
    return driver
end

RegisterNetEvent('ms_police:speed:pass', function(id, speed)
    local source = source
    local cam = cams[id]
    speed = tonumber(speed)
    if not cam or not speed or not (speed >= 0 and speed < 1000) or GetPlayerRoutingBucket(source) ~= 0 then return end
    local xPlayer = ESX.GetPlayerFromId(source)
    local _, ped = Police.coords(source)
    local vehicle = ped and GetVehiclePedIsIn(ped, false) or 0
    if not xPlayer or vehicle == 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then return end
    if #(GetEntityCoords(vehicle) - cam.coords) > cfg.range + 60.0 then return end
    if Police.officer(source) or Util.has(cfg.exempt, xPlayer.job.name) then return end

    -- Der Client misst genauer. Meldet er viel weniger, als der Server sieht, zählt der Server.
    local own = #GetEntityVelocity(vehicle) * 3.6
    if own > speed + 25 then speed = own end
    speed = math.floor(speed + 0.5)
    local over = speed - cfg.tolerance - cam.limit
    if over <= 0 then return end

    local plate, now = Util.trim(GetVehicleNumberPlateText(vehicle)), os.time()
    local key = ('%s:%s'):format(id, plate)
    if seen[key] and now - seen[key] < cfg.cooldown then return end
    seen[key] = now

    local photo = cad('TakeSpeedPhoto', source) -- zuerst, solange das Auto noch vor dem Blitzer ist
    for _, player in ipairs(GetPlayers()) do
        player = tonumber(player)
        if GetPlayerRoutingBucket(player) == 0 and Police.near(player, cam.coords, 150.0) then
            TriggerClientEvent('ms_police:speed:flash', player, cam.id, player == source, photo ~= nil)
        end
    end

    local step, driver, where = fineFor(over), xPlayer.identifier, GetEntityCoords(vehicle)
    local amount, model = step.fine, GetEntityModel(vehicle)
    local licence = step.licence and takeLicences(source, driver) or false
    table.insert(cam.hits, 1, { plate = plate, speed = speed, time = now, amount = amount, licence = licence })
    cam.hits[21] = nil

    local owner = holder(plate, driver)
    local label = ('Blitzer %s: %d statt %d km/h, %s'):format(cam.name, speed, cam.limit, plate)
    local bill
    if amount > 0 then
        local ok, result = pcall(cfg.fine, owner, cam.owner or owner, cam.job, label, amount)
        if ok then bill = result else amount = 0 print(('[ms_police] Config.SpeedCamera.fine: %s'):format(result)) end
    end
    cad('ReportSpeeding', {
        photo = photo, camera = cam.name, job = cam.job, plate = plate, speed = speed, limit = cam.limit, over = over, model = model,
        coords = { x = where.x, y = where.y, z = where.z }, holder = owner, driver = driver,
        amount = amount, bill = tonumber(bill), reason = label, licence = licence, licences = licence and cfg.licences or nil,
    })

    Police.notify(source, 'error', ('%d statt %d km/h.%s'):format(speed, cam.limit, licence and ' Dein Führerschein ist weg.' or ''), 'Geblitzt')
    local target = amount > 0 and ESX.GetPlayerFromIdentifier(owner)
    if target then Police.notify(target.source, 'inform', ('%s, %d $ als Rechnung.'):format(label, amount), 'Bußgeld') end
    TriggerEvent('ms_police:speeding', source, plate, speed, cam.limit, amount)
end)

CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        for id, cam in pairs(cams) do
            if cam.expires and cam.expires <= now then remove(id) end
        end
        for key, time in pairs(seen) do
            if now - time > cfg.cooldown then seen[key] = nil end
        end
    end
end)
