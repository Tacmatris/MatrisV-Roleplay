--[[
    rm_saloon :: server/main.lua
    Saloons: Bar (Ausschank durch Bedienung mit Zustimmung des Gastes oder NPC-Wirt), Bar-Bestand, Preise, Grosshandel,
    Einlagern, Trinkgeld, Tische (oeffnen, Limits) und Kassenbuch. Blackjack: server/blackjack.lua, Poker: server/poker.lua.

    Anti-Exploit: Preise und Bestand nur serverseitig; jede Bestandsaenderung ist ein bedingtes UPDATE.
    Reihenfolge immer: Geld abbuchen -> Bestand abbuchen -> Ware ausgeben, bei jedem Fehler Rueckbuchung.
    Saloons ohne Job laufen als NPC-Betrieb: unbegrenzter Bestand, Kasse = Stadtkasse.
]]

Saloon = { Ready = false, ById = {}, TableById = {}, Settings = {}, MenuByItem = {}, Busy = {}, TipAt = {}, Labels = {} }
local S = Saloon
local C = Config
local L = SaloonLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function S.Audit(src, action, data, sev) RM.Audit(src, 'saloon', action, data, sev or 0) end
function S.Cid(src) return src and RM.GetCid(src) or nil end
function S.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function S.Money(c) return RM.FormatMoney(c) end

function S.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not S.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

function S.Label(item)
    if S.Labels[item] then return S.Labels[item] end
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    local label = type(d) == 'table' and d.label or item
    S.Labels[item] = label
    return label
end

function S.HasJob(sal)
    return sal.job ~= nil and RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, sal.job) ~= nil
end

function S.Has(src, cap, sal)
    if not S.HasJob(sal) then return false end
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { job = sal.job, coords = RM.GetCoords(src) }) == true
end

function S.OnDuty(src, sal) return S.HasJob(sal) and RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, sal.job) == true end

--- Bedienung im Dienst in der Naehe des Tresens (Rueckgabe: Liste { src, name })
function S.Staff(sal)
    local out = {}
    if not S.HasJob(sal) then return out end
    for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, sal.job) or {}) do
        local psrc = type(p) == 'table' and (p.src or p.source) or p
        psrc = tonumber(psrc)
        if psrc and GetPlayerName(psrc) and RM.IsNear(psrc, sal.bar, 25.0) and S.Has(psrc, 'saloon.serve', sal) then
            out[#out + 1] = { src = psrc, name = S.Name(psrc) }
        end
    end
    return out
end

function S.Ask(target, title, text, yes, no)
    return RM.AskClient(target, RES .. ':ask', C.ConsentTimeoutMs, { title = title, text = text, yes = yes, no = no }) == true
end

function S.Target(src, target, radius)
    target = RM.V.ServerId(target)
    if not target or target == src or not GetPlayerName(target) or not RM.IsPlayerLoaded(target) then return nil, 'invalid_target' end
    local a, b = RM.GetCoords(src), RM.GetCoords(target)
    if not a or not b or #(a - b) > (radius or 4.0) then return nil, 'target_too_far' end
    return target
end

function S.SaloonAt(src, radius)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for _, sal in ipairs(C.Saloons) do
        if #(pos - sal.bar) <= (radius or (C.Radius + 1.0)) then return sal end
    end
    return nil
end

---------------------------------------------------------------------------
-- Kasse des Hauses (Job-Kasse, ohne Job die Stadtkasse) und Steuern
---------------------------------------------------------------------------
function S.HouseFunds(sal)
    if S.HasJob(sal) then return tonumber(RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, sal.job)) or 0 end
    return tonumber(RM.SafeExport('rm_core_bridge', 'GetCityTreasury', 0, sal.city)) or 0
end

function S.HouseTake(sal, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if S.HasJob(sal) then return RM.Jobs.RemoveJobFunds(sal.job, amount, reason) == true end
    return RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, sal.city, amount, reason, nil, false) == true
end

function S.HouseGive(sal, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if S.HasJob(sal) and RM.Jobs.AddJobFunds(sal.job, amount, reason) then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, sal.city, amount, reason) == true
end

