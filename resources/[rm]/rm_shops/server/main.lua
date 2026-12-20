--[[
    rm_shops :: server/main.lua
    Server-autoritative Laeden. Der Client sendet nur Wuensche (Warenkorb, Menge, Preis);
    jede Aktion prueft hier: Laden existiert, Abstand, Rate-Limit, Lock je Laden, Capability (Job-Creator),
    Bestand, Preisgrenzen, Geld, Tragfaehigkeit, Rezepte (signierte Dokumente) - mit Rollback-Kette.

    Geldfluss Verkauf:  Kunde --RemoveMoney--> [Steuer -> Stadtkasse] + [Netto -> Job-Kasse (Betriebsladen)]
    Geldfluss Ankauf:   Job-Kasse (bzw. NPC-Laden: Tageslimit) --> Kunde, Ware ins Ladenlager
]]

local Shops = {}            -- [id] = { id, def, items = { [name] = entry }, open, city, currency }
local Ready = false
local Ledger
local buybackDay = {}       -- [cid|shop] = { day, total }
local wholesaleDay = {}     -- [shop] = { day, total }
local pendingOxTax = {}     -- [city] = cent (gesammelt, minuetlich gebucht)
local taxHandlers = {}      -- bereits angemeldete Post-Event-Handler (hookId)

local STAFF_CAPS = { 'shop.manage', 'shop.restock', 'shop.set_price' }

local function today() return os.date('%Y-%m-%d') end
local function audit(src, action, data, sev) RM.Audit(src, 'shops', action, data, sev or 0) end
local function cidOf(src) return RM.GetCid(src) or '' end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
local function getShop(id)
    if type(id) ~= 'string' or #id > 64 then return nil end
    return Shops[id]
end

local function wholesaleUnit(e)
    return math.max(1, math.floor(e.base * Config.Wholesale.Factor))
end

local function priceBounds(e)
    local minP, maxP = ShopLogic.PriceBounds(e.base, Config.PriceBounds)
    if e.wholesale then minP = math.max(minP, wholesaleUnit(e) + 1) end -- kein Verkauf unter Einkaufspreis
    if maxP < minP then maxP = minP end
    return minP, maxP
end

local function nearShop(src, shop, which)
    local r = Config.PromptRadius + Config.DistanceTolerance
    if which ~= 'storage' and RM.IsNear(src, shop.def.coords, r) then return true end
    if which ~= 'counter' and shop.def.storage and RM.IsNear(src, shop.def.storage, r) then return true end
    return false
end

local function onDutyStaff(shop)
    if not shop.def.job then return 0 end
    return tonumber(RM.SafeExport('rm_job_creator', 'GetOnDutyCount', 0, shop.def.job)) or 0
end

--- Verkaufsmodus: 'npc' | 'staff' | 'self' (Selbstbedienung mit Aufschlag) | nil, Grund
local function saleMode(shop)
    if not shop.open then return nil, 'shop_closed' end
    if not shop.def.job then return 'npc', 0 end
    if onDutyStaff(shop) > 0 then return 'staff', 0 end
    if shop.def.selfService then return 'self', Config.SelfService.Markup end
    return nil, 'no_staff'
end

local function taxRate(shop)
    local r = tonumber(RM.SafeExport('rm_government', 'GetTaxRate', nil, shop.city, 'sales'))
    if r and r >= 0 and r <= 50 then return r end
    return Config.SalesTaxPercent
end

local function priceCaps(shop)
    local caps = RM.SafeExport('rm_government', 'GetPriceCaps', nil, shop.city)
    return type(caps) == 'table' and caps or nil
end

local function staffCaps(src, shop)
    local out = {}
    if not shop.def.job then return out end
    for _, cap in ipairs(STAFF_CAPS) do
        local ok, _, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { job = shop.def.job })
        if ok then out[cap] = (sum and sum.params) or {} end
    end
    return out
end

local function isMember(src, shop)
    return shop.def.job ~= nil and RM.SafeExport('rm_job_creator', 'IsMember', false, src, shop.def.job) == true
end

