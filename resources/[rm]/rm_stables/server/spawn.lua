--[[
    rm_stables :: server/spawn.lua
    Ausgeben, Einstellen, Umstellen, Rufen und Wegschicken von Pferden und Wagen; Niederstrecken & Wiederbeleben;
    Dienst-Fuhrpark aus den Job-Pools des Job-Creators.

    Spawn-Schutz: Der Server vergibt ein Einmal-Token (60 s) mit Modell und Spawnpunkt. Der Client meldet die Netz-ID;
    der Server prueft Entitaet, Modell, Typ, Netz-Besitzer und Abstand zum Spawnpunkt und setzt erst dann den Status
    per bedingtem UPDATE. Fehlschlag -> Entitaet geloescht, Vorfall im Audit-Log.
]]

local V, C, L = Stables, Config, StablesLogic
local S, CARE = C.Spawn, C.Care
local RES = GetCurrentResourceName()

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
local function u32(n) return (tonumber(n) or 0) & 0xFFFFFFFF end
function V.SameModel(ent, model) return u32(GetEntityModel(ent)) == u32(joaat(model)) end

local function outCount(cid)
    local n = 0
    for _, o in pairs(V.Out) do if o.cid == cid then n = n + 1 end end
    return n
end
local function wagonOutCount(cid)
    local n = 0
    for _, o in pairs(V.WagonsOut) do if o.cid == cid then n = n + 1 end end
    return n
end
local function pendingFor(cid, kinds)
    for _, p in pairs(V.Pending) do
        if p.cid == cid and kinds[p.kind] then return true end
    end
    return false
end
local function myOutHorse(cid)
    for id, o in pairs(V.Out) do if o.cid == cid then return id, o end end
    return nil
end

local function ranks(stats)
    local r = {}
    for k, v in pairs(stats) do r[k] = L.Rank(v) end
    return r
end

--- Spawn-Auftrag an den Client
local function requestSpawn(src, p)
    local token = RM.UUID()
    p.src = src
    p.expires = os.time() + S.TokenSeconds
    V.Pending[token] = p
    TriggerClientEvent(RES .. ':spawn', src, {
        token = token, kind = p.kind, id = p.id, model = p.model, name = p.name,
        coords = { x = p.spawn.x, y = p.spawn.y, z = p.spawn.z, w = p.spawn.w or 0.0 },
        ranks = p.ranks, bond = p.bond, scale = p.scale, saddle = p.saddle, label = p.label,
        vehicle = p.kind == 'wagon' or p.poolType == 'vehicle', pool = p.kind == 'pool',
    })
    return token
end

--- Gemeldete Entitaet pruefen. Rueckgabe: ent | nil, Grund
local function verifyEntity(p, src, netId, etype)
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    local ent = netId and V.Entity(netId)
    if not ent then return nil, 'invalid_entity' end
    local okModel = V.SameModel(ent, p.model)
    local okType = GetEntityType(ent) == etype
    local okPos = #(GetEntityCoords(ent) - vector3(p.spawn.x, p.spawn.y, p.spawn.z)) <= S.MaxSpawnDistance
    local okOwner = NetworkGetEntityOwner(ent) == src
    if not (okModel and okType and okPos and okOwner) then
        DeleteEntity(ent)
        V.Audit(src, 'spawn_rejected', { kind = p.kind, id = p.id, model = okModel, type = okType, pos = okPos, owner = okOwner }, 2)
        return nil, 'invalid_spawn'
    end
    return ent
end

local function bindSaddlebag(netId, id, cid)
    local ok, why = RM.SafeExport('rm_core_bridge', 'SetEntityInventory', false, netId, 'saddlebag', 'rmh_' .. id,
        { owner = cid, lawCap = C.Law.SearchCap })
    if not ok then RM.Log('WARN', 'Satteltaschen fuer Pferd %d nicht gebunden: %s', id, tostring(why)) end
