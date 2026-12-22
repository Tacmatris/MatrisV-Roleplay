--[[
    rm_blacksmith :: server/services.lua
    Hufbeschlag (rm_stables), Rechnungen, Bestellungen mit Treuhand, Ankauf durch Haendler, Laeufe und Exports.

    Treuhand: Der Kunde zahlt bei der Bestellung. Das Geld liegt bis zur Auslieferung beim Modul (Zeile 'open').
    Auslieferung: Schmied gibt die Ware ab (aus seinem Inventar, Metadaten bleiben erhalten) -> Kasse des Schmiede-Jobs.
    Abholung: Kunde an der Schmiede. Frist ohne Auslieferung oder Storno durch den Kunden -> volle Erstattung.
    Jeder Zustandswechsel ist ein bedingtes UPDATE (WHERE status = ...), damit nichts doppelt ausgezahlt oder ausgegeben wird.
]]
local S = Smith
local C = Config
local L = SmithLogic

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hufbeschlag
---------------------------------------------------------------------------
local function horseNear(src, netId)
    netId = RM.V.Int(netId, 1, 0x7FFFFFFF)
    if not netId or not RM.IsStarted('rm_stables') then return nil, 'no_horse' end
    local h = RM.SafeExport('rm_stables', 'GetHorseByNet', nil, netId)
    if type(h) ~= 'table' or not h.id then return nil, 'no_horse' end
    local pos = RM.GetCoords(src)
    if not pos or RM.SafeExport('rm_stables', 'IsHorseNear', false, h.id, pos, C.Shoeing.Radius) ~= true then return nil, 'horse_too_far' end
    return h
end

function S.ShoeState(horseId)
    local r = MySQL.single.await('SELECT quality, days, shod_at FROM rm_smith_shoes WHERE horse_id = ?', { horseId })
    if not r then return nil end
    local tier = L.TierOf(r.quality, C.Quality.Tiers)
    return { quality = r.quality, qualityLabel = tier and tier.label or r.quality, shodAt = L.Int(r.shod_at), days = L.Int(r.days),
        wear = L.ShoeWear(r.shod_at, r.days, now()) }
end

S.Callback('shoeInfo', function(src, netId)
    if not S.StationAt(src, 30.0) then return false, 'not_at_forge' end
    if not S.Has(src, C.Caps.Horseshoe, {}) then return false, 'no_capability' end
    local h, why = horseNear(src, netId)
    if not h then return false, why end
    local ownerSrc = S.SrcOf(h.owner_cid)
    return true, { horse = { id = h.id, name = h.name, breed = h.breedLabel, own = h.owner_cid == S.Cid(src) },
        owner = ownerSrc and S.Name(ownerSrc) or nil, ownerOnline = ownerSrc ~= nil, shoes = S.ShoeState(h.id),
        have = { shoes = S.Count(src, C.Shoeing.Shoes), nails = S.Count(src, C.Shoeing.Nails) },
        need = { shoes = C.Shoeing.ShoesCount, nails = C.Shoeing.NailsCount }, maxPrice = C.Shoeing.MaxPrice }
end, { rate = 6, window = 10000 })