--- Offen/geschlossen fuer Clients (Blip-Anzeige); nur bei Aenderung
local function PublishState()
    local st = {}
    for id, shop in pairs(Shops) do st[id] = shop.open end
    GlobalState.rm_shops_state = st
end

local function persistStock(shop, name)
    local e = shop.items[name]
    MySQL.update.await('UPDATE rm_shop_stock SET stock = ?, price = ?, buy_price = ?, enabled = ? WHERE shop_id = ? AND item = ?',
        { e.stock or 0, e.price, e.buy, e.enabled and 1 or 0, shop.id, name })
end

local function ledger(shop, kind, item, qty, unit, total, tax, actorCid, customerCid)
    Ledger.Push({ shop.id, kind, item or '', qty or 0, unit or 0, total or 0, tax or 0, actorCid or '', customerCid or '' })
end

---------------------------------------------------------------------------
-- Katalog fuer die NUI
---------------------------------------------------------------------------
local function catalogPayload(shop, src)
    local mode, markupOrReason = saleMode(shop)
    local caps = priceCaps(shop)
    local markup = mode == 'self' and markupOrReason or 0
    local sc = staffCaps(src, shop)
    local member = isMember(src, shop)
    local isStaff = next(sc) ~= nil or member
    local items = {}
    for name, e in pairs(shop.items) do
        if e.enabled or isStaff then
            local minP, maxP = priceBounds(e)
            items[#items + 1] = {
                name = name, label = e.label, category = e.category, enabled = e.enabled,
                price = ShopLogic.UnitPrice(e, { markup = markup, cap = caps and caps[name] }),
                listPrice = e.price, base = e.base, stock = e.stock, max = e.max,
                buy = shop.def.buyback and e.buy or 0, prescription = e.prescription == true,
                minPrice = isStaff and minP or nil, maxPrice = isStaff and maxP or nil,
                maxBuy = isStaff and ShopLogic.MaxBuyPrice(e, Config.Buyback.MaxFactorOfPrice) or nil,
                wholesale = isStaff and e.wholesale and e.stock ~= nil and wholesaleUnit(e) or nil,
            }
        end
    end
    table.sort(items, function(a, b)
        if a.category ~= b.category then return a.category < b.category end
        return a.label < b.label
    end)
    local funds
    if sc['shop.manage'] then funds = RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, shop.def.job) end
    return {
        id = shop.id, label = shop.def.label, currency = shop.currency, mode = mode, closedReason = not mode and markupOrReason or nil,
        markup = markup, taxPercent = taxRate(shop), items = items, open = shop.open, buyback = shop.def.buyback == true,
        staff = isStaff and { caps = sc, member = member, funds = funds,
            setPriceMax = sc['shop.set_price'] and sc['shop.set_price'].max_percent or nil } or nil,
        receiptMin = Config.Receipt.MinTotal,
        limits = { maxLines = Config.MaxCartLines, maxCount = Config.MaxLineCount },
    }
end

