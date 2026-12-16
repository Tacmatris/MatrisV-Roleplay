--[[
    ============================================================================
    prop_throw – server/main.lua
    ============================================================================
    Aufgaben:
      * Prop-Freigabe (Claim): ein Prop kann immer nur von EINEM Spieler gehalten werden
      * Validierung aller Client-Meldungen (Würfe, Treffer, Glasbruch) – der Client entscheidet
        nie selbst über Schaden, der Server berechnet ihn aus den Config-Werten neu
      * Synchronisation von Trefferschaden, Glasbruch-Effekten und Welt-Prop-Zuständen
      * Aufräumen (Disconnect, liegen gelassene Props, Resource-Stop)
    Voraussetzung: OneSync.
]]

local Config = Config
local RESOURCE = GetCurrentResourceName()

-- ============================================================================
-- Zustände
-- ============================================================================
local players    = {}   -- [src] = { holding = {kind,netId,model,worldId}|nil, flight = {...}|nil, last = {} }
local netClaims  = {}   -- [netId] = src      (wer hält das Prop gerade)
local ours       = {}   -- [netId] = { dropped = ms|nil }  (vom Script erzeugte Props -> dürfen aufgeräumt werden)
local worldHidden = {}  -- [id] = { hash, x, y, z, expire = ms|nil }
local worldCounter = 0

local function dbg(...)
    if Config.Debug then print(('^3[%s]^7'):format(RESOURCE), ...) end
end

local function P(src)
    local p = players[src]
    if not p then
        p = { holding = nil, flight = nil, last = {} }
        players[src] = p
    end
    return p
end

--- Einfaches Rate-Limit pro Spieler und Event-Typ.
local function rateOk(src, key, ms)
    local p = P(src)
    local now = GetGameTimer()
    local last = p.last[key]
    if last and (now - last) < ms then return false end
    p.last[key] = now
    return true
end

local function isNum(v) return type(v) == 'number' and v == v and v > -1e7 and v < 1e7 end

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function pedOf(src)
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 and DoesEntityExist(ped) then return ped end
    return nil
end

local function setHoldingState(src, model)
    pcall(function() Player(src).state:set('propThrowHolding', model, true) end)
end

--- Sendet ein Event an alle Spieler im Radius um center (optional ohne exclude).
local function broadcastNear(center, radius, event, exclude, ...)
    for _, id in ipairs(GetPlayers()) do
        local sid = tonumber(id)
        if sid and sid ~= exclude then
            local ped = pedOf(sid)
            if ped and #(GetEntityCoords(ped) - center) <= radius then
                TriggerClientEvent(event, sid, ...)
            end
        end
    end
end

local function deleteNet(netId)
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
end

-- So lange nach dem Claim gilt ein Prop als „wird gerade aufgehoben“ (Dreh- + Bück-Animation)
local CLAIM_GRACE_MS = 6000

