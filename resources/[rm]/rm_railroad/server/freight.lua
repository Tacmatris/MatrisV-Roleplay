--[[
    rm_railroad :: server/freight.lua
    Gueterverkehr mit Frachtbrief.

    Ablauf einer Sendung (Status in rm_rail_consignments, jeder Wechsel ist ein bedingtes UPDATE):
      pending (wartet am Ursprung) -> loaded (im Spielerzug) -> arrived (abholbereit) -> collected
      pending -> transit (Linienzug, nach WaitHours oder sofort bei Express) -> arrived
      loaded -> robbed (Ueberfall auf einen stehenden Zug)
    Gegenstaende verlassen das Inventar beim Buchen (RM.Cargo.Take) und kommen erst nach dem Statuswechsel
    arrived -> collected zurueck (RM.Cargo.Give). Der Frachtbrief ist ein gesiegeltes Dokument und wird beim Abholen
    atomar eingeloest: zwei Kopien desselben Briefs holen die Ware nie zweimal ab.
    Die Frachtgebuehr bleibt bis zur Ankunft in Treuhand (Spalte fee); erst dann geht sie an Bahn, Stadt und Lokfuehrer.
    Bei einem Ueberfall bekommt der Versender sie zurueck.
]]

local R = Rail
local C = Config
local L = RailLogic
local F = C.Freight

local function now() return os.time() end

local function rowOut(r)
    return {
        id = L.Int(r.id), from = r.from_station, to = r.to_station, fromLabel = R.StationLabel(r.from_station), toLabel = R.StationLabel(r.to_station),
        status = r.status, statusLabel = L.STATUS[r.status] or r.status, mode = r.mode, summary = r.summary, weight = L.Int(r.weight),
        fee = L.Int(r.fee), eta = L.Int(r.eta), at = r.at_station, atLabel = R.StationLabel(r.at_station), shipper = r.shipper_name,
        created = L.Int(r.created_at),
    }
end

local function getRow(id)
    id = math.tointeger(tonumber(id))
    if not id or id < 1 then return nil end
    return MySQL.single.await('SELECT * FROM rm_rail_consignments WHERE id = ?', { id })
end

