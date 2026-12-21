--[[
    rm_civil_licenses :: server/collectors.lua
    Muenz- & Briefmarkensammler: NPC-Haendler kauft Einzelstuecke und vollstaendige Sets (Bonus), Tageskappe je Charakter.
    Seltene Stuecke koennen an rm_auctions uebergeben werden (Export ConsignItem, sofern das Modul laeuft).
]]

local V, C, L = Civil, Config, CivilLogic
local K = C.Collectors
local DAY = 86400

local function dealerAt(src, id)
    local d = V.FindById(K.Dealers, id)
    if not d then return nil, 'invalid_input' end
    if not V.Near(src, d.coords, 2.5) then return nil, 'too_far' end
    return d
end

local function counts(src)
    local items = {}
    for item in pairs(K.Prices) do items[#items + 1] = item end
    local res = RM.Bridge.SearchItems(src, 'count', items)
    local out = {}
    if type(res) == 'table' then
        for _, item in ipairs(items) do out[item] = tonumber(res[item]) or 0 end
    end
    return out
end

local function view(src, d)
    local have = counts(src)
    local list = {}
    for item, price in pairs(K.Prices) do
        if (have[item] or 0) > 0 then
            list[#list + 1] = { item = item, label = V.ItemLabel(item), price = price, count = have[item] }
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    local sets = {}
    local complete = {}
    for _, k in ipairs(L.CompleteSets(K.Sets, have)) do complete[k] = true end
    for key, s in pairs(K.Sets) do
        local parts = {}
        for _, item in ipairs(s.items) do parts[#parts + 1] = { item = item, label = V.ItemLabel(item), have = (have[item] or 0) > 0 } end
        sets[#sets + 1] = { key = key, label = s.label, bonus = s.bonus, value = L.SetValue(K, key), complete = complete[key] == true, parts = parts }
    end
    table.sort(sets, function(a, b) return a.label < b.label end)
    return { dealer = { id = d.id, label = d.label }, items = list, sets = sets,
        room = V.CapRoom(V.Cid(src), 'collector', DAY, K.DailyCap), cap = K.DailyCap,
        auction = K.Auction.Enabled and RM.IsStarted('rm_auctions'), auctionMin = K.Auction.MinPrice, auctionMax = K.Auction.MaxPrice }
end

V.Callback('dealerOpen', function(src, id)
    local d, why = dealerAt(src, id)
    if not d then return false, why end
    return true, view(src, d)
end, { rate = 6, window = 10000 })

V.Callback('dealerSell', function(src, id, item, countArg)
    local d, why = dealerAt(src, id)
    if not d then return false, why end
    local price = type(item) == 'string' and K.Prices[item]
    if not price then return false, 'not_collectible' end
    local count = RM.V.Int(countArg, 1, 100)
    if not count then return false, 'invalid_input' end
    local cid = V.Cid(src)
    return RM.WithLock('civil:collect:' .. cid, function()
        local have = V.Count(src, item)
        count = math.min(count, have)
        if count < 1 then return false, 'item_missing' end
        local room = V.CapRoom(cid, 'collector', DAY, K.DailyCap)
        count = math.min(count, room // price)
        if count < 1 then return false, 'daily_cap' end
        local total = price * count
        local take = V.CapTake(cid, 'collector', DAY, K.DailyCap, total)
        if take < total then V.CapGiveBack(cid, 'collector', take) return false, 'daily_cap' end
        if not RM.Bridge.RemoveItem(src, item, count, nil, nil, 'civil_collector_sell') then
            V.CapGiveBack(cid, 'collector', take)
            return false, 'item_missing'
        end
        if not V.GiveCash(src, total, 'civil_collector') then
            RM.Bridge.AddItem(src, item, count, nil, nil, 'civil_collector_rollback')
            V.CapGiveBack(cid, 'collector', take)
            return false, 'payout_failed'
        end
        V.Audit(src, 'collector_sell', { item = item, count = count, total = total })
        RM.Notify(src, ('%dx %s fuer %s verkauft.'):format(count, V.ItemLabel(item), V.Money(total)), 'success')
        return true, view(src, d)
    end)
end, { rate = 5, window = 10000 })

V.Callback('dealerSellSet', function(src, id, setKey)
    local d, why = dealerAt(src, id)
    if not d then return false, why end
    local set = type(setKey) == 'string' and K.Sets[setKey]
    if not set then return false, 'invalid_input' end
    local cid = V.Cid(src)
    return RM.WithLock('civil:collect:' .. cid, function()
        for _, item in ipairs(set.items) do
            if V.Count(src, item) < 1 then return false, 'set_incomplete' end
        end
        local value = L.SetValue(K, setKey)
        local take = V.CapTake(cid, 'collector', DAY, K.DailyCap, value)
        if take < value then V.CapGiveBack(cid, 'collector', take) return false, 'daily_cap' end
        local removed = {}
        for _, item in ipairs(set.items) do
            if not RM.Bridge.RemoveItem(src, item, 1, nil, nil, 'civil_collector_set') then
                for _, it in ipairs(removed) do RM.Bridge.AddItem(src, it, 1, nil, nil, 'civil_collector_rollback') end
                V.CapGiveBack(cid, 'collector', take)
                return false, 'set_incomplete'
            end
            removed[#removed + 1] = item
        end
        if not V.GiveCash(src, value, 'civil_collector_set') then
            for _, it in ipairs(removed) do RM.Bridge.AddItem(src, it, 1, nil, nil, 'civil_collector_rollback') end
            V.CapGiveBack(cid, 'collector', take)
            return false, 'payout_failed'
        end
        V.Audit(src, 'collector_set', { set = setKey, value = value })
        RM.Notify(src, ('Sammlung "%s" fuer %s verkauft.'):format(set.label, V.Money(value)), 'success')
        return true, view(src, d)
    end)
end, { rate = 3, window = 10000 })

--- Uebergabe an rm_auctions. Erwartete Schnittstelle dort:
---   exports.rm_auctions:ConsignItem(src, item, count, startPrice, sourceResource) -> true, auctionId | false, Grund
--- rm_auctions entnimmt das Item selbst (atomar) - hier wird nichts entfernt.
V.Callback('consign', function(src, id, item, priceArg)
    local d, why = dealerAt(src, id)
    if not d then return false, why end
    if not K.Auction.Enabled or not RM.IsStarted('rm_auctions') then return false, 'auctions_unavailable' end
    if type(item) ~= 'string' or not K.Prices[item] then return false, 'not_collectible' end
    local price = RM.V.Int(priceArg, K.Auction.MinPrice, K.Auction.MaxPrice)
    if not price then return false, 'invalid_price' end
    if V.Count(src, item) < 1 then return false, 'item_missing' end
    if not RM.Cooldown(src, 'civil_consign', 10000) then return false, 'rate_limited' end
    local ok, res = RM.SafeExport('rm_auctions', 'ConsignItem', false, src, item, 1, price, RM.Resource)
    if not ok then return false, res or 'auction_failed' end
    V.Audit(src, 'collector_consign', { item = item, price = price, auction = res })
    RM.Notify(src, ('%s an das Auktionshaus uebergeben (Startpreis %s).'):format(V.ItemLabel(item), V.Money(price)), 'success')
    return true, view(src, d)
end, { rate = 3, window = 10000 })
