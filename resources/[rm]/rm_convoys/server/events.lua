--[[
    rm_convoys :: server/events.lua
    Ereignisse unterwegs (Achsbruch, Unwetter, Furt, Hinterhalt), Reparatur mit Wagenrad, Ueberfall auf stehende Wagen
    (Aktivitaetsregel, Gesetz wird gerufen, Ladung wird zu gestohlener Siedlerfracht), Hehler mit Tagesgrenze.
]]

local T = Treck
local C = Config
local L = ConvoyLogic
local E = C.Events
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Zeitaktion (Server misst, Bewegung bricht ab)
---------------------------------------------------------------------------
function T.Timed(src, seconds, label, anim, check)
    if T.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    T.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label, anim = anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
        if check then
            local okC, whyC = check()
            if not okC then ok, why = false, whyC or 'interrupted' break end
        end
    end
    T.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

T.Callback('cancel', function(src)
    local job = T.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

local function lose(c, m, n, why)
    local before = L.Int(m.crates)
    m.crates = math.max(0, before - L.Int(n))
    if m.crates < before then
        T.Log(c, why, ('%s verliert %d Kiste(n)'):format(m.name, before - m.crates))
        if m.src and GetPlayerName(m.src) then RM.Notify(m.src, ('Ihr habt %d Kiste(n) verloren.'):format(before - m.crates), 'warning') end
    end
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
local fire = {}

function fire.axle(c, active)
    local pool = {}
    for _, m in ipairs(active) do if not m.broken and not m.dropped then pool[#pool + 1] = m end end
    if #pool == 0 then return end
    local m = pool[math.random(1, #pool)]
    m.broken = now() + E.BrokenMinutes * 60
    T.SetWagonState(m, c, true)
    T.Log(c, 'axle', ('Achsbruch am Wagen von %s'):format(m.name))
    T.Notify(c, ('Achsbruch am Wagen von %s! Mit einem Wagenrad reparieren (%d Min. Zeit).'):format(m.name, E.BrokenMinutes), 'warning')
end

function fire.storm(c)
    c.stormUntil = now() + E.StormMinutes * 60
    T.Log(c, 'storm', 'Unwetter zieht auf')
    T.Notify(c, ('Unwetter! Fuer %d Minuten dicht beieinander bleiben.'):format(E.StormMinutes), 'warning')
end

function fire.ford(c)
    T.Log(c, 'ford', 'Furt voraus')
    T.Notify(c, ('Furt voraus! Begleitreiter in %d Sekunden an die Wagen, sonst wird Ladung nass.'):format(E.FordWarnSeconds), 'warning')
    local id = c.id
    SetTimeout(E.FordWarnSeconds * 1000, function()
        local cc = T.Convoys[id]
        if not cc or cc.status ~= 'moving' then return end
        local riders = {}
        T.Each(cc, function(m)
            if m.role == 'rider' and m.src then
                local p = RM.GetCoords(m.src)
                if p then riders[#riders + 1] = p end
            end
        end)
        T.Each(cc, function(m)
            if m.role ~= 'wagon' or m.arrived then return end
            local ent = T.Entity(m.net)
            if not ent then return end
            local wp = GetEntityCoords(ent)
            local helped = false
            for _, p in ipairs(riders) do if #(p - wp) <= E.FordEscortRadius then helped = true break end end
            if not helped then lose(cc, m, E.FordLoss, 'ford') end
        end)
    end)
end

function fire.ambush(c, active)
    local pts = {}
    for _, m in ipairs(active) do if m.pos then pts[#pts + 1] = m.pos end end
    local center = L.Centroid(pts)
    if not center then return end
    local host
    local leader = c.members[c.leaderCid]
    if leader and not leader.dropped and leader.src and GetPlayerName(leader.src) then host = leader.src end
    if not host then for _, m in ipairs(active) do if m.src and GetPlayerName(m.src) then host = m.src break end end end
    if not host then return end
    local a = math.random() * math.pi * 2
    local spot = { x = center.x + math.cos(a) * E.AmbushDistance, y = center.y + math.sin(a) * E.AmbushDistance, z = center.z }
    TriggerClientEvent(RES .. ':ambush', host, { coords = spot, count = math.random(E.AmbushPedsMin, E.AmbushPedsMax), models = E.AmbushModels, seconds = E.AmbushSeconds })
    T.Log(c, 'ambush', 'Hinterhalt!')
    T.Notify(c, 'Hinterhalt! Verteidigt die Wagen.', 'error')
    local id = c.id
    SetTimeout(E.AmbushSeconds * 1000, function()
        local cc = T.Convoys[id]
        if not cc or cc.status ~= 'moving' then return end
        T.Each(cc, function(m)
            if m.role == 'wagon' and not m.arrived and m.src and RM.SafeExport('rm_core_bridge', 'IsDead', false, m.src) then
                lose(cc, m, E.AmbushLoss, 'ambush')
            end
        end)
    end)
end

function T.FireEvent(c, active)
    local kind = L.PickEvent(E.Weights, math.random())
    if kind and fire[kind] then fire[kind](c, active) end
end

---------------------------------------------------------------------------
-- Reparatur nach Achsbruch (jedes Mitglied mit Wagenrad)
---------------------------------------------------------------------------
T.Callback('repair', function(src, netId)
    netId = math.tointeger(tonumber(netId))
    local id = netId and T.WagonIn[netId]
    local c = id and T.Convoys[id]
    if not c or c.status ~= 'moving' then return false, 'not_broken' end
    local cid = T.Cid(src)
    if T.MemberOf[cid] ~= c.id then return false, 'not_member' end
    local m
    for _, x in pairs(c.members) do if x.net == netId and not x.dropped then m = x end end
    if not m or not m.broken then return false, 'not_broken' end
    local ent = T.Entity(netId)
    local pos = RM.GetCoords(src)
    if not ent or not pos or #(pos - GetEntityCoords(ent)) > E.RepairRadius then return false, 'too_far' end
    if L.Int(RM.Bridge.GetItemCount(src, C.Items.Wheel)) < 1 then return false, 'need_wheel' end
    local ok, why = T.Timed(src, E.RepairSeconds, 'Rad wechseln', 'repair', function()
        if not m.broken or m.dropped then return false, 'not_broken' end
        return true
    end)
    if not ok then return false, why end
    if not RM.Bridge.RemoveItem(src, C.Items.Wheel, 1, nil, nil, 'convoy_repair') then return false, 'need_wheel' end
    m.broken = nil
    T.SetWagonState(m, c, false)
    T.Log(c, 'repair', ('%s repariert den Wagen von %s'):format(T.Name(src), m.name))
    T.Notify(c, ('Der Wagen von %s ist wieder fahrbereit.'):format(m.name), 'success')
    T.Audit(src, 'convoy_repair', { id = c.id, wagon = m.wagonId })
    return true, { result = { label = 'Wagen repariert' } }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ueberfall
---------------------------------------------------------------------------
local RD = C.Raid

T.Callback('rob', function(src, netId)
    netId = math.tointeger(tonumber(netId))
    local id = netId and T.WagonIn[netId]
    local c = id and T.Convoys[id]
    if not c or c.status ~= 'moving' then return false, 'no_convoy' end
    local cid = T.Cid(src)
    if T.MemberOf[cid] == c.id or c.members[cid] then return false, 'own_convoy' end
    local m
    for _, x in pairs(c.members) do if x.net == netId and not x.dropped then m = x end end
    if not m or m.arrived then return false, 'no_convoy' end
    if L.Int(m.crates) <= 0 then return false, 'no_cargo' end
    if c.raided[netId] then return false, 'target_cooldown' end
    local ent = T.Entity(netId)
    local pos = RM.GetCoords(src)
    if not ent or not pos or #(pos - GetEntityCoords(ent)) > RD.Radius then return false, 'too_far' end
    if RM.EntitySpeed(ent) > RD.StopSpeed then return false, 'wagon_moving' end
    if not RM.Cooldown(src, 'convoy_rob', RD.PlayerCooldownMinutes * 60000) then return false, 'cooldown' end
    local crew = 0
    for _, p in ipairs(RM.GetPlayersInRadius(GetEntityCoords(ent), RD.ParticipantRadius) or {}) do
        if not c.members[T.Cid(p) or ''] then crew = crew + 1 end
    end
    local okRule, whyRule = RM.SafeExport('rm_job_creator', 'CheckActivityRule', true, RD.Rule, math.max(1, crew))
    if not okRule then
        RM.ResetCooldown(src, 'convoy_rob')
        return false, whyRule or 'not_enough_rivals'
    end
    c.raided[netId] = true
    local here = GetEntityCoords(ent)
    RM.SafeExport('rm_core_bridge', 'Dispatch', 0, RD.AlertLaw, { title = 'Ueberfall auf Treck', message = ('Ein Wagen des Trecks %s wird ausgeraubt.'):format(c.route.label),
        coords = here, sprite = 'blip_ambient_wagon' })
    T.Notify(c, ('Ueberfall auf den Wagen von %s!'):format(m.name), 'error')
    T.Audit(src, 'convoy_raid_started', { id = c.id, wagon = m.wagonId, crew = crew }, 2)
    local ok, why = T.Timed(src, RD.Seconds, 'Ladung abwerfen', 'rob', function()
        local e = T.Entity(netId)
        if not e or m.dropped or m.arrived then return false, 'no_convoy' end
        if RM.EntitySpeed(e) > RD.StopSpeed * 3 then return false, 'wagon_moving' end
        return true
    end)
    if not ok then return false, why end
    local take = math.min(RD.Crates, L.Int(m.crates))
    if take <= 0 then return false, 'no_cargo' end
    local meta = { stolen = true, convoy = c.id, label = 'Siedlerfracht (gestohlen)', description = ('Aus dem Treck %s.'):format(c.route.label) }
    if not RM.Bridge.CanCarryItem(src, C.Items.Cargo, take, meta) then return false, 'cannot_carry' end
    m.crates = m.crates - take
    if not RM.Bridge.AddItem(src, C.Items.Cargo, take, meta, nil, 'convoy_raid') then
        m.crates = m.crates + take
        return false, 'cannot_carry'
    end
    MySQL.insert.await('INSERT INTO rm_convoy_ledger (cid, convoy_id, kind, qty, created_at) VALUES (?, ?, ?, ?, ?)', { cid, c.id, 'raid', take, now() })
    T.Log(c, 'raid', ('Ueberfall: %d Kiste(n) vom Wagen von %s geraubt'):format(take, m.name))
    if m.src and GetPlayerName(m.src) then RM.Notify(m.src, ('Raeuber haben %d Kiste(n) erbeutet.'):format(take), 'error') end
    RM.SafeExport('rm_aliases', 'AddNotoriety', nil, src, RD.Notoriety, 'convoy_raid', here)
    T.Audit(src, 'convoy_raided', { id = c.id, wagon = m.wagonId, crates = take }, 2)
    return true, { result = { label = ('%d Kiste(n) erbeutet'):format(take) } }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Hehler
---------------------------------------------------------------------------
local FN = C.Fence

local function stolenStacks(src)
    local out, total = {}, 0
    for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(it) == 'table' and it.name == C.Items.Cargo and type(it.metadata) == 'table' and it.metadata.stolen == true then
            out[#out + 1] = { slot = it.slot, count = L.Int(it.count) }
            total = total + L.Int(it.count)
        end
    end
    return out, total
end

local function soldToday(cid)
    return L.Int(MySQL.scalar.await("SELECT COALESCE(SUM(qty), 0) FROM rm_convoy_ledger WHERE cid = ? AND kind = 'fence' AND created_at > ?", { cid, now() - 86400 }))
end

local function atFence(src)
    local pos = RM.GetCoords(src)
    return FN.Enabled and pos and #(pos - FN.coords) <= C.Radius + 1.5
end

T.Callback('fenceSell', function(src, qty)
    if not atFence(src) then return false, 'not_at_fence' end
    qty = RM.V.Int(qty, 1, 100)
    if not qty then return false, 'invalid_amount' end
    local cid = T.Cid(src)
    return RM.WithLock('convoy_fence:' .. cid, function()
        local stacks, have = stolenStacks(src)
        local q = math.min(qty, have, FN.DailyCrates - soldToday(cid))
        if have <= 0 then return false, 'no_stolen_goods' end
        if q <= 0 then return false, 'daily_cap' end
        local removed = 0
        for _, s in ipairs(stacks) do
            if removed >= q then break end
            local n = math.min(s.count, q - removed)
            if RM.Bridge.RemoveItem(src, C.Items.Cargo, n, nil, s.slot, 'convoy_fence') then removed = removed + n end
        end
        if removed <= 0 then return false, 'item_changed' end
        local amount = removed * FN.Price
        if not RM.Bridge.AddMoney(src, amount, 'cash', 'convoy_fence') then
            RM.Bridge.AddItem(src, C.Items.Cargo, removed, { stolen = true, label = 'Siedlerfracht (gestohlen)' }, nil, 'convoy_fence_refund')
            return false, 'payment_failed'
        end
        MySQL.insert.await('INSERT INTO rm_convoy_ledger (cid, convoy_id, kind, qty, amount, created_at) VALUES (?, 0, ?, ?, ?, ?)', { cid, 'fence', removed, amount, now() })
        T.Audit(src, 'fence_sold', { qty = removed, amount = amount }, 1)
        return true, { view = T.View(src), result = { label = ('%d Kiste(n) verkauft'):format(removed), amount = amount } }
    end)
end, { rate = 4, window = 10000 })

function T.ExtendView(src, view)
    if atFence(src) then
        local _, have = stolenStacks(src)
        view.fence = { label = FN.Label, price = FN.Price, have = have, left = math.max(0, FN.DailyCrates - soldToday(T.Cid(src))), daily = FN.DailyCrates }
    end
end