--- Einnahme verbuchen: Steuer an die Stadt (rm_government), Rest ins Haus. Rueckgabe: Steuer
function S.Income(sal, gross, kind, reason)
    gross = L.Int(gross)
    if gross <= 0 then return 0 end
    local tax = 0
    if RM.IsStarted('rm_government') then tax = L.Int(RM.SafeExport('rm_government', 'ApplyTax', 0, sal.city, kind, gross, reason)) end
    if tax < 0 or tax > gross then tax = 0 end
    S.HouseGive(sal, gross - tax, reason)
    return tax
end

S.LedgerWriter = nil
function S.Ledger(sal, kind, amount, cid, note)
    if not S.LedgerWriter then return end
    S.LedgerWriter.Push({ sal.id, kind, L.Int(amount), tostring(cid or ''), tostring(note or ''):sub(1, 160), now() })
end

---------------------------------------------------------------------------
-- Einstellungen, Preise, Bestand
---------------------------------------------------------------------------
local function defaults(sal)
    local t = { prices = {}, tables = {} }
    for _, tb in ipairs(sal.tables or {}) do
        t.tables[tb.id] = { open = true, minBet = tb.minBet, maxBet = tb.maxBet, rakeBp = tb.rakeBp }
    end
    return t
end

function S.Set(sal) return S.Settings[sal.id] end

function S.SaveSettings(sal, by)
    MySQL.insert('INSERT INTO rm_saloon_settings (saloon, data, changed_by, changed_at) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE data = VALUES(data), changed_by = VALUES(changed_by), changed_at = VALUES(changed_at)',
        { sal.id, RM.JsonEncode(S.Settings[sal.id]), tostring(by or ''), now() })
end

function S.Price(sal, item)
    local m = S.MenuByItem[item]
    if not m then return nil end
    local set = S.Set(sal)
    return L.ClampPrice(m.base, set.prices[item] or m.base, C.Prices.MinPercent, C.Prices.MaxPercent)
end

function S.NpcPrice(sal, item)
    local p = S.Price(sal, item)
    return p and L.NpcPrice(p, C.Prices.NpcMarkupPercent) or nil
end

function S.Unlimited(sal) return not S.HasJob(sal) end

function S.StockOf(sal)
    local out = {}
    if S.Unlimited(sal) then return out end
    for _, r in ipairs(MySQL.query.await('SELECT item, qty FROM rm_saloon_stock WHERE saloon = ?', { sal.id }) or {}) do out[r.item] = L.Int(r.qty) end
    return out
end

function S.TakeStock(sal, item, n)
    if S.Unlimited(sal) then return true end
    local aff = MySQL.update.await('UPDATE rm_saloon_stock SET qty = qty - ?, updated_at = ? WHERE saloon = ? AND item = ? AND qty >= ?', { n, now(), sal.id, item, n })
    return (tonumber(aff) or 0) == 1
end

function S.PutStock(sal, item, n)
    if S.Unlimited(sal) then return true end
    MySQL.insert.await('INSERT INTO rm_saloon_stock (saloon, item, qty, updated_at) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE qty = qty + VALUES(qty), updated_at = VALUES(updated_at)',
        { sal.id, item, n, now() })
    return true
end

--- Verkauf an einen Gast (Geld -> Bestand -> Ware). Rueckgabe: true | false, Grund
function S.Sell(sal, buyer, item, qty, unit, staffSrc)
    local total = unit * qty
    if not RM.Bridge.CanCarryItem(buyer, item, qty) then return false, 'cannot_carry' end
    if not RM.Bridge.RemoveMoney(buyer, total, 'cash', 'saloon:' .. sal.id) then return false, 'not_enough_money' end
    if not S.TakeStock(sal, item, qty) then
        RM.Bridge.AddMoney(buyer, total, 'cash', 'saloon_refund')
        return false, 'out_of_stock'
    end
    if not RM.Bridge.AddItem(buyer, item, qty, nil, nil, 'saloon:' .. sal.id) then
        S.PutStock(sal, item, qty)
        RM.Bridge.AddMoney(buyer, total, 'cash', 'saloon_refund')
        return false, 'cannot_carry'
    end
    local tax = S.Income(sal, total, 'sales', 'saloon_bar:' .. sal.id)
    S.Ledger(sal, staffSrc and 'serve' or 'npc_sale', total, S.Cid(buyer), ('%dx %s%s'):format(qty, S.Label(item), staffSrc and (' (' .. S.Name(staffSrc) .. ')') or ''))
    S.Audit(buyer, 'bar_buy', { saloon = sal.id, item = item, qty = qty, total = total, tax = tax, staff = staffSrc and S.Cid(staffSrc) or nil })
    return true
