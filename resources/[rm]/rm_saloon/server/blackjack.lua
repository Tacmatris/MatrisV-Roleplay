--[[
    rm_saloon :: server/blackjack.lua
    Siebzehn und Vier gegen das Haus. Jeder Platz spielt fuer sich gegen den Geber (NPC). Der Server mischt einen
    Schlitten aus mehreren Decks, teilt aus und rechnet ab; der Client sieht die verdeckte Karte des Gebers erst am Ende.

    Treuhand: Einsatz des Spielers und Reserve des Hauses (BankReserveFactor x Einsatz) liegen waehrend der Runde
    in rm_saloon_bj_rounds. Ein Neustart erstattet beides. Die Reserve deckt auch Verdoppeln, das Haus kann also nie
    eine Auszahlung schuldig bleiben. Hausgewinne tragen Vergnuegungssteuer.
]]

Blackjack = { Tables = {} }
local B = Blackjack
local S = Saloon
local C = Config
local L = SaloonLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

local function tableState(tid)
    local t = B.Tables[tid]
    if not t then
        t = { shoe = {}, seats = {}, total = 0 }
        B.Tables[tid] = t
    end
    return t
end

function B.Count(tid)
    local t = B.Tables[tid]
    if not t then return 0 end
    local n = 0
    for _ in pairs(t.seats) do n = n + 1 end
    return n
end

local function freshShoe(t)
    t.shoe = L.Shuffle(L.NewDeck(C.Blackjack.Decks))
    t.total = #t.shoe
end

local function draw(t)
    if #t.shoe == 0 then freshShoe(t) end
    return table.remove(t.shoe)
end

local function tableAt(src, tid)
    local tb = type(tid) == 'string' and S.TableById[tid] or nil
    if not tb or tb.kind ~= 'blackjack' then return nil, 'invalid_table' end
    if not RM.IsNear(src, tb.coords, C.Radius + 1.0) then return nil, 'not_at_table' end
    return tb, S.ById[tb.saloon]
end

