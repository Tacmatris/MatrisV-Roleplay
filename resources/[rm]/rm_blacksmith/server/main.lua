--[[
    rm_blacksmith :: server/main.lua
    Kern: Stationen, Esse (Hitze), Schmieden mit Qualitaet, Reparatur, Erfahrung, Ansicht.

    Ablauf Schmieden (Server-Autoritaet):
      Station + Recht (Job-Creator, Dienst/Zone ueber ctx.coords) -> Esse heiss genug -> Material vorhanden ->
      Zeit laeuft serverseitig (stehen bleiben) -> unter Sperre erneut pruefen -> Material abziehen -> Skill-Check ->
      Qualitaet (Stufe + Geschick + Zufall) -> Gegenstaende mit Metadaten ausgeben (bei Fehler alles zurueck) -> Erfahrung.
]]

Smith = { Ready = false, Heat = {}, Busy = {}, Xp = {}, Prices = {} }
local S = Smith
local C = Config
local L = SmithLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function S.Audit(src, action, data, sev) RM.Audit(src, 'blacksmith', action, data, sev or 0) end
function S.Cid(src) return src and RM.GetCid(src) or nil end
function S.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function S.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function S.Money(c) return RM.FormatMoney(c) end
function S.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function S.ItemLabel(item)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    return type(d) == 'table' and d.label or item
end

function S.Has(src, cap, ctx)
    local ok, why, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
    return ok == true, why, type(sum) == 'table' and sum.job or nil
end
function S.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

function S.Pay(src, amount, reason)
    if amount <= 0 then return true, 'none' end
    if RM.IsStarted('rm_banking') then
        return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason)
    end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true, 'cash' end
    return false, why or 'insufficient_funds'
end
function S.Payout(cid, amount, reason, via)
    if amount <= 0 then return true end
    local src = S.SrcOf(cid)
    if via ~= 'cash' and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    if src then return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end

function S.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Annehmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

function S.Timed(src, seconds, label, anim, check)
    if S.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    S.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label, anim = anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
        if check then
            local okC, whyC = check()
            if not okC then ok, why = false, whyC or 'interrupted' break end
        end
    end
    S.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

function S.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not S.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

