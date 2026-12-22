--[[
    rm_civil_licenses :: server/apiary.lua
    Imkerei (Bienenstoecke) & Kraeutergarten (Beete): Pacht, Pflege, Ernte, Verarbeitung (Kerzen, Salben).
    Ertrag haengt von Jahreszeit, Temperatur und Wetter (rm_core_bridge) sowie vom Pflegezustand ab.
    Der Zustand wird alle 10 Minuten serverseitig fortgeschrieben - der Client sieht nur das Ergebnis.
]]

local V, C, L = Civil, Config, CivilLogic
local A, H = C.Apiary, C.HerbGarden

local Plots = {}       -- [id] = Zustand
local PlotCfg = {}     -- [id] = { cfg, kind }
for _, h in ipairs(A.Hives) do PlotCfg[h.id] = { cfg = h, kind = 'hive' } end
for _, b in ipairs(H.Beds) do PlotCfg[b.id] = { cfg = b, kind = 'bed' } end

local WEEK = 7 * 86400
local MAX_AHEAD = 4 * WEEK

local function blank(id, kind)
    return { id = id, kind = kind, cid = '', holder = '', leased_until = 0, health = 0, stock = 0, plant = '', planted_at = 0, ready_at = 0,
        watered = 0, last_tick = os.time(), last_tend = 0 }
end

local function save(p)
    MySQL.update([[UPDATE rm_civil_plots SET cid = ?, holder = ?, leased_until = ?, health = ?, stock = ?, plant = ?, planted_at = ?, ready_at = ?,
        watered = ?, last_tick = ?, last_tend = ? WHERE id = ?]], { p.cid, p.holder, p.leased_until, p.health, p.stock, p.plant, p.planted_at,
        p.ready_at, p.watered, p.last_tick, p.last_tend, p.id })
end

local function load()
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rm_civil_plots') or {}) do
        if PlotCfg[r.id] then
            Plots[r.id] = { id = r.id, kind = r.kind, cid = r.cid, holder = r.holder, leased_until = L.Int(r.leased_until), health = tonumber(r.health) or 0,
                stock = tonumber(r.stock) or 0, plant = r.plant, planted_at = L.Int(r.planted_at), ready_at = L.Int(r.ready_at), watered = L.Int(r.watered),
                last_tick = L.Int(r.last_tick), last_tend = L.Int(r.last_tend) }
        end
    end
    for id, pc in pairs(PlotCfg) do
        if not Plots[id] then
            Plots[id] = blank(id, pc.kind)
            MySQL.insert.await('INSERT IGNORE INTO rm_civil_plots (id, kind, last_tick) VALUES (?, ?, ?)', { id, pc.kind, os.time() })
        end
    end
end

local function leased(p, now) return p.cid ~= '' and p.leased_until > (now or os.time()) end
local function mine(p, cid) return leased(p) and p.cid == cid end

local function climate(coords)
    local temp = tonumber(RM.SafeExport('rm_core_bridge', 'GetWeatherTemp', 15, coords)) or 15
    local weather = RM.SafeExport('rm_core_bridge', 'GetWeather', 'SUNNY', coords) or 'SUNNY'
    return temp, weather
end

local function hiveRate(p, season)
    local temp, weather = climate(PlotCfg[p.id].cfg.coords)
    return L.HiveRate(A, season, temp, weather, p.health) * V.EventYield('honey', PlotCfg[p.id].cfg.coords), temp, weather
end

--- Bienenstock fortschreiben (bis jetzt)
local function advanceHive(p, now, season)
    if p.kind ~= 'hive' or not leased(p, now) then p.last_tick = now return end
    local rate = hiveRate(p, season or V.Season())
    local st = L.HiveAdvance(A, { stock = p.stock, health = p.health, last = p.last_tick }, now, rate)
    p.stock, p.health, p.last_tick = st.stock, st.health, st.last
end

