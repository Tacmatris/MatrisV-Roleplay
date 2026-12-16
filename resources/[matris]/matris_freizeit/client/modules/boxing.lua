if not Config.EnableBoxing then return end
-- BOXRING & MMA (Client): Handschuh-Outfit, Waffensperre, virtuelle HP (kein Tod), K.O.-Erkennung
local cfg = Config.Boxing
local states = {}
local fighting -- { idx, corner }
local savedOutfit

local function myState() return fighting and states[fighting.idx] end

local function prepare(idx, corner)
    fighting = { idx = idx, corner = corner }
    local c = cfg.Rings[idx].corners[corner]
    SetEntityCoords(cache.ped, c.x, c.y, c.z - 1.0, false, false, false, false)
    SetEntityHeading(cache.ped, c.w)
    CBridge.disarm()
    CBridge.lockInventory(true)
    savedOutfit = CBridge.saveOutfit()
    CBridge.applyOutfit(cfg.GloveOutfit)
end

local function release(teleport)
    if not fighting then return end
    local idx = fighting.idx
    fighting = nil
    CBridge.lockInventory(false)
    CBridge.restoreOutfit(savedOutfit)
    savedOutfit = nil
    SetPlayerMeleeWeaponDamageModifier(PlayerId(), 1.0)
    SetEntityHealth(cache.ped, GetEntityMaxHealth(cache.ped))
    ClearPedBloodDamage(cache.ped)
    Utils.hudHide()
    if teleport then
        local e = cfg.Rings[idx].exit
        Utils.fadeTeleport(vector3(e.x, e.y, e.z - 1.0), e.w)
    end
end

local function fightLoop()
    local ped = cache.ped
    local full = GetEntityMaxHealth(ped)
    SetEntityHealth(ped, full)
    local vhp, maxV = 100.0, 100.0
    local lastSent, lastHud = 100, 0
    local ko = maxV * cfg.KnockoutPercent / 100.0
    while fighting and myState() and myState().state == 'fight' do
        Wait(0)
        ped = cache.ped
        -- Waffen-Sperre
        DisablePlayerFiring(PlayerId(), true)
        DisableControlAction(0, 37, true)  -- Waffenrad
        DisableControlAction(0, 157, true) DisableControlAction(0, 158, true) DisableControlAction(0, 160, true)
        if GetSelectedPedWeapon(ped) ~= `WEAPON_UNARMED` then SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true) end
        SetPlayerMeleeWeaponDamageModifier(PlayerId(), cfg.MeleeDamage)
        -- Virtuelle HP: echter Schaden wird sofort zurückgesetzt -> Tod unmöglich
        local h = GetEntityHealth(ped)
        if h < full then
            vhp = math.max(0.0, vhp - (full - h) * (100.0 / (full - 100)))
            SetEntityHealth(ped, full)
        end
        if math.floor(vhp) < lastSent then
            lastSent = math.floor(vhp)
            Utils.emit('box:hp', lastSent)
        end
        if vhp <= ko then
            Utils.emit('box:ko')
            SetPedToRagdoll(ped, 4000, 4000, 0, false, false, false)
            break
        end
        if GetGameTimer() - lastHud > 150 then
            lastHud = GetGameTimer()
            local st = myState()
            local opp = fighting.corner == 1 and 2 or 1
            Utils.hud({ title = cfg.Rings[fighting.idx].label, lines = { { label = _L('time_left'), value = ('%ds'):format(math.max(0, math.ceil(((st.endsLocal or 0) - GetGameTimer()) / 1000))) } },
                bars = {
                    { label = _L('box_you'), value = math.floor(vhp), color = '#22c55e' },
                    { label = st.names[opp] or '?', value = st.hp[opp] or 100, color = '#ef4444' },
                } })
        end
    end
end

Utils.on('client:boxState', function(st)
    local prev = states[st.idx]
    st.endsLocal = st.remaining and (GetGameTimer() + st.remaining * 1000) or nil
    states[st.idx] = st
    if not fighting or fighting.idx ~= st.idx then return end
    if st.state == 'fight' and (not prev or prev.state ~= 'fight') then
        CreateThread(function()
            Utils.countdown(3)
            fightLoop()
        end)
    end
end)

Utils.on('client:boxHp', function(hp)
    local st = myState()
    if st then st.hp = hp end
end)

Utils.on('client:boxEnd', function(idx, won, draw)
    if not fighting or fighting.idx ~= idx then return end
    SetTimeout(won and 500 or 3500, function() release(true) end)
end)

local function join(idx, corner)
    local rent = false
    local method = 'cash'
    local hasGloves = CBridge.oxInventory and (exports.ox_inventory:Search('count', Config.Items.boxingGloves) or 0) > 0
    if not hasGloves then
        rent = Utils.confirm(_L('box_title'), _L('box_rent_gloves', Shared.formatMoney(cfg.GloveRentPrice)))
        if not rent and CBridge.oxInventory then return end
        if rent then method = Utils.choosePayment(cfg.GloveRentPrice) if not method then return end end
    end
    local ok, err = Utils.call('box:join', idx, corner, rent, method)
    if not ok then return err and Utils.notify(err, 'error') end
    prepare(idx, corner)
    Utils.notify(_L('box_waiting'), 'inform')
end

local function bet(idx)
    local st = states[idx]
    if not st or st.state ~= 'betting' then return end
    local input = lib.inputDialog(_L('box_bet_title'), {
        { type = 'select', label = _L('box_fighter'), required = true, options = { { value = 1, label = st.names[1] or '?' }, { value = 2, label = st.names[2] or '?' } } },
        { type = 'number', label = _L('bet_amount', cfg.MinBet, cfg.MaxBet), min = cfg.MinBet, max = cfg.MaxBet, required = true },
        { type = 'select', label = _L('currency'), default = 'cash', options = { { value = 'cash', label = _L('acc_cash') }, { value = 'bank', label = _L('acc_bank') }, { value = 'chips', label = _L('acc_chips') } } },
    })
    if not input then return end
    local ok, err = Utils.call('box:bet', idx, input[1], math.floor(input[2]), input[3])
    if ok then Utils.notify(_L('bet_placed'), 'success') elseif err then Utils.notify(err, 'error') end
end

for idx, r in ipairs(cfg.Rings) do
    Utils.blip(r.center, 311, 1, r.label)
    for corner, c in ipairs(r.corners) do
        Target.addSphere(c.xyz, 0.9, {
            { name = 'fz_box_join', label = _L('box_join', corner), icon = 'hand-fist', onSelect = function() join(idx, corner) end,
              canInteract = function() return not fighting end },
            { name = 'fz_box_leave', label = _L('leave'), icon = 'right-from-bracket', onSelect = function() Utils.emit('box:leave') release(false) end,
              canInteract = function() return fighting and fighting.idx == idx end },
        })
    end
    Target.addSphere(r.center, r.radius, {
        { name = 'fz_box_bet', label = _L('box_bet_title'), icon = 'coins', distance = r.radius + 8.0, onSelect = function() bet(idx) end,
          canInteract = function() return not fighting and states[idx] and states[idx].state == 'betting' end },
    })
end

AddEventHandler('onResourceStop', function(res) if res == RES and fighting then release(false) end end)
