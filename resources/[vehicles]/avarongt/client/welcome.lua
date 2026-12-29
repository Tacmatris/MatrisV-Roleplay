-- Welcome Lights: Aufdimmen + Lichtlauf von innen nach aussen, optional mit Emissive-Segmenten.
-- Jeder Client erkennt Aufschliessen/Motorstart selbst (beides wird von GTA synchronisiert),
-- es gibt also keinen Netzwerkverkehr und jedes Schluesselsystem funktioniert.
local W = Config.Welcome
if not W.enabled then return end

local function isLocked(veh)
    local s = GetVehicleDoorLockStatus(veh)
    return s >= 2 and s ~= 8
end

local function setSegments(veh, lit)
    for i, id in ipairs(W.segments) do
        if DoesExtraExist(veh, id) and (IsVehicleExtraTurnedOn(veh, id) ~= false) ~= (i <= lit) then
            SetVehicleExtra(veh, id, i > lit)
        end
    end
end

local function smooth(t) return t * t * (3.0 - 2.0 * t) end

local function sweepLight(veh, path, t, power)
    local p = path.from + (path.to - path.from) * t
    for _, side in ipairs({ -1.0, 1.0 }) do
        local w = GetOffsetFromEntityInWorldCoords(veh, p.x * side, p.y, p.z)
        DrawLightWithRange(w.x, w.y, w.z, path.color[1], path.color[2], path.color[3], W.range, power)
    end
end

local function play(veh, data)
    data.welcomeAt = GetGameTimer()
    CreateThread(function()
        SetVehicleAutoRepairDisabled(veh, true)
        SetVehicleLights(veh, 2)
        while DoesEntityExist(veh) and Avaron.tracked[veh] do
            local t = (GetGameTimer() - data.welcomeAt) / W.durationMs
            if t >= 1.0 then break end
            local wipe = smooth(math.min(1.0, t / 0.6))          -- 0..60 %: Lauf nach aussen
            local mult = t < 0.6 and wipe * W.peak               -- danach auf Normalwert abklingen
                or W.peak + (1.0 - W.peak) * smooth((t - 0.6) / 0.4)
            SetVehicleLightMultiplier(veh, mult)
            setSegments(veh, math.floor(wipe * #W.segments + 0.001))
            local power = W.intensity * math.sin(math.pi * math.min(1.0, t * 1.1))
            for _, path in ipairs(W.sweep) do sweepLight(veh, path, wipe, power) end
            Wait(0)
        end
        if DoesEntityExist(veh) then
            setSegments(veh, 0)
            SetVehicleLightMultiplier(veh, 1.0)
            SetVehicleLights(veh, 0)
        end
        data.welcomePlaying = false
    end)
end

Avaron.on('track', function(veh, data)
    data.locked, data.engine = isLocked(veh), GetIsVehicleEngineRunning(veh)
    data.welcomeAt = -W.cooldownMs
    SetVehicleAutoRepairDisabled(veh, true)
    setSegments(veh, 0) -- Segmente leuchten nur waehrend der Sequenz
end)

CreateThread(function()
    while true do
        local pos, any = GetEntityCoords(PlayerPedId()), false
        for veh, data in pairs(Avaron.tracked) do
            if DoesEntityExist(veh) and data.locked ~= nil then
                any = true
                local locked, engine = isLocked(veh), GetIsVehicleEngineRunning(veh)
                local trigger = (W.onUnlock and data.locked and not locked)
                    or (W.onEngineStart and engine and not data.engine)
                data.locked, data.engine = locked, engine
                if trigger and not data.welcomePlaying
                    and GetGameTimer() - data.welcomeAt >= W.cooldownMs
                    and #(GetEntityCoords(veh) - pos) < W.distance then
                    data.welcomePlaying = true
                    play(veh, data)
                end
            end
        end
        Wait(any and 250 or 1000)
    end
end)
