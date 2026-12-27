-- https://dsc.gg/tiluja

-- Standard GTA Auspuff-Flamme (Anti-Lag) und der blaue GTA Nitro-Effekt (/flames)
local POP_ASSET, POP_EFFECT     = 'core', 'veh_backfire'
local NITRO_ASSET, NITRO_EFFECT = 'veh_xs_vehicle_mods', 'veh_nitrous'

local flameColors = {}
for _, color in ipairs(Config.FlameColors) do flameColors[color.key] = color end

-- exhaust, exhaust_2 ... exhaust_32 sind die GTA Namen, der Rest kommt bei Addon-Autos vor
local EXHAUST_BONES = { 'exhaust' }
for i = 2, 32 do EXHAUST_BONES[i] = ('exhaust_%d'):format(i) end
for _, name in ipairs({ 'exhaust_1', 'exhaust1', 'exhaust2', 'exhaust_l', 'exhaust_r', 'exhaust_left', 'exhaust_right' }) do
    EXHAUST_BONES[#EXHAUST_BONES + 1] = name
end

-- Fahrzeug, das der Spieler gerade selbst faehrt
local current = { veh = 0, plate = nil, chip = nil, answered = false }

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------

local function notify(text)
    SetNotificationTextEntry('STRING')
    AddTextComponentString(text)
    DrawNotification(false, false)
end

local function drawHudText(text)
    SetTextFont(6)
    SetTextScale(0.7, 0.7)
    SetTextColour(0, 255, 85, 255)
    SetTextEntry('STRING')
    AddTextComponentString(text)
    DrawText(0.92, 0.88)
end

-- Fahrzeug, in dem der Spieler Fahrer ist, sonst 0
local function getDrivenVehicle()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then return veh end
    return 0
end

local function vehicleFromNetId(netId)
    if not netId or not NetworkDoesNetworkIdExist(netId) then return 0 end
    local veh = NetToVeh(netId)
    return DoesEntityExist(veh) and veh or 0
end

---------------------------------------------------------------------
-- Auspuff suchen
--
-- Alles in Fahrzeug-Koordinaten: x = rechts, y = vorne, z = oben.
-- Ein Rohr ist { x, y, z, pitch, heading, source }, heading 0 = Flamme nach hinten.
---------------------------------------------------------------------

-- Heckflaeche des Autos auf Hoehe (x, z) suchen: Strahl von hinten nach vorne gegen die Karosserie
local function findRearSurface(veh, x, z, min)
    local from = GetOffsetFromEntityInWorldCoords(veh, x, min.y - 0.5, z)
    local to   = GetOffsetFromEntityInWorldCoords(veh, x, min.y + 1.0, z)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 2, 0, 4)
    local _, hit, pos, _, entity = GetShapeTestResult(ray)
    if (hit == true or hit == 1) and entity == veh then
        return GetOffsetFromEntityGivenWorldCoords(veh, pos.x, pos.y, pos.z).y
    end
end

-- Richtung, in die der Bone die Flamme ausstossen wuerde (seine Rueckseite)
local function getBoneDirection(veh, bone, world, pos)
    local rot = GetEntityBoneRotation(veh, bone)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local tip = GetOffsetFromEntityGivenWorldCoords(veh,
        world.x + math.sin(rz) * math.cos(rx),
        world.y - math.cos(rz) * math.cos(rx),
        world.z - math.sin(rx))
    return tip.x - pos.x, tip.y - pos.y, tip.z - pos.z
end

