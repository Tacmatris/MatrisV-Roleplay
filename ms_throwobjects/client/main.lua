--[[
    ============================================================================
    prop_throw – client/main.lua
    ============================================================================
    Aufbau:
      1  Hilfsfunktionen
      2  Server-Claim, Welt-Props, Netzwerk-Kontrolle
      3  Interaktion (ox_target ODER Raycast)
      4  Aufheben
      5  Tragen (Halte-Schleife, Steuerung, Prompt, Aufladen)
      6  Ziel-Hilfe & Flugbahn-Vorschau
      7  Wurf
      8  Flug-Tracker (Luftwiderstand, Wind, Treffer, Aufprall, Glasbruch)
      9  Effekte (Sound, Partikel, Scherben) & Schadensanwendung
     10  Events, Aufräumen, Debug
]]

local Config = Config
local RESOURCE = GetCurrentResourceName()

-- ============================================================================
-- 1) HILFSFUNKTIONEN
-- ============================================================================
local sin, cos, sqrt, exp, rad, abs = math.sin, math.cos, math.sqrt, math.exp, math.rad, math.abs

local function dbg(...)
    if Config.Debug then print(('^3[%s]^7'):format(RESOURCE), ...) end
end

local function norm32(h) return h & 0xFFFFFFFF end

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function lerp(a, b, t) return a + (b - a) * t end
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end

local function vnorm(v)
    local l = #v
    if l < 0.0001 then return vector3(0.0, 0.0, 0.0) end
    return v / l
end

--- Text aus Config.Text (optional mit string.format).
local function L(key, ...)
    local s = Config.Text[key] or key
    if select('#', ...) > 0 then return s:format(...) end
    return s
end

--- Blickrichtung (Einheitsvektor) aus einer Kamera-Rotation in Grad.
local function rotToDir(rot)
    local z, x = rad(rot.z), rad(rot.x)
    local c = abs(cos(x))
    return vector3(-sin(z) * c, cos(z) * c, sin(x))
end

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, false)
end

local function loadModel(hash, timeout)
    if HasModelLoaded(hash) then return true end
    if not IsModelInCdimage(hash) then return false end
    RequestModel(hash)
    local untilT = GetGameTimer() + (timeout or 3000)
    while not HasModelLoaded(hash) do
        if GetGameTimer() > untilT then return false end
        Wait(0)
    end
    return true
end

local function loadAnim(dict, timeout)
    if not DoesAnimDictExist(dict) then return false end
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local untilT = GetGameTimer() + (timeout or 2000)
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > untilT then return false end
        Wait(0)
    end
    return true
end

local function loadPtfx(asset, timeout)
    if HasNamedPtfxAssetLoaded(asset) then return true end
    RequestNamedPtfxAsset(asset)
    local untilT = GetGameTimer() + (timeout or 1500)
    while not HasNamedPtfxAssetLoaded(asset) do
        if GetGameTimer() > untilT then return false end
        Wait(0)
    end
    return true
end

--- Spielt eine Animation aus der Config ab. Gibt false zurück, wenn sie nicht verfügbar ist.
local function playAnim(ped, a)
    if not a or not loadAnim(a.dict) then return false end
    TaskPlayAnim(ped, a.dict, a.clip, 8.0, -8.0, a.duration or -1, a.flag or 0, 0.0, false, false, false)
    return true
end

local function playSound(snd, pos)
    if not snd or not snd.name then return end
    PlaySoundFromCoord(-1, snd.name, pos.x, pos.y, pos.z, snd.set or '', false, snd.range or 0, false)
end

--- Ergebnis eines Capsule-Shape-Tests (swept). Gibt hit, endCoords, normal, entity zurück.
local function capsuleTest(from, to, radius, flags, ignore)
    local handle = StartShapeTestCapsule(from.x, from.y, from.z, to.x, to.y, to.z, radius, flags, ignore or 0, 7)
    local retval, hit, endCoords, normal, ent
    local tries = 0
    repeat
        retval, hit, endCoords, normal, ent = GetShapeTestResult(handle)
        if retval == 1 then
            tries = tries + 1
            Wait(0)
        end
    until retval ~= 1 or tries >= 3
    if retval ~= 2 then return false end
    return (hit == true or hit == 1), endCoords, normal, ent
end

local WEAPON_UNARMED = GetHashKey('WEAPON_UNARMED')

-- Vom Script lokal erzeugte Glasscherben (dürfen nicht aufgehoben werden)
local localShards = {}

-- Cache der automatisch erzeugten Definitionen: [hash] = def | false (= nicht erlaubt)
local genericCache = {}

--- Definition für ein nicht konfiguriertes Modell (Config.AnyProp), inkl. Hand-Offset aus der Bounding-Box.
local function getGenericDef(hash)
    local cached = genericCache[hash]
    if cached ~= nil then return cached or nil end
    local result = false
    if Config.AnyProp.enabled and not Config.BlacklistHashes[hash] and IsModelValid(hash) then
        local mn, mx = GetModelDimensions(hash)
        local dx, dy, dz = mx.x - mn.x, mx.y - mn.y, mx.z - mn.z
        local def = Config.ResolveDef(hash, { dx, dy, dz })
        if def then
            -- Mittelpunkt des Props in die Hand, Prop leicht vor die Finger schieben
            local center = (mn + mx) * 0.5
            local d = def.dims
            def.pos = vector3(0.06 + math.min(d[1], 0.6) * 0.35, 0.02, -0.02) - center
            def.rot = vector3(0.0, 0.0, 0.0)
            result = def
        end
    end
    genericCache[hash] = result
    return result or nil
end

local function getDef(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    if GetEntityType(entity) ~= 3 or localShards[entity] then return nil end
    local hash = norm32(GetEntityModel(entity))
    local def = Config.PropsByHash[hash]
    if def then return def end
    def = getGenericDef(hash)
    if not def then return nil end
    if Config.AnyProp.ignoreDoors then
        local c = GetEntityCoords(entity)
        local isDoor = DoorSystemFindExistingDoor(c.x, c.y, c.z, hash)
        if isDoor == true or isDoor == 1 then return nil end
    end
    return def
end

--- Darf der Ped gerade mit Props interagieren?
local function pedCanInteract(ped)
    if IsEntityDead(ped) or IsPedDeadOrDying(ped, true) then return false end
    if IsPedInAnyVehicle(ped, true) or GetVehiclePedIsTryingToEnter(ped) ~= 0 then return false end
    if IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedJumping(ped) or IsPedSwimming(ped) then return false end
    if IsPedClimbing(ped) or IsPedGettingUp(ped) or IsPedCuffed(ped) then return false end
    return true
end

-- ============================================================================
-- Zustand
-- ============================================================================
local State = {
    busy = false,          -- Aufhebe-Sequenz läuft
    holding = false,       -- Prop in der Hand
    throwing = false,      -- Wurf-Sequenz läuft
    entity = 0, netId = 0, def = nil, ours = false,
    attachPos = nil, attachRot = nil,
    readyAt = 0,           -- ab diesem Zeitpunkt ist die Steuerung aktiv (nach der Aufhebe-Animation)
    charging = false, chargeStart = 0, aiming = false,
    cooldownUntil = 0,
    activeMode = nil,      -- 'ox_target' | 'raycast'
}

-- Vorwärtsdeklarationen (Reihenfolge der Definitionen)
local startPickup, releaseHeld, performThrow, beginHold
local windAccelerationRef   -- = windAcceleration (Abschnitt 6), wird von der Script-Flugbahn genutzt

-- ============================================================================
-- 2) SERVER-CLAIM, WELT-PROPS, NETZWERK-KONTROLLE
-- ============================================================================
local pendingClaims, claimCounter = {}, 0

RegisterNetEvent('propthrow:client:claimResult', function(reqId, ok, reason)
    local pr = pendingClaims[reqId]
    if pr then
        pendingClaims[reqId] = nil
        pr:resolve({ ok = ok, reason = reason })
    end
end)

--- Fragt den Server, ob dieses Prop aufgehoben werden darf. Muss in einem Thread laufen.
local function claim(payload)
    claimCounter = claimCounter + 1
    local id = claimCounter
    local pr = promise.new()
    pendingClaims[id] = pr
    TriggerServerEvent('propthrow:server:claim', id, payload)
    SetTimeout(Config.Pickup.claimTimeoutMs, function()
        if pendingClaims[id] then
            pendingClaims[id] = nil
            pr:resolve({ ok = false, reason = 'timeout' })
        end
    end)
    local res = Citizen.Await(pr)
    return res.ok, res.reason
