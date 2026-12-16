if not Config.EnableDiving then return end
-- TAUCHEN (Client): erzwungene Ausrüstung, Sauerstoff-Anzeige, Schätze
local cfg = Config.Diving
local diving = false
local oxygen, savedOutfit, outfitList = 0, nil, nil
local props = {}
local treasurePoints = {}

local function attachGear()
    for _, p in pairs(props) do Utils.deleteEntity(p) end
    props.tank = Utils.attachProp(cache.ped, cfg.TankProp.model, cfg.TankProp.bone, cfg.TankProp.pos, cfg.TankProp.rot)
    props.mask = Utils.attachProp(cache.ped, cfg.MaskProp.model, cfg.MaskProp.bone, cfg.MaskProp.pos, cfg.MaskProp.rot)
end

local function gearIntact()
    for _, p in pairs(props) do
        if not DoesEntityExist(p) or not IsEntityAttachedToEntity(p, cache.ped) then return false end
    end
    return true
end

local function applyGear()
    local ped = cache.ped
    outfitList = CBridge.applyOutfit(cfg.Outfit, ped)
    attachGear()
    SetPedCanLosePropsOnDamage(ped, false, 0)
    SetEnableScuba(ped, true)
    SetPedMaxTimeUnderwater(ped, math.max(oxygen, 1) + 0.0)
end

local function removeGear()
    for k, p in pairs(props) do Utils.deleteEntity(p) props[k] = nil end
    SetEnableScuba(cache.ped, false)
    SetPedMaxTimeUnderwater(cache.ped, 10.0)
    SetPedCanLosePropsOnDamage(cache.ped, true, 0)
    CBridge.restoreOutfit(savedOutfit)
    savedOutfit, outfitList = nil, nil
end

local function treasureTargets(state)
    for _, p in ipairs(treasurePoints) do p:remove() end
    treasurePoints = {}
    if not state or not cfg.Treasures.enabled then return end
    for i, spot in ipairs(cfg.Treasures.spots) do
        treasurePoints[#treasurePoints + 1] = Utils.propPoint(cfg.Treasures.model, spot, (i * 47.0) % 360.0, {
            { name = 'fz_dive_treasure', label = _L('diving_treasure'), icon = 'gem', distance = 3.0, onSelect = function()
                if lib.progressBar({ duration = 5000, label = _L('diving_treasure_open'), canCancel = true, disable = { combat = true } }) then
                    local ok, loot = Utils.call('diving:treasure', i)
                    if ok then Utils.notify(_L('diving_treasure_found', loot), 'success')
                    elseif loot then Utils.notify(loot, 'error') end
                end
            end },
        }, 45.0)
    end
end