function R.FreightView(src, st)
    local cid = R.Cid(src)
    local mine = {}
    for _, r in ipairs(MySQL.query.await([[SELECT * FROM rm_rail_consignments WHERE shipper_cid = ? AND (status IN ('pending','loaded','transit','arrived')
        OR updated_at > ?) ORDER BY id DESC LIMIT 20]], { cid, now() - 3 * 86400 }) or {}) do mine[#mine + 1] = rowOut(r) end
    local out = { mine = mine, maxWeight = F.MaxWeight, maxStacks = F.MaxStacks, waitHours = F.WaitHours,
        fee = { base = F.BaseFee, perKg = F.PerKg, perMinute = F.PerMinute, express = F.ExpressFactor } }
    if st and R.StationAt(src, 'freight') then
        out.here = st.id
        local waybills = {}
        for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Waybill, { type = 'rail_waybill' }) or {}) do
            local d = e.doc and e.doc.data or {}
            local r = d.cons and getRow(d.cons) or nil
            waybills[#waybills + 1] = { slot = e.slot, status = e.status, statusLabel = e.statusLabel, id = L.Int(d.cons), to = d.to, toLabel = R.StationLabel(d.to),
                summary = d.summary, ready = r ~= nil and r.status == 'arrived' and r.to_station == st.id, state = r and (L.STATUS[r.status] or r.status) or 'unbekannt' }
        end
        out.waybills = waybills
        local dests = {}
        for _, s in ipairs(C.Stations) do
            if s.id ~= st.id then
                local route = R.RouteOf(st.id, s.id)
                if route then dests[#dests + 1] = { id = s.id, label = s.label, minutes = route.minutes } end
            end
        end
        table.sort(dests, function(a, b) return a.minutes < b.minutes end)
        out.destinations = dests
        local inv = {}
        for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
            if type(it) == 'table' and it.name and L.Int(it.count) > 0 and RM.Cargo.Allowed(it.name, F.Deny) then
                inv[#inv + 1] = { slot = it.slot, name = it.name, label = (type(it.metadata) == 'table' and it.metadata.label) or it.label or it.name,
                    count = L.Int(it.count), weight = L.Int(it.weight) }
            end
        end
        table.sort(inv, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
        out.inventory = inv
        if R.Has(src, C.Caps.Freight) then
            local netId, t = R.TrainOf(src)
            local train = netId and { netId = netId, line = t.line, here = R.TrainAt(netId, st.id) == true } or nil
            local ready, aboard = {}, {}
            if train then
                local line = R.Line(t.line)
                for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_rail_consignments WHERE status = 'pending' AND at_station = ? ORDER BY id LIMIT 40", { st.id }) or {}) do
                    if L.OnLine(line, st.id, r.to_station) then ready[#ready + 1] = rowOut(r) end
                end
                for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_rail_consignments WHERE status = 'loaded' AND train_net = ? ORDER BY id", { netId }) or {}) do
                    aboard[#aboard + 1] = rowOut(r)
                end
            end
            out.crew = { train = train, ready = ready, aboard = aboard }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Auszahlung bei Ankunft (einmalig: paid_out wird im selben UPDATE gesetzt wie der Status)
---------------------------------------------------------------------------
local function payout(r, driverSrc)
    local fee = L.Int(r.fee)
    if fee <= 0 then return end
    local cityPart, rest = L.Split(fee, C.Revenue.CityShare)
    local driverPart = 0
    if driverSrc and rest > 0 then
        driverPart = math.floor(rest * L.Clamp(F.DriverShare, 0, 1))
        rest = rest - driverPart
    end
    local st = R.Station(r.from_station)
    local city = st and st.city or 'state'
    if rest > 0 then
        if R.JobExists() and RM.Jobs.AddJobFunds(C.Job, rest, ('rail_freight:%d'):format(L.Int(r.id))) then
            rest = 0
        end
    end
    if cityPart + rest > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, cityPart + rest, ('rail_freight:%d'):format(L.Int(r.id))) end
    if driverPart > 0 then
        if not RM.Bridge.AddMoney(driverSrc, driverPart, 'cash', 'rail_freight_driver') then
            RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, driverPart, 'rail_freight_driver_fallback')
        end
    end
    R.Log('freight', '', r.to_station, r.shipper_cid, ('Sendung %d angekommen'):format(L.Int(r.id)), fee)
end

local function notifyShipper(r, text)
    local s = R.SrcOf(r.shipper_cid)
    if s then RM.Notify(s, text, 'info', 8000) end
end

---------------------------------------------------------------------------
-- Buchen
---------------------------------------------------------------------------
R.Callback('book', function(src, to, picks, mode)
    local st = R.StationAt(src, 'freight')
    if not st then return false, 'not_at_freight' end
    if type(to) ~= 'string' or not R.Station(to) or to == st.id then return false, 'invalid_destination' end
    local express = mode == 'express'
    if mode ~= 'express' and mode ~= 'train' then return false, 'invalid_mode' end
    local route = R.RouteOf(st.id, to)
    if not route then return false, 'no_route' end
    if express and L.RouteClosed(route, R.Closures, now()) then return false, 'line_closed' end
    local cid = R.Cid(src)
    if not RM.Bridge.CanCarryItem(src, C.Items.Waybill, 1) then return false, 'cannot_carry' end
    return RM.WithLock('rail_book:' .. cid, function()
        local open = L.Int(MySQL.scalar.await([[SELECT COUNT(*) FROM rm_rail_consignments WHERE shipper_cid = ?
            AND status IN ('pending','loaded','transit','arrived')]], { cid }))
        if open >= F.MaxOpenPerCharacter then return false, 'too_many_consignments' end
        local okT, list, weight = RM.Cargo.Take(src, picks, { maxStacks = F.MaxStacks, maxWeight = F.MaxWeight, deny = F.Deny, reason = 'rail_freight' })
        if not okT then return false, list end
        local fee = L.FreightFee(weight, route.minutes, express, F)
        if not RM.Bridge.RemoveMoney(src, fee, 'cash', 'rail_freight_fee') then
            RM.Cargo.Give(src, list, 'rail_freight_refund')
            return false, 'insufficient_funds'
        end
        local t = now()
        local summary = RM.Cargo.Summary(list, 4):sub(1, 200)
        local status = express and 'transit' or 'pending'
        local eta = express and L.NpcEta(t, route.minutes, F) or (t + F.WaitHours * 3600)
        local id = MySQL.insert.await([[INSERT INTO rm_rail_consignments (shipper_cid, shipper_name, from_station, to_station, route_minutes, items, summary,
            weight, fee, mode, status, at_station, eta, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
            cid, R.Name(src), st.id, to, route.minutes, RM.Cargo.Encode(list), summary, weight, fee, express and 'npc' or 'train', status, st.id, eta, t, t })
        if not id then
            RM.Bridge.AddMoney(src, fee, 'cash', 'rail_freight_refund')
            RM.Cargo.Give(src, list, 'rail_freight_refund')
            return false, 'db_error'
        end
        local okD, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Waybill, {
            type = 'rail_waybill', holder_cid = cid, holder = R.Name(src), issuer_job = C.Job,
            data = { cons = id, from = st.id, to = to, summary = summary:sub(1, 120) },
        }, {
            label = ('Frachtbrief Nr. %d'):format(id),
            description = ('%s -> %s: %s'):format(R.StationLabel(st.id), R.StationLabel(to), summary),
        })
        if not okD then
            MySQL.update.await("DELETE FROM rm_rail_consignments WHERE id = ? AND status = ?", { id, status })
            RM.Bridge.AddMoney(src, fee, 'cash', 'rail_freight_refund')
            RM.Cargo.Give(src, list, 'rail_freight_refund')
            return false, serial == 'cannot_carry' and 'cannot_carry' or 'document_failed'
        end
        MySQL.update.await('UPDATE rm_rail_consignments SET waybill = ? WHERE id = ?', { serial, id })
        R.Audit(src, 'freight_booked', { id = id, from = st.id, to = to, weight = weight, fee = fee, express = express, items = #list })
        return true, { view = R.View(src), result = { label = ('Sendung Nr. %d aufgegeben'):format(id), amount = fee } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Laden & Entladen (Lokfuehrer mit rail.freight_manage, eigener Zug steht am Bahnsteig)
---------------------------------------------------------------------------
local function crewCheck(src)
    local st = R.StationAt(src, 'freight')
    if not st then return nil, 'not_at_freight' end
    if not R.Has(src, C.Caps.Freight) then return nil, 'no_capability' end
    local netId, t = R.TrainOf(src)
    if not netId then return nil, 'no_train' end
    local okAt, why = R.TrainAt(netId, st.id)
    if not okAt then return nil, why end
    local ent = R.TrainEntity(netId)
    local pos = RM.GetCoords(src)
    if not ent or not pos or #(pos - GetEntityCoords(ent)) > C.Trains.CrewRadius + C.Trains.PlatformRadius then return nil, 'too_far_from_train' end
    return st, netId, t
end

R.Callback('load', function(src, ids)
    local st, netId, t = crewCheck(src)
    if not st then return false, netId end
    if type(ids) ~= 'table' or #ids == 0 or #ids > 40 then return false, 'nothing_selected' end
    local line = R.Line(t.line)
    local n = 0
    for _, raw in ipairs(ids) do
        local id = math.tointeger(tonumber(raw))
        local r = id and getRow(id)
        if r and r.status == 'pending' and r.at_station == st.id and L.OnLine(line, st.id, r.to_station) then
            local ok = MySQL.update.await([[UPDATE rm_rail_consignments SET status = 'loaded', train_net = ?, updated_at = ?
                WHERE id = ? AND status = 'pending' AND at_station = ?]], { netId, now(), id, st.id })
            if ok == 1 then
                n = n + 1
                notifyShipper(r, ('Sendung Nr. %d ist im Zug Richtung %s.'):format(id, R.StationLabel(r.to_station)))
            end
        end
    end
    if n == 0 then return false, 'nothing_loaded' end
    R.Audit(src, 'freight_loaded', { station = st.id, net = netId, count = n })
    return true, { view = R.View(src), result = { label = ('%d Sendung(en) verladen'):format(n) } }
end, { rate = 4, window = 10000 })

R.Callback('unload', function(src)
    local st, netId = crewCheck(src)
    if not st then return false, netId end
    local rows = MySQL.query.await("SELECT * FROM rm_rail_consignments WHERE status = 'loaded' AND train_net = ? AND to_station = ?", { netId, st.id }) or {}
    if #rows == 0 then return false, 'nothing_for_here' end
    local n, total = 0, 0
    for _, r in ipairs(rows) do
        local ok = MySQL.update.await([[UPDATE rm_rail_consignments SET status = 'arrived', at_station = to_station, train_net = 0, paid_out = 1, updated_at = ?
            WHERE id = ? AND status = 'loaded' AND train_net = ? AND paid_out = 0]], { now(), r.id, netId })
        if ok == 1 then
            n = n + 1
            total = total + L.Int(r.fee)
            payout(r, src)
            notifyShipper(r, ('Sendung Nr. %d ist in %s abholbereit.'):format(L.Int(r.id), R.StationLabel(r.to_station)))
        end
    end
    R.Audit(src, 'freight_unloaded', { station = st.id, net = netId, count = n, fees = total })
    return true, { view = R.View(src), result = { label = ('%d Sendung(en) entladen'):format(n) } }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Abholen mit Frachtbrief (wer den gueltigen Brief vorlegt, bekommt die Ware)
---------------------------------------------------------------------------
R.Callback('collect', function(src, slot)
    local st = R.StationAt(src, 'freight')
    if not st then return false, 'not_at_freight' end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Waybill, { type = 'rail_waybill' }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'waybill_not_found' end
    if entry.status == 'forged' or entry.status == 'no_seal' then
        R.Audit(src, 'waybill_forged', { slot = slot, serial = entry.doc and entry.doc.serial }, 3)
        return false, 'waybill_forged'
    end
    if entry.status ~= 'valid' then return false, 'waybill_invalid' end
    local d = entry.doc.data or {}
    local r = getRow(d.cons)
    if not r or r.waybill ~= entry.doc.serial then return false, 'waybill_invalid' end
    if r.status ~= 'arrived' then return false, 'not_arrived' end
    if r.to_station ~= st.id then return false, 'wrong_station' end
    local list = RM.Cargo.Decode(r.items)
    if not list then
        R.Audit(src, 'freight_corrupt', { id = r.id }, 3)
        return false, 'consignment_broken'
    end
    if not RM.Cargo.CanGive(src, list) then return false, 'cannot_carry' end
    return RM.WithLock('rail_cons:' .. r.id, function()
        local okR, whyR = RM.SafeExport('rm_core_bridge', 'ReserveDocument', false, entry.doc.serial, 'rail_collect')
        if not okR then return false, whyR or 'waybill_invalid' end
        local n = MySQL.update.await("UPDATE rm_rail_consignments SET status = 'collected', updated_at = ? WHERE id = ? AND status = 'arrived' AND to_station = ?",
            { now(), r.id, st.id })
        if n ~= 1 then
            RM.SafeExport('rm_core_bridge', 'ReleaseDocument', false, entry.doc.serial)
            return false, 'not_arrived'
        end
        if not RM.Cargo.Give(src, list, 'rail_freight_collect') then
            MySQL.update.await("UPDATE rm_rail_consignments SET status = 'arrived', updated_at = ? WHERE id = ? AND status = 'collected'", { now(), r.id })
            RM.SafeExport('rm_core_bridge', 'ReleaseDocument', false, entry.doc.serial)
            return false, 'cannot_carry'
        end
        RM.Bridge.RemoveItem(src, C.Items.Waybill, 1, nil, slot, 'rail_waybill_used')
        R.Audit(src, 'freight_collected', { id = r.id, station = st.id, shipper = r.shipper_cid, by = R.Cid(src) })
        return true, { view = R.View(src), result = { label = ('Sendung Nr. %d abgeholt'):format(L.Int(r.id)) } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Ueberfall: Frachtwagen eines stehenden Spielerzugs aufbrechen
---------------------------------------------------------------------------
local robCooldown = {}

R.Callback('rob', function(src, netId)
    local RB = C.Robbery
    if not RB.Enabled then return false, 'disabled' end
    netId = math.tointeger(tonumber(netId))
    local t = netId and R.Trains[netId]
    if not t then return false, 'no_train' end
    local ent = R.TrainEntity(netId)
    if not ent then return false, 'no_train' end
    if RM.EntitySpeed(ent) > C.Trains.StopSpeed then return false, 'train_moving' end
    local pos = RM.GetCoords(src)
    if not pos or #(pos - GetEntityCoords(ent)) > RB.Radius + 30.0 then return false, 'too_far_from_train' end
    if t.cid == R.Cid(src) then return false, 'own_train' end
    local tool
    for _, item in ipairs(C.Items.RobTools) do
        if R.Count(src, item) > 0 then tool = item break end
    end
    if not tool then return false, 'need_tool' end
    local cargo = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_rail_consignments WHERE status = 'loaded' AND train_net = ?", { netId }))
    if cargo == 0 then return false, 'no_cargo' end
    if (robCooldown[netId] or 0) > now() then return false, 'target_cooldown' end
    if not RM.Cooldown(src, 'rail_rob', RB.CooldownMinutes * 60000) then return false, 'cooldown' end
    local crew = 0
    for _, p in ipairs(RM.GetPlayersInRadius(GetEntityCoords(ent), 25.0) or {}) do
        if p ~= t.src then crew = crew + 1 end
    end
    local okRule, whyRule = RM.SafeExport('rm_job_creator', 'CheckActivityRule', true, RB.Rule, math.max(1, crew))
    if not okRule then
        RM.ResetCooldown(src, 'rail_rob')
        return false, whyRule or 'not_enough_law'
    end
    robCooldown[netId] = now() + RB.CooldownMinutes * 60
    local here = GetEntityCoords(ent)
    RM.SafeExport('rm_core_bridge', 'Dispatch', 0, RB.AlertLaw, { title = 'Zugueberfall', message = ('Ein Zug der %s wird ausgeraubt.'):format(R.Line(t.line).label),
        coords = here, sprite = 'blip_ambient_train' })
    if t.src and GetPlayerName(t.src) then RM.Notify(t.src, 'Jemand bricht den Frachtwagen auf!', 'error', 8000) end
    R.Audit(src, 'robbery_started', { net = netId, line = t.line }, 2)
    local okT, whyT = R.Timed(src, RB.Seconds, 'Frachtwagen aufbrechen', 'rob', function()
        local e = R.TrainEntity(netId)
        if not e or not R.Trains[netId] then return false, 'no_train' end
        if RM.EntitySpeed(e) > C.Trains.StopSpeed then return false, 'train_moving' end
        return true
    end)
    if not okT then return false, whyT end
    if C.Items.ConsumeOnRob[tool] then RM.Bridge.RemoveItem(src, tool, 1, nil, nil, 'rail_rob_tool') end
    local rows = MySQL.query.await("SELECT * FROM rm_rail_consignments WHERE status = 'loaded' AND train_net = ? ORDER BY RAND() LIMIT ?", { netId, RB.MaxConsignments }) or {}
    local taken, labels = 0, {}
    for _, r in ipairs(rows) do
        local list = RM.Cargo.Decode(r.items)
        if list and RM.Cargo.CanGive(src, list) then
            local n = MySQL.update.await("UPDATE rm_rail_consignments SET status = 'robbed', train_net = 0, updated_at = ? WHERE id = ? AND status = 'loaded' AND train_net = ?",
                { now(), r.id, netId })
            if n == 1 then
                if RM.Cargo.Give(src, list, 'rail_robbery') then
                    taken = taken + 1
                    labels[#labels + 1] = r.summary
                    if r.waybill ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, r.waybill, 'rail_robbed', src) end
                    local fee = L.Int(r.fee)
                    local shipper = R.SrcOf(r.shipper_cid)
                    if fee > 0 then
                        if shipper then RM.Bridge.AddMoney(shipper, fee, 'cash', 'rail_robbery_refund')
                        else RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, r.shipper_cid, fee, 'cash', 'rail_robbery_refund') end
                    end
                    if shipper then RM.Notify(shipper, ('Sendung Nr. %d wurde bei einem Zugueberfall geraubt. Die Frachtgebuehr wird erstattet.'):format(L.Int(r.id)), 'error', 10000) end
                    R.Log('robbery', t.line, t.lastStation, R.Cid(src), ('Sendung %d geraubt'):format(L.Int(r.id)), fee)
                else
                    MySQL.update.await("UPDATE rm_rail_consignments SET status = 'loaded', train_net = ? WHERE id = ? AND status = 'robbed'", { netId, r.id })
                end
            end
        end
    end
    if taken == 0 then return false, 'cannot_carry' end
    if RM.IsStarted('rm_aliases') and RB.Notoriety > 0 then
        RM.SafeExport('rm_aliases', 'AddNotoriety', nil, src, RB.Notoriety, 'train_robbery', here)
    end
    R.Audit(src, 'robbery_done', { net = netId, line = t.line, count = taken }, 2)
    return true, { result = { label = ('Erbeutet: %s'):format(table.concat(labels, '; '):sub(1, 120)) } }
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Linienzug (NPC): wartende Sendungen nach Ablauf der Wartezeit losschicken, unterwegs befindliche ankommen lassen
---------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(F.TickSeconds * 1000)
        if R.Ready then
            local t = now()
            for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_rail_consignments WHERE status = 'pending' AND eta <= ? ORDER BY id LIMIT 100", { t }) or {}) do
                local route = R.RouteOf(r.at_station, r.to_station)
                if route and not L.RouteClosed(route, R.Closures, t) then
                    MySQL.update.await("UPDATE rm_rail_consignments SET status = 'transit', mode = 'npc', eta = ?, updated_at = ? WHERE id = ? AND status = 'pending'",
                        { L.NpcEta(t, route.minutes, F), t, r.id })
                end
            end
            for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_rail_consignments WHERE status = 'transit' AND eta <= ? ORDER BY id LIMIT 100", { t }) or {}) do
                local n = MySQL.update.await([[UPDATE rm_rail_consignments SET status = 'arrived', at_station = to_station, paid_out = 1, updated_at = ?
                    WHERE id = ? AND status = 'transit' AND paid_out = 0]], { t, r.id })
                if n == 1 then
                    payout(r, nil)
                    notifyShipper(r, ('Sendung Nr. %d ist in %s abholbereit.'):format(L.Int(r.id), R.StationLabel(r.to_station)))
                end
            end
        end
    end
end)

exports('GetConsignment', function(id)
    local r = getRow(id)
    return r and rowOut(r) or nil
end)
