-- Zustand liegt in Entity-Statebags und wird vom Server gesetzt:
--   mvLights (bool) | mvHorn (0 aus, 1 Stadt, 2 Land, 3 Hupe) | mvSign ('aus' | 'stop' | 'folgen')

local tone = 1
local honking = false

local function driven()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and GetEntityModel(veh) == Config.Model and GetPedInVehicleSeat(veh, -1) == ped then
        return veh
    end
end

local function request(key, value)
    local veh = driven()
    if veh and NetworkGetEntityIsNetworked(veh) then
        TriggerServerEvent('mv_polpassat:set', NetworkGetNetworkIdFromEntity(veh), key, value)
    end
end

RegisterCommand('+mvpol_lights', function()
    local veh = driven()
    if not veh then return end
    request('mvLights', not Entity(veh).state.mvLights)
end, false)
RegisterCommand('-mvpol_lights', function() end, false)

RegisterCommand('+mvpol_horn', function()
    local veh = driven()
    if not veh then return end
    local st = Entity(veh).state
    if not st.mvLights then return end -- Martinhorn nur zusammen mit Blaulicht
    request('mvHorn', (st.mvHorn or 0) == 0 and tone or 0)
end, false)
RegisterCommand('-mvpol_horn', function() end, false)

RegisterCommand('+mvpol_tone', function()
    local veh = driven()
    if not veh then return end
    tone = tone == 1 and 2 or 1
    local current = Entity(veh).state.mvHorn or 0
    if current == 1 or current == 2 then request('mvHorn', tone) end
end, false)
RegisterCommand('-mvpol_tone', function() end, false)

RegisterKeyMapping('+mvpol_lights', 'Streifenwagen: Blaulicht', 'keyboard', Config.Keys.lights)
RegisterKeyMapping('+mvpol_horn', 'Streifenwagen: Martinhorn', 'keyboard', Config.Keys.horn)
RegisterKeyMapping('+mvpol_tone', 'Streifenwagen: Stadt-/Landhorn', 'keyboard', Config.Keys.tone)

RegisterCommand('signal', function(_, args)
    local mode = (args[1] or 'aus'):lower()
    if mode == 'aus' or Config.Extras[mode] then request('mvSign', mode) end
end, false)
TriggerEvent('chat:addSuggestion', '/signal', 'Anhaltesignal am Streifenwagen', {
    { name = 'modus', help = 'stop | folgen | aus' }
})

-- Fahrer: GTA-eigene Sirenensteuerung und Radiorad sperren, E bleibt die normale Hupe
CreateThread(function()
    while true do
        local veh = driven()
        if veh then
            DisableControlAction(0, 86, true) -- Hupe (wuerde sonst die US-Sirene schalten)
            DisableControlAction(0, 85, true) -- Radiorad auf Q
            DisableControlAction(0, 80, true) -- Kinokamera auf R
            local state = Entity(veh).state
            if IsDisabledControlJustPressed(0, 86) and (state.mvHorn or 0) == 0 then
                honking = true
                request('mvHorn', 3)
            elseif honking and not IsDisabledControlPressed(0, 86) then
                honking = false
                request('mvHorn', 0)
            end
            Wait(0)
        else
            honking = false
            Wait(400)
        end
    end
end)

local applied = {}

local function applySign(veh, sign)
    -- SetVehicleExtra repariert sonst nebenbei das Fahrzeug
    SetVehicleAutoRepairDisabled(veh, true)
    for name, extra in pairs(Config.Extras) do
        if DoesExtraExist(veh, extra) then
            SetVehicleExtra(veh, extra, sign ~= name)
        end
    end
end

-- Alle Clients: Zustand auf sichtbare Fahrzeuge anwenden und Lautstaerke an NUI geben
CreateThread(function()
    local wasPlaying = false
    while true do
        local cam = GetGameplayCamCoord()
        local sources, near = {}, false
        local seen = {}
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if GetEntityModel(veh) == Config.Model then
                near = true
                seen[veh] = true
                local st = Entity(veh).state
                local a = applied[veh]
                if not a then a = {}; applied[veh] = a end

                local lights = st.mvLights == true
                if a.lights ~= lights then
                    a.lights = lights
                    SetVehicleHasMutedSirens(veh, true)
                    SetVehicleSiren(veh, lights)
                end
                local sign = st.mvSign or 'aus'
                if a.sign ~= sign then
                    a.sign = sign
                    applySign(veh, sign)
                end

                local horn = st.mvHorn or 0
                if horn > 0 then
                    local pos = GetEntityCoords(veh)
                    local dist = #(cam - pos)
                    if dist < Config.HornRange then
                        local vol = (1.0 - dist / Config.HornRange) ^ 2 * Config.HornVolume
                        if GetVehiclePedIsIn(PlayerPedId(), false) == veh then vol = vol * 0.55 end
                        local rot = GetGameplayCamRot(2)
                        local ang = math.rad(rot.z)
                        local dx, dy = pos.x - cam.x, pos.y - cam.y
                        local side = dist > 1.0 and (dx * math.cos(ang) + dy * math.sin(ang)) / dist or 0.0
                        sources[#sources + 1] = { id = VehToNet(veh), mode = horn, vol = vol, pan = side }
                    end
                end
            end
        end
        for veh in pairs(applied) do if not seen[veh] then applied[veh] = nil end end

        if #sources > 0 or wasPlaying then
            SendNUIMessage({ type = 'horn', sources = IsPauseMenuActive() and {} or sources })
            wasPlaying = #sources > 0
        end
        Wait(#sources > 0 and 80 or near and 150 or 1000)
    end
end)

RegisterNetEvent('mv_polpassat:spawn', function()
    RequestModel(Config.Model)
    local timeout = GetGameTimer() + 15000
    while not HasModelLoaded(Config.Model) do
        if GetGameTimer() > timeout then
            return print('^1[mv_polpassat] Modell konnte nicht geladen werden (stream-Ordner pruefen).^0')
        end
        Wait(50)
    end
    local ped = PlayerPedId()
    local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 4.0, 0.0)
    local veh = CreateVehicle(Config.Model, pos.x, pos.y, pos.z, GetEntityHeading(ped), true, false)
    SetVehicleOnGroundProperly(veh)
    SetVehicleDirtLevel(veh, 0.0)
    SetVehicleNumberPlateTextIndex(veh, 0) -- weisses Schild, passt zum EU-Format am Modell
    SetVehicleNumberPlateText(veh, ('MV %d %03d'):format(math.random(1, 9), math.random(0, 999)))
    SetPedIntoVehicle(ped, veh, -1)
    SetModelAsNoLongerNeeded(Config.Model)
end)