end
local function bindWagon(netId, id, cid)
    local ok, why = RM.SafeExport('rm_core_bridge', 'SetEntityInventory', false, netId, 'wagon', 'rmw_' .. id,
        { owner = cid, lawCap = C.Law.SearchCap })
    if not ok then RM.Log('WARN', 'Ladeflaeche fuer Wagen %d nicht gebunden: %s', id, tostring(why)) end
end

--- Pferd zurueck in den Stall (Status, Pflegewerte). stableId = Zielstall.
function V.StableHorse(id, stableId, reason)
    local o = V.Out[id]
    if o then
        V.DeleteNet(o.netId)
        if GetPlayerName(o.src) then TriggerClientEvent(RES .. ':gone', o.src, 'horse', id) end
    end
    V.Out[id] = nil
    local h = V.GetHorse(id)
    if not h then return false end
    if h.status == 'out' then
        local hunger, clean = L.CareNow(CARE, h, os.time(), true)
        MySQL.update.await("UPDATE rm_horses SET status = 'stabled', stable = ?, hunger = ?, clean = ?, care_at = ? WHERE id = ? AND status = 'out'",
            { stableId or h.stable, hunger, clean, os.time(), id })
    elseif h.status == 'injured' and stableId then
        MySQL.update.await("UPDATE rm_horses SET stable = ? WHERE id = ? AND status = 'injured'", { stableId, id })
    end
    V.Audit(nil, 'horse_stabled', { horse = id, stable = stableId, reason = reason })
    return true
end