-- Position und Richtung eines Auspuff-Bones pruefen und bei schlecht gebauten Addon-Autos korrigieren.
-- Liefert nil, wenn der Bone unbrauchbar ist (z.B. unbenutzt in der Fahrzeugmitte).
local function readExhaustBone(veh, bone, min, max)
    local world = GetWorldPositionOfEntityBone(veh, bone)
    local pos = GetOffsetFromEntityGivenWorldCoords(veh, world.x, world.y, world.z)
    local x, y, z = pos.x, pos.y, pos.z
    local length, height = max.y - min.y, max.z - min.z
    local halfWidth = (max.x - min.x) / 2

    -- deutlich ausserhalb des Autos
    if x < min.x - 0.4 or x > max.x + 0.4 or y < min.y - 0.4 or y > max.y + 0.4
        or z < min.z - 0.4 or z > max.z + 0.6 then return end

    local atRear = y < min.y + length * 0.25
    local atSide = math.abs(x) > halfWidth * 0.6
    local relZ = (z - min.z) / height

    -- mitten im Auto
    if not atRear and math.abs(x) < halfWidth * 0.5 and relZ > 0.1 and relZ < 0.85 then return end

    local dx, dy, dz = getBoneDirection(veh, bone, world, pos)
    local pitch, heading = 0.0, 0.0
    local outward = dx * (x < 0 and -1 or 1)

    if dz > 0.5 and relZ > 0.5 then
        pitch, heading = -90.0, 0.0                              -- Rohr nach oben (LKW, Hot Rod)
    elseif atSide and outward > 0.3 and dy < 0.3 and math.abs(dz) < 0.5 then
        heading = math.deg(math.atan(dx, -dy))                   -- schraeg oder seitlich nach aussen
    elseif not atRear and atSide then
        heading = x < 0 and -90.0 or 90.0                        -- Sidepipe mit falsch gedrehtem Bone
    end
    -- sonst: gerade nach hinten, auch wenn der Bone nach vorne, unten oder innen zeigt

    -- Sitzt das Rohr im Stossfaenger oder schwebt es hinter dem Auto, an die Heckflaeche setzen
    if atRear and pitch == 0.0 and math.abs(heading) < 45.0 then
        local surface = findRearSurface(veh, x, z, min)
        if surface and math.abs(surface - y) > 0.05 and math.abs(surface - y) < 0.6 then
            y = surface
        elseif y < min.y - 0.1 then
            y = min.y
        end
    end

    return { x = x, y = y, z = z, pitch = pitch, heading = heading, source = 'Bone' }
end

-- Kein brauchbarer Bone: Unterkante der Heckschuerze abtasten
local function guessExhausts(veh, min, max)
    local height = max.z - min.z
    local sides = GetVehicleClass(veh) == 8 and { 0.0 } or { min.x * 0.55, max.x * 0.55 }
    local found = {}

    for i, x in ipairs(sides) do
        local y, z = min.y + 0.05, min.z + height * 0.25
        for step = 0, 6 do
            local testZ = min.z + height * (0.15 + step * 0.05)
            local surface = findRearSurface(veh, x, testZ, min)
            if surface then
                y, z = surface, testZ
                break
            end
        end
        found[i] = { x = x, y = y, z = z, pitch = 0.0, heading = 0.0, source = 'Heck' }
    end
    return found
end

