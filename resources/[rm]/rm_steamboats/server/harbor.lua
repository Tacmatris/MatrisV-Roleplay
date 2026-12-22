--[[
    rm_steamboats :: server/harbor.lua
    Hafenhandel: Schiffe legen nach Plan an (je Hafen ein Schiff, Liegezeit, Pause). Einfuhr gegen Preis + Zoll (Zoll an die
    Stadtkasse, der Warenpreis verlaesst die Wirtschaft). Ausfuhr gegen Geld mit Obergrenzen je Schiff, je Charakter und Schiff
    und je Charakter und Tag. Hafenmeister (port.manage) setzt den Zollsatz in Grenzen und sieht das Hafenbuch.
    GlobalState.rm_harbor nur bei Ankunft, Abfahrt oder Zollaenderung.
]]

local B = Boats
local C = Config
local L = BoatLogic
local H = C.Harbor

local function now() return os.time() end

B.Ports = {}        -- [pierId] = { duty, dutyAt, shipIndex, visit = { id, ship, arrivesAt, departsAt, goods }, nextAt }
local shipById = {}
for _, s in ipairs(H.Ships) do shipById[s.id] = s end

local function itemLabel(name)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, name)
    return type(d) == 'table' and d.label or name
end

function B.PublishHarbor()
    local out = {}
    for id, p in pairs(B.Ports) do
        local v = p.visit
        local s = v and shipById[v.ship]
        out[id] = { ship = s and s.label or nil, origin = s and s.origin or nil, departsAt = v and v.departsAt or nil, nextAt = not v and p.nextAt or nil, duty = p.duty }
    end
    GlobalState.rm_harbor = out
end

local function saveGoods(v)
    MySQL.update.await('UPDATE rm_harbor_visits SET goods = ? WHERE id = ?', { json.encode(v.goods), v.id })
end

