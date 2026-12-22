--[[
    rm_economy_jobs :: server/gather.lua
    Gewinnung: Holz & Erz an Ressourcen-Stellen (Betrieb: Capability; frei: Schein aus rm_civil_licenses),
    Felder der Farmgenossenschaft (Saeen -> Wachsen nach Jahreszeit -> Ernten).
]]

local V = Eco
local C = Config
local L = EcoLogic
local G, F = C.Gather, C.Farming

---------------------------------------------------------------------------
-- Ressourcen-Stellen
---------------------------------------------------------------------------
local Nodes = {}      -- [id] = { charges, last }

local function nodeState(node, now)
    local st = Nodes[node.id] or { charges = node.charges, last = now }
    st = L.Regen(st, node.charges, node.regenMinutes, now)
    Nodes[node.id] = st
    return st
end

--- Darf der Spieler hier arbeiten? Rueckgabe: true, factor | false, Grund
local function mayGather(src, node, kind)
    if node.job then
        if not V.Has(src, kind.cap, { job = node.job, coords = node.coords }) then return false, 'no_capability' end
        return true, 1.0
    end
    if not RM.IsStarted('rm_civil_licenses') then return false, 'licenses_unavailable' end
    local ok, why = RM.SafeExport('rm_civil_licenses', 'HasLicenseItem', false, src, kind.license)
    if not ok then return false, (type(why) == 'string' and why or 'no_license') end
    return true, G.PublicYieldFactor
end