---------------------------------------------------------------------------
-- Rezepte
---------------------------------------------------------------------------
local function findPrescriptions(src, cid, lines)
    local needed = {}
    for _, l in ipairs(lines) do if l.prescription then needed[#needed + 1] = l end end
    if #needed == 0 then return {} end
    local docs = RM.Bridge.FindDocuments(src, Config.Prescription.Item,
        { type = Config.Prescription.Type, holder_cid = cid, status = 'valid' }) or {}
    local used, out = {}, {}
    for _, l in ipairs(needed) do
        local found
        for _, d in ipairs(docs) do
            local data = d.doc and d.doc.data or {}
            if not used[d.doc.serial] and data.item == l.item and (math.tointeger(data.qty) or 1) >= l.count then
                found = d
                break
            end
        end
        if not found then return nil, 'prescription_required', l.item end
        used[found.doc.serial] = true
        out[#out + 1] = { line = l, slot = found.slot, serial = found.doc.serial }
    end
    return out
end

---------------------------------------------------------------------------
-- Kauf
---------------------------------------------------------------------------
local function doBuy(src, shop, cart, expectedTotal, wantReceipt)
    local mode, markupOrReason = saleMode(shop)
    if not mode then return false, markupOrReason end
    local lines, total, badItem = ShopLogic.BuildCart(cart, shop.items, {
        maxLines = Config.MaxCartLines, maxCount = Config.MaxLineCount, maxTotal = Config.MaxCartTotal,
        markup = mode == 'self' and markupOrReason or 0, caps = priceCaps(shop),
    })
    if not lines then return false, total, badItem end
    if RM.V.Int(expectedTotal, 0) ~= total then
        return false, 'price_changed', catalogPayload(shop, src)
    end
    local cid = cidOf(src)

    local rx, whyRx, rxItem = findPrescriptions(src, cid, lines)
    if not rx then return false, whyRx, rxItem end

    for _, l in ipairs(lines) do
        if not RM.Bridge.CanCarryItem(src, l.item, l.count) then return false, 'cannot_carry', l.item end
    end

    -- 1) Rezepte atomar reservieren (Dupe einer Rezept-Kopie scheitert hier)
    local reserved = {}
    local function releaseAll()
        for _, serial in ipairs(reserved) do RM.Bridge.ReleaseDocument(serial) end
    end
    for _, r in ipairs(rx) do
        if not RM.Bridge.ReserveDocument(r.serial, 'shop:' .. shop.id) then
            releaseAll()
            audit(src, 'prescription_reuse_blocked', { shop = shop.id, serial = r.serial }, 2)
            return false, 'prescription_invalid', r.line.item
        end
        reserved[#reserved + 1] = r.serial
    end

    -- 2) Bestand reservieren
    for _, l in ipairs(lines) do
        local e = shop.items[l.item]
        if e.stock then e.stock = e.stock - l.count end
    end
    local function restoreStock()
        for _, l in ipairs(lines) do
            local e = shop.items[l.item]
            if e.stock then e.stock = e.stock + l.count end
        end
    end

    -- 3) Bezahlen
    local okM = RM.Bridge.RemoveMoney(src, total, shop.currency, 'shop:' .. shop.id)
    if not okM then
        restoreStock()
        releaseAll()
        return false, 'insufficient_funds'
    end

    -- 4) Ware ausgeben (Rollback bei Fehler)
    local given = {}
    for _, l in ipairs(lines) do
        local okI, whyI = RM.Bridge.AddItem(src, l.item, l.count, nil, nil, 'shop:' .. shop.id)
        if not okI then
            for _, g in ipairs(given) do RM.Bridge.RemoveItem(src, g.item, g.count, nil, nil, 'shop_rollback') end
            RM.Bridge.AddMoney(src, total, shop.currency, 'refund:shop:' .. shop.id)
            restoreStock()
            releaseAll()
            audit(src, 'buy_rollback', { shop = shop.id, item = l.item, reason = whyI }, 1)
            return false, whyI == 'cannot_carry' and 'cannot_carry' or 'delivery_failed', l.item
        end
        given[#given + 1] = l
    end

    -- 5) Rezepte einziehen (Status ist bereits 'redeemed')
    for _, r in ipairs(rx) do
        RM.Bridge.RemoveItem(src, Config.Prescription.Item, 1, nil, r.slot, 'prescription_redeemed')
    end

    -- 6) Erloes verbuchen: Steuer je Position (Summe exakt), Netto an die Job-Kasse
    local rate = shop.currency == 'cash' and taxRate(shop) or 0
    local taxTotal = 0
    for _, l in ipairs(lines) do
        l.tax = ShopLogic.Percent(l.sum, rate)
        taxTotal = taxTotal + l.tax
    end
    local net = total - taxTotal
    if taxTotal > 0 then RM.Bridge.AddCityTreasury(shop.city, taxTotal, 'sales_tax:' .. shop.id, src) end
    if shop.def.job and net > 0 then RM.SafeExport('rm_job_creator', 'AddJobFunds', false, shop.def.job, net, 'shop_sale:' .. shop.id) end

    for _, l in ipairs(lines) do
        if shop.items[l.item].stock then persistStock(shop, l.item) end
        ledger(shop, 'sale', l.item, l.count, l.unit, l.sum, l.tax, '', cid)
    end
    audit(src, 'buy', { shop = shop.id, total = total, tax = taxTotal, lines = #lines, mode = mode }, total >= 100000 and 1 or 0)

    -- 7) Quittung (signiertes Dokument)
    local receipt
    if wantReceipt and total >= Config.Receipt.MinTotal then
        local okD, serial = RM.Bridge.IssueDocument(src, Config.Receipt.Item, {
            type = 'receipt', holder_cid = cid, holder = RM.SafeExport('rm_core_bridge', 'GetCharName', '', src),
            issuer = shop.def.label, issuer_job = shop.def.job or '',
            data = { shop = shop.id, total = total, tax = taxTotal, lines = #lines, currency = shop.currency },
        }, {
            label = 'Quittung: ' .. shop.def.label,
            description = ('%s - Summe %s, darin Steuer %s'):format(os.date('%d.%m.%Y'), RM.FormatMoney(total), RM.FormatMoney(taxTotal)),
        })
        receipt = okD and serial or nil
    end
    return true, { total = total, tax = taxTotal, receipt = receipt, catalog = catalogPayload(shop, src) }
end

---------------------------------------------------------------------------
-- Ankauf (Laden kauft von Spielern)
---------------------------------------------------------------------------
local function buybackToday(cid, shop)
    local key = cid .. '|' .. shop.id
    local d = buybackDay[key]
    if not d or d.day ~= today() then
        local sum = MySQL.scalar.await(
            "SELECT COALESCE(SUM(total), 0) FROM rm_shop_ledger WHERE shop_id = ? AND customer_cid = ? AND kind = 'buyback' AND created_at >= CURDATE()",
            { shop.id, cid })
        d = { day = today(), total = math.tointeger(tonumber(sum) or 0) or 0 }
        buybackDay[key] = d
    end
    return d
end

local function doSell(src, shop, name, count)
    if not shop.def.buyback or shop.currency ~= 'cash' then return false, 'no_buyback' end
    local e = type(name) == 'string' and shop.items[name]
    if not e or not e.enabled or (e.buy or 0) <= 0 then return false, 'not_buying' end
    local mode, why = saleMode(shop)
    if not mode then return false, why end
    count = RM.V.Int(count, 1, Config.MaxLineCount)
    if not count then return false, 'invalid_count' end
    if e.stock and e.stock + count > e.max then return false, 'stock_full', math.max(0, e.max - e.stock) end
    local total = e.buy * count
    if total > Config.Buyback.MaxPerTransaction then return false, 'amount_too_high' end
    local cid = cidOf(src)
    local day = buybackToday(cid, shop)
    local okL, rest = ShopLogic.BuybackAllowed(day.total, total, Config.Buyback.DailyLimitPerCustomer)
    if not okL then return false, 'daily_limit', rest end
    if shop.def.job and (tonumber(RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, shop.def.job)) or 0) < total then
        return false, 'shop_no_funds'
    end
    if not RM.Bridge.HasItem(src, name, count) then return false, 'not_enough_items' end

    local okR = RM.Bridge.RemoveItem(src, name, count, nil, nil, 'shop_sell:' .. shop.id)
    if not okR then return false, 'not_enough_items' end
    if shop.def.job then
        local okF = RM.SafeExport('rm_job_creator', 'RemoveJobFunds', false, shop.def.job, total, 'shop_buyback:' .. shop.id)
        if not okF then
            RM.Bridge.AddItem(src, name, count, nil, nil, 'shop_sell_rollback')
            return false, 'shop_no_funds'
        end
    end
    local okM = RM.Bridge.AddMoney(src, total, 'cash', 'shop_sell:' .. shop.id)
    if not okM then
        if shop.def.job then RM.SafeExport('rm_job_creator', 'AddJobFunds', false, shop.def.job, total, 'refund:shop_buyback') end
        RM.Bridge.AddItem(src, name, count, nil, nil, 'shop_sell_rollback')
        return false, 'payout_failed'
    end
    day.total = day.total + total
    if e.stock then
        e.stock = e.stock + count
        persistStock(shop, name)
    end
    ledger(shop, 'buyback', name, count, e.buy, total, 0, '', cid)
    audit(src, 'sell', { shop = shop.id, item = name, count = count, total = total }, 0)
    return true, { total = total, catalog = catalogPayload(shop, src) }
end

---------------------------------------------------------------------------
-- Personal
---------------------------------------------------------------------------
local function useCap(src, shop, cap, ctx)
    if not shop.def.job then return false, 'no_permission' end
    ctx = ctx or {}
    ctx.job = shop.def.job
    local ok, why = RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, ctx)
    if not ok then return false, why or 'no_capability' end
    return true
