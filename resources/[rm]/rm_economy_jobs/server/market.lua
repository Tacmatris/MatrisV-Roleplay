--[[
    rm_economy_jobs :: server/market.lua
    Warenboerse: gemeinsamer Markt mit Lagerbestand je Ware. Verkauf an die Boerse (privat oder auf Firmenkasse),
    Grosseinkauf fuer Betriebe (eco.wholesale, Job-Kasse -> Betriebslager). Preise folgen dem Bestand und erholen sich
    stuendlich (Drift). Handelsabgabe ueber rm_government.
]]

local V = Eco
local C = Config
local L = EcoLogic
local M = C.Market

V.Stock = {}          -- [item] = Bestand (Kommazahl, Drift)
local dirty = {}
local lastDrift = os.time()

local function stockOf(item) return V.Stock[item] or (M.Commodities[item] and M.Commodities[item].target) or 0 end
local function setStock(item, v)
    V.Stock[item] = math.max(0, v)
    dirty[item] = true
end

local function saveDirty()
    local now = os.time()
    for item in pairs(dirty) do
        MySQL.insert('INSERT INTO rm_eco_market (item, stock, updated_at) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE stock = VALUES(stock), updated_at = VALUES(updated_at)',
            { item, V.Stock[item] or 0, now })
    end
    dirty = {}
end

V.On('ready', function()
    local rows = MySQL.query.await('SELECT item, stock FROM rm_eco_market') or {}
    for _, r in ipairs(rows) do
        if M.Commodities[r.item] then V.Stock[r.item] = tonumber(r.stock) or 0 end
    end
    for item, c in pairs(M.Commodities) do
        if V.Stock[item] == nil then setStock(item, c.target) end
    end
    saveDirty()
    lastDrift = os.time()
end)

V.On('tick', function(now)
    local hours = (now - lastDrift) / 3600
    if hours > 0 then
        lastDrift = now
        for item, c in pairs(M.Commodities) do
            local s = stockOf(item)
            local n = L.Drift(s, c.target, M.DriftPerHour, hours)
            if math.abs(n - s) >= 0.01 then setStock(item, n) end
        end
    end
    saveDirty()
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and V.Ready then saveDirty() end
end)

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
--- Ware mit Saisonfaktor auf den Grundpreis (rm_seasons, weich: ohne rm_seasons unveraendert).
--- Verkauf, Einkauf (inkl. Spread) und Auftragsband nutzen denselben Faktor -> kein Kreislauf zwischen ihnen.
function V.Commodity(item)
    local c = type(item) == 'string' and M.Commodities[item]
    if not c then return nil end
    if not RM.IsStarted('rm_seasons') then return c end
    local f = tonumber(RM.SafeExport('rm_seasons', 'GetPriceFactor', 1.0, item)) or 1.0
    if f == 1.0 or f ~= f then return c end
    local cs = {}
    for k, v in pairs(c) do cs[k] = v end
    cs.base = math.max(1, math.floor(c.base * math.max(0.25, math.min(3.0, f)) + 0.5))
    return cs
end

--- Preise einer Ware (Verkauf je Stueck, Einkauf je Stueck inkl. Spread)
function V.Quote(item)
    local c = V.Commodity(item)
    if not c then return nil end
    local s = stockOf(item)
    local sell = L.UnitPrice(M, c, s)
    local buy = c.buy ~= false and s >= 1 and math.ceil(L.UnitPrice(M, c, s - 1) * (1 + M.Spread)) or nil
    return { item = item, label = V.ItemLabel(item), base = M.Commodities[item].base, seasonBase = c.base, sell = sell, buy = buy, stock = math.floor(s), target = c.target,
        factor = math.floor(L.PriceFactor(M, c, s) * 100 + 0.5) }
end

--- Betriebe, fuer die der Spieler handeln darf
local function businessRights(src)
    local out = {}
    for _, job in ipairs(V.MyJobs(src)) do
        local b = C.Businesses[job]
        if b then
            out[#out + 1] = {
                job = job, label = b.label, onDuty = V.OnDuty(src, job),
                wholesale = V.Has(src, 'eco.wholesale', { job = job }),
                funds = V.Has(src, 'job.funds_view', { job = job }) and V.JobFunds(job) or nil,
                room = V.CapRoom('job:' .. job, 'sell_day', V.DAY, M.BusinessDailyCap),
            }
        end
    end
    return out
end