local function startVisit(pierId, p)
    if #H.Ships == 0 then return end
    p.shipIndex = L.NextIndex(p.shipIndex, #H.Ships)
    local ship = H.Ships[p.shipIndex]
    local goods = { imports = {}, exports = {} }
    for _, g in ipairs(ship.imports or {}) do
        goods.imports[#goods.imports + 1] = { item = g.item, price = L.VisitPrice(g.price, H.PriceSpread, math.random()), left = L.Int(g.stock), total = L.Int(g.stock) }
    end
    for _, g in ipairs(ship.exports or {}) do
        goods.exports[#goods.exports + 1] = { item = g.item, price = L.VisitPrice(g.price, H.PriceSpread, math.random()), left = L.Int(g.demand), total = L.Int(g.demand) }
    end
    local t = now()
    local id = MySQL.insert.await('INSERT INTO rm_harbor_visits (port, ship, arrives_at, departs_at, goods) VALUES (?, ?, ?, ?, ?)',
        { pierId, ship.id, t, t + H.DockMinutes * 60, json.encode(goods) })
    if not id then return end
    p.visit = { id = id, ship = ship.id, arrivesAt = t, departsAt = t + H.DockMinutes * 60, goods = goods }
    p.nextAt = nil
    MySQL.update.await('UPDATE rm_harbor_ports SET ship_index = ? WHERE port = ?', { p.shipIndex, pierId })
    local pier = B.Pier(pierId)
    RM.Log('INFO', 'rm_steamboats: %s legt in %s an.', ship.label, pier.label)
    TriggerClientEvent(GetCurrentResourceName() .. ':ship', -1, { pier = pierId, label = pier.label, ship = ship.label, origin = ship.origin, arrive = true })
end

function B.InitHarbor()
    if not H.Enabled then return end
    local i = 0
    for _, pier in ipairs(C.Piers) do
        if pier.port then
            i = i + 1
            local row = MySQL.single.await('SELECT duty_pct, updated_at, ship_index FROM rm_harbor_ports WHERE port = ?', { pier.id })
            if not row then
                MySQL.insert.await('INSERT INTO rm_harbor_ports (port, duty_pct, ship_index) VALUES (?, ?, ?)', { pier.id, H.Duty.Default, i - 1 })
                row = { duty_pct = H.Duty.Default, updated_at = 0, ship_index = i - 1 }
            end
            local p = { duty = L.DutyRate(row.duty_pct, H.Duty), dutyAt = L.Int(row.updated_at), shipIndex = L.Int(row.ship_index) }
            local v = MySQL.single.await('SELECT * FROM rm_harbor_visits WHERE port = ? AND departs_at > ? ORDER BY id DESC LIMIT 1', { pier.id, now() })
            local goods = v and json.decode(v.goods or '') or nil
            if v and shipById[v.ship] and type(goods) == 'table' then
                p.visit = { id = L.Int(v.id), ship = v.ship, arrivesAt = L.Int(v.arrives_at), departsAt = L.Int(v.departs_at), goods = goods }
            else
                p.nextAt = now() + (i - 1) * 300
            end
            B.Ports[pier.id] = p
        end
    end
    MySQL.update.await('DELETE FROM rm_harbor_trades WHERE created_at < ?', { now() - H.BookKeepDays * 86400 })
    B.PublishHarbor()
end

local function bought(visitId, cid, item, dir)
    return L.Int(MySQL.scalar.await('SELECT COALESCE(SUM(qty), 0) FROM rm_harbor_trades WHERE visit_id = ? AND cid = ? AND item = ? AND direction = ?', { visitId, cid, item, dir }))
end

local function exportedToday(cid)
    return L.Int(MySQL.scalar.await("SELECT COALESCE(SUM(amount), 0) FROM rm_harbor_trades WHERE cid = ? AND direction = 'export' AND created_at > ?", { cid, now() - 86400 }))
end

local function logTrade(v, pierId, src, dir, item, qty, amount, duty)
    MySQL.insert.await('INSERT INTO rm_harbor_trades (visit_id, port, cid, name, direction, item, qty, amount, duty, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { v.id, pierId, B.Cid(src), B.Name(src), dir, item, qty, amount, duty, now() })
end

local function deskPort(src)
    local pier = B.PierAt(src, 'desk')
    if not pier or not pier.port then return nil, nil, 'not_at_desk' end
    local p = B.Ports[pier.id]
    if not p then return nil, nil, 'harbor_closed' end
    return pier, p
end

local function findGood(list, item)
    for _, g in ipairs(list or {}) do if g.item == item then return g end end
    return nil
end

B.Callback('buyImport', function(src, item, qty)
    local pier, p, why = deskPort(src)
    if not pier then return false, why end
    qty = RM.V.Int(qty, 1, 1000)
    if not qty or type(item) ~= 'string' then return false, 'invalid_amount' end
    local cid = B.Cid(src)
    return RM.WithLock('harbor:' .. pier.id, function()
        local v = p.visit
        if not v or v.departsAt <= now() then return false, 'no_ship' end
        local g = findGood(v.goods.imports, item)
        if not g then return false, 'not_offered' end
        local q = L.AllowedQty(qty, g.left, H.PerCharacterPerShip - bought(v.id, cid, item, 'import'))
        if q <= 0 then return false, g.left <= 0 and 'sold_out' or 'limit_reached' end
        local base, duty, total = L.ImportCost(g.price, q, p.duty)
        if not RM.Bridge.CanCarryItem(src, item, q) then return false, 'cannot_carry' end
        if not RM.Bridge.RemoveMoney(src, total, 'cash', 'harbor_import') then return false, 'insufficient_funds' end
        if not RM.Bridge.AddItem(src, item, q, nil, nil, 'harbor_import') then
            RM.Bridge.AddMoney(src, total, 'cash', 'harbor_import_refund')
            return false, 'cannot_carry'
        end
        g.left = g.left - q
        saveGoods(v)
        if duty > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, pier.city, duty, ('harbor_duty:%s'):format(pier.id)) end
        logTrade(v, pier.id, src, 'import', item, q, base, duty)
        B.Audit(src, 'import_bought', { port = pier.id, item = item, qty = q, base = base, duty = duty })
        return true, { view = B.View(src), result = { label = ('%dx %s gekauft%s'):format(q, itemLabel(item), q < qty and ' (mehr gibt es nicht)' or ''), amount = total } }
    end)
end, { rate = 5, window = 10000 })

B.Callback('sellExport', function(src, item, qty)
    local pier, p, why = deskPort(src)
    if not pier then return false, why end
    qty = RM.V.Int(qty, 1, 1000)
    if not qty or type(item) ~= 'string' then return false, 'invalid_amount' end
    local cid = B.Cid(src)
    return RM.WithLock('harbor:' .. pier.id, function()
        local v = p.visit
        if not v or v.departsAt <= now() then return false, 'no_ship' end
        local g = findGood(v.goods.exports, item)
        if not g then return false, 'not_wanted' end
        local have = L.Int(RM.Bridge.GetItemCount(src, item))
        if have <= 0 then return false, 'missing_items' end
        local dailyLeft = H.DailyExportCap - exportedToday(cid)
        local q = L.AllowedQty(math.min(qty, have), g.left, H.PerCharacterPerShip - bought(v.id, cid, item, 'export'), g.price, dailyLeft)
        if q <= 0 then return false, g.left <= 0 and 'demand_met' or (dailyLeft < g.price and 'daily_cap' or 'limit_reached') end
        local gross, levy, payout = L.ExportPayout(g.price, q, p.duty, H.ExportDutyFactor)
        if not RM.Bridge.RemoveItem(src, item, q, nil, nil, 'harbor_export') then return false, 'missing_items' end
        if not RM.Bridge.AddMoney(src, payout, 'cash', 'harbor_export') then
            RM.Bridge.AddItem(src, item, q, nil, nil, 'harbor_export_refund')
            return false, 'payment_failed'
        end
        g.left = g.left - q
        saveGoods(v)
        if levy > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, pier.city, levy, ('harbor_levy:%s'):format(pier.id)) end
        logTrade(v, pier.id, src, 'export', item, q, gross, levy)
        B.Audit(src, 'export_sold', { port = pier.id, item = item, qty = q, gross = gross, levy = levy })
        return true, { view = B.View(src), result = { label = ('%dx %s verkauft%s'):format(q, itemLabel(item), q < qty and ' (Obergrenze erreicht)' or ''), amount = payout } }
    end)
end, { rate = 5, window = 10000 })

---------------------------------------------------------------------------
-- Hafenmeister
---------------------------------------------------------------------------
B.Callback('setDuty', function(src, pct)
    local pier, p, why = deskPort(src)
    if not pier then return false, why end
    pct = RM.V.Int(pct, 0, 100)
    if not pct then return false, 'invalid_amount' end
    if pct < H.Duty.Min or pct > H.Duty.Max then return false, 'duty_out_of_range' end
    if pct == p.duty then return false, 'no_change' end
    if p.dutyAt + H.Duty.ChangeCooldownHours * 3600 > now() then return false, 'cooldown' end
    local ok, whyU = B.Use(src, C.Caps.Port, { port = pier.id, duty = pct })
    if not ok then return false, whyU end
    local old = p.duty
    p.duty, p.dutyAt = pct, now()
    MySQL.update.await('UPDATE rm_harbor_ports SET duty_pct = ?, updated_by = ?, updated_at = ? WHERE port = ?', { pct, B.Cid(src), p.dutyAt, pier.id })
    B.PublishHarbor()
    B.Audit(src, 'duty_changed', { port = pier.id, from = old, to = pct }, 1)
    return true, { view = B.View(src), result = { label = ('Zollsatz %s: %d %%'):format(pier.label, pct) } }
end, { rate = 3, window = 10000 })

B.Callback('book', function(src)
    local pier, p, why = deskPort(src)
    if not pier then return false, why end
    if not B.Has(src, C.Caps.Port, { port = pier.id }) then return false, 'no_capability' end
    local rows = MySQL.query.await('SELECT name, direction, item, qty, amount, duty, created_at FROM rm_harbor_trades WHERE port = ? ORDER BY id DESC LIMIT 50', { pier.id }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { name = r.name, direction = r.direction, item = r.item, label = itemLabel(r.item), qty = L.Int(r.qty), amount = L.Int(r.amount),
            duty = L.Int(r.duty), at = L.Int(r.created_at) }
    end
    local tot = MySQL.single.await([[SELECT COALESCE(SUM(CASE WHEN direction = 'import' THEN amount END), 0) AS imp, COALESCE(SUM(CASE WHEN direction = 'export' THEN amount END), 0) AS exp,
        COALESCE(SUM(duty), 0) AS duty FROM rm_harbor_trades WHERE port = ? AND created_at > ?]], { pier.id, now() - 7 * 86400 }) or {}
    B.Audit(src, 'book_viewed', { port = pier.id })
    return true, { port = pier.id, label = pier.label, list = list, week = { imports = L.Int(tot.imp), exports = L.Int(tot.exp), duty = L.Int(tot.duty) }, duty = p.duty }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function B.ExtendHarbor(src, view, pier)
    if not H.Enabled then return end
    local ports = {}
    for id, p in pairs(B.Ports) do
        local v = p.visit
        local s = v and shipById[v.ship]
        ports[#ports + 1] = { id = id, label = B.PierLabel(id), duty = p.duty, ship = s and s.label or nil, origin = s and s.origin or nil,
            departsAt = v and v.departsAt or nil, nextAt = not v and p.nextAt or nil }
    end
    table.sort(ports, function(a, b) return a.label < b.label end)
    view.ports = ports
    if not (pier and pier.port and view.pier.atDesk) then return end
    local p = B.Ports[pier.id]
    if not p then return end
    local cid = B.Cid(src)
    local h = { port = pier.id, duty = p.duty, dutyMin = H.Duty.Min, dutyMax = H.Duty.Max, exportFactor = H.ExportDutyFactor, perChar = H.PerCharacterPerShip,
        dutyChangeAt = p.dutyAt + H.Duty.ChangeCooldownHours * 3600, dailyLeft = math.max(0, H.DailyExportCap - exportedToday(cid)), dailyCap = H.DailyExportCap }
    local v = p.visit
    if v and v.departsAt > now() then
        local s = shipById[v.ship]
        h.ship = { label = s.label, origin = s.origin, departsAt = v.departsAt }
        h.imports, h.exports = {}, {}
        for _, g in ipairs(v.goods.imports) do
            h.imports[#h.imports + 1] = { item = g.item, label = itemLabel(g.item), price = g.price, left = g.left, total = g.total,
                mine = H.PerCharacterPerShip - bought(v.id, cid, g.item, 'import') }
        end
        for _, g in ipairs(v.goods.exports) do
            h.exports[#h.exports + 1] = { item = g.item, label = itemLabel(g.item), price = g.price, left = g.left, total = g.total,
                mine = H.PerCharacterPerShip - bought(v.id, cid, g.item, 'export'), have = L.Int(RM.Bridge.GetItemCount(src, g.item)) }
        end
    else
        h.nextAt = p.nextAt
    end
    view.harbor = h
end

---------------------------------------------------------------------------
-- Fahrplan der Schiffe
---------------------------------------------------------------------------
CreateThread(function()
    while not B.Ready do Wait(1000) end
    if not H.Enabled then return end
    while true do
        local changed = false
        local t = now()
        for id, p in pairs(B.Ports) do
            if p.visit and p.visit.departsAt <= t then
                local s = shipById[p.visit.ship]
                TriggerClientEvent(GetCurrentResourceName() .. ':ship', -1, { pier = id, label = B.PierLabel(id), ship = s and s.label or '', arrive = false })
                p.visit = nil
                p.nextAt = t + H.GapMinutes * 60
                changed = true
            elseif not p.visit and p.nextAt and p.nextAt <= t then
                RM.WithLock('harbor:' .. id, function() startVisit(id, p) end)
                changed = true
            end
        end
        if changed then B.PublishHarbor() end
        Wait(H.TickSeconds * 1000)
    end
end)

exports('GetShipAt', function(port)
    local p = B.Ports[port]
    local v = p and p.visit
    if not v or v.departsAt <= now() then return nil end
    local s = shipById[v.ship]
    return { ship = v.ship, label = s and s.label, origin = s and s.origin, departsAt = v.departsAt }
end)
exports('GetDutyRate', function(port)
    local p = B.Ports[port]
    return p and p.duty or nil
end)