end

local function releaseClaim(netId)
    TriggerServerEvent('propthrow:server:release', netId or 0, 'abort')
end

--- Fordert die Netzwerk-Kontrolle an und wartet mit Timeout.
local function requestControl(entity, timeout)
    if not DoesEntityExist(entity) then return false end
    if NetworkHasControlOfEntity(entity) then return true end
    local untilT = GetGameTimer() + (timeout or Config.Pickup.controlTimeoutMs)
    NetworkRequestControlOfEntity(entity)
    while not NetworkHasControlOfEntity(entity) do
        if GetGameTimer() > untilT or not DoesEntityExist(entity) then return false end
        NetworkRequestControlOfEntity(entity)
        Wait(0)
    end
    return true
end

-- Lokal ausgeblendete Welt-Props (für RemoveModelHide beim Wiederherstellen / Resource-Stop)
local hiddenLocal = {}

--- Entfernt das lokale (nicht vernetzte) Original-Objekt an dieser Stelle. Nötig, weil das reine
--- Modell-Ausblenden bei prozedural erzeugten Props (ng_proc_*) nicht greift. Vernetzte Objekte
--- (z. B. ein dort abgelegtes Ersatz-Prop) bleiben unangetastet.
local function purgeLocalObject(h)
    local radius = Config.WorldProps.hideRadius + 0.25
    for _ = 1, 4 do
        local obj = GetClosestObjectOfType(h.x, h.y, h.z, radius, h.hash, false, false, false)
        if obj == 0 or NetworkGetEntityIsNetworked(obj) then return end
        SetEntityAsMissionEntity(obj, true, true)
        DeleteEntity(obj)
        if DoesEntityExist(obj) then   -- ließ sich nicht löschen: unsichtbar + ohne Kollision
            SetEntityVisible(obj, false, false)
            SetEntityCollision(obj, false, false)
            return
        end
    end
end

local function hideWorldModel(hash, x, y, z)
    CreateModelHideExcludingScriptObjects(x, y, z, Config.WorldProps.hideRadius, hash, true)
    local h = { hash = hash, x = x, y = y, z = z }
    hiddenLocal[#hiddenLocal + 1] = h
    purgeLocalObject(h)
end

-- Wächter: Objekte, die erst später einstreamen (oder neu spawnen), werden ebenfalls entfernt.
-- Läuft nur, solange es ausgeblendete Props gibt, und prüft nur Einträge in 100 m Umkreis.
CreateThread(function()
    while true do
        if #hiddenLocal > 0 then
            local pc = GetEntityCoords(PlayerPedId())
            for i = 1, #hiddenLocal do
                local h = hiddenLocal[i]
                if h and abs(h.x - pc.x) < 100.0 and abs(h.y - pc.y) < 100.0 then purgeLocalObject(h) end
            end
            Wait(1500)
        else
            Wait(3000)
        end
    end
end)

local function restoreWorldModel(hash, x, y, z)
    for i = #hiddenLocal, 1, -1 do
        local h = hiddenLocal[i]
        if h.hash == hash and abs(h.x - x) < 0.05 and abs(h.y - y) < 0.05 and abs(h.z - z) < 0.05 then
            RemoveModelHide(h.x, h.y, h.z, Config.WorldProps.hideRadius, h.hash, false)
            table.remove(hiddenLocal, i)
            return
        end
    end
end

RegisterNetEvent('propthrow:client:hideWorld', function(hash, x, y, z) hideWorldModel(hash, x, y, z) end)
RegisterNetEvent('propthrow:client:restoreWorld', function(hash, x, y, z) restoreWorldModel(hash, x, y, z) end)
RegisterNetEvent('propthrow:client:syncWorld', function(list)
    for _, w in ipairs(list or {}) do hideWorldModel(w[1], w[2], w[3], w[4]) end
end)

--- Wartet frameweise, sperrt Bewegung/Angriff und bricht bei Tod/Ragdoll/Prop-Verlust ab.
local function waitBusy(ms, ped, entity)
    local untilT = GetGameTimer() + ms
    while GetGameTimer() < untilT do
        Wait(0)
        DisableControlAction(0, 21, true)   -- Sprint
        DisableControlAction(0, 22, true)   -- Springen
        DisableControlAction(0, 23, true)   -- Fahrzeug betreten
        DisableControlAction(0, 24, true)   -- Angriff
        DisableControlAction(0, 30, true)   -- Bewegung L/R
        DisableControlAction(0, 31, true)   -- Bewegung V/Z
        if IsPedDeadOrDying(ped, true) or IsPedRagdoll(ped) then return false end
        if entity and entity ~= 0 and not DoesEntityExist(entity) then return false end
    end
    return true
end

-- ============================================================================
-- 3) INTERAKTION (ox_target ODER Raycast)
-- ============================================================================
local raycastTarget, raycastDef = nil, nil
local oxRegistered = false

local function canStartPickup(entity)
    if State.busy or State.holding or State.throwing then return false end
    if GetGameTimer() < State.cooldownUntil then return false end
    if entity and entity ~= 0 and IsEntityAttached(entity) then return false end
    return true
end

local function registerOxTarget()
    if oxRegistered then return end
    local ok, err = pcall(function()
        local options = {
            {
                name = Config.OxTarget.name,
                icon = Config.OxTarget.icon,
                label = L('pickupLabel'),
                distance = Config.OxTarget.distance,
                canInteract = function(entity)
                    return canStartPickup(entity) and getDef(entity) ~= nil and pedCanInteract(PlayerPedId())
                end,
                onSelect = function(data)
                    local entity = data and data.entity
                    if entity then CreateThread(function() startPickup(entity) end) end
                end,
            },
        }
        if Config.AnyProp.enabled then
            exports.ox_target:addGlobalObject(options)    -- jedes Objekt (canInteract filtert)
        else
            exports.ox_target:addModel(Config.PropModels, options)
        end
    end)
    if ok then
        oxRegistered = true
        dbg('ox_target-Modelle registriert')
    else
        print(('^1[%s] ox_target-Registrierung fehlgeschlagen: %s^7'):format(RESOURCE, tostring(err)))
    end
end

local function removeOxTarget()
    if not oxRegistered then return end
    pcall(function()
        if Config.AnyProp.enabled then
            exports.ox_target:removeGlobalObject(Config.OxTarget.name)
        else
            exports.ox_target:removeModel(Config.PropModels, Config.OxTarget.name)
        end
    end)
    oxRegistered = false
end

--- Wählt den Interaktionsmodus (siehe Config.InteractionMode).
local function setupInteraction()
    local mode = Config.InteractionMode
    local oxRunning = GetResourceState('ox_target') == 'started'
    if (mode == 'ox_target' or mode == 'auto') and oxRunning then
        State.activeMode = 'ox_target'
        registerOxTarget()
    else
        if mode == 'ox_target' and not oxRunning then
            print(('^3[%s] ox_target nicht gestartet – verwende Raycast-Modus^7'):format(RESOURCE))
        end
        State.activeMode = 'raycast'
        removeOxTarget()
    end
    dbg('Interaktionsmodus:', State.activeMode)
end

AddEventHandler('onClientResourceStart', function(name)
    if name == 'ox_target' then
        Wait(500)
        setupInteraction()
    end
end)

AddEventHandler('onClientResourceStop', function(name)
    if name == 'ox_target' then
        oxRegistered = false
        State.activeMode = 'raycast'
    end
end)

--- Raycast-Scan: schaut der Spieler auf ein erlaubtes Prop? (läuft nur alle scanInterval ms)
local function scanForProp(ped)
    local rc = Config.Raycast
    local dir = rotToDir(GetGameplayCamRot(2))
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)  -- SKEL_Head
    local pcoords = GetEntityCoords(ped)

    local hit, _, _, ent = capsuleTest(head, head + dir * rc.maxDistance, rc.radius, 1 + 2 + 16, ped)
    if hit and ent and ent ~= 0 and GetEntityType(ent) == 3 then
        local def = getDef(ent)
        if def and not IsEntityAttached(ent) and #(GetEntityCoords(ent) - pcoords) <= rc.interactDistance then
            return ent, def
        end
    end

    if rc.nearestFallback then
        local flat = vnorm(vector3(dir.x, dir.y, 0.0))
        local best, bestDef, bestDist = nil, nil, 1e9
        local maxD = math.min(rc.nearestRadius, rc.interactDistance)
        local objects = GetGamePool('CObject')   -- alle Objekte (vernetzt + Welt), gilt für JEDES Prop
        for i = 1, #objects do
            local obj = objects[i]
            local oc = GetEntityCoords(obj)
            local d = #(oc - pcoords)
            if d < bestDist and d <= maxD and not IsEntityAttached(obj) then
                local to = vnorm(vector3(oc.x - pcoords.x, oc.y - pcoords.y, 0.0))
                if d < 0.6 or dot(to, flat) > 0.2 then
                    local def = getDef(obj)
                    if def then best, bestDef, bestDist = obj, def, d end
                end
            end
        end
        if best then return best, bestDef end
    end
    return nil, nil
