--[[
    rm_hunting_tanning :: server/trade.lua
    Gerberei (hunt.tan), Metzger (hunt.butcher), Pelzhaendler, Hehler, Wildhut (hunt.warden), Ansicht, Exports.

    Gewilderte Ware (Metadaten poached = true) nimmt kein ehrlicher Haendler; der Hehler zahlt mit Abschlag.
    Das Kennzeichen bleibt auch beim Gerben und Ausnehmen erhalten (Gerberei ist kein Waschgang).
    Haendlergeld wird neu geschoepft -> Tagesdeckel je Charakter (rm_hunt_daily) und Marktsaettigung je Haendler und Ware.
]]
local H = Hunt
local C = Config
local L = HuntLogic

local function now() return os.time() end
local function isPoached(it) return type(it.metadata) == 'table' and it.metadata.poached == true end

local function nearList(src, list, radius)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for _, s in ipairs(list) do
        if #(pos - s.coords) <= (radius or C.Trade.Radius) + 0.5 then return s end
    end
    return nil
end
function H.TanneryAt(src) return nearList(src, C.Tannery.Stations, C.Tannery.Radius) end
function H.TraderAt(src) return nearList(src, C.Traders, C.Trade.Radius) end
function H.FenceAt(src) return nearList(src, { C.Fence }, C.Trade.Radius) end
local function stationById(id)
    for _, s in ipairs(C.Tannery.Stations) do if s.id == id then return s end end
    return nil
end

