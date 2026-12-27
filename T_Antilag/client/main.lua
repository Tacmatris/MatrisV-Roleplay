-- https://dsc.gg/tiluja

-- Standard GTA Auspuff-Flamme, einmalig beim Zuenden
local IGNITE_ASSET  = 'core'
local IGNITE_EFFECT = 'veh_backfire'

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
-- Flammen: ein durchgehender Effekt pro Rohr, der brennt bis er abgestellt wird
---------------------------------------------------------------------

local LEVEL_OFF, LEVEL_SMALL, LEVEL_BIG = 0, 1, 2
local burning = {} -- [veh] = { level, handles }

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

local function drawFlameLight(veh, pipes)
    local light = Config.BigFlame.light
    if not light.enabled then return end

    local x, y, z = 0.0, 0.0, 0.0
    for _, p in ipairs(pipes) do x, y, z = x + p.x, y + p.y, z + p.z end

    local n = #pipes
    local pos = GetOffsetFromEntityInWorldCoords(veh, x / n, y / n - 0.3, z / n)
    DrawLightWithRange(pos.x, pos.y, pos.z, light.r, light.g, light.b, light.range, light.intensity)
end

-- Flammenwerfer-Geraeusch: Lautstaerke nach Entfernung, Richtung nach Kamera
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

local function runFlame(veh, flame)
    local effect = Config.FlameEffect
    if not loadPtfx(effect.asset) or not loadPtfx(IGNITE_ASSET) then
        burning[veh] = nil
        print(('[AntiLag] Partikel %s konnte nicht geladen werden'):format(effect.asset))
        return
    end

    local pipes = DoesEntityExist(veh) and findExhausts(veh) or {}
    local scale, nextSound = 0.0, 0

    -- Zuendung: einmal die Standard GTA Flamme, danach brennt nur noch die Dauerflamme
    if flame.level > LEVEL_OFF then
        for _, pipe in ipairs(pipes) do
            StopParticleFxLooped(startLoop(veh, pipe, IGNITE_ASSET, IGNITE_EFFECT, 1.8, 150.0), true)
        end
    end

    while DoesEntityExist(veh) do
        local cfg = flame.level == LEVEL_BIG and Config.BigFlame or Config.PopFlame
        local target = flame.level > LEVEL_OFF and cfg.scale or 0.0

        -- Groesse weich anpassen, statt den Effekt neu zu starten
        scale = scale + (target - scale) * math.min(1.0, GetFrameTime() * 12.0)
        if flame.level == LEVEL_OFF and scale < 0.1 then break end

        for i, pipe in ipairs(pipes) do
            local fx = flame.handles[i]
            if not fx or not DoesParticleFxLoopedExist(fx) then
                fx = startLoop(veh, pipe, effect.asset, effect.name, scale, cfg.farClip)
                if effect.tint then
                    SetParticleFxLoopedColour(fx, effect.tint.r, effect.tint.g, effect.tint.b, false)
                end
                flame.handles[i] = fx
            end
            SetParticleFxLoopedScale(fx, scale)
            SetParticleFxLoopedFarClipDist(fx, cfg.farClip)
        end

        if flame.level == LEVEL_BIG then drawFlameLight(veh, pipes) end

        local now = GetGameTimer()
        if flame.level > LEVEL_OFF and now >= nextSound then
            nextSound = now + 50
            updateFlameSound(veh, cfg.volume)
        elseif flame.level == LEVEL_OFF and nextSound > 0 then
            nextSound = 0
            SendNUIMessage({ action = 'flameStop', id = veh })
        end

        Wait(0)
    end

    for _, fx in pairs(flame.handles) do
        if DoesParticleFxLoopedExist(fx) then StopParticleFxLooped(fx, false) end
    end
    SendNUIMessage({ action = 'flameStop', id = veh })
    burning[veh] = nil
end

-- Flamme an einem Fahrzeug an-, um- oder abstellen. Eine brennende Flamme wird nie neu gestartet.
local function setFlame(veh, level)
    local flame = burning[veh]
    if flame then
        flame.level = level
    elseif level > LEVEL_OFF then
        flame = { level = level, handles = {} }
        burning[veh] = flame
        CreateThread(function() runFlame(veh, flame) end)
    end
end

