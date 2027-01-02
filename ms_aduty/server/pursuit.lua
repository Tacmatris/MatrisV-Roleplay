-- Anhalten per Sirene. Läuft komplett auf dem Server: weder der Admin noch der Spieler kann melden,
-- was nicht stimmt.

Pursuit = {}

local STEP = 250            -- Millisekunden zwischen zwei Prüfungen
local STILL_SPEED = 1.0     -- Meter pro Sekunde, darunter steht jemand
local STILL_TIME = 1500     -- so lange muss der Spieler stehen
local SIREN_GRACE = 1500    -- so lange darf die Sirene aus sein, z.B. beim Umschalten der Töne
local CARS = { automobile = true, bike = true }

local P, T = Config.Pursuit, Config.Texts
local stops = {}            -- [Spieler] = { admin, deadline, still, sirenOff }
local candidates = {}       -- [Admin] = { target, time }
local cooldown = {}         -- [Spieler] = Zeitpunkt, ab dem er wieder angehalten werden kann

local function hash(model)
    return model & 0xFFFFFFFF -- je nach Funktion kommt der Wert mit oder ohne Vorzeichen
end

local models = {}
for _, vehicle in ipairs(Config.Vehicles) do
    if vehicle.pursuit then models[hash(joaat(vehicle.model))] = true end
end

-- Fahrzeug, das der Spieler gerade selbst fährt
local function drivenVehicle(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle == 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then return nil end
    return vehicle
end

local function pursuitVehicle(admin)
    if not Duty.Has(admin) then return nil end
    local vehicle = drivenVehicle(admin)
    if not vehicle or not models[hash(GetEntityModel(vehicle))] then return nil end
    local siren = IsVehicleSirenOn(vehicle)
    return (siren == true or siren == 1) and vehicle or nil
end

local function speedOf(src)
    local ped = GetPlayerPed(src)
    local vehicle = GetVehiclePedIsIn(ped, false)
    return GetEntitySpeed(vehicle ~= 0 and vehicle or ped)
end

local function forward(entity)
    local heading = math.rad(GetEntityHeading(entity))
    return -math.sin(heading), math.cos(heading)
end

-- Der nächste Fahrer vor dem Admin, der in dieselbe Richtung fährt
local function findTarget(admin, vehicle)
    local from, fx, fy = GetEntityCoords(vehicle), forward(vehicle)
    local bucket = GetPlayerRoutingBucket(admin)
    local best, bestDistance

    for _, id in ipairs(GetPlayers()) do
        local target = tonumber(id)
        local other = target ~= admin and not Duty.Has(target) and not Freeze.Has(target) and drivenVehicle(target)
        if other and CARS[GetVehicleType(other)] and GetPlayerRoutingBucket(target) == bucket then
            local to = GetEntityCoords(other)
            local dx, dy = to.x - from.x, to.y - from.y
            local distance = math.sqrt(dx * dx + dy * dy)
            if distance > 0.1 and distance <= P.range and math.abs(to.z - from.z) < 6.0 then
                local tx, ty = forward(other)
                local ahead = (dx * fx + dy * fy) / distance > 0.87 -- höchstens 30 Grad neben der Fahrtrichtung
                local sameWay = tx * fx + ty * fy > 0.5
                if ahead and sameWay and (not best or distance < bestDistance) then
                    best, bestDistance = target, distance
                end
            end
        end
    end
    return best
end

local function startStop(admin, target, now)
    stops[target] = { admin = admin, deadline = now + P.seconds * 1000, still = 0, sirenOff = 0 }
    TriggerClientEvent('ms_aduty:stop', target, P.seconds)
    Notify(admin, T.admin_stop:format(PlayerLabel(target), P.seconds))
end

local function endStop(target, now, reason)
    local stop = stops[target]
    stops[target] = nil
    cooldown[target] = now + P.cooldown * 1000
    TriggerClientEvent('ms_aduty:stopEnd', target, reason)
    return stop.admin
end

local function checkAdmin(admin, now)
    local vehicle = pursuitVehicle(admin)
    local target = vehicle and findTarget(admin, vehicle)
    if not target or stops[target] or now < (cooldown[target] or 0) or speedOf(target) * 3.6 < P.minSpeed then
        candidates[admin] = nil
        return
    end

    local candidate = candidates[admin]
    if not candidate or candidate.target ~= target then
        candidates[admin] = { target = target, since = now }
    elseif now - candidate.since >= P.behind * 1000 then
        candidates[admin] = nil
        startStop(admin, target, now)
    end
end

local function checkStop(target, stop, now)
    stop.sirenOff = pursuitVehicle(stop.admin) and 0 or stop.sirenOff + STEP
    if stop.sirenOff >= SIREN_GRACE then
        endStop(target, now, 'cancelled')
        return
    end

    local still = speedOf(target) < STILL_SPEED
    stop.still = still and stop.still + STEP or 0
    if stop.still >= STILL_TIME or still and now >= stop.deadline then
        Notify(endStop(target, now, 'stopped'), T.admin_stopped:format(PlayerLabel(target)))
    elseif now >= stop.deadline then
        Freeze.Set(endStop(target, now, 'frozen'), target)
    end
end

function Pursuit.Has(src)
    return stops[src] ~= nil
end

function Pursuit.Forget(target)
    if stops[target] then endStop(target, GetGameTimer(), 'frozen') end
end

function Pursuit.Tick(now)
    for target, stop in pairs(stops) do checkStop(target, stop, now) end
    for admin in pairs(Duty.Players()) do checkAdmin(admin, now) end
end

CreateThread(function()
    while true do
        Wait(STEP)
        if next(Duty.Players()) or next(stops) then
            -- Ein Spieler kann mitten in der Prüfung den Server verlassen, das darf die Schleife nicht beenden
            local ok, err = pcall(Pursuit.Tick, GetGameTimer())
            if not ok then print(('[ms_aduty] Anhalten: %s'):format(err)) end
        end
    end
end)

Duty.OnEnd(function(admin)
    candidates[admin] = nil
end)

AddEventHandler('playerDropped', function()
    stops[source], cooldown[source] = nil, nil
end)
