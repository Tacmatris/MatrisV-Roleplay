-- Straße: Blitzer, Maut und Rennen. Der Client misst, der Server prüft und bucht.
local cameras, gates = {}, {}

RegisterNetEvent('matrisv_tablet:street', function(c, g)
    cameras, gates = {}, {}
    for i, p in ipairs(c) do cameras[i] = vector3(p.x, p.y, p.z) end
    for i, p in ipairs(g) do gates[i] = vector3(p.x, p.y, p.z) end
end)
CreateThread(function() Wait(2000) TriggerServerEvent('matrisv_tablet:hello') end)
RegisterNetEvent('esx:playerLoaded', function() TriggerServerEvent('matrisv_tablet:hello') end)

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local inside = {}
local function pass(list, name, pos, veh)
    local nearest = math.huge
    for i, p in ipairs(list) do
        local d, key = flat(pos, p), name .. i
        if d < nearest then nearest = d end
        -- Die Höhe zählt mit, sonst blitzt es unter Brücken
        if d < 22.0 and math.abs(pos.z - p.z) < 14.0 then
            if not inside[key] then
                inside[key] = true
                if name == 'camera' then
                    local code = GetDisplayNameFromVehicleModel(GetEntityModel(veh))
                    local label = GetLabelText(code)
                    TriggerServerEvent('matrisv_tablet:camera', i, math.floor(GetEntitySpeed(veh) * 3.6 + 0.5), label ~= 'NULL' and label or code)
                else TriggerServerEvent('matrisv_tablet:toll', i) end
            end
        elseif d > 60.0 then inside[key] = nil end
    end
    return nearest
end

CreateThread(function()
    while true do
        local wait, ped = 1500, PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and (#cameras > 0 or #gates > 0) then
            local pos = GetEntityCoords(veh)
            local d = math.min(pass(cameras, 'camera', pos, veh), pass(gates, 'toll', pos, veh))
            -- Bei 300 km/h sind es 83 Meter je Sekunde: nah am Blitzer öfter nachsehen
            wait = d < 150.0 and 60 or d < 600.0 and 500 or 1500
        end
        Wait(wait)
    end
end)

RegisterNetEvent('matrisv_tablet:flash', function()
    PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
    local till = GetGameTimer() + 220
    while GetGameTimer() < till do
        DrawRect(0.5, 0.5, 1.0, 1.0, 255, 255, 255, math.floor((till - GetGameTimer()) / 220 * 190))
        Wait(0)
    end
end)

-- Rennen ----------------------------------------------------------------------
local race

local function text(s, x, y, scale)
    SetTextFont(4) SetTextScale(scale, scale) SetTextCentre(true) SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(s)
    EndTextCommandDisplayText(x, y)
end

local function stopRace()
    if race and race.blip then RemoveBlip(race.blip) end
    race = nil
end

local function aim(r)
    if r.blip then RemoveBlip(r.blip) end
    local p = r.pts[r.next % #r.pts + 1]
    r.blip = AddBlipForCoord(p[1] + 0.0, p[2] + 0.0, 0.0)
    SetBlipColour(r.blip, 5)
    SetBlipRoute(r.blip, true)
    r.z = nil
end

RegisterNetEvent('matrisv_tablet:race', function(r)
    stopRace()
    r.next, race = 1, r
    Tablet.close()
    aim(r)
    CreateThread(function()
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        FreezeEntityPosition(veh, true)
        for n = 3, 1, -1 do
            PlaySoundFrontend(-1, '3_2_1', 'HUD_MINI_GAME_SOUNDSET', true)
            local till = GetGameTimer() + 1000
            while GetGameTimer() < till do text(tostring(n), 0.5, 0.35, 2.4) Wait(0) end
        end
        FreezeEntityPosition(veh, false)
        PlaySoundFrontend(-1, 'GO', 'HUD_MINI_GAME_SOUNDSET', true)
        local began, out = GetGameTimer(), nil
        while race == r do
            local pos, p = GetEntityCoords(PlayerPedId()), r.pts[r.next % #r.pts + 1]
            local goal = vector3(p[1] + 0.0, p[2] + 0.0, pos.z)
            local d, last = flat(pos, goal), r.next == r.total
            if not r.z and d < 180.0 then
                local ok, z = GetGroundZFor_3dCoord(goal.x, goal.y, pos.z + 60.0, false)
                if ok then r.z = z end
            end
            if d < 400.0 then DrawMarker(1, goal.x, goal.y, (r.z or pos.z) - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 24.0, 24.0, 7.0, last and 255 or 240, last and 255 or 200, last and 255 or 60, 110, false, false, 2, false, nil, nil, false) end
            if d < 15.0 then
                TriggerServerEvent('matrisv_tablet:raceCheck', r.id, r.next)
                PlaySoundFrontend(-1, last and 'RACE_PLACED' or 'CHECKPOINT_NORMAL', 'HUD_MINI_GAME_SOUNDSET', true)
                if last then break end
                r.next = r.next + 1
                aim(r)
            end
            -- 30 Sekunden ohne Fahrzeug gilt als Aufgabe
            if IsPedInAnyVehicle(PlayerPedId(), false) then out = nil
            else
                out = out or GetGameTimer() + 30000
                text(('Zurück ins Fahrzeug: %d'):format(math.ceil((out - GetGameTimer()) / 1000)), 0.5, 0.3, 0.7)
                if GetGameTimer() > out then TriggerServerEvent('matrisv_tablet:raceQuit', r.id) ESX.ShowNotification('Du hast das Rennen aufgegeben.') break end
            end
            local sec = (GetGameTimer() - began) / 1000
            text(('Runde %d/%d   Punkt %d/%d   %d:%04.1f'):format((r.next - 1) // #r.pts + 1, r.laps, r.next, r.total, math.floor(sec / 60), sec % 60), 0.5, 0.9, 0.55)
            Wait(0)
        end
        if race == r then stopRace() end
    end)
end)

RegisterNetEvent('matrisv_tablet:raceStop', function(place, starters)
    stopRace()
    ESX.ShowNotification(place and ('Im Ziel: Platz %d von %d.'):format(place, starters) or 'Das Rennen ist vorbei.')
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() or not race then return end
    FreezeEntityPosition(GetVehiclePedIsIn(PlayerPedId(), false), false)
    stopRace()
end)
