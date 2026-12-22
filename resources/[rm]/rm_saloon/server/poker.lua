--[[
    rm_saloon :: server/poker.lua
    Five Card Draw mit festen Limits zwischen Spielern: Ante, Setzrunde (kleine Wette), Tauschen (0-3 Karten),
    Setzrunde (grosse Wette), Showdown. Rake an das Haus (Vergnuegungssteuer), optional Anteil des Croupiers.

    Anti-Exploit:
    - Karten mischt und verteilt nur der Server. Jeder Spieler bekommt ausschliesslich die eigenen Karten;
      fremde Karten erst im Showdown.
    - Mitspielen nur mit einem Stack >= Hoechstverlust einer Hand (SaloonLogic.MinStack): es gibt kein All-in
      und keine Nebentoepfe, jede Aktion ist immer gedeckt.
    - Stacks liegen in Treuhand (rm_saloon_seats). Die Datenbank haelt den Stand vor der laufenden Hand; nach einem
      Absturz wird dieser Stand ausgezahlt, der Topf der abgebrochenen Hand faellt also an die Einzahler zurueck.
    - Jede Hand wird mit Karten und Aktionen protokolliert (rm_saloon_hands) fuer Pruefungen auf Absprachen.
]]

Poker = { Tables = {}, Seated = {} }
local P = Poker
local S = Saloon
local C = Config
local L = SaloonLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

local function tstate(tb)
    local t = P.Tables[tb.id]
    if not t then
        t = { tb = tb, seats = {}, hand = nil, nextStart = 0, button = 0, last = nil, handNo = 0, waiting = nil }
        P.Tables[tb.id] = t
    end
    return t
end

function P.Count(tid)
    local t = P.Tables[tid]
    if not t then return 0 end
    local n = 0
    for _ in pairs(t.seats) do n = n + 1 end
    return n
end

function P.SeatOf(src)
    local s = P.Seated[src]
    return s and s.tid or nil
end

local function minStack(tb) return L.MinStack(tb.ante, tb.smallBet, tb.bigBet, C.Poker.MaxRaises) end
local function rakeBp(tb)
    local sal = S.ById[tb.saloon]
    local ts = S.Set(sal).tables[tb.id] or {}
    return math.min(C.Poker.MaxRakeBp, L.Int(ts.rakeBp or tb.rakeBp))
end

local function tableAt(src, tid, radius)
    local tb = type(tid) == 'string' and S.TableById[tid] or nil
    if not tb or tb.kind ~= 'poker' then return nil, 'invalid_table' end
    if radius ~= false and not RM.IsNear(src, tb.coords, radius or (C.Radius + 1.5)) then return nil, 'not_at_table' end
    return tb, S.ById[tb.saloon]
end

local function seatBySrc(t, src)
    for n, s in pairs(t.seats) do if s.src == src then return n, s end end
    return nil
end

