--[[
    rm_economy_jobs :: server/orders.lua
    Betriebsbuero, Auftraege (eco.post_order, Treuhand aus der Job-Kasse), Liefervertraege (rm_job_creator),
    Frachtlager und Betriebslager.

    Laundering-/Dupe-Schutz:
      * Stueckpreis nur im Band um den Basispreis (kein Geldabfluss ueber Fantasiepreise).
      * Mitglieder des ausschreibenden Betriebs und dieselbe Lizenz wie der Aussteller koennen nicht liefern.
      * Ware wird vor der Zahlung entnommen und eingelagert; Zahlung nur ueber eine bedingte DB-Aktualisierung
        (delivered + n <= quantity, escrow_left >= Betrag) - Doppelauszahlungen sind ausgeschlossen.
]]

local V = Eco
local C = Config
local L = EcoLogic
local M, O = C.Market, C.Orders

local function rowOut(r)
    local c = M.Commodities[r.item]
    return {
        id = L.Int(r.id), job = r.job_key, jobLabel = V.JobLabel(r.job_key), item = r.item, label = V.ItemLabel(r.item),
        quantity = L.Int(r.quantity), delivered = L.Int(r.delivered), left = L.Int(r.quantity) - L.Int(r.delivered),
        unit = L.Int(r.unit_price), escrow = L.Int(r.escrow_left), status = r.status, expires = L.Int(r.expires_at), created = L.Int(r.created_at),
        base = c and c.base or nil,
    }
end