local function publicRound(r, reveal)
    local dealer = {}
    for i, c in ipairs(r.dealer) do dealer[i] = (i == 2 and not reveal) and '??' or c end
    local pv = L.BJValue(r.cards)
    local dv = reveal and (L.BJValue(r.dealer)) or (L.BJValue({ r.dealer[1] }))
    return { name = r.name, cards = r.cards, value = pv, dealer = dealer, dealerValue = dv, stake = r.stake, doubled = r.doubled,
        status = r.status, result = r.result, back = r.back, deadline = r.deadline, canDouble = r.status == 'playing' and #r.cards == 2 and not r.doubled }
end

function B.View(src, tb)
    local sal = S.ById[tb.saloon]
    local t = tableState(tb.id)
    local ts = S.Set(sal).tables[tb.id] or {}
    local mine = t.seats[src]
    local others = {}
    for osrc, r in pairs(t.seats) do
        if osrc ~= src then others[#others + 1] = publicRound(r, r.status == 'done') end
    end
    return { table = { id = tb.id, label = tb.label, saloon = sal.label, minBet = ts.minBet or tb.minBet, maxBet = ts.maxBet or tb.maxBet, open = ts.open ~= false,
        seats = tb.seats, taken = B.Count(tb.id), shoeLeft = #t.shoe, shoeTotal = t.total, pays = C.Blackjack.BlackjackPays, hitSoft17 = C.Blackjack.HitSoft17 },
        mine = mine and publicRound(mine, mine.status == 'done') or nil, others = others,
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash'), now = os.time() }
end

local function push(tb)
    local t = B.Tables[tb.id]
    if not t then return end
    for osrc in pairs(t.seats) do
        if GetPlayerName(osrc) then TriggerClientEvent(RES .. ':bj', osrc, B.View(osrc, tb)) end
    end
end

--- Runde abrechnen: Auszahlung an den Spieler, Rest (inkl. Reserve) ans Haus
local function settle(tb, r)
    if r.status == 'done' or r.settling then return end
    r.settling = true
    local sal = S.ById[tb.saloon]
    local t = tableState(tb.id)
    -- Geber zieht nur, wenn der Spieler nicht ueberkauft hat und kein Blackjack vorliegt
    if L.BJValue(r.cards) <= 21 and not L.IsBlackjack(r.cards) then
        while L.DealerHits(r.dealer, C.Blackjack.HitSoft17) do r.dealer[#r.dealer + 1] = draw(t) end
    end
    local result, back = L.BJSettle(r.cards, r.dealer, r.stake, C.Blackjack.BlackjackPays)
    local held = r.stake + r.reserve
    if back > held then back = held end -- kann wegen Reserve nicht vorkommen; reine Absicherung
    local aff = MySQL.update.await("UPDATE rm_saloon_bj_rounds SET status = 'done', result = ?, payout = ? WHERE id = ? AND status = 'open'", { result, back, r.id })
    if (tonumber(aff) or 0) ~= 1 then
        RM.Log('ERROR', 'rm_saloon: Blackjack-Runde %s bereits abgerechnet', tostring(r.id))
        r.status = 'done'
        return
    end
    if back > 0 then
        local paid = GetPlayerName(r.src) and RM.Bridge.AddMoney(r.src, back, 'cash', 'blackjack_win')
        if not paid then RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, r.cid, back, 'cash', 'blackjack_win') end
    end
    local houseBack = held - back
    if houseBack > r.reserve then
        S.HouseGive(sal, r.reserve, 'blackjack_reserve:' .. tb.id)
        S.Income(sal, houseBack - r.reserve, 'amusement', 'blackjack:' .. tb.id)
    else
        S.HouseGive(sal, houseBack, 'blackjack_reserve:' .. tb.id)
    end
    r.status, r.result, r.back = 'done', result, back
    S.Ledger(sal, 'blackjack', r.stake - back, r.cid, ('%s: %s (Einsatz %s)'):format(tb.label, result, S.Money(r.stake)))
    S.Audit(r.src, 'blackjack', { table = tb.id, stake = r.stake, result = result, back = back, cards = table.concat(r.cards, ' '), dealer = table.concat(r.dealer, ' ') })
end

local function finishSoon(tb, src)
    SetTimeout(8000, function()
        local t = B.Tables[tb.id]
        local r = t and t.seats[src]
        if r and r.status == 'done' then
            t.seats[src] = nil
            push(tb)
        end
    end)
end

S.Callback('bjView', function(src, tid)
    local tb, sal = tableAt(src, tid)
    if not tb then return false, sal end
    return true, B.View(src, tb)
end)

S.Callback('bjDeal', function(src, tid, bet)
    local tb, sal = tableAt(src, tid)
    if not tb then return false, sal end
    local ts = S.Set(sal).tables[tb.id] or {}
    if ts.open == false then return false, 'table_closed' end
    local t = tableState(tb.id)
    if t.seats[src] and t.seats[src].status ~= 'done' then return false, 'round_running' end
    if Poker and Poker.SeatOf(src) then return false, 'already_seated' end
    t.seats[src] = nil
    if B.Count(tb.id) >= tb.seats then return false, 'table_full' end
    bet = RM.V.Int(bet, ts.minBet or tb.minBet, ts.maxBet or tb.maxBet)
    if not bet then return false, 'invalid_bet' end
    return RM.WithLock('bj:' .. tb.id, function()
        local reserve = bet * C.Blackjack.BankReserveFactor
        if S.HouseFunds(sal) < reserve then return false, 'house_broke' end
        if not RM.Bridge.RemoveMoney(src, bet, 'cash', 'blackjack_bet') then return false, 'not_enough_money' end
        if not S.HouseTake(sal, reserve, 'blackjack_reserve:' .. tb.id) then
            RM.Bridge.AddMoney(src, bet, 'cash', 'blackjack_refund')
            return false, 'house_broke'
        end
        local cid = S.Cid(src)
        local ok, id = pcall(MySQL.insert.await, 'INSERT INTO rm_saloon_bj_rounds (saloon, table_id, cid, stake, reserve, created_at) VALUES (?, ?, ?, ?, ?, ?)',
            { sal.id, tb.id, cid, bet, reserve, now() })
        if not ok or not id then
            RM.Bridge.AddMoney(src, bet, 'cash', 'blackjack_refund')
            S.HouseGive(sal, reserve, 'blackjack_reserve_back')
            return false, 'db_error'
        end
        if #t.shoe < math.max(10, t.total * C.Blackjack.ReshufflePercent // 100) then freshShoe(t) end
        local r = { id = id, src = src, cid = cid, name = S.Name(src), stake = bet, reserve = reserve, cards = {}, dealer = {}, doubled = false,
            status = 'playing', deadline = now() + C.Blackjack.ActionSeconds }
        r.cards[1] = draw(t); r.dealer[1] = draw(t); r.cards[2] = draw(t); r.dealer[2] = draw(t)
        t.seats[src] = r
        if L.IsBlackjack(r.cards) or L.IsBlackjack(r.dealer) then
            settle(tb, r)
            finishSoon(tb, src)
        end
        push(tb)
        return true, B.View(src, tb)
    end)
end, { rate = 6, window = 10000 })

local function myRound(src, tid)
    local tb, sal = tableAt(src, tid)
    if not tb then return nil, sal end
    local t = tableState(tb.id)
    local r = t.seats[src]
    if not r or r.status ~= 'playing' then return nil, 'no_round' end
    return tb, r, t
end

S.Callback('bjHit', function(src, tid)
    local tb, r, t = myRound(src, tid)
    if not tb then return false, r end
    return RM.WithLock('bj:' .. tb.id, function()
        if r.status ~= 'playing' then return false, 'no_round' end
        r.cards[#r.cards + 1] = draw(t)
        r.deadline = now() + C.Blackjack.ActionSeconds
        if L.BJValue(r.cards) >= 21 then
            settle(tb, r)
            finishSoon(tb, src)
        end
        push(tb)
        return true, B.View(src, tb)
    end)
end, { rate = 10, window = 5000 })

S.Callback('bjStand', function(src, tid)
    local tb, r = myRound(src, tid)
    if not tb then return false, r end
    return RM.WithLock('bj:' .. tb.id, function()
        if r.status ~= 'playing' then return false, 'no_round' end
        settle(tb, r)
        finishSoon(tb, src)
        push(tb)
        return true, B.View(src, tb)
    end)
end, { rate = 10, window = 5000 })

S.Callback('bjDouble', function(src, tid)
    local tb, r, t = myRound(src, tid)
    if not tb then return false, r end
    return RM.WithLock('bj:' .. tb.id, function()
        if r.status ~= 'playing' or #r.cards ~= 2 or r.doubled then return false, 'cannot_double' end
        if not RM.Bridge.RemoveMoney(src, r.stake, 'cash', 'blackjack_double') then return false, 'not_enough_money' end
        local aff = MySQL.update.await("UPDATE rm_saloon_bj_rounds SET stake = stake * 2 WHERE id = ? AND status = 'open'", { r.id })
        if (tonumber(aff) or 0) ~= 1 then
            RM.Bridge.AddMoney(src, r.stake, 'cash', 'blackjack_refund')
            return false, 'no_round'
        end
        r.stake = r.stake * 2
        r.doubled = true
        r.cards[#r.cards + 1] = draw(t)
        settle(tb, r)
        finishSoon(tb, src)
        push(tb)
        return true, B.View(src, tb)
    end)
end, { rate = 6, window = 5000 })

S.Callback('bjLeave', function(src, tid)
    local tb = type(tid) == 'string' and S.TableById[tid] or nil
    if not tb or tb.kind ~= 'blackjack' then return false, 'invalid_table' end
    local t = tableState(tb.id)
    local r = t.seats[src]
    if r and r.status == 'playing' then
        RM.WithLock('bj:' .. tb.id, function() settle(tb, r) end)
    end
    t.seats[src] = nil
    push(tb)
    return true
end, { rate = 6, window = 5000 })

-- Zeitablauf, Weggehen, Verlassen: automatisch Stehen
CreateThread(function()
    while true do
        Wait(3000)
        if S.Ready then
            for tid, t in pairs(B.Tables) do
                local tb = S.TableById[tid]
                for osrc, r in pairs(t.seats) do
                    if r.status == 'playing' then
                        local gone = not GetPlayerName(osrc)
                        local away = not gone and not RM.IsNear(osrc, tb.coords, C.Radius + 4.0)
                        if gone or away or now() >= r.deadline then
                            RM.WithLock('bj:' .. tid, function() settle(tb, r) end)
                            if gone then t.seats[osrc] = nil else finishSoon(tb, osrc) end
                            push(tb)
                        end
                    elseif not GetPlayerName(osrc) then
                        t.seats[osrc] = nil
                    end
                end
            end
        end
    end
end)

--- Nach einem Neustart: offene Runden erstatten (Einsatz an den Spieler, Reserve ans Haus)
function B.Recover()
    for _, r in ipairs(MySQL.query.await("SELECT id, saloon, table_id, cid, stake, reserve FROM rm_saloon_bj_rounds WHERE status = 'open'") or {}) do
        local aff = MySQL.update.await("UPDATE rm_saloon_bj_rounds SET status = 'done', result = 'refund', payout = stake WHERE id = ? AND status = 'open'", { r.id })
        if (tonumber(aff) or 0) == 1 then
            RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, r.cid, L.Int(r.stake), 'cash', 'blackjack_restart_refund')
            local sal = S.ById[r.saloon]
            if sal then S.HouseGive(sal, L.Int(r.reserve), 'blackjack_restart_reserve') end
        end
    end
end
