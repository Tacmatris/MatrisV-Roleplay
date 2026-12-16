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
local glassCache = {}     -- [hash] = true/false (Glas-Material erkannt)

--- Besteht das Modell aus Glas? Ein Strahl vom Kopf auf das Prop liefert das Oberflächen-Material.
local function detectGlass(entity, hash)
    if glassCache[hash] ~= nil then return glassCache[hash] end
    local ped = PlayerPedId()
    local from = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    local mn, mx = GetModelDimensions(hash)
    local result, decided = false, false
    for _, fz in ipairs({ 0.5, 0.75, 0.25 }) do
        local to = GetOffsetFromEntityInWorldCoords(entity, (mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z + (mx.z - mn.z) * fz)
        local dir = vnorm(to - from)
        local h = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x + dir.x, to.y + dir.y, to.z + dir.z, 1 + 16, ped, 0)
        local _, hit, _, _, mat, ent = GetShapeTestResultIncludingMaterial(h)
        if (hit == true or hit == 1) and ent == entity then
            decided = true
            result = Config.GlassMaterialSet[norm32(mat or 0)] == true
            dbg(('Material von %08X: %d (%s)'):format(hash, mat or 0, result and 'Glas' or 'kein Glas'))
            break
        end
    end
    if decided then glassCache[hash] = result end   -- nur cachen, wenn das Prop wirklich getroffen wurde
    return result
end

--- Definition für ein nicht konfiguriertes Modell (Config.AnyProp), inkl. Hand-Offset aus der Bounding-Box.
local function getGenericDef(hash, entity)
    local cached = genericCache[hash]
    if cached ~= nil and (cached == false or glassCache[hash] ~= nil) then return cached or nil end
    local result = false
    if Config.AnyProp.enabled and not Config.BlacklistHashes[hash] and IsModelValid(hash) then
        local mn, mx = GetModelDimensions(hash)
        local dx, dy, dz = mx.x - mn.x, mx.y - mn.y, mx.z - mn.z
        local glass = entity and detectGlass(entity, hash) or false
        local def = Config.ResolveDef(hash, { dx, dy, dz }, glass)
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
    def = getGenericDef(hash, entity)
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
local runFlight            -- Abschnitt 8 (Flug & Physik nach Wurf UND Fallenlassen)

-- ============================================================================
-- 2) SERVER-CLAIM, WELT-PROPS, NETZWERK-KONTROLLE
-- ============================================================================
local pendingClaims, claimCounter = {}, 0

RegisterNetEvent('propthrow:client:claimResult', function(reqId, ok, reason)
    local pr = pendingClaims[reqId]
    if pr then
        pendingClaims[reqId] = nil
        pr:resolve({ ok = ok, reason = reason })
    elseif ok then
        -- Freigabe kam erst nach dem Timeout: der Client hebt nichts auf -> Claim sofort zurückgeben,
        -- sonst gilt der Spieler beim Server weiter als „hält etwas“
        TriggerServerEvent('propthrow:server:release', 0, 'abort')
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
    payload.glass = def.glass == true
    local ok, reason = claim(payload)
    if not ok then
        local msg = (reason == 'taken' and 'taken') or (reason == 'gone' and 'gone') or (reason == 'far' and 'tooFar') or 'failed'
        notify(L(msg))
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
        -- Claim beim Server freigeben, sonst bleibt der Spieler als „hält etwas“ hängen
        if not State.holding then releaseClaim(0) end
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
    SetDisableBreaking(entity, false)      -- zerbrechliche GTA-Objekte dürfen kaputt gehen
    SetDisableFragDamage(entity, false)
    ActivatePhysics(entity)
end

--- Löst ein Prop von der Hand und aktiviert die Physik wieder.
local function detachProp(entity, ped)
    requestControl(entity, 300)
    DetachEntity(entity, true, true)
    wakePhysics(entity)
    SetEntityNoCollisionEntity(entity, ped, true)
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
            local v = vector3(pv.x + fwd.x * push, pv.y + fwd.y * push, pv.z - 0.2)
            local tb = (mode == 'drop') and Config.Body.dropTumble or Config.Body.dropTumble * 0.3
            local spin = vector3((math.random() - 0.5) * 2.0 * tb, (math.random() - 0.5) * 2.0 * tb, (math.random() - 0.5) * tb)
            SetEntityVelocity(entity, v.x, v.y, v.z)
            SetEntityAngularVelocity(entity, spin.x, spin.y, spin.z)
            -- gleiche Physik/Bruch-Logik wie beim Wurf (Flasche fallen lassen = kann zerspringen)
            if def then runFlight(entity, def, netId, v, ped, spin, true) end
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

-- ============================================================================
-- 8a) PHYSIK
--     Props MIT GTA-Physik: die Engine macht alles (rollen, kippen, abprallen, zerbrechen).
--     Props OHNE GTA-Physik (würden in der Luft stehen bleiben): eigene Rigid-Body-Simulation
--     ab dem ersten Frame – Schwerkraft, Abprallen, Reibung, Rollen, Umkippen. Kein Teleport.
-- ============================================================================
local UP = vector3(0.0, 0.0, 1.0)
local SUPPORT_FLAGS = 1 + 2 + 16          -- Welt, Fahrzeuge, Objekte
local noPhysicsModels = {}                -- [hash] = true: Modell hat keine Engine-Physik
local fragileCache = {}                   -- [hash] = true/false: zerbrechliches Fragment-Objekt