--- Offene Auftraege aller Betriebe (fuer die Boerse); eigene Betriebe markiert
function V.OrdersPublic(src)
    local rows = MySQL.query.await("SELECT * FROM rm_eco_orders WHERE status = 'open' AND expires_at > ? ORDER BY expires_at ASC LIMIT 60", { os.time() }) or {}
    local mine = {}
    for _, j in ipairs(V.MyJobs(src)) do mine[j] = true end
    local out = {}
    for _, r in ipairs(rows) do
        local o = rowOut(r)
        o.own = mine[o.job] == true
        o.have = V.Count(src, o.item)
        out[#out + 1] = o
    end
    return out
end

--- Offene Liefervertraege der eigenen Jobs (als Lieferant)
function V.MyContracts(src)
    local out = {}
    for _, job in ipairs(V.MyJobs(src)) do
        local list = RM.SafeExport('rm_job_creator', 'GetOpenContracts', {}, job) or {}
        for _, ct in ipairs(list) do
            out[#out + 1] = {
                id = ct.id, job = job, jobLabel = V.JobLabel(job), client = ct.client, clientLabel = ct.client and V.JobLabel(ct.client) or 'Frei',
                title = ct.title, item = ct.item, label = V.ItemLabel(ct.item), quantity = ct.quantity, delivered = ct.delivered,
                reward = ct.reward, due = ct.due, have = V.Count(src, ct.item), onDuty = V.OnDuty(src, job),
            }
        end
    end
    return out
end

--- Jobs, deren Frachtlager der Spieler oeffnen darf
function V.MyFreight(src)
    local out = {}
    for _, job in ipairs(V.MyJobs(src)) do
        if V.Has(src, 'job.storage', { job = job }) then out[#out + 1] = { job = job, label = V.JobLabel(job) } end
    end
    return out
end

---------------------------------------------------------------------------
-- Betriebsbuero
---------------------------------------------------------------------------
local function requireOffice(src)
    local job, b = V.OfficeAt(src)
    if not job then return nil, nil, 'not_at_office' end
    if not V.IsMember(src, job) then return nil, nil, 'not_member' end
    return job, b
end

function V.OfficeView(src, job)
    local b = C.Businesses[job]
    local rows = MySQL.query.await([[SELECT * FROM rm_eco_orders WHERE job_key = ? AND (status = 'open' OR closed_at > ?)
        ORDER BY (status = 'open') DESC, id DESC LIMIT 30]], { job, os.time() - 3 * V.DAY }) or {}
    local orders = {}
    for _, r in ipairs(rows) do orders[#orders + 1] = rowOut(r) end
    local goods = {}
    for item, c in pairs(M.Commodities) do
        local lo, hi = math.max(1, math.floor(c.base * O.MinFactor)), math.floor(c.base * O.MaxFactor + 0.5)
        goods[#goods + 1] = { item = item, label = V.ItemLabel(item), base = c.base, min = lo, max = math.max(lo, hi) }
    end
    table.sort(goods, function(a, x) return a.label < x.label end)
    local canFunds = V.Has(src, 'job.funds_view', { job = job })
    local contracts = {}
    for _, ct in ipairs(RM.SafeExport('rm_job_creator', 'GetOpenContracts', {}, job) or {}) do
        contracts[#contracts + 1] = { id = ct.id, title = ct.title, item = ct.item, label = V.ItemLabel(ct.item), quantity = ct.quantity,
            delivered = ct.delivered, reward = ct.reward, due = ct.due, clientLabel = ct.client and V.JobLabel(ct.client) or 'Frei' }
    end
    local stations = {}
    for _, s in ipairs(C.Processing.Stations) do if s.job == job then stations[#stations + 1] = s.label end end
    return {
        business = { job = job, label = b.label, city = b.city, cityLabel = V.CityLabel(b.city) },
        funds = canFunds and V.JobFunds(job) or nil,
        onDuty = V.OnDuty(src, job),
        canPost = V.Has(src, 'eco.post_order', { job = job }),
        canStash = V.Has(src, 'job.storage', { job = job }),
        orders = orders, goods = goods, contracts = contracts, stations = stations,
        limits = { maxQty = O.MaxQuantity, maxOpen = O.MaxOpenPerBusiness, minDays = O.MinDays, maxDays = O.MaxDays },
        room = V.CapRoom('job:' .. job, 'sell_day', V.DAY, M.BusinessDailyCap), cap = M.BusinessDailyCap,
    }
end

V.Callback('officeOpen', function(src)
    local job, _, why = requireOffice(src)
    if not job then return false, why end
    return true, V.OfficeView(src, job)
end, { rate = 6, window = 10000 })

V.Callback('stashOpen', function(src)
    local job, b = V.OfficeAt(src)
    if not job then
        -- Lagerpunkt liegt neben dem Buero
        local pc = RM.GetCoords(src)
        for j, bb in pairs(C.Businesses) do
            if pc and #(pc - bb.stash) <= 3.0 then job, b = j, bb break end
        end
    end
    if not job then return false, 'too_far' end
    local ok, why = RM.Bridge.OpenStash(src, V.StashId(job))
    if not ok then return false, why end
    return true
end, { rate = 4, window = 5000 })

V.Callback('freightOpen', function(src, jobArg)
    local ex, why = V.RequireExchange(src)
    if not ex then return false, why end
    local job = RM.V.Key(jobArg, 48)
    if not job or not V.IsMember(src, job) then return false, 'not_member' end
    if not V.EnsureFreight(job) then return false, 'inventory_not_running' end
    local ok, whyO = RM.Bridge.OpenStash(src, V.FreightId(job))
    if not ok then return false, whyO end
    return true
end, { rate = 4, window = 5000 })

---------------------------------------------------------------------------
-- Auftraege ausschreiben / zurueckziehen
---------------------------------------------------------------------------
V.Callback('orderPost', function(src, item, qtyArg, unitArg, daysArg)
    local job, b, why = requireOffice(src)
    if not job then return false, why end
    local c = type(item) == 'string' and M.Commodities[item]
    if not c then return false, 'not_tradeable' end
    local qty = L.Count(qtyArg, 1, O.MaxQuantity)
    local days = L.Count(daysArg, O.MinDays, O.MaxDays)
    if not qty or not days then return false, 'invalid_amount' end
    local okP, whyP = L.OrderPriceOk(O, c, unitArg)
    if not okP then return false, whyP end
    local unit = math.tointeger(unitArg)
    local escrow = qty * unit
    if not V.Has(src, 'eco.post_order', { job = job }) then return false, 'no_capability' end
    if not RM.Cooldown(src, 'eco_order_post', 5000) then return false, 'rate_limited' end
    return RM.WithLock('eco_orders_' .. job, function()
        local open = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM rm_eco_orders WHERE job_key = ? AND status = 'open'", { job })) or 0
        if open >= O.MaxOpenPerBusiness then return false, 'too_many_orders' end
        if V.JobFunds(job) < escrow then return false, 'insufficient_job_funds' end
        local okU, whyU = V.Use(src, 'eco.post_order', { job = job, amount = escrow })
        if not okU then return false, whyU end
        local okJ = V.JobTake(job, escrow, 'order_escrow:' .. item)
        if not okJ then return false, 'insufficient_job_funds' end
        local now = os.time()
        local id = MySQL.insert.await([[INSERT INTO rm_eco_orders (job_key, item, quantity, unit_price, escrow_left, status, created_by, created_license, created_at, expires_at)
            VALUES (?, ?, ?, ?, ?, 'open', ?, ?, ?, ?)]], { job, item, qty, unit, escrow, V.Cid(src), V.License(src), now, now + days * V.DAY })
        if not id then
            V.JobPut(job, escrow, 'order_escrow_refund')
            return false, 'db_error'
        end
        V.Audit(src, 'order_post', { id = id, job = job, item = item, qty = qty, unit = unit, escrow = escrow }, 1)
        return true, V.OfficeView(src, job)
    end)
end, { rate = 4, window = 10000 })

--- Restbetrag der Treuhand zurueck in die Job-Kasse (bedingt: nur einmal)
local function closeOrder(id, status)
    local row = MySQL.single.await("SELECT * FROM rm_eco_orders WHERE id = ? AND status = 'open'", { id })
    if not row then return false end
    local affected = MySQL.update.await("UPDATE rm_eco_orders SET status = ?, escrow_left = 0, closed_at = ? WHERE id = ? AND status = 'open' AND escrow_left = ?",
        { status, os.time(), id, row.escrow_left })
    if (affected or 0) ~= 1 then return false end
    local rest = L.Int(row.escrow_left)
    if rest > 0 and not V.JobPut(row.job_key, rest, ('order_%s:%d'):format(status, id)) then
        RM.Log('ERROR', 'Treuhand-Rueckbuchung fehlgeschlagen: Auftrag %d, %d Cent an %s', id, rest, row.job_key)
        V.Audit(nil, 'escrow_refund_failed', { id = id, job = row.job_key, amount = rest }, 2)
    end
    return true, rest
end

V.Callback('orderCancel', function(src, idArg)
    local job, _, why = requireOffice(src)
    if not job then return false, why end
    local id = L.Count(idArg, 1)
    if not id then return false, 'invalid_input' end
    if not V.Has(src, 'eco.post_order', { job = job }) then return false, 'no_capability' end
    return RM.WithLock('eco_order_' .. id, function()
        local row = MySQL.single.await('SELECT job_key, status FROM rm_eco_orders WHERE id = ?', { id })
        if not row or row.job_key ~= job then return false, 'unknown_order' end
        if row.status ~= 'open' then return false, 'order_closed' end
        local ok, rest = closeOrder(id, 'cancelled')
        if not ok then return false, 'order_changed' end
        V.Audit(src, 'order_cancel', { id = id, job = job, refund = rest }, 0)
        return true, V.OfficeView(src, job)
    end)
end, { rate = 4, window = 5000 })

V.On('tick', function(now)
    if not V.Due('orders_expire', 300, now) then return end
    local rows = MySQL.query.await("SELECT id FROM rm_eco_orders WHERE status = 'open' AND expires_at <= ? LIMIT 100", { now }) or {}
    for _, r in ipairs(rows) do
        RM.WithLock('eco_order_' .. r.id, function() closeOrder(r.id, 'expired') end)
    end
end)

---------------------------------------------------------------------------
-- Auftrag beliefern (an jeder Boerse): Ware -> Betriebslager, Lohn aus der Treuhand
---------------------------------------------------------------------------
local function payOut(src, cid, amount, reason)
    if amount <= 0 then return true end
    if RM.Bridge.AddMoney(src, amount, 'cash', reason) then return true end
    if RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end

V.Callback('orderDeliver', function(src, idArg, countArg)
    local ex, why = V.RequireExchange(src)
    if not ex then return false, why end
    local id = L.Count(idArg, 1)
    local count = L.Count(countArg, 1, O.DeliverMax)
    if not id or not count then return false, 'invalid_amount' end
    if not RM.Cooldown(src, 'eco_order_deliver', 1500) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('eco_order_' .. id, function()
        local row = MySQL.single.await('SELECT * FROM rm_eco_orders WHERE id = ?', { id })
        if not row or row.status ~= 'open' or L.Int(row.expires_at) <= os.time() then return false, 'order_closed' end
        local job, item, unit = row.job_key, row.item, L.Int(row.unit_price)
        if V.IsMember(src, job) then return false, 'own_business' end
        if row.created_by == cid or (row.created_license ~= '' and row.created_license == V.License(src)) then return false, 'own_business' end
        local left = L.Int(row.quantity) - L.Int(row.delivered)
        local n = math.min(count, left)
        if n <= 0 then return false, 'order_closed' end
        local pay = n * unit
        if pay > L.Int(row.escrow_left) then return false, 'order_changed' end
        if V.Count(src, item) < n then return false, 'missing_items' end
        local stash = V.StashId(job)
        if not RM.Bridge.CanCarryItem(stash, item, n) then return false, 'stash_full' end
        local okT = V.TakeItem(src, item, n, 'eco_order:' .. id)
        if not okT then return false, 'missing_items' end
        if not RM.Bridge.AddItem(stash, item, n, nil, nil, 'eco_order:' .. id) then
            V.ReturnItems(src, { { item = item, count = n } }, 'eco_order_refund')
            return false, 'stash_full'
        end
        local affected = MySQL.update.await([[UPDATE rm_eco_orders SET delivered = delivered + ?, escrow_left = escrow_left - ?
            WHERE id = ? AND status = 'open' AND delivered + ? <= quantity AND escrow_left >= ?]], { n, pay, id, n, pay })
        if (affected or 0) ~= 1 then
            RM.Bridge.RemoveItem(stash, item, n, nil, nil, 'eco_order_rollback')
            V.ReturnItems(src, { { item = item, count = n } }, 'eco_order_refund')
            return false, 'order_changed'
        end
        local city = C.Businesses[job] and C.Businesses[job].city or ex.city
        local tax = math.min(pay, V.TaxOf(city, pay))
        local net = pay - tax
        if not payOut(src, cid, net, 'eco_order:' .. id) then
            RM.Log('ERROR', 'Auftragslohn nicht ausgezahlt: Auftrag %d, %d Cent an %s', id, net, cid)
            V.Audit(src, 'order_payout_failed', { id = id, amount = net }, 2)
        end
        if tax > 0 and not V.BookTax(city, tax, 'eco_order') then V.Audit(src, 'tax_book_failed', { city = city, tax = tax }, 1) end
        if n >= left then closeOrder(id, 'done') end -- erledigt; ein etwaiger Rest der Treuhand geht zurueck
        V.LogTrade(cid, job, 'order', item, n, net, tax, ex.id, id)
        V.Audit(src, 'order_deliver', { id = id, job = job, item = item, qty = n, net = net }, 0)
        local view = V.MarketView(src, ex)
        view.result = { delivered = n, net = net, tax = tax }
        return true, view
    end)
end, { rate = 6, window = 5000 })

---------------------------------------------------------------------------
-- Liefervertrag beliefern (Lieferant im Dienst) -> Frachtlager des Auftraggebers
---------------------------------------------------------------------------
V.Callback('contractDeliver', function(src, idArg, countArg)
    local ex, why = V.RequireExchange(src)
    if not ex then return false, why end
    local id = L.Count(idArg, 1)
    local count = L.Count(countArg, 1, O.DeliverMax)
    if not id or not count then return false, 'invalid_amount' end
    if not RM.Cooldown(src, 'eco_contract', 1500) then return false, 'rate_limited' end
    local ct
    for _, c in ipairs(V.MyContracts(src)) do if c.id == id then ct = c break end end
    if not ct then return false, 'unknown_contract' end
    if not V.OnDuty(src, ct.job) then return false, 'not_on_duty' end
    local n = math.min(count, ct.quantity - ct.delivered)
    if n <= 0 then return false, 'contract_full' end
    return RM.WithLock('eco_contract_' .. id, function()
        if V.Count(src, ct.item) < n then return false, 'missing_items' end
        local freight = ct.client and V.FreightId(ct.client) or nil
        if freight then
            if not V.EnsureFreight(ct.client) then return false, 'inventory_not_running' end
            if not RM.Bridge.CanCarryItem(freight, ct.item, n) then return false, 'freight_full' end
        end
        if not V.TakeItem(src, ct.item, n, 'eco_contract:' .. id) then return false, 'missing_items' end
        local ok, a, client = RM.SafeExport('rm_job_creator', 'DeliverToContract', false, id, ct.job, n, src)
        local took = ok and tonumber(a) or 0
        if not ok or took <= 0 then
            V.ReturnItems(src, { { item = ct.item, count = n } }, 'eco_contract_refund')
            return false, (not ok and type(a) == 'string') and a or 'contract_changed'
        end
        if took < n then V.ReturnItems(src, { { item = ct.item, count = n - took } }, 'eco_contract_rest') end
        if client and freight then
            if not RM.Bridge.AddItem(freight, ct.item, took, nil, nil, 'eco_contract:' .. id) then
                RM.Log('ERROR', 'Fracht nicht eingelagert: Vertrag %d, %s x%d fuer %s', id, ct.item, took, client)
                V.Audit(src, 'freight_failed', { id = id, client = client, item = ct.item, qty = took }, 2)
            end
        end
        V.LogTrade(V.Cid(src), ct.job, 'contract', ct.item, took, 0, 0, ex.id, id)
        local view = V.MarketView(src, ex)
        view.result = { contract = id, delivered = took }
        return true, view
    end)
end, { rate = 6, window = 5000 })

exports('GetOpenOrders', function(job)
    local rows = MySQL.query.await("SELECT * FROM rm_eco_orders WHERE status = 'open'" .. (job and ' AND job_key = ?' or ''), job and { job } or {}) or {}
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = rowOut(r) end
    return out
end)
