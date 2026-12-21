--[[
    rm_civil_licenses :: server/sanitation.lua
    Sanitaetsdienst: Muell & Kadaver tauchen an festen Stellen auf (GlobalState nur bei Aenderung), Aufraeumen bezahlt
    die Stadtkasse (mit civil.sanitation x ServiceFactor). Abdeckerei kauft Kleintier-Kadaver.
    Zu viel Unrat in einer Stadt -> Seuchen-Ticks (Krankheit ueber rm_doctor).
]]

local V, C, L = Civil, Config, CivilLogic
local Z = C.Sanitation
local HOUR, DAY = 3600, 86400

local active = {}   -- [spotId] = seit
local spotById = {}
local cities = {}
for _, s in ipairs(Z.Spots) do
    spotById[s.id] = s
    cities[s.city] = true
end

local function publish()
    local list = {}
    for id in pairs(active) do list[#list + 1] = id end
    table.sort(list)
    GlobalState.rm_civil_litter = list
end

local function spawnRound()
    local changed = false
    for city in pairs(cities) do
        local picks = L.PickLitter(Z.Spots, active, city, math.min(Z.MaxActivePerCity, L.CountActive(Z.Spots, active, city) + 1), math.random)
        for _, id in ipairs(picks) do active[id] = os.time() changed = true end
    end
    if changed then publish() end
end

V.On('ready', function()
    for city in pairs(cities) do
        for _, id in ipairs(L.PickLitter(Z.Spots, active, city, 2, math.random)) do active[id] = os.time() end
    end
    publish()
end)

V.On('tick', function(now)
    if V.Due('litter_spawn', Z.SpawnIntervalMinutes * 60, now) then spawnRound() end
end)

V.Callback('cleanup', function(src, spotId)
    local spot = type(spotId) == 'string' and spotById[spotId]
    if not spot then return false, 'invalid_input' end
    if not active[spotId] then return false, 'already_clean' end
    if not V.Near(src, spot.coords, 2.5) then return false, 'too_far' end
    local cid = V.Cid(src)
    local service = V.Has(src, 'civil.sanitation', { coords = spot.coords }) == true
    local ok, why = V.Timed(src, { seconds = Z.Seconds[spot.kind] or 8, label = spot.kind == 'carcass' and 'Kadaver wegschaffen' or 'Unrat beseitigen',
        anim = 'sweep', anchor = spot.coords, radius = 2.5 })
    if not ok then return false, why end
    return RM.WithLock('civil:litter:' .. spotId, function()
        if not active[spotId] then return false, 'already_clean' end
        active[spotId] = nil
        publish()
        local pay = math.floor((Z.Pay[spot.kind] or 0) * (service and Z.ServiceFactor or 1) + 0.5)
        local take = V.CapTake(cid, 'sanitation', HOUR, Z.HourlyCap, pay)
        local paid = 0
        if take > 0 then
            local okPay, whyPay = V.PayFromTreasury(src, spot.city, take, 'sanitation:' .. spot.kind)
            if okPay then paid = take else
                V.CapGiveBack(cid, 'sanitation', take)
                if whyPay == 'treasury_empty' then RM.Notify(src, 'Danke! Die Stadtkasse kann gerade nichts zahlen.', 'warning') end
            end
        end
        if service then V.Use(src, 'civil.sanitation', { coords = spot.coords }) end
        V.MaybeCollectible(src, Z.CoinChance, 'civil_sanitation_find')
        V.Audit(src, 'sanitation_cleanup', { spot = spotId, paid = paid, service = service })
        if paid > 0 then RM.Notify(src, ('Sauber! Die Stadt zahlt %s.'):format(V.Money(paid)), 'success') end
        return true, { paid = paid }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Abdeckerei
---------------------------------------------------------------------------
V.Callback('knackerSell', function(src, id)
    local k = V.FindById(Z.Knackers, id)
    if not k then return false, 'invalid_input' end
    if not V.Near(src, k.coords, 2.5) then return false, 'too_far' end
    local cid = V.Cid(src)
    return RM.WithLock('civil:knacker:' .. cid, function()
        local items = {}
        for item in pairs(Z.Carcasses) do items[#items + 1] = item end
        table.sort(items)
        local counts = RM.Bridge.SearchItems(src, 'count', items) or {}
        local room = V.CapRoom(cid, 'knacker', DAY, Z.CarcassDailyCap)
        local sold, total = {}, 0
        for _, item in ipairs(items) do
            local n = tonumber(counts[item]) or 0
            local price = Z.Carcasses[item]
            if n > 0 and price > 0 then
                n = math.min(n, (room - total) // price)
                if n > 0 then
                    sold[item] = n
                    total = total + n * price
                end
            end
        end
        if total <= 0 then return false, room <= 0 and 'daily_cap' or 'nothing_to_sell' end
        if not V.TreasuryTake(k.city, total, 'knacker', src) then return false, 'treasury_empty' end
        local removed = {}
        for item, n in pairs(sold) do
            if RM.Bridge.RemoveItem(src, item, n, nil, nil, 'civil_knacker') then removed[item] = n
            else total = total - n * Z.Carcasses[item] V.TreasuryPut(k.city, n * Z.Carcasses[item], 'knacker_refund', src) end
        end
        if total <= 0 then return false, 'nothing_to_sell' end
        V.CapTake(cid, 'knacker', DAY, Z.CarcassDailyCap, total)
        if not V.PayReserved(src, k.city, total, 'knacker') then
            for item, n in pairs(removed) do RM.Bridge.AddItem(src, item, n, nil, nil, 'civil_knacker_rollback') end
            V.CapGiveBack(cid, 'knacker', total)
            return false, 'payout_failed'
        end
        V.Audit(src, 'knacker_sell', { total = total })
        RM.Notify(src, ('Die Abdeckerei zahlt %s.'):format(V.Money(total)), 'success')
        return true, { paid = total }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Seuchen-Ticks
---------------------------------------------------------------------------
V.On('tick', function(now)
    if not V.Due('disease', Z.Disease.TickMinutes * 60, now) or not RM.IsStarted('rm_doctor') then return end
    local dirty = {}
    for city in pairs(cities) do
        if L.CountActive(Z.Spots, active, city) >= Z.Disease.Threshold then dirty[city] = true end
    end
    if not next(dirty) then return end
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if RM.IsPlayerLoaded(src) then
            local city = RM.SafeExport('rm_core_bridge', 'GetPlayerCity', 'state', src)
            if dirty[city] and math.random() < Z.Disease.Chance then
                RM.SafeExport('rm_doctor', 'AddInjury', false, src, 'illness', Z.Disease.Severity, 'body')
                RM.Notify(src, 'Der Gestank von Unrat liegt ueber der Stadt - dir ist uebel.', 'warning')
            end
        end
    end
end)

exports('GetCleanliness', function(city)
    if not cities[city] then return 100 end
    return math.floor(100 - L.CountActive(Z.Spots, active, city) / math.max(1, Z.MaxActivePerCity) * 100 + 0.5)
end)
