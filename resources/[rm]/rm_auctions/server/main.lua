--[[
    rm_auctions :: server/main.lua
    Auktionshaeuser: Einlieferung (Gegenstaende in Treuhand), schriftliche Auktionen mit Sniping-Schutz, Gebote mit Geld-Treuhand,
    Abrechnung (Provision, Auktionsabgabe), Abholung, Verfall und Neuversteigerung. Saal: server/live.lua, Haendler: server/merchants.lua.

    Anti-Exploit:
      - Jede Aktion an einer Theke oder im Saal (Distanz), Ratenbegrenzung und Abklingzeiten je Charakter.
      - Gebote: Geld wird VOR der Annahme eingezogen; die Annahme ist ein bedingtes UPDATE auf das bisherige Hoechstgebot
        (unter Sperre). Das ueberbotene Gebot wird genau einmal erstattet (held -> refunded).
      - Einliefernde koennen nicht auf eigene Lose bieten; Mitarbeitende des Hauses nicht im eigenen Saal.
      - Abrechnung in Schritten mit bedingten UPDATEs (open -> settling -> sold/unsold, seller_paid 0 -> 1): nie doppelt,
        ein Absturz dazwischen wird beim Neustart fortgesetzt.
      - Abholung: pickup_status pending -> done vor der Ausgabe, bei vollem Inventar zurueckgesetzt.
]]

Auction = { Ready = false, Live = {}, Labels = {} }
local A = Auction
local C = Config
local L = AuctionLogic
local RES = GetCurrentResourceName()

local HouseById = {}
for _, h in ipairs(C.Houses) do HouseById[h.id] = h end
A.HouseById = HouseById

function A.Now() return os.time() end
function A.Cid(src) return src and RM.GetCid(src) or nil end
function A.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function A.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function A.Audit(src, action, data, sev) RM.Audit(src, 'auctions', action, data, sev or 0) end
function A.Money(c) return RM.FormatMoney(c) end

function A.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not A.Ready then return false, 'not_ready' end
        if not A.Cid(src) then return false, 'not_loaded' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

function A.ItemLabel(name)
    if not A.Labels[name] then
        local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, name)
        A.Labels[name] = d and d.label or name
    end
    return A.Labels[name]
end

---------------------------------------------------------------------------
-- Job-Creator
---------------------------------------------------------------------------
function A.HasJob() return RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, C.Job) ~= nil end
function A.Has(src, cap)
    if not A.HasJob() then return false end
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { job = C.Job, coords = RM.GetCoords(src) }) == true
end
function A.Use(src, cap)
    if not A.HasJob() then return false, 'no_job' end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, { job = C.Job, coords = RM.GetCoords(src) })
end
function A.IsMember(src) return A.HasJob() and RM.SafeExport('rm_job_creator', 'IsMember', false, src, C.Job) == true end

---------------------------------------------------------------------------
-- Geld
---------------------------------------------------------------------------
--- Einziehen (Girokonto zuerst, sonst Bargeld). Rueckgabe: true, 'bank'|'cash' | false, Grund
function A.Charge(src, amount, reason)
    if C.Bid.UseBank and RM.IsStarted('rm_banking') then
        local ok, via = RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason)
        if ok then return true, via == 'bank' and 'bank' or 'cash' end
        return false, 'not_enough_money'
    end
    if RM.Bridge.RemoveMoney(src, amount, 'cash', reason) then return true, 'cash' end
    return false, 'not_enough_money'
end

--- Auszahlen an einen Charakter (auch offline)
function A.Pay(cid, amount, funds, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if funds == 'bank' and RM.IsStarted('rm_banking') then
        if RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    end
    local ok = RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason)
    if not ok then RM.Log('ERROR', 'rm_auctions: Auszahlung %s an %s fehlgeschlagen (%s)', A.Money(amount), tostring(cid), tostring(reason)) end
    return ok == true
end

--- Einnahmen des Hauses: Job-Kasse, ohne Job die Stadtkasse
function A.HouseIncome(house, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return end
    if A.HasJob() and RM.Jobs.AddJobFunds(C.Job, amount, reason) then return end
    local h = HouseById[house]
    RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, h and h.city or 'state', amount, reason)
end

---------------------------------------------------------------------------
-- Orte
---------------------------------------------------------------------------
function A.AtHouse(src, id, spot)
    local h = HouseById[RM.V.Key(id, 32) or '']
    if not h then return nil, 'invalid_house' end
    if spot == 'hall' then
        if not RM.IsNear(src, h.hall, h.hallRadius) then return nil, 'not_in_hall' end
    elseif not RM.IsNear(src, h.counter, C.Radius + 2.5) then
        return nil, 'not_at_counter'
    end
    return h
