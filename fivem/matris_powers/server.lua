-- =====================================================================
--  matris_powers | Server
--  Der Server entscheidet, WER etwas darf, und verteilt Effekte weiter.
--  Jedes Event läuft durch Guard(): Discord-ID, Rate-Limit, aktive Kraft.
-- =====================================================================

local PREFIX = 'matris_powers:'

local allowedIds = {}
for _, id in ipairs(Config.AllowedDiscords) do
    allowedIds[id:lower()] = true
end

local powerById = {}
for _, power in ipairs(Config.Powers) do
    powerById[power.id] = power
end

-- Dauerhaft sichtbare Kräfte. Liegen im GlobalState, damit auch Spieler sie
-- sehen, die später joinen oder in Reichweite kommen. Nur der Server kann schreiben.
local LOOP_POWERS = { shield = true, speed = true }

-- Welcher Effekt gehört zu welcher Kraft (alles andere wird verworfen)
local FX_POWER = {
    fireball = 'fireball', punch = 'punch', kick = 'kick',
    lightning = 'lightning', slam = 'slam', landing = 'landing', boost = 'fly',
    blink = 'blink', emp = 'emp', scream = 'scream', shieldhit = 'shield', grip = 'telekinesis',
}

local BEAM_POWER = { laser = true, freeze = true, telekinesis = true }

local active = {}    -- [Spieler-ID] = { [kraft] = true }
local buckets = {}   -- [Spieler-ID] = Rate-Limit
local lastWarn = {}  -- [Spieler-ID] = Zeitpunkt der letzten Warnung

-- ---------------------------------------------------------------------
--  Berechtigung
-- ---------------------------------------------------------------------

local function HasAccess(src)
    src = tonumber(src)
    if not src or src <= 0 then return false end

    for _, identifier in ipairs(GetPlayerIdentifiers(src)) do
        if allowedIds[identifier:lower()] then return true end
    end
    return false
end

local function Notify(src, kind, text)
    TriggerClientEvent('ox_lib:notify', src, { title = 'Superkräfte', description = text, type = kind })
end

-- Token-Bucket: kurze Spitzen sind erlaubt, Dauer-Spam nicht
local function WithinRate(src)
    local now = GetGameTimer()
    local limit = Config.Security.EventsPerSecond
    local bucket = buckets[src]
    if not bucket then
        bucket = { tokens = limit, last = now }
        buckets[src] = bucket
    end

    bucket.tokens = math.min(limit, bucket.tokens + (now - bucket.last) / 1000 * limit)
    bucket.last = now
    if bucket.tokens < 1 then return false end

    bucket.tokens = bucket.tokens - 1
    return true
end

local function ReportAbuse(src, eventName)
    local now = GetGameTimer()
    if lastWarn[src] and now - lastWarn[src] < 10000 then return end
    lastWarn[src] = now

    print(('^1[matris_powers] Unbefugter Zugriff: %s (ID %s) hat "%s" ausgelöst^0'):format(GetPlayerName(src) or '?', src, eventName))
    if Config.Security.KickOnAbuse then
        DropPlayer(tostring(src), 'Unbefugter Zugriff')
    end
end

-- Zentrale Prüfung. powerId = nil prüft nur Berechtigung und Rate-Limit.
local function Guard(src, eventName, powerId)
    if not HasAccess(src) then
        ReportAbuse(src, eventName)
        return false
    end
    if not WithinRate(src) then return false end
    return powerId == nil or (active[src] ~= nil and active[src][powerId] == true)
end

-- Registriert ein Client->Server-Event, das IMMER geprüft wird.
-- getPower liefert die Kraft, die aktiv sein muss (false = ungültige Daten).
local function OnSecure(name, getPower, handler)
    RegisterNetEvent(PREFIX .. 'server:' .. name, function(...)
        local src = source
        local powerId = getPower and getPower(...)
        if powerId == false then
            -- Ungültige Daten: trotzdem prüfen, damit Unbefugte gemeldet werden
            Guard(src, name)
            return
        end
        if Guard(src, name, powerId) then handler(src, ...) end
    end)
end

-- ---------------------------------------------------------------------
--  Prüfung eingehender Daten
-- ---------------------------------------------------------------------

local function IsVec(v)
    return type(v) == 'vector3'
        and v.x == v.x and v.y == v.y and v.z == v.z -- NaN ausschließen
        and math.abs(v.x) < 20000 and math.abs(v.y) < 20000 and math.abs(v.z) < 20000
