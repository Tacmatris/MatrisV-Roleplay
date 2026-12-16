if not Config.EnableTableGames then return end
-- TISCHSPIELE (Server): Poker (Texas Hold'em), Blackjack, Roulette auf platzierbaren Tischen.
-- Karten, Zufall, Pots und Auszahlungen werden ausschließlich hier berechnet.
local cfg = Config.TableGames
local I = Config.Items
local games, playerTable = {}, {}

local function tag(id) return 'tbl:' .. id end

local function validCurrency(c)
    for _, a in ipairs(cfg.AllowCurrencies) do if a == c then return true end end
    return false
end

---------------------------------------------------------------------
-- Platzierbare Tische
---------------------------------------------------------------------
local function registerTable(kind, item)
    Placeables.registerKind(kind, {
        item = item,
        validate = function(_, extra)
            local currency = type(extra) == 'table' and extra.currency or nil
            if not validCurrency(currency) then return false, _L('tbl_invalid_currency') end
            return true, { currency = currency }
        end,
        canPickup = function(_, obj)
            local g = games[obj.id]
            if g and g.running then return false, _L('round_active') end
            return true
        end,
        onRemove = function(obj)
            local g = games[obj.id]
            if not g then return end
            for src in pairs(g.members) do
                if g.kind == 'poker' and g.players[src] then
                    FZ.Escrow.clear(tag(obj.id), src)
                    Bridge.addMoney(src, g.currency, g.players[src].stack, 'Poker-Stack')
                end
                playerTable[src] = nil
                FZ.clearBusy(src, 'table')
                FZ.emit(src, 'client:tableClosed', obj.id)
            end
            FZ.Escrow.refund(tag(obj.id))
            games[obj.id] = nil
        end,
    })
end
registerTable('poker', I.pokerTable)
registerTable('blackjack', I.blackjackTable)
registerTable('roulette', I.rouletteTable)

local Poker, Blackjack, Roulette = {}, {}, {}
local engines = { poker = Poker, blackjack = Blackjack, roulette = Roulette }

local function getGame(id)
    local obj = Placeables.get(id)
    if not obj or not engines[obj.kind] then return nil end
    local g = games[id]
    if not g then
        g = { id = id, kind = obj.kind, currency = obj.data.currency, coords = obj.coords, members = {}, seats = {}, players = {} }
        games[id] = g
        engines[obj.kind].init(g)
    end
    return g
end

local function sendAll(g, ev, ...)
    for src in pairs(g.members) do FZ.emit(src, ev, ...) end
end

local function leaveTable(src)
    local pt = playerTable[src]
    if not pt then return end
    local g = games[pt.id]
    playerTable[src] = nil
    FZ.clearBusy(src, 'table')
    if g then
        engines[g.kind].leave(g, src)
        g.members[src] = nil
        for i, s in pairs(g.seats) do if s == src then g.seats[i] = nil end end
        engines[g.kind].sync(g)
    end
    if GetPlayerName(src) then FZ.emit(src, 'client:tableClosed', pt.id) end
end

FZ.callback('table:join', 1500, function(src, id, seat, buyIn)
    id = FZ.int(id)
    local g = id and getGame(id)
    if not g or not FZ.isNear(src, g.coords, 4.0) then return false end
    if playerTable[src] then return false end
    local maxSeats = g.kind == 'poker' and cfg.Poker.MaxPlayers or g.kind == 'blackjack' and cfg.Blackjack.Seats or 99
    seat = FZ.int(seat, 0, maxSeats)
    if not seat then return false end
    if seat == 0 then -- automatisch freien Platz wählen
        for i = 1, maxSeats do if not g.seats[i] then seat = i break end end
        if seat == 0 then return false, _L('lobby_full') end
    end
    if g.kind ~= 'roulette' and g.seats[seat] then return false, _L('seat_taken') end
    if not FZ.setBusy(src, 'table') then return false, _L('busy') end
    local ok, err = engines[g.kind].join(g, src, seat, buyIn)
    if not ok then FZ.clearBusy(src, 'table') return false, err end
    if g.kind ~= 'roulette' then g.seats[seat] = src end
    g.members[src] = true
    playerTable[src] = { id = id, seat = seat }
    engines[g.kind].sync(g)
    return true, g.kind, g.currency, seat
end)

FZ.on('table:leave', 1000, leaveTable)
FZ.onDrop(leaveTable)

---------------------------------------------------------------------
-- POKER – Texas Hold'em mit Side-Pots
---------------------------------------------------------------------
local P = cfg.Poker

function Poker.init(g)
    g.dealer = 0
    g.hand = nil
end

function Poker.join(g, src, _, buyIn)
    buyIn = FZ.int(buyIn, P.MinBuyIn, P.MaxBuyIn)
    if not buyIn then return false, _L('tbl_buyin_range', P.MinBuyIn, P.MaxBuyIn) end
    if not FZ.Escrow.hold(tag(g.id), src, g.currency, buyIn, 'Poker Buy-in') then
        return false, _L('not_enough_money', Shared.formatMoney(buyIn))
    end
    g.players[src] = { stack = buyIn, name = Bridge.getName(src) }
    SetTimeout(3000, function() Poker.tryStart(g) end)
    return true
end

local function seatOf(g, src)
    for i, s in pairs(g.seats) do if s == src then return i end end
end

local function nextSeat(g, from, pred)
    for k = 1, P.MaxPlayers do
        local i = (from + k - 1) % P.MaxPlayers + 1
        local s = g.seats[i]
        if s and (not pred or pred(i, s)) then return i end
    end
end

function Poker.sync(g)
    local h = g.hand
    local seats = {}
    for i = 1, P.MaxPlayers do
        local s = g.seats[i]
        if s and g.players[s] then
            local hs = h and h.state[i]
            seats[i] = { src = s, name = g.players[s].name, stack = g.players[s].stack,
                bet = hs and hs.bet or 0, folded = hs and hs.folded or false, allin = hs and hs.allin or false,
                inHand = hs ~= nil, cards = (h and h.showdown and hs and not hs.folded) and hs.cards or nil }
        end
    end
    local pot = 0
    if h then for _, hs in pairs(h.state) do pot = pot + hs.total end end
    sendAll(g, 'client:pokerState', g.id, {
        seats = seats, community = h and h.community or {}, pot = pot, stage = h and h.stage or 'waiting',
        toAct = h and h.toAct, currentBet = h and h.currentBet or 0, minRaise = h and h.minRaise or P.BigBlind,
        dealer = g.dealer, currency = g.currency, deadline = h and h.deadline and math.max(0, h.deadline - os.time()) or nil,
        winners = h and h.winners, sb = P.SmallBlind, bb = P.BigBlind,
    })
end

local function activeCount(h, pred)
    local n = 0
    for i, hs in pairs(h.state) do if pred(i, hs) then n = n + 1 end end
    return n
end

local function postBet(g, seat, amount)
    local src = g.seats[seat]
    local p, hs = g.players[src], g.hand.state[seat]
    amount = math.min(amount, p.stack)
    p.stack = p.stack - amount
    hs.bet = hs.bet + amount
    hs.total = hs.total + amount
    if p.stack == 0 then hs.allin = true end
    FZ.Escrow.set(tag(g.id), src, g.currency, p.stack)
    return amount
end

function Poker.tryStart(g)
    if g.hand or not games[g.id] then return end
    local ready = 0
    for _, s in pairs(g.seats) do if g.players[s] and g.players[s].stack > 0 then ready = ready + 1 end end
    if ready < P.MinPlayers then return Poker.sync(g) end
    g.running = true
    local h = { deck = Cards.shuffle(Cards.newDeck(1)), community = {}, state = {}, stage = 'preflop', currentBet = 0, minRaise = P.BigBlind }
    g.hand = h
    for i, s in pairs(g.seats) do
        if g.players[s] and g.players[s].stack > 0 then
            h.state[i] = { cards = { table.remove(h.deck), table.remove(h.deck) }, bet = 0, total = 0, folded = false, allin = false, acted = false }
        end
    end
    local inHand = function(i) return h.state[i] ~= nil end
    g.dealer = nextSeat(g, g.dealer, inHand)
    local heads = activeCount(h, function() return true end) == 2
    local sb = heads and g.dealer or nextSeat(g, g.dealer, inHand)
    local bb = nextSeat(g, sb, inHand)
    postBet(g, sb, P.SmallBlind)
    postBet(g, bb, P.BigBlind)
    h.currentBet, h.lastAggressor = P.BigBlind, bb
    for i, hs in pairs(h.state) do FZ.emit(g.seats[i], 'client:pokerCards', g.id, hs.cards) end
    h.toAct = nextSeat(g, bb, function(i) return h.state[i] and not h.state[i].folded and not h.state[i].allin end)
    Poker.setTimer(g)
    Poker.sync(g)
end

function Poker.setTimer(g)
    local h = g.hand
    if not h or not h.toAct then return end
    h.deadline = os.time() + P.ActionTime
    h.timerId = (h.timerId or 0) + 1
    local stamp, seat = h.timerId, h.toAct
    SetTimeout(P.ActionTime * 1000 + 300, function()
        if g.hand == h and h.toAct == seat and h.timerId == stamp then
            local hs = h.state[seat]
            Poker.act(g, seat, (hs and hs.bet >= h.currentBet) and 'check' or 'fold')
        end
    end)
end

local function finishHand(g)
    local h = g.hand
    h.toAct, h.deadline = nil, nil
    -- Side-Pots
    local remaining, winnersInfo = {}, {}
    for i, hs in pairs(h.state) do remaining[i] = hs.total end
    local scores = {}
    for i, hs in pairs(h.state) do
        if not hs.folded then
            local all = { hs.cards[1], hs.cards[2] }
            for _, c in ipairs(h.community) do all[#all + 1] = c end
            scores[i] = { Cards.evalBest(all) }
        end
    end
    local lastWinners
    while true do
        local level
        for i, c in pairs(remaining) do
            if c > 0 and not h.state[i].folded and (not level or c < level) then level = c end
        end
        local pot, contenders = 0, {}
        if not level then
            for i, c in pairs(remaining) do pot = pot + c remaining[i] = 0 end
            contenders = lastWinners or {}
        else
            for i, c in pairs(remaining) do
                local take = math.min(c, level)
                if take > 0 then
                    pot = pot + take
                    remaining[i] = c - take
                    if not h.state[i].folded then contenders[#contenders + 1] = i end
                end
            end
        end
        if pot <= 0 or #contenders == 0 then break end
        local best, winners = -1, {}
        for _, i in ipairs(contenders) do
            local sc = scores[i] and scores[i][1] or 0
            if sc > best then best, winners = sc, { i } elseif sc == best then winners[#winners + 1] = i end
        end
        local share = math.floor(pot / #winners)
        local rest = pot - share * #winners
        for k, i in ipairs(winners) do
            local src = g.seats[i]
            local amount = share + (k == 1 and rest or 0)
            if src and g.players[src] then
                g.players[src].stack = g.players[src].stack + amount
                FZ.Escrow.set(tag(g.id), src, g.currency, g.players[src].stack)
                winnersInfo[#winnersInfo + 1] = { seat = i, name = g.players[src].name, amount = amount,
                    hand = scores[i] and Cards.HandNames[scores[i][2]] or nil }
            end
        end
        lastWinners = winners
        if not level then break end
    end
    h.winners = winnersInfo
    h.showdown = activeCount(h, function(_, hs) return not hs.folded end) > 1
    h.stage = 'showdown'
    Poker.sync(g)
    SetTimeout(7000, function()
        if g.hand ~= h then return end
        g.hand, g.running = nil, false
        -- Spieler ohne Chips bleiben sitzen, können aber nicht mitspielen
        Poker.sync(g)
        SetTimeout(2000, function() Poker.tryStart(g) end)
    end)
end

local function nextStage(g)
    local h = g.hand
    for _, hs in pairs(h.state) do hs.bet, hs.acted = 0, false end
    h.currentBet, h.minRaise = 0, P.BigBlind
    if h.stage == 'preflop' then
        h.stage = 'flop'
        for _ = 1, 3 do h.community[#h.community + 1] = table.remove(h.deck) end
    elseif h.stage == 'flop' then
        h.stage = 'turn'
        h.community[#h.community + 1] = table.remove(h.deck)
    elseif h.stage == 'turn' then
        h.stage = 'river'
        h.community[#h.community + 1] = table.remove(h.deck)
    else
        return finishHand(g)
    end
    local canAct = activeCount(h, function(_, hs) return not hs.folded and not hs.allin end)
    if canAct < 2 then
        -- Alle (bis auf einen) All-in: restliche Karten automatisch aufdecken
        Poker.sync(g)
        return SetTimeout(1500, function() if g.hand == h then nextStage(g) end end)
    end
    h.toAct = nextSeat(g, g.dealer, function(i) return h.state[i] and not h.state[i].folded and not h.state[i].allin end)
    Poker.setTimer(g)
    Poker.sync(g)
end

local function advance(g)
    local h = g.hand
    if activeCount(h, function(_, hs) return not hs.folded end) == 1 then return finishHand(g) end
    local nxt = nextSeat(g, h.toAct, function(i)
        local hs = h.state[i]
        return hs and not hs.folded and not hs.allin and (not hs.acted or hs.bet < h.currentBet)
    end)
    if not nxt then return nextStage(g) end
    h.toAct = nxt
    Poker.setTimer(g)
    Poker.sync(g)
end

function Poker.act(g, seat, action, amount)
    local h = g.hand
    if not h or h.toAct ~= seat then return false end
    local hs = h.state[seat]
    local p = g.players[g.seats[seat]]
    if action == 'fold' then
        hs.folded = true
    elseif action == 'check' then
        if hs.bet < h.currentBet then return false end
    elseif action == 'call' then
        postBet(g, seat, h.currentBet - hs.bet)
    elseif action == 'raise' or action == 'allin' then
        local target = action == 'allin' and (hs.bet + p.stack) or FZ.int(amount)
        if not target then return false end
        if target > hs.bet + p.stack then return false end
        local raiseBy = target - h.currentBet
        if raiseBy < h.minRaise and target < hs.bet + p.stack then return false end -- Mindesterhöhung (außer All-in)
        if target <= hs.bet then return false end
        postBet(g, seat, target - hs.bet)
        if target > h.currentBet then
            if raiseBy >= h.minRaise then h.minRaise = raiseBy end
            h.currentBet = target
            for i, other in pairs(h.state) do if i ~= seat then other.acted = false end end
        end
    else
        return false
    end
    hs.acted = true
    advance(g)
    return true
end

function Poker.leave(g, src)
    local seat = seatOf(g, src)
    local h = g.hand
    if h and seat and h.state[seat] and not h.state[seat].folded then
        h.state[seat].folded = true
        if h.toAct == seat then advance(g) end
    end
    local p = g.players[src]
    if p then
        FZ.Escrow.clear(tag(g.id), src)
        if GetPlayerName(src) and p.stack > 0 then Bridge.addMoney(src, g.currency, p.stack, 'Poker-Auszahlung') end
        g.players[src] = nil
    end
end

FZ.on('poker:action', 400, function(src, action, amount)
    local pt = playerTable[src]
    local g = pt and games[pt.id]
    if not g or g.kind ~= 'poker' then return end
    local seat = seatOf(g, src)
    if seat and type(action) == 'string' then Poker.act(g, seat, action, amount) end
end)

FZ.callback('poker:rebuy', 2000, function(src, amount)
    local pt = playerTable[src]
    local g = pt and games[pt.id]
    if not g or g.kind ~= 'poker' or not g.players[src] then return false end
    if g.hand and g.hand.state[seatOf(g, src)] then return false, _L('round_active') end
    amount = FZ.int(amount, 1, P.MaxBuyIn - g.players[src].stack)
    if not amount then return false end
    if not FZ.Escrow.hold(tag(g.id), src, g.currency, amount, 'Poker Rebuy') then return false, _L('not_enough_money', Shared.formatMoney(amount)) end
    g.players[src].stack = g.players[src].stack + amount
    FZ.Escrow.set(tag(g.id), src, g.currency, g.players[src].stack)
    Poker.sync(g)
    SetTimeout(1000, function() Poker.tryStart(g) end)
    return true
end)

---------------------------------------------------------------------
-- BLACKJACK
---------------------------------------------------------------------
local B = cfg.Blackjack

function Blackjack.init(g)
    g.phase = 'idle'
    g.shoe = Cards.shuffle(Cards.newDeck(B.Decks))
    g.bets = {}
end


local function draw(g)
    if #g.shoe < B.Decks * 52 * 0.25 then g.shoe = Cards.shuffle(Cards.newDeck(B.Decks)) end
    return table.remove(g.shoe)
end

function Blackjack.sync(g)
    local seats = {}
    for i = 1, B.Seats do
        local s = g.seats[i]
        if s then
            local hands = {}
            for k, hd in ipairs(g.hands and g.hands[i] or {}) do
                hands[k] = { cards = hd.cards, bet = hd.bet, value = (Cards.bjValue(hd.cards)), done = hd.done, result = hd.result }
            end
            seats[i] = { src = s, name = Bridge.getName(s), bet = g.bets[s] or 0, hands = hands }
        end
    end
    local dealer = g.dealer or {}
    local shown = dealer
    if g.phase == 'play' and #dealer >= 2 then shown = { dealer[1], { hidden = true } } end
    sendAll(g, 'client:bjState', g.id, {
        phase = g.phase, seats = seats, dealer = shown, dealerValue = g.phase == 'play' and Cards.bjRankValue(dealer[1]) or (#dealer > 0 and (Cards.bjValue(dealer)) or 0),
        turn = g.turn, currency = g.currency, deadline = g.deadline and math.max(0, g.deadline - os.time()) or nil,
        minBet = B.MinBet, maxBet = B.MaxBet,
    })
end

local function bjStartBetting(g)
    if g.phase ~= 'idle' or not next(g.seats) then return end
    g.phase, g.bets, g.hands, g.dealer, g.turn = 'betting', {}, nil, nil, nil
    g.deadline = os.time() + B.BetTime
    Blackjack.sync(g)
    SetTimeout(B.BetTime * 1000, function() if g.phase == 'betting' then Blackjack.deal(g) end end)
end

function Blackjack.join(g)
    SetTimeout(500, function() bjStartBetting(g) end)
    return true
end

function Blackjack.leave(g, src)
    if g.phase == 'betting' and g.bets[src] then
        FZ.Escrow.refund(tag(g.id), src)
        g.bets[src] = nil
    end
    -- laufende Hände eines gegangenen Spielers werden automatisch "gestanden" und regulär abgerechnet
    local seat
    for i, s in pairs(g.seats) do if s == src then seat = i end end
    if seat and g.hands and g.hands[seat] then
        for _, hd in ipairs(g.hands[seat]) do hd.done = true end
        g.leftPlayers = g.leftPlayers or {}
        g.leftPlayers[seat] = src
        if g.turn and g.turn.seat == seat then Blackjack.nextTurn(g) end
    end
end

FZ.on('bj:bet', 800, function(src, amount)
    local pt = playerTable[src]
    local g = pt and games[pt.id]
    if not g or g.kind ~= 'blackjack' then return end
    if g.phase == 'idle' then bjStartBetting(g) end
    if g.phase ~= 'betting' or g.bets[src] then return end
    amount = FZ.int(amount, B.MinBet, B.MaxBet)
    if not amount then return end
    if not FZ.Escrow.hold(tag(g.id), src, g.currency, amount, 'Blackjack-Einsatz') then
        return FZ.notify(src, _L('not_enough_money', Shared.formatMoney(amount)), 'error')
    end
    g.bets[src] = amount
    Blackjack.sync(g)
end)

local function settle(g)
    g.phase = 'settle'
    g.turn = nil
    local dv = Cards.bjValue(g.dealer)
    local dealerBJ = Cards.bjIsBlackjack(g.dealer)
    local payouts = {}
    for seat, hands in pairs(g.hands) do
        local src = g.seats[seat] or (g.leftPlayers and g.leftPlayers[seat])
        local total = 0
        for _, hd in ipairs(hands) do
            local v = Cards.bjValue(hd.cards)
            local bj = hd.natural and Cards.bjIsBlackjack(hd.cards)
            if v > 21 then hd.result = 'bust'
            elseif bj and not dealerBJ then hd.result = 'blackjack' total = total + hd.bet + math.floor(hd.bet * B.BlackjackPays)
            elseif dealerBJ and not bj then hd.result = 'lose'
            elseif dv > 21 or v > dv then hd.result = 'win' total = total + hd.bet * 2
            elseif v == dv then hd.result = 'push' total = total + hd.bet
            else hd.result = 'lose' end
        end
        if src then payouts[src] = (payouts[src] or 0) + total end
    end
    for src, amount in pairs(payouts) do
        FZ.Escrow.clear(tag(g.id), src)
        if amount > 0 and GetPlayerName(src) then
            Bridge.addMoney(src, g.currency, amount, 'Blackjack-Gewinn')
            FZ.notify(src, _L('tbl_payout', Shared.formatMoney(amount)), 'success')
        end
    end
    g.running = false
    g.leftPlayers = nil
    Blackjack.sync(g)
    SetTimeout(6000, function()
        if g.phase ~= 'settle' then return end
        g.phase, g.hands, g.dealer, g.bets = 'idle', nil, nil, {}
        Blackjack.sync(g)
        bjStartBetting(g)
    end)
end

local function dealerPlay(g)
    g.phase = 'dealer'
    g.turn = nil
    Blackjack.sync(g)
    CreateThread(function()
        local anyLive = false
        for _, hands in pairs(g.hands) do for _, hd in ipairs(hands) do if Cards.bjValue(hd.cards) <= 21 then anyLive = true end end end
        while anyLive do
            local v, soft = Cards.bjValue(g.dealer)
            if v > 17 or (v == 17 and not (soft and B.DealerHitsSoft17)) then break end
            Wait(900)
            g.dealer[#g.dealer + 1] = draw(g)
            Blackjack.sync(g)
        end
        Wait(800)
        settle(g)
    end)
end

function Blackjack.nextTurn(g)
    for seat = 1, B.Seats do
        for k, hd in ipairs(g.hands[seat] or {}) do
            if not hd.done then
                if Cards.bjValue(hd.cards) >= 21 then hd.done = true
                else
                    g.turn = { seat = seat, hand = k }
                    g.deadline = os.time() + B.ActionTime
                    g.timerId = (g.timerId or 0) + 1
                    local stamp = g.timerId
                    SetTimeout(B.ActionTime * 1000 + 300, function()
                        if g.timerId == stamp and g.turn and g.turn.seat == seat and g.turn.hand == k then
                            hd.done = true
                            Blackjack.nextTurn(g)
                        end
                    end)
                    return Blackjack.sync(g)
                end
            end
        end
    end
    g.deadline = nil
    dealerPlay(g)
end

function Blackjack.deal(g)
    if not next(g.bets) then g.phase = 'idle' return Blackjack.sync(g) end
    g.phase, g.hands, g.running = 'play', {}, true
    g.dealer = { draw(g), draw(g) }
    for seat, src in pairs(g.seats) do
        if g.bets[src] then
            g.hands[seat] = { { cards = { draw(g), draw(g) }, bet = g.bets[src], done = false, natural = true } }
        end
    end
    -- Peek bei Ass/10er
    if Cards.bjIsBlackjack(g.dealer) then return settle(g) end
    Blackjack.nextTurn(g)
end

FZ.on('bj:action', 500, function(src, action)
    local pt = playerTable[src]
    local g = pt and games[pt.id]
    if not g or g.kind ~= 'blackjack' or g.phase ~= 'play' or not g.turn then return end
    if g.seats[g.turn.seat] ~= src then return end
    local hands = g.hands[g.turn.seat]
    local hd = hands[g.turn.hand]
    if action == 'hit' then
        hd.cards[#hd.cards + 1] = draw(g)
        hd.natural = false
        if Cards.bjValue(hd.cards) >= 21 then hd.done = true end
    elseif action == 'stand' then
        hd.done = true
    elseif action == 'double' then
        if #hd.cards ~= 2 then return end
        if not FZ.Escrow.hold(tag(g.id), src, g.currency, hd.bet, 'Blackjack Double') then
            return FZ.notify(src, _L('not_enough_money', Shared.formatMoney(hd.bet)), 'error')
        end
        hd.bet = hd.bet * 2
        hd.cards[#hd.cards + 1] = draw(g)
        hd.natural, hd.done = false, true
    elseif action == 'split' then
        if #hd.cards ~= 2 or #hands >= 2 or Cards.bjRankValue(hd.cards[1]) ~= Cards.bjRankValue(hd.cards[2]) then return end
        if not FZ.Escrow.hold(tag(g.id), src, g.currency, hd.bet, 'Blackjack Split') then
            return FZ.notify(src, _L('not_enough_money', Shared.formatMoney(hd.bet)), 'error')
        end
        local second = { cards = { table.remove(hd.cards), draw(g) }, bet = hd.bet, done = false, natural = false }
        hd.cards[#hd.cards + 1] = draw(g)
        hd.natural = false
        if hd.cards[1].r == 14 then hd.done, second.done = true, true end -- geteilte Asse: je eine Karte
        hands[#hands + 1] = second
    else
        return
    end
    g.deadline, g.timerId = nil, (g.timerId or 0) + 1
    Blackjack.nextTurn(g)
end)

---------------------------------------------------------------------
-- ROULETTE
---------------------------------------------------------------------
local R = cfg.Roulette

function Roulette.init(g)
    g.phase = 'idle'
    g.bets = {}
    g.history = {}
end

function Roulette.join() return true end

function Roulette.sync(g)
    local totals = {}
    for src, list in pairs(g.bets) do
        local sum = 0
        for _, b in ipairs(list) do sum = sum + b.amount end
        totals[#totals + 1] = { name = Bridge.getName(src), amount = sum }
    end
    sendAll(g, 'client:rouletteState', g.id, {
        phase = g.phase, totals = totals, history = g.history, currency = g.currency,
        deadline = g.deadline and math.max(0, g.deadline - os.time()) or nil, result = g.result,
        minBet = R.MinBet, maxBet = R.MaxBet,
    })
    for src, list in pairs(g.bets) do FZ.emit(src, 'client:rouletteMyBets', g.id, list) end
end

local function spin(g)
    if not next(g.bets) then g.phase = 'idle' return Roulette.sync(g) end
    g.phase, g.running = 'spinning', true
    local n = math.random(0, 36)
    g.result = n
    Roulette.sync(g)
    sendAll(g, 'client:rouletteSpin', g.id, n)
    SetTimeout(9000, function()
        if not games[g.id] then return end
        for src, list in pairs(g.bets) do
            local win = 0
            for _, b in ipairs(list) do
                if Scoring.RouletteBets[b.kind].test(n, b.value) then win = win + b.amount * (Scoring.RouletteBets[b.kind].pays + 1) end
            end
            FZ.Escrow.clear(tag(g.id), src)
            if win > 0 and GetPlayerName(src) then
                Bridge.addMoney(src, g.currency, win, 'Roulette-Gewinn')
                FZ.notify(src, _L('tbl_payout', Shared.formatMoney(win)), 'success')
            end
        end
        table.insert(g.history, 1, n)
        if #g.history > 12 then table.remove(g.history) end
        g.bets, g.phase, g.running, g.deadline = {}, 'idle', false, nil
        Roulette.sync(g)
    end)
end

FZ.on('roulette:bet', 250, function(src, kind, value, amount)
    local pt = playerTable[src]
    local g = pt and games[pt.id]
    if not g or g.kind ~= 'roulette' then return end
    if g.phase == 'idle' then
        g.phase = 'betting'
        g.deadline = os.time() + R.BetTime
        SetTimeout(R.BetTime * 1000, function() if g.phase == 'betting' then spin(g) end end)
    end
    if g.phase ~= 'betting' then return end
    value = value ~= nil and FZ.int(value) or nil
    amount = FZ.int(amount, R.MinBet, R.MaxBet)
    if not amount or type(kind) ~= 'string' or not Scoring.validRouletteBet(kind, value) then return end
    local list = g.bets[src] or {}
    local sum = 0
    for _, b in ipairs(list) do sum = sum + b.amount end
    if sum + amount > R.MaxTotal then return FZ.notify(src, _L('tbl_max_total', Shared.formatMoney(R.MaxTotal)), 'error') end
    if #list >= 40 then return end
    if not FZ.Escrow.hold(tag(g.id), src, g.currency, amount, 'Roulette-Einsatz') then
        return FZ.notify(src, _L('not_enough_money', Shared.formatMoney(amount)), 'error')
    end
    list[#list + 1] = { kind = kind, value = value, amount = amount }
    g.bets[src] = list
    Roulette.sync(g)
end)

FZ.on('roulette:clear', 1000, function(src)
    local pt = playerTable[src]
    local g = pt and games[pt.id]
    if not g or g.kind ~= 'roulette' or g.phase ~= 'betting' or not g.bets[src] then return end
    FZ.Escrow.refund(tag(g.id), src)
    g.bets[src] = nil
    Roulette.sync(g)
end)

function Roulette.leave(g, src)
    if g.phase == 'betting' and g.bets[src] then
        FZ.Escrow.refund(tag(g.id), src)
        g.bets[src] = nil
    end
    -- während der Drehung bleiben Einsätze bestehen und werden regulär ausgezahlt
end
