local MAX_PLACE_DISTANCE = 4.0

local lastPlaced = {}
local nextId = 0

---Ruft cb(playerId, ped) für alle Spieler im angegebenen Routing Bucket auf.
local function forPlayersInBucket(bucket, cb)
    for _, id in ipairs(GetPlayers()) do
        local playerId = tonumber(id)

        if GetPlayerRoutingBucket(id) == bucket then
            cb(playerId, GetPlayerPed(id))
        end
    end
end

local function explode(id, name, coords, bucket, owner)
    local receivers = {}
    local executor, nearest

    -- Der Spieler, der am nächsten dran ist, löst die Explosion aus.
    -- So klappt es auch, wenn der Besitzer weggefahren ist oder den Server verlassen hat.
    forPlayersInBucket(bucket, function(playerId, ped)
        receivers[playerId] = true

        if ped ~= 0 then
            local distance = #(GetEntityCoords(ped) - coords)

            if not nearest or distance < nearest then
                executor, nearest = playerId, distance
            end
        end
    end)

    for _, playerId in ipairs(GetPlayers()) do
        playerId = tonumber(playerId)

        if receivers[playerId] then
            TriggerClientEvent('matris_feuerwerk:explode', playerId, id, name, coords,
                playerId == executor, playerId == owner)
        else
            TriggerClientEvent('matris_feuerwerk:removed', playerId, id)
        end
    end
end

lib.callback.register('matris_feuerwerk:place', function(source, name, coords)
    if type(name) ~= 'string' or not Config.Boeller[name] or type(coords) ~= 'vector3' then return false end
    if not ESX.GetPlayerFromId(source) then return false end

    local ped = GetPlayerPed(source)
    if ped == 0 or GetVehiclePedIsIn(ped, false) ~= 0 then return false end

    -- "not (x <= y)" fängt auch NaN-Koordinaten ab
    if not (#(GetEntityCoords(ped) - coords) <= MAX_PLACE_DISTANCE) then return false end

    -- Schneller als das Emote kann niemand platzieren (Schutz vor Event-Spam)
    local now = GetGameTimer()
    if lastPlaced[source] and now - lastPlaced[source] < Config.PlaceTime * 0.8 then return false end

    if not exports.ox_inventory:RemoveItem(source, name, 1) then return false end

    lastPlaced[source] = now
    nextId = nextId + 1

    local id = nextId
    local bucket = GetPlayerRoutingBucket(source)

    forPlayersInBucket(bucket, function(playerId)
        TriggerClientEvent('matris_feuerwerk:placed', playerId, id, name, coords)
    end)

    SetTimeout(Config.FuseTime, function()
        explode(id, name, coords, bucket, source)
    end)

    return true
end)

AddEventHandler('playerDropped', function()
    lastPlaced[source] = nil
end)
