-- Echte Unfälle: schweren Aufprall erkennen, melden und die eingeklemmte Person im Auto festhalten
local cfg = Config.Crash
local report = cfg.report and cfg.report.enabled and cfg.report or cfg      -- ab diesem Tempo meldet der Client, der Server entscheidet
local minSpeed, minDrop = math.min(cfg.minSpeed, report.minSpeed), math.min(cfg.minDrop, report.minDrop)
local trapped, free = false, false
local NO_CAR = { [13] = true, [14] = true, [15] = true, [16] = true, [21] = true }     -- Fahrrad, Boot, Helikopter, Flugzeug, Zug

-- Tempo der letzten 250 ms. Bremsen schafft nie so viel auf einen Schlag, ein Teleport nimmt dem Auto kein Blech.
CreateThread(function()
    local samples, vehicle = {}, nil
    local function send(peak, slowest)
        if DoesEntityExist(vehicle) and NetworkGetEntityIsNetworked(vehicle) then
            TriggerServerEvent('ms_firejob:crash', NetworkGetNetworkIdFromEntity(vehicle), peak - slowest, peak)
        end
    end
    while cfg.enabled or report ~= cfg do
        if not cache.vehicle or trapped or NO_CAR[GetVehicleClass(cache.vehicle)] then
            -- Vom Motorrad geschleudert
            if not cache.vehicle and vehicle and #samples > 0 and DoesEntityExist(vehicle) and GetVehicleClass(vehicle) == 8 and HasEntityCollidedWithAnything(vehicle) then
                local peak = 0
                for _, s in ipairs(samples) do peak = math.max(peak, s[1]) end
                if peak >= minSpeed then send(peak, 0) end
            end
            samples, vehicle = {}, nil
            Wait(500)
        else
            if vehicle ~= cache.vehicle then samples, vehicle = {}, cache.vehicle end
            local speed, body = GetEntitySpeed(vehicle) * 3.6, GetVehicleBodyHealth(vehicle)
            local peak, health = 0, body
            for _, s in ipairs(samples) do peak, health = math.max(peak, s[1]), math.max(health, s[2]) end
            local drop = peak - speed
            if peak >= minSpeed and drop >= minDrop and (health - body > 10 or HasEntityCollidedWithAnything(vehicle)) then
                -- Der Aufprall dauert mehrere Bilder: kurz abwarten, wie langsam das Fahrzeug wird
                for _ = 1, 4 do
                    Wait(50)
                    if DoesEntityExist(vehicle) then speed = math.min(speed, GetEntitySpeed(vehicle) * 3.6) end
                end
                samples = {}
                send(peak, speed)
            else
                samples[#samples + 1] = { speed, body }
                if #samples > 5 then table.remove(samples, 1) end
            end
            Wait(50)
        end
    end
end)

local function hint()
    FW.hint('crash', trapped and (free and '**Du bist eingeklemmt**  \n[X] Dich selbst befreien' or '**Du bist eingeklemmt**  \nDie Feuerwehr ist alarmiert. Ruhig bleiben!') or nil)
end

RegisterNetEvent('ms_firejob:crash:free', function(state)
    free = state
    hint()
end)

RegisterNetEvent('ms_firejob:crash:trapped', function(state, how)
    if state == trapped then return end
    trapped, free = state, false
    hint()
    if not state then
        if how == 'rescued' then FW.notify('success', 'Du bist frei! Lass dich vom Rettungsdienst durchsehen.') end
        return
    end
    ShakeGameplayCam('MEDIUM_EXPLOSION_SHAKE', 0.4)
    Hud.sound('cough')
    CreateThread(function()
        local vehicle, nextLook = cache.vehicle, 0
        while trapped do
            Wait(0)
            for _, control in ipairs({ 59, 63, 64, 71, 72, 73, 75, 76 }) do DisableControlAction(0, control, true) end     -- Lenken, Gas, Bremse, Aussteigen, Handbremse
            if IsDisabledControlJustPressed(0, 73) and free then FW.request('crash', 'escape') end
            if vehicle and GetGameTimer() > nextLook and DoesEntityExist(vehicle) then
                nextLook = GetGameTimer() + 1000
                if cache.seat == -1 then
                    SetVehicleEngineOn(vehicle, false, true, true)
                    -- Der Aufprall allein soll das Auto nicht in Brand setzen, da käme niemand mehr heraus
                    if GetVehicleEngineHealth(vehicle) < 100.0 then SetVehicleEngineHealth(vehicle, 100.0) end
                    if GetVehiclePetrolTankHealth(vehicle) < 700.0 then SetVehiclePetrolTankHealth(vehicle, 700.0) end
                end
                if IsEntityOnFire(vehicle) or GetEntitySubmergedLevel(vehicle) > 0.6 then FW.request('crash', 'escape', true) end
            end
        end
    end)
end)

-- Wer selbst nicht festklemmt, fährt mit eingeklemmten Mitfahrern nicht weiter
CreateThread(function()
    while cfg.enabled do
        Wait(1000)
        local vehicle = cache.vehicle
        if vehicle and cache.seat == -1 and not trapped and Entity(vehicle).state.ms_firejob_trapped then SetVehicleEngineOn(vehicle, false, true, true) end
    end
end)
