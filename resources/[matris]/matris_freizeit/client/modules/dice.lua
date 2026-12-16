if not Config.EnableDice then return end
-- WÜRFEL-DUELL (Client): ox_target auf Spieler + platzierbarer Würfelbecher, Dialoge, Würfel-Animation
local cfg = Config.Dice

local function invite(targetServerId)
    local input = lib.inputDialog(_L('dice_title'), {
        { type = 'number', label = _L('bet_amount', cfg.MinBet, cfg.MaxBet), min = cfg.MinBet, max = cfg.MaxBet, required = true, default = cfg.MinBet },
        { type = 'number', label = _L('dice_your_number'), min = 2, max = 12, required = true, default = 7 },
    })
    if not input then return end
    local ok, err = Utils.call('dice:invite', targetServerId, math.floor(input[1]), math.floor(input[2]))
    if ok then Utils.notify(_L('invite_sent'), 'inform') elseif err then Utils.notify(err, 'error') end
end

Target.addGlobalPlayer({
    { name = 'fz_dice_duel', label = _L('dice_title'), icon = 'dice', distance = cfg.MaxDistance, onSelect = function(entity)
        local player = NetworkGetPlayerIndexFromPed(entity)
        if player == -1 then return end
        invite(GetPlayerServerId(player))
    end },
}, 'wuerfeln')

Utils.on('client:diceInvite', function(id, hostName, bet, hostNumber, account)
    local answer = lib.alertDialog({
        header = _L('dice_title'),
        content = _L('dice_invite_text', hostName, Shared.formatMoney(bet), Shared.accountLabel(account), hostNumber),
        centered = true, cancel = true, labels = { confirm = _L('accept'), cancel = _L('decline') },
    })
    if answer ~= 'confirm' then return Utils.emit('dice:respond', id, false) end
    local input = lib.inputDialog(_L('dice_title'), {
        { type = 'number', label = _L('dice_your_number'), description = _L('dice_host_number', hostNumber), min = 2, max = 12, required = true, default = 7 },
    })
    if not input then return Utils.emit('dice:respond', id, false) end
    Utils.emit('dice:respond', id, true, math.floor(input[1]))
end)

Utils.on('client:diceRoll', function(hostSrc, guestSrc, d1, d2, hostNum, guestNum)
    local me = cache.serverId
    if me == hostSrc or me == guestSrc then
        Utils.playAnim(cache.ped, cfg.Anim.dict, cfg.Anim.clip, 48, 2000)
        PlaySoundFrontend(-1, 'DiceRoll', 'DLC_VW_Casino_Dice_Sounds', true)
    end
    local hostName = GetPlayerName(GetPlayerFromServerId(hostSrc))
    local guestName = GetPlayerName(GetPlayerFromServerId(guestSrc))
    Utils.nui('dice', { d1 = d1, d2 = d2, players = { { name = hostName, number = hostNum }, { name = guestName, number = guestNum } } })
end)

-- Platzierbarer Würfelbecher: Duell mit Spieler in der Nähe starten
Placeables.registerKind('dicecup', {
    model = cfg.CupModel, label = _L('dice_cup'),
    options = function()
        return { { name = 'fz_dicecup', label = _L('dice_title'), icon = 'dice', onSelect = function()
            local players = lib.getNearbyPlayers(GetEntityCoords(cache.ped), cfg.MaxDistance, false)
            if #players == 0 then return Utils.notify(_L('dice_no_players'), 'error') end
            local opts = {}
            for _, p in ipairs(players) do
                local sid = GetPlayerServerId(p.id)
                opts[#opts + 1] = { value = sid, label = ('%s (ID %d)'):format(GetPlayerName(p.id), sid) }
            end
            local input = lib.inputDialog(_L('dice_title'), { { type = 'select', label = _L('dice_choose_player'), options = opts, required = true } })
            if input then invite(input[1]) end
        end } }
    end,
})
