if not Config.EnableDiving then return end
-- TAUCHEN (Server): Shop/Verleih, Sitzung, Sauerstoff, Inventar-Sperre, Schätze
local cfg = Config.Diving
local I = Config.Items
local sessions, rentals, treasureCd = {}, {}, {}
local DIVE_ITEMS = { [I.divingSuit] = true, [I.divingMask] = true, [I.oxygenTank] = true }

local function hasGear(src)
    return Bridge.hasItem(src, I.divingSuit) and Bridge.hasItem(src, I.divingMask) and Bridge.hasItem(src, I.oxygenTank)
end

--- Flasche mit dem meisten Sauerstoff
local function bestTank(src)
    local best
    for _, s in ipairs(Bridge.getItemSlots(src, I.oxygenTank)) do
        local o = tonumber(s.metadata.oxygen) or cfg.TankSeconds
        if not best or o > best.oxygen then best = { slot = s.slot, oxygen = o, metadata = s.metadata } end
    end
    return best
end

local function nearShop(src, idx)
    local shop = cfg.Shops[idx]
    return shop and FZ.isNear(src, shop.ped, 5.0)
end

local function tankMeta(oxygen)
    return { oxygen = math.floor(oxygen), durability = math.floor(oxygen / cfg.TankSeconds * 100) }
end