end

-- Scan-Thread (nur Raycast-Modus; sonst schläft er 1 s lang -> praktisch 0.00 ms)
CreateThread(function()
    while true do
        if State.activeMode == 'raycast' and not State.holding and not State.busy and not State.throwing then
            local ped = PlayerPedId()
            if pedCanInteract(ped) then
                raycastTarget, raycastDef = scanForProp(ped)
            else
                raycastTarget, raycastDef = nil, nil
            end
            Wait(Config.Raycast.scanInterval)
        else
            raycastTarget, raycastDef = nil, nil
            Wait(1000)
        end
    end
end)

local function draw3DText(pos, text, scale)
    SetDrawOrigin(pos.x, pos.y, pos.z, 0)
    SetTextScale(0.0, scale)
    SetTextFont(4)
    SetTextProportional(true)
    SetTextColour(255, 255, 255, 220)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

-- Anzeige- und Tasten-Thread: läuft pro Frame NUR, solange ein Ziel anvisiert wird
CreateThread(function()
    while true do
        local target = raycastTarget
        if target and State.activeMode == 'raycast' then
            if not DoesEntityExist(target) then
                raycastTarget = nil
            else
                local pos = GetEntityCoords(target)
                local key = Config.Keys.pickup
                draw3DText(vector3(pos.x, pos.y, pos.z + Config.Raycast.textZOffset),
                    L('pickupHint', key.label, raycastDef and raycastDef.label or '?'), Config.Raycast.textScale)
                if IsControlJustPressed(0, key.control) and canStartPickup(target) then
                    raycastTarget = nil
                    CreateThread(function() startPickup(target) end)
                end
            end
            Wait(0)
        else
            Wait(150)
        end
    end
end)

-- ============================================================================
-- 4) AUFHEBEN
-- ============================================================================
local function attachToHand(ped, entity, pos, rot)
    local bone = GetPedBoneIndex(ped, Config.Hold.bone)
    AttachEntityToEntity(entity, ped, bone, pos.x, pos.y, pos.z, rot.x, rot.y, rot.z,
        true, true, false, true, 1, true)
end

local function doPickup(ped, entity, def)
    local netted = NetworkGetEntityIsNetworked(entity)
    local ecoords = GetEntityCoords(entity)

    -- 1) Server-Freigabe (verhindert, dass zwei Spieler dasselbe Prop nehmen)
    local payload
    if netted then
        payload = { kind = 'net', netId = NetworkGetNetworkIdFromEntity(entity), model = def.model }
    else
        payload = { kind = 'world', model = def.model, x = ecoords.x, y = ecoords.y, z = ecoords.z }
    end
    payload.hash = def.hash
    payload.dims = def.dims   -- nur bei automatisch erkannten Props gesetzt (Server begrenzt die Werte)
    local ok, reason = claim(payload)
    if not ok then
        notify(L((reason == 'taken' or reason == 'busy') and 'taken' or (reason == 'far' and 'tooFar' or 'failed')))
        return
    end

    local function fail(msg, netId)
        releaseClaim(netId)
        ClearPedTasks(ped)
        if msg then notify(L(msg)) end
    end

    -- 2) leicht zum Prop drehen
    TaskTurnPedToFaceEntity(ped, entity, Config.Pickup.turnMs)
    if not waitBusy(Config.Pickup.turnMs, ped, entity) then return fail() end

    -- 3) Bück-Animation (Boden) oder Greif-Animation (Tischhöhe)
    local high = (ecoords.z - GetEntityCoords(ped).z) > Config.Pickup.lowThreshold
    local anim = high and Config.Anim.pickupHigh or Config.Anim.pickupLow
    local animOk = playAnim(ped, anim)
    local grabAt = animOk and anim.grabAt or 250
    if not waitBusy(grabAt, ped, entity) then return fail() end

    -- 4) Neu validieren: Prop könnte inzwischen despawnt / von jemand anderem genommen worden sein
    if not DoesEntityExist(entity) or IsEntityAttached(entity) then return fail('taken') end
    ecoords = GetEntityCoords(entity)
    if #(ecoords - GetEntityCoords(ped)) > Config.Pickup.maxDistance + 1.0 then return fail('tooFar') end

    local held, netId, isOurs = entity, 0, false

    if netted then
        -- Vernetztes Prop: Kontrolle anfordern (Timeout-gesichert)
        if not requestControl(entity, Config.Pickup.controlTimeoutMs) then return fail('failed', payload.netId) end
        SetEntityAsMissionEntity(entity, true, true)
        netId = NetworkGetNetworkIdFromEntity(entity)
    else
        -- Welt-Prop (nicht vernetzt): vernetztes Ersatz-Prop erzeugen, Original ausblenden
        if not loadModel(def.hash, 3000) then return fail('failed') end
        local rot = GetEntityRotation(entity, 2)
        local copy = CreateObject(def.hash, ecoords.x, ecoords.y, ecoords.z, true, true, false)
        if not copy or copy == 0 then return fail('failed') end

        SetEntityRotation(copy, rot.x, rot.y, rot.z, 2, true)
        SetEntityAsMissionEntity(copy, true, true)
        local tries = 0
        while not NetworkGetEntityIsNetworked(copy) and tries < 30 do
            NetworkRegisterEntityAsNetworked(copy)
            tries = tries + 1
            Wait(0)
        end
        netId = NetworkGetNetworkIdFromEntity(copy)
        SetNetworkIdExistsOnAllMachines(netId, true)
        SetNetworkIdCanMigrate(netId, true)

        -- Original lokal entfernen + Modell an dieser Stelle ausblenden
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
        if DoesEntityExist(entity) then
            SetEntityVisible(entity, false, false)
            SetEntityCollision(entity, false, false)
        end
        hideWorldModel(def.hash, ecoords.x, ecoords.y, ecoords.z)
        SetModelAsNoLongerNeeded(def.hash)

        TriggerServerEvent('propthrow:server:attached', netId)
        held, isOurs = copy, true
    end

    -- 5) an die Hand hängen und Halte-Zustand starten
    local remaining = animOk and math.max(0, anim.duration - grabAt) or 0
    beginHold(held, def, netId, isOurs, GetGameTimer() + remaining)
end

startPickup = function(entity)
    if not canStartPickup(entity) then return end
    local ped = PlayerPedId()
    if not DoesEntityExist(entity) then return end
    local def = getDef(entity)
    if not def then return end
    if not pedCanInteract(ped) then notify(L('cannot')) return end
    if #(GetEntityCoords(entity) - GetEntityCoords(ped)) > Config.Pickup.maxDistance + 0.5 then
        notify(L('tooFar'))
        return
    end

    State.busy = true
    if Config.Hold.forceUnarmed then SetCurrentPedWeapon(ped, WEAPON_UNARMED, true) end
    local ok, err = pcall(doPickup, ped, entity, def)
    State.busy = false
    if not ok then
        print(('^1[%s] Fehler beim Aufheben: %s^7'):format(RESOURCE, tostring(err)))
        ClearPedTasks(ped)
    end
end

-- ============================================================================
-- 5) TRAGEN
-- ============================================================================
local function resetHoldState()
    State.holding, State.charging, State.aiming = false, false, false
    State.entity, State.netId, State.def, State.ours = 0, 0, nil, false
    State.attachPos, State.attachRot = nil, nil
end

local function stopHoldAnim(ped)
    local a = Config.Anim.hold
    if a and HasAnimDictLoaded(a.dict) then StopAnimTask(ped, a.dict, a.clip, 2.0) end
end

--- Weckt die Physik eines Props (Kollision an, nicht eingefroren, dynamisch, Schwerkraft).
local function wakePhysics(entity)
    SetEntityCollision(entity, true, true)
    FreezeEntityPosition(entity, false)
    SetEntityDynamic(entity, true)
    SetEntityHasGravity(entity, true)
    SetEntityLoadCollisionFlag(entity, true)
    ActivatePhysics(entity)
end

