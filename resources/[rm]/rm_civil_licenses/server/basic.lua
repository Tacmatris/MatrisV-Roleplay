--[[
    rm_civil_licenses :: server/basic.lua
    Grundverdienst ohne Festjob: Angeln, Sammeln (Pilze/Kraeuter/Beeren), Tageloehner-Auftraege, Strassenmusik, Botengaenge.
    Server bestimmt Ort, Dauer, Werkzeug, Schein, Beute und Lohn; alle Toepfe sind je Charakter gedeckelt.
]]

local V, C, L = Civil, Config, CivilLogic
local F, GA, DL, B, E = C.Fishing, C.Gathering, C.DayLabor, C.Busking, C.Errands
local HOUR, DAY = 3600, 86400

V.Tasks = {}       -- [src] = laufender Auftrag (Tageloehner oder Bote)
local nodeUntil = {}   -- [nodeId] = abgeerntet bis
V.Buskers = {}     -- [src] = { spot, cid }
local buskCd = {}  -- [cid] = gesperrt bis

---------------------------------------------------------------------------
-- Angeln
---------------------------------------------------------------------------
local baitKeys = {}
for k in pairs(F.Baits) do baitKeys[#baitKeys + 1] = k end
table.sort(baitKeys)

local function pickBait(src, wanted)
    if type(wanted) == 'string' and F.Baits[wanted] then
        return V.Count(src, wanted) > 0 and wanted or nil
    end
    local counts = RM.Bridge.SearchItems(src, 'count', baitKeys) or {}
    for _, k in ipairs(baitKeys) do
        if (tonumber(counts[k]) or 0) > 0 then return k end
    end
    return nil
end

local function hasRod(src)
    for _, r in ipairs(F.Rods) do if V.Count(src, r) > 0 then return true end end
    return false
end

V.Callback('fish', function(src, spotId, baitArg)
    local spot = V.FindById(F.Spots, spotId)
    if not spot then return false, 'invalid_input' end
    if not V.Near(src, spot.coords, spot.radius or 25.0) then return false, 'too_far' end
    if F.RequireLicense then
        local ok, why = V.HasLicenseItem(src, 'fishing')
        if not ok then return false, why == 'no_license' and 'fishing_license_required' or why end
    end
    if not hasRod(src) then return false, 'rod_required' end
    local bait = pickBait(src, baitArg)
    if not bait then return false, 'bait_required' end
    local cid = V.Cid(src)
    if V.CapRoom(cid, 'fish', HOUR, F.HourlyCatchCap) <= 0 then return false, 'hourly_cap' end
    if not RM.Cooldown(src, 'civil_fish', F.CooldownSeconds * 1000) then return false, 'cooldown' end
    local seconds = math.random(F.Seconds[1], F.Seconds[2])
    local ok, why = V.Timed(src, { seconds = seconds, label = 'Angeln ...', anim = 'fish', radius = 1.5 })
    if not ok then return false, why end
    if not RM.Bridge.RemoveItem(src, bait, 1, nil, nil, 'civil_fish_bait') then return false, 'bait_required' end
    local night = L.IsNight(V.Hour(), 21, 5)
    local season = V.Season()
    if math.random() >= L.FishChance(F, spot.kind, bait, season, night) * V.EventYield('fishing', spot.coords) then
        RM.Notify(src, 'Nichts hat angebissen - der Koeder ist weg.', 'info')
        return true, { caught = false }
    end
    local item
    if math.random() < L.RareChance(F, bait, spot) and F.Rare.Items[spot.kind] then
        local list = F.Rare.Items[spot.kind]
        item = list[math.random(#list)]
    else
        item = L.WeightedPick(F.Loot[spot.kind] or {}, math.random())
    end
    if not item then return true, { caught = false } end
    if V.CapTake(cid, 'fish', HOUR, F.HourlyCatchCap, 1) < 1 then return false, 'hourly_cap' end
    local okG, whyG = V.GiveItem(src, item, 1, nil, 'civil_fish')
    if not okG then
        V.CapGiveBack(cid, 'fish', 1)
        RM.Notify(src, 'Kein Platz - der Fisch ist dir entwischt.', 'warning')
        return false, whyG
    end
    V.Audit(src, 'fish_catch', { spot = spot.id, item = item, bait = bait })
    RM.Notify(src, ('Gefangen: %s!'):format(V.ItemLabel(item)), 'success')
    return true, { caught = true, item = item }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Sammeln
---------------------------------------------------------------------------
V.Callback('gather', function(src, nodeId)
    local node = V.FindById(GA.Nodes, nodeId)
    if not node then return false, 'invalid_input' end
    if not V.Near(src, node.coords, 3.0) then return false, 'too_far' end
    local now = os.time()
    if (nodeUntil[node.id] or 0) > now then return false, 'depleted', { seconds = nodeUntil[node.id] - now } end
    local season = V.Season()
    local sf = (node.seasons and node.seasons[season] or (node.seasons and 0 or 1)) * V.EventYield('herbs', node.coords)
    if sf <= 0 then return false, 'wrong_season' end
    local cid = V.Cid(src)
    if V.CapRoom(cid, 'gather', HOUR, GA.HourlyCap) <= 0 then return false, 'hourly_cap' end
    local ok, why = V.Timed(src, { seconds = GA.Seconds, label = ('%s sammeln'):format(node.label), anim = 'gather', anchor = node.coords, radius = 3.0 })
    if not ok then return false, why end
    return RM.WithLock('civil:node:' .. node.id, function()
        now = os.time()
        if (nodeUntil[node.id] or 0) > now then return false, 'depleted' end
        nodeUntil[node.id] = now + node.regrowMinutes * 60
        local got = {}
        for _, e in ipairs(node.loot) do
            if math.random() < e.chance * sf then
                local n = math.random(e.min, e.max)
                n = V.CapTake(cid, 'gather', HOUR, GA.HourlyCap, n)
                if n > 0 then
                    if V.GiveItem(src, e.item, n, nil, 'civil_gather') then got[#got + 1] = ('%dx %s'):format(n, V.ItemLabel(e.item))
                    else V.CapGiveBack(cid, 'gather', n) end
                end
            end
        end
        if #got == 0 then RM.Notify(src, 'Nichts Brauchbares gefunden.', 'info') else RM.Notify(src, 'Gesammelt: ' .. table.concat(got, ', '), 'success') end
        return true, { found = #got }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Auftraege (Tageloehner & Boten) - Lohn aus der Stadtkasse, bei Annahme reserviert
---------------------------------------------------------------------------
local function releaseTask(src, status)
    local t = V.Tasks[src]
    if not t then return end
    V.Tasks[src] = nil
    if t.reserved > 0 then V.TreasuryPut(t.city, t.reserved, 'task_release:' .. t.kind, src) end
    if t.kind == 'errand' and GetPlayerName(src) then
        local slot = V.FindSlot(src, E.Item, { rm_errand = t.token })
        if slot then RM.Bridge.RemoveItem(src, E.Item, 1, nil, slot.slot, 'civil_errand_void') end
    end
    if t.cid then V.LogJob(t.cid, t.kind, t.ref, t.city, 0, status or 'cancelled') end
    if GetPlayerName(src) then TriggerClientEvent('rm_civil_licenses:taskEnd', src, status or 'cancelled') end
end

--- Reservierten Lohn abrechnen: Tageskappe -> auszahlen -> Rest zurueck in die Kasse. Rueckgabe: ausgezahlt
--- (PayReserved bucht einen fehlgeschlagenen Teil selbst zurueck; reserviert = take + rest)
function V.SettleReserved(src, t, bucket, cap, due, reason)
    local take = V.CapTake(t.cid, bucket, DAY, cap, math.min(due, t.reserved))
    local paid = 0
    if take > 0 then
        if V.PayReserved(src, t.city, take, reason) then paid = take else V.CapGiveBack(t.cid, bucket, take) end
    end
    local rest = t.reserved - take
    if rest > 0 then V.TreasuryPut(t.city, rest, reason .. ':rest', src) end
    t.reserved = 0
    return paid
end

local function taskOut(t)
    if t.kind == 'labor' then
        local steps = {}
        for i, s in ipairs(t.cfg.steps) do steps[i] = { x = s.coords.x, y = s.coords.y, z = s.coords.z, label = s.label } end
        return { kind = 'labor', label = t.cfg.label, step = t.step, total = #t.cfg.steps, steps = steps, pay = t.pay, expires = t.expires }
    end
    return { kind = 'errand', label = ('Botengang nach %s'):format(t.dest.label), dest = { x = t.dest.coords.x, y = t.dest.coords.y, z = t.dest.coords.z, label = t.dest.label },
        pay = t.pay, expires = t.expires }
end

V.OverviewParts.tasks = function(src, cid, deskId, desk)
    local labor = {}
    for key, t in pairs(DL.Tasks) do
        if t.desk == deskId then labor[#labor + 1] = { key = key, label = t.label, pay = t.pay, steps = #t.steps, stamps = t.stamps == true } end
    end
    table.sort(labor, function(a, b) return a.label < b.label end)
    local cur = V.Tasks[src]
    return {
        labor = labor, errands = true, current = cur and taskOut(cur) or nil,
        laborRoom = V.CapRoom(cid, 'labor_day', DAY, DL.DailyCap), errandRoom = V.CapRoom(cid, 'errand_day', DAY, E.DailyCap),
        laborLeft = V.CapRoom(cid, 'labor_count', HOUR, DL.MaxPerHour), errandLeft = V.CapRoom(cid, 'errand_count', HOUR, E.MaxPerHour),
        treasury = tonumber(RM.SafeExport('rm_core_bridge', 'GetCityTreasury', 0, desk.city)) or 0,
    }
end

V.Callback('laborTake', function(src, key)
    local deskId, desk, why = V.RequireDesk(src)
    if not deskId then return false, why end
    local cfg = type(key) == 'string' and DL.Tasks[key]
    if not cfg or cfg.desk ~= deskId then return false, 'invalid_input' end
    if V.Tasks[src] then return false, 'task_active' end
    local cid = V.Cid(src)
    if V.CapRoom(cid, 'labor_count', HOUR, DL.MaxPerHour) < 1 then return false, 'hourly_cap' end
    if V.CapRoom(cid, 'labor_day', DAY, DL.DailyCap) < cfg.pay then return false, 'daily_cap' end
    if not RM.Cooldown(src, 'civil_labor', DL.CooldownSeconds * 1000) then return false, 'cooldown' end
    if not V.TreasuryTake(desk.city, cfg.pay, 'labor_reserve:' .. key, src) then RM.ResetCooldown(src, 'civil_labor') return false, 'treasury_empty' end
    V.CapTake(cid, 'labor_count', HOUR, DL.MaxPerHour, 1)
    local t = { kind = 'labor', ref = key, cfg = cfg, cid = cid, city = desk.city, pay = cfg.pay, reserved = cfg.pay, step = 1,
        expires = os.time() + DL.TimeLimitMinutes * 60 }
    V.Tasks[src] = t
    TriggerClientEvent('rm_civil_licenses:task', src, taskOut(t))
    return true, V.Overview(src, deskId)
end, { rate = 3, window = 10000 })

V.Callback('laborStep', function(src)
    local t = V.Tasks[src]
    if not t or t.kind ~= 'labor' then return false, 'no_task' end
    if os.time() > t.expires then releaseTask(src, 'expired') return false, 'task_expired' end
    local step = t.cfg.steps[t.step]
    if not step or not V.Near(src, step.coords, DL.StepRadius) then return false, 'wrong_place' end
    local ok, why = V.Timed(src, { seconds = step.seconds, label = step.label, anim = step.anim, anchor = step.coords, radius = DL.StepRadius })
    if not ok then return false, why end
    if V.Tasks[src] ~= t then return false, 'no_task' end
    t.step = t.step + 1
    if t.step <= #t.cfg.steps then
        TriggerClientEvent('rm_civil_licenses:task', src, taskOut(t))
        return true, { step = t.step, total = #t.cfg.steps }
    end
    -- fertig: Tageskappe pruefen, Rest zurueck in die Kasse
    V.Tasks[src] = nil
    local paid = V.SettleReserved(src, t, 'labor_day', DL.DailyCap, t.pay, 'labor:' .. t.ref)
    if t.cfg.stamps then V.MaybeCollectible(src, DL.StampChance, 'civil_labor_find') end
    V.LogJob(t.cid, 'labor', t.ref, t.city, paid, 'done')
    V.Audit(src, 'labor_done', { task = t.ref, paid = paid })
    TriggerClientEvent('rm_civil_licenses:taskEnd', src, 'done')
    RM.Notify(src, paid > 0 and ('Auftrag erledigt: %s Lohn.'):format(V.Money(paid)) or 'Auftrag erledigt - dein Tageslohn ist ausgeschoepft.', paid > 0 and 'success' or 'info')
    return true, { done = true, paid = paid }
end, { rate = 3, window = 10000 })

V.Callback('taskCancel', function(src)
    if not V.Tasks[src] then return false, 'no_task' end
    releaseTask(src, 'cancelled')
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Botengaenge
---------------------------------------------------------------------------
V.Callback('errandTake', function(src)
    local deskId, desk, why = V.RequireDesk(src)
    if not deskId then return false, why end
    if V.Tasks[src] then return false, 'task_active' end
    local cid = V.Cid(src)
    if V.CapRoom(cid, 'errand_count', HOUR, E.MaxPerHour) < 1 then return false, 'hourly_cap' end
    local options = {}
    for _, d in ipairs(E.Destinations) do
        local dist = #(d.coords - desk.coords)
        local pay, limit = L.ErrandTerms(E, dist)
        if pay then options[#options + 1] = { dest = d, pay = pay, limit = limit } end
    end
    if #options == 0 then return false, 'no_errands' end
    local pick = options[math.random(#options)]
    if V.CapRoom(cid, 'errand_day', DAY, E.DailyCap) < pick.pay then return false, 'daily_cap' end
    if not RM.Bridge.CanCarryItem(src, E.Item, 1) then return false, 'cannot_carry' end
    if not RM.Cooldown(src, 'civil_errand', 30000) then return false, 'cooldown' end
    if not V.TreasuryTake(desk.city, pick.pay, 'errand_reserve', src) then return false, 'treasury_empty' end
    local token = RM.UUID():sub(1, 16)
    local okG = V.GiveItem(src, E.Item, 1, { rm_errand = token, label = 'Versiegelter Umschlag',
        description = ('An: %s. Nur persoenlich zustellen - nicht uebertragbar.'):format(pick.dest.label) }, 'civil_errand')
    if not okG then
        V.TreasuryPut(desk.city, pick.pay, 'errand_release', src)
        return false, 'cannot_carry'
    end
    V.CapTake(cid, 'errand_count', HOUR, E.MaxPerHour, 1)
    local t = { kind = 'errand', ref = pick.dest.id, cid = cid, city = desk.city, pay = pick.pay, reserved = pick.pay, token = token, dest = pick.dest,
        expires = os.time() + pick.limit }
    V.Tasks[src] = t
    TriggerClientEvent('rm_civil_licenses:task', src, taskOut(t))
    return true, V.Overview(src, deskId)
end, { rate = 3, window = 10000 })

V.Callback('errandDeliver', function(src)
    local t = V.Tasks[src]
    if not t or t.kind ~= 'errand' then return false, 'no_task' end
    if not V.Near(src, t.dest.coords, E.Radius) then return false, 'wrong_place' end
    return RM.WithLock('civil:task:' .. src, function()
        if V.Tasks[src] ~= t then return false, 'no_task' end
        local slot = V.FindSlot(src, E.Item, { rm_errand = t.token })
        if not slot then releaseTask(src, 'lost') return false, 'envelope_missing' end
        if not RM.Bridge.RemoveItem(src, E.Item, 1, nil, slot.slot, 'civil_errand_deliver') then return false, 'remove_failed' end
        V.Tasks[src] = nil
        local late = os.time() > t.expires
        local due = late and math.floor(t.pay / 2) or t.pay
        local paid = V.SettleReserved(src, t, 'errand_day', E.DailyCap, due, 'errand')
        V.MaybeCollectible(src, E.StampChance, 'civil_errand_find')
        V.LogJob(t.cid, 'errand', t.ref, t.city, paid, late and 'late' or 'done')
        V.Audit(src, 'errand_done', { dest = t.ref, paid = paid, late = late })
        TriggerClientEvent('rm_civil_licenses:taskEnd', src, 'done')
        RM.Notify(src, late and ('Zu spaet zugestellt - halber Lohn: %s.'):format(V.Money(paid)) or ('Zugestellt: %s.'):format(V.Money(paid)), late and 'warning' or 'success')
        return true, { paid = paid, late = late }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Strassenmusik
---------------------------------------------------------------------------
local function publishBuskers()
    local list = {}
    for s, b in pairs(V.Buskers) do
        local spot = b.spot
        list[#list + 1] = { src = s, x = spot.coords.x, y = spot.coords.y, z = spot.coords.z, name = b.name }
    end
    GlobalState.rm_civil_buskers = list
end

local function instrumentOf(src)
    for _, item in ipairs(B.Instruments) do if V.Count(src, item) > 0 then return item end end
    return nil
end

V.Callback('buskStart', function(src, spotId)
    local spot = V.FindById(B.Spots, spotId)
    if not spot then return false, 'invalid_input' end
    if not V.Near(src, spot.coords, B.SpotRadius) then return false, 'too_far' end
    if V.Buskers[src] or V.Busy[src] then return false, 'busy' end
    for _, b in pairs(V.Buskers) do if b.spot.id == spot.id then return false, 'spot_taken' end end
    local instrument = instrumentOf(src)
    if not instrument then return false, 'instrument_required' end
    local cid = V.Cid(src)
    local now = os.time()
    if (buskCd[cid] or 0) > now then return false, 'cooldown', { seconds = buskCd[cid] - now } end
    if V.CapRoom(cid, 'busk', HOUR, B.HourlyCap) <= 0 then return false, 'hourly_cap' end
    V.Buskers[src] = { spot = spot, cid = cid, name = V.Name(src), earned = 0 }
    publishBuskers()
    CreateThread(function()
        local b = V.Buskers[src]
        V.Timed(src, { seconds = B.MaxMinutes * 60, label = 'Strassenmusik', anim = instrument, anchor = spot.coords, radius = B.SpotRadius,
            tick = B.TickSeconds, stopOk = true, onTick = function()
                if instrumentOf(src) == nil then return false end
                local audience = #RM.GetPlayersInRadius(spot.coords, 15.0, src)
                local tip = math.random(B.NpcTip[1], B.NpcTip[2]) + audience * B.AudienceBonus
                local take = V.CapTake(cid, 'busk', HOUR, B.HourlyCap, tip)
                if take <= 0 then
                    RM.Notify(src, 'Die Leute haben fuer diese Stunde genug gegeben.', 'info')
                    return false
                end
                if V.GiveCash(src, take, 'civil_busk') then b.earned = b.earned + take else V.CapGiveBack(cid, 'busk', take) end
                return true
            end })
        V.Buskers[src] = nil
        publishBuskers()
        buskCd[cid] = os.time() + B.CooldownMinutes * 60
        if GetPlayerName(src) then RM.Notify(src, ('Auftritt beendet: %s im Hut.'):format(V.Money(b.earned)), 'success') end
        V.Audit(src, 'busk_done', { spot = spot.id, earned = b.earned })
    end)
    return true
end, { rate = 3, window = 10000 })

V.Callback('donate', function(src, buskerArg, amountArg)
    local busker = RM.V.ServerId(buskerArg)
    local b = busker and V.Buskers[busker]
    if not b then return false, 'not_busking' end
    if busker == src then return false, 'self' end
    if not RM.ArePlayersNear(src, busker, 8.0) then return false, 'too_far' end
    local amount = RM.V.Int(amountArg, 1, B.DonationMax)
    if not amount then return false, 'invalid_amount' end
    if V.License(src) and V.License(src) == V.License(busker) then return false, 'self' end
    if not RM.Cooldown(src, 'civil_donate', 5000) then return false, 'rate_limited' end
    local okPay, via = V.Pay(src, amount, 'Spende Strassenmusik')
    if not okPay then return false, via or 'insufficient_funds' end
    if not V.GiveCash(busker, amount, 'civil_busk_donation') then
        V.Refund(V.Cid(src), amount, 'Spende zurueck', via)
        return false, 'payout_failed'
    end
    b.earned = b.earned + amount
    V.Audit(src, 'busk_donation', { busker = busker, amount = amount })
    RM.Notify(busker, ('%s wirft %s in den Hut.'):format(V.Name(src), V.Money(amount)), 'success')
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
V.On('dropped', function(src)
    if V.Tasks[src] then releaseTask(src, 'dropped') end
    if V.Buskers[src] then V.Buskers[src] = nil publishBuskers() end
end)

V.On('tick', function(now)
    for src, t in pairs(V.Tasks) do
        if now > t.expires + (t.kind == 'errand' and 1800 or 0) then
            RM.Notify(src, 'Dein Auftrag ist verfallen.', 'warning')
            releaseTask(src, 'expired')
        end
    end
    if V.Due('basic_gc', 900, now) then
        for k, t in pairs(nodeUntil) do if t < now then nodeUntil[k] = nil end end
        for k, t in pairs(buskCd) do if t < now then buskCd[k] = nil end end
    end
end)

-- Veraltete Botensendungen (Auftrag nach Neustart/Verbindungsabbruch verfallen) beim Login entfernen
V.On('loaded', function(src)
    SetTimeout(6000, function()
        if not GetPlayerName(src) or V.Tasks[src] then return end
        local slots = RM.Bridge.SearchItems(src, 'slots', E.Item)
        if type(slots) ~= 'table' then return end
        for _, s in pairs(slots) do
            if type(s) == 'table' and type(s.metadata) == 'table' and s.metadata.rm_errand then
                RM.Bridge.RemoveItem(src, E.Item, s.count or 1, nil, s.slot, 'civil_errand_stale')
            end
        end
    end)
end)

V.On('ready', function() GlobalState.rm_civil_buskers = {} end)