end

local function doRestock(src, shop, name, count)
    local e = type(name) == 'string' and shop.items[name]
    if not e then return false, 'item_unavailable' end
    if not e.stock then return false, 'unlimited_stock' end
    count = RM.V.Int(count, 1, Config.MaxLineCount)
    if not count then return false, 'invalid_count' end
    if e.stock + count > e.max then return false, 'stock_full', e.max - e.stock end
    if not RM.Bridge.HasItem(src, name, count) then return false, 'not_enough_items' end
    local ok, why = useCap(src, shop, 'shop.restock')
    if not ok then return false, why end
    if not RM.Bridge.RemoveItem(src, name, count, nil, nil, 'shop_restock:' .. shop.id) then return false, 'not_enough_items' end
    e.stock = e.stock + count
    persistStock(shop, name)
    ledger(shop, 'restock', name, count, 0, 0, 0, cidOf(src), '')
    return true, catalogPayload(shop, src)
end

local function doWholesale(src, shop, name, count)
    local e = type(name) == 'string' and shop.items[name]
    if not e or not e.wholesale then return false, 'no_wholesale' end
    if not e.stock then return false, 'unlimited_stock' end
    count = RM.V.Int(count, 1, Config.MaxLineCount)
    if not count then return false, 'invalid_count' end
    if e.stock + count > e.max then return false, 'stock_full', e.max - e.stock end
    local unit = wholesaleUnit(e)
    local total = unit * count
    local d = wholesaleDay[shop.id]
    if not d or d.day ~= today() then
        local sum = MySQL.scalar.await(
            "SELECT COALESCE(SUM(total), 0) FROM rm_shop_ledger WHERE shop_id = ? AND kind = 'wholesale' AND created_at >= CURDATE()", { shop.id })
        d = { day = today(), total = math.tointeger(tonumber(sum) or 0) or 0 }
        wholesaleDay[shop.id] = d
    end
    if d.total + total > Config.Wholesale.DailyLimitPerShop then return false, 'daily_limit', Config.Wholesale.DailyLimitPerShop - d.total end
    local ok, why = useCap(src, shop, 'shop.manage', { amount = total })
    if not ok then return false, why end
    local okF = RM.SafeExport('rm_job_creator', 'RemoveJobFunds', false, shop.def.job, total, 'wholesale:' .. shop.id)
    if not okF then return false, 'shop_no_funds' end
    d.total = d.total + total
    e.stock = e.stock + count
    persistStock(shop, name)
    ledger(shop, 'wholesale', name, count, unit, total, 0, cidOf(src), '')
    audit(src, 'wholesale', { shop = shop.id, item = name, count = count, total = total }, 0)
    return true, catalogPayload(shop, src)
