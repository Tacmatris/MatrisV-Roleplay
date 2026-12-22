--[[
    rm_auctions :: server/merchants.lua
    Fahrende Haendler: Standort und Angebot folgen aus der Zeit (Reiseplan ab Config.MerchantEpoch), sind also nach einem Neustart
    gleich. Verkaufte Stueckzahlen je Aufenthalt und Ankaufsummen (je Tag und Charakter, je Aufenthalt gesamt) liegen in der Datenbank
    und werden mit bedingten UPDATEs gebucht. Wo der Haendler an einem Auktionshaus Halt macht, liefert er eine Raritaet ein.
    Geldfluss: Verkaeufe des Haendlers verlassen die Wirtschaft (Geldsenke), Ankaeufe sind gedeckelt.
]]

local A = Auction
local C = Config
local L = AuctionLogic

local ById = {}
for _, m in ipairs(C.Merchants) do ById[m.id] = m end
A.MerchantState = {}

local function seasonFactor(item, city)
    if not RM.IsStarted('rm_seasons') then return 1.0 end
    local f = tonumber(RM.SafeExport('rm_seasons', 'GetPriceFactor', 1.0, item, city)) or 1.0
    if f ~= f then return 1.0 end
    return math.max(0.5, math.min(2.0, f))
end

local function day() return os.date('%Y%m%d') end

