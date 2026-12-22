--[[
    rm_steamboats :: server/boats.lua
    Spielerdampfer: anfordern am Liegeplatz (steamboat.captain, im Dienst), Spawn ueber Einmal-Token (Client erzeugt das Boot,
    der Server prueft Netz-ID, Besitzer, Fahrzeugtyp, Modell und Ort), Fahrgeld kassieren (Zustimmung), Karten lochen,
    Abbau bei Rueckgabe, Dienstende oder Abwesenheit.
]]

local B = Boats
local C = Config
local L = BoatLogic
local K = C.Boats
local RES = GetCurrentResourceName()

local function now() return os.time() end

B.Active = {}       -- [netId] = { cid, src, name, pier, model, spawnedAt, lastSeen }
B.Pending = {}      -- [token] = { src, cid, pier, model, expires }

local modelHashes = {}
for _, m in ipairs(K.Models) do modelHashes[GetHashKey(m)] = m end

local function boatEntity(netId)
    netId = math.tointeger(tonumber(netId))
    if not netId then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    return ent
end

function B.BoatOf(src)
    local cid = B.Cid(src)
    for netId, b in pairs(B.Active) do
        if b.cid == cid then return netId, b end
    end
    return nil
end

function B.PublishBoats()
    local list = {}
    for netId, b in pairs(B.Active) do list[#list + 1] = { net = netId, captain = b.name, pier = b.pier } end
    GlobalState.rm_boats = list
end

function B.RemoveBoat(netId, why)
    local b = B.Active[netId]
    if not b then return end
    B.Active[netId] = nil
    local ent = boatEntity(netId)
    local owner = ent and NetworkGetEntityOwner(ent) or nil
    if owner and owner > 0 then TriggerClientEvent(RES .. ':deleteBoat', owner, netId) end
    if b.src and GetPlayerName(b.src) and b.src ~= owner then TriggerClientEvent(RES .. ':deleteBoat', b.src, netId) end
    SetTimeout(4000, function()
        local e = boatEntity(netId)
        if e then DeleteEntity(e) end
    end)
    RM.Log('INFO', 'rm_steamboats: Dampfer %d abgebaut (%s).', netId, tostring(why))
    B.PublishBoats()
end

B.Callback('requestBoat', function(src, modelName)
    if not K.Enabled then return false, 'disabled' end
    if not B.Has(src, C.Caps.Captain) then return false, 'no_capability' end
    if not B.OnDuty(src) then return false, 'not_on_duty' end
    local pier = B.PierAt(src, 'boat', K.PierRadius)
    if not pier then return false, 'not_at_mooring' end
    local model
    for _, m in ipairs(K.Models) do if m == modelName then model = m end end
    if not model then return false, 'invalid_model' end
    if B.BoatOf(src) then return false, 'already_captain' end
    local active = 0
    for _ in pairs(B.Active) do active = active + 1 end
    for _, p in pairs(B.Pending) do
        if p.expires > now() then
            active = active + 1
            if p.cid == B.Cid(src) then return false, 'already_captain' end
        end
    end
    if active >= K.MaxActive then return false, 'too_many_boats' end
    if not RM.Cooldown(src, 'boat_request', K.RequestCooldownMinutes * 60000) then return false, 'cooldown' end
    local token = RM.Crypto.Token()
    B.Pending[token] = { src = src, cid = B.Cid(src), pier = pier.id, model = model, expires = now() + K.SpawnTimeoutSeconds }
    B.Audit(src, 'boat_requested', { pier = pier.id, model = model })
    local p = pier.boat
    return true, { token = token, model = model, coords = { x = p.x, y = p.y, z = p.z, h = p.w } }
end, { rate = 3, window = 10000 })

B.Callback('boatSpawned', function(src, token, netId)
    local p = type(token) == 'string' and B.Pending[token] or nil
    if not p or p.src ~= src then return false, 'invalid_token' end
    B.Pending[token] = nil
    if p.expires < now() then return false, 'timeout' end
    local ent = boatEntity(netId)
    if not ent then return false, 'invalid_entity' end
    netId = math.tointeger(tonumber(netId))
    if GetEntityType(ent) ~= 2 then return false, 'invalid_entity' end
    if NetworkGetEntityOwner(ent) ~= src then return false, 'not_owner' end
    if modelHashes[GetEntityModel(ent)] ~= p.model then
        B.Audit(src, 'boat_model_rejected', { model = GetEntityModel(ent), expected = p.model }, 2)
        return false, 'invalid_model'
    end
    local pier = B.Pier(p.pier)
    if #(GetEntityCoords(ent) - vector3(pier.boat.x, pier.boat.y, pier.boat.z)) > K.PierRadius then return false, 'invalid_position' end
    if B.Active[netId] then return false, 'already_registered' end
    B.Active[netId] = { cid = p.cid, src = src, name = B.Name(src), pier = pier.id, model = p.model, spawnedAt = now(), lastSeen = now() }
    Entity(ent).state:set('rm_boat', { cid = p.cid, captain = B.Name(src) }, true)
    B.Audit(src, 'boat_spawned', { pier = pier.id, net = netId, model = p.model })
    B.PublishBoats()
    return true, { netId = netId }
end, { rate = 4, window = 10000 })

B.Callback('returnBoat', function(src)
    local netId = B.BoatOf(src)
    if not netId then return false, 'no_boat' end
    B.RemoveBoat(netId, 'returned')
    B.Audit(src, 'boat_returned', { net = netId })
    return true, { view = B.View(src) }
end, { rate = 3, window = 10000 })

--- Fahrgast an Bord des eigenen Dampfers? (Kapitaen und Fahrgast nah beieinander, Fahrgast nah am Boot)
local function passenger(src, target)
    local netId, b = B.BoatOf(src)
    if not netId then return nil, 'no_boat' end
    local ent = boatEntity(netId)
    if not ent then return nil, 'no_boat' end
    local t, why = B.Target(src, target, K.FareRadius)
    if not t then return nil, why end
    local tp = RM.GetCoords(t)
    if not tp or #(tp - GetEntityCoords(ent)) > K.CrewRadius then return nil, 'not_aboard' end
    return t, ent, b
end

B.Callback('inspect', function(src, target)
    if not B.Has(src, C.Caps.Captain) then return false, 'no_capability' end
    local t, why = passenger(src, target)
    if not t then return false, why end
    return true, { target = t, name = B.Name(t), tickets = B.Tickets(src, t) }
end, { rate = 6, window = 10000 })

--- Karte lochen: Anteil aus der Reederei-Kasse an den Kapitaen (nur wenn gedeckt; kein neues Geld)
B.Callback('punch', function(src, target, slot)
    if not B.Has(src, C.Caps.Captain) then return false, 'no_capability' end
    if not B.OnDuty(src) then return false, 'not_on_duty' end
    local t, why = passenger(src, target)
    if not t then return false, why end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, t, C.Items.Ticket, { type = 'steamboat_ticket' }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'ticket_not_found' end
    if entry.status == 'forged' or entry.status == 'no_seal' then
        B.Audit(src, 'ticket_forged_found', { target = B.Cid(t), serial = entry.doc and entry.doc.serial }, 2)
        return false, 'ticket_forged'
    end
    if entry.status ~= 'valid' then return false, 'ticket_invalid' end
    local ok, whyR = RM.SafeExport('rm_core_bridge', 'RedeemDocument', false, t, C.Items.Ticket, slot, entry.doc.serial, ('boat_punch:%s'):format(B.Cid(src)))
    if not ok then return false, whyR or 'ticket_invalid' end
    local share = math.floor(L.Int(entry.doc.data and entry.doc.data.price) * C.Revenue.CaptainShare)
    local paid = 0
    if share > 0 and B.JobExists(C.Job) and RM.Jobs.RemoveJobFunds(C.Job, share, 'boat_punch') then
        if RM.Bridge.AddMoney(src, share, 'cash', 'boat_punch') then paid = share else RM.Jobs.AddJobFunds(C.Job, share, 'boat_punch_refund') end
    end
    RM.Notify(t, 'Der Kapitaen hat Eure Karte gelocht.', 'info')
    B.Audit(src, 'ticket_punched', { target = B.Cid(t), serial = entry.doc.serial, share = paid })
    return true, { target = t, name = B.Name(t), tickets = B.Tickets(src, t), result = { label = 'Gelocht', amount = paid > 0 and paid or nil } }
end, { rate = 6, window = 10000 })

--- Fahrgeld an Bord: Preis nach Strecke vom naechsten Anleger, Fahrgast stimmt zu
B.Callback('collectFare', function(src, target, to, classKey)
    if not B.Has(src, C.Caps.Captain) then return false, 'no_capability' end
    if not B.OnDuty(src) then return false, 'not_on_duty' end
    local t, ent = passenger(src, target)
    if not t then return false, ent end
    local from = B.NearestPier(GetEntityCoords(ent))
    if type(to) ~= 'string' or not B.Pier(to) or not from or from.id == to then return false, 'invalid_destination' end
    local cls = L.ClassOf(C.Fares.Classes, classKey)
    if not cls then return false, 'invalid_class' end
    local route = B.Route(from.id, to)
    if not route then return false, 'no_route' end
    local price = math.min(K.FareMax, L.Fare(route.minutes, cls.factor, C.Fares))
    if not RM.Cooldown(src, 'boat_fare:' .. tostring(B.Cid(t)), K.FareCooldownSeconds * 1000) then return false, 'cooldown' end
    local yes = B.Ask(t, 'Fahrgeld', ('Der Kapitaen verlangt %s fuer %s nach %s.'):format(B.Money(price), cls.label, B.PierLabel(to)), 'Bezahlen', 'Ablehnen')
    if not yes then
        B.Audit(src, 'fare_declined', { target = B.Cid(t), price = price })
        return false, 'declined'
    end
    if not passenger(src, t) then return false, 'not_aboard' end
    if not RM.Bridge.RemoveMoney(t, price, 'cash', 'boat_fare') then return false, 'target_insufficient_funds' end
    local city, captain, rest = L.Split3(price, C.Revenue.CityShare, C.Revenue.CaptainShare)
    if captain > 0 and not RM.Bridge.AddMoney(src, captain, 'cash', 'boat_fare_captain') then rest = rest + captain captain = 0 end
    if rest > 0 and B.JobExists(C.Job) and RM.Jobs.AddJobFunds(C.Job, rest, 'boat_fare') then rest = 0 end
    if city + rest > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, from.city, city + rest, 'boat_fare') end
    RM.Notify(t, ('Fahrgeld %s bezahlt.'):format(B.Money(price)), 'info')
    B.Audit(src, 'fare_collected', { target = B.Cid(t), price = price, from = from.id, to = to, captain = captain })
    return true, { result = { label = ('Fahrgeld von %s'):format(B.Name(t)), amount = captain > 0 and captain or nil } }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function B.ExtendBoats(src, view, pier)
    if not view.caps.captain then return end
    local netId, b = B.BoatOf(src)
    if netId then
        local ent = boatEntity(netId)
        local near = ent and B.NearestPier(GetEntityCoords(ent)) or nil
        view.myBoat = { netId = netId, model = b.model, pier = b.pier, pierLabel = B.PierLabel(b.pier), near = near and near.id or nil,
            nearLabel = near and near.label or nil, since = b.spawnedAt }
    end
    view.boatModels = K.Models
    view.boatsEnabled = K.Enabled
    view.atMooring = B.PierAt(src, 'boat', K.PierRadius) ~= nil
    view.piers = {}
    for _, p in ipairs(C.Piers) do view.piers[#view.piers + 1] = { id = p.id, label = p.label } end
end

---------------------------------------------------------------------------
-- Aufsicht: verschwundene Boote, abwesende Kapitaene, abgelaufene Tokens
---------------------------------------------------------------------------
CreateThread(function()
    while not B.Ready do Wait(1000) end
    while true do
        Wait(K.PollSeconds * 1000)
        local t = now()
        for netId, b in pairs(B.Active) do
            local ent = boatEntity(netId)
            if not ent then
                B.RemoveBoat(netId, 'gone')
            else
                local src = b.src and GetPlayerName(b.src) and b.src or nil
                local pos = src and RM.GetCoords(src)
                local onDuty = src and B.OnDuty(src)
                if pos and onDuty and #(pos - GetEntityCoords(ent)) <= K.CrewRadius * 3 then
                    b.lastSeen = t
                elseif t - b.lastSeen > K.AbandonMinutes * 60 or (src and not onDuty) then
                    B.RemoveBoat(netId, src and not onDuty and 'off_duty' or 'abandoned')
                end
            end
        end
        for token, p in pairs(B.Pending) do
            if p.expires < t then B.Pending[token] = nil end
        end
    end
end)

AddEventHandler('rm:playerLoaded', function(src, pub)
    if type(pub) ~= 'table' or not pub.cid then return end
    for _, b in pairs(B.Active) do
        if b.cid == pub.cid then b.src = src end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    B.Busy[src] = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for netId in pairs(B.Active) do
        local e = boatEntity(netId)
        if e then DeleteEntity(e) end
    end
end)

exports('GetBoats', function()
    local out = {}
    for netId, b in pairs(B.Active) do out[#out + 1] = { netId = netId, captainCid = b.cid, pier = b.pier, model = b.model } end
    return out
end)