--- Löst ein Prop von der Hand und aktiviert die Physik wieder.
local function detachProp(entity, ped)
    requestControl(entity, 300)
    DetachEntity(entity, true, true)
    wakePhysics(entity)
    SetEntityNoCollisionEntity(entity, ped, true)
end

-- ----------------------------------------------------------------------------
-- ANTI-HÄNGEN: erkennt Props, die nach dem Loslassen in der Luft stehen bleiben
-- (Modell ohne Physik, eingeschlafene Physik, eingefrorenes Original) und bringt
-- sie per Script-Flugbahn sicher auf die nächste Oberfläche darunter.
-- ----------------------------------------------------------------------------
local SUPPORT_FLAGS = 1 + 2 + 16          -- Welt, Fahrzeuge, Objekte

local function probe(from, to, flags, ignore)
    local h = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, ignore or 0, 7)
    local _, hit, endCoords, normal, ent = GetShapeTestResult(h)
    return (hit == true or hit == 1), endCoords, normal, ent
end

--- Tiefster Punkt (Welt-Z) der gedrehten Bounding-Box.
local function lowestZ(entity, mn, mx)
    local low = 1e9
    for i = 0, 7 do
        local x = (i & 1) == 0 and mn.x or mx.x
        local y = (i & 2) == 0 and mn.y or mx.y
        local z = (i & 4) == 0 and mn.z or mx.z
        local w = GetOffsetFromEntityInWorldCoords(entity, x, y, z)
        if w.z < low then low = w.z end
    end
    return low
end

