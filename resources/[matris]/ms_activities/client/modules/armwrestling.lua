if not Config.EnableArmWrestling then return end
-- ARMDRÜCKEN (Client): Sitzen, synchronisierte Animation, Tasten-Duell, Neigungsanzeige
local cfg = Config.ArmWrestling
local A = cfg.Anim
local states = {}
local mySeat -- { idx, seat }

local function seatPos(idx, seat)
    local t = cfg.Tables[idx].coords
    local y = seat == 'a' and -0.62 or 0.62
    local pos = Shared.offset(t.xyz, t.w, 0.0, y, 0.0)
    local heading = seat == 'a' and t.w or (t.w + 180.0) % 360.0
    return pos, heading
end

local function sweepClip() return mySeat.seat == 'a' and A.sweepA or A.sweepB end

local function setTiltAnim(tilt)
    if not mySeat then return end
    -- Phase 0..1: 0 = verliert, 1 = gewinnt (aus eigener Sicht)
    local own = mySeat.seat == 'a' and tilt or -tilt
    local phase = Shared.clamp((own + cfg.WinThreshold) / (cfg.WinThreshold * 2), 0.0, 1.0)
    if not IsEntityPlayingAnim(cache.ped, A.dict, sweepClip(), 3) then
        TaskPlayAnim(cache.ped, A.dict, sweepClip(), 8.0, -8.0, -1, 2, phase, false, false, false)
    end
    SetEntityAnimCurrentTime(cache.ped, A.dict, sweepClip(), phase)
    SetEntityAnimSpeed(cache.ped, A.dict, sweepClip(), 0.0)
    Utils.hud({ title = _L('arm_title'), bars = { { label = _L('arm_tilt'), value = math.floor(phase * 100), color = phase >= 0.5 and '#22c55e' or '#ef4444', marker = 50 } } })
end

local function duel()
    local taps, lastSend, nextSkill = 0, GetGameTimer(), GetGameTimer() + math.random(3000, 6000)
    lib.showTextUI(_L('arm_help'), { position = 'left-center' })
    CreateThread(function()
        while mySeat and states[mySeat.idx] and states[mySeat.idx].state == 'duel' do
            Wait(500)
            if GetGameTimer() >= nextSkill then
                local keys = { 'w', 'a', 's', 'd' }
                local ok = lib.skillCheck({ 'medium' }, { keys[math.random(#keys)] })
                Utils.emit('arm:skill', ok)
                nextSkill = GetGameTimer() + math.random(3500, 7000)
            end
        end
    end)
    while mySeat and states[mySeat.idx] and states[mySeat.idx].state == 'duel' do
        Wait(0)
        DisableControlAction(0, 22, true)
        if IsDisabledControlJustPressed(0, 22) then taps = taps + 1 end
        if GetGameTimer() - lastSend >= 250 then
            if taps > 0 then Utils.emit('arm:tap', taps) end
            taps, lastSend = 0, GetGameTimer()
        end
    end
    lib.hideTextUI()
end

local function sit(idx, seat)
    if mySeat then return end
    local ok, err = Utils.call('arm:sit', idx, seat)
    if not ok then return err and Utils.notify(err, 'error') end
    mySeat = { idx = idx, seat = seat }
    CBridge.disarm()
    local pos, heading = seatPos(idx, seat)
    SetEntityCoords(cache.ped, pos.x, pos.y, pos.z - 1.0, false, false, false, false)
    SetEntityHeading(cache.ped, heading)
    FreezeEntityPosition(cache.ped, true)
    Utils.playAnim(cache.ped, A.dict, A.idle, 1)
    Utils.notify(_L('arm_seated'), 'inform')
end

local function standUp()
    if not mySeat then return end
    Utils.emit('arm:stand')
    mySeat = nil
    FreezeEntityPosition(cache.ped, false)
    ClearPedTasks(cache.ped)
    Utils.hudHide()
    lib.hideTextUI()
end

local function challenge()
    local input = lib.inputDialog(_L('arm_challenge'), {
        { type = 'number', label = _L('bet_optional', cfg.MinBet, cfg.MaxBet), min = 0, max = cfg.MaxBet, default = 0 },
        { type = 'select', label = _L('currency'), default = 'cash', options = { { value = 'cash', label = _L('acc_cash') }, { value = 'bank', label = _L('acc_bank') }, { value = 'chips', label = _L('acc_chips') } } },
    })
    if not input then return end
    local ok, err = Utils.call('arm:challenge', math.floor(input[1] or 0), input[2])
    if ok then Utils.notify(_L('invite_sent'), 'inform') elseif err then Utils.notify(err, 'error') end
end

Utils.on('client:armState', function(st)
    local prev = states[st.idx]
    states[st.idx] = st
    if not mySeat or mySeat.idx ~= st.idx then return end
    if st.state == 'countdown' and (not prev or prev.state ~= 'countdown') then
        CreateThread(function() Utils.countdown(3) end)
    elseif st.state == 'duel' and (not prev or prev.state ~= 'duel') then
        CreateThread(duel)
    elseif st.state == 'idle' then
        Utils.hudHide()
        if not IsEntityPlayingAnim(cache.ped, A.dict, A.idle, 3) then Utils.playAnim(cache.ped, A.dict, A.idle, 1) end
    end
end)

Utils.on('client:armTilt', function(idx, tilt)
    if mySeat and mySeat.idx == idx then setTiltAnim(tilt) end
end)

Utils.on('client:armResult', function(idx, winnerSeat)
    if not mySeat or mySeat.idx ~= idx then return end
    local won = winnerSeat == mySeat.seat
    local clip = mySeat.seat == 'a' and (won and A.winA or A.loseA) or (won and A.winB or A.loseB)
    Utils.playAnim(cache.ped, A.dict, clip, 0, 3500)
    SetTimeout(3600, function() if mySeat then Utils.playAnim(cache.ped, A.dict, A.idle, 1) end end)
    Utils.hudHide()
end)

Utils.on('client:armInvite', function(idx, name, bet, account)
    local text = bet > 0 and _L('arm_invite_bet', name, Shared.formatMoney(bet), Shared.accountLabel(account)) or _L('arm_invite', name)
    Utils.emit('arm:respond', Utils.confirm(_L('arm_title'), text))
end)

for idx, t in ipairs(cfg.Tables) do
    local options = {
        { name = 'fz_arm_a', label = _L('arm_sit'), icon = 'chair', onSelect = function()
            local st = states[idx]
            sit(idx, (st and st.seats and st.seats.a) and 'b' or 'a')
        end, canInteract = function() return not mySeat end },
        { name = 'fz_arm_challenge', label = _L('arm_challenge'), icon = 'hand-fist', onSelect = challenge,
          canInteract = function() return mySeat and mySeat.idx == idx and states[idx] and states[idx].state == 'idle' end },
        { name = 'fz_arm_stand', label = _L('stand_up'), icon = 'person-walking', onSelect = standUp,
          canInteract = function() return mySeat and mySeat.idx == idx end },
    }
    if cfg.SpawnTables then
        Utils.propPoint(cfg.TableModel, vector3(t.coords.x, t.coords.y, t.coords.z), t.coords.w, options, 50.0)
    else
        Target.addSphere(t.coords.xyz, 1.0, options)
    end
end

RegisterCommand('aufstehen', standUp, false)
AddEventHandler('onResourceStop', function(res) if res == RES and mySeat then FreezeEntityPosition(cache.ped, false) end end)