end

local function doSetPrice(src, shop, name, price)
    local e = type(name) == 'string' and shop.items[name]
    if not e then return false, 'item_unavailable' end
    price = RM.V.Int(price, 1, Config.MaxCartTotal)
    if not price then return false, 'invalid_amount' end
    local minP, maxP = priceBounds(e)
    if price < minP or price > maxP then return false, 'price_out_of_bounds', { min = minP, max = maxP } end
    local ok, why = useCap(src, shop, 'shop.set_price', { percent = ShopLogic.PercentChange(e.base, price) })
    if not ok then return false, why end
    local old = e.price
    e.price = price
    local maxBuy = ShopLogic.MaxBuyPrice(e, Config.Buyback.MaxFactorOfPrice)
    if e.buy > maxBuy then e.buy = maxBuy end
    persistStock(shop, name)
    ledger(shop, 'price', name, 0, price, old, 0, cidOf(src), '')
    return true, catalogPayload(shop, src)
end

local function doSetBuyPrice(src, shop, name, price)
    local e = type(name) == 'string' and shop.items[name]
    if not e then return false, 'item_unavailable' end
    if not shop.def.buyback then return false, 'no_buyback' end
    price = RM.V.Int(price, 0, Config.Buyback.MaxPerTransaction)
    if not price then return false, 'invalid_amount' end
    local maxBuy = ShopLogic.MaxBuyPrice(e, Config.Buyback.MaxFactorOfPrice)
    if price > maxBuy then return false, 'price_out_of_bounds', { min = 0, max = maxBuy } end
    local ok, why = useCap(src, shop, 'shop.manage')
    if not ok then return false, why end
    e.buy = price
    persistStock(shop, name)
    ledger(shop, 'buyprice', name, 0, price, 0, 0, cidOf(src), '')
    return true, catalogPayload(shop, src)
