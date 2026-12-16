if not Config.EnableBoxing then return end
-- BOXRING & MMA-KÄFIG (Server): 1v1, K.O. statt Tod, Zuschauer-Wetten (Totalisator)
local cfg = Config.Boxing
local rings, fighterRing = {}, {}

local function ring(idx)
    rings[idx] = rings[idx] or { idx = idx, state = 'idle', fighters = {}, hp = {}, bets = {} }
    return rings[idx]
end

local function tag(r) return 'box:' .. r.idx end

local function publicState(r)
    local names, totals = {}, { 0, 0 }
    for i = 1, 2 do names[i] = r.fighters[i] and Bridge.getName(r.fighters[i]) or nil end
    for _, b in pairs(r.bets) do totals[b.fighter] = totals[b.fighter] + b.amount end
    return { idx = r.idx, state = r.state, fighters = r.fighters, names = names, hp = r.hp, totals = totals, remaining = r.endsAt and math.max(0, r.endsAt - os.time()) or nil }
end

local function sync(r)
    local st = publicState(r)
    local sent = {}
    for _, s in ipairs(FZ.nearPlayers(cfg.Rings[r.idx].center, 45.0)) do sent[s] = true end
    for _, s in pairs(r.fighters) do sent[s] = true end
    for s in pairs(sent) do FZ.emit(s, 'client:boxState', st) end
end

local function settleBets(r, winner)
    local pools = { 0, 0 }
    for _, b in pairs(r.bets) do pools[b.fighter] = pools[b.fighter] + b.amount end
    if not winner or pools[winner] == 0 then
        FZ.Escrow.refund(tag(r))
    else
        local loserPool = pools[winner == 1 and 2 or 1]
        for src, b in pairs(r.bets) do
            if b.fighter == winner and GetPlayerName(src) then
                local share = b.amount + math.floor(loserPool * (b.amount / pools[winner]) * (1.0 - cfg.BetFee))
                Bridge.addMoney(src, b.account, share, 'Boxwette')
                FZ.notify(src, _L('box_bet_won', Shared.formatMoney(share)), 'success')
            elseif GetPlayerName(src) then
                FZ.notify(src, _L('box_bet_lost'), 'error')
            end
        end
        FZ.Escrow.clear(tag(r))
    end
    r.bets = {}
end

local function endFight(r, winner, reason)
    if r.state == 'ended' or r.state == 'idle' then return end
    r.state = 'ended'
    local fighters = r.fighters
    for i, src in pairs(fighters) do
        if GetPlayerName(src) then
            FZ.emit(src, 'client:boxEnd', r.idx, winner == i, winner == nil)
            FZ.notify(src, winner == nil and _L('box_draw') or (winner == i and _L('box_win', reason or '') or _L('box_lose', reason or '')), winner == i and 'success' or 'error')
        end
        fighterRing[src] = nil
        FZ.clearBusy(src, 'boxing')
    end
    settleBets(r, winner)
    sync(r)
    SetTimeout(3000, function()
        if r.state ~= 'ended' then return end
        r.state, r.fighters, r.hp, r.endsAt = 'idle', {}, {}, nil
        sync(r)
    end)
end

local function startFight(r)
    r.state = 'fight'
    r.hp = { 100, 100 }
    r.endsAt = os.time() + cfg.RoundTime
    sync(r)
    CreateThread(function()
        local def = cfg.Rings[r.idx]
        while r.state == 'fight' do
            Wait(1000)
            for i, src in pairs(r.fighters) do
                local c = FZ.coords(src)
                if not c or #(c - def.center) > def.radius + 6.0 then
                    return endFight(r, i == 1 and 2 or 1, _L('box_left_ring'))
                end
            end
            if os.time() >= r.endsAt then
                local w = (r.hp[1] or 0) == (r.hp[2] or 0) and nil or ((r.hp[1] > r.hp[2]) and 1 or 2)
                return endFight(r, w, _L('box_points'))
            end
        end
    end)
end

