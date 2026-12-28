-- Jeder Client stellt die Bänder selbst auf (keine Netzwerk-Objekte) und prüft nur Fahrzeuge,
-- über die er die Kontrolle hat. So platzt der Reifen beim Fahrer sofort und ohne Verzögerung.
local cfg = Config.Spikes
local model = joaat(cfg.model)
local strips = {}   -- [id] = { point, parts = { Objekt, ... }, zones = { Zone, ... }, grounded }

local WHEELS = {
    { 'wheel_lf', 0 }, { 'wheel_rf', 1 }, { 'wheel_lm1', 2 }, { 'wheel_rm1', 3 }, { 'wheel_lr', 4 }, { 'wheel_rr', 5 },
}

local function deleteParts(strip)
    for _, object in ipairs(strip.parts) do DeleteEntity(object) end
    for _, zone in ipairs(strip.zones) do exports.ox_target:removeZone(zone, true) end
    strip.parts, strip.zones, strip.grounded = {}, {}, false
end

local function pickup(id)
    if Police.progress('Nagelband einrollen', cfg.pickupTime, { dict = 'pickup_object', clip = 'pickup_low', flag = 1 }) then
        if not lib.callback.await('ms_police:spikes:pickup', false, id) then
            Police.notify('error', 'Das Nagelband lässt sich nicht einrollen.')
        end
    end
end

-- Weit weg fehlt noch die Kollision der Straße, dann klappt es erst beim Näherkommen
local function settle(strip)
    local done = true
    for _, object in ipairs(strip.parts) do
        SetEntityCollision(object, true, true)
        if not PlaceObjectOnGroundProperly(object) then done = false end
        SetEntityCollision(object, false, true)
        FreezeEntityPosition(object, true)
    end
    strip.grounded = done
end

local function createParts(strip, data)
    if not Police.model(model) or not pcall(lib.requestAnimDict, 'p_ld_stinger_s', 10000) then return end
    if strips[data.id] ~= strip or not strip.inside or #strip.parts > 0 then return end

    local min, max = GetModelDimensions(model)
    local size, centre = max - min, (min + max) / 2
    local alongX = size.x > size.y              -- die lange Seite zeigt vom Beamten weg
    local length = alongX and size.x or size.y
    local rad = math.rad(data.heading)
    local forward = vec3(-math.sin(rad), math.cos(rad), 0.0)
    local heading = alongX and data.heading + 90.0 or data.heading
    local offset = alongX and centre.x or centre.y

    for i = 1, cfg.segments do
        local pos = data.coords + forward * (cfg.gap + length * (i - 0.5) - offset)
        local object = CreateObjectNoOffset(model, pos.x, pos.y, pos.z - 0.98, false, false, false)
        SetEntityHeading(object, heading)
        PlayEntityAnim(object, 'p_stinger_s_idle_deployed', 'p_ld_stinger_s', 1000.0, true, true, false, 0.0, 0)
        strip.parts[i] = object
        -- Zone statt Objekt: Das Band hat keine Kollision, an der ox_target es erkennen könnte
        strip.zones[i] = exports.ox_target:addSphereZone({
            coords = data.coords + forward * (cfg.gap + length * (i - 0.5)) - vec3(0.0, 0.0, 0.9),
            radius = math.max(length / 2, 1.0),
            options = {
                {
                    name = 'ms_police_spikes',
                    icon = 'fa-solid fa-road-spikes',
                    label = 'Nagelband einrollen',
                    distance = 3.0,
                    canInteract = function() return not cfg.policeOnly or Police.isOfficer() end,
                    onSelect = function() pickup(data.id) end,
                },
            },
        })
    end
    settle(strip)
    SetModelAsNoLongerNeeded(model)
end

local function add(data)
    if strips[data.id] then return end
    local strip = { parts = {}, zones = {} }
    strips[data.id] = strip
    strip.point = lib.points.new({ coords = data.coords, distance = 150.0 })
    -- Eigener Thread: Ein Fehler oder langes Laden würde sonst alle Punkte des Scripts anhalten
    function strip.point:onEnter()
        strip.inside = true
        CreateThread(function() createParts(strip, data) end)
    end
    function strip.point:onExit()
        strip.inside = false
        deleteParts(strip)
    end
end

