if not Config.EnableDice then return end
-- WÜRFEL-DUELL (Server): Einladung, Treuhand, serverseitiger Wurf (2W6), Auszahlung
local cfg = Config.Dice
local duels, nextId = {}, 1
local pending = {} -- [src] = duelId (Host oder Gast)

Placeables.registerKind('dicecup', { item = Config.Items.diceCup })

local function cleanup(d)
    duels[d.id] = nil
    pending[d.host], pending[d.guest] = nil, nil
    FZ.clearBusy(d.host, 'dice')
    FZ.clearBusy(d.guest, 'dice')
end

FZ.callback('dice:invite', 2000, function(src, target, bet, number)
    target, bet, number = FZ.int(target), FZ.int(bet, cfg.MinBet, cfg.MaxBet), FZ.int(number, 2, 12)
    if not target or not bet or not number then return false, _L('dice_invalid') end
    if target == src or not GetPlayerName(target) then return false, _L('player_not_found') end
    if FZ.distance(src, target) > cfg.MaxDistance then return false, _L('dice_too_far') end
    if pending[src] or pending[target] then return false, _L('dice_pending') end
    if Bridge.getMoney(src, cfg.Account) < bet then return false, _L('not_enough_money', Shared.formatMoney(bet)) end
    if not FZ.setBusy(src, 'dice') then return false, _L('busy') end
    if not FZ.setBusy(target, 'dice') then FZ.clearBusy(src, 'dice') return false, _L('dice_target_busy') end
    local d = { id = nextId, host = src, guest = target, bet = bet, hostNum = number, state = 'invited' }
    nextId = nextId + 1
    duels[d.id], pending[src], pending[target] = d, d.id, d.id
    FZ.emit(target, 'client:diceInvite', d.id, Bridge.getName(src), bet, number, cfg.Account)
    SetTimeout(cfg.InviteTimeout * 1000, function()
        if duels[d.id] == d and d.state == 'invited' then
            FZ.notify(src, _L('dice_timeout'), 'error')
            cleanup(d)
        end
    end)
    return true
end)

FZ.on('dice:respond', 1000, function(src, id, accept, number)
    local d = duels[FZ.int(id) or -1]
    if not d or d.guest ~= src or d.state ~= 'invited' then return end
    if accept ~= true then
        FZ.notify(d.host, _L('declined'), 'error')
        return cleanup(d)
    end
    number = FZ.int(number, 2, 12)
    if not number then return cleanup(d) end
    if FZ.distance(d.host, d.guest) > cfg.MaxDistance + 2.0 then
        FZ.notify(src, _L('dice_too_far'), 'error')
        return cleanup(d)
    end
    local tag = 'dice:' .. d.id
    if not FZ.Escrow.hold(tag, d.host, cfg.Account, d.bet, 'Würfel-Einsatz') then
        FZ.notify(d.host, _L('not_enough_money', Shared.formatMoney(d.bet)), 'error')
        FZ.notify(d.guest, _L('dice_host_broke'), 'error')
        return cleanup(d)
    end
    if not FZ.Escrow.hold(tag, d.guest, cfg.Account, d.bet, 'Würfel-Einsatz') then
        FZ.Escrow.refund(tag)
        FZ.notify(d.guest, _L('not_enough_money', Shared.formatMoney(d.bet)), 'error')
        return cleanup(d)
    end
    d.state, d.guestNum = 'rolling', number
    local d1, d2 = math.random(1, 6), math.random(1, 6)
    local total = d1 + d2
    local watchers = FZ.nearPlayers(FZ.coords(d.host), 15.0)
    for _, s in ipairs(watchers) do FZ.emit(s, 'client:diceRoll', d.host, d.guest, d1, d2, d.hostNum, d.guestNum) end
    SetTimeout(3500, function()
        local w = Scoring.diceWinner(total, d.hostNum, d.guestNum)
        if w == 0 then
            FZ.Escrow.refund(tag)
            FZ.notify(d.host, _L('dice_tie', total), 'inform')
            FZ.notify(d.guest, _L('dice_tie', total), 'inform')
        else
            local winner = w == 1 and d.host or d.guest
            local loser = w == 1 and d.guest or d.host
            FZ.Escrow.clear(tag)
            if GetPlayerName(winner) then
                Bridge.addMoney(winner, cfg.Account, d.bet * 2, 'Würfel-Gewinn')
                FZ.notify(winner, _L('dice_won', total, Shared.formatMoney(d.bet * 2)), 'success')
            else
                -- Gewinner offline -> Duell ungültig, Verlierer erhält seinen Einsatz zurück
                Bridge.addMoney(loser, cfg.Account, d.bet, 'Würfel-Rückgabe')
                print(('^3[%s] Würfel-Duell: Gewinner %s offline, Einsatz %d verfallen^7'):format(RES, winner, d.bet))
            end
            if GetPlayerName(loser) then FZ.notify(loser, _L('dice_lost', total), 'error') end
        end
        cleanup(d)
    end)
end)

FZ.onDrop(function(src)
    local id = pending[src]
    local d = id and duels[id]
    if d and d.state == 'invited' then cleanup(d) end
end)