local function cross(a, b)
    return vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
end

local function probe(from, to, flags, ignore)
    local h = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, ignore or 0, 4)
    local _, hit, endCoords, normal, ent = GetShapeTestResult(h)
    return (hit == true or hit == 1), endCoords, normal, ent
end

-- ---- Quaternionen (x, y, z, w) – Rotation lokal -> Welt ----
local function qmul(a, b)
    return {
        x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
        z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
        w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
    }
end

local function qnormalize(q)
    local l = sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
    if l < 1e-6 then return { x = 0.0, y = 0.0, z = 0.0, w = 1.0 } end
    return { x = q.x / l, y = q.y / l, z = q.z / l, w = q.w / l }
end

local function qaxis(axis, ang)
    local s = sin(ang * 0.5)
    return { x = axis.x * s, y = axis.y * s, z = axis.z * s, w = cos(ang * 0.5) }
end

local function qrot(q, v)
    local u = vector3(q.x, q.y, q.z)
    local t = cross(u, v) * 2.0
    return v + t * q.w + cross(u, t)
end

local LOCAL_AXES = { vector3(1.0, 0.0, 0.0), vector3(0.0, 1.0, 0.0), vector3(0.0, 0.0, 1.0) }

--- Dreht q so, dass die Welt-Achse `from` ein Stück (k = 0..1) Richtung `to` zeigt.
local function rotateToward(q, from, to, k)
    local ax = cross(from, to)
    local s = #ax
    if s < 1e-4 then return q end
    local ang = math.atan(s, dot(from, to)) * k
    return qnormalize(qmul(qaxis(ax / s, ang), q))
end

--- Form des Props aus der Bounding-Box: Kugel (Ball), Zylinder (Flasche, Dose), Kiste (Rest).
local function shapeOf(entity)
    local mn, mx = GetModelDimensions(GetEntityModel(entity))
    local h = {
        math.max((mx.x - mn.x) * 0.5, 0.01),
        math.max((mx.y - mn.y) * 0.5, 0.01),
        math.max((mx.z - mn.z) * 0.5, 0.01),
    }
    local idx = { 1, 2, 3 }
    table.sort(idx, function(a, b) return h[a] < h[b] end)
    local hs, hm, hl = h[idx[1]], h[idx[2]], h[idx[3]]
    local sh = { h = h, center = (mn + mx) * 0.5, kind = 'box', radius = hs }
    if hs / hl > 0.75 then
        sh.kind, sh.radius = 'sphere', (hs + hm + hl) / 3.0
    elseif hs / hm > 0.75 then
        sh.kind, sh.radius, sh.axis, sh.halfLen = 'cylinder', (hs + hm) * 0.5, idx[3], hl
    end
    return sh
end

--- Ausdehnung des (gedrehten) Props vom Mittelpunkt in Richtung n.
local function extentAlong(sh, q, n)
    if sh.kind == 'sphere' then return sh.radius end
    if sh.kind == 'cylinder' then
        local d = abs(dot(qrot(q, LOCAL_AXES[sh.axis]), n))
        return sh.halfLen * d + sh.radius * sqrt(math.max(0.0, 1.0 - d * d))
    end
    local e = 0.0
    for i = 1, 3 do e = e + abs(dot(qrot(q, LOCAL_AXES[i]), n)) * sh.h[i] end
    return e