local function remove(id)
    local strip = strips[id]
    if not strip then return end
    strips[id] = nil
    strip.point:remove()
    deleteParts(strip)
end

RegisterNetEvent('ms_police:spikes:add', add)
RegisterNetEvent('ms_police:spikes:remove', remove)

RegisterNetEvent('ms_police:spikes:deploy', function()
    if cache.vehicle or lib.progressActive() then return end
    if IsPedSwimming(cache.ped) or IsPedFalling(cache.ped) then return end
    if Police.progress('Nagelband auslegen', cfg.deployTime, { dict = 'anim@narcotics@trash', clip = 'drop_front', flag = 49 }) then
        if not lib.callback.await('ms_police:spikes:place', false) then
            Police.notify('error', 'Hier kannst du kein Nagelband auslegen.')
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Reifen
-- ---------------------------------------------------------------------------
local tracked = {}   -- [Fahrzeug] = { [Rad] = letzte Position }
local boxMin, boxMax

-- Beide Positionen in das Koordinatensystem des Bandes drehen und prüfen, ob das Rad darüber gefahren ist
local function crossed(object, from, to)
    -- Ein gerade eingerolltes Band liefert (0,0,0), das läge mitten im Band
    if not DoesEntityExist(object) then return false end
    local a = GetOffsetFromEntityGivenWorldCoords(object, from.x, from.y, from.z)
    local b = GetOffsetFromEntityGivenWorldCoords(object, to.x, to.y, to.z)
    if math.min(a.z, b.z) > 1.2 or math.max(a.z, b.z) < -0.6 then return false end
    return Util.segmentHitsBox(a.x, a.y, b.x, b.y, boxMin.x - 0.1, boxMin.y - 0.1, boxMax.x + 0.1, boxMax.y + 0.1)
end

local function checkVehicle(vehicle, parts)
    local wheels = tracked[vehicle] or {}
    tracked[vehicle] = wheels
    for _, wheel in ipairs(WHEELS) do
        local bone = GetEntityBoneIndexByName(vehicle, wheel[1])
        if bone ~= -1 then
            local pos = GetWorldPositionOfEntityBone(vehicle, bone)
            local before = wheels[wheel[2]] or pos
            wheels[wheel[2]] = pos
            if #(pos - before) < 15.0 and not IsVehicleTyreBurst(vehicle, wheel[2], false) then
                for _, object in ipairs(parts) do
                    if crossed(object, before, pos) then
                        SetVehicleTyreBurst(vehicle, wheel[2], cfg.onRim, 1000.0)
                        break
                    end
                end
            end
        end
    end
end

local function nearParts()
    local list = {}
    for _, strip in pairs(strips) do
        if #strip.parts > 0 and not strip.grounded then settle(strip) end
        for _, object in ipairs(strip.parts) do list[#list + 1] = object end
    end
    return list
end

local function relevantVehicles(parts)
    local list = {}
    if cache.vehicle and cache.seat == -1 then list[1] = cache.vehicle end
    if cfg.affectNpcs then
        for _, vehicle in ipairs(GetGamePool('CVehicle')) do
            local driver = GetPedInVehicleSeat(vehicle, -1)
            if vehicle ~= cache.vehicle and driver ~= 0 and not IsPedAPlayer(driver) and NetworkHasControlOfEntity(vehicle)
                and #(GetEntityCoords(vehicle) - GetEntityCoords(parts[1])) < 40.0 then
                list[#list + 1] = vehicle
            end
        end
    end
    return list
end

CreateThread(function()
    for _, data in ipairs(lib.callback.await('ms_police:spikes:list', false) or {}) do add(data) end

    while true do
        local parts = nearParts()
        if #parts == 0 then
            tracked = {}
            Wait(500)
        else
            boxMin, boxMax = GetModelDimensions(model)
            local vehicles = relevantVehicles(parts)
            local known = {}
            for _, vehicle in ipairs(vehicles) do known[vehicle] = tracked[vehicle] end
            tracked = known

            local refresh = GetGameTimer() + 400
            while GetGameTimer() < refresh do
                for _, vehicle in ipairs(vehicles) do
                    if DoesEntityExist(vehicle) then checkVehicle(vehicle, parts) end
                end
                Wait(#vehicles > 0 and 0 or 200)
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, strip in pairs(strips) do
        for _, object in ipairs(strip.parts) do DeleteEntity(object) end
    end
end)