end

local function doSetEnabled(src, shop, name, enabled)
    local e = type(name) == 'string' and shop.items[name]
    if not e or type(enabled) ~= 'boolean' then return false, 'invalid_input' end
    local ok, why = useCap(src, shop, 'shop.manage')
    if not ok then return false, why end
    e.enabled = enabled
    persistStock(shop, name)
    return true, catalogPayload(shop, src)
end

local function doSetOpen(src, shop, open)
    if type(open) ~= 'boolean' then return false, 'invalid_input' end
    local ok, why = useCap(src, shop, 'shop.manage')
    if not ok then return false, why end
    shop.open = open
    MySQL.insert.await('INSERT INTO rm_shop_state (shop_id, is_open) VALUES (?, ?) ON DUPLICATE KEY UPDATE is_open = VALUES(is_open)',
        { shop.id, open and 1 or 0 })
    ledger(shop, open and 'open' or 'close', '', 0, 0, 0, 0, cidOf(src), '')
    PublishState()
    return true, catalogPayload(shop, src)
end

---------------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------------
local function guarded(handler, where)
    return function(src, shopId, ...)
        if not Ready then return false, 'not_ready' end
        local shop = getShop(shopId)
        if not shop then return false, 'unknown_shop' end
        if not nearShop(src, shop, where) then return false, 'too_far' end
        return RM.WithLock('shop:' .. shop.id, handler, src, shop, ...)
    end
end

RM.RegisterCallback('rm_shops:open', function(src, shopId)
    if not Ready then return false, 'not_ready' end
    local shop = getShop(shopId)
    if not shop then return false, 'unknown_shop' end
    if not nearShop(src, shop) then return false, 'too_far' end
    return true, catalogPayload(shop, src)
end, { rate = 6, window = 10000 })

RM.RegisterCallback('rm_shops:buy', guarded(function(src, shop, cart, expectedTotal, wantReceipt)
    return doBuy(src, shop, cart, expectedTotal, wantReceipt == true)
end, 'counter'), { rate = 4, window = 10000 })

RM.RegisterCallback('rm_shops:sell', guarded(doSell, 'counter'), { rate = 6, window = 10000 })
RM.RegisterCallback('rm_shops:restock', guarded(doRestock), { rate = 8, window = 10000 })
RM.RegisterCallback('rm_shops:wholesale', guarded(doWholesale), { rate = 4, window = 10000 })
RM.RegisterCallback('rm_shops:setPrice', guarded(doSetPrice), { rate = 10, window = 10000 })
RM.RegisterCallback('rm_shops:setBuyPrice', guarded(doSetBuyPrice), { rate = 10, window = 10000 })
RM.RegisterCallback('rm_shops:setEnabled', guarded(doSetEnabled), { rate = 10, window = 10000 })
RM.RegisterCallback('rm_shops:setOpen', guarded(doSetOpen), { rate = 4, window = 10000 })

RM.RegisterCallback('rm_shops:ledger', function(src, shopId)
    if not Ready then return false, 'not_ready' end
    local shop = getShop(shopId)
    if not shop or not shop.def.job then return false, 'unknown_shop' end
    local ok, why = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, 'shop.manage', { job = shop.def.job })
    if not ok then return false, why or 'no_capability' end
    local rows = MySQL.query.await(
        'SELECT kind, item, qty, unit_price, total, tax, actor_cid, customer_cid, UNIX_TIMESTAMP(created_at) AS ts FROM rm_shop_ledger WHERE shop_id = ? ORDER BY id DESC LIMIT 60',
        { shop.id }) or {}
    for _, r in ipairs(rows) do
        local e = shop.items[r.item]
        r.label = e and e.label or r.item
    end
    return true, { rows = rows, funds = RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, shop.def.job) }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- ox_inventory: Steueranteil der NPC-Laeden + Sperre bei betreuten Betriebslaeden
