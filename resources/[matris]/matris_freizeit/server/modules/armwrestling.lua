if not Config.EnableArmWrestling then return end
-- ARMDRÜCKEN (Server): Sitzplätze, Duell-Logik, Tap-Limit, Treuhand-Wetten
local cfg = Config.ArmWrestling
local tables, playerSeat = {}, {}

local function tbl(idx)
    tables[idx] = tables[idx] or { idx = idx, seats = {}, state = 'idle', tilt = 0.0, bet = 0 }
    return tables[idx]
end

local function tag(t) return 'arm:' .. t.idx end

local function sync(t)
    local data = { idx = t.idx, seats = t.seats, state = t.state, tilt = t.tilt, bet = t.bet, account = t.account }
    for _, src in ipairs(FZ.nearPlayers(cfg.Tables[t.idx].coords, 30.0)) do FZ.emit(src, 'client:armState', data) end
    for _, src in pairs(t.seats) do FZ.emit(src, 'client:armState', data) end
end

local function reset(t)
    FZ.Escrow.refund(tag(t))
    t.state, t.tilt, t.bet, t.account, t.challenger, t.taps = 'idle', 0.0, 0, nil, nil, nil
end

local function finish(t, winnerSeat)
    local winner = t.seats[winnerSeat]
    local loser = t.seats[winnerSeat == 'a' and 'b' or 'a']
    t.state = 'finished'
    if t.bet > 0 and winner then
        local pot = t.bet * 2
        local payout = math.floor(pot * (1.0 - cfg.HouseFee))
        FZ.Escrow.clear(tag(t))
        Bridge.addMoney(winner, t.account, payout, 'Armdrücken-Gewinn')
        FZ.notify(winner, _L('arm_won_bet', Shared.formatMoney(payout)), 'success')
    else
        FZ.Escrow.refund(tag(t))
    end
    if winner then FZ.notify(winner, _L('arm_won'), 'success') end
    if loser then FZ.notify(loser, _L('arm_lost'), 'error') end
    FZ.emitMany(t.seats, 'client:armResult', t.idx, winnerSeat)
    sync(t)
    SetTimeout(4000, function() if t.state == 'finished' then reset(t) sync(t) end end)
end

local function standUp(src)
    local s = playerSeat[src]
    if not s then return end
    local t = tables[s.idx]
    playerSeat[src] = nil
    FZ.clearBusy(src, 'arm')
    if t then
        t.seats[s.seat] = nil
        if t.state == 'duel' or t.state == 'countdown' then
            local other = s.seat == 'a' and 'b' or 'a'
            if t.seats[other] then return finish(t, other) end
        end
        reset(t)
        sync(t)
    end
end

FZ.callback('arm:sit', 1000, function(src, idx, seat)
    idx = FZ.int(idx, 1, #cfg.Tables)
    if not idx or (seat ~= 'a' and seat ~= 'b') then return false end
    if not FZ.isNear(src, cfg.Tables[idx].coords, 3.5) then return false end
    local t = tbl(idx)
    if t.seats[seat] or playerSeat[src] then return false, _L('seat_taken') end
    if not FZ.setBusy(src, 'arm') then return false, _L('busy') end
    t.seats[seat] = src
    playerSeat[src] = { idx = idx, seat = seat }
    sync(t)
    return true
end)

FZ.on('arm:stand', 1000, standUp)

FZ.callback('arm:challenge', 3000, function(src, bet, account)
    local s = playerSeat[src]
    local t = s and tables[s.idx]
    if not t or t.state ~= 'idle' or not t.seats.a or not t.seats.b then return false, _L('arm_need_opponent') end
    bet = FZ.int(bet, 0, cfg.MaxBet)
    if not bet or (bet > 0 and bet < cfg.MinBet) then return false end
    if bet > 0 and account ~= 'cash' and account ~= 'bank' and account ~= 'chips' then return false end
    if bet > 0 and Bridge.getMoney(src, account) < bet then return false, _L('not_enough_money', Shared.formatMoney(bet)) end
    t.state, t.bet, t.account, t.challenger = 'challenge', bet, bet > 0 and account or nil, src
    local opponent = t.seats[s.seat == 'a' and 'b' or 'a']
    FZ.emit(opponent, 'client:armInvite', t.idx, Bridge.getName(src), bet, account)
    SetTimeout(20000, function() if t.state == 'challenge' and t.challenger == src then reset(t) sync(t) end end)
    sync(t)
    return true
end)

FZ.on('arm:respond', 1000, function(src, accept)
    local s = playerSeat[src]
    local t = s and tables[s.idx]
    if not t or t.state ~= 'challenge' or t.challenger == src then return end
    if accept ~= true then
        FZ.notify(t.challenger, _L('declined'), 'error')
        reset(t) return sync(t)
    end
    if t.bet > 0 then
        if not FZ.Escrow.hold(tag(t), t.challenger, t.account, t.bet, 'Armdrücken-Einsatz') then
            FZ.notify(t.challenger, _L('not_enough_money', Shared.formatMoney(t.bet)), 'error')
            reset(t) return sync(t)
        end
        if not FZ.Escrow.hold(tag(t), src, t.account, t.bet, 'Armdrücken-Einsatz') then
            FZ.notify(src, _L('not_enough_money', Shared.formatMoney(t.bet)), 'error')
            reset(t) return sync(t)
        end
    end
    t.state, t.tilt, t.taps = 'countdown', 0.0, { a = { n = 0, w = GetGameTimer() }, b = { n = 0, w = GetGameTimer() } }
    sync(t)
    SetTimeout(3500, function()
        if t.state ~= 'countdown' then return end
        t.state = 'duel'
        sync(t)
        CreateThread(function()
            while t.state == 'duel' do
                Wait(200)
                FZ.emitMany(t.seats, 'client:armTilt', t.idx, t.tilt)
                if t.tilt >= cfg.WinThreshold then finish(t, 'a')
                elseif t.tilt <= -cfg.WinThreshold then finish(t, 'b') end
            end
        end)
    end)
end)

local function push(src, amount)
    local s = playerSeat[src]
    local t = s and tables[s.idx]
    if not t or t.state ~= 'duel' then return end
    t.tilt = Shared.clamp(t.tilt + (s.seat == 'a' and amount or -amount), -cfg.WinThreshold, cfg.WinThreshold)
end

FZ.on('arm:tap', 200, function(src, count)
    local s = playerSeat[src]
    local t = s and tables[s.idx]
    if not t or t.state ~= 'duel' then return end
    count = FZ.int(count, 0, 100)
    if not count then return end
    -- Makro-Schutz: max. Taps pro Sekunde (gleitendes Fenster)
    local tp = t.taps[s.seat]
    local now = GetGameTimer()
    if now - tp.w >= 1000 then tp.n, tp.w = 0, now end
    local allowed = math.max(0, cfg.MaxTapsPerSecond - tp.n)
    if count > allowed + 4 then FZ.flag(src, 'armwrestling', ('Tap-Rate %d'):format(count)) end
    count = math.min(count, allowed)
    tp.n = tp.n + count
    push(src, count * cfg.TapPower)
end)

FZ.on('arm:skill', 2500, function(src, success)
    if success == true then push(src, cfg.SkillBonus) end
end)

FZ.onDrop(standUp)