--- Liegt/steht das Prop auf irgendetwas? (Mitte + 4 Ecken nach unten abtasten)
local function isSupported(entity)
    if IsEntityInWater(entity) or IsEntityAttached(entity) then return true end
    local mn, mx = GetModelDimensions(GetEntityModel(entity))
    local bottom = lowestZ(entity, mn, mx) - Config.Settle.supportMargin
    local cz = (mn.z + mx.z) * 0.5
    local ix, iy = (mx.x - mn.x) * 0.4, (mx.y - mn.y) * 0.4
    local cx, cy = (mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5
    local pts = { { 0, 0 }, { -ix, -iy }, { ix, -iy }, { -ix, iy }, { ix, iy } }
    for i = 1, #pts do
        local s = GetOffsetFromEntityInWorldCoords(entity, cx + pts[i][1], cy + pts[i][2], cz)
        if probe(s, vector3(s.x, s.y, bottom), SUPPORT_FLAGS, entity) then return true end
    end
    return false
end

--- Stellt das Prop aufrecht mit der Unterkante auf die Oberfläche unter `from`.
local function landOnSurface(entity, from)
    local mn = GetModelDimensions(GetEntityModel(entity))
    local start = vector3(from.x, from.y, from.z + 0.35)
    local hit, ground = probe(start, vector3(from.x, from.y, from.z - Config.Settle.groundSearch), SUPPORT_FLAGS, entity)
    local z
    if hit then
        z = ground.z
    else
        local ok, gz = GetGroundZFor_3dCoord(from.x, from.y, from.z + 1.0, false)
        z = ok and gz or from.z
    end
    local heading = GetEntityHeading(entity)
    SetEntityRotation(entity, 0.0, 0.0, heading, 2, true)
    SetEntityCoordsNoOffset(entity, from.x, from.y, z - mn.z + 0.02, false, false, false)
    SetEntityVelocity(entity, 0.0, 0.0, 0.0)
end

--- Script-Flugbahn für Props, deren Physik nicht arbeitet.
--- onImpact(hitEnt, hitPos, speed) -> true = Flug beenden (z. B. Glas zersplittert, Prop gelöscht)
--- Rückgabe: 'broke' | 'landed' | 'gone'
local function simulateFlight(entity, def, vel, ped, onImpact, ignorePedUntil)
    local cfgS = Config.Settle
    local g = Config.Physics.gravity
    local drag = def and def.airDrag or 0.0
    local av = def and def.angularVelocity or vector3(0.0, 0.0, 0.0)
    local spin = vector3(av.x, av.y, av.z) * 57.2958 * 0.5     -- rad/s -> Grad/s (gedämpft)
    local pos = GetEntityCoords(entity)
    local rot = GetEntityRotation(entity, 2)
    local startT = GetGameTimer()
    local bounces = 0
    vel = vel or vector3(0.0, 0.0, 0.0)

    requestControl(entity, 300)
    FreezeEntityPosition(entity, true)   -- Physik-Engine soll nicht gegen die Script-Bewegung arbeiten
    dbg('Prop ohne Physik -> Script-Flugbahn', entity)

    local result = 'landed'
    while true do
        Wait(0)
        if not DoesEntityExist(entity) then return 'gone' end
        if not NetworkHasControlOfEntity(entity) then NetworkRequestControlOfEntity(entity) end
        local now = GetGameTimer()
        local dt = math.min(GetFrameTime(), 0.05)

        -- Kräfte wie im normalen Flug (Luftwiderstand, Wind, Auftrieb)
        local vx, vy, vz = vel.x, vel.y, vel.z
        if drag > 0.0 then
            local f = exp(-drag * dt)
            vx, vy = vx * f, vy * f
            vz = vz * exp(-drag * 0.35 * dt)
        end
        if def and def.windFactor and def.windFactor > 0.0 and windAccelerationRef then
            local wx, wy = windAccelerationRef(def)
            vx, vy = vx + wx * dt, vy + wy * dt
        end
        vz = vz - g * dt
        if def and def.liftFactor then vz = vz + g * def.liftFactor * dt end
        if def and def.maxFallSpeed and vz < -def.maxFallSpeed then vz = -def.maxFallSpeed end
        vel = vector3(vx, vy, vz)

        local nxt = pos + vel * dt
        local hit, hitPos, normal, hitEnt = probe(pos, nxt, Config.Flight.shapeFlags, entity)
        if hit and hitEnt == ped and now < (ignorePedUntil or 0) then hit = false end

        if hit then
            local speed = #vel
            if onImpact and onImpact(hitEnt, hitPos, speed) then
                result = 'broke'
                break
            end
            local nz = normal and normal.z or 1.0
            if nz > 0.55 or speed < 1.5 or bounces >= cfgS.maxBounces then
                landOnSurface(entity, hitPos)
                break
            end
            -- an Wand / Ped / Fahrzeug abprallen und weiterfallen
            local vn = dot(vel, normal)
            vel = (vel - normal * (2.0 * vn)) * cfgS.wallBounce
            pos = hitPos + normal * 0.05
            bounces = bounces + 1
        else
            pos = nxt
        end

        rot = rot + spin * dt
        SetEntityCoordsNoOffset(entity, pos.x, pos.y, pos.z, false, false, false)
        SetEntityRotation(entity, rot.x, rot.y, rot.z, 2, true)

        if now - startT > cfgS.maxSimMs or pos.z < -150.0 then
            landOnSurface(entity, pos)
            break
        end
        if IsEntityInWater(entity) then break end
    end

    if DoesEntityExist(entity) and result ~= 'broke' then
        FreezeEntityPosition(entity, false)
        ActivatePhysics(entity)
        -- Hat das Modell keine Physik, steht es jetzt sicher auf dem Untergrund.
        -- Hat es doch Physik, lassen wir es von selbst zur Ruhe kommen.
    end
    return result
end

--- Überwacht ein losgelassenes Prop (nach Wurf oder Ablegen). Bleibt es in der Luft hängen,
--- wird es per Script auf den Boden gebracht. Läuft in einem eigenen Thread.
local function settleWatch(entity, def, ped, delayMs)
    CreateThread(function()
        if delayMs and delayMs > 0 then Wait(delayMs) end
        local cfgS = Config.Settle
        local untilT = GetGameTimer() + cfgS.watchMs
        local stillSince, wokeOnce = 0, false
        while GetGameTimer() < untilT do
            Wait(50)
            if not DoesEntityExist(entity) or IsEntityAttached(entity) then return end
            local now = GetGameTimer()
            if GetEntitySpeed(entity) < cfgS.stillSpeed then
                if stillSince == 0 then
                    stillSince = now
                elseif now - stillSince >= cfgS.stillMs then
                    if isSupported(entity) then return end   -- liegt sauber auf: fertig
                    if not wokeOnce then
                        -- 1. Versuch: Physik nochmal wecken
                        wokeOnce = true
                        requestControl(entity, 300)
                        wakePhysics(entity)
                        SetEntityVelocity(entity, 0.0, 0.0, -0.5)
                        stillSince = 0
                    else
                        -- 2. Versuch: Script-Fall bis auf den Boden
                        simulateFlight(entity, def, vector3(0.0, 0.0, 0.0), ped, nil, 0)
                        return
                    end
                end
            else
                stillSince = 0
            end
        end
        -- Zeitlimit erreicht: letzte Prüfung
        if DoesEntityExist(entity) and not IsEntityAttached(entity) and GetEntitySpeed(entity) < cfgS.stillSpeed
            and not isSupported(entity) then
            simulateFlight(entity, def, vector3(0.0, 0.0, 0.0), ped, nil, 0)
        end
    end)
end

--- mode: 'drop' (fallen lassen) | 'putdown' (vorsichtig ablegen) | 'lost' (Prop existiert nicht mehr)
releaseHeld = function(mode)
    if not State.holding then return end
    local entity, netId, def = State.entity, State.netId, State.def
    local ped = PlayerPedId()
    State.holding, State.charging, State.aiming = false, false, false  -- stoppt die Halte-Schleife

    if mode ~= 'lost' and DoesEntityExist(entity) then
        if mode == 'putdown' and not IsPedDeadOrDying(ped, true) then
            if playAnim(ped, Config.Anim.putdown) then
                waitBusy(Config.Anim.putdown.releaseAt, ped, entity)
            end
        end
        if DoesEntityExist(entity) then
            detachProp(entity, ped)
            local fwd = GetEntityForwardVector(ped)
            local pv = GetEntityVelocity(ped)
            local push = (mode == 'drop') and 0.8 or 0.15
            SetEntityVelocity(entity, pv.x + fwd.x * push, pv.y + fwd.y * push, pv.z - 0.2)
            settleWatch(entity, def, ped, 100)   -- bleibt es hängen -> auf den Boden bringen
        end
    end

    stopHoldAnim(ped)
    ClearPedSecondaryTask(ped)
    TriggerServerEvent('propthrow:server:release', netId, mode)
    resetHoldState()
    State.cooldownUntil = GetGameTimer() + 300
end

-- Prompt-Text (Hilfetext mit Tasten-Icons) einmalig registrieren
local function registerHelpText()
    local k = Config.Keys
    AddTextEntry('PROPTHROW_HELP', L('help', k.throw.token, k.aim.token, k.drop.token, k.putaway.token))
end

-- Kontrollen, die beim Tragen blockiert werden (Schläge, Waffenrad, ...)
local BLOCKED_CONTROLS = { 24, 25, 37, 140, 141, 142, 257, 263, 264 }

local function drawPowerBar(power)
    local w, h, x, y = 0.14, 0.012, 0.5, 0.915
    local p = clamp((power - Config.Throw.minPower) / math.max(0.001, Config.Throw.maxPower - Config.Throw.minPower), 0.0, 1.0)
    DrawRect(x, y, w + 0.004, h + 0.006, 0, 0, 0, 150)
    DrawRect(x - w / 2 + (w * p) / 2, y, w * p, h, math.floor(lerp(80, 255, p)), math.floor(lerp(220, 60, p)), 60, 220)
end

-- Vorwärtsdeklaration (Abschnitt 6)
local drawTrajectory

local function holdLoop()
    CreateThread(function()
        local nextCheck, nextAnim = 0, 0
        local aimWasActive = false

        while State.holding do
            Wait(0)
            local ped = PlayerPedId()
            local entity = State.entity
            local now = GetGameTimer()

            -- ---- Fehlerfälle: Prop weg, Tod, Fahrzeug, Wasser ----
            if not DoesEntityExist(entity) then
                releaseHeld('lost')
                break
            end
            if IsPedDeadOrDying(ped, true) then
                releaseHeld('drop')
                break
            end
            if IsPedInAnyVehicle(ped, true) or GetVehiclePedIsTryingToEnter(ped) ~= 0 or IsPedSwimming(ped) then
                releaseHeld('drop')
                break
            end

            -- ---- Wartung alle 500 ms: Attachment, Waffe, Halte-Animation ----
            if now >= nextCheck then
                nextCheck = now + 500
                if not IsEntityAttachedToEntity(entity, ped) then
                    if #(GetEntityCoords(entity) - GetEntityCoords(ped)) < 3.0 then
                        attachToHand(ped, entity, State.attachPos, State.attachRot)
                    else
                        releaseHeld('lost')
                        break
                    end
                end
                if Config.Hold.forceUnarmed and GetSelectedPedWeapon(ped) ~= WEAPON_UNARMED then
                    SetCurrentPedWeapon(ped, WEAPON_UNARMED, true)
                end
            end
            if now >= State.readyAt and now >= nextAnim and not State.throwing then
                nextAnim = now + 600
                local a = Config.Anim.hold
                if a and a.dict and loadAnim(a.dict) and not IsEntityPlayingAnim(ped, a.dict, a.clip, 3) then
                    TaskPlayAnim(ped, a.dict, a.clip, 4.0, -4.0, -1, a.flag or 49, 0.0, false, false, false)
                end
            end

            -- ---- Kollision mit eigenem Ped verhindern, Standard-Eingaben sperren ----
            SetEntityNoCollisionEntity(entity, ped, true)
            DisablePlayerFiring(PlayerId(), true)
            for i = 1, #BLOCKED_CONTROLS do DisableControlAction(0, BLOCKED_CONTROLS[i], true) end
            HudWeaponWheelIgnoreSelection()
            BlockWeaponWheelThisFrame()

            if now >= State.readyAt and not State.throwing then
                DisplayHelpTextThisFrame('PROPTHROW_HELP', false)

                local keys = Config.Keys
                local cfgT = Config.Throw

                -- Zielen (Rechtsklick gehalten)
                State.aiming = Config.Aim.enabled and IsDisabledControlPressed(0, keys.aim.control)

                -- Aufladen (Linksklick gehalten)
                if IsDisabledControlJustPressed(0, keys.throw.control) then
                    State.charging = true
                    State.chargeStart = now
                end

                local power = cfgT.minPower
                if State.charging then
                    local t = clamp((now - State.chargeStart) / cfgT.chargeTimeMs, 0.0, 1.0)
                    power = lerp(cfgT.minPower, cfgT.maxPower, t)
                    drawPowerBar(power)
                end

                -- Zielhilfe: Fadenkreuz, Flugbahn, Ped dreht sich zur Kamera, leicht gebremst
                if State.aiming or State.charging then
                    local camRot = GetGameplayCamRot(2)
                    local h = GetEntityHeading(ped)
                    local diff = ((camRot.z - h + 180.0) % 360.0) - 180.0
                    SetEntityHeading(ped, h + diff * 0.25)
                end
                if State.aiming then
                    aimWasActive = true
                    ShowHudComponentThisFrame(14)
                    SetPedMoveRateOverride(ped, Config.Aim.moveRate)
                    drawTrajectory(entity, State.def, State.charging and power or Config.Aim.previewPower)
                elseif aimWasActive then
                    aimWasActive = false
                    SetPedMoveRateOverride(ped, 1.0)
                end

                -- Abbrechen des Aufladens / Ablegen
                if IsControlJustPressed(0, keys.putaway.control) then
                    if State.charging then
                        State.charging = false
                    else
                        releaseHeld('putdown')
                        break
                    end
                end

                -- Fallen lassen
                if IsControlJustPressed(0, keys.drop.control) then
                    releaseHeld('drop')
                    break
                end

                -- Loslassen der Wurftaste = Wurf
                if State.charging and IsDisabledControlJustReleased(0, keys.throw.control) then
                    State.charging = false
                    if now >= State.cooldownUntil then
                        performThrow(power)
                        break
                    end
                end
            end
        end

        SetPedMoveRateOverride(PlayerPedId(), 1.0)
    end)
end

beginHold = function(entity, def, netId, isOurs, readyAt)
    local ped = PlayerPedId()
    State.holding = true
    State.entity, State.netId, State.def, State.ours = entity, netId, def, isOurs
    State.charging, State.aiming = false, false
    State.readyAt = readyAt
    State.attachPos, State.attachRot = def.pos, def.rot

    SetEntityCollision(entity, false, true)    -- kein Glitchen mit dem eigenen Ped beim Tragen (Physik bleibt erhalten)
    FreezeEntityPosition(entity, false)
    attachToHand(ped, entity, State.attachPos, State.attachRot)
    registerHelpText()
    holdLoop()
end

-- ============================================================================
-- 6) ZIEL-HILFE & FLUGBAHN-VORSCHAU
-- ============================================================================
local fallbackWind = rad(math.random(0, 359))