end

--- Kippt das Prop am Boden auf seine nächstliegende stabile Seite (Kiste: Fläche, Flasche: liegen oder stehen).
local function settleOrientation(q, sh, n, k)
    if sh.kind == 'sphere' then return q end
    if sh.kind == 'cylinder' then
        local a = qrot(q, LOCAL_AXES[sh.axis])
        local d = dot(a, n)
        if abs(d) > 0.8 then return rotateToward(q, d > 0 and a or a * -1.0, n, k) end   -- steht auf dem Boden/Deckel
        return rotateToward(q, a, vnorm(a - n * d), k)                            -- liegt auf der Seite
    end
    local best, bestD = nil, -1.0
    for i = 1, 3 do
        local a = qrot(q, LOCAL_AXES[i])
        local d = dot(a, n)
        if abs(d) > bestD then bestD, best = abs(d), (d > 0 and a or a * -1.0) end
    end
    return rotateToward(q, best, n, k)
end

--- Liegt/steht das Prop auf irgendetwas? (Mitte + 4 Ecken nach unten abtasten)
local function isSupported(entity)
    if IsEntityInWater(entity) or IsEntityAttached(entity) then return true end
    local mn, mx = GetModelDimensions(GetEntityModel(entity))
    local low = 1e9
    for i = 0, 7 do
        local w = GetOffsetFromEntityInWorldCoords(entity,
            (i & 1) == 0 and mn.x or mx.x, (i & 2) == 0 and mn.y or mx.y, (i & 4) == 0 and mn.z or mx.z)
        if w.z < low then low = w.z end
    end
    local bottom = low - Config.Body.supportMargin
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

--- Hat das Modell Engine-Physik? (Ergebnis wird pro Modell gemerkt)
local function lacksPhysics(entity)
    local hash = norm32(GetEntityModel(entity))
    if noPhysicsModels[hash] then return true end
    if IsEntityStatic(entity) then
        noPhysicsModels[hash] = true
        return true
    end
    return false
end

--- Zerbrechliches GTA-Fragment-Objekt (Kisten, Stühle, Schilder, ...)?
local function isFragile(entity)
    local hash = norm32(GetEntityModel(entity))
    if fragileCache[hash] == nil then
        local ok, hp = pcall(GetObjectFragmentDamageHealth, entity, true)
        fragileCache[hash] = ok and type(hp) == 'number' and hp > 0.0 or false
    end
    return fragileCache[hash]
end

--- Fragment-Objekt aktiv brechen lassen (zusätzlich zum Engine-Bruch bei Aufprall).
local function breakFragment(entity)
    if not DoesEntityExist(entity) then return end
    if not NetworkHasControlOfEntity(entity) then NetworkRequestControlOfEntity(entity) end
    SetDisableBreaking(entity, false)
    SetDisableFragDamage(entity, false)
    pcall(BreakObjectFragmentChild, entity, 0, false)
    pcall(DamageObjectFragmentChild, entity, 0, 1000.0)
end