---------------------------------------------------------------------------
local function registerOxHooks()
    if GetResourceState('ox_inventory') ~= 'started' then return end
    local ox = exports.ox_inventory
    if Config.OxShopTax.Enabled then
        local hookId = ox:registerHook('buyItem', function() end, {})
        -- ox vergibt nach einem Neustart dieselben IDs: Handler nur einmal anmelden (sonst doppelte Steuer)
        if hookId and not taxHandlers[hookId] then
            taxHandlers[hookId] = true
            AddEventHandler(hookId, function(success, payload)
                if not success or type(payload) ~= 'table' or payload.currency ~= 'money' then return end
                local total = RM.V.Int(payload.totalPrice, 1, Config.MaxCartTotal)
                if not total then return end
                local tax = ShopLogic.Percent(total, Config.OxShopTax.Percent)
                if tax < 1 then return end
                local city = RM.SafeExport('rm_core_bridge', 'GetPlayerCity', 'state', payload.source) or 'state'
                pendingOxTax[city] = (pendingOxTax[city] or 0) + tax
            end)
        end
    end
    for oxType, map in pairs(Config.OxShopGuard) do
        ox:registerHook('buyItem', function(payload)
            local shop = Shops[map[tonumber(payload.shopId) or -1] or '']
            if not shop or not shop.def.job or not shop.open then return end
            if onDutyStaff(shop) > 0 then
                RM.Notify(payload.source, ('%s wird gerade vom Personal betreut - bitte am Tresen kaufen.'):format(shop.def.label), 'info')
                return false
            end
        end, { typeFilter = { [oxType] = true } })
    end
end

AddEventHandler('onResourceStart', function(res)
    if res == 'ox_inventory' and Ready then SetTimeout(1000, registerOxHooks) end
end)

CreateThread(function()
    while true do
        Wait(60000)
        for city, amount in pairs(pendingOxTax) do
            pendingOxTax[city] = nil
            if amount > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, 'ox_sales_tax', nil) end
        end
    end
end)