--- Wind-Beschleunigung (x, y) in m/s² für ein Prop. Nutzt GetWindDirection()/GetWindSpeed().
local function windAcceleration(def)
    local wf = def.windFactor or 0.0
    if not Config.Wind.enabled or wf <= 0.0 then return 0.0, 0.0 end
    local ws = clamp(GetWindSpeed(), Config.Wind.minWindSpeed, Config.Wind.maxWindSpeed)
    local wd = GetWindDirection()
    local len = sqrt(wd.x * wd.x + wd.y * wd.y)
    local dx, dy
    if len < 0.001 then
        dx, dy = cos(fallbackWind), sin(fallbackWind)
    else
        dx, dy = wd.x / len, wd.y / len
    end
    local acc = ws * Config.Wind.strength * wf
    return dx * acc, dy * acc
end
windAccelerationRef = windAcceleration

--- Berechnet die Abwurfrichtung: Kamera-Strahl -> Zielpunkt -> optional ballistische Korrektur.
--- Gibt (Richtung, Zielpunkt) zurück.
local function computeAimDirection(def, power, origin)
    local ped = PlayerPedId()
    local camPos = GetGameplayCamCoord()
    local camDir = rotToDir(GetGameplayCamRot(2))
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)

    -- Strahl beginnt auf Kopfhöhe entlang der Kamerarichtung (nicht hinter dem Spieler)
    local along = dot(head - camPos, camDir)
    local from = camPos + camDir * math.max(along, 0.0)
    local to = from + camDir * Config.Aim.maxAimDistance
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1 + 2 + 8 + 16, ped, 4)
    local _, hit, endCoords = GetShapeTestResult(handle)
    local aimPoint = (hit == true or hit == 1) and endCoords or to

    local rawDir = vnorm(aimPoint - origin)
    local dist = #(aimPoint - origin)
    if dist < 2.0 or dot(rawDir, camDir) < 0.5 then rawDir = camDir end

    -- Standard-Aufwärtswinkel des Props
    local dir = vnorm(rawDir + vector3(0.0, 0.0, def.upwardLift or 0.0))

    -- Ballistische Ziel-Hilfe (nur für Props ohne starken Luftwiderstand / Flattern)
    if Config.Aim.assist and Config.Aim.assistStrength > 0.0 and not def.flutter and (def.airDrag or 0.0) < 0.7 and dist > 3.0 then
        local speed = def.throwSpeed * power
        local g = Config.Physics.gravity
        local delta = aimPoint - origin
        local dxy = sqrt(delta.x * delta.x + delta.y * delta.y)
        local v2 = speed * speed
        local disc = v2 * v2 - g * (g * dxy * dxy + 2.0 * delta.z * v2)
        if dxy > 1.0 and disc >= 0.0 then
            local ang = math.atan((v2 - sqrt(disc)) / (g * dxy))
            local solved = vector3(delta.x / dxy * cos(ang), delta.y / dxy * cos(ang), sin(ang))
            dir = vnorm(dir + (solved - dir) * Config.Aim.assistStrength)
        end
    end
    return dir, aimPoint
end

--- Startgeschwindigkeit inkl. übernommener Ped-Geschwindigkeit.
local function computeLaunchVelocity(entity, def, power)
    local origin = GetEntityCoords(entity)
    local dir = computeAimDirection(def, power, origin)
    local pv = GetEntityVelocity(PlayerPedId())
    local inh = Config.Throw.inheritVelocity
    return dir * (def.throwSpeed * power) + vector3(pv.x * inh, pv.y * inh, pv.z * inh * 0.3)
end

--- Zeichnet die vorhergesagte Flugbahn (Drag, Wind-Mittel, Lift – ohne Flattern) mit Kollisionsprüfung.
drawTrajectory = function(entity, def, power)
    local ped = PlayerPedId()
    local pos = GetEntityCoords(entity)
    local vel = computeLaunchVelocity(entity, def, power)
    local g = Config.Physics.gravity
    local dt = Config.Aim.previewStepTime
    local drag = def.airDrag or 0.0
    local wx, wy = windAcceleration(def)
    local lc, hc = Config.Aim.lineColor, Config.Aim.hitColor
    local rayFrom = pos
    local landing

    for i = 1, Config.Aim.previewSteps do
        local f = exp(-drag * dt)
        local vx, vy = vel.x * f + wx * dt, vel.y * f + wy * dt
        local vz = vel.z * exp(-drag * 0.35 * dt) - g * dt
        if def.liftFactor then
            vz = vz + g * def.liftFactor * dt
            if def.maxFallSpeed and vz < -def.maxFallSpeed then vz = -def.maxFallSpeed end
        end
        vel = vector3(vx, vy, vz)
        local nxt = pos + vel * dt

        DrawLine(pos.x, pos.y, pos.z, nxt.x, nxt.y, nxt.z, lc[1], lc[2], lc[3], lc[4])

        if i % Config.Aim.previewRayEvery == 0 then
            local h = StartExpensiveSynchronousShapeTestLosProbe(rayFrom.x, rayFrom.y, rayFrom.z, nxt.x, nxt.y, nxt.z, 1 + 2 + 8 + 16, ped, 4)
            local _, hit, endCoords = GetShapeTestResult(h)
            if hit == true or hit == 1 then
                landing = endCoords
                break
            end
            rayFrom = nxt
        end
        pos = nxt
    end

    local mark = landing or pos
    local c = landing and hc or lc
    DrawMarker(28, mark.x, mark.y, mark.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.14, 0.14, 0.14,
        c[1], c[2], c[3], c[4], false, false, 2, false, nil, nil, false)
end

-- ============================================================================
-- 8) FLUG-TRACKER
-- (steht vor dem Wurf, weil performThrow ihn startet)
-- ============================================================================

--- Kopftreffer? (Aufprallpunkt nahe am Kopfknochen)
local function isHeadHit(ped, pos)
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    return #(head - pos) <= Config.Damage.headRadius
end

-- Vorwärtsdeklaration (Abschnitt 9)
local applyPropDamage, playGlassEffects

--- Meldet einen Ped-Treffer. NPCs ohne Netzwerk-ID werden lokal behandelt.
local function reportPedHit(hitPed, hitPos, impactSpeed, def, throwerPed)
    if IsPedDeadOrDying(hitPed, true) then return false end
    if hitPed == throwerPed and not Config.Damage.allowSelfHit then return true end
    local dmg = Config.ComputeDamage(def, impactSpeed, false)
    if dmg <= 0 then return true end   -- zu schwach / kein Schadens-Prop: kein Report nötig

    local head = isHeadHit(hitPed, hitPos)
    if IsPedAPlayer(hitPed) then
        local idx = NetworkGetPlayerIndexFromPed(hitPed)
        if idx and idx >= 0 then
            TriggerServerEvent('propthrow:server:hit', {
                kind = 'player', target = GetPlayerServerId(idx), speed = impactSpeed, head = head,
            })
        end
    elseif NetworkGetEntityIsNetworked(hitPed) then
        TriggerServerEvent('propthrow:server:hit', {
            kind = 'ped', target = NetworkGetNetworkIdFromEntity(hitPed), speed = impactSpeed, head = head,
        })
    else
        -- rein lokaler NPC: direkt anwenden
        applyPropDamage(hitPed, Config.ComputeDamage(def, impactSpeed, head), Config.ShouldRagdoll(def, impactSpeed, head), head)
        local c = GetEntityCoords(hitPed)
        playSound(Config.Sounds.pedHit, c)
    end
    return true
end

--- Zersplittert das Prop: löschen, Effekte lokal abspielen, Server synchronisiert den Rest.
local function breakGlass(entity, pos, netId)
    if DoesEntityExist(entity) then
        if not NetworkHasControlOfEntity(entity) then NetworkRequestControlOfEntity(entity) end
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
        if DoesEntityExist(entity) then   -- Fallback, falls die Kontrolle migriert ist
            SetEntityVisible(entity, false, false)
            SetEntityCollision(entity, false, false)
        end
    end
    playGlassEffects(pos)
    TriggerServerEvent('propthrow:server:glassBreak', netId, pos.x, pos.y, pos.z)
end