--- Raritaet ins Auktionshaus des Standorts (einmal je Aufenthalt, eindeutig ueber source_ref)
local function consignRare(m, stay, site, endsAt)
    if not site.house or not A.HouseById[site.house] then return end
    local rare = L.Rare(m, stay)
    if not rare then return end
    local list = { { name = rare.item, count = 1, label = A.ItemLabel(rare.item), weight = 0 } }
    local now = A.Now()
    local hours = math.max(1, (endsAt - now) // 3600)
    MySQL.insert.await([[INSERT IGNORE INTO rm_auction_lots (house, kind, status, seller_kind, seller_cid, seller_name, source_ref, items, summary, note,
        start_price, hours, created_at, ends_at) VALUES (?, 'timed', 'open', 'npc', '', ?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
        site.house, m.label:sub(1, 64), ('npc:%s:%d'):format(m.id, stay), RM.Cargo.Encode(list), A.Summary(list), ('Mitgebracht von %s'):format(m.label):sub(1, 150),
        L.Int(rare.start), hours, now, endsAt })
end

function A.SyncMerchants()
    local now = A.Now()
    local changed, pub = false, {}
    for _, m in ipairs(C.Merchants) do
        local stay, endsAt = L.StayIndex(now, C.MerchantEpoch, m.stayHours)
        local site = L.SiteOf(m, stay)
        if site then
            local st = A.MerchantState[m.id]
            if not st or st.stay ~= stay then
                A.MerchantState[m.id] = { stay = stay, site = site, endsAt = endsAt }
                changed = true
                consignRare(m, stay, site, endsAt)
            end
            pub[#pub + 1] = { id = m.id, label = m.label, model = m.model, stay = stay, endsAt = endsAt,
                site = { id = site.id, label = site.label, x = site.coords.x, y = site.coords.y, z = site.coords.z, h = site.heading or 0.0 } }
        end
    end
    if changed then GlobalState.rm_auction_merchants = pub end
end

local function atMerchant(src, id)
    local m = ById[RM.V.Key(id, 32) or '']
    local st = m and A.MerchantState[m.id]
    if not m or not st then return nil, nil, 'invalid_merchant' end
    if not RM.IsNear(src, st.site.coords, C.MerchantRadius + 2.0) then return nil, nil, 'not_at_merchant' end
    return m, st
end

local function soldCounts(m, stay)
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT item, sold FROM rm_auction_merchant_sales WHERE merchant = ? AND stay = ?', { m.id, stay }) or {}) do
        out[r.item] = L.Int(r.sold)
    end
    return out
end

local function bought(cid, m, period)
    return L.Int(MySQL.scalar.await('SELECT total FROM rm_auction_merchant_buys WHERE cid = ? AND merchant = ? AND period = ?', { cid, m.id, period }))
end

function A.MerchantView(src, m, st)
    local cid = A.Cid(src)
    local sold = soldCounts(m, st.stay)
    local stock = {}
    for _, e in ipairs(L.Stock(m, st.stay)) do
        stock[#stock + 1] = { item = e.item, label = A.ItemLabel(e.item), price = math.floor(e.price * seasonFactor(e.item, st.site.city) + 0.5),
            left = math.max(0, e.qty - (sold[e.item] or 0)) }
    end
    local buys = {}
    for item, price in pairs(m.buys or {}) do
        buys[#buys + 1] = { item = item, label = A.ItemLabel(item), price = price, have = L.Int(RM.Bridge.GetItemCount(src, item)) }
    end
    table.sort(buys, function(a, b) return a.label < b.label end)
    return { merchant = m.id, label = m.label, place = st.site.label, endsAt = st.endsAt, now = A.Now(), stock = stock, buys = buys,
        dailyLeft = math.max(0, C.MerchantBuy.DailyCapPerCid - bought(cid, m, 'd:' .. day())),
        stayLeft = math.max(0, C.MerchantBuy.StayCap - bought('*', m, 's:' .. st.stay)) }
end

A.Callback('mView', function(src, id)
    local m, st, err = atMerchant(src, id)
    if not m then return false, err end
    return true, A.MerchantView(src, m, st)
end)

A.Callback('mBuy', function(src, id, item, qty)
    local m, st, err = atMerchant(src, id)
    if not m then return false, err end
    qty = RM.V.Int(qty, 1, 20)
    if type(item) ~= 'string' or not qty then return false, 'invalid_input' end
    local entry
    for _, e in ipairs(L.Stock(m, st.stay)) do if e.item == item then entry = e end end
    if not entry then return false, 'not_in_stock' end
    local unit = math.floor(entry.price * seasonFactor(item, st.site.city) + 0.5)
    local total = unit * qty
    if not RM.Bridge.CanCarryItem(src, item, qty) then return false, 'inventory_full' end
    if not RM.Cooldown(src, 'merchant_buy', 1500) then return false, 'rate_limited' end
    return RM.WithLock('merchant:' .. m.id, function()
        MySQL.insert.await('INSERT IGNORE INTO rm_auction_merchant_sales (merchant, stay, item, sold) VALUES (?, ?, ?, 0)', { m.id, st.stay, item })
        local n = MySQL.update.await('UPDATE rm_auction_merchant_sales SET sold = sold + ? WHERE merchant = ? AND stay = ? AND item = ? AND sold + ? <= ?',
            { qty, m.id, st.stay, item, qty, entry.qty })
        if (n or 0) ~= 1 then return false, 'sold_out' end
        local function unreserve() MySQL.update.await('UPDATE rm_auction_merchant_sales SET sold = GREATEST(sold - ?, 0) WHERE merchant = ? AND stay = ? AND item = ?',
            { qty, m.id, st.stay, item }) end
        if not RM.Bridge.RemoveMoney(src, total, 'cash', 'merchant_buy:' .. m.id) then unreserve() return false, 'not_enough_money' end
        if not RM.Bridge.AddItem(src, item, qty, nil, nil, 'merchant_buy:' .. m.id) then
            RM.Bridge.AddMoney(src, total, 'cash', 'merchant_buy_refund')
            unreserve()
            return false, 'inventory_full'
        end
        A.Audit(src, 'merchant_buy', { merchant = m.id, stay = st.stay, item = item, qty = qty, total = total })
        return true, { view = A.MerchantView(src, m, st), result = { label = ('Gekauft: %dx %s fuer %s'):format(qty, A.ItemLabel(item), A.Money(total)) } }
    end)
end, { rate = 6, window = 10000 })

A.Callback('mSell', function(src, id, item, qty)
    local m, st, err = atMerchant(src, id)
    if not m then return false, err end
    qty = RM.V.Int(qty, 1, 50)
    local price = type(item) == 'string' and (m.buys or {})[item] or nil
    if not price or not qty then return false, 'not_buying' end
    local total = price * qty
    local cid = A.Cid(src)
    if L.Int(RM.Bridge.GetItemCount(src, item)) < qty then return false, 'item_missing' end
    if not RM.Cooldown(src, 'merchant_sell', 1500) then return false, 'rate_limited' end
    return RM.WithLock('merchant:' .. m.id, function()
        local pd, ps = 'd:' .. day(), 's:' .. st.stay
        MySQL.insert.await('INSERT IGNORE INTO rm_auction_merchant_buys (cid, merchant, period, total) VALUES (?, ?, ?, 0), (?, ?, ?, 0)',
            { cid, m.id, pd, '*', m.id, ps })
        local n1 = MySQL.update.await('UPDATE rm_auction_merchant_buys SET total = total + ? WHERE cid = ? AND merchant = ? AND period = ? AND total + ? <= ?',
            { total, cid, m.id, pd, total, C.MerchantBuy.DailyCapPerCid })
        if (n1 or 0) ~= 1 then return false, 'daily_cap' end
        local function undoDay() MySQL.update.await('UPDATE rm_auction_merchant_buys SET total = GREATEST(total - ?, 0) WHERE cid = ? AND merchant = ? AND period = ?',
            { total, cid, m.id, pd }) end
        local n2 = MySQL.update.await("UPDATE rm_auction_merchant_buys SET total = total + ? WHERE cid = '*' AND merchant = ? AND period = ? AND total + ? <= ?",
            { total, m.id, ps, total, C.MerchantBuy.StayCap })
        if (n2 or 0) ~= 1 then undoDay() return false, 'merchant_broke' end
        local function undoStay() MySQL.update.await("UPDATE rm_auction_merchant_buys SET total = GREATEST(total - ?, 0) WHERE cid = '*' AND merchant = ? AND period = ?",
            { total, m.id, ps }) end
        if not RM.Bridge.RemoveItem(src, item, qty, nil, nil, 'merchant_sell:' .. m.id) then undoDay() undoStay() return false, 'item_missing' end
        if not RM.Bridge.AddMoney(src, total, 'cash', 'merchant_sell:' .. m.id) then
            RM.Bridge.AddItem(src, item, qty, nil, nil, 'merchant_sell_rollback')
            undoDay()
            undoStay()
            return false, 'payment_failed'
        end
        A.Audit(src, 'merchant_sell', { merchant = m.id, stay = st.stay, item = item, qty = qty, total = total })
        return true, { view = A.MerchantView(src, m, st), result = { label = ('Verkauft: %dx %s fuer %s'):format(qty, A.ItemLabel(item), A.Money(total)) } }
    end)
end, { rate = 6, window = 10000 })

exports('GetMerchants', function()
    local out = {}
    for id, st in pairs(A.MerchantState) do out[#out + 1] = { id = id, label = ById[id].label, place = st.site.label, city = st.site.city, endsAt = st.endsAt } end
    return out
end)

CreateThread(function()
    while not A.Ready do Wait(1000) end
    while true do
        local ok, err = pcall(A.SyncMerchants)
        if not ok then RM.Log('ERROR', 'rm_auctions: Haendler-Abgleich fehlgeschlagen: %s', tostring(err)) end
        Wait(30000)
    end
end)