---------------------------------------------------------------------------
-- Automatischer Nachschub fuer NPC-Laeden
---------------------------------------------------------------------------
CreateThread(function()
    local nextRun = {}
    while true do
        Wait(60000)
        if Ready then
            local now = os.time()
            for id, shop in pairs(Shops) do
                local ar = shop.def.autoRestock
                if ar and not shop.def.job then
                    nextRun[id] = nextRun[id] or (now + ar.IntervalMinutes * 60)
                    if now >= nextRun[id] then
                        nextRun[id] = now + ar.IntervalMinutes * 60
                        RM.WithLock('shop:' .. id, function()
                            for name, e in pairs(shop.items) do
                                if e.stock and e.enabled and e.buy <= 0 then
                                    local ns = ShopLogic.Restock(e.stock, e.max, ar.Amount)
                                    if ns ~= e.stock then
                                        e.stock = ns
                                        persistStock(shop, name)
                                    end
                                end
                            end
                        end)
                    end
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Laden aus Config + Datenbank
---------------------------------------------------------------------------
local function loadShops()
    for id, def in pairs(Config.Shops) do
        local valid = RM.V.Key(id, 64) and RM.V.Vec3(def.coords)
        local currency = def.currency or 'cash'
        if currency == 'gold' and def.job then
            RM.Log('ERROR', 'Laden %s: Gold-Waehrung nur fuer NPC-Laeden (job = nil) - uebersprungen.', id)
            valid = false
        end
        if not valid then
            RM.Log('ERROR', 'Laden %s: ungueltige Definition (Schluessel/coords) - uebersprungen.', tostring(id))
        else
            local shop = { id = id, def = def, items = {}, open = true, currency = currency }
            shop.city = def.city or RM.SafeExport('rm_core_bridge', 'GetCityAt', 'state', def.coords) or 'state'
            for _, it in ipairs(def.items or {}) do
                local data = RM.Bridge.GetItemData(it.name)
                local base = RM.V.Int(it.price, 1, Config.MaxCartTotal)
                if not data then
                    RM.Log('WARN', 'Laden %s: Item %s existiert nicht in ox_inventory - uebersprungen.', id, tostring(it.name))
                elseif not base then
                    RM.Log('WARN', 'Laden %s: Item %s ohne gueltigen Preis - uebersprungen.', id, it.name)
                else
                    local max = RM.V.Int(it.max, 1, 100000) or 100
                    local e = {
                        name = it.name, label = data.label or it.name, category = it.category or 'misc',
                        base = base, price = base, max = max,
                        stock = it.unlimited and nil or math.min(RM.V.Int(it.stock, 0, max) or 0, max),
                        buy = 0, enabled = true, prescription = it.prescription == true, wholesale = it.wholesale ~= false and def.job ~= nil,
                    }
                    e.buy = math.min(RM.V.Int(it.buy, 0) or 0, ShopLogic.MaxBuyPrice(e, Config.Buyback.MaxFactorOfPrice))
                    shop.items[it.name] = e
                end
            end
            local rows = MySQL.query.await('SELECT item, stock, price, buy_price, enabled FROM rm_shop_stock WHERE shop_id = ?', { id }) or {}
            local seen = {}
            for _, r in ipairs(rows) do
                local e = shop.items[r.item]
                if e then
                    seen[r.item] = true
                    if e.stock then e.stock = math.max(0, math.min(math.tointeger(r.stock) or 0, e.max)) end
                    local minP, maxP = priceBounds(e)
                    e.price = math.max(minP, math.min(math.tointeger(r.price) or e.base, maxP))
                    e.buy = math.min(math.tointeger(r.buy_price) or 0, ShopLogic.MaxBuyPrice(e, Config.Buyback.MaxFactorOfPrice))
                    e.enabled = tonumber(r.enabled) == 1
                end
            end
            for name, e in pairs(shop.items) do
                if not seen[name] then
                    MySQL.insert.await('INSERT IGNORE INTO rm_shop_stock (shop_id, item, stock, price, buy_price, enabled) VALUES (?, ?, ?, ?, ?, 1)',
                        { id, name, e.stock or 0, e.price, e.buy })
                end
            end
            local st = MySQL.scalar.await('SELECT is_open FROM rm_shop_state WHERE shop_id = ?', { id })
            if st ~= nil then shop.open = tonumber(st) == 1 end
            if def.job and def.storage then
                RM.Bridge.RegisterStash('shop_' .. id, {
                    label = def.label .. ' - Lager', slots = 60, maxWeight = 300000,
                    coords = def.storage, radius = 2.5, job = def.job, cap = 'job.storage',
                })
            end
            Shops[id] = shop
        end
    end
end

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_shops startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('WARN', 'rm_job_creator nicht bereit - Betriebslaeden ohne Personal-Rechte.')
    end
    if not RM.WaitForResource('ox_inventory', 60000) then
        RM.Log('ERROR', 'ox_inventory laeuft nicht - rm_shops startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_shops.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    Ledger = RM.CreateBatchWriter('rm_shop_ledger',
        { 'shop_id', 'kind', 'item', 'qty', 'unit_price', 'total', 'tax', 'actor_cid', 'customer_cid' }, 5000, 200)
    loadShops()
    registerOxHooks()
    Ready = true
    PublishState()
    RM.Log('INFO', '%d Laeden geladen.', RM.TableSize(Shops))
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    for city, amount in pairs(pendingOxTax) do
        if amount > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, 'ox_sales_tax', nil) end
    end
end)

exports('GetShop', function(id)
    local s = Shops[id]
    if not s then return nil end
    local items = {}
    for k, e in pairs(s.items) do items[k] = { price = e.price, stock = e.stock, enabled = e.enabled } end
    return { id = id, label = s.def.label, job = s.def.job, city = s.city, open = s.open, items = items }
end)