--- Aktive Flugphase eines geworfenen Props (eigener Thread pro Wurf).
local function runFlight(entity, def, netId, launchVel, ped)
    CreateThread(function()
        local cfgT, cfgF = Config.Throw, Config.Flight
        local startT = GetGameTimer()
        local lastPos = GetEntityCoords(entity)
        local launchSpeed = #launchVel
        local prevSpeed = launchSpeed
        local phase = math.random() * 6.2831
        local radius = def.capsuleRadius or 0.08
        local breakThreshold = def.breakSpeedThreshold or Config.Glass.breakSpeedThreshold
        local usesForces = (def.airDrag or 0.0) > 0.001 or (def.windFactor or 0.0) > 0.0 or def.flutter ~= nil or def.liftFactor ~= nil
        local g = Config.Physics.gravity
        local frames, restSince, lastImpactT, nextWobble = 0, 0, 0, 0
        local reportedHit, broke = false, false
        local stillSince, supportOk, woke = 0, false, false

        --- Gemeinsame Aufprall-Logik (echte Physik UND Script-Flugbahn). true = Prop zersplittert.
        local function onImpact(hitEnt, impactPos, impactSpeed)
            local isPedHit = hitEnt and hitEnt ~= 0 and DoesEntityExist(hitEnt) and GetEntityType(hitEnt) == 1
            if isPedHit and not reportedHit then
                reportedHit = reportPedHit(hitEnt, impactPos, impactSpeed, def, ped)
            end
            -- Glas zersplittert bei Mindesttempo – auf Peds ebenso wie auf Boden/Wand/Fahrzeug/Objekt
            if def.breakable and impactSpeed >= breakThreshold then
                breakGlass(entity, impactPos, netId)
                return true
            end
            return false
        end

        while true do
            Wait(0)
            if not DoesEntityExist(entity) then
                broke = true   -- Entity weg (z. B. von jemand anderem gelöscht): kein "landed"-Report nötig
                break
            end
            frames = frames + 1
            local now = GetGameTimer()
            local elapsed = now - startT
            local dt = GetFrameTime()
            local pos = GetEntityCoords(entity)
            local speed = GetEntitySpeed(entity)
            local hasControl = NetworkHasControlOfEntity(entity)
            if not hasControl then NetworkRequestControlOfEntity(entity) end

            -- a) Abwurf-Schutz: in den ersten 250 ms keine Kollision mit dem Werfer
            if elapsed < cfgT.ignoreThrowerMs then SetEntityNoCollisionEntity(entity, ped, true) end

            -- b) Startgeschwindigkeit absichern (Detach kann sie in den ersten Frames verschlucken)
            if hasControl and frames <= 3 and speed < launchSpeed * 0.35 then
                SetEntityVelocity(entity, launchVel.x, launchVel.y, launchVel.z)
                speed = launchSpeed
            end

            -- c) Luftwiderstand, Wind, Flattern, Auftrieb (nur in der Luft)
            if hasControl and usesForces and elapsed > 40 and GetEntityHeightAboveGround(entity) > 0.12 then
                local vel = GetEntityVelocity(entity)
                local vx, vy, vz = vel.x, vel.y, vel.z
                local t = elapsed / 1000.0

                -- exponentielles Abbremsen (vertikal schwächer, sonst schwebt Papier)
                local drag = def.airDrag or 0.0
                if drag > 0.0 then
                    local f = exp(-drag * dt)
                    vx, vy = vx * f, vy * f
                    vz = vz * exp(-drag * 0.35 * dt)
                end

                -- Windvektor (GetWindDirection / GetWindSpeed)
                local wx, wy = windAcceleration(def)
                vx, vy = vx + wx * dt, vy + wy * dt

                -- Trudeln: seitliches Flattern + vertikales Wackeln
                local fl = def.flutter
                if fl then
                    local s = sin(t * fl.freq + phase) * fl.amp
                    local hl = sqrt(vx * vx + vy * vy)
                    local px, py
                    if hl > 0.05 then px, py = -vy / hl, vx / hl else px, py = cos(phase), sin(phase) end
                    vx, vy = vx + px * s * dt, vy + py * s * dt
                    vz = vz + cos(t * fl.freq * 0.7 + phase) * fl.amp * 0.5 * dt

                    -- zufällige Eigenrotation alle wobbleMs
                    if now >= nextWobble then
                        nextWobble = now + (fl.wobbleMs or 140)
                        local av = def.angularVelocity
                        SetEntityAngularVelocity(entity,
                            (math.random() - 0.5) * 2.0 * av.x,
                            (math.random() - 0.5) * 2.0 * av.y,
                            (math.random() - 0.5) * 2.0 * av.z)
                    end
                end

                -- Auftrieb gegen die Schwerkraft + maximale Fallgeschwindigkeit (sanftes Segeln)
                if def.liftFactor then vz = vz + g * def.liftFactor * dt end
                if def.maxFallSpeed and vz < -def.maxFallSpeed then vz = -def.maxFallSpeed end

                SetEntityVelocity(entity, vx, vy, vz)
            end

            -- d) Treffer-/Aufprall-Erkennung: Swept-Capsule von letzter zu aktueller Position
            local hit, hitPos, _, hitEnt = false, nil, nil, 0
            if #(pos - lastPos) > 0.004 then
                hit, hitPos, _, hitEnt = capsuleTest(lastPos, pos, radius, cfgF.shapeFlags, entity)
                if hit and hitEnt == ped and elapsed < cfgT.ignoreThrowerMs then hit = false end
            end
            local collided = elapsed > cfgF.collisionGraceMs and HasEntityCollidedWithAnything(entity)
            local impactSpeed = math.max(prevSpeed, speed)

            if (hit or collided) and impactSpeed > cfgF.minImpactSpeed and (now - lastImpactT) > 60 then
                lastImpactT = now
                local impactPos = (hit and hitPos) or pos
                if onImpact(hit and hitEnt or 0, impactPos, impactSpeed) then
                    broke = true
                    break
                end

                -- Bälle/Dosen: Rückprall leicht verstärken (Restitution), nur bei Aufwärts-Rückprall
                if def.bounce and def.bounce > 0.0 and collided and hasControl then
                    local nv = GetEntityVelocity(entity)
                    local ns = #nv
                    local target = impactSpeed * def.bounce
                    if ns > 0.3 and ns < target and nv.z > 0.2 then
                        local f = target / ns
                        SetEntityVelocity(entity, nv.x * f, nv.y * f, nv.z * f)
                    end
                end
            end

            -- e) Hängt das Prop in der Luft? (Modell ohne Physik / Physik eingeschlafen / eingefroren)
            --    bewegungslos + nichts darunter -> erst Physik wecken, dann Script-Flugbahn übernehmen
            if elapsed > 60 and speed < Config.Settle.stillSpeed then
                if stillSince == 0 then
                    stillSince = now
                elseif not supportOk and now - stillSince >= Config.Settle.stillMs then
                    if isSupported(entity) then
                        supportOk = true                          -- liegt auf: normale Ruhe-Erkennung
                    elseif not woke and elapsed < 400 then
                        woke = true                               -- direkt nach dem Abwurf: Physik nochmal wecken
                        requestControl(entity, 200)
                        wakePhysics(entity)
                        SetEntityVelocity(entity, launchVel.x, launchVel.y, launchVel.z)
                        stillSince = 0
                    else
                        -- Physik arbeitet nicht: Rest des Flugs per Script (kurz nach Abwurf mit Wurftempo)
                        local v = (elapsed < 600) and launchVel or vector3(0.0, 0.0, 0.0)
                        local res = simulateFlight(entity, def, v, ped, onImpact, GetGameTimer() + cfgT.ignoreThrowerMs)
                        broke = (res ~= 'landed')
                        break
                    end
                end
            else
                stillSince, supportOk = 0, false
            end

            -- f) Ende: Ruhe oder Zeitlimit
            prevSpeed = speed
            lastPos = pos
            if elapsed >= cfgT.maxFlightMs then break end
            if elapsed > 600 and speed < cfgT.restSpeed and (supportOk or speed >= Config.Settle.stillSpeed) then
                if restSince == 0 then restSince = now
                elseif now - restSince > cfgT.restHoldMs then break end
            else
                restSince = 0
            end
        end

        if not broke then
            TriggerServerEvent('propthrow:server:landed', netId)
            -- Nachkontrolle: falls es später doch noch irgendwo hängen bleibt
            if DoesEntityExist(entity) then settleWatch(entity, def, ped, 0) end
        end
    end)
end

-- ============================================================================
-- 7) WURF
-- ============================================================================
local resolvedThrowAnim
local function getThrowAnim()
    if resolvedThrowAnim ~= nil then return resolvedThrowAnim or nil end
    for _, a in ipairs(Config.Anim.throw) do
        if DoesAnimDictExist(a.dict) then
            resolvedThrowAnim = a
            return a
        end
    end
    resolvedThrowAnim = false
    return nil
end

