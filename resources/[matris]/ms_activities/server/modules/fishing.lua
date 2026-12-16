if not Config.EnableFishing then return end
-- ANGELN (Server): Zonenprüfung, Köder-Verbrauch, Fang-Ermittlung, Verkauf
local cfg = Config.Fishing
local casts = {} -- [src] = { fish, weight, biteAt, token }

local function zoneAt(src, inBoat)
    local c = FZ.coords(src)
    if not c then return nil end
    for _, z in ipairs(cfg.Zones) do
        if z.type == 'sphere' and #(c - z.coords) <= z.radius then return z.id end
    end
    if inBoat then
        for _, z in ipairs(cfg.Zones) do
            if z.type == 'boat' then
                local veh = GetVehiclePedIsIn(GetPlayerPed(src), false)
                -- Hochsee: im Boot und weit genug von allen Küsten-Zonen
                if veh ~= 0 and GetVehicleType(veh) == 'boat' then
                    local far = true
                    for _, other in ipairs(cfg.Zones) do
                        if other.type == 'sphere' and #(c - other.coords) < z.minDistance then far = false end
                    end
                    if far and math.abs(c.z) < 15.0 then return z.id end
                end
            end
        end
    end
end

local function pickFish(zone, bait)
    local pool = {}
    for _, f in ipairs(cfg.Fish) do
        if f.zones[zone] then
            local r = cfg.Rarity[f.rarity]
            pool[#pool + 1] = { fish = f, weight = r.weight * (cfg.Baits[bait].bonus[f.rarity] or 1.0) }
        end
    end
    local pick = Shared.weighted(pool)
    return pick and pick.fish
end

FZ.callback('fish:cast', 2500, function(src, bait, inBoat)
    if not cfg.Baits[bait] then return false end
    if casts[src] then return false end
    if not Bridge.hasItem(src, Config.Items.fishingRod) then return false, _L('fish_no_rod') end
    if not Bridge.hasItem(src, bait) then return false, _L('fish_no_bait') end
    local zone = zoneAt(src, inBoat == true)
    if not zone then return false, _L('fish_no_zone') end
    if not FZ.setBusy(src, 'fishing') then return false, _L('busy') end
    Bridge.removeItem(src, bait, 1)
    local fish = pickFish(zone, bait)
    if not fish then FZ.clearBusy(src, 'fishing') return false end
    local bite = math.random(cfg.BiteTime[1] * 1000, cfg.BiteTime[2] * 1000)
    local token = math.random(100000, 999999)
    casts[src] = {
        fish = fish, token = token, biteAt = GetGameTimer() + bite, pos = FZ.coords(src),
        weight = Shared.round(fish.weight[1] + (math.random() ^ 2) * (fish.weight[2] - fish.weight[1]), 2),
    }
    return true, token, bite, cfg.Rarity[fish.rarity].difficulty
end)

FZ.callback('fish:reel', 1000, function(src, token, success)
    local c = casts[src]
    casts[src] = nil
    FZ.clearBusy(src, 'fishing')
    if not c or c.token ~= FZ.int(token) then return false end
    if GetGameTimer() < c.biteAt - 300 then return FZ.flag(src, 'fishing', 'Einholen vor dem Biss') end
    if GetGameTimer() > c.biteAt + 60000 then return false end
    if not FZ.isNear(src, c.pos, 8.0) then return false end
    if success ~= true then return false, _L('fish_escaped') end
    local meta = { weight = c.weight, rarity = c.fish.rarity, description = _L('fish_meta', c.weight, cfg.Rarity[c.fish.rarity].label) }
    if not Bridge.addItem(src, c.fish.item, 1, meta) then return false, _L('cant_carry') end
    return true, Bridge.getItemLabel(c.fish.item), c.weight, c.fish.rarity
end)

FZ.on('fish:cancel', 500, function(src)
    casts[src] = nil
    FZ.clearBusy(src, 'fishing')
end)

FZ.callback('fish:sell', 3000, function(src, idx)
    idx = FZ.int(idx, 1, #cfg.SellPeds)
    if not idx or not FZ.isNear(src, cfg.SellPeds[idx].coords, 5.0) then return false end
    local total, count = 0, 0
    for _, f in ipairs(cfg.Fish) do
        for _, s in ipairs(Bridge.getItemSlots(src, f.item)) do
            local w = tonumber(s.metadata.weight) or (f.weight[1] + f.weight[2]) / 2
            if Bridge.removeItem(src, f.item, s.count, nil, s.slot) then
                total = total + math.floor(f.price * w * s.count)
                count = count + s.count
            end
        end
    end
    if count == 0 then return false, _L('fish_nothing') end
    Bridge.addMoney(src, 'cash', total, 'Fischverkauf')
    return true, count, total
end)

Bridge.registerUsable(Config.Items.fishingRod, function(src)
    if FZ.getBusy(src) then return FZ.notify(src, _L('busy'), 'error') end
    FZ.emit(src, 'client:fishStart')
end)

FZ.onDrop(function(src) casts[src] = nil end)
