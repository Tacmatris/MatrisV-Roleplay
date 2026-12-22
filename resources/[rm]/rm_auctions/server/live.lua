--[[
    rm_auctions :: server/live.lua
    Saal-Auktion: Auktionator (auction.host, im Dienst) eroeffnet den Saal, ruft wartende Saal-Lose auf, "Zum Ersten/Zweiten" erst
    nach Ruhe seit dem letzten Gebot, Zuschlag mit auction.hammer (Quote). Bieten nur im Saal, nicht durch Mitarbeitende des Hauses.
    Saal-Zustand liegt im Speicher und wird per GlobalState nur bei Aenderung verteilt. Verlaesst der Auktionator den Saal oder
    laeuft ein Los zu lange, geht das Los zurueck in die Warteschlange und alle Gebote werden erstattet.
]]

local A = Auction
local C = Config
local L = AuctionLogic

local function publish()
    local out = {}
    for house, s in pairs(A.Live) do
        out[house] = A.LivePublic(house)
    end
    GlobalState.rm_auction_live = out
end

function A.LivePublic(house)
    local s = A.Live[house]
    if not s then return nil end
    local v = { host = s.hostName, openedAt = s.openedAt }
    if s.lot then
        v.lot = { id = s.lot.id, summary = s.lot.summary, start = s.lot.start, high = s.lot.high, bids = s.lot.bids, calls = s.lot.calls,
            minNext = L.MinNext(s.lot.high, s.lot.start, C.Bid), hasReserve = s.lot.reserve > 0, reserveMet = s.lot.high >= s.lot.reserve,
            items = s.lot.items, note = s.lot.note }
    end
    return v
end