---------------------------------------------------------------------------
-- Pferd ausgeben
---------------------------------------------------------------------------
V.Callback('retrieve', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'stb_spawn', 3000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:owner:' .. cid, function()
        local h = V.GetHorse(id)
        if not h or h.owner_cid ~= cid then return false, 'not_owner' end
        if h.status ~= 'stabled' or V.Out[id] then return false, h.status == 'injured' and 'horse_injured' or 'not_stabled' end
        if h.stable ~= stableId then return false, 'wrong_stable' end
        local now = os.time()
        if not L.CanRide(C.Age, h.birth_at, now) then return false, 'too_young' end
        if outCount(cid) >= C.Limits.MaxOutHorses then return false, 'horse_out' end
        if pendingFor(cid, { horse = true, horse_respawn = true }) then return false, 'spawn_pending' end
        local eff = L.EffectiveStats(h.stats, h.ailments)
        requestSpawn(src, { kind = 'horse', id = id, cid = cid, model = h.model, name = h.name, spawn = stable.horseSpawn, stable = stableId,
            ranks = ranks(eff), bond = L.Rank(h.bond), saddle = S.DefaultSaddle, scale = C.Age.Scale.adult })
        V.Audit(src, 'horse_retrieve', { horse = id, stable = stableId })
        return true, { pending = true }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Rueckmeldung des Clients
---------------------------------------------------------------------------
local finishers = {}

finishers.horse = function(p, src, ent, netId)
    local n = MySQL.update.await("UPDATE rm_horses SET status = 'out', care_at = ? WHERE id = ? AND owner_cid = ? AND status = 'stabled'",
        { os.time(), p.id, p.cid })
    if (n or 0) ~= 1 then DeleteEntity(ent) return false, 'not_stabled' end
    V.Out[p.id] = { src = src, cid = p.cid, netId = netId, stable = p.stable }
    Entity(ent).state:set('rm_horse', p.id, true)
    bindSaddlebag(netId, p.id, p.cid)
    return true
end

finishers.horse_respawn = function(p, src, ent, netId)
    local o = V.Out[p.id]
    local h = V.GetHorse(p.id)
    if not o or o.cid ~= p.cid or not h or h.status ~= 'out' then DeleteEntity(ent) return false, 'not_out' end
    if o.netId ~= netId then V.DeleteNet(o.netId) end
    o.netId, o.src = netId, src
    Entity(ent).state:set('rm_horse', p.id, true)
    bindSaddlebag(netId, p.id, p.cid)
    return true
end

finishers.wagon = function(p, src, ent, netId)
    local n = MySQL.update.await("UPDATE rm_wagons SET status = 'out' WHERE id = ? AND owner_cid = ? AND status = 'stabled'", { p.id, p.cid })
    if (n or 0) ~= 1 then DeleteEntity(ent) return false, 'not_stabled' end
    V.WagonsOut[p.id] = { src = src, cid = p.cid, netId = netId, stable = p.stable }
    Entity(ent).state:set('rm_wagon', p.id, true)
    bindWagon(netId, p.id, p.cid)
    return true
end

local function poolSlotId(job, model, slot) return ('rmp_%s_%x_%d'):format(job, u32(joaat(model)) & 0xFFFF, slot):sub(1, 48) end

finishers.pool = function(p, src, ent, netId)
    if not V.OnDuty(src, p.job) then DeleteEntity(ent) return false, 'not_on_duty' end
    V.Pool[netId] = { job = p.job, model = p.model, type = p.poolType, src = src, slot = p.slot, label = p.label }
    Entity(ent).state:set('rm_pool', p.job, true)
    if p.poolType == 'vehicle' and C.Pool.WagonStorage then
        local ok, why = RM.SafeExport('rm_core_bridge', 'SetEntityInventory', false, netId, 'wagon', poolSlotId(p.job, p.model, p.slot),
            { job = p.job, cap = 'job.storage', lawCap = C.Law.SearchCap })
        if not ok then RM.Log('WARN', 'Dienstwagen-Lager %s nicht gebunden: %s', p.job, tostring(why)) end
    end
    return true
end

V.Callback('spawned', function(src, token, netId)
    local p = type(token) == 'string' and V.Pending[token] or nil
    if not p or p.src ~= src then return false, 'invalid_token' end
    V.Pending[token] = nil
    local etype = (p.kind == 'wagon' or (p.kind == 'pool' and p.poolType == 'vehicle')) and 2 or 1
    if os.time() > p.expires then
        local ent = V.Entity(netId)
        if ent and NetworkGetEntityOwner(ent) == src and V.SameModel(ent, p.model) then DeleteEntity(ent) end
        return false, 'timeout'
    end
    local ent, err = verifyEntity(p, src, netId, etype)
    if not ent then return false, err end
    netId = math.tointeger(netId)
    local fin = finishers[p.kind]
    local ok, why = fin(p, src, ent, netId)
    if not ok then return false, why end
    return true, { kind = p.kind, id = p.id, netId = netId, job = p.job }
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Pferd einstellen, wegschicken, umstellen
---------------------------------------------------------------------------
V.Callback('store', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.owner_cid ~= cid then return false, 'not_owner' end
        local o = V.Out[id]
        if h.status ~= 'out' then return false, 'not_out' end
        if o and o.downed then return false, 'horse_down' end
        local ent = o and V.Entity(o.netId)
        if ent and #(GetEntityCoords(ent) - stable.coords) > S.StoreRadius then return false, 'horse_not_here' end
        if not ent then return false, 'horse_not_here' end
        V.StableHorse(id, stableId, 'store')
        MySQL.update.await('UPDATE rm_horses SET stolen = 0 WHERE id = ?', { id })
        RM.Notify(src, ('%s steht jetzt im %s.'):format(h.name, stable.label), 'success')
        return true, V.Overview(src, stableId)
    end)
end, { rate = 4, window = 10000 })

--- Pferd zuruecksenden (in den Stall, aus dem es geholt wurde). Auch per Befehl.
V.Callback('dismiss', function(src, id)
    local cid = V.Cid(src)
    id = id ~= nil and RM.V.Int(id, 1) or (myOutHorse(cid))
    if not id then return false, 'no_horse_out' end
    if not RM.Cooldown(src, 'stb_dismiss', 3000) then return false, 'rate_limited' end
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.owner_cid ~= cid then return false, 'not_owner' end
        local o = V.Out[id]
        if h.status ~= 'out' then return false, 'not_out' end
        if o and o.downed then return false, 'horse_down' end
        local home = (o and o.stable) or h.stable
        V.StableHorse(id, home, 'dismiss')
        RM.Notify(src, ('%s wird zurueck in den %s gebracht.'):format(h.name, V.StableLabel(home)), 'info')
        local stableId = V.StableAt(src)
        return true, stableId and V.Overview(src, stableId) or nil
    end)
end, { rate = 3, window = 10000 })