--- Rigid-Body-Simulation für Props ohne Engine-Physik.
--- vel / omega: Start-Geschwindigkeit (m/s) und -Drehung (rad/s, Weltachsen)
--- onImpact(hitEnt, hitPos, speed) -> true = Prop ist zersplittert, Simulation beenden
--- Rückgabe: 'broke' | 'rest' | 'gone'
local function simulateBody(entity, def, vel, omega, ped, onImpact, ignorePedUntil)
    local B = Config.Body
    local g = Config.Physics.gravity
    local sh = shapeOf(entity)
    local qx, qy, qz, qw = GetEntityQuaternion(entity)
    local q = qnormalize({ x = qx, y = qy, z = qz, w = qw })
    local c = GetOffsetFromEntityInWorldCoords(entity, sh.center.x, sh.center.y, sh.center.z)
    local e = def.bounce or B.restitution[sh.kind]
    local drag = def.airDrag or 0.0
    local startT, restSince, lastImpact = GetGameTimer(), 0, 0
    vel = vel or vector3(0.0, 0.0, 0.0)
    omega = omega or vector3(0.0, 0.0, 0.0)

    FreezeEntityPosition(entity, true)     -- die Engine soll nicht gegen die Simulation arbeiten
    dbg('Modell ohne Engine-Physik -> Rigid-Body-Simulation', entity, sh.kind)

    local function impact(hitEnt, pos, speed, now)
        if now - lastImpact < 60 or speed < 1.0 then return false end
        lastImpact = now
        return onImpact and onImpact(hitEnt, pos, speed) or false
    end

    local result = 'rest'
    while true do
        Wait(0)
        if not DoesEntityExist(entity) then return 'gone' end
        if not NetworkHasControlOfEntity(entity) then NetworkRequestControlOfEntity(entity) end
        local now = GetGameTimer()
        local dt = math.min(GetFrameTime(), 1.0 / 30.0)

        -- 1) Kräfte: Schwerkraft, Luftwiderstand, Wind, Auftrieb
        local vx, vy, vz = vel.x, vel.y, vel.z
        if drag > 0.0 then
            local f = exp(-drag * dt)
            vx, vy, vz = vx * f, vy * f, vz * exp(-drag * 0.35 * dt)
        end
        local wx, wy = windAcceleration(def)
        vz = vz - g * dt
        if def.liftFactor then vz = vz + g * def.liftFactor * dt end
        if def.maxFallSpeed and vz < -def.maxFallSpeed then vz = -def.maxFallSpeed end
        vel = vector3(vx + wx * dt, vy + wy * dt, vz)

        -- 2) Bodenkontakt (VOR der Bewegung): Normalkraft, Hangabtrieb, Reibung, Rollen, Umkippen
        local upExt = extentAlong(sh, q, UP)
        local gh, gp, gn = probe(c + UP * 0.02, c - UP * (upExt + 0.06), SUPPORT_FLAGS, entity)
        local onGround = false
        if gh then
            local n = vnorm(gn)
            if n.z >= 0.35 and dot(vel, n) < 1.0 then
                onGround = true
                local ext = extentAlong(sh, q, n)
                -- genau auf die Oberfläche setzen: eindringen -> herausschieben, kleiner Spalt -> schließen
                local pen = dot(gp + n * ext - c, n)
                c = c + n * pen

                local vn = dot(vel, n)
                if vn < 0.0 then
                    if -vn > 1.5 then
                        if impact(0, gp, #vel, now) then result = 'broke' break end
                        vel = vel - n * (vn * (1.0 + e))       -- abprallen
                    else
                        vel = vel - n * vn                     -- aufliegen
                    end
                end

                local vnRest = dot(vel, n)
                local vt = vel - n * vnRest
                local slope = sqrt(math.max(0.0, 1.0 - n.z * n.z)) / math.max(n.z, 0.05)
                local lying = sh.kind == 'cylinder' and abs(dot(qrot(q, LOCAL_AXES[sh.axis]), n)) < 0.8

                if sh.kind == 'sphere' then
                    local vl, dec = #vt, B.rollFriction.sphere * g * n.z * dt
                    vt = (vl <= dec) and vector3(0.0, 0.0, 0.0) or vt * (1.0 - dec / vl)
                    omega = cross(n, vt) / sh.radius
                    if #vt < 0.05 and slope < B.staticSlope.sphere then vt = vector3(0.0, 0.0, 0.0) end
                elseif lying then
                    -- Flasche/Dose auf der Seite: quer zur Achse rollen, längs gleiten
                    local a = qrot(q, LOCAL_AXES[sh.axis])
                    local along = a * dot(vt, a)
                    local across = vt - along
                    local cl, cdec = #across, B.rollFriction.cylinder * g * n.z * dt
                    across = (cl <= cdec) and vector3(0.0, 0.0, 0.0) or across * (1.0 - cdec / cl)
                    local al = #along
                    local dec = B.slideFriction * g * n.z * dt
                    along = (al <= dec) and vector3(0.0, 0.0, 0.0) or along * (1.0 - dec / al)
                    vt = across + along
                    local w = cross(n, across) / sh.radius
                    local spinA = dot(w, a)
                    omega = a * spinA                            -- Drehung um die eigene Längsachse
                    if #vt < 0.05 and slope < B.staticSlope.cylinder then vt = vector3(0.0, 0.0, 0.0) end
                else
                    -- Kiste / stehender Zylinder: gleiten mit Reibung, Drehung klingt ab
                    local vl = #vt
                    local dec = B.slideFriction * g * n.z * dt
                    vt = (vl <= dec) and vector3(0.0, 0.0, 0.0) or vt * (1.0 - dec / vl)
                    if #vt < 0.05 and slope < B.staticSlope.box then vt = vector3(0.0, 0.0, 0.0) end
                    omega = omega * exp(-6.0 * dt)
                end
                local vtl = #vt
                if vtl > B.maxRollSpeed then vt = vt * (B.maxRollSpeed / vtl) end
                vel = vt + n * math.max(vnRest, 0.0)

                -- auf die nächstliegende stabile Seite kippen
                if sh.kind ~= 'sphere' then q = settleOrientation(q, sh, n, math.min(1.0, dt * B.tipSpeed)) end
            end
        end

        -- 3) Bewegung mit Kollision (Strahl vom Mittelpunkt bis zur Vorderkante)
        local step = vel * dt
        local len = #step
        local moved = false
        if len > 0.0005 then
            local dir = step / len
            local reach = extentAlong(sh, q, dir)
            local hit, hp, hn, he = probe(c, c + dir * (len + reach), Config.Flight.shapeFlags, entity)
            if hit and he == ped and now < (ignorePedUntil or 0) then hit = false end
            if hit then
                local n = vnorm(hn)
                if #n < 0.5 then n = dir * -1.0 end
                if impact(he, hp, #vel, now) then result = 'broke' break end
                -- nur um die Eindringtiefe entlang der Normalen zurückschieben (kein Seitwärts-Versatz)
                local nxt = c + step
                local pen = extentAlong(sh, q, n) + 0.002 - dot(nxt - hp, n)
                c = (pen > 0.0) and (nxt + n * pen) or nxt
                local vn = dot(vel, n)
                if vn < 0.0 then
                    local bounce = (-vn > 1.2) and e or 0.0
                    vel = vel - n * (vn * (1.0 + bounce))
                    local vt = vel - n * dot(vel, n)
                    vel = vel - vt * 0.2                         -- Reibung beim Aufprall
                    if sh.kind ~= 'sphere' then                  -- Aufprall bringt Kisten/Flaschen ins Trudeln
                        omega = omega * 0.5 + cross(n, vt) * (0.6 / math.max(sh.radius, 0.03))
                    end
                end
                moved = true
            end
        end
        if not moved then c = c + step end

        -- 4) Drehung integrieren und Pose setzen
        local w = #omega
        if w > 1e-4 then q = qnormalize(qmul(qaxis(omega / w, w * dt), q)) end
        SetEntityQuaternion(entity, q.x, q.y, q.z, q.w)
        local off = qrot(q, sh.center)
        SetEntityCoordsNoOffset(entity, c.x - off.x, c.y - off.y, c.z - off.z, false, false, false)

        -- 5) Ende: Ruhe, Wasser, Weltgrenze, Sicherheitslimit
        if onGround and #vel < 0.05 and w < 0.3 then
            if restSince == 0 then restSince = now elseif now - restSince >= B.restMs then break end
        else
            restSince = 0
        end
        if IsEntityInWater(entity) or c.z < -150.0 or now - startT > B.maxSimMs then break end
    end

    if result ~= 'broke' and DoesEntityExist(entity) then
        SetEntityVelocity(entity, 0.0, 0.0, 0.0)
        FreezeEntityPosition(entity, false)
        ActivatePhysics(entity)
    end
    return result