S.Callback('cancel', function(src)
    local job = S.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

function S.StationAt(src, radius)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for _, st in ipairs(C.Stations) do
        if #(pos - st.coords) <= (radius or C.Radius) + 0.5 then return st end
    end
    return nil
end
function S.Station(id)
    for _, st in ipairs(C.Stations) do if st.id == id then return st end end
    return nil
end

---------------------------------------------------------------------------
-- Erfahrung
---------------------------------------------------------------------------
function S.GetXp(cid)
    if not cid then return 0 end
    if S.Xp[cid] == nil then
        S.Xp[cid] = L.Int(MySQL.scalar.await('SELECT xp FROM rm_smith_xp WHERE cid = ?', { cid }))
    end
    return S.Xp[cid]
end
function S.AddXp(cid, xp, crafted)
    xp = L.Int(xp)
    if not cid or xp <= 0 then return end
    S.Xp[cid] = S.GetXp(cid) + xp
    MySQL.insert([[INSERT INTO rm_smith_xp (cid, xp, crafted, updated_at) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE xp = xp + VALUES(xp), crafted = crafted + VALUES(crafted), updated_at = VALUES(updated_at)]],
        { cid, xp, L.Int(crafted), now() })
end
function S.Level(cid) return L.Level(S.GetXp(cid), C.Quality.Levels) end

--- Qualitaet wuerfeln (Skill-Check einmal je Arbeitsgang)
function S.RollQuality(src, difficulty)
    local passed = false
    if RM.IsStarted('rm_job_creator') then
        passed = RM.SafeExport('rm_job_creator', 'StartSkillCheck', false, src, difficulty or 'medium') == true
    end
    return L.RollQuality(S.Level(S.Cid(src)), passed, math.random(), C.Quality), passed
end

function S.QualityMeta(tier, smithName)
    return {
        quality = tier.key, quality_label = tier.label, durability = tier.durability, max_durability = tier.durability,
        smith = smithName, description = ('%s - geschmiedet von %s'):format(tier.label, smithName),
    }
end

---------------------------------------------------------------------------
-- Esse
---------------------------------------------------------------------------
function S.PublishHeat()
    local t, out = now(), {}
    for id, u in pairs(S.Heat) do if u > t then out[id] = u end end
    GlobalState.rm_forges = out
end

S.Callback('stoke', function(src, item)
    local st = S.StationAt(src)
    if not st then return false, 'not_at_forge' end
    local fuel
    for _, f in ipairs(C.Forge.Fuel) do if f.item == item then fuel = f break end end
    if not fuel then return false, 'invalid_fuel' end
    local okT = S.Has(src, C.Caps.Tool, { coords = st.coords }) or S.Has(src, C.Caps.Horseshoe, { coords = st.coords })
        or S.Has(src, C.Caps.Repair, { coords = st.coords })
    if not okT then return false, 'no_capability' end
    return RM.WithLock('forge:' .. st.id, function()
        local newUntil, why = L.AddHeat(S.Heat[st.id] or 0, now(), fuel.minutes, C.Forge.MaxMinutes)
        if not newUntil then return false, why end
        local okR = RM.Bridge.RemoveItem(src, fuel.item, 1, nil, nil, 'forge_fuel')
        if not okR then return false, 'missing_fuel' end
        S.Heat[st.id] = newUntil
        S.PublishHeat()
        return true, S.View(src)
    end)
end, { rate = 6, window = 6000 })

function S.HeatLeft(stationId) return L.HeatLeft(S.Heat[stationId] or 0, now()) end

---------------------------------------------------------------------------
-- Schmieden
---------------------------------------------------------------------------
local function inventoryCounts(src, items)
    local have = {}
    for item in pairs(items) do have[item] = S.Count(src, item) end
    return have
end

S.Callback('craft', function(src, key, batch)
    key = RM.V.Key(key, 32)
    local r = key and C.Recipes[key]
    if not r then return false, 'unknown_recipe' end
    batch = RM.V.Int(batch, 1, C.MaxBatch)
    if not batch then return false, 'invalid_amount' end
    local st = S.StationAt(src)
    if not st then return false, 'not_at_forge' end
    local okC, whyC = S.Has(src, r.cap, { coords = st.coords })
    if not okC then return false, whyC or 'no_capability' end
    local seconds = r.seconds * batch
    if S.HeatLeft(st.id) < seconds then return false, 'forge_cold' end
    local okI, missing = L.HasInputs(inventoryCounts(src, r.inputs), r.inputs, batch)
    if not okI then return false, 'missing_materials', { item = missing, label = S.ItemLabel(missing) } end
    if not RM.Bridge.CanCarryItem(src, r.output, r.count * batch) then return false, 'cannot_carry' end
    local okU, whyU = S.Use(src, r.cap, { coords = st.coords })
    if not okU then return false, whyU end
    local okT, whyT = S.Timed(src, seconds, r.label, 'forge', function()
        if S.HeatLeft(st.id) <= 0 then return false, 'forge_cold' end
        return true
    end)
    if not okT then return false, whyT end
    local cid = S.Cid(src)
    return RM.WithLock('smith:' .. cid, function()
        local okI2 = L.HasInputs(inventoryCounts(src, r.inputs), r.inputs, batch)
        if not okI2 then return false, 'missing_materials' end
        local taken = {}
        for item, n in pairs(r.inputs) do
            if not RM.Bridge.RemoveItem(src, item, n * batch, nil, nil, 'smith_craft') then
                for it, m in pairs(taken) do RM.Bridge.AddItem(src, it, m, nil, nil, 'smith_craft_rollback') end
                return false, 'missing_materials'
            end
            taken[item] = n * batch
        end
        local tier, passed
        if r.quality then tier, passed = S.RollQuality(src, r.skill) end
        local meta = tier and S.QualityMeta(tier, S.Name(src)) or nil
        local okA, whyA = RM.Bridge.AddItem(src, r.output, r.count * batch, meta, nil, 'smith_craft')
        if not okA then
            for it, m in pairs(taken) do RM.Bridge.AddItem(src, it, m, nil, nil, 'smith_craft_rollback') end
            return false, whyA or 'add_failed'
        end
        S.AddXp(cid, r.xp * batch, r.count * batch)
        S.Audit(src, 'craft', { recipe = key, batch = batch, quality = tier and tier.key or nil, skill = passed })
        return true, { view = S.View(src), result = { label = r.label, count = r.count * batch, item = S.ItemLabel(r.output),
            quality = tier and tier.label or nil } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Reparatur (Gegenstaende im eigenen Inventar)
---------------------------------------------------------------------------
function S.Repairables(src)
    local out = {}
    for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(it) == 'table' and L.Repairable(it.name, it.metadata, C.Repair.Prefixes) then
            local dur = tonumber(it.metadata.durability) or 0
            local maxDur = L.MaxDurability(it.metadata)
            out[#out + 1] = { slot = it.slot, name = it.name, label = it.metadata.label or it.label or S.ItemLabel(it.name),
                durability = math.floor(dur), max = maxDur, material = L.RepairMaterial(dur, maxDur, C.Repair.PointsPerMaterial),
                quality = it.metadata.quality_label }
        end
    end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out
end

local function slotItem(src, slot)
    for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(it) == 'table' and it.slot == slot then return it end
    end
    return nil
end

S.Callback('repair', function(src, slot)
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    local st = S.StationAt(src)
    if not st then return false, 'not_at_forge' end
    local okC, whyC = S.Has(src, C.Caps.Repair, { coords = st.coords })
    if not okC then return false, whyC or 'no_capability' end
    local it = slotItem(src, slot)
    if not it or not L.Repairable(it.name, it.metadata, C.Repair.Prefixes) then return false, 'not_repairable' end
    local maxDur = L.MaxDurability(it.metadata)
    local mats = L.RepairMaterial(it.metadata.durability, maxDur, C.Repair.PointsPerMaterial)
    if S.Count(src, C.Repair.Material) < mats then return false, 'missing_materials', { label = C.Repair.MaterialLabel } end
    local seconds = mats * C.Repair.SecondsPerMaterial
    if S.HeatLeft(st.id) < seconds then return false, 'forge_cold' end
    local okU, whyU = S.Use(src, C.Caps.Repair, { coords = st.coords })
    if not okU then return false, whyU end
    local okT, whyT = S.Timed(src, seconds, 'Ausbessern', 'forge')
    if not okT then return false, whyT end
    local cid = S.Cid(src)
    return RM.WithLock('smith:' .. cid, function()
        local now2 = slotItem(src, slot)
        if not now2 or now2.name ~= it.name or tonumber(now2.metadata and now2.metadata.durability) ~= tonumber(it.metadata.durability) then
            return false, 'item_changed'
        end
        if not RM.Bridge.RemoveItem(src, C.Repair.Material, mats, nil, nil, 'smith_repair') then return false, 'missing_materials' end
        local meta = RM.DeepCopy(now2.metadata)
        meta.durability = maxDur
        local okM = RM.SafeExport('rm_core_bridge', 'SetItemMetadata', false, src, slot, meta)
        if not okM then
            RM.Bridge.AddItem(src, C.Repair.Material, mats, nil, nil, 'smith_repair_rollback')
            return false, 'repair_failed'
        end
        S.AddXp(cid, C.Repair.Xp * mats, 0)
        S.Audit(src, 'repair', { item = it.name, from = it.metadata.durability, to = maxDur, mats = mats })
        return true, { view = S.View(src), result = { label = 'Ausgebessert', item = it.metadata.label or S.ItemLabel(it.name) } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function S.PriceOf(key) return S.Prices[key] or C.Orders.Prices[key] or 0 end

function S.View(src)
    local st = S.StationAt(src)
    if not st then return nil end
    local cid = S.Cid(src)
    local caps = {}
    for k, cap in pairs(C.Caps) do caps[k] = S.Has(src, cap, { coords = st.coords }) end
    local isSmith = caps.Tool or caps.Horseshoe or caps.Repair or caps.Weapon
    local xp = S.GetXp(cid)
    local lvl = L.Level(xp, C.Quality.Levels)
    local recipes = {}
    for key, r in pairs(C.Recipes) do
        local inputs = {}
        for item, n in pairs(r.inputs) do inputs[#inputs + 1] = { item = item, label = S.ItemLabel(item), count = n, have = isSmith and S.Count(src, item) or nil } end
        table.sort(inputs, function(a, b) return a.label < b.label end)
        local allowed = S.Has(src, r.cap, { coords = st.coords })
        recipes[#recipes + 1] = { key = key, label = r.label, output = S.ItemLabel(r.output), count = r.count, seconds = r.seconds, quality = r.quality == true,
            inputs = inputs, allowed = allowed, price = S.PriceOf(key) }
    end
    table.sort(recipes, function(a, b) return a.label < b.label end)
    local fuel = {}
    for _, f in ipairs(C.Forge.Fuel) do fuel[#fuel + 1] = { item = f.item, label = f.label, minutes = f.minutes, have = isSmith and S.Count(src, f.item) or 0 } end
    local v = {
        station = { id = st.id, label = st.label, city = st.city }, isSmith = isSmith == true, caps = caps,
        heat = S.HeatLeft(st.id), heatMax = C.Forge.MaxMinutes * 60, fuel = fuel, recipes = recipes, maxBatch = C.MaxBatch,
        level = { xp = xp, level = lvl, name = C.Quality.LevelNames[lvl], next = L.NextLevel(xp, C.Quality.Levels) },
        repair = caps.Repair and S.Repairables(src) or {}, repairMaterial = C.Repair.MaterialLabel,
        orders = S.OrdersView and S.OrdersView(src, st, isSmith) or nil, ordersEnabled = C.Orders.Enabled,
        buyback = (C.Buyback.Enabled and S.Has(src, C.Buyback.Cap, { coords = st.coords })) and S.BuybackView(src) or nil,
        shoeing = caps.Horseshoe and { shoes = C.Shoeing.ShoesCount, nails = C.Shoeing.NailsCount, maxPrice = C.Shoeing.MaxPrice } or nil,
        bills = caps.Repair or caps.Horseshoe, billMax = C.Bills.Max,
    }
    return v
end

S.Callback('view', function(src)
    local v = S.View(src)
    if not v then return false, 'not_at_forge' end
    return true, v
end, { rate = 8, window = 10000 })

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_blacksmith: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_blacksmith.sql' }) then
        RM.Log('ERROR', 'rm_blacksmith: Migration fehlgeschlagen.')
        return
    end
    for _, r in ipairs(MySQL.query.await('SELECT recipe, price FROM rm_smith_prices') or {}) do
        if C.Recipes[r.recipe] then S.Prices[r.recipe] = L.Int(r.price) end
    end
    S.PublishHeat()
    S.Ready = true
    RM.Log('INFO', 'rm_blacksmith bereit: %d Schmieden, %d Rezepte.', #C.Stations, RM.TableSize(C.Recipes))
end)

-- Esse kuehlt ab: GlobalState nur beim Erloeschen aktualisieren
CreateThread(function()
    while true do
        Wait(30000)
        local t, changed = now(), false
        for id, u in pairs(S.Heat) do
            if u <= t then S.Heat[id] = nil changed = true end
        end
        if changed then S.PublishHeat() end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    S.Busy[src] = nil
end)