V.Callback('transfer', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'stb_transfer', 4000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.owner_cid ~= cid then return false, 'not_owner' end
        if h.status ~= 'stabled' or V.Out[id] then return false, 'not_stabled' end
        if h.stable == stableId then return false, 'already_here' end
        local from = C.Stables[h.stable]
        if not from then return false, 'invalid_input' end
        local fee = L.TransferFee(C.Transfer, #(from.coords - stable.coords))
        local okPay, via = V.Pay(src, fee, ('Umstellen %s'):format(h.name))
        if not okPay then return false, via or 'insufficient_funds' end
        local n = MySQL.update.await("UPDATE rm_horses SET status = 'transfer', stable = ?, transfer_at = ? WHERE id = ? AND owner_cid = ? AND status = 'stabled' AND stable = ?",
            { stableId, os.time() + C.Transfer.Minutes * 60, id, cid, h.stable })
        if (n or 0) ~= 1 then
            V.Payout(cid, fee, 'Umstellen erstattet', via)
            return false, 'horse_changed'
        end
        if not V.JobPut(C.Job, fee, 'transfer:' .. id) then V.BookTax(stable.city, 'sales', fee, 'horse_transfer') end
        V.Audit(src, 'horse_transfer', { horse = id, from = h.stable, to = stableId, fee = fee })
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Pfeifen: Pferd kommt (in Reichweite) oder wird in der Naehe neu ausgesetzt
---------------------------------------------------------------------------
V.Callback('whistle', function(src)
    local cid = V.Cid(src)
    if not RM.Cooldown(src, 'stb_whistle', 1500) then return false, 'rate_limited' end
    local id, o = myOutHorse(cid)
    if not id then return false, 'no_horse_out' end
    if o.downed then return false, 'horse_down' end
    local pc = RM.GetCoords(src)
    if not pc then return false, 'not_loaded' end
    local ent = V.Entity(o.netId)
    if ent and #(GetEntityCoords(ent) - pc) <= S.WhistleRange then
        return true, { mode = 'call', netId = o.netId, id = id }
    end
    local now = os.time()
    if (o.lastWhistle or 0) + S.WhistleRespawnCooldown > now then return false, 'whistle_cooldown' end
    if pendingFor(cid, { horse = true, horse_respawn = true }) then return false, 'spawn_pending' end
    local ped = GetPlayerPed(src)
    if ped == 0 or GetVehiclePedIsIn(ped, false) ~= 0 then return false, 'not_now' end
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.status ~= 'out' then return false, 'not_out' end
        o.lastWhistle = now
        if ent then DeleteEntity(ent) end
        local hd = math.rad(GetEntityHeading(ped))
        local spawn = vector4(pc.x + math.sin(hd) * 6.0, pc.y - math.cos(hd) * 6.0, pc.z, GetEntityHeading(ped))
        local eff = L.EffectiveStats(h.stats, h.ailments)
        requestSpawn(src, { kind = 'horse_respawn', id = id, cid = cid, model = h.model, name = h.name, spawn = spawn,
            ranks = ranks(eff), bond = L.Rank(h.bond), saddle = S.DefaultSaddle, scale = C.Age.Scale.adult })
        V.Audit(src, 'horse_whistle_respawn', { horse = id })
        return true, { mode = 'respawn' }
    end)
end, { rate = 4, window = 5000 })

---------------------------------------------------------------------------
-- Niedergestreckt / Wiederbeleben
---------------------------------------------------------------------------
--- Server prueft die Gesundheit der Entitaet selbst (Client-Meldung beschleunigt nur)
function V.MarkDowned(id)
    local o = V.Out[id]
    if not o or o.downed then return false end
    local ent = V.Entity(o.netId)
    if not ent or GetEntityHealth(ent) > 0 then return false end
    o.downed = os.time()
    o.downedStable = V.NearestStable(GetEntityCoords(ent))
    RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.status ~= 'out' then return end
        local list = h.ailments
        if not L.HasAilment(list, 'knocked_out') then list[#list + 1] = 'knocked_out' end
        local hunger, clean = L.CareNow(CARE, h, os.time(), true)
        MySQL.update.await("UPDATE rm_horses SET status = 'injured', recover_at = 0, ailments = ?, hunger = ?, clean = ?, care_at = ? WHERE id = ? AND status = 'out'",
            { json.encode(L.NormAilments(list, C.Ailments)), hunger, clean, os.time(), id })
        if GetPlayerName(o.src) then
            RM.Notify(o.src, ('%s ist niedergestreckt! Ein Wiederbelebungstonikum hilft binnen %d Minuten, sonst wird es in den %s gebracht.'):format(
                h.name, math.ceil(CARE.DownedSeconds / 60), V.StableLabel(o.downedStable)), 'error', 10000)
        end
        V.Audit(o.src, 'horse_downed', { horse = id, stable = o.downedStable }, 0)
    end)
    return true
end

V.Callback('horseDown', function(src, id)
    id = RM.V.Int(id, 1)
    local o = id and V.Out[id]
    if not o or o.src ~= src then return false, 'invalid_input' end
    if V.MarkDowned(id) then return true end
    return false, 'not_downed'
end, { rate = 3, window = 10000 })

--- Wiederbeleben vor Ort (Tonikum, Tierarzt). Rueckgabe: true | false, Grund
function V.ReviveHorse(id, by, how)
    local o = V.Out[id]
    if not o or not o.downed then return false, 'not_downed' end
    local ent = V.Entity(o.netId)
    if not ent then return false, 'horse_gone' end
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.status ~= 'injured' then return false, 'not_downed' end
        local list = {}
        for _, a in ipairs(h.ailments) do if a ~= 'knocked_out' then list[#list + 1] = a end end
        local n = MySQL.update.await("UPDATE rm_horses SET status = 'out', ailments = ?, care_at = ? WHERE id = ? AND status = 'injured'",
            { json.encode(list), os.time(), id })
        if (n or 0) ~= 1 then return false, 'not_downed' end
        o.downed, o.downedStable = nil, nil
        local owner = NetworkGetEntityOwner(ent)
        if owner and owner > 0 then TriggerClientEvent(RES .. ':revive', owner, o.netId) end
        if by and by ~= o.src then TriggerClientEvent(RES .. ':revive', by, o.netId) end
        if GetPlayerName(o.src) then RM.Notify(o.src, ('%s steht wieder auf.'):format(h.name), 'success') end
        V.Audit(by, 'horse_revived', { horse = id, how = how })
        return true
    end)
end

---------------------------------------------------------------------------
-- Wagen
---------------------------------------------------------------------------
V.OverviewParts.wagons = function(src, cid, stableId)
    local out = {}
    for _, r in ipairs(MySQL.query.await("SELECT id FROM rm_wagons WHERE owner_cid = ? AND status <> 'sold' ORDER BY id", { cid }) or {}) do
        local w = V.GetWagon(r.id)
        if w then
            local entry = L.WagonEntry(C, w.model) or {}
            local o = {
                id = w.id, name = w.name, model = w.model, label = entry.label or w.model, stable = w.stable, stableLabel = V.StableLabel(w.stable),
                here = w.stable == stableId, status = w.status, statusLabel = V.STATUS_LABEL[w.status] or w.status, out = V.WagonsOut[w.id] ~= nil,
                license = entry.license, transferAt = w.transfer_at, papers = (w.papers_serial or '') ~= '',
                buyback = entry.price and math.floor(entry.price * C.WagonBuybackFactor) or 0,
            }
            if w.stable ~= stableId and w.status == 'stabled' and C.Stables[w.stable] and C.Stables[stableId] then
                o.transferFee = L.TransferFee(C.Transfer, #(C.Stables[w.stable].coords - C.Stables[stableId].coords))
            end
            out[#out + 1] = o
        end
    end
    return out
end

V.Callback('wagonRetrieve', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    if not stable.wagons then return false, 'no_wagons_here' end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'stb_spawn', 3000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:wagons:' .. cid, function()
        local w = V.GetWagon(id)
        if not w or w.owner_cid ~= cid then return false, 'not_owner' end
        if w.status ~= 'stabled' or V.WagonsOut[id] then return false, 'not_stabled' end
        if w.stable ~= stableId then return false, 'wrong_stable' end
        if wagonOutCount(cid) >= C.Limits.MaxOutWagons then return false, 'wagon_out' end
        if pendingFor(cid, { wagon = true }) then return false, 'spawn_pending' end
        local entry = L.WagonEntry(C, w.model)
        if entry and entry.license and RM.IsStarted('rm_civil_licenses') then
            local okLic, licWhy = RM.SafeExport('rm_civil_licenses', 'HasLicenseItem', false, src, entry.license)
            if not okLic then return false, licWhy or 'no_license' end
        end
        requestSpawn(src, { kind = 'wagon', id = id, cid = cid, model = w.model, name = w.name, spawn = stable.wagonSpawn, stable = stableId })
        V.Audit(src, 'wagon_retrieve', { wagon = id, stable = stableId })
        return true, { pending = true }
    end)
end, { rate = 4, window = 10000 })

function V.StableWagon(id, stableId)
    local o = V.WagonsOut[id]
    if o then
        V.DeleteNet(o.netId)
        if GetPlayerName(o.src) then TriggerClientEvent(RES .. ':gone', o.src, 'wagon', id) end
    end
    V.WagonsOut[id] = nil
    MySQL.update.await("UPDATE rm_wagons SET status = 'stabled', stable = ? WHERE id = ? AND status = 'out'", { stableId, id })
end

V.Callback('wagonStore', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:w:' .. id, function()
        local w = V.GetWagon(id)
        if not w or w.owner_cid ~= cid then return false, 'not_owner' end
        if w.status ~= 'out' then return false, 'not_out' end
        local o = V.WagonsOut[id]
        local ent = o and V.Entity(o.netId)
        if ent and #(GetEntityCoords(ent) - stable.coords) > S.StoreRadius + 6.0 then return false, 'wagon_not_here' end
        -- Ohne Entitaet (zerstoert/verschwunden): Wagen gilt als vom Stall geborgen, aber nur am Heimatstall
        if not ent and (o and o.stable or w.stable) ~= stableId then return false, 'wagon_not_here' end
        V.StableWagon(id, stableId)
        V.Audit(src, 'wagon_store', { wagon = id, stable = stableId, entity = ent ~= nil })
        return true, V.Overview(src, stableId)
    end)
end, { rate = 4, window = 10000 })

V.Callback('wagonTransfer', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    if not stable.wagons then return false, 'no_wagons_here' end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'stb_transfer', 4000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:w:' .. id, function()
        local w = V.GetWagon(id)
        if not w or w.owner_cid ~= cid then return false, 'not_owner' end
        if w.status ~= 'stabled' or V.WagonsOut[id] then return false, 'not_stabled' end
        if w.stable == stableId or not C.Stables[w.stable] then return false, 'already_here' end
        local fee = L.TransferFee(C.Transfer, #(C.Stables[w.stable].coords - stable.coords))
        local okPay, via = V.Pay(src, fee, ('Umstellen %s'):format(w.name))
        if not okPay then return false, via or 'insufficient_funds' end
        local n = MySQL.update.await("UPDATE rm_wagons SET status = 'transfer', stable = ?, transfer_at = ? WHERE id = ? AND owner_cid = ? AND status = 'stabled' AND stable = ?",
            { stableId, os.time() + C.Transfer.Minutes * 60, id, cid, w.stable })
        if (n or 0) ~= 1 then
            V.Payout(cid, fee, 'Umstellen erstattet', via)
            return false, 'wagon_changed'
        end
        if not V.JobPut(C.Job, fee, 'wagon_transfer:' .. id) then V.BookTax(stable.city, 'sales', fee, 'wagon_transfer') end
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Dienst-Fuhrpark (Job-Pools)
---------------------------------------------------------------------------
local function poolEntries(src, stable)
    local out = {}
    if not C.Pool.Enabled then return out end
    for _, t in ipairs({ 'animal', 'vehicle' }) do
        local list = RM.SafeExport('rm_job_creator', 'GetPool', {}, src, t) or {}
        for _, e in ipairs(list) do
            local okType = (t == 'animal' and L.IsHorseModel(C.Pool.HorsePrefix, e.model)) or (t == 'vehicle' and stable.wagons)
            if okType and type(e.model) == 'string' then
                out[#out + 1] = { job = e.job, type = t, model = e.model, label = e.label or e.model, maxOut = L.Int(e.maxOut) }
            end
        end
    end
    return out
end

local function poolOutCount(job, model)
    local n, used = 0, {}
    for _, p in pairs(V.Pool) do
        if p.job == job and p.model == model then n = n + 1 used[p.slot] = true end
    end
    return n, used
end

V.OverviewParts.pool = function(src, cid, stableId, stable)
    local list = poolEntries(src, stable)
    if #list == 0 then return nil end
    local mine = {}
    for netId, p in pairs(V.Pool) do if p.src == src then mine[#mine + 1] = { netId = netId, job = p.job, label = p.label, type = p.type } end end
    for _, e in ipairs(list) do e.out = poolOutCount(e.job, e.model) end
    return { entries = list, mine = mine }
end

V.Callback('poolOut', function(src, job, model)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    job, model = RM.V.Key(job, 48), RM.V.Str(model, 64)
    if not job or not model then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'stb_spawn', 3000) then return false, 'rate_limited' end
    return RM.WithLock('stables:pool:' .. job, function()
        local entry
        for _, e in ipairs(poolEntries(src, stable)) do
            if e.job == job and e.model == model then entry = e break end
        end
        if not entry then return false, 'no_capability' end
        for _, p in pairs(V.Pool) do
            if p.src == src and p.type == entry.type then return false, 'pool_already_out' end
        end
        for _, p in pairs(V.Pending) do
            if p.src == src and p.kind == 'pool' then return false, 'spawn_pending' end
        end
        local n, used = poolOutCount(job, model)
        if n >= entry.maxOut then return false, 'pool_exhausted' end
        local slot = 1
        while used[slot] do slot = slot + 1 end
        requestSpawn(src, { kind = 'pool', poolType = entry.type, job = job, model = model, label = entry.label, slot = slot, cid = V.Cid(src),
            spawn = entry.type == 'animal' and stable.horseSpawn or stable.wagonSpawn,
            ranks = entry.type == 'animal' and { health = 6, stamina = 6, speed = 6, accel = 6 } or nil, bond = 2, saddle = S.DefaultSaddle, scale = 1.0 })
        V.Audit(src, 'pool_out', { job = job, model = model, slot = slot })
        return true, { pending = true }
    end)
end, { rate = 4, window = 10000 })

V.Callback('poolReturn', function(src)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    local returned = 0
    for netId, p in pairs(V.Pool) do
        if p.src == src then
            local ent = V.Entity(netId)
            if not ent or #(GetEntityCoords(ent) - stable.coords) <= S.StoreRadius + 6.0 then
                if ent then DeleteEntity(ent) end
                V.Pool[netId] = nil
                TriggerClientEvent(RES .. ':gone', src, 'pool', netId)
                returned = returned + 1
            end
        end
    end
    if returned == 0 then return false, 'pool_not_here' end
    V.Audit(src, 'pool_return', { count = returned })
    return true, V.Overview(src, stableId)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Zeitgeber: Tokens, Niederstrecken, Abtransport, Dienstende
---------------------------------------------------------------------------
V.On('tick', function(now)
    for token, p in pairs(V.Pending) do
        if now > p.expires + 5 then V.Pending[token] = nil end
    end
    for id, o in pairs(V.Out) do
        if o.downed then
            if now - o.downed >= CARE.DownedSeconds then
                local stableId = o.downedStable or o.stable
                V.DeleteNet(o.netId)
                V.Out[id] = nil
                MySQL.update.await("UPDATE rm_horses SET stable = ? WHERE id = ? AND status = 'injured'", { stableId, id })
                if GetPlayerName(o.src) then
                    TriggerClientEvent(RES .. ':gone', o.src, 'horse', id)
                    RM.Notify(o.src, ('Dein Pferd wurde in den %s gebracht. Dort kannst du die Genesung beauftragen.'):format(V.StableLabel(stableId)), 'warning', 10000)
                end
            end
        else
            local ent = V.Entity(o.netId)
            if ent and GetEntityHealth(ent) <= 0 then V.MarkDowned(id) end
        end
    end
    if V.Due('pool_duty', C.Pool.OffDutyCheckSeconds, now) then
        for netId, p in pairs(V.Pool) do
            if not GetPlayerName(p.src) or not V.OnDuty(p.src, p.job) then
                V.DeleteNet(netId)
                V.Pool[netId] = nil
                if GetPlayerName(p.src) then TriggerClientEvent(RES .. ':gone', p.src, 'pool', netId) end
                if GetPlayerName(p.src) then RM.Notify(p.src, ('Dienstende: %s wurde zurueckgebracht.'):format(p.label or 'Dienst-Tier'), 'info') end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Verbindungsende, Neustart
---------------------------------------------------------------------------
V.On('dropped', function(src)
    for token, p in pairs(V.Pending) do if p.src == src then V.Pending[token] = nil end end
    local horses, wagons = {}, {}
    for id, o in pairs(V.Out) do if o.src == src then horses[#horses + 1] = { id = id, o = o } end end
    for id, o in pairs(V.WagonsOut) do if o.src == src then wagons[#wagons + 1] = { id = id, o = o } end end
    for netId, p in pairs(V.Pool) do
        if p.src == src then V.DeleteNet(netId) V.Pool[netId] = nil end
    end
    if not S.DespawnOnDrop then return end
    CreateThread(function()
        for _, x in ipairs(horses) do
            RM.WithLock('stables:h:' .. x.id, function()
                V.StableHorse(x.id, x.o.downed and (x.o.downedStable or x.o.stable) or x.o.stable, 'dropped')
            end)
        end
        for _, x in ipairs(wagons) do V.StableWagon(x.id, x.o.stable) end
    end)
end)

V.On('ready', function()
    -- Nach Neustart existieren keine ausgegebenen Entitaeten mehr
    MySQL.update.await("UPDATE rm_horses SET status = 'stabled', care_at = ? WHERE status = 'out'", { os.time() })
    MySQL.update.await("UPDATE rm_wagons SET status = 'stabled' WHERE status = 'out'")
end)