FZ.callback('box:join', 2000, function(src, idx, corner, rent, method)
    idx, corner = FZ.int(idx, 1, #cfg.Rings), FZ.int(corner, 1, 2)
    if not idx or not corner then return false end
    local def = cfg.Rings[idx]
    if not FZ.isNear(src, def.corners[corner], 4.0) then return false end
    local r = ring(idx)
    if r.state ~= 'idle' and r.state ~= 'ready' then return false, _L('box_running') end
    if r.fighters[corner] or fighterRing[src] then return false, _L('seat_taken') end
    local hasGloves = Bridge.hasItem(src, Config.Items.boxingGloves)
    if not hasGloves then
        if rent ~= true then return false, _L('box_need_gloves') end
        if not FZ.pay(src, cfg.GloveRentPrice, method, 'Boxhandschuhe') then return false end
    end
    if not FZ.setBusy(src, 'boxing') then return false, _L('busy') end
    r.fighters[corner] = src
    fighterRing[src] = { idx = idx, corner = corner }
    r.state = 'ready'
    if r.fighters[1] and r.fighters[2] then
        r.state = 'betting'
        r.endsAt = os.time() + cfg.BetTime
        for _, s in ipairs(FZ.nearPlayers(def.center, 45.0)) do FZ.notify(s, _L('box_bets_open', cfg.BetTime), 'inform') end
        SetTimeout(cfg.BetTime * 1000, function() if r.state == 'betting' then startFight(r) end end)
    end
    sync(r)
    return true
end)

FZ.callback('box:bet', 1500, function(src, idx, fighter, amount, account)
    idx, fighter, amount = FZ.int(idx, 1, #cfg.Rings), FZ.int(fighter, 1, 2), FZ.int(amount, cfg.MinBet, cfg.MaxBet)
    if not idx or not fighter or not amount or not Shared.isAccount(account) then return false end
    local r = rings[idx]
    if not r or r.state ~= 'betting' then return false, _L('box_bets_closed') end
    if fighterRing[src] or r.bets[src] then return false, _L('box_bet_once') end
    if not FZ.isNear(src, cfg.Rings[idx].center, 25.0) then return false end
    if not FZ.Escrow.hold(tag(r), src, account, amount, 'Boxwette') then return false, _L('not_enough_money', Shared.formatMoney(amount)) end
    r.bets[src] = { fighter = fighter, amount = amount, account = account }
    sync(r)
    return true
end)

FZ.on('box:hp', 200, function(src, hp)
    local f = fighterRing[src]
    local r = f and rings[f.idx]
    if not r or r.state ~= 'fight' then return end
    hp = FZ.int(hp, 0, 100)
    -- HP kann nur sinken (Client kann sich nicht "heilen")
    if hp and hp < (r.hp[f.corner] or 100) then
        r.hp[f.corner] = hp
        FZ.emitMany(r.fighters, 'client:boxHp', r.hp)
    end
end)

FZ.on('box:ko', 1000, function(src)
    local f = fighterRing[src]
    local r = f and rings[f.idx]
    if not r or r.state ~= 'fight' then return end
    endFight(r, f.corner == 1 and 2 or 1, 'K.O.')
end)

FZ.on('box:leave', 1000, function(src)
    local f = fighterRing[src]
    local r = f and rings[f.idx]
    if not r then return end
    if r.state == 'fight' or r.state == 'betting' then return endFight(r, f.corner == 1 and 2 or 1, _L('box_forfeit')) end
    r.fighters[f.corner] = nil
    fighterRing[src] = nil
    FZ.clearBusy(src, 'boxing')
    FZ.emit(src, 'client:boxEnd', r.idx, false, true)
    if not r.fighters[1] and not r.fighters[2] then r.state = 'idle' end
    sync(r)
end)

FZ.onDrop(function(src)
    local f = fighterRing[src]
    local r = f and rings[f.idx]
    if r then
        if r.state == 'fight' or r.state == 'betting' then endFight(r, f.corner == 1 and 2 or 1, _L('box_forfeit'))
        else r.fighters[f.corner] = nil fighterRing[src] = nil if not next(r.fighters) then r.state = 'idle' end sync(r) end
    end
    -- Wetten eines getrennten Zuschauers bleiben im Pot (Totalisator) und werden regulär abgerechnet
end)