local function countPlots(cid, kind)
    local n = 0
    for _, p in pairs(Plots) do if p.kind == kind and mine(p, cid) then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function view(src, id)
    local p, pc = Plots[id], PlotCfg[id]
    local cid = V.Cid(src)
    local now = os.time()
    local season = V.Season()
    local out = { id = id, kind = p.kind, label = pc.cfg.label, leased = leased(p, now), mine = mine(p, cid), holder = leased(p, now) and p.holder or nil,
        leasedUntil = p.leased_until, season = season }
    if p.kind == 'hive' then
        advanceHive(p, now, season)
        local rate, temp, weather = hiveRate(p, season)
        out.rent = A.RentPerWeek
        out.health = math.floor(p.health + 0.5)
        out.stock = math.floor(p.stock * 10) / 10
        out.maxStock = A.MaxStock
        out.rate = math.floor(rate * 100) / 100
        out.temp, out.weather = temp, weather
        out.tendIn = math.max(0, p.last_tend + A.TendCooldownMinutes * 60 - now)
    else
        out.rent = H.RentPerWeek
        out.state = L.PlantState(p, now, H.WitherHours)
        out.plant = p.plant ~= '' and p.plant or nil
        out.plantLabel = p.plant ~= '' and H.Plants[p.plant] and H.Plants[p.plant].label or nil
        out.readyAt, out.watered = p.ready_at, p.watered == 1
        out.plants = {}
        for key, pl in pairs(H.Plants) do
            local okSeason = L.PlantReadyAt(pl, season, now) ~= nil
            out.plants[#out.plants + 1] = { key = key, label = pl.label, item = pl.item, itemLabel = V.ItemLabel(pl.item), growHours = pl.growHours,
                inSeason = okSeason, have = out.mine and V.Count(src, pl.item) or 0 }
        end
        table.sort(out.plants, function(a, b) return a.label < b.label end)
        out.hasCan = out.mine and V.Count(src, H.WaterItem) > 0 or false
    end
    if out.mine then
        out.recipes = {}
        for key, r in pairs(C.Crafting) do
            local inputs, ok = {}, true
            for item, n in pairs(r.inputs) do
                local have = V.Count(src, item)
                if have < n then ok = false end
                inputs[#inputs + 1] = { item = item, label = V.ItemLabel(item), need = n, have = have }
            end
            table.sort(inputs, function(a, b) return a.label < b.label end)
            out.recipes[#out.recipes + 1] = { key = key, label = r.label, inputs = inputs, can = ok, output = V.ItemLabel(r.output.item), count = r.output.count }
        end
        table.sort(out.recipes, function(a, b) return a.label < b.label end)
    end
    return out
end

local function requirePlot(src, id)
    local pc = type(id) == 'string' and PlotCfg[id]
    if not pc then return nil, 'invalid_input' end
    if not V.Near(src, pc.cfg.coords, 2.5) then return nil, 'too_far' end
    return Plots[id], pc
end

V.Callback('plotOpen', function(src, id)
    local p, why = requirePlot(src, id)
    if not p then return false, why end
    return true, view(src, id)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Pacht
---------------------------------------------------------------------------
V.Callback('plotLease', function(src, id)
    local p, pc = requirePlot(src, id)
    if not p then return false, pc end
    local cid = V.Cid(src)
    local rent = p.kind == 'hive' and A.RentPerWeek or H.RentPerWeek
    local maxPer = p.kind == 'hive' and A.MaxPerChar or H.MaxPerChar
    return RM.WithLock('civil:plot:' .. id, function()
        local now = os.time()
        if leased(p, now) and p.cid ~= cid then return false, 'plot_taken' end
        local renewing = mine(p, cid)
        if not renewing and countPlots(cid, p.kind) >= maxPer then return false, 'plot_limit' end
        local base = renewing and p.leased_until or now
        if base + WEEK - now > MAX_AHEAD then return false, 'lease_max' end
        local okPay, via = V.Pay(src, rent, ('Pacht %s'):format(pc.cfg.label))
        if not okPay then return false, via or 'insufficient_funds' end
        if not renewing then
            local fresh = blank(id, p.kind)
            for k, v in pairs(fresh) do p[k] = v end
            p.cid, p.holder = cid, V.Name(src):sub(1, 64)
            if p.kind == 'hive' then p.health = 60 end
        end
        p.leased_until = base + WEEK
        p.last_tick = now
        save(p)
        V.TreasuryPut('state', rent, 'plot_lease:' .. p.kind, src)
        V.Audit(src, 'plot_lease', { id = id, kind = p.kind, until_ = p.leased_until, renew = renewing })
        return true, view(src, id)
    end)
end, { rate = 3, window = 10000 })

V.Callback('plotRelease', function(src, id)
    local p, pc = requirePlot(src, id)
    if not p then return false, pc end
    local cid = V.Cid(src)
    return RM.WithLock('civil:plot:' .. id, function()
        if not mine(p, cid) then return false, 'not_yours' end
        local fresh = blank(id, p.kind)
        for k, v in pairs(fresh) do p[k] = v end
        save(p)
        V.Audit(src, 'plot_release', { id = id })
        return true, view(src, id)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Bienenstock: pflegen & ernten
---------------------------------------------------------------------------
V.Callback('hiveTend', function(src, id)
    local p, pc = requirePlot(src, id)
    if not p then return false, pc end
    if p.kind ~= 'hive' then return false, 'invalid_input' end
    local cid = V.Cid(src)
    if not mine(p, cid) then return false, 'not_yours' end
    local now = os.time()
    if p.last_tend + A.TendCooldownMinutes * 60 > now then return false, 'cooldown' end
    local ok, why = V.Timed(src, { seconds = A.TendSeconds, label = 'Bienenstock pflegen', anim = 'inspect', anchor = pc.cfg.coords, radius = 2.5 })
    if not ok then return false, why end
    return RM.WithLock('civil:plot:' .. id, function()
        now = os.time()
        if not mine(p, cid) then return false, 'not_yours' end
        if p.last_tend + A.TendCooldownMinutes * 60 > now then return false, 'cooldown' end
        advanceHive(p, now)
        p.health = math.min(100, p.health + A.TendBoost)
        p.last_tend = now
        save(p)
        return true, view(src, id)
    end)
end, { rate = 3, window = 10000 })

V.Callback('hiveHarvest', function(src, id)
    local p, pc = requirePlot(src, id)
    if not p then return false, pc end
    if p.kind ~= 'hive' then return false, 'invalid_input' end
    local cid = V.Cid(src)
    if not mine(p, cid) then return false, 'not_yours' end
    advanceHive(p, os.time())
    if p.stock < 1 then return false, 'nothing_to_harvest' end
    local ok, why = V.Timed(src, { seconds = A.HarvestSeconds, label = 'Honig schleudern', anim = 'inspect', anchor = pc.cfg.coords, radius = 2.5 })
    if not ok then return false, why end
    return RM.WithLock('civil:plot:' .. id, function()
        if not mine(p, cid) then return false, 'not_yours' end
        advanceHive(p, os.time())
        local honey, wax, rest = L.HiveHarvest(A, p.stock)
        if honey < 1 then return false, 'nothing_to_harvest' end
        if not RM.Bridge.CanCarryItem(src, A.HoneyItem, honey) or (wax > 0 and not RM.Bridge.CanCarryItem(src, A.WaxItem, wax)) then return false, 'cannot_carry' end
        p.stock = rest
        save(p)
        local okH = V.GiveItem(src, A.HoneyItem, honey, nil, 'civil_hive')
        if not okH then
            p.stock = p.stock + honey
            save(p)
            return false, 'cannot_carry'
        end
        if wax > 0 and not V.GiveItem(src, A.WaxItem, wax, nil, 'civil_hive') then
            RM.Log('WARN', 'Wachs fuer %s nicht ausgegeben (Inventar).', cid)
        end
        V.Audit(src, 'hive_harvest', { id = id, honey = honey, wax = wax })
        RM.Notify(src, ('Geerntet: %d Honig, %d Wachs.'):format(honey, wax), 'success')
        return true, view(src, id)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Kraeuterbeet: pflanzen, giessen, ernten, raeumen
---------------------------------------------------------------------------
V.Callback('bedPlant', function(src, id, plantKey)
    local p, pc = requirePlot(src, id)
    if not p then return false, pc end
    if p.kind ~= 'bed' then return false, 'invalid_input' end
    local plant = type(plantKey) == 'string' and H.Plants[plantKey]
    if not plant then return false, 'invalid_input' end
    local cid = V.Cid(src)
    if not mine(p, cid) then return false, 'not_yours' end
    local state = L.PlantState(p, os.time(), H.WitherHours)
    if state ~= 'empty' and state ~= 'withered' then return false, 'bed_busy' end
    if not L.PlantReadyAt(plant, V.Season(), os.time()) then return false, 'wrong_season' end
    if V.Count(src, plant.item) < 1 then return false, 'seedling_required' end
    local ok, why = V.Timed(src, { seconds = H.PlantSeconds, label = ('%s pflanzen'):format(plant.label), anim = 'plant', anchor = pc.cfg.coords, radius = 2.5 })
    if not ok then return false, why end
    return RM.WithLock('civil:plot:' .. id, function()
        local now = os.time()
        if not mine(p, cid) then return false, 'not_yours' end
        local st = L.PlantState(p, now, H.WitherHours)
        if st ~= 'empty' and st ~= 'withered' then return false, 'bed_busy' end
        local readyAt = L.PlantReadyAt(plant, V.Season(), now)
        if not readyAt then return false, 'wrong_season' end
        if not RM.Bridge.RemoveItem(src, plant.item, 1, nil, nil, 'civil_bed_plant') then return false, 'seedling_required' end
        p.plant, p.planted_at, p.ready_at, p.watered = plantKey, now, readyAt, 0
        save(p)
        return true, view(src, id)
    end)
end, { rate = 3, window = 10000 })

V.Callback('bedWater', function(src, id)
    local p, pc = requirePlot(src, id)
    if not p then return false, pc end
    if p.kind ~= 'bed' then return false, 'invalid_input' end
    local cid = V.Cid(src)
    if not mine(p, cid) then return false, 'not_yours' end
    if L.PlantState(p, os.time(), H.WitherHours) ~= 'growing' or p.watered == 1 then return false, 'no_need' end
    if V.Count(src, H.WaterItem) < 1 then return false, 'watering_can_required' end
    local ok, why = V.Timed(src, { seconds = H.WaterSeconds, label = 'Beet giessen', anim = 'water', anchor = pc.cfg.coords, radius = 2.5 })
    if not ok then return false, why end
    return RM.WithLock('civil:plot:' .. id, function()
        local now = os.time()
        if not mine(p, cid) or L.PlantState(p, now, H.WitherHours) ~= 'growing' or p.watered == 1 then return false, 'no_need' end
        p.ready_at = L.WaterReadyAt(p.ready_at, now, H.WaterSpeedup)
        p.watered = 1
        save(p)
        return true, view(src, id)
    end)
end, { rate = 3, window = 10000 })

V.Callback('bedHarvest', function(src, id)
    local p, pc = requirePlot(src, id)
    if not p then return false, pc end
    if p.kind ~= 'bed' then return false, 'invalid_input' end
    local cid = V.Cid(src)
    if not mine(p, cid) then return false, 'not_yours' end
    local state = L.PlantState(p, os.time(), H.WitherHours)
    if state == 'withered' then
        return RM.WithLock('civil:plot:' .. id, function()
            p.plant, p.planted_at, p.ready_at, p.watered = '', 0, 0, 0
            save(p)
            RM.Notify(src, 'Die Pflanzen waren verwelkt - das Beet ist geraeumt.', 'warning')
            return true, view(src, id)
        end)
    end
    if state ~= 'ready' then return false, 'not_ready_yet' end
    local plant = H.Plants[p.plant]
    if not plant then return false, 'invalid_input' end
    local ok, why = V.Timed(src, { seconds = H.HarvestSeconds, label = ('%s ernten'):format(plant.label), anim = 'plant', anchor = pc.cfg.coords, radius = 2.5 })
    if not ok then return false, why end
    return RM.WithLock('civil:plot:' .. id, function()
        if not mine(p, cid) or L.PlantState(p, os.time(), H.WitherHours) ~= 'ready' then return false, 'not_ready_yet' end
        local n = L.YieldRoll(plant.yield, math.random)
        if not RM.Bridge.CanCarryItem(src, plant.item, n) then return false, 'cannot_carry' end
        local plantKey = p.plant
        p.plant, p.planted_at, p.ready_at, p.watered = '', 0, 0, 0
        save(p)
        if not V.GiveItem(src, plant.item, n, nil, 'civil_bed_harvest') then
            p.plant, p.ready_at = plantKey, os.time()
            save(p)
            return false, 'cannot_carry'
        end
        V.Audit(src, 'bed_harvest', { id = id, plant = plantKey, count = n })
        RM.Notify(src, ('Geerntet: %d %s.'):format(n, plant.label), 'success')
        return true, view(src, id)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Verarbeitung (an gepachteten Stoecken/Beeten)
---------------------------------------------------------------------------
--- Zutaten entfernen (alles oder nichts). Rueckgabe: true | false
local function takeInputs(src, inputs, reason)
    local taken = {}
    for item, n in pairs(inputs) do
        if not RM.Bridge.RemoveItem(src, item, n, nil, nil, reason) then
            for it, m in pairs(taken) do RM.Bridge.AddItem(src, it, m, nil, nil, reason .. '_rollback') end
            return false
        end
        taken[item] = n
    end
    return true
end

V.Callback('craft', function(src, id, recipeKey)
    local p, pc = requirePlot(src, id)
    if not p then return false, pc end
    local recipe = type(recipeKey) == 'string' and C.Crafting[recipeKey]
    if not recipe then return false, 'invalid_input' end
    local cid = V.Cid(src)
    if not mine(p, cid) then return false, 'not_yours' end
    for item, n in pairs(recipe.inputs) do
        if V.Count(src, item) < n then return false, 'missing_ingredients' end
    end
    if not RM.Bridge.CanCarryItem(src, recipe.output.item, recipe.output.count) then return false, 'cannot_carry' end
    local ok, why = V.Timed(src, { seconds = recipe.seconds, label = recipe.label, anim = 'craft', anchor = pc.cfg.coords, radius = 2.5 })
    if not ok then return false, why end
    return RM.WithLock('civil:craft:' .. cid, function()
        if not takeInputs(src, recipe.inputs, 'civil_craft') then return false, 'missing_ingredients' end
        if not V.GiveItem(src, recipe.output.item, recipe.output.count, nil, 'civil_craft') then
            for item, n in pairs(recipe.inputs) do RM.Bridge.AddItem(src, item, n, nil, nil, 'civil_craft_rollback') end
            return false, 'cannot_carry'
        end
        V.Audit(src, 'craft', { recipe = recipeKey })
        return true, view(src, id)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Fortschreibung & Pachtende
---------------------------------------------------------------------------
V.On('ready', load)

V.On('tick', function(now)
    if not V.Due('plots', 600, now) then return end
    local season = V.Season()
    for id, p in pairs(Plots) do
        if p.cid ~= '' and p.leased_until <= now then
            local src = V.SrcOf(p.cid)
            if src then RM.Notify(src, ('Die Pacht fuer %s ist abgelaufen.'):format(PlotCfg[id].cfg.label), 'warning') end
            local fresh = blank(id, p.kind)
            for k, v in pairs(fresh) do p[k] = v end
            save(p)
        elseif p.kind == 'hive' and p.cid ~= '' then
            advanceHive(p, now, season)
            save(p)
        end
    end
end)

exports('GetPlot', function(id)
    local p = type(id) == 'string' and Plots[id]
    if not p then return nil end
    return { id = id, kind = p.kind, cid = p.cid, leasedUntil = p.leased_until, stock = p.stock, health = p.health, plant = p.plant, readyAt = p.ready_at }
end)