end

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function S.TableSummary(sal)
    local out = {}
    local set = S.Set(sal)
    for _, tb in ipairs(sal.tables or {}) do
        local ts = set.tables[tb.id] or {}
        local row = { id = tb.id, kind = tb.kind, label = tb.label, open = ts.open ~= false, seats = tb.seats }
        if tb.kind == 'blackjack' then
            row.minBet, row.maxBet = ts.minBet or tb.minBet, ts.maxBet or tb.maxBet
            row.players = Blackjack and Blackjack.Count(tb.id) or 0
        else
            row.ante, row.smallBet, row.bigBet = tb.ante, tb.smallBet, tb.bigBet
            row.buyInMin, row.buyInMax, row.rakeBp, row.rakeCap = tb.buyInMin, tb.buyInMax, ts.rakeBp or tb.rakeBp, tb.rakeCap
            row.players = Poker and Poker.Count(tb.id) or 0
            row.minStack = L.MinStack(tb.ante, tb.smallBet, tb.bigBet, C.Poker.MaxRaises)
        end
        out[#out + 1] = row
    end
    return out
end

function S.View(src, sal)
    local staff = S.Staff(sal)
    local isStaff = S.OnDuty(src, sal) and S.Has(src, 'saloon.serve', sal)
    local isManager = S.Has(src, 'saloon.manage', sal)
    local npcOpen = #staff == 0 or C.Bar.NpcWhenStaffOnDuty
    local stock = S.StockOf(sal)
    local menu = {}
    for _, m in ipairs(C.Menu) do
        menu[#menu + 1] = { item = m.item, label = S.Label(m.item), base = m.base, price = S.Price(sal, m.item), npcPrice = S.NpcPrice(sal, m.item),
            wholesale = m.wholesale, stock = S.Unlimited(sal) and -1 or (stock[m.item] or 0) }
    end
    local v = {
        saloon = { id = sal.id, label = sal.label, city = sal.city, npc = S.Unlimited(sal) }, menu = menu, npcOpen = npcOpen,
        staff = {}, isStaff = isStaff, isManager = isManager, maxQty = C.Bar.MaxQty, tipMax = C.Bar.TipMax, tables = S.TableSummary(sal),
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash'),
    }
    for _, st in ipairs(staff) do if st.src ~= src then v.staff[#v.staff + 1] = { id = st.src, name = st.name } end end
    if isStaff then
        v.customers = {}
        for _, p in ipairs(RM.GetPlayersInRadius(sal.bar, C.Bar.ServeRadius + 2.0, src) or {}) do
            local psrc = type(p) == 'table' and p.src or p
            if RM.IsPlayerLoaded(psrc) then v.customers[#v.customers + 1] = { id = psrc, name = S.Name(psrc) } end
        end
    end
    if isManager then
        v.funds = S.HouseFunds(sal)
        v.priceRange = { min = C.Prices.MinPercent, max = C.Prices.MaxPercent }
        v.limits = { maxStock = C.Bar.MaxStockPerItem, wholesaleMax = C.Bar.WholesaleMaxPerOrder, bjMaxBetMax = C.Blackjack.MaxBetMax, maxRakeBp = C.Poker.MaxRakeBp }
        v.ledger = MySQL.query.await('SELECT kind, amount, note, created_at FROM rm_saloon_ledger WHERE saloon = ? ORDER BY id DESC LIMIT 40', { sal.id }) or {}
    end
    return v
end

S.Callback('view', function(src)
    local sal = S.SaloonAt(src)
    if not sal then return false, 'not_at_bar' end
    return true, S.View(src, sal)
end)

---------------------------------------------------------------------------
-- Ausschank
---------------------------------------------------------------------------
local function validItemQty(item, qty)
    if type(item) ~= 'string' or not S.MenuByItem[item] then return nil end
    qty = RM.V.Int(qty, 1, C.Bar.MaxQty)
    if not qty then return nil end
    return item, qty
end

-- Selbstbedienung beim NPC-Wirt
S.Callback('buy', function(src, item, qty)
    local sal = S.SaloonAt(src)
    if not sal then return false, 'not_at_bar' end
    item, qty = validItemQty(item, qty)
    if not item then return false, 'invalid_item' end
    if #S.Staff(sal) > 0 and not C.Bar.NpcWhenStaffOnDuty then return false, 'ask_staff' end
    local unit = S.NpcPrice(sal, item)
    return RM.WithLock('saloon_buy:' .. src, function()
        local ok, why = S.Sell(sal, src, item, qty, unit, nil)
        if not ok then return false, why end
        return true, { view = S.View(src, sal), result = { label = ('%dx %s fuer %s'):format(qty, S.Label(item), S.Money(unit * qty)) } }
    end)
end, { rate = 6, window = 10000 })

-- Bedienung bietet einem Gast an (Zustimmung des Gastes)
S.Callback('serve', function(src, target, item, qty)
    local sal = S.SaloonAt(src, C.Bar.ServeRadius + 2.0)
    if not sal then return false, 'not_at_bar' end
    if not (S.OnDuty(src, sal) and S.Has(src, 'saloon.serve', sal)) then return false, 'not_staff' end
    item, qty = validItemQty(item, qty)
    if not item then return false, 'invalid_item' end
    local t, why = S.Target(src, target, C.Bar.ServeRadius + 2.0)
    if not t then return false, why end
    if not RM.IsNear(t, sal.bar, C.Bar.ServeRadius + 2.0) then return false, 'target_too_far' end
    if S.Busy[t] then return false, 'target_busy' end
    S.Busy[t] = true
    local unit = S.Price(sal, item)
    local ok = S.Ask(t, sal.label, ('%s bietet Euch %dx %s fuer %s an.'):format(S.Name(src), qty, S.Label(item), S.Money(unit * qty)), 'Bezahlen', 'Ablehnen')
    S.Busy[t] = nil
    if not ok then return false, 'declined' end
    local okS, whyS = RM.WithLock('saloon_buy:' .. t, function() return S.Sell(sal, t, item, qty, unit, src) end)
    if not okS then return false, whyS end
    RM.Notify(t, ('Ihr habt %dx %s bezahlt (%s).'):format(qty, S.Label(item), S.Money(unit * qty)), 'success')
    return true, { view = S.View(src, sal), result = { label = ('%s hat bezahlt: %s'):format(S.Name(t), S.Money(unit * qty)) } }
end, { rate = 6, window = 10000 })

-- Trinkgeld an eine Bedienung im Dienst
S.Callback('tip', function(src, target, amount)
    local sal = S.SaloonAt(src, C.Bar.ServeRadius + 2.0)
    if not sal then return false, 'not_at_bar' end
    amount = RM.V.Int(amount, 1, C.Bar.TipMax)
    if not amount then return false, 'invalid_amount' end
    local t, why = S.Target(src, target, 6.0)
    if not t then return false, why end
    if not (S.OnDuty(t, sal) and S.Has(t, 'saloon.serve', sal)) then return false, 'not_staff' end
    local last = S.TipAt[src] or 0
    if now() - last < C.Bar.TipCooldownSeconds then return false, 'cooldown' end
    S.TipAt[src] = now()
    if not RM.Bridge.TransferMoney(src, t, amount, 'cash', 'saloon_tip') then return false, 'not_enough_money' end
    RM.Notify(t, ('%s gibt Euch %s Trinkgeld.'):format(S.Name(src), S.Money(amount)), 'success')
    S.Ledger(sal, 'tip', amount, S.Cid(t), S.Name(src) .. ' -> ' .. S.Name(t))
    S.Audit(src, 'tip', { saloon = sal.id, to = S.Cid(t), amount = amount })
    return true, { view = S.View(src, sal), result = { label = ('Trinkgeld gegeben: %s'):format(S.Money(amount)) } }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Verwaltung (saloon.manage)
---------------------------------------------------------------------------
local function manager(src)
    local sal = S.SaloonAt(src, 12.0)
    if not sal then return nil, 'not_at_bar' end
    if not S.HasJob(sal) then return nil, 'npc_saloon' end
    if not S.Has(src, 'saloon.manage', sal) then return nil, 'no_permission' end
    return sal
end

S.Callback('setPrice', function(src, item, price)
    local sal, why = manager(src)
    if not sal then return false, why end
    if type(item) ~= 'string' or not S.MenuByItem[item] then return false, 'invalid_item' end
    price = RM.V.Int(price, 1, 1000000)
    if not price then return false, 'invalid_amount' end
    local m = S.MenuByItem[item]
    local clamped = L.ClampPrice(m.base, price, C.Prices.MinPercent, C.Prices.MaxPercent)
    if clamped ~= price then return false, 'price_out_of_range' end
    S.Set(sal).prices[item] = price
    S.SaveSettings(sal, S.Cid(src))
    S.Audit(src, 'set_price', { saloon = sal.id, item = item, price = price })
    return true, { view = S.View(src, sal), result = { label = ('%s kostet jetzt %s'):format(S.Label(item), S.Money(price)) } }
end, { rate = 10, window = 10000 })

S.Callback('wholesale', function(src, item, qty)
    local sal, why = manager(src)
    if not sal then return false, why end
    local m = type(item) == 'string' and S.MenuByItem[item] or nil
    if not m then return false, 'invalid_item' end
    qty = RM.V.Int(qty, 1, C.Bar.WholesaleMaxPerOrder)
    if not qty then return false, 'invalid_amount' end
    return RM.WithLock('saloon_stock:' .. sal.id, function()
        local have = S.StockOf(sal)[item] or 0
        if have + qty > C.Bar.MaxStockPerItem then return false, 'stock_full' end
        local cost = m.wholesale * qty
        if not S.HouseTake(sal, cost, 'saloon_wholesale:' .. sal.id) then return false, 'not_enough_funds' end
        S.PutStock(sal, item, qty)
        S.Ledger(sal, 'wholesale', -cost, S.Cid(src), ('%dx %s'):format(qty, S.Label(item)))
        S.Audit(src, 'wholesale', { saloon = sal.id, item = item, qty = qty, cost = cost })
        return true, { view = S.View(src, sal), result = { label = ('%dx %s eingekauft (%s)'):format(qty, S.Label(item), S.Money(cost)) } }
    end)
end, { rate = 6, window = 10000 })

-- Eigene Ware in den Bar-Bestand geben (Bedienung oder Wirt)
S.Callback('deposit', function(src, item, qty)
    local sal = S.SaloonAt(src)
    if not sal then return false, 'not_at_bar' end
    if not S.HasJob(sal) then return false, 'npc_saloon' end
    if not (S.Has(src, 'saloon.serve', sal) or S.Has(src, 'saloon.manage', sal)) then return false, 'no_permission' end
    if type(item) ~= 'string' or not S.MenuByItem[item] then return false, 'invalid_item' end
    qty = RM.V.Int(qty, 1, C.Bar.WholesaleMaxPerOrder)
    if not qty then return false, 'invalid_amount' end
    return RM.WithLock('saloon_stock:' .. sal.id, function()
        local have = S.StockOf(sal)[item] or 0
        if have + qty > C.Bar.MaxStockPerItem then return false, 'stock_full' end
        if not RM.Bridge.RemoveItem(src, item, qty, nil, nil, 'saloon_deposit') then return false, 'missing_items' end
        S.PutStock(sal, item, qty)
        S.Ledger(sal, 'deposit', 0, S.Cid(src), ('%dx %s eingelagert'):format(qty, S.Label(item)))
        S.Audit(src, 'deposit', { saloon = sal.id, item = item, qty = qty })
        return true, { view = S.View(src, sal), result = { label = ('%dx %s eingelagert'):format(qty, S.Label(item)) } }
    end)
end, { rate = 6, window = 10000 })

S.Callback('setTable', function(src, tableId, opts)
    local sal, why = manager(src)
    if not sal then return false, why end
    local tb = type(tableId) == 'string' and S.TableById[tableId] or nil
    if not tb or tb.saloon ~= sal.id or type(opts) ~= 'table' then return false, 'invalid_table' end
    local ts = S.Set(sal).tables[tb.id]
    if opts.open ~= nil then ts.open = opts.open == true end
    if tb.kind == 'blackjack' then
        local mn = RM.V.Int(opts.minBet, 10, C.Blackjack.MaxBetMax)
        local mx = RM.V.Int(opts.maxBet, 10, C.Blackjack.MaxBetMax)
        if opts.minBet ~= nil and not mn or opts.maxBet ~= nil and not mx then return false, 'invalid_amount' end
        mn, mx = mn or ts.minBet, mx or ts.maxBet
        if mn > mx then return false, 'invalid_amount' end
        ts.minBet, ts.maxBet = mn, mx
    else
        if opts.rakeBp ~= nil then
            local bp = RM.V.Int(opts.rakeBp, 0, C.Poker.MaxRakeBp)
            if not bp then return false, 'invalid_amount' end
            ts.rakeBp = bp
        end
    end
    S.SaveSettings(sal, S.Cid(src))
    S.Audit(src, 'set_table', { saloon = sal.id, table = tb.id, open = ts.open, minBet = ts.minBet, maxBet = ts.maxBet, rakeBp = ts.rakeBp })
    return true, { view = S.View(src, sal), result = { label = ('%s: %s'):format(tb.label, ts.open and 'geoeffnet' or 'geschlossen') } }
end, { rate = 10, window = 10000 })

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
exports('IsReady', function() return S.Ready end)
exports('GetSaloonAt', function(coords)
    if type(coords) ~= 'vector3' then return nil end
    for _, sal in ipairs(C.Saloons) do
        if #(coords - sal.bar) <= 30.0 then return { id = sal.id, label = sal.label, city = sal.city, job = sal.job } end
    end
    return nil
end)
exports('GetStock', function(saloonId)
    local sal = S.ById[saloonId]
    if not sal or not S.Ready then return nil end
    return S.StockOf(sal)
end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
CreateThread(function()
    for _, m in ipairs(C.Menu) do S.MenuByItem[m.item] = m end
    for _, sal in ipairs(C.Saloons) do
        S.ById[sal.id] = sal
        for _, tb in ipairs(sal.tables or {}) do
            tb.saloon = sal.id
            S.TableById[tb.id] = tb
        end
    end
    if not RM.WaitForBridge(30000) then return RM.Log('ERROR', 'rm_saloon: Bridge nicht bereit') end
    if not RM.RunMigrations({ 'sql/001_saloon.sql' }) then return RM.Log('ERROR', 'rm_saloon: Migration fehlgeschlagen') end
    S.LedgerWriter = RM.CreateBatchWriter('rm_saloon_ledger', { 'saloon', 'kind', 'amount', 'cid', 'note', 'created_at' }, 5000, 50)
    for _, sal in ipairs(C.Saloons) do
        local row = MySQL.single.await('SELECT data FROM rm_saloon_settings WHERE saloon = ?', { sal.id })
        local set = defaults(sal)
        local saved = row and RM.JsonDecode(row.data, nil)
        if type(saved) == 'table' then
            for k, v in pairs(type(saved.prices) == 'table' and saved.prices or {}) do
                if S.MenuByItem[k] then set.prices[k] = L.Int(v) end
            end
            for k, v in pairs(type(saved.tables) == 'table' and saved.tables or {}) do
                if set.tables[k] and type(v) == 'table' then
                    for kk, vv in pairs(v) do set.tables[k][kk] = vv end
                end
            end
        end
        S.Settings[sal.id] = set
    end
    if Blackjack then Blackjack.Recover() end
    if Poker then Poker.Recover() end
    S.Ready = true
    GlobalState.rm_saloon_ready = true
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    if S.LedgerWriter then S.LedgerWriter.Flush() end
end)