end

--- Nachkontrolle eines losgelassenen Props: bleibt es irgendwann in der Luft stehen,
--- wird die Physik geweckt bzw. die Simulation übernimmt (fällt von dort aus normal herunter).
local function settleWatch(entity, def, ped)
    CreateThread(function()
        local B = Config.Body
        local untilT = GetGameTimer() + B.watchMs
        local stillSince, woke = 0, false
        while GetGameTimer() < untilT do
            Wait(50)
            if not DoesEntityExist(entity) or IsEntityAttached(entity) then return end
            local now = GetGameTimer()
            if GetEntitySpeed(entity) < B.stillSpeed then
                if stillSince == 0 then
                    stillSince = now
                elseif now - stillSince >= B.stillMs then
                    if isSupported(entity) then return end
                    if not woke and not lacksPhysics(entity) then
                        woke = true
                        requestControl(entity, 200)
                        wakePhysics(entity)
                        SetEntityVelocity(entity, 0.0, 0.0, -0.3)
                        stillSince = 0
                    else
                        noPhysicsModels[norm32(GetEntityModel(entity))] = true
                        simulateBody(entity, def, GetEntityVelocity(entity), nil, ped, nil, 0)
                        return
                    end
                end
            else
                stillSince = 0
            end
        end
    end)