function V.MarketView(src, ex)
    local cid = V.Cid(src)
    local goods = {}
    for item in pairs(M.Commodities) do
        local q = V.Quote(item)
        q.have = V.Count(src, item)
        goods[#goods + 1] = q
    end
    table.sort(goods, function(a, b) return a.label < b.label end)
    local taxBp = RM.IsStarted('rm_government') and tonumber(RM.SafeExport('rm_government', 'GetTaxRateBp', 0, ex.city, M.TaxKind)) or 0
    return {
        exchange = { id = ex.id, label = ex.label, city = ex.city, cityLabel = V.CityLabel(ex.city) },
        goods = goods, taxBp = taxBp or 0, spread = math.floor(M.Spread * 100 + 0.5), maxPerTrade = M.MaxPerTrade,
        room = V.CapRoom(cid, 'sell_day', V.DAY, M.PersonalDailyCap), cap = M.PersonalDailyCap, businessCap = M.BusinessDailyCap,
        businesses = businessRights(src),
        orders = V.OrdersPublic(src),
        contracts = V.MyContracts(src),
        freight = V.MyFreight(src),
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash'),
    }
end

V.Callback('marketOpen', function(src)
    local ex, why = V.RequireExchange(src)
    if not ex then return false, why end
    return true, V.MarketView(src, ex)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Verkauf an die Boerse
---------------------------------------------------------------------------
V.Callback('sell', function(src, item, countArg, jobArg)
    local ex, why = V.RequireExchange(src)
    if not ex then return false, why end
    local c = V.Commodity(item)
    if not c then return false, 'not_tradeable' end
    local count = L.Count(countArg, 1, M.MaxPerTrade)
    if not count then return false, 'invalid_amount' end
    local job = nil
    if jobArg and jobArg ~= false then
        job = RM.V.Key(jobArg, 48)
        if not job or not C.Businesses[job] then return false, 'invalid_input' end
        if not V.IsMember(src, job) then return false, 'not_member' end
        if not V.OnDuty(src, job) then return false, 'not_on_duty' end
    end
    if not RM.Cooldown(src, 'eco_sell', 1500) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    local who, cap = cid, M.PersonalDailyCap
    if job then who, cap = 'job:' .. job, M.BusinessDailyCap end
    return RM.WithLock('eco_market', function()
        if V.Count(src, item) < count then return false, 'missing_items' end
        local stock = stockOf(item)
        local room = V.CapRoom(who, 'sell_day', V.DAY, cap)
        local fit, gross = L.FitCount(M, c, stock, count, room)
        if fit <= 0 then return false, 'daily_cap' end
        local tax = math.min(gross, V.TaxOf(ex.city, gross))
        local net = gross - tax
        local okT = V.TakeItem(src, item, fit, 'eco_sell')
        if not okT then return false, 'missing_items' end
        local paid
        if net <= 0 then paid = true
        elseif job then paid = V.JobPut(job, net, 'sell:' .. item)
        else paid = RM.Bridge.AddMoney(src, net, 'cash', 'eco_sell:' .. item) == true end
        if not paid then
            V.ReturnItems(src, { { item = item, count = fit } }, 'eco_sell_refund')
            return false, 'payout_failed'
        end
        V.CapTake(who, 'sell_day', V.DAY, cap, gross)
        setStock(item, stock + fit)
        if tax > 0 and not V.BookTax(ex.city, tax, 'eco_sell') then V.Audit(src, 'tax_book_failed', { city = ex.city, tax = tax }, 1) end
        V.LogTrade(cid, job, job and 'sell_job' or 'sell', item, fit, net, tax, ex.id)
        if job then
            V.Audit(src, 'sell_job', { job = job, item = item, qty = fit, net = net }, 0)
        end
        local view = V.MarketView(src, ex)
        view.result = { sold = fit, asked = count, gross = gross, tax = tax, net = net, job = job }
        return true, view
    end)
end, { rate = 6, window = 5000 })

---------------------------------------------------------------------------
-- Grosseinkauf (eco.wholesale): Job-Kasse -> Betriebslager
---------------------------------------------------------------------------
V.Callback('wholesale', function(src, jobArg, item, countArg)
    local ex, why = V.RequireExchange(src)
    if not ex then return false, why end
    local job = RM.V.Key(jobArg, 48)
    if not job or not C.Businesses[job] then return false, 'invalid_input' end
    local c = V.Commodity(item)
    if not c then return false, 'not_tradeable' end
    if c.buy == false then return false, 'not_buyable' end
    local count = L.Count(countArg, 1, M.MaxPerTrade)
    if not count then return false, 'invalid_amount' end
    if not V.Has(src, 'eco.wholesale', { job = job }) then return false, 'no_capability' end
    if not RM.Cooldown(src, 'eco_wholesale', 2000) then return false, 'rate_limited' end
    local stash = V.StashId(job)
    return RM.WithLock('eco_market', function()
        local stock = stockOf(item)
        local total, whyB = L.BuyTotal(M, c, stock, count)
        if not total then return false, whyB end
        local tax = V.TaxOf(ex.city, total)
        local cost = total + tax
        if not RM.Bridge.CanCarryItem(stash, item, count) then return false, 'stash_full' end
        if V.JobFunds(job) < cost then return false, 'insufficient_job_funds' end
        local okU, whyU = V.Use(src, 'eco.wholesale', { job = job, amount = cost })
        if not okU then return false, whyU end
        local okJ, whyJ = V.JobTake(job, cost, 'wholesale:' .. item)
        if not okJ then return false, whyJ == 'insufficient_funds' and 'insufficient_job_funds' or whyJ end
        local okA = RM.Bridge.AddItem(stash, item, count, nil, nil, 'eco_wholesale')
        if not okA then
            V.JobPut(job, cost, 'wholesale_refund:' .. item)
            return false, 'stash_full'
        end
        setStock(item, stock - count)
        if tax > 0 and not V.BookTax(ex.city, tax, 'eco_wholesale') then V.Audit(src, 'tax_book_failed', { city = ex.city, tax = tax }, 1) end
        V.LogTrade(V.Cid(src), job, 'wholesale', item, count, cost, tax, ex.id)
        V.Audit(src, 'wholesale', { job = job, item = item, qty = count, cost = cost }, 1)
        local view = V.MarketView(src, ex)
        view.result = { bought = count, cost = cost, tax = tax, job = job }
        return true, view
    end)
end, { rate = 4, window = 5000 })

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
exports('GetQuote', function(item) return V.Quote(item) end)
--- Andere Module (z. B. rm_player_markets) koennen Marktbewegungen melden (+ = Angebot, - = Nachfrage)
exports('AdjustStock', function(item, delta)
    if not M.Commodities[item] or type(delta) ~= 'number' or delta ~= delta then return false end
    delta = math.max(-1000, math.min(1000, delta))
    setStock(item, stockOf(item) + delta)
    return true
end)