S.Callback('shoe', function(src, netId, price)
    local st = S.StationAt(src, 30.0)
    if not st then return false, 'not_at_forge' end
    price = RM.V.Int(price, 0, C.Shoeing.MaxPrice)
    if not price then return false, 'invalid_price' end
    local okC, whyC, job = S.Has(src, C.Caps.Horseshoe, { coords = st.coords })
    if not okC then return false, whyC or 'no_capability' end
    local h, why = horseNear(src, netId)
    if not h then return false, why end
    if S.Count(src, C.Shoeing.Shoes) < C.Shoeing.ShoesCount or S.Count(src, C.Shoeing.Nails) < C.Shoeing.NailsCount then return false, 'missing_materials' end
    local own = h.owner_cid == S.Cid(src)
    local ownerSrc = S.SrcOf(h.owner_cid)
    if own then price = 0 end
    if not own and price < C.Shoeing.MinPrice then return false, 'invalid_price' end
    if not own then
        if not ownerSrc then return false, 'owner_offline' end
        if not RM.ArePlayersNear(src, ownerSrc, 12.0) then return false, 'owner_too_far' end
        local text = price > 0 and ('%s will %s neu beschlagen - fuer %s.'):format(S.Name(src), h.name, S.Money(price))
            or ('%s will %s neu beschlagen (ohne Berechnung).'):format(S.Name(src), h.name)
        if not S.Ask(ownerSrc, 'Hufbeschlag', text, 'Einverstanden', 'Ablehnen') then return false, 'declined' end
    end
    local okU, whyU = S.Use(src, C.Caps.Horseshoe, { coords = st.coords })
    if not okU then return false, whyU end
    local okT, whyT = S.Timed(src, C.Shoeing.Seconds, ('%s beschlagen'):format(h.name), 'shoe', function()
        local p = RM.GetCoords(src)
        if not p or RM.SafeExport('rm_stables', 'IsHorseNear', false, h.id, p, C.Shoeing.Radius + 1.0) ~= true then return false, 'horse_moved' end
        return true
    end)
    if not okT then return false, whyT end
    return RM.WithLock('smith_shoe:' .. h.id, function()
        if S.Count(src, C.Shoeing.Shoes) < C.Shoeing.ShoesCount or S.Count(src, C.Shoeing.Nails) < C.Shoeing.NailsCount then return false, 'missing_materials' end
        local paidVia
        if price > 0 then
            if not ownerSrc or not GetPlayerName(ownerSrc) then return false, 'owner_offline' end
            local okP, via = S.Pay(ownerSrc, price, 'smith_shoeing')
            if not okP then return false, 'owner_' .. (via or 'insufficient_funds') end
            paidVia = via
        end
        local okR1 = RM.Bridge.RemoveItem(src, C.Shoeing.Shoes, C.Shoeing.ShoesCount, nil, nil, 'smith_shoeing')
        local okR2 = okR1 and RM.Bridge.RemoveItem(src, C.Shoeing.Nails, C.Shoeing.NailsCount, nil, nil, 'smith_shoeing')
        if not okR1 or not okR2 then
            if okR1 then RM.Bridge.AddItem(src, C.Shoeing.Shoes, C.Shoeing.ShoesCount, nil, nil, 'smith_shoeing_rollback') end
            if price > 0 then S.Payout(h.owner_cid, price, 'smith_shoeing_refund', paidVia == 'cash' and 'cash' or nil) end
            return false, 'missing_materials'
        end
        local tier = S.RollQuality(src, 'medium')
        local days = C.Shoeing.Days[tier.key] or C.Shoeing.Days[C.Shoeing.DefaultQuality] or 14
        MySQL.insert.await([[INSERT INTO rm_smith_shoes (horse_id, quality, days, shod_at, smith_cid, lame_sent) VALUES (?, ?, ?, ?, ?, 0)
            ON DUPLICATE KEY UPDATE quality = VALUES(quality), days = VALUES(days), shod_at = VALUES(shod_at), smith_cid = VALUES(smith_cid), lame_sent = 0]],
            { h.id, tier.key, days, now(), S.Cid(src) })
        if price > 0 then RM.Jobs.AddJobFunds(job or C.Job, price, ('shoeing:%d'):format(h.id)) end
        S.AddXp(S.Cid(src), C.Shoeing.Xp, 0)
        S.Audit(src, 'shoeing', { horse = h.id, owner = h.owner_cid, price = price, quality = tier.key })
        if ownerSrc and not own then RM.Notify(ownerSrc, ('%s ist frisch beschlagen (%s, ca. %d Tage).'):format(h.name, tier.label, days), 'success', 8000) end
        return true, { result = { label = ('%s beschlagen'):format(h.name), quality = tier.label, days = days } }
    end)
end, { rate = 3, window = 15000 })