end

--- Flug & Physik nach Wurf ODER Fallenlassen (eigener Thread).
--- spin = Startdrehung (rad/s, Weltachsen), isDrop = fallen gelassen / abgelegt
runFlight = function(entity, def, netId, launchVel, ped, spin, isDrop)
    CreateThread(function()
        local cfgT, cfgF, B = Config.Throw, Config.Flight, Config.Body
        local startT = GetGameTimer()
        local lastPos = GetEntityCoords(entity)
        local launchSpeed = #launchVel
        local prevSpeed = launchSpeed
        local phase = math.random() * 6.2831
        local radius = def.capsuleRadius or 0.08
        local breakThreshold = def.breakSpeedThreshold or Config.Glass.breakSpeedThreshold
        local fragile = isFragile(entity)
        local usesForces = (def.airDrag or 0.0) > 0.001 or (def.windFactor or 0.0) > 0.0 or def.flutter ~= nil or def.liftFactor ~= nil
        local g = Config.Physics.gravity
        local frames, restSince, lastImpactT, nextWobble = 0, 0, 0, 0
        local reportedHit, broke, simulated = false, false, false
        local stillSince, supportOk = 0, false
        local pendingTest, pendingFrom = nil, nil
        spin = spin or vector3(0.0, 0.0, 0.0)

        -- Ruckelfrei für alle: Besitzer wechselt während des Flugs nicht, Position wird präzise geblendet
        if netId and netId ~= 0 then
            SetNetworkIdCanMigrate(netId, false)
            NetworkUseHighPrecisionBlending(netId, true)
        end

        --- Gemeinsame Aufprall-Logik (Engine-Physik UND Simulation). true = Prop ist zersplittert.
        local function onImpact(hitEnt, impactPos, impactSpeed)
            local isPedHit = hitEnt and hitEnt ~= 0 and DoesEntityExist(hitEnt) and GetEntityType(hitEnt) == 1
            if isPedHit and not reportedHit then
                reportedHit = reportPedHit(hitEnt, impactPos, impactSpeed, def, ped)
            end
            -- Glas/Flaschen zersplittern – auf Peds ebenso wie auf Boden/Wand/Fahrzeug/Objekt
            if def.breakable and impactSpeed >= breakThreshold then
                breakGlass(entity, impactPos, netId)
                return true
            end
            -- zerbrechliche GTA-Objekte (Fragmente) brechen
            if fragile and impactSpeed >= Config.Break.fragSpeed then
                breakFragment(entity)
            end
            return false
        end

        local function simulate(vel, omega)
            simulated = true
            local res = simulateBody(entity, def, vel, omega, ped, onImpact, GetGameTimer() + cfgT.ignoreThrowerMs)
            return res ~= 'rest'
        end

        -- Modell ohne Engine-Physik? -> Simulation sofort ab dem ersten Frame (kein Stocken)
        if lacksPhysics(entity) then
            broke = simulate(launchVel, spin)
        end

        while not simulated do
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

            -- b) Startgeschwindigkeit absichern (Detach kann sie im ersten Frame verschlucken).
            --    Bewegt sich das Prop danach immer noch nicht, hat das Modell keine Engine-Physik:
            --    dann übernimmt sofort die Simulation – mit der vollen Wurfgeschwindigkeit.
            if frames <= 4 and launchSpeed > 0.3 and speed < launchSpeed * 0.35 then
                if frames == 1 and hasControl then
                    SetEntityVelocity(entity, launchVel.x, launchVel.y, launchVel.z)
                    SetEntityAngularVelocity(entity, spin.x, spin.y, spin.z)
                elseif frames >= 3 then
                    noPhysicsModels[norm32(GetEntityModel(entity))] = true
                    broke = simulate(launchVel, spin)
                    break
                end
            end

            -- c) Luftwiderstand, Wind, Flattern, Auftrieb (nur in der Luft, nur beim Wurf)
            if hasControl and usesForces and elapsed > 40 and GetEntityHeightAboveGround(entity) > 0.12 then
                local vel = GetEntityVelocity(entity)
                local vx, vy, vz = vel.x, vel.y, vel.z
                local t = elapsed / 1000.0
                local drag = def.airDrag or 0.0
                if drag > 0.0 then
                    local f = exp(-drag * dt)
                    vx, vy = vx * f, vy * f
                    vz = vz * exp(-drag * 0.35 * dt)
                end
                local wx, wy = windAcceleration(def)
                vx, vy = vx + wx * dt, vy + wy * dt
                local fl = def.flutter
                if fl then
                    local s = sin(t * fl.freq + phase) * fl.amp
                    local hl = sqrt(vx * vx + vy * vy)
                    local px, py
                    if hl > 0.05 then px, py = -vy / hl, vx / hl else px, py = cos(phase), sin(phase) end
                    vx, vy = vx + px * s * dt, vy + py * s * dt
                    vz = vz + cos(t * fl.freq * 0.7 + phase) * fl.amp * 0.5 * dt
                    if now >= nextWobble then
                        nextWobble = now + (fl.wobbleMs or 140)
                        local av = def.angularVelocity
                        SetEntityAngularVelocity(entity,
                            (math.random() - 0.5) * 2.0 * av.x,
                            (math.random() - 0.5) * 2.0 * av.y,
                            (math.random() - 0.5) * 2.0 * av.z)
                    end
                end
                if def.liftFactor then vz = vz + g * def.liftFactor * dt end
                if def.maxFallSpeed and vz < -def.maxFallSpeed then vz = -def.maxFallSpeed end
                SetEntityVelocity(entity, vx, vy, vz)
            end

            -- d) Treffer-/Aufprall-Erkennung: Swept-Capsule (asynchron, blockiert den Flug nie)
            local hit, hitPos, hitEnt = false, nil, 0
            if pendingTest then
                local retval, h, endCoords, _, ent = GetShapeTestResult(pendingTest)
                if retval ~= 1 then
                    pendingTest = nil
                    if retval == 2 and (h == true or h == 1) then
                        hit, hitPos, hitEnt = true, endCoords, ent
                        if hitEnt == ped and elapsed < cfgT.ignoreThrowerMs then hit = false end
                    end
                end
            end
            if not pendingTest and #(pos - lastPos) > 0.004 then
                local from = pendingFrom or lastPos
                pendingTest = StartShapeTestCapsule(from.x, from.y, from.z, pos.x, pos.y, pos.z, radius, cfgF.shapeFlags, entity, 7)
                pendingFrom = pos
            end
            local collided = elapsed > cfgF.collisionGraceMs and HasEntityCollidedWithAnything(entity)
            local impactSpeed = math.max(prevSpeed, speed)

            if (hit or collided) and impactSpeed > cfgF.minImpactSpeed and (now - lastImpactT) > 60 then
                lastImpactT = now
                if onImpact(hit and hitEnt or 0, (hit and hitPos) or pos, impactSpeed) then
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

            -- e) Bleibt das Prop später in der Luft stehen (Physik eingeschlafen/eingefroren)?
            --    -> Simulation übernimmt mit der aktuellen Geschwindigkeit (fällt von dort weiter)
            if elapsed > 60 and speed < B.stillSpeed then
                if stillSince == 0 then
                    stillSince = now
                elseif not supportOk and now - stillSince >= B.stillMs then
                    if isSupported(entity) then
                        supportOk = true
                    else
                        broke = simulate(GetEntityVelocity(entity), nil)
                        break
                    end
                end
            else
                stillSince, supportOk = 0, false
            end

            -- f) Ende: Ruhe oder Zeitlimit (rollende Props dürfen weiterrollen – die Engine übernimmt)
            prevSpeed = speed
            lastPos = pos
            if elapsed >= cfgT.maxFlightMs then break end
            if elapsed > 600 and speed < cfgT.restSpeed and (supportOk or speed >= B.stillSpeed) then
                if restSince == 0 then restSince = now
                elseif now - restSince > cfgT.restHoldMs then break end
            else
                restSince = 0
            end
        end

        if netId and netId ~= 0 and not broke then SetNetworkIdCanMigrate(netId, true) end
        if not broke then
            TriggerServerEvent('propthrow:server:landed', netId)
            -- Nachkontrolle (nur nötig, wenn die Engine-Physik das Prop bewegt hat)
            if not simulated and DoesEntityExist(entity) then settleWatch(entity, def, ped) end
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
    runFlight(entity, def, netId, launchVel, ped, w, false)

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