end

local function Clamp(value, max)
    if type(value) ~= 'number' or value ~= value or value <= 0 then return nil end
    return math.min(value, max)
end

local function CasterCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

-- Netz-ID in Entity auflösen, nur wenn nah genug und in derselben Dimension
local function ResolveTarget(src, origin, netId)
    if math.type(netId) ~= 'integer' or netId <= 0 then return nil end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    if GetEntityRoutingBucket(entity) ~= GetPlayerRoutingBucket(src) then return nil end
    if #(GetEntityCoords(entity) - origin) > Config.Security.MaxTargetDistance then return nil end
    return entity
end

-- ---------------------------------------------------------------------
--  Verteilen an Spieler im Umkreis
-- ---------------------------------------------------------------------

local function Broadcast(src, origin, eventName, ...)
    local bucket = GetPlayerRoutingBucket(src)
    for _, playerId in ipairs(GetPlayers()) do
        local target = tonumber(playerId)
        if target ~= src and GetPlayerRoutingBucket(playerId) == bucket then
            local ped = GetPlayerPed(playerId)
            if ped and ped ~= 0 and #(GetEntityCoords(ped) - origin) <= Config.SyncRange then
                TriggerClientEvent(PREFIX .. 'client:' .. eventName, target, src, ...)
            end
        end
    end
end

-- ---------------------------------------------------------------------
--  Zeitlich begrenzte Zustände: Einfrieren und EMP
--  Der Server führt die Uhr. Wechselt ein NPC den Besitzer oder verlässt der
--  Anwender den Server, wird trotzdem zuverlässig wieder aufgetaut.
-- ---------------------------------------------------------------------

local statuses = {}
local statusThread = false

local function SendStatus(entity, netId, kind, state)
    local owner = NetworkGetEntityOwner(entity)
    if owner and owner > 0 then
        TriggerClientEvent(PREFIX .. 'client:status', owner, netId, kind, state)
    elseif kind == 'freeze' then
        FreezeEntityPosition(entity, state)
    end
end

local function SetStatus(entity, netId, kind, duration)
    local key = kind .. netId
    local isNew = statuses[key] == nil
    statuses[key] = { entity = entity, netId = netId, kind = kind, expires = GetGameTimer() + duration }
    if isNew then SendStatus(entity, netId, kind, true) end

    if statusThread then return end
    statusThread = true
    CreateThread(function()
        while next(statuses) do
            Wait(250)
            local now = GetGameTimer()
            for statusKey, status in pairs(statuses) do
                if not DoesEntityExist(status.entity) or NetworkGetNetworkIdFromEntity(status.entity) ~= status.netId then
                    statuses[statusKey] = nil
                elseif now >= status.expires then
                    statuses[statusKey] = nil
                    SendStatus(status.entity, status.netId, status.kind, false)
                end
            end
        end
        statusThread = false
    end)
end

-- ---------------------------------------------------------------------
--  Bewegte Props (Telekinese)
--  Der Server merkt sich jedes Ebenbild, blendet das Original bei allen aus
--  und räumt auf, auch wenn der Anwender den Server verlässt.
-- ---------------------------------------------------------------------

local props = {}      -- [Netz-ID] = { owner, entity, model, pos, held, expires }
local propThread = false

local function PublishProps()
    local list = {}
    for netId, prop in pairs(props) do
        if prop.entity then list[tostring(netId)] = { model = prop.model, pos = prop.pos } end
    end
    GlobalState:set('matris_powers_props', list, true)
end

-- Gehört das Entity hinter der Netz-ID noch zu unserem Eintrag?
local function PropExists(netId, prop)
    return prop.entity and DoesEntityExist(prop.entity)
        and NetworkGetNetworkIdFromEntity(prop.entity) == netId
        and GetEntityModel(prop.entity) == prop.model
end

local function RemoveProp(netId)
    local prop = props[netId]
    if not prop then return end
    props[netId] = nil
    if PropExists(netId, prop) then DeleteEntity(prop.entity) end
    if prop.entity then PublishProps() end
end

local function LetGoProp(prop)
    prop.held = false
    prop.expires = GetGameTimer() + Config.Telekinesis.PropLifetime * 1000
end

-- Kraft ausgeschaltet oder Spieler weg: alles Gehaltene gilt als losgelassen
local function LetGoAllProps(src)
    for _, prop in pairs(props) do
        if prop.owner == src and prop.held then LetGoProp(prop) end
    end