local function searchExhausts(veh)
    local model = GetEntityModel(veh)

    for name, pipes in pairs(Config.ExhaustOverrides) do
        if GetHashKey(name) == model then
            local found = {}
            for i, p in ipairs(pipes) do
                found[i] = { x = p.x, y = p.y, z = p.z, pitch = p.pitch or 0.0, heading = p.heading or 0.0, source = 'Config' }
            end
            return found
        end
    end

    local min, max = GetModelDimensions(model)
    local found = {}

    for _, name in ipairs(EXHAUST_BONES) do
        local bone = GetEntityBoneIndexByName(veh, name)
        local pipe = bone ~= -1 and readExhaustBone(veh, bone, min, max)

        if pipe then
            -- Manche Autos haben mehrere Bones an derselben Stelle
            for _, other in ipairs(found) do
                if math.abs(other.x - pipe.x) + math.abs(other.y - pipe.y) + math.abs(other.z - pipe.z) < 0.03 then
                    pipe = nil
                    break
                end
            end
            found[#found + 1] = pipe
        end
    end

    return #found > 0 and found or guessExhausts(veh, min, max)
end

local exhaustCache = {} -- [veh] = { model, pipes }

local function findExhausts(veh)
    local model = GetEntityModel(veh)
    local cached = exhaustCache[veh]
    if not cached or cached.model ~= model then
        cached = { model = model, pipes = searchExhausts(veh) }
        exhaustCache[veh] = cached
    end
    return cached.pipes
end

CreateThread(function()
    while true do
        Wait(30000)
        for veh in pairs(exhaustCache) do
            if not DoesEntityExist(veh) then exhaustCache[veh] = nil end
        end
    end
end)

---------------------------------------------------------------------
-- Dauerflamme (/flames): brennt durchgehend, bis sie abgestellt wird
---------------------------------------------------------------------

local burning = {} -- [veh] = { color = Eintrag aus Config.FlameColors oder nil, handles }

local function loadPtfx(asset)
    if HasNamedPtfxAssetLoaded(asset) then return true end
    RequestNamedPtfxAsset(asset)
    local tries = 0
    while not HasNamedPtfxAssetLoaded(asset) and tries < 100 do
        tries = tries + 1
        Wait(20)
    end
    return HasNamedPtfxAssetLoaded(asset)
end

local function startLoop(veh, pipe, asset, name, scale, farClip)
    UseParticleFxAssetNextCall(asset)
    local fx = StartParticleFxLoopedOnEntity(name, veh, pipe.x, pipe.y, pipe.z,
        pipe.pitch, 0.0, pipe.heading, scale, false, false, false)
    SetParticleFxLoopedFarClipDist(fx, farClip)
    return fx
end

local function drawFlameLight(veh, pipes, color)
    local light = Config.BigFlame.light
    if not light.enabled then return end

    local x, y, z = 0.0, 0.0, 0.0
    for _, p in ipairs(pipes) do x, y, z = x + p.x, y + p.y, z + p.z end

    local n = #pipes
    local pos = GetOffsetFromEntityInWorldCoords(veh, x / n, y / n - 0.3, z / n)
    DrawLightWithRange(pos.x, pos.y, pos.z, color.r, color.g, color.b, light.range, light.intensity)
end

-- Feuergeraeusch: Lautstaerke nach Entfernung, Richtung nach Kamera
local function updateFlameSound(veh, volume)
    local cam, pos = GetGameplayCamCoord(), GetEntityCoords(veh)
    local dx, dy, dz = pos.x - cam.x, pos.y - cam.y, pos.z - cam.z
    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
    local near = math.max(0.0, 1.0 - dist / Config.FlameSoundRange)
    local sfx = (tonumber(GetProfileSetting(300)) or 10) / 10   -- SFX-Regler aus den GTA Einstellungen
    if IsPauseMenuActive() then sfx = 0.0 end

    local yaw = math.rad(GetGameplayCamRot(2).z)
    local side = (dx * math.cos(yaw) + dy * math.sin(yaw)) / math.max(dist, 1.0)

    SendNUIMessage({ action = 'flame', id = veh, volume = volume * near * near * sfx, pan = math.max(-1.0, math.min(1.0, side)) * 0.7 })
end

local function stopNitro(flame)
    for i, fx in pairs(flame.handles) do
        if DoesParticleFxLoopedExist(fx) then StopParticleFxLooped(fx, false) end
        flame.handles[i] = nil
    end
end

local function drawNitro(veh, flame, pipes, scale, farClip)
    for i, pipe in ipairs(pipes) do
        local fx = flame.handles[i]
        if not fx or not DoesParticleFxLoopedExist(fx) then
            fx = startLoop(veh, pipe, NITRO_ASSET, NITRO_EFFECT, scale, farClip)
            flame.handles[i] = fx
        end
        SetParticleFxLoopedScale(fx, scale)
    end
end

local function runFlame(veh, flame)
    local cfg = Config.BigFlame
    if not loadPtfx(NITRO_ASSET) then print('[AntiLag] Nitro-Partikel konnte nicht geladen werden') end

    local pipes = DoesEntityExist(veh) and findExhausts(veh) or {}
    local color = flame.color
    local scale, nextSound = 0.0, 0

    while color and DoesEntityExist(veh) do
        -- Groesse weich anpassen, statt die Flamme neu zu starten
        scale = scale + ((flame.color and cfg.scale or 0.0) - scale) * math.min(1.0, GetFrameTime() * 12.0)
        if not flame.color and scale < 0.1 then break end
        color = flame.color or color -- beim Ausgehen in der letzten Farbe ausbrennen

        if color.nitro and HasNamedPtfxAssetLoaded(NITRO_ASSET) then
            drawNitro(veh, flame, pipes, scale, cfg.farClip)
        else
            stopNitro(flame)
            DrawColorFlame(veh, pipes, color, scale, cfg.farClip)
        end

        local now = GetGameTimer()
        if flame.color then
            drawFlameLight(veh, pipes, color)
            if now >= nextSound then
                nextSound = now + 50
                updateFlameSound(veh, cfg.volume)
            end
        elseif nextSound > 0 then
            nextSound = 0
            SendNUIMessage({ action = 'flameStop', id = veh })
        end

        Wait(0)
    end

    stopNitro(flame)
    SendNUIMessage({ action = 'flameStop', id = veh })
    burning[veh] = nil
end

-- Flamme an einem Fahrzeug anstellen, umfaerben (colorKey) oder abstellen (nil / false).
-- Eine brennende Flamme wird nie neu gestartet.
local function setFlame(veh, colorKey)
    local color = colorKey and flameColors[colorKey] or nil
    local flame = burning[veh]
    if flame then
        flame.color = color
    elseif color then
        flame = { color = color, handles = {} }
        burning[veh] = flame
        CreateThread(function() runFlame(veh, flame) end)
    end
end

-- Flammen anderer Spieler: der Server schreibt die Farbe an das Fahrzeug, jeder Client zeichnet sie selbst
AddStateBagChangeHandler('antilagFlame', nil, function(bagName, _, value)
    local veh = GetEntityFromStateBagName(bagName)
    if veh ~= 0 and veh ~= getDrivenVehicle() then setFlame(veh, value) end
end)

-- Zusaetzlich regelmaessig abgleichen, damit auch Spieler die Flamme sehen, die erst spaeter in die Naehe kommen
CreateThread(function()
    while true do
        Wait(1000)
        local own = getDrivenVehicle()
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if veh ~= own and NetworkGetEntityIsNetworked(veh) then
                local value = Entity(veh).state.antilagFlame
                if value or burning[veh] then setFlame(veh, value) end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, flame in pairs(burning) do
        for _, fx in pairs(flame.handles) do RemoveParticleFx(fx, false) end
    end
end)

---------------------------------------------------------------------
-- Antilag-Knall
---------------------------------------------------------------------

CreateThread(function()
    -- Begrenzt versuchen, damit der Thread nicht endlos haengt, falls eine Bank nicht existiert
    for _, bank in ipairs({ 'DLC_HEISTS_BIOLAB_FINALE_SOUNDS', 'DLC_AW_F1_TURBO_SOUNDS' }) do
        local tries = 0
        while not RequestScriptAudioBank(bank, false) and tries < 50 do
            tries = tries + 1
            Wait(100)
        end
    end
end)

-- Knall mit der eigenen Anti-Lag Flamme (Standard GTA Auspuff-Flamme)
local function playPop(veh)
    CreateThread(function()
        if loadPtfx(POP_ASSET) and DoesEntityExist(veh) then
            for _, pipe in ipairs(findExhausts(veh)) do
                -- beendet nur den Emitter, der Flammenstoss brennt sichtbar aus
                StopParticleFxLooped(startLoop(veh, pipe, POP_ASSET, POP_EFFECT, Config.PopFlame.scale, Config.PopFlame.farClip), true)
            end
        end

        for _ = 1, math.random(Config.SoundBursts.min, Config.SoundBursts.max) do
            if not DoesEntityExist(veh) then return end
            PlaySoundFromEntity(-1, 'BACKFIRE', veh, 'DLC_HEISTS_BIOLAB_FINALE_SOUNDS', false, 0)
            if math.random() < 0.5 then
                PlaySoundFromEntity(-1, 'ENGINE_REV', veh, 'DLC_AW_F1_TURBO_SOUNDS', false, 0)
            end
            Wait(math.random(25, 70))
        end
    end)
end

RegisterNetEvent('antilag:popEffect', function(netId)
    local veh = vehicleFromNetId(netId)
    if veh ~= 0 then playPop(veh) end
end)

-- Vom Fahrer ausgeloest: lokal sofort abspielen, der Server verteilt es an Spieler in der Naehe
local function firePop(veh)
    playPop(veh)

    if Config.ExplosionSound then
        -- Die Explosion synchronisiert GTA selbst, deshalb darf sie nur der Fahrer ausloesen
        local pipe = findExhausts(veh)[1]
        local pos = GetOffsetFromEntityInWorldCoords(veh, pipe.x, pipe.y, pipe.z)
        AddExplosion(pos.x, pos.y, pos.z, Config.ExplosionType, 0.0, true, true, 0.0, true)
    end

    TriggerServerEvent('antilag:pop')
end

---------------------------------------------------------------------
-- Chip-Status des eigenen Fahrzeugs
---------------------------------------------------------------------

RegisterNetEvent('antilag:state', function(netId, chip)
    if current.veh == 0 or vehicleFromNetId(netId) ~= current.veh then return end
    current.chip = chip or nil
    current.answered = true
end)

RegisterNetEvent('antilag:notify', notify)

CreateThread(function()
    while true do
        local veh = getDrivenVehicle()
        local plate = veh ~= 0 and GetVehicleNumberPlateText(veh) or nil

        if veh ~= current.veh or plate ~= current.plate then
            if veh ~= current.veh and veh ~= 0 then setFlame(veh, nil) end
            current = { veh = veh, plate = plate, chip = nil, answered = false }
        end

        -- Wird wiederholt, bis der Server antwortet (frisch gespawnte Autos kennt er oft erst etwas spaeter)
        if veh ~= 0 and not current.answered then
            TriggerServerEvent('antilag:requestState')
        end

        Wait(500)
    end
end)

---------------------------------------------------------------------
-- Ausloesung
---------------------------------------------------------------------

CreateThread(function()
    local nextPop, hudUntil = 0, 0
    local flameVeh, active, lastOn, nextSync = 0, false, 0, 0 -- active = Farbe der brennenden Flamme oder false

    -- Flamme lokal setzen und dem Server melden. Solange sie brennt, wird das jede Sekunde bestaetigt,
    -- sonst stellt der Server sie ab (Absturz, Verbindungsabbruch).
    local function apply(veh, color, now)
        if color ~= active then
            setFlame(veh, color)
        elseif not active or now < nextSync then
            return
        end
        flameVeh, active, nextSync = veh, color, now + 1000
        TriggerServerEvent('antilag:flame', color ~= false)
    end

    while true do
        local chip, veh = current.chip, current.veh
        local now = GetGameTimer()
        local sleep = 250

        if chip and (chip.antilag or chip.flames) and getDrivenVehicle() == veh and GetIsVehicleEngineRunning(veh) then
            sleep = 0
            if active and flameVeh ~= veh then apply(flameVeh, false, now) end

            local rpm  = GetVehicleCurrentRpm(veh) * Config.MaxRpm
            local gas  = IsControlPressed(0, 71)
            local back = IsControlPressed(0, 72)

            -- Antilag knallt, solange man vom Gas ist und die Drehzahl hoch genug ist
            local antilag = chip.antilag and not gas and not back and rpm >= chip.antilagRpm
            -- Flames brennen den ganzen Rev ueber, von der eingestellten Drehzahl bis sie wieder abfaellt
            local flamesFrom = chip.flamesRpm - (active and Config.RpmHysteresis or 0)
            if chip.flames and rpm >= flamesFrom and (Config.BigFlame.onThrottle or not gas) then lastOn = now end

            local burn = chip.flames and lastOn > 0 and now - lastOn <= Config.BigFlame.hold
            if not burn then lastOn = 0 end
            apply(veh, burn and chip.flameColor or false, now)

            if antilag then
                hudUntil = now + 100
                if now >= nextPop then
                    nextPop = now + math.random(Config.PopInterval.min, Config.PopInterval.max)
                    firePop(veh)
                end
            end

            if Config.ShowHud and now < hudUntil then drawHudText('Anti-Lag') end
        elseif active then
            lastOn = 0
            apply(flameVeh, false, now)
        end

        Wait(sleep)
    end
end)

---------------------------------------------------------------------
-- Items (ox_inventory ruft diese Exports auf)
---------------------------------------------------------------------

local function requireDriver()
    if getDrivenVehicle() ~= 0 then return true end
    notify('~r~Du musst als Fahrer im Fahrzeug sitzen!')
    return false
end

exports('installanti', function()
    if requireDriver() then TriggerServerEvent('antilag:install') end
end)

exports('remanti', function()
    if requireDriver() then TriggerServerEvent('antilag:remove') end
end)

---------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------

RegisterCommand('antilag', function()
    if requireDriver() then TriggerServerEvent('antilag:toggle', 'antilag') end
end, false)

RegisterCommand('flames', function()
    if requireDriver() then TriggerServerEvent('antilag:toggle', 'flames') end
end, false)

RegisterCommand('antilagconfig', function()
    if not requireDriver() then return end

    local chip = current.chip
    if not chip then return notify('~r~Kein Anti-Lag Chip verbaut!~s~ Du brauchst das Item und musst es in dieses Fahrzeug einbauen.') end

    local netId = NetworkGetNetworkIdFromEntity(current.veh)
    local range = Config.Rpm
    local colors = {}
    for i, color in ipairs(Config.FlameColors) do colors[i] = { value = color.key, label = color.label } end

    local result = lib.inputDialog('Anti-Lag Chip', {
        { type = 'slider', label = 'Anti-Lag ab Drehzahl (U/min)', default = chip.antilagRpm, min = range.min, max = range.max, step = range.step },
        { type = 'slider', label = 'Flames ab Drehzahl (U/min)', default = chip.flamesRpm, min = range.min, max = range.max, step = range.step },
        { type = 'checkbox', label = 'Anti-Lag aktiv', checked = chip.antilag },
        { type = 'select', label = 'Farbe der Flames', options = colors, default = chip.flameColor, required = true, clearable = false }
    })
    if not result then return end

    TriggerServerEvent('antilag:configure', netId, {
        antilagRpm = result[1],
        flamesRpm  = result[2],
        antilag    = result[3] == true,
        flameColor = result[4]
    })
end, false)

if Config.Debug then
    RegisterCommand('auspuffcheck', function()
        local veh = GetVehiclePedIsIn(PlayerPedId(), false)
        if veh == 0 then return notify('~r~Du musst in einem Fahrzeug sitzen!') end

        exhaustCache[veh] = nil
        local pipes = findExhausts(veh)
        for i, p in ipairs(pipes) do
            print(('[AntiLag] Rohr %d (%s): x = %.2f, y = %.2f, z = %.2f, heading = %.0f'):format(i, p.source, p.x, p.y, p.z, p.heading))
        end
        notify(('%d Rohre gefunden, Werte stehen in F8'):format(#pipes))

        local stopAt = GetGameTimer() + 20000
        while GetGameTimer() < stopAt and DoesEntityExist(veh) do
            for _, p in ipairs(pipes) do
                local pos = GetOffsetFromEntityInWorldCoords(veh, p.x, p.y, p.z)
                DrawMarker(28, pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.07, 0.07, 0.07,
                    255, 0, 0, 180, false, false, 2, false, nil, nil, false)
            end
            Wait(0)
        end
    end, false)
end

TriggerEvent('chat:addSuggestion', '/antilag', 'Anti-Lag ein- oder ausschalten (Chip benoetigt)')
TriggerEvent('chat:addSuggestion', '/flames', 'Auspuff-Flammen ein- oder ausschalten (Chip benoetigt)')
TriggerEvent('chat:addSuggestion', '/antilagconfig', 'Drehzahlen und Flammenfarbe einstellen (Chip benoetigt)')

-- https://dsc.gg/tiluja