-- Flammen anderer Spieler: der Server schreibt die Stufe an das Fahrzeug, auch spaeter dazukommende Spieler sehen sie
AddStateBagChangeHandler('antilagFlame', nil, function(bagName, _, value)
    local tries = 0
    local veh = GetEntityFromStateBagName(bagName)
    while veh == 0 and tries < 50 do
        tries = tries + 1
        Wait(50)
        veh = GetEntityFromStateBagName(bagName)
    end
    if veh == 0 or veh == getDrivenVehicle() then return end
    -- nach dem Warten den aktuellen Wert nehmen, value kann schon veraltet sein
    if tries > 0 then value = Entity(veh).state.antilagFlame end
    setFlame(veh, tonumber(value) or LEVEL_OFF)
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

local function playPop(veh)
    CreateThread(function()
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
            if veh ~= current.veh and veh ~= 0 then setFlame(veh, LEVEL_OFF) end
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
    local flameVeh, level, lastWanted, nextSync = 0, LEVEL_OFF, 0, 0

    -- Stufe lokal setzen und dem Server melden. Solange es brennt, wird sie jede Sekunde bestaetigt,
    -- sonst stellt der Server die Flamme ab (Absturz, Verbindungsabbruch).
    local function apply(veh, newLevel, now)
        if newLevel ~= level then
            setFlame(veh, newLevel)
        elseif level == LEVEL_OFF or now < nextSync then
            return
        end
        flameVeh, level, nextSync = veh, newLevel, now + 1000
        TriggerServerEvent('antilag:flame', newLevel)
    end

    while true do
        local chip, veh = current.chip, current.veh
        local now = GetGameTimer()
        local sleep = 250

        if chip and (chip.antilag or chip.flames) and getDrivenVehicle() == veh and GetIsVehicleEngineRunning(veh) then
            sleep = 0
            if level > LEVEL_OFF and flameVeh ~= veh then apply(flameVeh, LEVEL_OFF, now) end

            local rpm  = GetVehicleCurrentRpm(veh) * Config.MaxRpm
            local gas  = IsControlPressed(0, 71)
            local back = IsControlPressed(0, 72)

            -- Antilag knallt, solange man vom Gas ist und die Drehzahl hoch genug ist
            local antilag = chip.antilag and not gas and not back and rpm >= chip.antilagRpm
            -- Flames brennen den ganzen Rev ueber, von der eingestellten Drehzahl bis sie wieder abfaellt
            local flamesFrom = chip.flamesRpm - (level == LEVEL_BIG and Config.RpmHysteresis or 0)
            local flames = chip.flames and rpm >= flamesFrom and (Config.BigFlame.onThrottle or not gas)

            local wanted = flames and LEVEL_BIG or antilag and LEVEL_SMALL or LEVEL_OFF
            local hold = level == LEVEL_BIG and Config.BigFlame.hold or Config.PopFlame.hold

            if wanted >= level then
                lastWanted = now
                apply(veh, wanted, now)
            elseif now - lastWanted >= hold or (level == LEVEL_BIG and not chip.flames) or (level == LEVEL_SMALL and not chip.antilag) then
                lastWanted = now
                apply(veh, wanted, now)
            else
                apply(veh, level, now)
            end

            if antilag then
                hudUntil = now + 100
                if now >= nextPop then
                    nextPop = now + math.random(Config.PopInterval.min, Config.PopInterval.max)
                    firePop(veh)
                end
            end

            if Config.ShowHud and now < hudUntil then drawHudText('Anti-Lag') end
        elseif level > LEVEL_OFF then
            apply(flameVeh, LEVEL_OFF, now)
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
    if not chip then return notify('~r~In diesem Fahrzeug ist kein Anti-Lag Chip verbaut!') end

    local netId = NetworkGetNetworkIdFromEntity(current.veh)
    local range = Config.Rpm

    local result = lib.inputDialog('Anti-Lag Chip', {
        { type = 'slider', label = 'Anti-Lag ab Drehzahl (U/min)', default = chip.antilagRpm, min = range.min, max = range.max, step = range.step },
        { type = 'slider', label = 'Flames ab Drehzahl (U/min)', default = chip.flamesRpm, min = range.min, max = range.max, step = range.step },
        { type = 'checkbox', label = 'Anti-Lag aktiv', checked = chip.antilag },
        { type = 'checkbox', label = 'Flames aktiv', checked = chip.flames }
    })
    if not result then return end

    TriggerServerEvent('antilag:configure', netId, {
        antilagRpm = result[1],
        flamesRpm  = result[2],
        antilag    = result[3] == true,
        flames     = result[4] == true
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
TriggerEvent('chat:addSuggestion', '/flames', 'Lange Auspuff-Flammen ein- oder ausschalten (Chip benoetigt)')
TriggerEvent('chat:addSuggestion', '/antilagconfig', 'Drehzahl fuer Anti-Lag und Flames einstellen (Chip benoetigt)')

-- https://dsc.gg/tiluja