--- Stapel gleicher Ware und gleichen Kennzeichens
local function stacksOf(src, item, poached)
    local out, n = {}, 0
    for _, it in ipairs(H.Items(src)) do
        if it.name == item and isPoached(it) == (poached == true) then
            out[#out + 1] = it
            n = n + L.Int(it.count)
        end
    end
    return out, n
end

--- Bis zu count Stueck aus passenden Stapeln entfernen -> entfernt (Liste) | nil
local function takeStacks(src, stacks, count, reason)
    local taken, left = {}, count
    for _, it in ipairs(stacks) do
        if left <= 0 then break end
        local n = math.min(left, L.Int(it.count))
        if n > 0 then
            if not RM.Bridge.RemoveItem(src, it.name, n, nil, it.slot, reason) then
                for _, t in ipairs(taken) do RM.Bridge.AddItem(src, t.item, t.count, t.meta, nil, reason .. '_rollback') end
                return nil
            end
            taken[#taken + 1] = { item = it.name, count = n, meta = it.metadata }
            left = left - n
        end
    end
    if left > 0 then
        for _, t in ipairs(taken) do RM.Bridge.AddItem(src, t.item, t.count, t.meta, nil, reason .. '_rollback') end
        return nil
    end
    return taken
end
local function giveBack(src, taken, reason)
    for _, t in ipairs(taken or {}) do RM.Bridge.AddItem(src, t.item, t.count, t.meta, nil, reason) end
end

---------------------------------------------------------------------------
-- Gerberei
---------------------------------------------------------------------------
local function tannable(name)
    if name == C.Tannery.Hide then return 'hide' end
    local _, tier = L.ParsePelt(name)
    return tier
end

function H.TanneryView(src, st)
    local cid = H.Cid(src)
    local t = now()
    local batches = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_hunt_tannery WHERE station = ? AND cid = ? AND status = 'curing' ORDER BY id", { st.id, cid }) or {}) do
        batches[#batches + 1] = { id = r.id, pelt = H.ItemLabel(r.pelt), count = L.Int(r.count), leather = L.Int(r.leather), quality = r.quality,
            poached = r.poached == 1 or r.poached == true, readyAt = L.Int(r.ready_at), ready = L.Int(r.ready_at) <= t }
    end
    local groups, idx = {}, {}
    for _, it in ipairs(H.Items(src)) do
        local tier = tannable(it.name)
        if tier then
            local k = it.name .. (isPoached(it) and '#p' or '')
            if not idx[k] then
                idx[k] = { item = it.name, label = H.ItemLabel(it.name), tier = tier, poached = isPoached(it), have = 0 }
                groups[#groups + 1] = idx[k]
            end
            idx[k].have = idx[k].have + L.Int(it.count)
        end
    end
    for _, g in ipairs(groups) do g.leatherEach = (L.TanYield(g.tier, 1, C.Tannery.Yield)) end
    table.sort(groups, function(a, b) return a.label < b.label end)
    local queue = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_hunt_tannery WHERE station = ? AND status = 'curing'", { st.id }))
    return { station = { id = st.id, label = st.label }, batches = batches, pelts = groups, salt = H.Count(src, C.Tannery.Salt),
        saltLabel = H.ItemLabel(C.Tannery.Salt), saltPer = C.Tannery.SaltPerPelt, minutes = C.Tannery.Minutes, maxBatch = C.Tannery.MaxBatch,
        queue = queue, maxQueue = C.Tannery.MaxQueue }
end

H.Callback('tanStart', function(src, item, count, poached)
    local st = H.TanneryAt(src)
    if not st then return false, 'not_at_tannery' end
    local tier = type(item) == 'string' and tannable(item)
    count = RM.V.Int(count, 1, C.Tannery.MaxBatch)
    if not tier or not count then return false, 'invalid_input' end
    poached = poached == true
    local okC, whyC = H.Has(src, C.Caps.Tan, { coords = st.coords })
    if not okC then return false, whyC or 'no_capability' end
    local stacks, have = stacksOf(src, item, poached)
    if have < count then return false, 'missing_pelts' end
    local salt = C.Tannery.SaltPerPelt * count
    if H.Count(src, C.Tannery.Salt) < salt then return false, 'missing_salt' end
    local okU, whyU = H.Use(src, C.Caps.Tan, { coords = st.coords })
    if not okU then return false, whyU end
    local okT, whyT = H.Timed(src, math.min(40, C.Tannery.Seconds * count), 'Felle einlegen', 'tan')
    if not okT then return false, whyT end
    local cid = H.Cid(src)
    return RM.WithLock('hunt_tan:' .. st.id, function()
        local queue = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_hunt_tannery WHERE station = ? AND status = 'curing'", { st.id }))
        if queue >= C.Tannery.MaxQueue then return false, 'tannery_full' end
        stacks = stacksOf(src, item, poached)
        local taken = takeStacks(src, stacks, count, 'hunt_tan')
        if not taken then return false, 'missing_pelts' end
        if not RM.Bridge.RemoveItem(src, C.Tannery.Salt, salt, nil, nil, 'hunt_tan_salt') then
            giveBack(src, taken, 'hunt_tan_rollback')
            return false, 'missing_salt'
        end
        local leather, quality = L.TanYield(tier, count, C.Tannery.Yield)
        local t = now()
        local id = MySQL.insert.await([[INSERT INTO rm_hunt_tannery (station, cid, pelt, tier, count, leather, quality, poached, status, created_at, ready_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'curing', ?, ?)]], { st.id, cid, item, tier, count, leather, quality, poached and 1 or 0, t, t + C.Tannery.Minutes * 60 })
        if not id then
            giveBack(src, taken, 'hunt_tan_rollback')
            RM.Bridge.AddItem(src, C.Tannery.Salt, salt, nil, nil, 'hunt_tan_rollback')
            return false, 'db_error'
        end
        H.Audit(src, 'tan_start', { id = id, item = item, count = count, leather = leather, poached = poached })
        return true, { view = H.View(src), result = { label = ('%dx %s eingelegt - %d Leder in %d Min.'):format(count, H.ItemLabel(item), leather, C.Tannery.Minutes) } }
    end)
end, { rate = 3, window = 10000 })

H.Callback('tanCollect', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local st = H.TanneryAt(src)
    if not st then return false, 'not_at_tannery' end
    local cid = H.Cid(src)
    return RM.WithLock('hunt_tanid:' .. id, function()
        local r = MySQL.single.await('SELECT * FROM rm_hunt_tannery WHERE id = ?', { id })
        if not r or r.cid ~= cid or r.station ~= st.id then return false, 'unknown_batch' end
        if r.status ~= 'curing' then return false, 'already_collected' end
        if L.Int(r.ready_at) > now() then return false, 'not_cured' end
        local poached = r.poached == 1 or r.poached == true
        local meta = { quality = r.quality, poached = poached or nil }
        local n = L.Int(r.leather)
        if not RM.Bridge.CanCarryItem(src, C.Tannery.Leather, n) then return false, 'cannot_carry' end
        local u = MySQL.update.await("UPDATE rm_hunt_tannery SET status = 'collected' WHERE id = ? AND status = 'curing'", { id })
        if u ~= 1 then return false, 'already_collected' end
        if not RM.Bridge.AddItem(src, C.Tannery.Leather, n, meta, nil, 'hunt_tan_collect') then
            MySQL.update.await("UPDATE rm_hunt_tannery SET status = 'curing' WHERE id = ? AND status = 'collected'", { id })
            return false, 'cannot_carry'
        end
        H.Audit(src, 'tan_collect', { id = id, leather = n })
        return true, { view = H.View(src), result = { label = ('%dx %s abgeholt'):format(n, H.ItemLabel(C.Tannery.Leather)) } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Metzger
---------------------------------------------------------------------------
function H.ButcherView(src)
    local groups, idx = {}, {}
    for _, it in ipairs(H.Items(src)) do
        local out = C.Butcher.Carcasses[it.name]
        if out then
            local k = it.name .. (isPoached(it) and '#p' or '')
            if not idx[k] then
                local yields = {}
                for _, o in ipairs(out) do yields[#yields + 1] = ('%dx %s'):format(o.count, H.ItemLabel(o.item)) end
                idx[k] = { item = it.name, label = H.ItemLabel(it.name), poached = isPoached(it), have = 0, yields = table.concat(yields, ', ') }
                groups[#groups + 1] = idx[k]
            end
            idx[k].have = idx[k].have + L.Int(it.count)
        end
    end
    table.sort(groups, function(a, b) return a.label < b.label end)
    return { list = groups, max = 10 }
end

H.Callback('butcher', function(src, item, poached)
    local st = H.TanneryAt(src) or H.TraderAt(src)
    if not st then return false, 'not_at_tannery' end
    local out = type(item) == 'string' and C.Butcher.Carcasses[item]
    if not out then return false, 'invalid_input' end
    poached = poached == true
    local okC, whyC = H.Has(src, C.Caps.Butcher, { coords = st.coords })
    if not okC then return false, whyC or 'no_capability' end
    local _, have = stacksOf(src, item, poached)
    local n = math.min(10, have)
    if n < 1 then return false, 'missing_goods' end
    local okU, whyU = H.Use(src, C.Caps.Butcher, { coords = st.coords })
    if not okU then return false, whyU end
    local okT, whyT = H.Timed(src, math.min(40, C.Butcher.Seconds * n), ('%s ausnehmen'):format(H.ItemLabel(item)), 'skin')
    if not okT then return false, whyT end
    return RM.WithLock('hunt_butcher:' .. H.Cid(src), function()
        local stacks, have2 = stacksOf(src, item, poached)
        n = math.min(n, have2)
        if n < 1 then return false, 'missing_goods' end
        local meta = poached and { poached = true } or nil
        local give = {}
        for _, o in ipairs(out) do give[#give + 1] = { item = o.item, count = o.count * n, meta = meta } end
        local taken = takeStacks(src, stacks, n, 'hunt_butcher')
        if not taken then return false, 'missing_goods' end
        if not H.GiveAll(src, give, 'hunt_butcher') then
            giveBack(src, taken, 'hunt_butcher_rollback')
            return false, 'cannot_carry'
        end
        H.Audit(src, 'butcher', { item = item, count = n, poached = poached })
        return true, { view = H.View(src), result = { label = ('%dx %s ausgenommen'):format(n, H.ItemLabel(item)) } }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Handel (Pelzhaendler / Hehler)
---------------------------------------------------------------------------
local function soldToday(cid, kind)
    return L.Int(MySQL.scalar.await('SELECT sold FROM rm_hunt_daily WHERE cid = ? AND day = ? AND kind = ?', { cid, L.DayKey(now()), kind }))
end

local function marketUnits(trader, good)
    local r = MySQL.single.await('SELECT units, updated_at FROM rm_hunt_market WHERE trader = ? AND good = ?', { trader, good })
    if not r then return 0 end
    return L.Decay(r.units, L.Int(r.updated_at), now(), C.Trade.Saturation.HalfLifeHours)
end

local function addUnits(trader, good, n)
    local cur = marketUnits(trader, good)
    MySQL.insert.await('INSERT INTO rm_hunt_market (trader, good, units, updated_at) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE units = VALUES(units), updated_at = VALUES(updated_at)',
        { trader, good, cur + n, now() })
end

--- Stueckpreis einer Ware bei einem Haendler -> Preis, Saettigungs-Schluessel | nil
local function unitPrice(trader, name, fence, where)
    local kind, a, tier = L.TradeKey(name, C.Trade)
    if not kind then return nil end
    local base, qf, good
    if kind == 'pelt' then
        base, qf, good = C.Trade.Pelts[a], C.Trade.QualityFactor[tier] or 1.0, a
    else
        base, qf, good = C.Trade.Items[a], 1.0, a
    end
    local sat = L.SatFactor(marketUnits(trader.id, good), C.Trade.Saturation)
    return L.UnitPrice(base, qf, H.PriceFactor(name, where), sat, fence and C.Fence.Factor or 1.0), good
end

function H.TradeView(src, trader, fence)
    local kind = fence and 'fence' or 'trade'
    local cap = fence and C.Fence.DailyCap or C.Trade.DailyCap
    local groups, idx = {}, {}
    for _, it in ipairs(H.Items(src)) do
        if L.TradeKey(it.name, C.Trade) then
            local p = isPoached(it)
            local k = it.name .. (p and '#p' or '')
            if not idx[k] then
                local unit = unitPrice(trader, it.name, fence, trader.coords) or 0
                idx[k] = { item = it.name, label = H.ItemLabel(it.name), poached = p, have = 0, unit = unit, accepted = p == (fence == true) }
                groups[#groups + 1] = idx[k]
            end
            idx[k].have = idx[k].have + L.Int(it.count)
        end
    end
    table.sort(groups, function(a, b)
        if a.accepted ~= b.accepted then return a.accepted end
        return a.label < b.label
    end)
    return { trader = { id = trader.id, label = trader.label }, fence = fence == true, list = groups,
        left = math.max(0, cap - soldToday(H.Cid(src), kind)), cap = cap }
end

H.Callback('sell', function(src, item, all)
    local fence = false
    local trader = H.TraderAt(src)
    if not trader then
        trader = H.FenceAt(src)
        fence = trader ~= nil
    end
    if not trader then return false, 'not_at_trader' end
    if type(item) ~= 'string' or not L.TradeKey(item, C.Trade) then return false, 'not_bought' end
    local cid = H.Cid(src)
    local kind = fence and 'fence' or 'trade'
    local cap = fence and C.Fence.DailyCap or C.Trade.DailyCap
    return RM.WithLock('hunt_sell:' .. cid, function()
        local left = math.max(0, cap - soldToday(cid, kind))
        if left <= 0 then return false, 'daily_cap' end
        local stacks, have = stacksOf(src, item, fence)
        if have < 1 then return false, fence and 'fence_only_poached' or 'missing_goods' end
        local unit, good = unitPrice(trader, item, fence, trader.coords)
        if not unit or unit <= 0 then return false, 'not_bought' end
        local want = all == false and 1 or have
        local n = L.CapCount(unit, math.min(want, have), 0, left)
        if n < 1 then return false, 'daily_cap' end
        local taken = takeStacks(src, stacks, n, 'hunt_sell')
        if not taken then return false, 'missing_goods' end
        local total = unit * n
        if not RM.Bridge.AddMoney(src, total, 'cash', fence and 'hunt_fence' or 'hunt_trade') then
            giveBack(src, taken, 'hunt_sell_rollback')
            return false, 'payout_failed'
        end
        MySQL.insert.await('INSERT INTO rm_hunt_daily (cid, day, kind, sold) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE sold = sold + VALUES(sold)',
            { cid, L.DayKey(now()), kind, total })
        addUnits(trader.id, good, n)
        H.Audit(src, fence and 'fence_sell' or 'trade_sell', { trader = trader.id, item = item, count = n, total = total }, fence and 1 or 0)
        return true, { view = H.View(src), result = { label = ('%dx %s verkauft'):format(n, H.ItemLabel(item)), amount = total } }
    end)
end, { rate = 5, window = 10000 })

---------------------------------------------------------------------------
-- Wildhut (hunt.warden)
---------------------------------------------------------------------------
local function huntingGood(name)
    if type(name) ~= 'string' then return false end
    return name:sub(1, 5) == 'pelt_' or name:sub(1, 8) == 'carcass_' or name:sub(1, 5) == 'meat_' or name:sub(1, 7) == 'animal_'
        or name:sub(1, 8) == 'feather_' or name == C.Tannery.Leather
end

H.Callback('wardenNearby', function(src)
    if not H.Has(src, C.Caps.Warden, {}) then return false, 'no_capability' end
    local out = {}
    for _, id in ipairs(RM.GetPlayersInRadius(RM.GetCoords(src), C.Warden.Radius, src)) do
        if RM.IsPlayerLoaded(id) then out[#out + 1] = { id = id, name = H.Name(id) } end
    end
    return true, out
end, { rate = 4, window = 10000 })

H.Callback('inspect', function(src, target)
    target = RM.V.ServerId(target)
    if not target or target == src then return false, 'invalid_input' end
    if not RM.ArePlayersNear(src, target, C.Warden.Radius + 0.5) then return false, 'target_too_far' end
    local ctx = { coords = RM.GetCoords(src), target = target }
    local okU, whyU = H.Use(src, C.Caps.Warden, ctx)
    if not okU then return false, whyU end
    local goods = {}
    for _, it in ipairs(H.Items(target)) do
        if huntingGood(it.name) then
            goods[#goods + 1] = { slot = it.slot, item = it.name, label = H.ItemLabel(it.name), count = L.Int(it.count), poached = isPoached(it) }
        end
    end
    RM.Notify(target, ('%s (Wildhut) prueft Eure Jagdbeute.'):format(H.Name(src)), 'info', 7000)
    H.Audit(src, 'warden_inspect', { target = H.Cid(target), goods = #goods })
    return true, { target = { id = target, name = H.Name(target) }, licensed = H.Licensed(target), goods = goods, fine = C.Poaching.Fine }
end, { rate = 4, window = 10000 })

H.Callback('confiscate', function(src, target, slot)
    target = RM.V.ServerId(target)
    slot = RM.V.Int(slot, 1, 500)
    if not target or not slot or target == src then return false, 'invalid_input' end
    if not RM.ArePlayersNear(src, target, C.Warden.Radius + 0.5) then return false, 'target_too_far' end
    local okC, whyC = H.Has(src, C.Caps.Warden, { coords = RM.GetCoords(src), target = target })
    if not okC then return false, whyC or 'no_capability' end
    return RM.WithLock('hunt_inv:' .. target, function()
        local it
        for _, x in ipairs(H.Items(target)) do if x.slot == slot then it = x break end end
        if not it or not huntingGood(it.name) then return false, 'item_changed' end
        if not isPoached(it) then return false, 'not_poached' end
        local n = L.Int(it.count)
        if not RM.Bridge.RemoveItem(target, it.name, n, nil, slot, 'hunt_confiscate') then return false, 'item_changed' end
        local tcid = H.Cid(target)
        if RM.IsStarted('rm_law') then
            RM.SafeExport('rm_law', 'AddRecord', false, tcid, 'poaching', ('Gewilderte Ware eingezogen: %dx %s'):format(n, H.ItemLabel(it.name)),
                { item = it.name, count = n, warden = H.Cid(src) }, 'hunt_warden')
        end
        H.Audit(src, 'warden_confiscate', { target = tcid, item = it.name, count = n }, 1)
        RM.Notify(target, ('Eingezogen: %dx %s (gewildert).'):format(n, H.ItemLabel(it.name)), 'warning', 8000)
        return true, { result = { label = ('%dx %s eingezogen'):format(n, H.ItemLabel(it.name)) } }
    end)
end, { rate = 6, window = 10000 })

H.Callback('wardenTraps', function(src)
    if not H.Has(src, C.Caps.Warden, {}) then return false, 'no_capability' end
    local pos = RM.GetCoords(src)
    if not pos then return false, 'not_loaded' end
    local d = C.Warden.TrapRadius
    local cid = H.Cid(src)
    local out = {}
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rm_hunt_traps WHERE x BETWEEN ? AND ? AND y BETWEEN ? AND ? LIMIT 30', { pos.x - d, pos.x + d, pos.y - d, pos.y + d }) or {}) do
        if r.cid ~= cid then
            local c = vector3(r.x, r.y, r.z)
            local dist = #(pos - c)
            if dist <= d then
                local k = C.Traps.Kinds[r.kind] or {}
                out[#out + 1] = { id = r.id, label = k.label or r.kind, dist = math.floor(dist), x = r.x, y = r.y, z = r.z, inTown = L.InZone(c, C.Traps.Towns) }
            end
        end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    return true, out
end, { rate = 4, window = 10000 })

H.Callback('wardenRemoveTrap', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local r = MySQL.single.await('SELECT * FROM rm_hunt_traps WHERE id = ?', { id })
    if not r then return false, 'unknown_trap' end
    local pos = RM.GetCoords(src)
    if not pos or #(pos - vector3(r.x, r.y, r.z)) > 4.0 then return false, 'too_far' end
    local okU, whyU = H.Use(src, C.Caps.Warden, { coords = pos })
    if not okU then return false, whyU end
    local n = MySQL.update.await('DELETE FROM rm_hunt_traps WHERE id = ?', { id })
    if n ~= 1 then return false, 'unknown_trap' end
    H.Audit(src, 'warden_remove_trap', { id = id, owner = r.cid }, 1)
    local o = H.SrcOf(r.cid)
    if o then RM.Notify(o, 'Eine Eurer Fallen wurde von der Wildhut eingezogen.', 'warning', 9000) end
    return true, { result = { label = 'Falle eingezogen' } }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function H.View(src)
    local v = { journal = H.Journal(src) }
    local tan = H.TanneryAt(src)
    if tan then
        v.place = { kind = 'tannery', label = tan.label }
        if H.Has(src, C.Caps.Tan, { coords = tan.coords }) then v.tannery = H.TanneryView(src, tan) end
    end
    local trader = H.TraderAt(src)
    if trader then
        v.place = { kind = 'trader', label = trader.label }
        v.trade = H.TradeView(src, trader, false)
    else
        local fence = H.FenceAt(src)
        if fence then
            v.place = { kind = 'fence', label = fence.label }
            v.trade = H.TradeView(src, fence, true)
        end
    end
    local bst = tan or trader
    if bst and H.Has(src, C.Caps.Butcher, { coords = bst.coords }) then v.butcher = H.ButcherView(src) end
    v.warden = H.Has(src, C.Caps.Warden, {})
    return v
end

H.Callback('view', function(src)
    return true, H.View(src)
end, { rate = 8, window = 10000 })

-- Reife Gruben melden (alle 5 Minuten, nur Besitzer online)
CreateThread(function()
    while not H.Ready do Wait(1000) end
    local last = now()
    while true do
        Wait(300000)
        local t = now()
        local ok, err = pcall(function()
            for _, r in ipairs(MySQL.query.await("SELECT id, cid, station FROM rm_hunt_tannery WHERE status = 'curing' AND ready_at > ? AND ready_at <= ?", { last, t }) or {}) do
                local s = H.SrcOf(r.cid)
                local st = stationById(r.station)
                if s then RM.Notify(s, ('Euer Leder in der %s ist fertig gegerbt.'):format(st and st.label or 'Gerberei'), 'success', 8000) end
            end
        end)
        if not ok then RM.Log('ERROR', 'rm_hunting_tanning Gerberei: %s', tostring(err)) end
        last = t
    end
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- Jaegerstufe -> level, xp
exports('GetHunterLevel', function(cid)
    if not H.Ready or type(cid) ~= 'string' then return 1, 0 end
    local xp = H.GetXp(cid)
    return L.Level(xp, C.Levels), xp
end)
--- Heute erlegte Tiere einer Art (Quote)
exports('GetTakenToday', function(cid, animal)
    if not H.Ready or type(cid) ~= 'string' or not C.Animals[animal] then return 0 end
    return H.Taken(cid, animal)
end)
--- Ist ein Inventar-Eintrag gewildert? (Metadaten)
exports('IsPoached', function(metadata) return type(metadata) == 'table' and metadata.poached == true end)
exports('IsReady', function() return H.Ready end)
