-- Taschenlampe in der Hand = Spuren sehen und mit [E] sichern
local cfg = Config.Evidence
local traces = {}
local holding, collecting = false, false
local session            -- der laufende Durchgang, damit nie zwei gleichzeitig arbeiten

local LOOK = {
    casing = { colour = { 255, 196, 60 }, text = 'Patronenhülsen', action = 'Hülsen sichern' },
    bullet = { colour = { 235, 235, 235 }, text = 'Einschussloch', action = 'Projektil sichern' },
    blood = { colour = { 210, 25, 25 }, text = 'Blutspur', action = 'Blutprobe nehmen' },
    shoe = { colour = { 190, 150, 90 }, text = 'Schuhabdruck', action = 'Schuhabdruck gipsen' },
    tyre = { colour = { 150, 150, 160 }, text = 'Reifenspur', action = 'Reifenspur gipsen' },
    print = { colour = { 70, 200, 255 }, text = 'Fingerabdruck', action = 'Fingerabdruck sichern' },
}
local BONES = { [-1] = 'handle_dside_f', [0] = 'handle_pside_f', [1] = 'handle_dside_r', [2] = 'handle_pside_r', boot = 'boot' }
local FALLBACK = { [-1] = vec3(-1.0, 0.3, 0.2), [0] = vec3(1.0, 0.3, 0.2), [1] = vec3(-1.0, -0.6, 0.2), [2] = vec3(1.0, -0.6, 0.2) }

local function groundZ(coords)
    local found, z = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z + 0.3, false)
    return found and coords.z - z < 3.0 and z or coords.z - 0.95
end

local grounds = {}   -- Höhe des Bodens je Spur, einmal berechnet

-- An Wand, Tür oder Gegenstand statt am Boden
local function raised(trace)
    return trace.type == 'bullet' or trace.type == 'print' and not trace.ground
end

local function position(trace)
    if trace.net then
        if not NetworkDoesEntityExistWithNetworkId(trace.net) then return nil end
        local vehicle = NetworkGetEntityFromNetworkId(trace.net)
        if vehicle == 0 then return nil end
        if trace.offset then return GetOffsetFromEntityInWorldCoords(vehicle, trace.offset.x, trace.offset.y, trace.offset.z) end
        local bone = BONES[trace.seat] and GetEntityBoneIndexByName(vehicle, BONES[trace.seat]) or -1
        if bone ~= -1 then return GetWorldPositionOfEntityBone(vehicle, bone) end
        local offset = FALLBACK[trace.seat]
        if trace.seat == 'boot' then
            local min = GetModelDimensions(GetEntityModel(vehicle))
            offset = vec3(0.0, min.y, 0.3)
        end
        offset = offset or vec3(0.0, 0.0, 0.5)
        return GetOffsetFromEntityInWorldCoords(vehicle, offset.x, offset.y, offset.z)
    end
    if raised(trace) then return trace.coords end
    if not grounds[trace.id] then grounds[trace.id] = groundZ(trace.coords) end
    return vec3(trace.coords.x, trace.coords.y, grounds[trace.id] + 0.03)
end

local function describe(trace)
    local look = LOOK[trace.type]
    if trace.type == 'casing' then return ('%d × %s'):format(trace.count, trace.ammo) end
    if trace.type == 'bullet' then return trace.count > 1 and ('%d × %s'):format(trace.count, look.text) or look.text end
    if trace.type == 'blood' then return trace.pool and 'Blutlache' or look.text end
    return trace.label and ('%s: %s'):format(look.text, trace.label) or look.text
end

local function drawText(coords, text)
    SetDrawOrigin(coords.x, coords.y, coords.z + 0.18, 0)
    SetTextScale(0.0, 0.3)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextOutline()
    SetTextColour(255, 255, 255, 220)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

-- Richtung am Boden: Schuhabdruck als Pfeil, Reifenspur als zwei Linien
local function drawTrack(trace, pos, colour, alpha)
    local rad = math.rad(trace.heading or 0.0)
    local fx, fy = -math.sin(rad), math.cos(rad)
    local z = pos.z + 0.03
    local function line(x1, y1, x2, y2) -- x = seitlich, y = nach vorn
        DrawLine(pos.x + fy * x1 + fx * y1, pos.y - fx * x1 + fy * y1, z, pos.x + fy * x2 + fx * y2, pos.y - fx * x2 + fy * y2, z,
            colour[1], colour[2], colour[3], alpha)
    end
    if trace.type == 'tyre' then
        for _, side in ipairs({ -0.8, -0.65, 0.65, 0.8 }) do line(side, -1.4, side, 1.4) end
    else
        line(0.0, -0.18, 0.0, 0.18)
        line(-0.07, 0.08, 0.0, 0.18)
        line(0.07, 0.08, 0.0, 0.18)
    end