end

local function StartPropThread()
    if propThread then return end
    propThread = true
    CreateThread(function()
        while next(props) do
            Wait(1000)
            local now, gone = GetGameTimer(), {}
            for netId, prop in pairs(props) do
                if prop.entity and (not PropExists(netId, prop) or (not prop.held and now >= prop.expires)) then
                    gone[#gone + 1] = netId
                end
            end
            for _, netId in ipairs(gone) do RemoveProp(netId) end
        end
        propThread = false
    end)
end

local function MakeRoomForProp()
    local count, oldest = 0, nil
    for netId, prop in pairs(props) do
        count = count + 1
        if not prop.held and (not oldest or prop.expires < props[oldest].expires) then oldest = netId end
    end
    if count < Config.Telekinesis.MaxProps then return true end
    if not oldest then return false end
    RemoveProp(oldest)
    return true
end

local function CreateProp(src, netId, pos)
    if props[netId] or not MakeRoomForProp() then return end
    local prop = { owner = src, pos = pos, held = true, expires = 0 }
    props[netId] = prop

    -- Das Event ist oft schneller als das neue Entity
    local entity
    local finish = GetGameTimer() + 3000
    while GetGameTimer() < finish do
        local found = NetworkGetEntityFromNetworkId(netId)
        if found and found ~= 0 and DoesEntityExist(found) then
            entity = found
            break
        end
        Wait(50)
    end
    if props[netId] ~= prop then return end

    -- Nur ein echtes, eben vom Anwender erzeugtes Objekt in seiner Nähe annehmen
    local origin = CasterCoords(src)
    if not entity or not origin or GetEntityType(entity) ~= 3 or NetworkGetEntityOwner(entity) ~= src
        or #(pos - origin) > Config.Security.MaxTargetDistance then
        props[netId] = nil
        return
    end
    prop.entity, prop.model = entity, GetEntityModel(entity)
    PublishProps()
    StartPropThread()
end

local PROP_ACTIONS = { create = true, hold = true, release = true, cancel = true }

OnSecure('prop', function(action, netId, pos)
    if not PROP_ACTIONS[action] or math.type(netId) ~= 'integer' or netId <= 0 then return false end
    if action == 'create' and not IsVec(pos) then return false end
    return 'telekinesis'
end, function(src, action, netId, pos)
    if action == 'create' then
        CreateProp(src, netId, pos)
        return
    end
    local prop = props[netId]
    if not prop then return end -- kein Ebenbild von uns: fremde Props nie löschen
    if action == 'hold' then
        prop.owner, prop.held = src, true
    elseif prop.owner == src then
        if action == 'cancel' then RemoveProp(netId) else LetGoProp(prop) end
    end
end)

-- ---------------------------------------------------------------------
--  Kräfte ein- und ausschalten
-- ---------------------------------------------------------------------

local function PublishLoops()
    local loops = {}
    for src, powers in pairs(active) do
        for id in pairs(LOOP_POWERS) do
            if powers[id] then
                local key = tostring(src)
                loops[key] = loops[key] or {}
                loops[key][id] = true
            end
        end
    end
    GlobalState:set('matris_powers_loops', loops, true)
end

local function PushState(src)
    PublishLoops()
    TriggerClientEvent(PREFIX .. 'client:state', src, active[src] or {})
end

OnSecure('toggle', nil, function(src, powerId, state)
    if type(powerId) ~= 'string' or not powerById[powerId] then return end
    active[src] = active[src] or {}
    active[src][powerId] = state == true or nil
    if powerId == 'telekinesis' and state ~= true then LetGoAllProps(src) end
    PushState(src)
end)

OnSecure('disableAll', nil, function(src)
    active[src] = {}
    LetGoAllProps(src)
    PushState(src)
end)

RegisterCommand(Config.Command, function(src)
    if src == 0 then
        print('[matris_powers] Dieser Command geht nur im Spiel.')
        return
    end
    if not HasAccess(src) then
        Notify(src, 'error', 'Dafür hast du keine Berechtigung.')
        return
    end
    TriggerClientEvent(PREFIX .. 'client:openMenu', src, active[src] or {})
end, false)

-- ---------------------------------------------------------------------
--  Effekte
-- ---------------------------------------------------------------------

-- Einmalige Effekte (Partikel, Sound, Schockwelle)
OnSecure('fx', function(name, a, b)
    if type(name) ~= 'string' or not IsVec(a) or (b ~= nil and not IsVec(b)) then return false end
    return FX_POWER[name] or false
end, function(src, name, a, b)
    local origin = CasterCoords(src)
    if not origin or #(a - origin) > Config.Security.MaxTargetDistance then return end
    Broadcast(src, a, 'fx', name, a, b)
end)

-- Dauerstrahlen: kommt nur alle TickMs, die Empfänger zeichnen dazwischen flüssig weiter
OnSecure('beam', function(powerId, target)
    if not BEAM_POWER[powerId] or (target ~= false and not IsVec(target)) then return false end
    return powerId
end, function(src, powerId, target, hit)
    local origin = CasterCoords(src)
    if not origin then return end
    if target and #(target - origin) > Config.Security.MaxTargetDistance then return end
    Broadcast(src, origin, 'beam', powerId, target, hit == true)
end)

-- Knockback/Schaden: Nur der Besitzer eines Entities kann es bewegen,
-- deshalb werden die geprüften Treffer nach Besitzer sortiert weitergeleitet.
OnSecure('impact', function(powerId, hits)
    if type(powerId) ~= 'string' or not powerById[powerId] or type(hits) ~= 'table' then return false end
    return powerId
end, function(src, _, hits)
    local origin = CasterCoords(src)
    if not origin then return end

    local security = Config.Security
    local byOwner = {}
    for i = 1, math.min(#hits, security.MaxTargets) do
        local hit = hits[i]
        local entity = type(hit) == 'table' and ResolveTarget(src, origin, hit.n)
        if entity then
            local force = IsVec(hit.f) and hit.f or nil
            if force and #force > security.MaxForce then
                force = force / #force * security.MaxForce
            end
            local owner = NetworkGetEntityOwner(entity)
            if owner and owner > 0 then
                byOwner[owner] = byOwner[owner] or {}
                table.insert(byOwner[owner], {
                    n = hit.n,
                    f = force,
                    r = Clamp(hit.r, 10000),
                    d = Clamp(hit.d, security.MaxDamage),
                    g = hit.g == true or nil,
                })
            end
        end
    end

    for owner, list in pairs(byOwner) do
        TriggerClientEvent(PREFIX .. 'client:impact', owner, list)
    end
end)

OnSecure('freeze', function(netIds)
    return type(netIds) == 'table' and 'freeze' or false
end, function(src, netIds)
    local origin = CasterCoords(src)
    if not origin then return end
    for i = 1, math.min(#netIds, Config.Security.MaxTargets) do
        local entity = ResolveTarget(src, origin, netIds[i])
        if entity and entity ~= GetPlayerPed(src) then
            SetStatus(entity, netIds[i], 'freeze', Config.Freeze.Duration)
        end
    end
end)

-- EMP: Der Server sucht die Fahrzeuge selbst, der Client schickt nur "auslösen"
local lastEmp = {}
OnSecure('emp', function() return 'emp' end, function(src)
    local now = GetGameTimer()
    if lastEmp[src] and now - lastEmp[src] < Config.Emp.Cooldown * 0.9 then return end
    lastEmp[src] = now

    local origin = CasterCoords(src)
    if not origin then return end
    local bucket = GetPlayerRoutingBucket(src)
    for _, vehicle in ipairs(GetAllVehicles()) do
        if #(GetEntityCoords(vehicle) - origin) <= Config.Emp.Radius and GetEntityRoutingBucket(vehicle) == bucket then
            SetStatus(vehicle, NetworkGetNetworkIdFromEntity(vehicle), 'emp', Config.Emp.Duration)
        end
    end
end)

-- ---------------------------------------------------------------------
--  Aufräumen
-- ---------------------------------------------------------------------

AddEventHandler('playerDropped', function()
    local src = source
    local hadPowers = active[src] ~= nil
    LetGoAllProps(src)
    active[src], buckets[src], lastWarn[src], lastEmp[src] = nil, nil, nil, nil
    if hadPowers then PublishLoops() end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, status in pairs(statuses) do
        if status.kind == 'freeze' and DoesEntityExist(status.entity) then
            FreezeEntityPosition(status.entity, false)
        end
    end
    for netId, prop in pairs(props) do
        if PropExists(netId, prop) then DeleteEntity(prop.entity) end
    end
    GlobalState:set('matris_powers_loops', {}, true)
    GlobalState:set('matris_powers_props', {}, true)
end)

GlobalState:set('matris_powers_loops', {}, true)
GlobalState:set('matris_powers_props', {}, true)