function A.LiveQueue(house, cid)
    local out = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_auction_lots WHERE house = ? AND kind = 'live' AND status = 'queued' ORDER BY id ASC LIMIT 30", { house }) or {}) do
        out[#out + 1] = A.LotView(r, cid, A.Now())
    end
    return out
end

local function hallPlayers(h)
    return RM.GetPlayersInRadius(h.hall, h.hallRadius + 5.0, nil) or {}
end

local function announce(h, text, kind)
    for _, id in ipairs(hallPlayers(h)) do RM.Notify(id, text, kind or 'info', 6000) end
end

local function isHost(src, house)
    local s = A.Live[house]
    return s ~= nil and s.host == src
end

--- Los vom Podium nehmen: zurueck in die Warteschlange, Gebote erstatten
function A.LiveAbortLot(house, why)
    local s = A.Live[house]
    if not s or not s.lot then return end
    local id = s.lot.id
    s.lot = nil
    RM.WithLock('auction:lot:' .. id, function()
        local n = MySQL.update.await([[UPDATE rm_auction_lots SET status = 'queued', high_bid = 0, high_bid_id = NULL, high_cid = '', high_name = '',
            bid_count = 0 WHERE id = ? AND status = 'open' AND kind = 'live']], { id })
        if (n or 0) == 1 then A.RefundAllHeld(id, nil, ('Saal-Los #%d unterbrochen'):format(id)) end
    end)
    A.Audit(nil, 'live_abort_lot', { lot = id, house = house, why = why })
end

function A.LiveClose(house, why)
    local s = A.Live[house]
    if not s then return end
    A.LiveAbortLot(house, why)
    A.Live[house] = nil
    publish()
    local h = A.HouseById[house]
    if h then announce(h, ('%s: Die Saal-Auktion ist beendet.'):format(h.label)) end
    A.Audit(nil, 'live_close', { house = house, why = why })
end

--- Nach Neustart: offene Saal-Lose zurueck in die Warteschlange (Gebote erstatten)
function A.RecoverLive()
    for _, r in ipairs(MySQL.query.await("SELECT id FROM rm_auction_lots WHERE kind = 'live' AND status = 'open'") or {}) do
        local n = MySQL.update.await([[UPDATE rm_auction_lots SET status = 'queued', high_bid = 0, high_bid_id = NULL, high_cid = '', high_name = '',
            bid_count = 0 WHERE id = ? AND status = 'open']], { r.id })
        if (n or 0) == 1 then A.RefundAllHeld(L.Int(r.id), nil, 'Saal-Auktion unterbrochen') end
    end
    GlobalState.rm_auction_live = {}
end

---------------------------------------------------------------------------
-- Callbacks (Auktionator)
---------------------------------------------------------------------------
A.Callback('lOpen', function(src, id)
    local h, err = A.AtHouse(src, id, 'hall')
    if not h then return false, err end
    if not C.Live.Enabled then return false, 'live_disabled' end
    if A.Live[h.id] then return false, 'session_running' end
    if not A.Has(src, 'auction.host') then return false, 'no_capability' end
    for _, s in pairs(A.Live) do if s.host == src then return false, 'already_hosting' end end
    A.Live[h.id] = { host = src, hostCid = A.Cid(src), hostName = A.Name(src), openedAt = A.Now() }
    publish()
    announce(h, ('%s: Die Saal-Auktion ist eroeffnet. Auktionator: %s.'):format(h.label, A.Name(src)), 'success')
    A.Audit(src, 'live_open', { house = h.id })
    return A.OkView(src, h, 'Saal eroeffnet.')
end)

A.Callback('lClose', function(src, id)
    local h, err = A.AtHouse(src, id, 'hall')
    if not h then return false, err end
    if not A.Live[h.id] then return false, 'no_session' end
    if not isHost(src, h.id) and not A.Has(src, 'auction.hammer') then return false, 'not_host' end
    A.LiveClose(h.id, 'closed')
    return A.OkView(src, h, 'Saal geschlossen.')
end)

A.Callback('lPresent', function(src, id, lotId)
    local h, err = A.AtHouse(src, id, 'hall')
    if not h then return false, err end
    local s = A.Live[h.id]
    if not s then return false, 'no_session' end
    if not isHost(src, h.id) then return false, 'not_host' end
    if not A.Has(src, 'auction.host') then return false, 'no_capability' end
    if s.lot then return false, 'lot_on_stage' end
    lotId = RM.V.Int(lotId, 1)
    if not lotId then return false, 'invalid_lot' end
    local lot = A.Lot(lotId)
    if not lot or lot.house ~= h.id or lot.kind ~= 'live' or lot.status ~= 'queued' then return false, 'invalid_lot' end
    if lot.seller_cid == s.hostCid then return false, 'own_lot' end
    local n = MySQL.update.await("UPDATE rm_auction_lots SET status = 'open', ends_at = 0 WHERE id = ? AND status = 'queued' AND kind = 'live' AND house = ?",
        { lotId, h.id })
    if (n or 0) ~= 1 then return false, 'invalid_lot' end
    local view = A.LotView(lot, nil, A.Now())
    s.lot = { id = lotId, summary = lot.summary, start = L.Int(lot.start_price), reserve = L.Int(lot.reserve_price), high = 0, bids = 0, calls = 0,
        lastAt = A.Now(), presentedAt = A.Now(), items = view.items, note = view.note }
    publish()
    announce(h, ('Los #%d: %s - Ausruf %s.'):format(lotId, lot.summary, A.Money(lot.start_price)))
    A.Audit(src, 'live_present', { lot = lotId })
    return A.OkView(src, h, ('Los #%d aufgerufen.'):format(lotId))
end)

A.Callback('lCall', function(src, id)
    local h, err = A.AtHouse(src, id, 'hall')
    if not h then return false, err end
    local s = A.Live[h.id]
    if not s or not s.lot then return false, 'no_lot' end
    if not isHost(src, h.id) then return false, 'not_host' end
    local ok, why = L.CanCall(s.lot, A.Now(), C.Live)
    if not ok then return false, why end
    s.lot.calls = s.lot.calls + 1
    s.lot.lastAt = A.Now()
    publish()
    announce(h, ('%s - %s, zum %s!'):format(s.lot.summary, A.Money(s.lot.high), s.lot.calls == 1 and 'Ersten' or 'Zweiten'))
    return A.OkView(src, h, nil)
end, { rate = 6, window = 10000 })

A.Callback('lHammer', function(src, id)
    local h, err = A.AtHouse(src, id, 'hall')
    if not h then return false, err end
    local s = A.Live[h.id]
    if not s or not s.lot then return false, 'no_lot' end
    if not isHost(src, h.id) then return false, 'not_host' end
    local ok, why = L.CanHammer(s.lot, A.Now(), C.Live)
    if not ok then return false, why end
    local lot = s.lot
    if lot.bids > 0 then
        local okU, whyU = A.Use(src, 'auction.hammer')
        if not okU then return false, whyU or 'no_capability' end
    end
    s.lot = nil
    local settled = A.Settle(lot.id, true)
    publish()
    if not settled then
        A.Audit(src, 'live_hammer_failed', { lot = lot.id }, 2)
        return false, 'settle_failed'
    end
    local final = A.Lot(lot.id)
    if final and final.status == 'sold' then
        announce(h, ('Zum Dritten - verkauft! Los #%d fuer %s.'):format(lot.id, A.Money(final.final_price)), 'success')
    elseif lot.bids > 0 then
        announce(h, ('Los #%d: Mindestpreis nicht erreicht - zurueck an die Einlieferung.'):format(lot.id))
    else
        announce(h, ('Los #%d ohne Gebot - zurueck an die Einlieferung.'):format(lot.id))
    end
    A.Audit(src, 'live_hammer', { lot = lot.id, price = final and final.final_price or 0, bids = lot.bids }, 1)
    return A.OkView(src, h, (final and final.status == 'sold') and 'Zugeschlagen.' or 'Nicht verkauft - zurueck an die Einlieferung.')
end)

A.Callback('lPass', function(src, id)
    local h, err = A.AtHouse(src, id, 'hall')
    if not h then return false, err end
    local s = A.Live[h.id]
    if not s or not s.lot then return false, 'no_lot' end
    if not isHost(src, h.id) then return false, 'not_host' end
    local lotId = s.lot.id
    A.LiveAbortLot(h.id, 'passed')
    publish()
    announce(h, ('Los #%d wird zurueckgestellt.'):format(lotId))
    return A.OkView(src, h, 'Los zurueckgestellt.')
end)

---------------------------------------------------------------------------
-- Bieten im Saal
---------------------------------------------------------------------------
A.Callback('lBid', function(src, id, amount)
    local h, err = A.AtHouse(src, id, 'hall')
    if not h then return false, err end
    local s = A.Live[h.id]
    if not s or not s.lot then return false, 'no_lot' end
    if src == s.host then return false, 'staff_cannot_bid' end
    local lotId = s.lot.id
    local ok, res = A.PlaceBid(src, lotId, amount, { live = true, house = h.id })
    if not ok then return false, res end
    s = A.Live[h.id]
    if s and s.lot and s.lot.id == lotId then
        s.lot.high, s.lot.bids, s.lot.calls, s.lot.lastAt = L.Int(res.high_bid), L.Int(res.bid_count), 0, A.Now()
        publish()
        announce(h, ('Gebot: %s fuer Los #%d.'):format(A.Money(res.high_bid), lotId))
    end
    return A.OkView(src, h, 'Gebot angenommen. Ihr fuehrt.')
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Aufsicht: Auktionator weg, Zeitlimits
---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    for house, s in pairs(A.Live) do
        if s.host == src then A.LiveClose(house, 'host_left') end
    end
end)

CreateThread(function()
    while true do
        Wait(5000)
        if A.Ready then
            local now = A.Now()
            for house, s in pairs(A.Live) do
                local h = A.HouseById[house]
                if not GetPlayerName(s.host) or not h or not RM.IsNear(s.host, h.hall, h.hallRadius + 10.0) then
                    A.LiveClose(house, 'host_left')
                elseif now - s.openedAt > C.Live.MaxSessionMinutes * 60 then
                    A.LiveClose(house, 'session_timeout')
                elseif s.lot and now - s.lot.presentedAt > C.Live.MaxLotMinutes * 60 then
                    A.LiveAbortLot(house, 'lot_timeout')
                    publish()
                    announce(h, 'Das Los wurde zu lange nicht zugeschlagen und geht zurueck in die Warteschlange.')
                end
            end
        end
    end
end)