end

local function collect(trace)
    collecting = true
    Police.hint(nil)
    local ok, message = lib.callback.await('ms_police:evidence:canCollect', false)
    if ok then
        local kneel = not raised(trace)
        local anim = kneel and { dict = 'amb@medic@standing@kneel@base', clip = 'base', flag = 1 }
            or { dict = 'anim@gangops@facility@servers@bodysearch@', clip = 'player_search', flag = 49 }
        if Police.progress(LOOK[trace.type].action, cfg.collectTime, anim) then
            local c = GetEntityCoords(cache.ped)
            local street = GetStreetNameFromHashKey((GetStreetNameAtCoord(c.x, c.y, c.z)))
            ok, message = lib.callback.await('ms_police:evidence:collect', false, trace.id, street)
            if ok then
                for i = #traces, 1, -1 do
                    if traces[i].id == trace.id then table.remove(traces, i) end
                end
            end
        else
            ok, message = false, 'Abgebrochen.'
        end
    end
    Police.notify(ok and 'success' or 'error', message, 'Spurensicherung')
    collecting = false
end

local function run()
    local own = {}
    session = own
    local function on() return holding and session == own end

    CreateThread(function()
        while on() do
            traces = lib.callback.await('ms_police:evidence:scan', false) or {}
            Wait(1200)
        end
    end)

    CreateThread(function()
        while on() do
            local nearest, nearestDistance
            if #traces > 0 and not collecting and not cache.vehicle
                and (not cfg.onlyWhileAiming or IsPlayerFreeAiming(PlayerId())) then
                local here = GetEntityCoords(cache.ped)
                for _, trace in ipairs(traces) do
                    local pos = position(trace)
                    local distance = pos and #(pos - here)
                    if distance and distance <= cfg.viewDistance then
                        local colour = LOOK[trace.type].colour
                        local size = trace.type == 'blood' and (trace.pool and 0.6 or 0.28) or trace.type == 'casing' and 0.22 or trace.type == 'bullet' and 0.05
                            or trace.type == 'shoe' and 0.2 or trace.type == 'tyre' and 0.3 or 0.1
                        local alpha = math.floor(200 * (1.0 - distance / (cfg.viewDistance * 1.3)))
                        local flat = not raised(trace)
                        DrawMarker(flat and 25 or 28, pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                            size, size, size, colour[1], colour[2], colour[3], alpha, false, false, 2, false, nil, nil, false)
                        if trace.type == 'shoe' or trace.type == 'tyre' then drawTrack(trace, pos, colour, alpha) end
                        if distance < 4.0 then drawText(pos, describe(trace)) end

                        -- Am Boden und bei hohen Einschüssen zählt der waagerechte Abstand, sonst käme man nie nah genug heran
                        local reach = (flat or trace.type == 'bullet') and math.abs(pos.z - here.z) < 2.5 and #(pos.xy - here.xy) or distance
                        if reach <= cfg.collectDistance and (not nearestDistance or reach < nearestDistance) then
                            nearest, nearestDistance = trace, reach
                        end
                    end
                end
                Police.hint(nearest and ('[E] %s'):format(LOOK[nearest.type].action) or nil)
                if nearest then
                    DisableControlAction(0, 54, true) -- E schaltet sonst die Lampe um
                    if IsControlJustPressed(0, 38) or IsDisabledControlJustPressed(0, 38) then
                        CreateThread(function() collect(nearest) end)
                        Wait(200)
                    end
                end
                Wait(0)
            else
                if not collecting then Police.hint(nil) end
                Wait(200)
            end
        end
        if session == own then
            traces, grounds, session = {}, {}, nil
            Police.hint(nil)
        end
    end)
end

local lamp = false
local function update()
    holding = lamp and Police.isOfficer()
    if holding and not session then run() end
end

AddEventHandler('ox_inventory:currentWeapon', function(weapon)
    lamp = weapon ~= nil and weapon.name == cfg.flashlight
    update()
end)

-- Auch wer mit der Lampe in der Hand den Dienst beginnt, sieht sofort etwas
AddEventHandler('ms_police:jobChanged', update)