end

---------------------------------------------------------------------------
-- Lose
---------------------------------------------------------------------------
function A.Lot(id)
    id = math.tointeger(tonumber(id))
    if not id then return nil end
    return MySQL.single.await('SELECT * FROM rm_auction_lots WHERE id = ?', { id })
end

local STATUS = { queued = 'Wartet auf den Saal', open = 'Laeuft', settling = 'Wird abgerechnet', sold = 'Zugeschlagen', unsold = 'Nicht verkauft', cancelled = 'Zurueckgezogen' }

function A.LotView(r, cid, now)
    local items = {}
    for _, e in ipairs(RM.Cargo.Decode(r.items) or {}) do items[#items + 1] = { label = e.label or A.ItemLabel(e.name), count = e.count } end
    local h = HouseById[r.house]
    local high = L.Int(r.high_bid)
    return {
        id = L.Int(r.id), house = r.house, houseLabel = h and h.label or r.house, kind = r.kind, status = r.status, statusLabel = STATUS[r.status] or r.status,
        summary = r.summary, note = r.note ~= '' and r.note or nil, items = items, start = L.Int(r.start_price), hasReserve = L.Int(r.reserve_price) > 0,
        reserveMet = L.Int(r.reserve_price) == 0 or high >= L.Int(r.reserve_price), high = high, bids = L.Int(r.bid_count),
        minNext = L.MinNext(high, r.start_price, C.Bid), endsAt = L.Int(r.ends_at), extensions = L.Int(r.extensions),
        seller = r.seller_kind == 'npc' and 'Fahrender Haendler' or (r.seller_kind == 'house' and 'Auktionshaus' or 'Einlieferung'),
        mine = cid ~= nil and r.seller_cid == cid, leading = cid ~= nil and high > 0 and r.high_cid == cid,
        final = L.Int(r.final_price), pickup = r.pickup_status, pickupMine = cid ~= nil and r.pickup_cid == cid and r.pickup_status == 'pending',
        settledAt = L.Int(r.settled_at),
    }
end

function A.OpenCount(cid)
    return L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_auction_lots WHERE seller_cid = ? AND seller_kind = 'player' AND status IN ('queued','open','settling')", { cid }))
end

function A.Catalogue(cid, house)
    local now = A.Now()
    local rows
    if house then
        rows = MySQL.query.await("SELECT * FROM rm_auction_lots WHERE status = 'open' AND kind = 'timed' AND house = ? ORDER BY ends_at ASC LIMIT 60", { house })
    else
        rows = MySQL.query.await("SELECT * FROM rm_auction_lots WHERE status = 'open' AND kind = 'timed' ORDER BY ends_at ASC LIMIT 60")
    end
    local out = {}
    for _, r in ipairs(rows or {}) do out[#out + 1] = A.LotView(r, cid, now) end
    return out
end

function A.Mine(cid)
    local now = A.Now()
    local mine, pickups, bids = {}, {}, {}
    for _, r in ipairs(MySQL.query.await([[SELECT * FROM rm_auction_lots WHERE seller_cid = ? AND seller_kind = 'player'
        AND (status IN ('queued','open','settling') OR settled_at > ?) ORDER BY id DESC LIMIT 30]], { cid, now - 7 * 86400 }) or {}) do
        mine[#mine + 1] = A.LotView(r, cid, now)
    end
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_auction_lots WHERE pickup_cid = ? AND pickup_status = 'pending' ORDER BY settled_at ASC LIMIT 30", { cid }) or {}) do
        local v = A.LotView(r, cid, now)
        v.pickupUntil = L.Int(r.settled_at) + C.Pickup.Days * 86400
        pickups[#pickups + 1] = v
    end
    for _, b in ipairs(MySQL.query.await([[SELECT b.id, b.amount, b.funds, b.lot_id, l.summary, l.house, l.ends_at, l.kind FROM rm_auction_bids b
        JOIN rm_auction_lots l ON l.id = b.lot_id WHERE b.cid = ? AND b.status = 'held' ORDER BY b.id DESC LIMIT 30]], { cid }) or {}) do
        bids[#bids + 1] = { id = L.Int(b.id), amount = L.Int(b.amount), funds = b.funds, lot = L.Int(b.lot_id), summary = b.summary,
            houseLabel = HouseById[b.house] and HouseById[b.house].label or b.house, endsAt = L.Int(b.ends_at), kind = b.kind }
    end
    return mine, pickups, bids
end

--- Inventar fuer die Einlieferung (mit Hinweis, was nicht erlaubt ist)
function A.InventoryFor(src)
    local out = {}
    local inv = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, src)
    if type(inv) ~= 'table' then return out end
    for _, it in pairs(inv) do
        if type(it) == 'table' and math.tointeger(it.slot) and type(it.name) == 'string' and (tonumber(it.count) or 0) > 0 then
            local meta = type(it.metadata) == 'table' and it.metadata or nil
            local allowed = L.ItemAllowed(it.name, C.Consign) and RM.Cargo.Allowed(it.name)
            if allowed and meta and RM.IsStarted('rm_civil_licenses') and RM.SafeExport('rm_civil_licenses', 'IsBoundItem', false, meta) then allowed = false end
            out[#out + 1] = { slot = math.tointeger(it.slot), name = it.name, label = (meta and meta.label) or it.label or A.ItemLabel(it.name),
                count = math.tointeger(it.count) or 1, allowed = allowed }
        end
    end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out
end

function A.HouseView(src, h)
    local cid = A.Cid(src)
    local mine, pickups, bids = A.Mine(cid)
    local v = {
        house = h.id, label = h.label, now = A.Now(), lots = A.Catalogue(cid, nil), mine = mine, pickups = pickups, bids = bids,
        inventory = A.InventoryFor(src), staff = A.IsMember(src),
        can = { host = A.Has(src, 'auction.host'), hammer = A.Has(src, 'auction.hammer') },
        limits = { hours = C.Consign.Hours, defaultHours = C.Consign.DefaultHours, startMin = C.Consign.StartMin, startMax = C.Consign.StartMax,
            reserveMax = C.Consign.ReserveMax, maxStacks = C.Consign.MaxStacks, feeBp = C.Consign.FeeBp, feeMin = C.Consign.FeeMin, feeMax = C.Consign.FeeMax,
            commissionBp = C.Fees.CommissionBp, live = C.Live.Enabled, stepBp = C.Bid.StepBp, stepMin = C.Bid.StepMin, pickupDays = C.Pickup.Days },
        live = A.LivePublic and A.LivePublic(h.id) or nil,
        isHost = A.Live[h.id] ~= nil and A.Live[h.id].host == src,
    }
    if A.LiveQueue then v.queue = A.LiveQueue(h.id, cid) end
    return v
end

local function okView(src, h, label) return true, { view = A.HouseView(src, h), result = label and { label = label } or nil } end
A.OkView = okView

A.Callback('aHouse', function(src, id)
    local h = HouseById[RM.V.Key(id, 32) or '']
    if not h then return false, 'invalid_house' end
    if not RM.IsNear(src, h.counter, C.Radius + 2.5) and not RM.IsNear(src, h.hall, h.hallRadius) then return false, 'not_at_counter' end
    return true, A.HouseView(src, h)
end)

A.Callback('aCatalogue', function(src)
    local cid = A.Cid(src)
    local _, pickups, bids = A.Mine(cid)
    return true, { lots = A.Catalogue(cid, nil), pickups = pickups, bids = bids, now = A.Now() }
end)

---------------------------------------------------------------------------
-- Einlieferung
---------------------------------------------------------------------------
--- Pruefung vor dem Entnehmen (Name aus dem Slot, nicht vom Client)
local function checkPicks(src, picks)
    if type(picks) ~= 'table' or #picks == 0 then return false, 'nothing_selected' end
    local bySlot = {}
    for _, it in ipairs(A.InventoryFor(src)) do bySlot[it.slot] = it end
    for _, p in ipairs(picks) do
        local slot = type(p) == 'table' and RM.V.Int(p.slot, 1, 1000) or nil
        local it = slot and bySlot[slot]
        if not it then return false, 'invalid_slot' end
        if not it.allowed then return false, 'item_not_allowed' end
    end
    return true
end

function A.Summary(list)
    return (RM.Cargo.Summary(list, 3) or ''):sub(1, 250)
end

A.Callback('aConsign', function(src, id, picks, input)
    local h, err = A.AtHouse(src, id)
    if not h then return false, err end
    local cid = A.Cid(src)
    local v, why = L.ValidConsign(input, C.Consign, C.Live.Enabled)
    if not v then return false, why end
    if A.OpenCount(cid) >= C.Consign.MaxOpenPerCid then return false, 'too_many_lots' end
    local okP, whyP = checkPicks(src, picks)
    if not okP then return false, whyP end
    if not RM.Cooldown(src, 'auction_consign', C.Consign.CooldownMs) then return false, 'rate_limited' end
    local note = type(input) == 'table' and L.Clean(input.note, 150) or nil
    local fee = L.Fee(v.start, C.Consign)
    local okC, funds = A.Charge(src, fee, 'auction_fee')
    if not okC then return false, 'not_enough_money' end
    local okT, list = RM.Cargo.Take(src, picks, { maxStacks = C.Consign.MaxStacks, maxWeight = C.Consign.MaxWeight, reason = 'auction_consign' })
    if not okT then
        A.Pay(cid, fee, funds, 'auction_fee_refund')
        return false, list
    end
    for _, e in ipairs(list) do
        if not L.ItemAllowed(e.name, C.Consign) then
            RM.Cargo.Give(src, list, 'auction_consign_rollback')
            A.Pay(cid, fee, funds, 'auction_fee_refund')
            return false, 'item_not_allowed'
        end
    end
    local now = A.Now()
    local lotId = MySQL.insert.await([[INSERT INTO rm_auction_lots (house, kind, status, seller_kind, seller_cid, seller_name, items, summary, note,
        start_price, reserve_price, fee, hours, created_at, ends_at) VALUES (?, ?, ?, 'player', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
        h.id, v.kind, v.kind == 'live' and 'queued' or 'open', cid, A.Name(src), RM.Cargo.Encode(list), A.Summary(list), note or '',
        v.start, v.reserve, fee, v.hours, now, v.kind == 'live' and 0 or now + v.hours * 3600 })
    if not lotId then
        RM.Cargo.Give(src, list, 'auction_consign_rollback')
        A.Pay(cid, fee, funds, 'auction_fee_refund')
        return false, 'db_error'
    end
    A.HouseIncome(h.id, fee, 'auction_fee')
    A.Audit(src, 'consign', { lot = lotId, kind = v.kind, start = v.start, reserve = v.reserve, items = A.Summary(list) })
    return okView(src, h, v.kind == 'live' and ('Los #%d wartet auf die naechste Saal-Auktion.'):format(lotId)
        or ('Los #%d laeuft %d Stunden.'):format(lotId, v.hours))
end, { rate = 4, window = 15000 })

--- Zurueckziehen durch Einliefernde (nur ohne Gebote)
A.Callback('aCancel', function(src, id, lotId)
    local h, err = A.AtHouse(src, id)
    if not h then return false, err end
    local cid = A.Cid(src)
    lotId = RM.V.Int(lotId, 1)
    if not lotId then return false, 'invalid_lot' end
    return RM.WithLock('auction:lot:' .. lotId, function()
        local n = MySQL.update.await([[UPDATE rm_auction_lots SET status = 'cancelled', pickup_cid = seller_cid, pickup_status = 'pending', settled_at = ?
            WHERE id = ? AND seller_cid = ? AND seller_kind = 'player' AND bid_count = 0 AND status IN ('queued','open')]], { A.Now(), lotId, cid })
        if (n or 0) ~= 1 then return false, 'cannot_cancel' end
        A.Audit(src, 'cancel', { lot = lotId })
        return okView(src, h, 'Los zurueckgezogen. Ihr koennt es an der Theke abholen.')
    end)
end)

--- Zurueckziehen durch das Haus (z. B. Diebesgut): Gebote zurueck, Ware an die Einliefernden
A.Callback('aWithdraw', function(src, id, lotId, reason)
    local h, err = A.AtHouse(src, id)
    if not h then return false, err end
    lotId = RM.V.Int(lotId, 1)
    reason = L.Clean(reason, 120)
    if not lotId or not reason then return false, 'invalid_input' end
    local lot = A.Lot(lotId)
    if not lot or (lot.status ~= 'open' and lot.status ~= 'queued') then return false, 'invalid_lot' end
    if A.Live[lot.house] and A.Live[lot.house].lot and A.Live[lot.house].lot.id == lotId then return false, 'lot_on_stage' end
    local okU, whyU = A.Use(src, 'auction.hammer')
    if not okU then return false, whyU or 'no_capability' end
    return RM.WithLock('auction:lot:' .. lotId, function()
        local toSeller = lot.seller_kind == 'player'
        local n = MySQL.update.await([[UPDATE rm_auction_lots SET status = 'cancelled', note = ?, pickup_cid = ?, pickup_status = ?, settled_at = ?
            WHERE id = ? AND status IN ('queued','open')]], { ('Zurueckgezogen: ' .. reason):sub(1, 160), toSeller and lot.seller_cid or '',
            toSeller and 'pending' or 'none', A.Now(), lotId })
        if (n or 0) ~= 1 then return false, 'invalid_lot' end
        A.RefundAllHeld(lotId, nil, 'Los zurueckgezogen')
        A.Audit(src, 'withdraw', { lot = lotId, reason = reason }, 2)
        return okView(src, h, ('Los #%d zurueckgezogen.'):format(lotId))
    end)
end)

---------------------------------------------------------------------------
-- Gebote
---------------------------------------------------------------------------
function A.RefundBid(bidId, why)
    local b = MySQL.single.await('SELECT * FROM rm_auction_bids WHERE id = ?', { bidId })
    if not b or b.status ~= 'held' then return false end
    local n = MySQL.update.await("UPDATE rm_auction_bids SET status = 'refunded', settled_at = ? WHERE id = ? AND status = 'held'", { A.Now(), bidId })
    if (n or 0) ~= 1 then return false end
    A.Pay(b.cid, b.amount, b.funds, 'auction_refund:' .. tostring(b.lot_id))
    local s = A.SrcOf(b.cid)
    if s then RM.Notify(s, ('%s - Euer Gebot ueber %s ist zurueckgebucht.'):format(why or ('Los #' .. tostring(b.lot_id)), A.Money(b.amount)), 'info', 7000) end
    return true
end

function A.RefundAllHeld(lotId, exceptId, why)
    for _, b in ipairs(MySQL.query.await("SELECT id FROM rm_auction_bids WHERE lot_id = ? AND status = 'held'", { lotId }) or {}) do
        if L.Int(b.id) ~= L.Int(exceptId) then A.RefundBid(L.Int(b.id), why) end
    end
end

--- Gebot abgeben. ctx = { live = true, house = id } fuer den Saal. Rueckgabe: true, lot | false, Grund
function A.PlaceBid(src, lotId, amount, ctx)
    ctx = ctx or {}
    local cid = A.Cid(src)
    lotId, amount = RM.V.Int(lotId, 1), RM.V.Int(amount, 1, C.Bid.Max)
    if not lotId or not amount then return false, 'invalid_bid' end
    if not RM.Cooldown(src, 'auction_bid', C.Bid.CooldownMs) then return false, 'rate_limited' end
    return RM.WithLock('auction:lot:' .. lotId, function()
        local lot = A.Lot(lotId)
        local now = A.Now()
        if not lot or lot.status ~= 'open' then return false, 'lot_closed' end
        if ctx.live then
            if lot.kind ~= 'live' or lot.house ~= ctx.house then return false, 'lot_closed' end
        elseif lot.kind ~= 'timed' or L.Int(lot.ends_at) <= now then
            return false, 'lot_closed'
        end
        if lot.seller_cid == cid and lot.seller_kind == 'player' then return false, 'own_lot' end
        if ctx.live and A.IsMember(src) then return false, 'staff_cannot_bid' end
        if L.Int(lot.high_bid) > 0 and lot.high_cid == cid then return false, 'already_leading' end
        local min = L.MinNext(lot.high_bid, lot.start_price, C.Bid)
        if amount < min then return false, 'bid_too_low' end
        local okC, funds = A.Charge(src, amount, 'auction_bid:' .. lotId)
        if not okC then return false, 'not_enough_money' end
        local bidId = MySQL.insert.await("INSERT INTO rm_auction_bids (lot_id, cid, name, amount, funds, status, created_at) VALUES (?, ?, ?, ?, ?, 'held', ?)",
            { lotId, cid, A.Name(src), amount, funds, now })
        if not bidId then
            A.Pay(cid, amount, funds, 'auction_bid_rollback')
            return false, 'db_error'
        end
        local endsAt, ext = L.Int(lot.ends_at), L.Int(lot.extensions)
        if not ctx.live then endsAt, ext = L.Extend(endsAt, now, ext, C.Bid) end
        local prevId = lot.high_bid_id and L.Int(lot.high_bid_id) or nil
        local n = MySQL.update.await([[UPDATE rm_auction_lots SET high_bid = ?, high_bid_id = ?, high_cid = ?, high_name = ?, bid_count = bid_count + 1,
            ends_at = ?, extensions = ? WHERE id = ? AND status = 'open' AND high_bid = ? AND (high_bid_id <=> ?)]],
            { amount, bidId, cid, A.Name(src), endsAt, ext, lotId, L.Int(lot.high_bid), prevId })
        if (n or 0) ~= 1 then
            A.RefundBid(bidId, 'Gebot nicht angenommen')
            return false, 'outbid_race'
        end
        if prevId then A.RefundBid(prevId, ('Ueberboten bei Los #%d'):format(lotId)) end
        A.Audit(src, 'bid', { lot = lotId, amount = amount, funds = funds, extended = ext ~= L.Int(lot.extensions) })
        lot.high_bid, lot.high_bid_id, lot.high_cid, lot.high_name, lot.bid_count, lot.ends_at, lot.extensions =
            amount, bidId, cid, A.Name(src), L.Int(lot.bid_count) + 1, endsAt, ext
        return true, lot
    end)
end

A.Callback('aBid', function(src, id, lotId, amount)
    local h, err = A.AtHouse(src, id)
    if not h then return false, err end
    local ok, res = A.PlaceBid(src, lotId, amount, {})
    if not ok then return false, res end
    local extended = L.Int(res.extensions) > 0 and L.Int(res.ends_at) - A.Now() >= C.Bid.SnipeExtend - 5
    return okView(src, h, extended and 'Gebot angenommen - die Auktion wurde verlaengert.' or 'Gebot angenommen. Ihr fuehrt.')
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Abrechnung
---------------------------------------------------------------------------
--- Abschluss eines Loses, das bereits auf 'settling' steht. Wiederholbar (Absturz-Fortsetzung).
function A.Finish(lotId)
    local lot = A.Lot(lotId)
    if not lot or lot.status ~= 'settling' then return false end
    local now = A.Now()
    local outcome = L.Outcome(lot.high_bid, lot.reserve_price)
    local h = HouseById[lot.house]
    local city = h and h.city or 'state'
    if outcome == 'sold' and lot.high_bid_id then
        MySQL.update.await("UPDATE rm_auction_bids SET status = 'won', settled_at = ? WHERE id = ? AND status = 'held'", { now, lot.high_bid_id })
        A.RefundAllHeld(lotId, lot.high_bid_id, ('Los #%d'):format(lotId))
        local price = L.Int(lot.high_bid)
        local commission = L.Commission(price, C.Fees.CommissionBp)
        local paid = MySQL.update.await('UPDATE rm_auction_lots SET seller_paid = 1, final_price = ?, commission = ? WHERE id = ? AND seller_paid = 0',
            { price, commission, lotId })
        if (paid or 0) == 1 then
            local tax = 0
            if RM.IsStarted('rm_government') then tax = L.Int(RM.SafeExport('rm_government', 'ApplyTax', 0, city, C.Fees.TaxKind, price, 'auction:' .. lotId)) end
            if tax < 0 or tax + commission > price then tax = 0 end
            local net = L.Net(price, commission, tax)
            MySQL.update.await('UPDATE rm_auction_lots SET tax = ? WHERE id = ?', { tax, lotId })
            if lot.seller_kind == 'player' or lot.seller_kind == 'resource' then
                A.Pay(lot.seller_cid, net, C.Fees.PayoutToBank and 'bank' or 'cash', 'auction_sale:' .. lotId)
                local s = A.SrcOf(lot.seller_cid)
                if s then RM.Notify(s, ('Los #%d zugeschlagen fuer %s. Auszahlung %s (Provision %s, Abgabe %s).'):format(lotId, A.Money(price),
                    A.Money(net), A.Money(commission), A.Money(tax)), 'success', 9000) end
                A.HouseIncome(lot.house, commission, 'auction_commission')
            elseif lot.seller_kind == 'house' then
                A.HouseIncome(lot.house, net + commission, 'auction_relist')
            else
                A.HouseIncome(lot.house, commission, 'auction_commission')   -- Haendler-Raritaet: Erloes verlaesst die Wirtschaft
            end
        end
        MySQL.update.await([[UPDATE rm_auction_lots SET status = 'sold', pickup_cid = high_cid, pickup_status = 'pending', settled_at = ?
            WHERE id = ? AND status = 'settling']], { now, lotId })
        local w = A.SrcOf(lot.high_cid)
        if w then RM.Notify(w, ('Zuschlag! Los #%d (%s) gehoert Euch fuer %s. Abholung: %s.'):format(lotId, lot.summary, A.Money(price),
            h and h.label or lot.house), 'success', 10000) end
        A.Audit(nil, 'sold', { lot = lotId, price = price, commission = commission, buyer = lot.high_cid, seller = lot.seller_cid })
    else
        A.RefundAllHeld(lotId, nil, ('Los #%d nicht verkauft'):format(lotId))
        local back = lot.seller_kind == 'player' or lot.seller_kind == 'resource'
        MySQL.update.await([[UPDATE rm_auction_lots SET status = 'unsold', pickup_cid = ?, pickup_status = ?, settled_at = ?
            WHERE id = ? AND status = 'settling']], { back and lot.seller_cid or '', back and 'pending' or 'none', now, lotId })
        local s = back and A.SrcOf(lot.seller_cid)
        if s then RM.Notify(s, ('Los #%d wurde nicht verkauft%s. Abholung an der Theke.'):format(lotId,
            L.Int(lot.high_bid) > 0 and ' (Mindestpreis nicht erreicht)' or ''), 'info', 9000) end
        A.Audit(nil, 'unsold', { lot = lotId, high = L.Int(lot.high_bid) })
    end
    return true
end

--- Laufendes Los beenden (Zeitablauf oder Zuschlag im Saal)
function A.Settle(lotId, force)
    return RM.WithLock('auction:lot:' .. lotId, function()
        local n
        if force then
            n = MySQL.update.await("UPDATE rm_auction_lots SET status = 'settling' WHERE id = ? AND status = 'open'", { lotId })
        else
            n = MySQL.update.await("UPDATE rm_auction_lots SET status = 'settling' WHERE id = ? AND status = 'open' AND kind = 'timed' AND ends_at <= ?",
                { lotId, A.Now() })
        end
        if (n or 0) ~= 1 then return false end
        return A.Finish(lotId)
    end)
end

---------------------------------------------------------------------------
-- Abholung
---------------------------------------------------------------------------
A.Callback('aPickup', function(src, id, lotId)
    local h, err = A.AtHouse(src, id)
    if not h then return false, err end
    local cid = A.Cid(src)
    lotId = RM.V.Int(lotId, 1)
    if not lotId then return false, 'invalid_lot' end
    return RM.WithLock('auction:lot:' .. lotId, function()
        local lot = A.Lot(lotId)
        if not lot or lot.pickup_cid ~= cid or lot.pickup_status ~= 'pending' then return false, 'nothing_to_collect' end
        if lot.house ~= h.id then return false, 'wrong_house' end
        local list = RM.Cargo.Decode(lot.items)
        if not list then return false, 'db_error' end
        if not RM.Cargo.CanGive(src, list) then return false, 'inventory_full' end
        local n = MySQL.update.await("UPDATE rm_auction_lots SET pickup_status = 'done', pickup_at = ? WHERE id = ? AND pickup_cid = ? AND pickup_status = 'pending'",
            { A.Now(), lotId, cid })
        if (n or 0) ~= 1 then return false, 'nothing_to_collect' end
        if not RM.Cargo.Give(src, list, 'auction_pickup') then
            MySQL.update.await("UPDATE rm_auction_lots SET pickup_status = 'pending', pickup_at = 0 WHERE id = ? AND pickup_status = 'done'", { lotId })
            return false, 'inventory_full'
        end
        A.Audit(src, 'pickup', { lot = lotId, items = lot.summary })
        return okView(src, h, ('Abgeholt: %s'):format(lot.summary))
    end)
end)

---------------------------------------------------------------------------
-- Wartung: Ablauf, Fortsetzung, Saal-Warteschlange, Verfall
---------------------------------------------------------------------------
local function relist(lot)
    local list = RM.Cargo.Decode(lot.items)
    if not list then return end
    local base = math.max(L.Int(lot.final_price), L.Int(lot.start_price))
    local start = math.max(C.Consign.StartMin, base * C.Pickup.RelistStartBp // 10000)
    local now = A.Now()
    MySQL.insert.await([[INSERT IGNORE INTO rm_auction_lots (house, kind, status, seller_kind, seller_cid, seller_name, source_ref, items, summary, note,
        start_price, hours, created_at, ends_at) VALUES (?, 'timed', 'open', 'house', '', 'Auktionshaus', ?, ?, ?, ?, ?, ?, ?, ?)]], {
        lot.house, 'relist:' .. tostring(lot.id), lot.items, lot.summary, ('Nicht abgeholt (Los #%d)'):format(L.Int(lot.id)), start,
        C.Pickup.RelistHours, now, now + C.Pickup.RelistHours * 3600 })
end

function A.Maintain()
    local now = A.Now()
    for _, r in ipairs(MySQL.query.await("SELECT id FROM rm_auction_lots WHERE status = 'open' AND kind = 'timed' AND ends_at <= ? LIMIT 50", { now }) or {}) do
        A.Settle(L.Int(r.id), false)
    end
    for _, r in ipairs(MySQL.query.await("SELECT id FROM rm_auction_lots WHERE status = 'settling' LIMIT 20") or {}) do
        RM.WithLock('auction:lot:' .. L.Int(r.id), function() A.Finish(L.Int(r.id)) end)
    end
    for _, r in ipairs(MySQL.query.await("SELECT id, hours FROM rm_auction_lots WHERE status = 'queued' AND kind = 'live' AND created_at < ? LIMIT 20",
        { now - C.Live.QueueDays * 86400 }) or {}) do
        local n = MySQL.update.await("UPDATE rm_auction_lots SET kind = 'timed', status = 'open', ends_at = ? WHERE id = ? AND status = 'queued'",
            { now + L.Int(r.hours) * 3600, r.id })
        if (n or 0) == 1 then A.Audit(nil, 'live_to_timed', { lot = L.Int(r.id) }) end
    end
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_auction_lots WHERE pickup_status = 'pending' AND settled_at > 0 AND settled_at < ? LIMIT 20",
        { now - C.Pickup.Days * 86400 }) or {}) do
        RM.WithLock('auction:lot:' .. L.Int(r.id), function()
            local n = MySQL.update.await("UPDATE rm_auction_lots SET pickup_status = 'forfeit' WHERE id = ? AND pickup_status = 'pending'", { r.id })
            if (n or 0) == 1 then
                relist(r)
                A.Audit(nil, 'forfeit', { lot = L.Int(r.id), cid = r.pickup_cid })
            end
        end)
    end
end

---------------------------------------------------------------------------
-- Exports und Start
---------------------------------------------------------------------------
exports('IsReady', function() return A.Ready end)

--- Uebergabe aus anderen Modulen. Entnimmt das Item selbst. Rueckgabe: true, lotId | false, Grund
exports('ConsignItem', function(src, item, count, startPrice, sourceResource)
    local inv = GetInvokingResource()
    if not A.Ready then return false, 'not_ready' end
    if not inv or not C.Consign.External.Resources[inv] then return false, 'not_allowed' end
    src = RM.V.ServerId(src)
    local cid = src and A.Cid(src)
    if not cid then return false, 'not_loaded' end
    item = RM.V.Str(item, 64, '^[%w_]+$')
    count = RM.V.Int(count, 1, 100)
    startPrice = RM.V.Int(startPrice, C.Consign.StartMin, C.Consign.StartMax)
    if not item or not count or not startPrice then return false, 'invalid_args' end
    if not L.ItemAllowed(item, C.Consign) or not RM.Cargo.Allowed(item) then return false, 'item_not_allowed' end
    if A.OpenCount(cid) >= C.Consign.MaxOpenPerCid then return false, 'too_many_lots' end
    local h = HouseById[C.Consign.External.House] or C.Houses[1]
    if not RM.Bridge.RemoveItem(src, item, count, nil, nil, 'auction_consign_ext') then return false, 'item_missing' end
    local list = { { name = item, count = count, label = A.ItemLabel(item), weight = 0 } }
    local now = A.Now()
    local hours = C.Consign.External.Hours
    local lotId = MySQL.insert.await([[INSERT INTO rm_auction_lots (house, kind, status, seller_kind, seller_cid, seller_name, items, summary, note,
        start_price, hours, created_at, ends_at) VALUES (?, 'timed', 'open', 'resource', ?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
        h.id, cid, A.Name(src), RM.Cargo.Encode(list), A.Summary(list), ('Uebergabe: %s'):format(tostring(sourceResource or inv)):sub(1, 150),
        startPrice, hours, now, now + hours * 3600 })
    if not lotId then
        RM.Bridge.AddItem(src, item, count, nil, nil, 'auction_consign_ext_rollback')
        return false, 'db_error'
    end
    A.Audit(src, 'consign_external', { lot = lotId, item = item, count = count, start = startPrice, by = inv })
    return true, lotId
end)

exports('GetLot', function(id)
    local r = A.Ready and A.Lot(id)
    return r and A.LotView(r, nil, A.Now()) or nil
end)

exports('GetOpenLots', function(limit)
    if not A.Ready then return {} end
    local out = A.Catalogue(nil, nil)
    limit = RM.V.Int(limit, 1, 60) or 20
    while #out > limit do table.remove(out) end
    return out
end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_auctions.sql' }) then
        RM.Log('ERROR', 'rm_auctions: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    if A.RecoverLive then A.RecoverLive() end
    A.Ready = true
    if not A.HasJob() then RM.Log('WARN', 'rm_auctions: Job %s fehlt im Job-Creator - Saal-Auktionen und Zurueckziehen sind gesperrt.', C.Job) end
    while true do
        local ok, err = pcall(A.Maintain)
        if not ok then RM.Log('ERROR', 'rm_auctions: Wartung fehlgeschlagen: %s', tostring(err)) end
        Wait(30000)
    end
end)