---------------------------------------------------------------------
-- Shop & Verleih
---------------------------------------------------------------------
FZ.callback('diving:buy', 1500, function(src, idx, what, method)
    idx = FZ.int(idx, 1, #cfg.Shops)
    if not idx or not nearShop(src, idx) then return false end
    local price = cfg.Prices[what]
    if not price or what == 'refill' or not I[what] then return false end
    if not Bridge.canCarry(src, I[what], 1) then return false, _L('cant_carry') end
    if not FZ.pay(src, price, method, 'Tauchshop') then return false end
    Bridge.addItem(src, I[what], 1, what == 'oxygenTank' and tankMeta(cfg.TankSeconds) or nil)
    return true
end)

FZ.callback('diving:rent', 2000, function(src, idx, method)
    idx = FZ.int(idx, 1, #cfg.Shops)
    if not idx or not nearShop(src, idx) then return false end
    if rentals[src] then return false, _L('diving_already_rented') end
    if not FZ.pay(src, cfg.RentPrice + cfg.RentDeposit, method, 'Tauchausrüstung Verleih') then return false end
    Bridge.addItem(src, I.divingSuit, 1, { rented = true })
    Bridge.addItem(src, I.divingMask, 1, { rented = true })
    Bridge.addItem(src, I.oxygenTank, 1, { rented = true, oxygen = cfg.TankSeconds, durability = 100 })
    rentals[src] = { method = method }
    return true
end)

FZ.callback('diving:returnRent', 2000, function(src, idx)
    idx = FZ.int(idx, 1, #cfg.Shops)
    if not idx or not nearShop(src, idx) then return false end
    local r = rentals[src]
    if not r then return false, _L('diving_no_rental') end
    if sessions[src] then return false, _L('diving_end_first') end
    if not hasGear(src) then return false, _L('diving_gear_missing') end
    Bridge.removeItem(src, I.divingSuit, 1)
    Bridge.removeItem(src, I.divingMask, 1)
    Bridge.removeItem(src, I.oxygenTank, 1)
    Bridge.addMoney(src, r.method, cfg.RentDeposit, 'Tauch-Kaution')
    rentals[src] = nil
    return true
end)

FZ.callback('diving:refill', 1500, function(src, idx, method)
    idx = FZ.int(idx, 1, #cfg.Shops)
    if not idx or not nearShop(src, idx) then return false end
    if sessions[src] then return false, _L('diving_end_first') end
    local tank = bestTank(src)
    if not tank then return false, _L('missing_item') end
    if not FZ.pay(src, cfg.Prices.refill, method, 'Flasche füllen') then return false end
    -- alle Flaschen füllen
    for _, s in ipairs(Bridge.getItemSlots(src, I.oxygenTank)) do
        local meta = s.metadata or {}
        meta.oxygen, meta.durability = cfg.TankSeconds, 100
        if s.slot then Bridge.setMetadata(src, s.slot, meta) end
    end
    return true
end)

---------------------------------------------------------------------
-- Tauchgang
---------------------------------------------------------------------
--- Tauchgang beginnen (Ausrüstung prüfen, Sauerstoff der besten Flasche übernehmen)
local function beginSession(src)
    if sessions[src] then return false end
    if not hasGear(src) then return false, _L('diving_gear_missing') end
    local tank = bestTank(src)
    if tank.oxygen <= 0 then return false, _L('diving_tank_empty') end
    if not FZ.setBusy(src, 'diving') then return false, _L('busy') end
    sessions[src] = { oxygen = tank.oxygen, slot = tank.slot, meta = tank.metadata or {}, last = os.time() }
    Player(src).state:set('freizeitDiving', true, true)
    return true, tank.oxygen
end

FZ.callback('diving:start', 2000, function(src, idx)
    idx = FZ.int(idx, 1, #cfg.Shops)
    if not idx or not nearShop(src, idx) then return false end
    return beginSession(src)
end)

-- Taucheranzug benutzen: Ausrüstung anziehen (Maske + Flasche müssen dabei sein) bzw. wieder ablegen
Bridge.registerUsable(I.divingSuit, function(src)
    if sessions[src] then return FZ.emit(src, 'client:diveStopRequest') end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return FZ.notify(src, _L('not_in_vehicle'), 'error') end
    local ok, res = beginSession(src)
    if not ok then return res and FZ.notify(src, res, 'error') end
    FZ.emit(src, 'client:diveBegin', res)
end)

FZ.on('diving:oxygen', 3000, function(src, used)
    local s = sessions[src]
    if not s then return end
    used = FZ.num(used, 0, 120)
    if not used then return end
    local now = os.time()
    -- Verbrauch darf nicht höher sein als die vergangene Zeit, aber auch nicht negativ (kein "Auffüllen")
    used = math.min(used, now - s.last + 1)
    s.last = now
    s.oxygen = math.max(0, s.oxygen - used)
end)

local function endSession(src)
    local s = sessions[src]
    if not s then return end
    sessions[src] = nil
    if GetPlayerName(src) then
        if s.slot then
            local meta = s.meta
            local m = tankMeta(s.oxygen)
            meta.oxygen, meta.durability = m.oxygen, m.durability
            Bridge.setMetadata(src, s.slot, meta)
        end
        Player(src).state:set('freizeitDiving', false, true)
    end
    FZ.clearBusy(src, 'diving')
end

FZ.callback('diving:stop', 1500, function(src, onLand)
    if not sessions[src] then return false end
    local c = FZ.coords(src)
    local atShop = false
    for i in ipairs(cfg.Shops) do if nearShop(src, i) then atShop = true end end
    -- Beenden nur an Land: am Shop ODER deutlich über Meereshöhe und laut Client nicht im Wasser
    if not atShop and not (onLand == true and c and c.z > 2.0 and GetVehiclePedIsIn(GetPlayerPed(src), false) == 0) then
        return false, _L('diving_not_on_land')
    end
    endSession(src)
    return true
end)

---------------------------------------------------------------------
-- Schätze
---------------------------------------------------------------------
FZ.callback('diving:treasure', 3000, function(src, spot)
    local t = cfg.Treasures
    spot = FZ.int(spot, 1, #t.spots)
    if not t.enabled or not spot or not sessions[src] then return false end
    if not FZ.isNear(src, t.spots[spot], 6.0) then return FZ.flag(src, 'diving', 'Schatz aus Distanz') end
    local key = Bridge.getIdentifier(src) .. ':' .. spot
    if treasureCd[key] and os.time() < treasureCd[key] then return false, _L('diving_treasure_empty') end
    treasureCd[key] = os.time() + t.cooldown
    local loot = Shared.weighted(t.loot)
    if loot.money then
        local amount = math.random(loot.money[1], loot.money[2])
        Bridge.addMoney(src, 'cash', amount, 'Tauchschatz')
        return true, Shared.formatMoney(amount)
    end
    local amount = math.random(loot.amount[1], loot.amount[2])
    if not Bridge.addItem(src, loot.item, amount) then return false, _L('cant_carry') end
    return true, ('%dx %s'):format(amount, Bridge.getItemLabel(loot.item))
end)

---------------------------------------------------------------------
-- Inventar-Sperre (ox_inventory): Ausrüstung kann während des Tauchgangs
-- weder abgelegt, verschoben, gegeben noch fallengelassen werden.
---------------------------------------------------------------------
if Bridge.inventory == 'ox_inventory' then
    exports.ox_inventory:registerHook('swapItems', function(payload)
        local src = payload.source
        if not sessions[src] then return true end
        if payload.fromType == 'player' and payload.fromInventory == src and payload.toInventory ~= src then
            FZ.notify(src, _L('outfit_locked'), 'error')
            return false
        end
        return true
    end, { itemFilter = DIVE_ITEMS })
end

FZ.onDrop(function(src)
    endSession(src)
    rentals[src] = nil
end)