---------------------------------------------------------------------------
-- Rechnung (Dienstleistung) an eine Person in der Naehe -> Job-Kasse
---------------------------------------------------------------------------
S.Callback('nearby', function(src)
    if not S.StationAt(src, 30.0) then return false, 'not_at_forge' end
    local out = {}
    for _, id in ipairs(RM.GetPlayersInRadius(RM.GetCoords(src), C.Bills.Radius, src)) do
        if RM.IsPlayerLoaded(id) then out[#out + 1] = { id = id, name = S.Name(id) } end
    end
    return true, out
end, { rate = 4, window = 10000 })

S.Callback('bill', function(src, target, amount, reason)
    local st = S.StationAt(src, 30.0)
    if not st then return false, 'not_at_forge' end
    target = RM.V.ServerId(target)
    amount = RM.V.Int(amount, 1, C.Bills.Max)
    reason = RM.V.Text(reason, 80) or 'Schmiedearbeit'
    if not target or target == src or not amount then return false, 'invalid_input' end
    if not RM.ArePlayersNear(src, target, C.Bills.Radius + 0.5) then return false, 'target_too_far' end
    local cap = S.Has(src, C.Caps.Repair, { coords = st.coords }) and C.Caps.Repair or (S.Has(src, C.Caps.Horseshoe, { coords = st.coords }) and C.Caps.Horseshoe)
    if not cap then return false, 'no_capability' end
    if not RM.Cooldown(src, 'smith_bill', C.Bills.CooldownSeconds * 1000) then return false, 'cooldown' end
    if not S.Ask(target, 'Rechnung', ('%s stellt Euch %s in Rechnung: %s'):format(S.Name(src), S.Money(amount), reason), 'Bezahlen', 'Ablehnen') then
        return false, 'declined'
    end
    if not RM.ArePlayersNear(src, target, C.Bills.Radius + 1.5) then return false, 'target_too_far' end
    local okU, whyU, sum = S.Use(src, cap, { coords = st.coords })
    if not okU then return false, whyU end
    local okP, via = S.Pay(target, amount, 'smith_bill')
    if not okP then return false, 'target_' .. (via or 'insufficient_funds') end
    local job = (type(sum) == 'table' and sum.job) or C.Job
    RM.Jobs.AddJobFunds(job, amount, ('bill:%s'):format(reason):sub(1, 64))
    S.Audit(src, 'bill', { target = target, amount = amount, reason = reason })
    RM.Notify(target, ('Bezahlt: %s an %s'):format(S.Money(amount), st.label), 'success')
    return true, { result = { label = 'Rechnung bezahlt', amount = amount } }
end, { rate = 3, window = 15000 })

---------------------------------------------------------------------------
-- Bestellungen
---------------------------------------------------------------------------
local OPEN_LABEL = { open = 'in Arbeit', ready = 'abholbereit', collected = 'abgeholt', refunded = 'erstattet' }

local function orderOut(r, forSmith)
    local rc = C.Recipes[r.recipe]
    return { id = r.id, recipe = r.recipe, label = rc and rc.label or r.recipe, qty = L.Int(r.qty), price = L.Int(r.price), status = r.status,
        statusLabel = OPEN_LABEL[r.status], deadline = L.Int(r.deadline), created = L.Int(r.created_at), note = r.note,
        buyer = forSmith and r.buyer_name or nil, total = rc and rc.count * L.Int(r.qty) or 0, output = rc and S.ItemLabel(rc.output) or '' }
end

function S.OrdersView(src, st, isSmith)
    if not C.Orders.Enabled then return nil end
    local cid = S.Cid(src)
    local mine = {}
    for _, r in ipairs(MySQL.query.await([[SELECT * FROM rm_smith_orders WHERE buyer_cid = ? AND status IN ('open','ready') ORDER BY id DESC LIMIT 20]], { cid }) or {}) do
        local o = orderOut(r, false)
        o.here = r.station == st.id
        o.stationLabel = (S.Station(r.station) or {}).label or r.station
        mine[#mine + 1] = o
    end
    local queue
    if isSmith then
        queue = {}
        for _, r in ipairs(MySQL.query.await([[SELECT * FROM rm_smith_orders WHERE station = ? AND status = 'open' ORDER BY deadline ASC LIMIT 40]], { st.id }) or {}) do
            local o = orderOut(r, true)
            local rc = C.Recipes[r.recipe]
            o.have = rc and S.Count(src, rc.output) or 0
            o.canMake = rc and S.Has(src, rc.cap, { coords = st.coords }) or false
            queue[#queue + 1] = o
        end
    end
    return { mine = mine, queue = queue, maxQty = C.Orders.MaxQty, deadlineDays = C.Orders.DeadlineDays }
end

S.Callback('order', function(src, key, qty, note)
    if not C.Orders.Enabled then return false, 'disabled' end
    local st = S.StationAt(src)
    if not st then return false, 'not_at_forge' end
    key = RM.V.Key(key, 32)
    local r = key and C.Recipes[key]
    qty = RM.V.Int(qty, 1, C.Orders.MaxQty)
    if not r or not qty then return false, 'invalid_input' end
    note = RM.V.Text(note, 120) or ''
    local unit = S.PriceOf(key)
    if unit <= 0 then return false, 'not_offered' end
    local cid = S.Cid(src)
    return RM.WithLock('smith_order:' .. cid, function()
        local open = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_smith_orders WHERE buyer_cid = ? AND status = 'open'", { cid }))
        if open >= C.Orders.MaxOpenPerCustomer then return false, 'order_limit' end
        local total = unit * qty
        local okP, via = S.Pay(src, total, 'smith_order')
        if not okP then return false, via or 'insufficient_funds' end
        local t = now()
        local id = MySQL.insert.await([[INSERT INTO rm_smith_orders (station, recipe, qty, price, buyer_cid, buyer_name, note, status, created_at, deadline)
            VALUES (?, ?, ?, ?, ?, ?, ?, 'open', ?, ?)]], { st.id, key, qty, total, cid, S.Name(src), note, t, t + C.Orders.DeadlineDays * 86400 })
        if not id then
            S.Payout(cid, total, 'smith_order_refund', via == 'cash' and 'cash' or nil)
            return false, 'db_error'
        end
        S.Audit(src, 'order', { id = id, recipe = key, qty = qty, total = total })
        for _, p in ipairs(GetPlayers()) do
            local ps = tonumber(p)
            if ps ~= src and RM.SafeExport('rm_job_creator', 'IsMember', false, ps, C.Job) then
                RM.Notify(ps, ('Neue Bestellung bei %s: %dx %s'):format(st.label, qty, r.label), 'info', 7000)
            end
        end
        return true, { view = S.View(src), result = { label = ('Bestellt: %dx %s'):format(qty, r.label), amount = total } }
    end)
end, { rate = 3, window = 10000 })

S.Callback('cancelOrder', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = S.Cid(src)
    return RM.WithLock('smith_orderid:' .. id, function()
        local r = MySQL.single.await('SELECT * FROM rm_smith_orders WHERE id = ?', { id })
        if not r or r.buyer_cid ~= cid then return false, 'unknown_order' end
        if r.status ~= 'open' then return false, 'order_not_open' end
        local n = MySQL.update.await("UPDATE rm_smith_orders SET status = 'refunded' WHERE id = ? AND status = 'open'", { id })
        if n ~= 1 then return false, 'order_not_open' end
        S.Payout(cid, L.Int(r.price), ('Storno Bestellung %d'):format(id))
        S.Audit(src, 'order_cancel', { id = id, refund = r.price })
        return true, { view = S.View(src) }
    end)
end, { rate = 3, window = 10000 })

--- Schmied liefert eine Bestellung aus (Ware aus seinem Inventar, Metadaten bleiben erhalten)
S.Callback('fulfil', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local st = S.StationAt(src)
    if not st then return false, 'not_at_forge' end
    local r = MySQL.single.await('SELECT * FROM rm_smith_orders WHERE id = ?', { id })
    if not r or r.station ~= st.id then return false, 'unknown_order' end
    if r.status ~= 'open' then return false, 'order_not_open' end
    local rc = C.Recipes[r.recipe]
    if not rc then return false, 'unknown_recipe' end
    local okC, whyC, job = S.Has(src, rc.cap, { coords = st.coords })
    if not okC then return false, whyC or 'no_capability' end
    local need = rc.count * L.Int(r.qty)
    return RM.WithLock('smith_orderid:' .. id, function()
        if S.Count(src, rc.output) < need then return false, 'missing_goods' end
        -- passende Stapel einsammeln (beste Qualitaet zuerst)
        local slots = {}
        for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
            if type(it) == 'table' and it.name == rc.output then slots[#slots + 1] = it end
        end
        local rank = {}
        for i, t in ipairs(C.Quality.Tiers) do rank[t.key] = i end
        table.sort(slots, function(a, b)
            local qa, qb = rank[(a.metadata or {}).quality] or 0, rank[(b.metadata or {}).quality] or 0
            if qa ~= qb then return qa > qb end
            return a.slot < b.slot
        end)
        local taken, left = {}, need
        for _, it in ipairs(slots) do
            if left <= 0 then break end
            local n = math.min(left, L.Int(it.count))
            if n > 0 then
                if not RM.Bridge.RemoveItem(src, rc.output, n, nil, it.slot, 'smith_order_fulfil') then
                    for _, t in ipairs(taken) do RM.Bridge.AddItem(src, rc.output, t.count, t.metadata, nil, 'smith_order_rollback') end
                    return false, 'missing_goods'
                end
                taken[#taken + 1] = { count = n, metadata = it.metadata }
                left = left - n
            end
        end
        if left > 0 then
            for _, t in ipairs(taken) do RM.Bridge.AddItem(src, rc.output, t.count, t.metadata, nil, 'smith_order_rollback') end
            return false, 'missing_goods'
        end
        local n = MySQL.update.await([[UPDATE rm_smith_orders SET status = 'ready', items = ?, smith_cid = ?, ready_at = ? WHERE id = ? AND status = 'open']],
            { RM.JsonEncode({ item = rc.output, stacks = taken }), S.Cid(src), now(), id })
        if n ~= 1 then
            for _, t in ipairs(taken) do RM.Bridge.AddItem(src, rc.output, t.count, t.metadata, nil, 'smith_order_rollback') end
            return false, 'order_not_open'
        end
        RM.Jobs.AddJobFunds(job or C.Job, L.Int(r.price), ('order:%d'):format(id))
        S.Audit(src, 'order_fulfil', { id = id, recipe = r.recipe, qty = r.qty, price = r.price })
        local b = S.SrcOf(r.buyer_cid)
        if b then RM.Notify(b, ('Eure Bestellung bei %s ist abholbereit: %dx %s'):format(st.label, L.Int(r.qty), rc.label), 'success', 9000) end
        return true, { view = S.View(src), result = { label = ('Bestellung %d ausgeliefert'):format(id), amount = L.Int(r.price) } }
    end)
end, { rate = 3, window = 10000 })

S.Callback('collect', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local st = S.StationAt(src)
    if not st then return false, 'not_at_forge' end
    local cid = S.Cid(src)
    return RM.WithLock('smith_orderid:' .. id, function()
        local r = MySQL.single.await('SELECT * FROM rm_smith_orders WHERE id = ?', { id })
        if not r or r.buyer_cid ~= cid then return false, 'unknown_order' end
        if r.station ~= st.id then return false, 'wrong_forge' end
        if r.status ~= 'ready' then return false, 'order_not_ready' end
        local data = RM.JsonDecode(r.items or '{}', {})
        if type(data) ~= 'table' or type(data.stacks) ~= 'table' or type(data.item) ~= 'string' then return false, 'order_broken' end
        local total = 0
        for _, t in ipairs(data.stacks) do total = total + L.Int(t.count) end
        if not RM.Bridge.CanCarryItem(src, data.item, total) then return false, 'cannot_carry' end
        local n = MySQL.update.await("UPDATE rm_smith_orders SET status = 'collected' WHERE id = ? AND status = 'ready'", { id })
        if n ~= 1 then return false, 'order_not_ready' end
        local given = {}
        for _, t in ipairs(data.stacks) do
            local okA = RM.Bridge.AddItem(src, data.item, L.Int(t.count), type(t.metadata) == 'table' and t.metadata or nil, nil, 'smith_order_collect')
            if not okA then
                for _, g in ipairs(given) do RM.Bridge.RemoveItem(src, data.item, g.count, g.metadata, nil, 'smith_order_collect_rollback') end
                MySQL.update.await("UPDATE rm_smith_orders SET status = 'ready' WHERE id = ? AND status = 'collected'", { id })
                return false, 'cannot_carry'
            end
            given[#given + 1] = { count = L.Int(t.count), metadata = t.metadata }
        end
        S.Audit(src, 'order_collect', { id = id, item = data.item, count = total })
        return true, { view = S.View(src), result = { label = ('Abgeholt: %dx %s'):format(total, S.ItemLabel(data.item)) } }
    end)
end, { rate = 4, window = 10000 })

S.Callback('setPrice', function(src, key, price)
    key = RM.V.Key(key, 32)
    if not key or not C.Recipes[key] then return false, 'unknown_recipe' end
    price = RM.V.Int(price, 0, C.Orders.MaxPrice)
    if not price or (price > 0 and price < C.Orders.MinPrice) then return false, 'invalid_price' end
    local st = S.StationAt(src)
    if not st then return false, 'not_at_forge' end
    local okU, whyU = S.Use(src, C.Caps.Prices, { coords = st.coords })
    if not okU then return false, whyU end
    MySQL.insert.await('INSERT INTO rm_smith_prices (recipe, price, updated_by, updated_at) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE price = VALUES(price), updated_by = VALUES(updated_by), updated_at = VALUES(updated_at)',
        { key, price, S.Cid(src), now() })
    S.Prices[key] = price
    S.Audit(src, 'set_price', { recipe = key, price = price })
    return true, { view = S.View(src) }
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Ankauf (Haendler), Tagesdeckel je Charakter
---------------------------------------------------------------------------
local function soldToday(cid)
    return L.Int(MySQL.scalar.await('SELECT sold FROM rm_smith_daily WHERE cid = ? AND day = ?', { cid, L.DayKey(now()) }))
end

function S.BuybackView(src)
    local cid = S.Cid(src)
    local list = {}
    local inv = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}
    for item, base in pairs(C.Buyback.Items) do
        local have, value = 0, 0
        for _, it in pairs(inv) do
            if type(it) == 'table' and it.name == item then
                have = have + L.Int(it.count)
                value = value + L.BuyPrice(base, (it.metadata or {}).quality, C.Buyback.QualityFactor) * L.Int(it.count)
            end
        end
        list[#list + 1] = { item = item, label = S.ItemLabel(item), base = base, have = have, value = value }
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return { list = list, left = math.max(0, C.Buyback.DailyCap - soldToday(cid)), cap = C.Buyback.DailyCap }
end

S.Callback('sell', function(src, item)
    if not C.Buyback.Enabled then return false, 'disabled' end
    local st = S.StationAt(src)
    if not st then return false, 'not_at_forge' end
    local base = type(item) == 'string' and C.Buyback.Items[item]
    if not base then return false, 'not_bought' end
    local okC, whyC = S.Has(src, C.Buyback.Cap, { coords = st.coords })
    if not okC then return false, whyC or 'no_capability' end
    local cid = S.Cid(src)
    return RM.WithLock('smith_sell:' .. cid, function()
        local left = math.max(0, C.Buyback.DailyCap - soldToday(cid))
        if left <= 0 then return false, 'daily_cap' end
        local stacks = {}
        for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
            if type(it) == 'table' and it.name == item then stacks[#stacks + 1] = it end
        end
        table.sort(stacks, function(a, b) return a.slot < b.slot end)
        local total, count, removed = 0, 0, {}
        for _, it in ipairs(stacks) do
            local unit = L.BuyPrice(base, (it.metadata or {}).quality, C.Buyback.QualityFactor)
            local n = L.CapCount(unit, it.count, total, left)
            if n > 0 then
                if not RM.Bridge.RemoveItem(src, item, n, nil, it.slot, 'smith_buyback') then break end
                removed[#removed + 1] = { count = n, metadata = it.metadata }
                total, count = total + unit * n, count + n
            end
        end
        if count == 0 then return false, #stacks == 0 and 'missing_goods' or 'daily_cap' end
        if not RM.Bridge.AddMoney(src, total, 'cash', 'smith_buyback') then
            for _, r in ipairs(removed) do RM.Bridge.AddItem(src, item, r.count, r.metadata, nil, 'smith_buyback_rollback') end
            return false, 'payout_failed'
        end
        MySQL.insert.await('INSERT INTO rm_smith_daily (cid, day, sold) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE sold = sold + VALUES(sold)',
            { cid, L.DayKey(now()), total })
        S.Audit(src, 'buyback', { item = item, count = count, total = total })
        return true, { view = S.View(src), result = { label = ('%dx %s verkauft'):format(count, S.ItemLabel(item)), amount = total } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Laeufe: abgelaufene Hufeisen (lahm), Fristen der Bestellungen
---------------------------------------------------------------------------
local function shoeTick(t)
    if not RM.IsStarted('rm_stables') then return end
    for _, r in ipairs(MySQL.query.await('SELECT horse_id FROM rm_smith_shoes WHERE lame_sent = 0 AND shod_at + days * 86400 <= ? LIMIT 200', { t }) or {}) do
        local n = MySQL.update.await('UPDATE rm_smith_shoes SET lame_sent = 1 WHERE horse_id = ? AND lame_sent = 0', { r.horse_id })
        if n == 1 then RM.SafeExport('rm_stables', 'AddAilment', false, r.horse_id, 'lame') end
    end
end

local function orderTick(t)
    for _, r in ipairs(MySQL.query.await("SELECT id, buyer_cid, price FROM rm_smith_orders WHERE status = 'open' AND deadline < ? LIMIT 100", { t }) or {}) do
        local n = MySQL.update.await("UPDATE rm_smith_orders SET status = 'refunded' WHERE id = ? AND status = 'open'", { r.id })
        if n == 1 then
            S.Payout(r.buyer_cid, L.Int(r.price), ('Erstattung Bestellung %d (Frist)'):format(r.id))
            local s = S.SrcOf(r.buyer_cid)
            if s then RM.Notify(s, ('Die Schmiede hat Eure Bestellung %d nicht rechtzeitig geliefert - erstattet.'):format(r.id), 'warning', 9000) end
        end
    end
end

CreateThread(function()
    while not S.Ready do Wait(1000) end
    while true do
        local t = now()
        local ok, err = pcall(shoeTick, t)
        if not ok then RM.Log('ERROR', 'rm_blacksmith Hufeisen: %s', tostring(err)) end
        ok, err = pcall(orderTick, t)
        if not ok then RM.Log('ERROR', 'rm_blacksmith Bestellungen: %s', tostring(err)) end
        Wait(600000)
    end
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- Zustand der Hufeisen eines Pferds -> { wear (0..100), quality, qualityLabel, shodAt, days } | nil
exports('GetShoeState', function(horseId)
    horseId = math.tointeger(tonumber(horseId))
    if not S.Ready or not horseId then return nil end
    return S.ShoeState(horseId)
end)

--- Schmiedestufe eines Charakters -> level, xp
exports('GetSmithLevel', function(cid)
    if not S.Ready or type(cid) ~= 'string' then return 1, 0 end
    local xp = S.GetXp(cid)
    return L.Level(xp, C.Quality.Levels), xp
end)

--- Restliche Hitze einer Esse in Sekunden
exports('GetForgeHeat', function(stationId) return S.HeatLeft(stationId) end)
exports('IsReady', function() return S.Ready end)