local function activeSeats(t)
    local out = {}
    for n, s in pairs(t.seats) do if s.inHand and not s.folded then out[#out + 1] = n end end
    table.sort(out)
    return out
end

--- Spielreihenfolge ab links vom Geber
local function orderFrom(t, button)
    local list = {}
    for n, s in pairs(t.seats) do if s.inHand then list[#list + 1] = n end end
    table.sort(list)
    local out = {}
    for _, n in ipairs(list) do if n > button then out[#out + 1] = n end end
    for _, n in ipairs(list) do if n <= button then out[#out + 1] = n end end
    return out
end

local function persistStack(tb, s)
    MySQL.update.await('UPDATE rm_saloon_seats SET stack = ?, updated_at = ? WHERE table_id = ? AND cid = ?', { s.stack, now(), tb.id, s.cid })
end

--- Stack auszahlen und Platz freigeben (Zeile zuerst loeschen, dann zahlen: nie doppelt)
local function cashOut(t, n, reason)
    local s = t.seats[n]
    if not s then return 0 end
    local tb = t.tb
    t.seats[n] = nil
    if s.src and P.Seated[s.src] and P.Seated[s.src].tid == tb.id then P.Seated[s.src] = nil end
    local aff = MySQL.update.await('DELETE FROM rm_saloon_seats WHERE table_id = ? AND cid = ?', { tb.id, s.cid })
    if (tonumber(aff) or 0) ~= 1 then return 0 end
    if s.stack > 0 then
        local paid = s.src and GetPlayerName(s.src) and RM.Bridge.AddMoney(s.src, s.stack, 'cash', reason or 'poker_cashout')
        if not paid then RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, s.cid, s.stack, 'cash', reason or 'poker_cashout') end
    end
    S.Audit(s.src, 'poker_cashout', { table = tb.id, cid = s.cid, stack = s.stack })
    return s.stack
end

---------------------------------------------------------------------------
-- Ansicht und Verteilung
---------------------------------------------------------------------------
local function toCallOf(h, n) return h.level * h.unit - (h.roundBet[n] or 0) end

function P.View(src, tb)
    local t = tstate(tb)
    local sal = S.ById[tb.saloon]
    local h = t.hand
    local myN = seatBySrc(t, src)
    local seats = {}
    for n = 1, tb.seats do
        local s = t.seats[n]
        if s then
            local row = { n = n, name = s.name, stack = s.stack, inHand = s.inHand, folded = s.folded, bet = h and h.roundBet[n] or 0,
                drew = s.drew, isTurn = h ~= nil and h.toAct == n, me = n == myN, leaving = s.leaving == true,
                sitOut = not s.inHand and s.stack < minStack(tb), button = t.button == n }
            if h and h.phase == 'showdown' and s.inHand and not s.folded then
                row.cards = s.cards
                row.handLabel = L.HandLabel(L.Evaluate(s.cards))
            end
            seats[#seats + 1] = row
        else
            seats[#seats + 1] = { n = n, empty = true }
        end
    end
    local ts = S.Set(sal).tables[tb.id] or {}
    local v = {
        table = { id = tb.id, label = tb.label, saloon = sal.label, ante = tb.ante, smallBet = tb.smallBet, bigBet = tb.bigBet, minStack = minStack(tb),
            buyInMin = math.max(tb.buyInMin, minStack(tb)), buyInMax = tb.buyInMax, rakeBp = rakeBp(tb), rakeCap = tb.rakeCap, seats = tb.seats,
            open = ts.open ~= false, dealer = tb.dealer == true, maxDiscard = C.Poker.MaxDiscard, maxRaises = C.Poker.MaxRaises },
        seats = seats, last = t.last, waiting = t.waiting, cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash'), now = os.time(),
    }
    if h then
        v.hand = { no = h.no, phase = h.phase, pot = h.pot, level = h.level, unit = h.unit, toAct = h.toAct, deadline = h.deadline }
    end
    if myN then
        local s = t.seats[myN]
        local mine = { seat = myN, stack = s.stack, inHand = s.inHand, folded = s.folded }
        if h and s.inHand then
            mine.cards = s.cards
            mine.handLabel = L.HandLabel(L.Evaluate(s.cards))
            if h.toAct == myN and (h.phase == 'bet1' or h.phase == 'bet2') then
                mine.toCall = toCallOf(h, myN)
                mine.actions = L.Actions(mine.toCall, h.level, C.Poker.MaxRaises)
                mine.unit = h.unit
            elseif h.toAct == myN and h.phase == 'draw' then
                mine.canDraw = true
            end
        end
        v.mine = mine
    end
    return v
end

local function push(tb)
    local t = P.Tables[tb.id]
    if not t then return end
    local sent = {}
    for _, s in pairs(t.seats) do
        if s.src and GetPlayerName(s.src) then
            sent[s.src] = true
            TriggerClientEvent(RES .. ':pk', s.src, P.View(s.src, tb))
        end
    end
    for _, psrc in ipairs(RM.GetPlayersInRadius(tb.coords, C.Poker.SpectatorRadius) or {}) do
        if not sent[psrc] then TriggerClientEvent(RES .. ':pk', psrc, P.View(psrc, tb)) end
    end
end
P.Push = push

---------------------------------------------------------------------------
-- Handablauf
---------------------------------------------------------------------------
local function logAction(h, n, what, amount)
    if #h.log < 120 then h.log[#h.log + 1] = { n = n, a = what, v = amount } end
end

local function beginRound(t, phase, unit)
    local h = t.hand
    h.phase, h.unit, h.level = phase, unit, 0
    h.roundBet, h.need = {}, {}
    for _, n in ipairs(h.order) do
        local s = t.seats[n]
        if s and s.inHand and not s.folded then h.need[n] = true end
    end
    h.toAct = nil
end

local function nextToAct(t, after)
    local h = t.hand
    local order = h.order
    local startIdx = 0
    if after then
        for i, n in ipairs(order) do if n == after then startIdx = i break end end
    end
    for k = 1, #order do
        local n = order[((startIdx + k - 1) % #order) + 1]
        local s = t.seats[n]
        if s and s.inHand and not s.folded and h.need[n] then return n end
    end
    return nil
end

local function setTurn(t, n)
    local h = t.hand
    h.toAct = n
    h.deadline = now() + C.Poker.TurnSeconds
    local s = n and t.seats[n]
    if s and s.src and GetPlayerName(s.src) then
        TriggerClientEvent(RES .. ':pkTurn', s.src, { table = t.tb.id, label = t.tb.label })
    end
end

local award

local function advance(t)
    local h = t.hand
    if not h then return end
    local act = activeSeats(t)
    if #act <= 1 then return award(t) end
    local n = nextToAct(t, h.toAct)
    if n then return setTurn(t, n) end
    if h.phase == 'bet1' then
        h.phase = 'draw'
        for _, m in ipairs(act) do h.need[m] = true end
        h.roundBet = {}
        h.level = 0
        return setTurn(t, nextToAct(t, nil))
    elseif h.phase == 'draw' then
        beginRound(t, 'bet2', t.tb.bigBet)
        return setTurn(t, nextToAct(t, nil))
    elseif h.phase == 'bet2' then
        h.phase = 'showdown'
        return award(t)
    end
end

award = function(t)
    local h = t.hand
    local tb = t.tb
    local sal = S.ById[tb.saloon]
    local act = activeSeats(t)
    local winners, best = {}, nil
    if #act == 1 then
        winners = { act[1] }
    else
        h.phase = 'showdown'
        local hands = {}
        for _, n in ipairs(act) do hands[n] = t.seats[n].cards end
        winners, best = L.Winners(hands)
    end
    local rake = L.Rake(h.pot, h.antes, rakeBp(tb), tb.rakeCap)
    local net = h.pot - rake
    local share, rest = L.SplitPot(net, #winners)
    -- Rest an den ersten Gewinner links vom Geber
    local isWinner, firstWinner = {}, winners[1]
    for _, w in ipairs(winners) do isWinner[w] = true end
    for _, n in ipairs(h.order) do
        if isWinner[n] then firstWinner = n break end
    end
    local names = {}
    for _, w in ipairs(winners) do
        local s = t.seats[w]
        if s then
            s.stack = s.stack + share + (w == firstWinner and rest or 0)
            names[#names + 1] = s.name
        end
    end
    if rake > 0 then
        local dealerCut = 0
        if h.dealer and GetPlayerName(h.dealer) then
            dealerCut = rake * C.Poker.DealerSharePercent // 100
            if dealerCut > 0 and not RM.Bridge.AddMoney(h.dealer, dealerCut, 'cash', 'poker_dealer') then dealerCut = 0 end
        end
        S.Income(sal, rake - dealerCut, 'amusement', 'poker_rake:' .. tb.id)
    end
    t.last = { no = h.no, winners = names, pot = h.pot, rake = rake, label = best and L.HandLabel(best) or 'Alle anderen haben aufgegeben', showdown = #act > 1 }
    -- Protokoll und Stacks
    local detail = { order = h.order, seats = {}, log = h.log, button = t.button }
    for n, s in pairs(t.seats) do
        if s.inHand then detail.seats[tostring(n)] = { cid = s.cid, name = s.name, start = s.startStack, stack = s.stack, cards = s.cards, folded = s.folded } end
    end
    local wcids = {}
    for _, w in ipairs(winners) do if t.seats[w] then wcids[#wcids + 1] = t.seats[w].cid end end
    MySQL.insert('INSERT INTO rm_saloon_hands (table_id, pot, rake, winners, detail, created_at) VALUES (?, ?, ?, ?, ?, ?)',
        { tb.id, h.pot, rake, table.concat(wcids, ','):sub(1, 255), RM.JsonEncode(detail), now() })
    for _, s in pairs(t.seats) do
        if s.inHand then persistStack(tb, s) end
    end
    S.Ledger(sal, 'poker_rake', rake, '', ('%s Hand %d: Topf %s'):format(tb.label, h.no, S.Money(h.pot)))
    h.phase = 'showdown'
    h.toAct = nil
    push(tb)
    -- Hand schliessen, Abgaenge auszahlen
    SetTimeout(4000, function()
        if t.hand ~= h then return end
        t.hand = nil
        for n, s in pairs(t.seats) do
            s.inHand, s.folded, s.cards, s.drew = false, false, nil, nil
            if s.leaving or not (s.src and GetPlayerName(s.src)) then cashOut(t, n, 'poker_leave') end
        end
        t.nextStart = now() + C.Poker.StartDelaySeconds
        push(tb)
    end)
end

local function dealerFor(tb)
    local sal = S.ById[tb.saloon]
    for _, p in ipairs(RM.GetPlayersInRadius(tb.coords, 4.0) or {}) do
        if not P.Seated[p] and S.OnDuty(p, sal) and S.Has(p, 'saloon.dealer', sal) then return p end
    end
    return nil
end

local function startHand(t)
    local tb = t.tb
    local sal = S.ById[tb.saloon]
    local ts = S.Set(sal).tables[tb.id] or {}
    if ts.open == false then t.waiting = 'Der Tisch ist geschlossen.' return end
    local need = minStack(tb)
    local eligible = {}
    for n, s in pairs(t.seats) do
        local online = s.src and GetPlayerName(s.src)
        if online and not s.leaving and s.stack >= need and RM.IsNear(s.src, tb.coords, C.Poker.LeaveRadius) then eligible[#eligible + 1] = n end
    end
    if #eligible < 2 then t.waiting = 'Warte auf Mitspieler (mindestens 2 mit genug Einsatz).' return end
    local dealer = nil
    if tb.dealer then
        dealer = dealerFor(tb)
        if not dealer then t.waiting = 'Warte auf einen Croupier im Dienst.' return end
    end
    t.waiting = nil
    table.sort(eligible)
    -- Geber weiterreichen
    local nextButton = eligible[1]
    for _, n in ipairs(eligible) do if n > t.button then nextButton = n break end end
    t.button = nextButton
    t.handNo = t.handNo + 1
    local h = { no = t.handNo, deck = L.Shuffle(L.NewDeck(1)), pot = 0, antes = 0, log = {}, dealer = dealer, roundBet = {}, need = {}, level = 0, unit = tb.smallBet }
    t.hand = h
    for _, n in ipairs(eligible) do
        local s = t.seats[n]
        s.inHand, s.folded, s.drew, s.cards = true, false, nil, {}
        s.startStack = s.stack
        s.stack = s.stack - tb.ante
        h.pot = h.pot + tb.ante
        h.antes = h.antes + tb.ante
    end
    h.order = orderFrom(t, t.button)
    for _ = 1, 5 do
        for _, n in ipairs(h.order) do t.seats[n].cards[#t.seats[n].cards + 1] = table.remove(h.deck) end
    end
    beginRound(t, 'bet1', tb.smallBet)
    setTurn(t, nextToAct(t, nil))
    push(tb)
end

--- Aktion eines Spielers (Server prueft Reihenfolge und Betrag)
local function act(t, n, action)
    local h = t.hand
    local s = t.seats[n]
    if not h or not s or h.toAct ~= n or not (h.phase == 'bet1' or h.phase == 'bet2') then return false, 'not_your_turn' end
    local toCall = toCallOf(h, n)
    local allowed = L.Actions(toCall, h.level, C.Poker.MaxRaises)
    if not allowed[action] then return false, 'invalid_action' end
    if action == 'fold' then
        s.folded = true
        h.need[n] = nil
        logAction(h, n, 'fold')
    elseif action == 'check' then
        h.need[n] = nil
        logAction(h, n, 'check')
    elseif action == 'call' then
        s.stack = s.stack - toCall
        h.pot = h.pot + toCall
        h.roundBet[n] = (h.roundBet[n] or 0) + toCall
        h.need[n] = nil
        logAction(h, n, 'call', toCall)
    elseif action == 'bet' or action == 'raise' then
        h.level = h.level + 1
        local add = h.level * h.unit - (h.roundBet[n] or 0)
        s.stack = s.stack - add
        h.pot = h.pot + add
        h.roundBet[n] = (h.roundBet[n] or 0) + add
        for _, m in ipairs(h.order) do
            local o = t.seats[m]
            if m ~= n and o and o.inHand and not o.folded then h.need[m] = true end
        end
        h.need[n] = nil
        logAction(h, n, action, add)
    end
    if s.stack < 0 then RM.Log('ERROR', 'rm_saloon: negativer Stack an %s (sollte nie passieren)', t.tb.id) end
    advance(t)
    return true
end

local function drawCards(t, n, idx)
    local h = t.hand
    local s = t.seats[n]
    if not h or not s or h.toAct ~= n or h.phase ~= 'draw' then return false, 'not_your_turn' end
    if idx == false or idx == nil then idx = {} end
    idx = L.ValidDiscard(idx, C.Poker.MaxDiscard)
    if not idx then return false, 'invalid_discard' end
    for _, i in ipairs(idx) do s.cards[i] = table.remove(h.deck) end
    s.drew = #idx
    h.need[n] = nil
    logAction(h, n, 'draw', #idx)
    advance(t)
    return true
end

--- Aussteigen ohne Wahl (Aufstehen, Weggehen, Verbindungsabbruch): immer Fold, auch wenn Check moeglich waere
local function forceFold(t, n)
    local h = t.hand
    local s = t.seats[n]
    if not h or not s or not s.inHand or s.folded or h.phase == 'showdown' then return end
    s.folded = true
    h.need[n] = nil
    logAction(h, n, 'fold')
    if h.toAct == n then
        advance(t)
    elseif #activeSeats(t) <= 1 then
        award(t)
    end
end

---------------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------------
S.Callback('pkView', function(src, tid)
    local tb, sal = tableAt(src, tid, C.Poker.SpectatorRadius)
    if not tb then return false, sal end
    return true, P.View(src, tb)
end)

S.Callback('pkSit', function(src, tid, buyIn)
    local tb, sal = tableAt(src, tid)
    if not tb then return false, sal end
    local ts = S.Set(sal).tables[tb.id] or {}
    if ts.open == false then return false, 'table_closed' end
    if P.Seated[src] then return false, 'already_seated' end
    for _, bt in pairs(Blackjack and Blackjack.Tables or {}) do
        if bt.seats[src] and bt.seats[src].status == 'playing' then return false, 'round_running' end
    end
    local lo = math.max(tb.buyInMin, minStack(tb))
    buyIn = RM.V.Int(buyIn, lo, tb.buyInMax)
    if not buyIn then return false, 'invalid_buyin' end
    local cid = S.Cid(src)
    return RM.WithLock('pk:' .. tb.id, function()
        local t = tstate(tb)
        if seatBySrc(t, src) then return false, 'already_seated' end
        local free = nil
        for n = 1, tb.seats do if not t.seats[n] then free = n break end end
        if not free then return false, 'table_full' end
        if not RM.Bridge.RemoveMoney(src, buyIn, 'cash', 'poker_buyin') then return false, 'not_enough_money' end
        local ok = pcall(MySQL.insert.await, 'INSERT INTO rm_saloon_seats (table_id, cid, stack, updated_at) VALUES (?, ?, ?, ?)', { tb.id, cid, buyIn, now() })
        if not ok then
            RM.Bridge.AddMoney(src, buyIn, 'cash', 'poker_refund')
            return false, 'already_seated'
        end
        t.seats[free] = { src = src, cid = cid, name = S.Name(src), stack = buyIn, inHand = false, folded = false }
        P.Seated[src] = { tid = tb.id, n = free }
        S.Ledger(sal, 'poker_buyin', 0, cid, ('%s setzt sich mit %s'):format(S.Name(src), S.Money(buyIn)))
        S.Audit(src, 'poker_sit', { table = tb.id, buyIn = buyIn })
        if not t.hand then t.nextStart = math.max(t.nextStart, now() + 3) end
        push(tb)
        return true, P.View(src, tb)
    end)
end, { rate = 4, window = 10000 })

S.Callback('pkRebuy', function(src, tid, amount)
    local tb, sal = tableAt(src, tid)
    if not tb then return false, sal end
    return RM.WithLock('pk:' .. tb.id, function()
        local t = tstate(tb)
        local n, s = seatBySrc(t, src)
        if not n then return false, 'not_seated' end
        if s.inHand then return false, 'hand_running' end
        amount = RM.V.Int(amount, 1, tb.buyInMax - s.stack)
        if not amount then return false, 'invalid_buyin' end
        if not RM.Bridge.RemoveMoney(src, amount, 'cash', 'poker_rebuy') then return false, 'not_enough_money' end
        local aff = MySQL.update.await('UPDATE rm_saloon_seats SET stack = stack + ?, updated_at = ? WHERE table_id = ? AND cid = ?', { amount, now(), tb.id, s.cid })
        if (tonumber(aff) or 0) ~= 1 then
            RM.Bridge.AddMoney(src, amount, 'cash', 'poker_refund')
            return false, 'not_seated'
        end
        s.stack = s.stack + amount
        S.Audit(src, 'poker_rebuy', { table = tb.id, amount = amount })
        push(tb)
        return true, P.View(src, tb)
    end)
end, { rate = 4, window = 10000 })

S.Callback('pkLeave', function(src, tid)
    local tb = type(tid) == 'string' and S.TableById[tid] or nil
    if not tb or tb.kind ~= 'poker' then return false, 'invalid_table' end
    return RM.WithLock('pk:' .. tb.id, function()
        local t = tstate(tb)
        local n, s = seatBySrc(t, src)
        if not n then return false, 'not_seated' end
        local h = t.hand
        if h and s.inHand then
            s.leaving = true
            forceFold(t, n)
            push(tb)
            return true, { leaving = true }
        end
        local amount = cashOut(t, n, 'poker_leave')
        push(tb)
        return true, { left = true, amount = amount }
    end)
end, { rate = 4, window = 5000 })

S.Callback('pkAct', function(src, tid, action)
    local tb, sal = tableAt(src, tid, C.Poker.LeaveRadius)
    if not tb then return false, sal end
    if not RM.V.Enum(action, { 'fold', 'check', 'call', 'bet', 'raise' }) then return false, 'invalid_action' end
    return RM.WithLock('pk:' .. tb.id, function()
        local t = tstate(tb)
        local n = seatBySrc(t, src)
        if not n then return false, 'not_seated' end
        local ok, why = act(t, n, action)
        if not ok then return false, why end
        push(tb)
        return true, P.View(src, tb)
    end)
end, { rate = 12, window = 5000 })

S.Callback('pkDraw', function(src, tid, idx)
    local tb, sal = tableAt(src, tid, C.Poker.LeaveRadius)
    if not tb then return false, sal end
    return RM.WithLock('pk:' .. tb.id, function()
        local t = tstate(tb)
        local n = seatBySrc(t, src)
        if not n then return false, 'not_seated' end
        local ok, why = drawCards(t, n, idx)
        if not ok then return false, why end
        push(tb)
        return true, P.View(src, tb)
    end)
end, { rate = 6, window = 5000 })

---------------------------------------------------------------------------
-- Takt: Hand starten, Zugzeit, Weggehen
---------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(1000)
        if S.Ready then
            for _, tb in pairs(S.TableById) do
                if tb.kind == 'poker' and P.Tables[tb.id] then
                    RM.WithLock('pk:' .. tb.id, function()
                        local t = P.Tables[tb.id]
                        local h = t.hand
                        -- Weggegangen oder getrennt: nach der Hand aufstehen
                        for _, s in pairs(t.seats) do
                            if not s.leaving and (not (s.src and GetPlayerName(s.src)) or not RM.IsNear(s.src, tb.coords, C.Poker.LeaveRadius)) then
                                s.leaving = true
                            end
                        end
                        if h and h.toAct and h.phase ~= 'showdown' then
                            local n = h.toAct
                            local s = t.seats[n]
                            if not s or s.leaving then
                                forceFold(t, n)
                                push(tb)
                            elseif now() >= (h.deadline or 0) then
                                if h.phase == 'draw' then
                                    drawCards(t, n, {})
                                else
                                    act(t, n, toCallOf(h, n) > 0 and 'fold' or 'check')
                                end
                                push(tb)
                            end
                        elseif not h then
                            local changed = false
                            for n, s in pairs(t.seats) do
                                if s.leaving then cashOut(t, n, 'poker_leave') changed = true end
                            end
                            if next(t.seats) and now() >= t.nextStart then
                                local before = t.waiting
                                startHand(t)
                                if not t.hand and before ~= t.waiting then changed = true end
                            end
                            if changed then push(tb) end
                        end
                    end)
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local seat = P.Seated[src]
    if not seat then return end
    local t = P.Tables[seat.tid]
    local s = t and t.seats[seat.n]
    if s and s.src == src then s.leaving = true end
end)

--- Nach einem Neustart: alle Stacks in Treuhand auszahlen
function P.Recover()
    local sum = 0
    for _, r in ipairs(MySQL.query.await('SELECT table_id, cid, stack FROM rm_saloon_seats') or {}) do
        local aff = MySQL.update.await('DELETE FROM rm_saloon_seats WHERE table_id = ? AND cid = ? AND stack = ?', { r.table_id, r.cid, r.stack })
        if (tonumber(aff) or 0) == 1 and L.Int(r.stack) > 0 then
            RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, r.cid, L.Int(r.stack), 'cash', 'poker_restart_cashout')
            sum = sum + L.Int(r.stack)
        end
    end
    if sum > 0 then RM.Log('INFO', 'rm_saloon: Poker-Stacks nach Neustart ausgezahlt: %s', RM.FormatMoney(sum)) end
end