V.Callback('gather', function(src, nodeId)
    local node = V.FindById(G.Nodes, nodeId)
    if not node then return false, 'invalid_input' end
    local kind = G.Kinds[node.kind]
    if not V.Near(src, node.coords, node.radius) then return false, 'too_far' end
    if V.Count(src, kind.tool) < 1 then return false, 'tool_required' end
    local okM, factor = mayGather(src, node, kind)
    if not okM then return false, factor end
    local cid = V.Cid(src)
    local bucket = 'gather_' .. node.kind
    if V.CapRoom(cid, bucket, V.HOUR, G.HourlyCap[node.kind] or 40) < 1 then return false, 'hourly_cap' end
    if nodeState(node, os.time()).charges < 1 then return false, 'depleted' end
    if not RM.Cooldown(src, 'eco_gather', 2000) then return false, 'rate_limited' end
    if node.job then
        local okU, whyU = V.Use(src, kind.cap, { job = node.job, coords = node.coords })
        if not okU then return false, whyU end
    end
    local okT, whyT = V.Timed(src, { seconds = kind.seconds, label = kind.label, anim = kind.anim })
    if not okT then return false, whyT end
    return RM.WithLock('eco_node_' .. node.id, function()
        local st = nodeState(node, os.time())
        if st.charges < 1 then return false, 'depleted' end
        local loot = L.RollLoot(node.loot, factor * V.EventYield(node.kind, node.coords), math.random, math.random)
        for _, l in ipairs(loot) do
            if not RM.Bridge.CanCarryItem(src, l.item, l.count) then return false, 'cannot_carry' end
        end
        st.charges = st.charges - 1
        V.CapTake(cid, bucket, V.HOUR, G.HourlyCap[node.kind] or 40, 1)
        local got = {}
        for _, l in ipairs(loot) do
            if V.GiveItem(src, l.item, l.count, 'eco_gather:' .. node.id) then got[#got + 1] = { label = V.ItemLabel(l.item), count = l.count } end
        end
        return true, { items = got, left = st.charges }
    end)
end, { rate = 3, window = 4000 })

---------------------------------------------------------------------------
-- Felder
---------------------------------------------------------------------------
local Fields = {}     -- [id] = { crop, sown_at, ready_at, sown_by }

V.On('ready', function()
    for _, f in ipairs(F.Fields) do
        MySQL.insert.await('INSERT IGNORE INTO rm_eco_fields (id) VALUES (?)', { f.id })
    end
    for _, r in ipairs(MySQL.query.await('SELECT * FROM rm_eco_fields') or {}) do
        Fields[r.id] = { crop = r.crop or '', sown_at = L.Int(r.sown_at), ready_at = L.Int(r.ready_at), sown_by = r.sown_by or '' }
    end
end)

local function saveField(id)
    local f = Fields[id]
    MySQL.update.await('UPDATE rm_eco_fields SET crop = ?, sown_at = ?, ready_at = ?, sown_by = ? WHERE id = ?',
        { f.crop, f.sown_at, f.ready_at, f.sown_by, id })
end

local function requireField(src, id)
    local cfg = V.FindById(F.Fields, id)
    if not cfg then return nil, nil, 'invalid_input' end
    if not V.Near(src, cfg.coords, 6.0) then return nil, nil, 'too_far' end
    if not V.Has(src, F.Cap, { job = F.Job, coords = cfg.coords }) then return nil, nil, 'no_capability' end
    Fields[id] = Fields[id] or { crop = '', sown_at = 0, ready_at = 0, sown_by = '' }
    return Fields[id], cfg
end

local function fieldView(src, id)
    local f, cfg = Fields[id], V.FindById(F.Fields, id)
    local now, season = os.time(), V.Season()
    local crops = {}
    for key, cr in pairs(F.Crops) do
        crops[#crops + 1] = { key = key, label = cr.label, seed = cr.seed, seedLabel = V.ItemLabel(cr.seed), seeds = cr.seeds,
            have = V.Count(src, cr.seed), inSeason = L.CropReadyAt(cr, season, now) ~= nil, growHours = cr.growHours,
            output = V.ItemLabel(cr.output) }
    end
    table.sort(crops, function(a, b) return a.label < b.label end)
    local crop = F.Crops[f.crop]
    return {
        id = id, label = cfg.label, season = season, state = L.FieldState(f, now, F.WitherHours),
        crop = f.crop ~= '' and f.crop or nil, cropLabel = crop and crop.label or nil, readyAt = f.ready_at,
        crops = crops, sowTool = V.Count(src, F.SowTool) > 0, harvestTool = V.Count(src, F.HarvestTool) > 0,
        sowToolLabel = V.ItemLabel(F.SowTool), harvestToolLabel = V.ItemLabel(F.HarvestTool),
    }
end

V.Callback('fieldOpen', function(src, id)
    local f, _, why = requireField(src, id)
    if not f then return false, why end
    return true, fieldView(src, id)
end, { rate = 6, window = 10000 })

V.Callback('fieldSow', function(src, id, cropKey)
    local f, cfg, why = requireField(src, id)
    if not f then return false, why end
    local crop = type(cropKey) == 'string' and F.Crops[cropKey]
    if not crop then return false, 'invalid_input' end
    local state = L.FieldState(f, os.time(), F.WitherHours)
    if state == 'growing' or state == 'ready' then return false, 'field_busy' end
    if not L.CropReadyAt(crop, V.Season(), os.time()) then return false, 'wrong_season' end
    if V.Count(src, F.SowTool) < 1 then return false, 'tool_required' end
    if V.Count(src, crop.seed) < crop.seeds then return false, 'seeds_required' end
    local okU, whyU = V.Use(src, F.Cap, { job = F.Job, coords = cfg.coords })
    if not okU then return false, whyU end
    local okT, whyT = V.Timed(src, { seconds = F.SowSeconds, label = ('%s saeen'):format(crop.label), anim = 'sow', radius = 4.0 })
    if not okT then return false, whyT end
    return RM.WithLock('eco_field_' .. id, function()
        local now = os.time()
        local st = L.FieldState(f, now, F.WitherHours)
        if st == 'growing' or st == 'ready' then return false, 'field_busy' end
        local readyAt = L.CropReadyAt(crop, V.Season(), now)
        if not readyAt then return false, 'wrong_season' end
        if not V.TakeItem(src, crop.seed, crop.seeds, 'eco_sow:' .. id) then return false, 'seeds_required' end
        f.crop, f.sown_at, f.ready_at, f.sown_by = cropKey, now, readyAt, V.Cid(src)
        saveField(id)
        return true, fieldView(src, id)
    end)
end, { rate = 3, window = 5000 })

V.Callback('fieldHarvest', function(src, id)
    local f, cfg, why = requireField(src, id)
    if not f then return false, why end
    local state = L.FieldState(f, os.time(), F.WitherHours)
    if state == 'withered' then
        return RM.WithLock('eco_field_' .. id, function()
            f.crop, f.sown_at, f.ready_at, f.sown_by = '', 0, 0, ''
            saveField(id)
            return true, fieldView(src, id)
        end)
    end
    if state ~= 'ready' then return false, 'not_ready_yet' end
    if V.Count(src, F.HarvestTool) < 1 then return false, 'tool_required' end
    local okU, whyU = V.Use(src, F.Cap, { job = F.Job, coords = cfg.coords })
    if not okU then return false, whyU end
    local crop = F.Crops[f.crop]
    local okT, whyT = V.Timed(src, { seconds = F.HarvestSeconds, label = ('%s ernten'):format(crop and crop.label or 'Feld'), anim = 'harvest', radius = 4.0 })
    if not okT then return false, whyT end
    return RM.WithLock('eco_field_' .. id, function()
        if L.FieldState(f, os.time(), F.WitherHours) ~= 'ready' then return false, 'not_ready_yet' end
        crop = F.Crops[f.crop]
        if not crop then return false, 'invalid_input' end
        local n = math.max(1, math.floor(math.random(crop.yield[1], crop.yield[2]) * V.EventYield('farming', cfg.coords) + 0.5))
        if not RM.Bridge.CanCarryItem(src, crop.output, n) then return false, 'cannot_carry' end
        local key = f.crop
        f.crop, f.sown_at, f.ready_at, f.sown_by = '', 0, 0, ''
        saveField(id)
        if not V.GiveItem(src, crop.output, n, 'eco_harvest:' .. id) then
            V.Audit(src, 'harvest_give_failed', { field = id, crop = key, count = n }, 1)
            return false, 'cannot_carry'
        end
        local view = fieldView(src, id)
        view.result = { label = V.ItemLabel(crop.output), count = n }
        return true, view
    end)
end, { rate = 3, window = 5000 })

exports('GetFieldStates', function()
    local out, now = {}, os.time()
    for id, f in pairs(Fields) do out[id] = { crop = f.crop, state = L.FieldState(f, now, F.WitherHours), readyAt = f.ready_at } end
    return out
end)