---------------------------------------------------------------------
-- Tauchgang
---------------------------------------------------------------------
local function beginDive(o2)
    if diving then return end
    diving, oxygen = true, o2
    savedOutfit = CBridge.saveOutfit()
    CBridge.lockOutfit(true)
    CBridge.disarm()
    -- Anziehen mit Animation, danach sitzt die Ausrüstung fest bis zum Ende an Land
    lib.progressBar({ duration = cfg.DressTime or 4000, label = _L('diving_dressing'), canCancel = false,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'clothingshirt', clip = 'try_shirt_positive_d' } })
    applyGear()
    treasureTargets(true)
    Utils.notify(_L('diving_started'), 'success')
    CreateThread(function()
        local used, lastReport, warned = 0, GetGameTimer(), false
        while diving do
            Wait(1000)
            local ped = cache.ped
            -- Erzwungene Ausrüstung (Kleidungsmenüs, Emotes, Schaden)
            if outfitList and (not CBridge.outfitMatches(outfitList, ped) or not gearIntact()) then
                applyGear()
                Utils.notify(_L('outfit_locked'), 'error')
            end
            SetPedCanLosePropsOnDamage(ped, false, 0)

            local under = IsPedSwimmingUnderWater(ped)
            if under and oxygen > 0 then
                oxygen = oxygen - 1
                used = used + 1
                SetPedMaxTimeUnderwater(ped, math.max(oxygen, 1) + 0.0)
                if oxygen <= cfg.LowOxygen and not warned then warned = true Utils.notify(_L('diving_low_oxygen'), 'error') end
                if oxygen <= 0 then
                    SetEnableScuba(ped, false)
                    SetPedMaxTimeUnderwater(ped, 5.0)
                    Utils.notify(_L('diving_tank_empty'), 'error')
                end
            end
            if IsEntityInWater(ped) or under then
                Utils.hud({ title = _L('diving_title'), bars = { { label = _L('oxygen'), value = math.floor(oxygen / cfg.TankSeconds * 100),
                    color = oxygen <= cfg.LowOxygen and '#ef4444' or '#38bdf8', text = ('%d:%02d'):format(oxygen // 60, oxygen % 60) } } })
            else
                Utils.hudHide()
            end
            if used > 0 and GetGameTimer() - lastReport >= 5000 then
                Utils.emit('diving:oxygen', used)
                used, lastReport = 0, GetGameTimer()
            end
        end
        if used > 0 then Utils.emit('diving:oxygen', used) end
        Utils.hudHide()
    end)
end

local function startDive(idx)
    if diving then return end
    local ok, o2 = Utils.call('diving:start', idx)
    if not ok then return o2 and Utils.notify(o2, 'error') end
    beginDive(o2)
end

Utils.on('client:diveBegin', function(o2) CreateThread(function() beginDive(o2) end) end)

local function stopDive()
    if not diving then return end
    if IsEntityInWater(cache.ped) or IsPedSwimming(cache.ped) then return Utils.notify(_L('diving_not_on_land'), 'error') end
    local ok, err = Utils.call('diving:stop', true)
    if not ok then return err and Utils.notify(err, 'error') end
    diving = false
    lib.progressBar({ duration = 3000, label = _L('diving_undressing'), canCancel = false,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'clothingshirt', clip = 'try_shirt_negative_a' } })
    CBridge.lockOutfit(false)
    removeGear()
    treasureTargets(false)
    Utils.notify(_L('diving_ended'), 'success')
end

RegisterCommand('tauchenbeenden', stopDive, false)
Utils.on('client:diveStopRequest', function() CreateThread(stopDive) end)

---------------------------------------------------------------------
-- Shop
---------------------------------------------------------------------
local function shopMenu(idx)
    local function buy(what)
        local method = Utils.choosePayment(cfg.Prices[what])
        if not method then return end
        local ok, err = Utils.call('diving:buy', idx, what, method)
        if ok then Utils.notify(_L('bought'), 'success') elseif err then Utils.notify(err, 'error') end
    end
    lib.registerContext({ id = 'fz_dive_shop', title = cfg.Shops[idx].label, options = {
        { title = _L('diving_buy_suit'), description = Shared.formatMoney(cfg.Prices.divingSuit), icon = 'shirt', onSelect = function() buy('divingSuit') end },
        { title = _L('diving_buy_mask'), description = Shared.formatMoney(cfg.Prices.divingMask), icon = 'mask', onSelect = function() buy('divingMask') end },
        { title = _L('diving_buy_tank'), description = Shared.formatMoney(cfg.Prices.oxygenTank), icon = 'fire-extinguisher', onSelect = function() buy('oxygenTank') end },
        { title = _L('diving_refill'), description = Shared.formatMoney(cfg.Prices.refill), icon = 'gas-pump', onSelect = function()
            local method = Utils.choosePayment(cfg.Prices.refill)
            if not method then return end
            local ok, err = Utils.call('diving:refill', idx, method)
            if ok then Utils.notify(_L('diving_refilled'), 'success') elseif err then Utils.notify(err, 'error') end
        end },
        { title = _L('diving_rent'), description = _L('diving_rent_desc', Shared.formatMoney(cfg.RentPrice), Shared.formatMoney(cfg.RentDeposit)), icon = 'handshake', onSelect = function()
            local method = Utils.choosePayment(cfg.RentPrice + cfg.RentDeposit)
            if not method then return end
            local ok, err = Utils.call('diving:rent', idx, method)
            if ok then Utils.notify(_L('diving_rented'), 'success') elseif err then Utils.notify(err, 'error') end
        end },
        { title = _L('diving_return'), icon = 'rotate-left', onSelect = function()
            local ok, err = Utils.call('diving:returnRent', idx)
            if ok then Utils.notify(_L('diving_returned'), 'success') elseif err then Utils.notify(err, 'error') end
        end },
    } })
    lib.showContext('fz_dive_shop')
end

for idx, shop in ipairs(cfg.Shops) do
    Utils.pedPoint(shop.ped, cfg.PedModel, {
        { name = 'fz_dive_shop', label = _L('diving_shop'), icon = 'store', onSelect = function() shopMenu(idx) end },
        { name = 'fz_dive_start', label = _L('diving_start'), icon = 'person-swimming', onSelect = function() startDive(idx) end, canInteract = function() return not diving end },
        { name = 'fz_dive_stop', label = _L('diving_stop'), icon = 'person-walking', onSelect = stopDive, canInteract = function() return diving end },
    }, 'WORLD_HUMAN_CLIPBOARD', { sprite = 597, color = 3, label = _L('diving_title') })
end

-- Nach Tod/Respawn Ausrüstung wieder anlegen (Sitzung läuft weiter, bis an Land beendet)
lib.onCache('ped', function()
    if diving then SetTimeout(500, applyGear) end
end)

AddEventHandler('onResourceStop', function(res)
    if res == RES and diving then removeGear() end
end)