performThrow = function(power)
    local ped = PlayerPedId()
    local entity, def, netId = State.entity, State.def, State.netId
    State.throwing = true
    State.charging, State.aiming = false, false
    SetPedMoveRateOverride(ped, 1.0)

    -- Ped schaut in Wurfrichtung
    if Config.Throw.turnToCamera then SetEntityHeading(ped, GetGameplayCamRot(2).z) end

    -- Wurf-Animation, Prop wird zum Release-Zeitpunkt losgelassen
    local anim = getThrowAnim()
    local releaseAt = Config.Anim.throwFallbackReleaseMs
    if anim and playAnim(ped, anim) then releaseAt = anim.releaseAt end
    local alive = waitBusy(releaseAt, ped, entity)

    if not alive or not DoesEntityExist(entity) then
        State.throwing = false
        if DoesEntityExist(entity) then
            State.holding = true   -- releaseHeld erwartet den Halte-Zustand
            releaseHeld('drop')
        else
            State.holding = true
            releaseHeld('lost')
        end
        return
    end

    -- Richtung/Geschwindigkeit erst JETZT berechnen (Kamera hat sich ggf. bewegt)
    local launchVel = computeLaunchVelocity(entity, def, power)

    -- Eigenrotation: lokale Achsen des Props -> Weltachsen
    local fwd, right, up = GetEntityMatrix(entity)
    local av = def.angularVelocity
    local spinScale = 0.5 + 0.5 * power
    local w = (right * av.x + fwd * av.y + up * av.z) * spinScale

    detachProp(entity, ped)
    SetEntityVelocity(entity, launchVel.x, launchVel.y, launchVel.z)
    SetEntityAngularVelocity(entity, w.x, w.y, w.z)

    TriggerServerEvent('propthrow:server:throw', netId, power)
    runFlight(entity, def, netId, launchVel, ped)

    -- Halte-Zustand beenden
    stopHoldAnim(ped)
    resetHoldState()
    State.holding = false
    State.cooldownUntil = GetGameTimer() + Config.Throw.cooldownMs

    -- Rest der Wurf-Animation ausspielen lassen, danach freigeben
    local rest = anim and math.max(0, anim.duration - releaseAt) or 0
    if rest > 0 then waitBusy(math.min(rest, 600), ped, nil) end
    State.throwing = false
end

-- ============================================================================
-- 9) EFFEKTE & SCHADENSANWENDUNG
-- ============================================================================
local shardCount = 0

local function spawnShards(pos)
    local sh = Config.Glass.shards
    if not sh.enabled then return end
    local valid = {}
    for _, name in ipairs(sh.models) do
        local hash = GetHashKey(name)
        if IsModelInCdimage(hash) then valid[#valid + 1] = hash end
    end
    if #valid == 0 then return end

    local count = math.random(sh.countMin, sh.countMax)
    for _ = 1, count do
        if shardCount >= sh.maxTotal then return end
        local hash = valid[math.random(1, #valid)]
        if loadModel(hash, 1500) then
            local ox = (math.random() - 0.5) * 2.0 * sh.spread
            local oy = (math.random() - 0.5) * 2.0 * sh.spread
            -- lokale (nicht vernetzte) Objekte: jeder Client erzeugt seine eigenen Scherben
            local obj = CreateObject(hash, pos.x + ox, pos.y + oy, pos.z + 0.15, false, false, false)
            if obj and obj ~= 0 then
                localShards[obj] = true
                shardCount = shardCount + 1
                SetEntityRotation(obj, 0.0, 0.0, math.random() * 360.0, 2, true)
                PlaceObjectOnGroundProperly(obj)
                FreezeEntityPosition(obj, true)
                SetEntityCollision(obj, false, false)
                SetTimeout(sh.lifetimeMs, function()
                    if DoesEntityExist(obj) then DeleteEntity(obj) end
                    localShards[obj] = nil
                    shardCount = math.max(0, shardCount - 1)
                end)
            end
            SetModelAsNoLongerNeeded(hash)
        end
    end
end

playGlassEffects = function(pos)
    playSound(Config.Glass.sound, pos)
    for _, p in ipairs(Config.Glass.particles) do
        if loadPtfx(p.asset) then
            UseParticleFxAssetNextCall(p.asset)
            StartParticleFxNonLoopedAtCoord(p.name, pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, p.scale or 1.0, false, false, false)
        end
    end
    spawnShards(pos)
end

--- Wendet den (vom Server berechneten bzw. lokal ermittelten) Schaden auf einen Ped an.
applyPropDamage = function(ped, dmg, ragdoll, head)
    if not ped or ped == 0 or not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) then return end
    local remaining = dmg

    -- Rüstung fängt Körpertreffer zuerst ab (Kopftreffer umgehen sie)
    if not head then
        local armour = GetPedArmour(ped)
        if armour > 0 then
            local absorbed = math.min(armour, remaining)
            SetPedArmour(ped, armour - absorbed)
            remaining = remaining - absorbed
        end
    end

    if remaining > 0 then
        local hp = GetEntityHealth(ped) - remaining
        if hp <= Config.Damage.killThreshold then hp = 0 end
        SetEntityHealth(ped, hp)
    end

    if not IsPedDeadOrDying(ped, true) then
        PlayPain(ped, Config.Damage.painId, 0.0, 0)
        if ragdoll then
            local ms = head and Config.Damage.headRagdollMs or Config.Damage.ragdollMs
            SetPedToRagdoll(ped, ms, ms, 0, false, false, false)
        end
    end
end

-- ============================================================================
-- 10) EVENTS, AUFRÄUMEN, DEBUG
-- ============================================================================
RegisterNetEvent('propthrow:client:applyHit', function(kind, netId, dmg, ragdoll, head)
    local ped
    if kind == 'player' then
        ped = PlayerPedId()
    else
        local ent = NetworkGetEntityFromNetworkId(netId)
        if ent and ent ~= 0 and DoesEntityExist(ent) then ped = ent end
    end
    if ped then applyPropDamage(ped, dmg, ragdoll, head) end
end)

RegisterNetEvent('propthrow:client:hitEffect', function(x, y, z)
    playSound(Config.Sounds.pedHit, vector3(x, y, z))
end)

RegisterNetEvent('propthrow:client:glassBreak', function(x, y, z)
    CreateThread(function() playGlassEffects(vector3(x, y, z)) end)
end)

--- Synchrones Aufräumen (z. B. bei Resource-Stop): Prop lösen/löschen, Ausblendungen entfernen.
local function cleanupAll()
    if State.holding then
        local entity = State.entity
        local ped = PlayerPedId()
        State.holding = false
        TriggerServerEvent('propthrow:server:release', State.netId, 'cleanup')
        if DoesEntityExist(entity) then
            DetachEntity(entity, true, true)
            SetEntityCollision(entity, true, true)
            if State.ours then
                SetEntityAsMissionEntity(entity, true, true)
                DeleteEntity(entity)
            end
        end
        stopHoldAnim(ped)
        ClearPedSecondaryTask(ped)
        SetPedMoveRateOverride(ped, 1.0)
        resetHoldState()
    end
    for i = #hiddenLocal, 1, -1 do
        local h = hiddenLocal[i]
        RemoveModelHide(h.x, h.y, h.z, Config.WorldProps.hideRadius, h.hash, false)
        hiddenLocal[i] = nil
    end
    removeOxTarget()
end

AddEventHandler('onResourceStop', function(res)
    if res == RESOURCE then cleanupAll() end
end)

-- Start: Interaktionsmodus wählen und ausgeblendete Welt-Props vom Server laden
CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(250) end
    Wait(1000)
    setupInteraction()
    TriggerServerEvent('propthrow:server:requestSync')
end)

-- Debug: Hand-Offsets live anpassen -> /propoffset x y z rx ry rz
if Config.Debug then
    RegisterCommand(Config.DebugOffsetCommand, function(_, args)
        if not State.holding then print('Kein Prop in der Hand.') return end
        local n = {}
        for i = 1, 6 do n[i] = tonumber(args[i]) end
        for i = 1, 6 do
            if not n[i] then print('Nutzung: /' .. Config.DebugOffsetCommand .. ' x y z rx ry rz') return end
        end
        State.attachPos = vector3(n[1], n[2], n[3])
        State.attachRot = vector3(n[4], n[5], n[6])
        attachToHand(PlayerPedId(), State.entity, State.attachPos, State.attachRot)
        print(('pos = vector3(%.3f, %.3f, %.3f), rot = vector3(%.1f, %.1f, %.1f)'):format(n[1], n[2], n[3], n[4], n[5], n[6]))
    end, false)
end