--- Hält der Spieler das Prop WIRKLICH noch? (Claim frisch ODER Prop hängt an seinem Ped)
local function holdingIsReal(src, h)
    if not h then return false end
    if (GetGameTimer() - (h.t or 0)) < CLAIM_GRACE_MS then return true end
    if not h.netId then return false end
    local ent = NetworkGetEntityFromNetworkId(h.netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return false end
    local ped = pedOf(src)
    if not ped then return false end
    local ok, attachedTo = pcall(GetEntityAttachedTo, ent)
    if ok and attachedTo and attachedTo ~= 0 then return attachedTo == ped end
    -- Fallback: Prop direkt am Spieler
    return #(GetEntityCoords(ent) - GetEntityCoords(ped)) < 2.5
end

-- Vorwärtsdeklaration (weiter unten definiert)
local clearHolding

-- ============================================================================
-- Welt-Props (nicht vernetzte Map-Props): ausblenden / wiederherstellen
-- ============================================================================
local function hideWorld(hash, x, y, z, exceptSrc)
    worldCounter = worldCounter + 1
    local id = worldCounter
    local respawn = Config.WorldProps.respawnSeconds
    worldHidden[id] = {
        hash = hash, x = x, y = y, z = z,
        expire = respawn > 0 and (GetGameTimer() + respawn * 1000) or nil,
    }
    -- Der aufhebende Spieler blendet lokal selbst aus, alle anderen bekommen das Event.
    for _, pid in ipairs(GetPlayers()) do
        local sid = tonumber(pid)
        if sid and sid ~= exceptSrc then
            TriggerClientEvent('propthrow:client:hideWorld', sid, hash, x, y, z)
        end
    end
    return id
end

local function restoreWorld(id)
    local w = worldHidden[id]
    if not w then return end
    worldHidden[id] = nil
    TriggerClientEvent('propthrow:client:restoreWorld', -1, w.hash, w.x, w.y, w.z)
end

-- Respawn-Timer für ausgeblendete Welt-Props
CreateThread(function()
    while true do
        Wait(10000)
        local now = GetGameTimer()
        for id, w in pairs(worldHidden) do
            if w.expire and now >= w.expire then restoreWorld(id) end
        end
    end
end)

-- Aufräumen liegen gelassener, selbst erzeugter Props
CreateThread(function()
    while true do
        Wait(30000)
        local life = Config.Cleanup.droppedLifetimeSeconds
        if life > 0 then
            local now = GetGameTimer()
            for netId, info in pairs(ours) do
                if not netClaims[netId] and info.dropped and (now - info.dropped) > life * 1000 then
                    deleteNet(netId)
                    ours[netId] = nil
                    dbg('Prop aufgeräumt', netId)
                end
            end
        end
    end
end)

-- ============================================================================
-- Claim (Aufheben)
-- ============================================================================
local function reply(src, reqId, ok, reason)
    TriggerClientEvent('propthrow:client:claimResult', src, reqId, ok, reason)
end

RegisterNetEvent('propthrow:server:claim', function(reqId, payload)
    local src = source
    if type(reqId) ~= 'number' or type(payload) ~= 'table' then return end
    if not rateOk(src, 'claim', Config.Server.claimCooldownMs) then return reply(src, reqId, false, 'rate') end

    local p = P(src)
    -- Der Client fragt nur an, wenn er NICHTS in der Hand hat -> ein noch gespeicherter
    -- Halte-Zustand ist verwaist (Timeout, Fehler, verlorene Meldung) und wird aufgeräumt.
    if p.holding then clearHolding(src) end

    -- Konfiguriertes Prop ODER (Config.AnyProp) beliebiges Objekt; Maße werden in ResolveDef begrenzt
    local hash = tonumber(payload.hash)
    if not hash and type(payload.model) == 'string' and Config.PropsByName[payload.model] then
        hash = Config.PropsByName[payload.model].hash
    end
    local def = hash and Config.ResolveDef(hash, payload.dims, payload.glass == true) or nil
    if not def then return reply(src, reqId, false, 'invalid') end

    local ped = pedOf(src)
    if not ped then return reply(src, reqId, false, 'invalid') end
    local pcoords = GetEntityCoords(ped)
    local maxDist = Config.Server.maxPickupDistance

    if payload.kind == 'net' then
        local netId = tonumber(payload.netId)
        if not netId then return reply(src, reqId, false, 'invalid') end
        local holder = netClaims[netId]
        if holder then
            local hp = players[holder]
            if holder ~= src and hp and hp.holding and hp.holding.netId == netId and holdingIsReal(holder, hp.holding) then
                return reply(src, reqId, false, 'taken')
            end
            -- verwaister Claim (Spieler hält es nicht mehr / ist weg) -> freigeben
            netClaims[netId] = nil
            if hp and hp.holding and hp.holding.netId == netId then clearHolding(holder) end
        end
        local ent = NetworkGetEntityFromNetworkId(netId)
        if not ent or ent == 0 or not DoesEntityExist(ent) then return reply(src, reqId, false, 'invalid') end
        if (GetEntityModel(ent) & 0xFFFFFFFF) ~= def.hash then return reply(src, reqId, false, 'invalid') end
        if #(GetEntityCoords(ent) - pcoords) > maxDist then return reply(src, reqId, false, 'far') end

        netClaims[netId] = src
        p.holding = { kind = 'net', netId = netId, model = def.model, hash = def.hash, def = def, t = GetGameTimer() }

    elseif payload.kind == 'world' then
        if not (isNum(payload.x) and isNum(payload.y) and isNum(payload.z)) then return reply(src, reqId, false, 'invalid') end
        local pos = vector3(payload.x, payload.y, payload.z)
        if #(pos - pcoords) > maxDist then return reply(src, reqId, false, 'far') end

        -- Doppelte Aufheb-Versuche auf dasselbe Welt-Prop abfangen
        for wid, w in pairs(worldHidden) do
            if w.hash == def.hash and #(vector3(w.x, w.y, w.z) - pos) < Config.WorldProps.dedupeRadius then
                local hp = w.holder and players[w.holder]
                if hp and hp.holding and hp.holding.worldId == wid and not hp.holding.netId
                    and holdingIsReal(w.holder, hp.holding) then
                    return reply(src, reqId, false, 'taken')     -- wird in diesem Moment aufgehoben
                end
                -- Original wurde längst aufgehoben, ist bei diesem Spieler aber noch sichtbar -> ausblenden
                TriggerClientEvent('propthrow:client:hideWorld', src, w.hash, w.x, w.y, w.z)
                return reply(src, reqId, false, 'gone')
            end
        end

        local id = hideWorld(def.hash, pos.x, pos.y, pos.z, src)
        worldHidden[id].holder = src
        p.holding = { kind = 'world', netId = nil, model = def.model, hash = def.hash, def = def, worldId = id, t = GetGameTimer() }
    else
        return reply(src, reqId, false, 'invalid')
    end

    setHoldingState(src, def.model)
    reply(src, reqId, true)
end)

--- Übernimmt die NetID des vernetzten Ersatz-Props eines Welt-Props in den Halte-Zustand.
local function adoptWorldCopy(src, h, netId)
    if not h or h.kind ~= 'world' or h.netId or not netId then return end
    if netClaims[netId] and netClaims[netId] ~= src then return end
    h.netId = netId
    netClaims[netId] = src
    ours[netId] = ours[netId] or {}
    if h.worldId and worldHidden[h.worldId] then worldHidden[h.worldId].holder = nil end
end

--- Der Client hat das vernetzte Ersatz-Prop für ein Welt-Prop erzeugt und meldet dessen NetID.
--- Die Entity ist beim Server oft noch nicht angekommen (OneSync) -> sofort übernehmen,
--- das Modell wird geprüft, sobald sie existiert.
RegisterNetEvent('propthrow:server:attached', function(netId)
    local src = source
    local p = players[src]
    netId = tonumber(netId)
    if not p or not p.holding or not netId then return end
    local h = p.holding
    adoptWorldCopy(src, h, netId)
    if h.netId ~= netId then return end

    CreateThread(function()
        for _ = 1, 50 do
            local ent = NetworkGetEntityFromNetworkId(netId)
            if ent and ent ~= 0 and DoesEntityExist(ent) then
                if (GetEntityModel(ent) & 0xFFFFFFFF) ~= h.hash then
                    dbg('Ersatz-Prop mit falschem Modell gemeldet', src, netId)
                    if netClaims[netId] == src then netClaims[netId] = nil end
                    ours[netId] = nil
                end
                return
            end
            Wait(100)
        end
    end)
end)

--- Prop losgelassen (fallen lassen, ablegen, Abbruch, Tod, Fahrzeug, Resource-Stop).
RegisterNetEvent('propthrow:server:release', function(netId, reason)
    local src = source
    local p = players[src]
    if not p or not p.holding then return end
    local h = p.holding
    if reason ~= 'abort' then adoptWorldCopy(src, h, tonumber(netId)) end
    p.holding = nil
    setHoldingState(src, nil)

    if h.netId then
        netClaims[h.netId] = nil
        if ours[h.netId] and reason ~= 'abort' then ours[h.netId].dropped = GetGameTimer() end
        -- Fallen lassen / Ablegen = kurzer „Flug“: Glas kann zerspringen, Treffer zählen
        if (reason == 'drop' or reason == 'putdown') and h.def then
            p.flight = { netId = h.netId, model = h.model, def = h.def, t = GetGameTimer(), hit = false, power = Config.Throw.minPower }
        end
    elseif h.kind == 'world' and h.worldId then
        -- Aufheben wurde abgebrochen, bevor das Ersatz-Prop existierte -> Original wieder einblenden
        restoreWorld(h.worldId)
    end
end)

-- ============================================================================
-- Wurf
-- ============================================================================
RegisterNetEvent('propthrow:server:throw', function(netId, power)
    local src = source
    local p = players[src]
    if not p or not p.holding then return end
    local h = p.holding
    netId = tonumber(netId)
    adoptWorldCopy(src, h, netId)
    if not netId or h.netId ~= netId then return end

    p.holding = nil
    setHoldingState(src, nil)
    netClaims[netId] = nil
    if ours[netId] then ours[netId].dropped = GetGameTimer() end

    p.flight = {
        netId = netId,
        model = h.model,
        def   = h.def,
        t     = GetGameTimer(),
        hit   = false,
        power = clamp(tonumber(power) or 1.0, Config.Throw.minPower, Config.Throw.maxPower),
    }
end)

RegisterNetEvent('propthrow:server:landed', function(netId)
    local src = source
    local p = players[src]
    if not p or not p.flight then return end
    if p.flight.netId == tonumber(netId) then
        if ours[p.flight.netId] then ours[p.flight.netId].dropped = GetGameTimer() end
        p.flight = nil
    end
end)

--- Gültiger, laufender Flug des Spielers (Zeitfenster inkl. Toleranz) oder nil.
local function activeFlight(src)
    local p = players[src]
    local f = p and p.flight
    if not f then return nil end
    if (GetGameTimer() - f.t) > (Config.Throw.maxFlightMs + 1500) then
        p.flight = nil
        return nil
    end
    return f
end

-- ============================================================================
-- Treffer auf Spieler / NPC
-- payload = { kind = 'player'|'ped', target = serverId|netId, speed = number, head = bool }
-- ============================================================================
RegisterNetEvent('propthrow:server:hit', function(payload)
    local src = source
    if type(payload) ~= 'table' then return end
    if not rateOk(src, 'hit', Config.Server.hitCooldownMs) then return end

    local f = activeFlight(src)
    if not f or f.hit then return end
    local def = f.def
    if not def then return end

    local speed = tonumber(payload.speed)
    if not speed or speed ~= speed then return end
    speed = clamp(speed, 0.0, Config.Damage.maxImpactSpeed)
    local head = payload.head == true

    local dmg = Config.ComputeDamage(def, speed, head)
    if dmg <= 0 then return end

    local srcPed = pedOf(src)
    if not srcPed then return end
    local srcCoords = GetEntityCoords(srcPed)
    local ragdoll = Config.ShouldRagdoll(def, speed, head)

    if payload.kind == 'player' then
        local target = tonumber(payload.target)
        if not target then return end
        if target == src and not Config.Damage.allowSelfHit then return end
        if not Config.Damage.pvp and target ~= src then return end
        local tped = pedOf(target)
        if not tped then return end
        local tcoords = GetEntityCoords(tped)
        if #(tcoords - srcCoords) > Config.Server.maxHitDistance then return end

        f.hit = true
        TriggerClientEvent('propthrow:client:applyHit', target, 'player', 0, dmg, ragdoll, head, src)
        broadcastNear(tcoords, 60.0, 'propthrow:client:hitEffect', nil, tcoords.x, tcoords.y, tcoords.z)

    elseif payload.kind == 'ped' then
        local netId = tonumber(payload.target)
        if not netId then return end
        local ent = NetworkGetEntityFromNetworkId(netId)
        if not ent or ent == 0 or not DoesEntityExist(ent) then return end
        if GetEntityType(ent) ~= 1 or IsPedAPlayer(ent) then return end
        local tcoords = GetEntityCoords(ent)
        if #(tcoords - srcCoords) > Config.Server.maxHitDistance then return end

        -- Der Besitzer des NPCs wendet den Schaden an (nur der darf SetEntityHealth sicher setzen)
        local owner = NetworkGetEntityOwner(ent)
        if not owner or owner <= 0 then owner = src end

        f.hit = true
        TriggerClientEvent('propthrow:client:applyHit', owner, 'ped', netId, dmg, ragdoll, head, src)
        broadcastNear(tcoords, 60.0, 'propthrow:client:hitEffect', nil, tcoords.x, tcoords.y, tcoords.z)
    end
end)

-- ============================================================================
-- Glasbruch -> an alle Spieler in der Nähe synchronisieren (Sound, Partikel, Scherben)
-- ============================================================================
RegisterNetEvent('propthrow:server:glassBreak', function(netId, x, y, z)
    local src = source
    if not (isNum(x) and isNum(y) and isNum(z)) then return end

    local f = activeFlight(src)
    if not f or f.netId ~= tonumber(netId) then return end
    local def = f.def
    if not def or not def.breakable then return end

    local ped = pedOf(src)
    if not ped then return end
    local pos = vector3(x, y, z)
    if #(GetEntityCoords(ped) - pos) > Config.Server.maxBreakDistance then return end

    -- Flug ist damit beendet; das Prop selbst hat der Werfer-Client bereits gelöscht,
    -- der Server löscht zur Sicherheit nach (falls die Kontrolle migriert war).
    players[src].flight = nil
    ours[f.netId] = nil
    SetTimeout(500, function() deleteNet(f.netId) end)

    broadcastNear(pos, Config.Glass.syncRadius, 'propthrow:client:glassBreak', src, pos.x, pos.y, pos.z)
end)

-- ============================================================================
-- Sync für neu verbundene Spieler (ausgeblendete Welt-Props)
-- ============================================================================
--- Gibt einen (evtl. verwaisten) Halte-Zustand eines Spielers frei.
clearHolding = function(src)
    local p = players[src]
    if not p or not p.holding then return end
    local h = p.holding
    p.holding = nil
    setHoldingState(src, nil)
    if h.netId then
        netClaims[h.netId] = nil
        if ours[h.netId] then ours[h.netId].dropped = GetGameTimer() end
    elseif h.kind == 'world' and h.worldId then
        restoreWorld(h.worldId)
    end
end

RegisterNetEvent('propthrow:server:requestSync', function()
    local src = source
    if not rateOk(src, 'sync', 2000) then return end
    -- Ein frisch gestarteter Client hält garantiert nichts: verwaiste Zustände (Script-Neustart, Crash) aufräumen
    clearHolding(src)
    if players[src] then players[src].flight = nil end
    local list = {}
    for _, w in pairs(worldHidden) do
        list[#list + 1] = { w.hash, w.x, w.y, w.z }
    end
    TriggerClientEvent('propthrow:client:syncWorld', src, list)
end)

-- ============================================================================
-- Aufräumen
-- ============================================================================
AddEventHandler('playerDropped', function()
    local src = source
    local p = players[src]
    if not p then return end
    local h = p.holding
    if h then
        if h.netId then
            netClaims[h.netId] = nil
            if ours[h.netId] then
                if Config.Cleanup.deleteOnDisconnect then
                    deleteNet(h.netId)
                    ours[h.netId] = nil
                else
                    ours[h.netId].dropped = GetGameTimer()
                end
            end
        elseif h.kind == 'world' and h.worldId then
            restoreWorld(h.worldId)
        end
    end
    players[src] = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RESOURCE then return end
    for netId in pairs(ours) do deleteNet(netId) end
    for _, id in ipairs(GetPlayers()) do setHoldingState(tonumber(id), nil) end
end)
