-- Blendgranate. Der Werfer berechnet den Flug und meldet, wo sie liegt. Der Server prüft Ort und Zeit.
local cfg = Config.Flashbang
local thrown, nextId = {}, 0   -- [Spieler] = { id, start, coords, bucket, flying }

local function send(entry, name, ...)
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local coords = GetPlayerRoutingBucket(id) == entry.bucket and Police.coords(id)
        if coords and #(coords - entry.coords) < 150.0 then TriggerClientEvent(name, id, ...) end
    end
end

ESX.RegisterUsableItem(cfg.item, function(source)
    if not Police.officer(source, cfg.jobs) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
    local coords, ped = Police.coords(source)
    if not coords or GetVehiclePedIsIn(ped, false) ~= 0 then return Police.notify(source, 'error', 'Aus dem Fahrzeug geht das nicht.') end
    local now = GetGameTimer()
    if thrown[source] and now - thrown[source].start < cfg.fuse + 3000 then return end
    if not exports.ox_inventory:RemoveItem(source, cfg.item, 1) then return end
    nextId = nextId + 1
    thrown[source] = { id = nextId, start = now, coords = coords, bucket = GetPlayerRoutingBucket(source) }
    TriggerClientEvent('ms_police:flashbang:throw', source, nextId)
end)

-- Konnte nicht werfen (schwimmt, fällt, ist beschäftigt): Item zurück
RegisterNetEvent('ms_police:flashbang:cancel', function(id)
    local entry = thrown[source]
    if not entry or entry.id ~= id or entry.flying then return end
    thrown[source] = nil
    exports.ox_inventory:AddItem(source, cfg.item, 1)
end)

RegisterNetEvent('ms_police:flashbang:fly', function(id, from, velocity)
    local entry = thrown[source]
    if not entry or entry.id ~= id or entry.flying or type(from) ~= 'vector3' or type(velocity) ~= 'vector3' then return end
    if not (#(from - entry.coords) < 6.0 and #velocity < cfg.speed + 6.0) then return end
    entry.flying = GetGameTimer()
    send(entry, 'ms_police:flashbang:fly', id, from, velocity)
end)

RegisterNetEvent('ms_police:flashbang:land', function(id, coords)
    local entry = thrown[source]
    if not entry or entry.id ~= id or not entry.flying or type(coords) ~= 'vector3' then return end
    if GetGameTimer() - entry.flying < cfg.fuse - 500 or not (#(coords - entry.coords) < 60.0) then return end
    thrown[source] = nil
    send(entry, 'ms_police:flashbang:bang', id, coords)
end)

AddEventHandler('playerDropped', function()
    thrown[source] = nil
end)

-- ---------------------------------------------------------------------------
-- Tür-Kamera: Bild und Steuerung laufen beim Beamten, hier wird nur die Berechtigung geprüft
-- ---------------------------------------------------------------------------
ESX.RegisterUsableItem(Config.DoorCam.item, function(source)
    if not Police.officer(source, Config.DoorCam.jobs) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
    TriggerClientEvent('ms_police:doorcam', source)
end)
