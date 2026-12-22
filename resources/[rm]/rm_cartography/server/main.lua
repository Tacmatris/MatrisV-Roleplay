--[[
    rm_cartography :: server/main.lua
    Entdeckungsraster je Charakter (der Server liest die Position, der Client meldet nichts), Landmarken mit Erstentdecker,
    Praemien aus der Staatskasse (einmalig), Regionen-Meilensteine, Karten zeichnen und studieren, Entdeckerbuch.
]]

Carto = { Ready = false, Profiles = {}, Found = {}, RegionCells = {}, RegionLabel = {}, LandmarkById = {}, Busy = {}, Compass = {} }
local K = Carto
local C = Config
local L = CartoLogic
local G = C.Grid
local RES = GetCurrentResourceName()
local COLS, ROWS, TOTAL = L.Dims(G)

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function K.Audit(src, action, data, sev) RM.Audit(src, 'cartography', action, data, sev or 0) end
function K.Cid(src) return src and RM.GetCid(src) or nil end
function K.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function K.Count(src, item) return L.Int(RM.Bridge.GetItemCount(src, item)) end

function K.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not K.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

function K.TableAt(src)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for _, t in ipairs(C.Tables) do
        if #(pos - t.coords) <= C.Radius + 1.5 then return t end
    end
    return nil
end

--- Praemie aus der Staatskasse (nur wenn gedeckt). Rueckgabe: gezahlter Betrag
function K.Reward(src, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return 0 end
    if not RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, C.Rewards.Treasury, amount, reason) then return 0 end
    if not RM.Bridge.AddMoney(src, amount, 'cash', reason) then
        RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, C.Rewards.Treasury, amount, reason .. '_refund')
        return 0
    end
    return amount
end

---------------------------------------------------------------------------
-- Profile (Bitfeld) und Entdeckungen
---------------------------------------------------------------------------
function K.Profile(cid)
    if not cid then return nil end
    local p = K.Profiles[cid]
    if p then return p end
    local row = MySQL.single.await('SELECT cells FROM rm_carto_profiles WHERE cid = ?', { cid })
    local bits = L.Decode(row and row.cells or nil, TOTAL)
    p = { bits = bits, count = L.Count(bits), dirty = false }
    K.Profiles[cid] = p
    local found = {}
    for _, r in ipairs(MySQL.query.await('SELECT landmark, source FROM rm_carto_discoveries WHERE cid = ?', { cid }) or {}) do found[r.landmark] = r.source end
    K.Found[cid] = found
    return p
end

function K.Save(cid)
    local p = K.Profiles[cid]
    if not p or not p.dirty then return end
    p.dirty = false
    MySQL.insert.await('INSERT INTO rm_carto_profiles (cid, cells, cell_count, updated_at) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE cells = VALUES(cells), cell_count = VALUES(cell_count), updated_at = VALUES(updated_at)',
        { cid, L.Encode(p.bits), p.count, now() })
end

function K.Coverage(cid, region)
    local p = K.Profile(cid)
    local cells = K.RegionCells[region]
    if not p or not cells then return 0, 0, 0 end
    local have = L.Count(p.bits, cells)
    return L.Percent(have, #cells), have, #cells
end

local function landmarkOut(lm, source)
    return { id = lm.id, label = lm.label, x = lm.coords.x, y = lm.coords.y, z = lm.coords.z, region = lm.region, regionLabel = K.RegionLabel[lm.region] or lm.region, source = source }
end

--- Landmarke als Entdeckung verbuchen (found = selbst dort gewesen)
function K.Discover(src, cid, lm)
    local found = K.Found[cid]
    if not found or found[lm.id] == 'found' then return end
    local t = now()
    local changed
    if found[lm.id] == 'learned' then
        changed = MySQL.update.await("UPDATE rm_carto_discoveries SET source = 'found' WHERE cid = ? AND landmark = ? AND source = 'learned'", { cid, lm.id }) == 1
    else
        changed = MySQL.insert.await('INSERT IGNORE INTO rm_carto_discoveries (cid, landmark, source, created_at) VALUES (?, ?, ?, ?)', { cid, lm.id, 'found', t }) ~= nil
            and MySQL.scalar.await('SELECT source FROM rm_carto_discoveries WHERE cid = ? AND landmark = ?', { cid, lm.id }) == 'found'
    end
    found[lm.id] = 'found'
    if not changed then return end
    local paid = 0
    if MySQL.update.await('UPDATE rm_carto_discoveries SET rewarded = 1 WHERE cid = ? AND landmark = ? AND rewarded = 0', { cid, lm.id }) == 1 then
        paid = K.Reward(src, C.Rewards.Landmark, ('carto_landmark:%s'):format(lm.id))
    end
    local first = false
    local okFirst = pcall(MySQL.insert.await, 'INSERT INTO rm_carto_first (landmark, cid, name, created_at) VALUES (?, ?, ?, ?)', { lm.id, cid, K.Name(src), t })
    if okFirst and MySQL.scalar.await('SELECT cid FROM rm_carto_first WHERE landmark = ?', { lm.id }) == cid then
        first = true
        paid = paid + K.Reward(src, C.Rewards.FirstDiscoverer, ('carto_first:%s'):format(lm.id))
        TriggerClientEvent(RES .. ':firstFound', -1, { label = lm.label, name = K.Name(src) })
    end
    TriggerClientEvent(RES .. ':discovered', src, { landmark = landmarkOut(lm, 'found'), first = first, reward = paid })
    K.Audit(src, 'landmark_found', { landmark = lm.id, first = first, reward = paid })
end

local function checkMilestones(src, cid, region)
    local p = K.Profiles[cid]
    if not p then return end
    local pct = K.Coverage(cid, region)
    p.ms = p.ms or {}
    local have = p.ms[region]
    if not have then
        have = {}
        for _, r in ipairs(MySQL.query.await('SELECT pct FROM rm_carto_milestones WHERE cid = ? AND region = ?', { cid, region }) or {}) do have[L.Int(r.pct)] = true end
        p.ms[region] = have
    end
    for _, m in ipairs(L.NewMilestones(pct, C.Rewards.Milestones, have)) do
        have[L.Int(m.pct)] = true
        local ok = pcall(MySQL.insert.await, 'INSERT INTO rm_carto_milestones (cid, region, pct, created_at) VALUES (?, ?, ?, ?)', { cid, region, m.pct, now() })
        if ok and MySQL.update.await('UPDATE rm_carto_milestones SET rewarded = 1 WHERE cid = ? AND region = ? AND pct = ? AND rewarded = 0', { cid, region, m.pct }) == 1 then
            local paid = K.Reward(src, m.reward, ('carto_milestone:%s:%d'):format(region, m.pct))
            RM.Notify(src, ('%s zu %d %% erkundet!%s'):format(K.RegionLabel[region] or region, m.pct, paid > 0 and (' Praemie: ' .. RM.FormatMoney(paid)) or ''), 'success')
            K.Audit(src, 'milestone', { region = region, pct = m.pct, reward = paid })
        end
    end
end

---------------------------------------------------------------------------
-- Erkundung (Server liest Positionen)
---------------------------------------------------------------------------
local cellRegion = {}

local function scan(src)
    if not RM.IsPlayerLoaded(src) or RM.Travel.IsTraveling(src) then return end
    local cid = K.Cid(src)
    local p = K.Profile(cid)
    if not p then return end
    local pos = RM.GetCoords(src)
    if not pos then return end
    local last = p.lastPos
    p.lastPos = pos
    if not last or #(pos - last) > C.Scan.MaxJumpMeters then return end
    local i = L.CellIndex(pos.x, pos.y, G)
    if i then
        local cells = { i }
        local cc = K.Compass[src]
        if C.Scan.CompassNeighbours and (not cc or cc.at < now() - 60) then
            cc = { at = now(), has = K.Count(src, C.Items.Compass) > 0 }
            K.Compass[src] = cc
        end
        if C.Scan.CompassNeighbours and cc and cc.has then
            for _, n in ipairs(L.Neighbours(i, G)) do cells[#cells + 1] = n end
        end
        local regions = {}
        for _, c in ipairs(cells) do
            if L.Set(p.bits, c) then
                p.count = p.count + 1
                p.dirty = true
                local r = cellRegion[c]
                if r then regions[r] = true end
            end
        end
        for r in pairs(regions) do checkMilestones(src, cid, r) end
    end
    local found = K.Found[cid] or {}
    for _, lm in ipairs(C.Landmarks) do
        if found[lm.id] ~= 'found' and #(pos - lm.coords) <= lm.radius then K.Discover(src, cid, lm) end
    end
end

CreateThread(function()
    while not K.Ready do Wait(1000) end
    local lastSave = now()
    while true do
        Wait(C.Scan.IntervalSeconds * 1000)
        for _, id in ipairs(GetPlayers()) do
            local ok, err = pcall(scan, tonumber(id))
            if not ok then RM.Log('WARN', 'rm_cartography: Erkundung fehlgeschlagen: %s', tostring(err)) end
        end
        if now() - lastSave >= C.Scan.SaveSeconds then
            lastSave = now()
            for cid in pairs(K.Profiles) do K.Save(cid) end
        end
    end
end)

local function unload(cid)
    if not cid then return end
    K.Save(cid)
    K.Profiles[cid] = nil
    K.Found[cid] = nil
end

AddEventHandler('playerDropped', function()
    local src = source
    K.Busy[src] = nil
    K.Compass[src] = nil
    unload(K.Cid(src))
end)
AddEventHandler('rm:playerUnloaded', function(src, cid) unload(cid or K.Cid(src)) end)
AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for cid in pairs(K.Profiles) do K.Save(cid) end
end)

---------------------------------------------------------------------------
-- Zeitaktion
---------------------------------------------------------------------------
function K.Timed(src, seconds, label, anim)
    if K.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    K.Busy[src] = job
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
    end
    K.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

K.Callback('cancel', function(src)
    local job = K.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Karten zeichnen und studieren
---------------------------------------------------------------------------
local function myMaps(src)
    local out = {}
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Map, { type = 'survey_map' }) or {}) do
        local d = e.doc and e.doc.data or {}
        out[#out + 1] = { slot = e.slot, status = e.status, statusLabel = e.statusLabel, region = d.region, regionLabel = K.RegionLabel[d.region] or tostring(d.region),
            coverage = L.Int(d.coverage), landmarks = L.Int(d.count), author = e.doc and e.doc.issuer or '', at = e.doc and L.Int(e.doc.issued_at) or 0 }
    end
    return out
end

K.Callback('draw', function(src, region)
    local tbl = K.TableAt(src)
    if not tbl then return false, 'not_at_table' end
    if type(region) ~= 'string' or not K.RegionCells[region] then return false, 'invalid_region' end
    local cid = K.Cid(src)
    local pct = K.Coverage(cid, region)
    if pct < C.Draw.MinCoverage then return false, 'coverage_too_low' end
    if K.Count(src, C.Items.Quill) < 1 then return false, 'need_quill' end
    if K.Count(src, C.Items.Paper) < C.Draw.Paper or K.Count(src, C.Items.Ink) < C.Draw.Ink then return false, 'need_materials' end
    if not RM.Bridge.CanCarryItem(src, C.Items.Map, 1) then return false, 'cannot_carry' end
    local ok, why = K.Timed(src, C.Draw.Seconds, 'Karte zeichnen', 'draw')
    if not ok then return false, why end
    return RM.WithLock('carto_draw:' .. cid, function()
        if not RM.Bridge.RemoveItem(src, C.Items.Paper, C.Draw.Paper, nil, nil, 'carto_draw') then return false, 'need_materials' end
        if not RM.Bridge.RemoveItem(src, C.Items.Ink, C.Draw.Ink, nil, nil, 'carto_draw') then
            RM.Bridge.AddItem(src, C.Items.Paper, C.Draw.Paper, nil, nil, 'carto_draw_refund')
            return false, 'need_materials'
        end
        local ids = {}
        for _, lm in ipairs(C.Landmarks) do
            if lm.region == region and K.Found[cid] and K.Found[cid][lm.id] then ids[#ids + 1] = lm.id end
        end
        local packed = L.PackIds(ids, C.Draw.MaxLandmarksOnMap)
        local count = #L.UnpackIds(packed)
        local name = K.Name(src)
        local okD, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Items.Map, {
            type = 'survey_map', holder_cid = cid, holder = name, issuer_cid = cid, issuer = name, valid_days = 3650,
            data = { region = region, coverage = pct, landmarks = packed, count = count },
        }, {
            label = ('Karte von %s (%d %%)'):format(K.RegionLabel[region] or region, pct),
            description = ('Gezeichnet von %s. %d Landmarke(n) eingetragen.'):format(name, count),
        })
        if not okD then
            RM.Bridge.AddItem(src, C.Items.Paper, C.Draw.Paper, nil, nil, 'carto_draw_refund')
            RM.Bridge.AddItem(src, C.Items.Ink, C.Draw.Ink, nil, nil, 'carto_draw_refund')
            return false, serial == 'cannot_carry' and 'cannot_carry' or 'document_failed'
        end
        K.Audit(src, 'map_drawn', { region = region, coverage = pct, landmarks = count, serial = serial, table = tbl.id })
        return true, { view = K.View(src), result = { label = ('Karte von %s gezeichnet'):format(K.RegionLabel[region] or region) } }
    end)
end, { rate = 3, window = 10000 })

K.Callback('study', function(src, slot)
    if not K.TableAt(src) then return false, 'not_at_table' end
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return false, 'invalid_slot' end
    local entry
    for _, e in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, C.Items.Map, { type = 'survey_map' }) or {}) do
        if e.slot == slot then entry = e break end
    end
    if not entry then return false, 'map_not_found' end
    if entry.status == 'forged' or entry.status == 'no_seal' then
        K.Audit(src, 'map_forged', { slot = slot, serial = entry.doc and entry.doc.serial }, 2)
        return false, 'map_forged'
    end
    if entry.status ~= 'valid' then return false, 'map_invalid' end
    local cid = K.Cid(src)
    K.Profile(cid)
    local ids = L.UnpackIds(entry.doc.data and entry.doc.data.landmarks)
    local ok, why = K.Timed(src, C.Draw.StudySeconds, 'Karte studieren', 'study')
    if not ok then return false, why end
    local learned = 0
    for _, id in ipairs(ids) do
        local lm = K.LandmarkById[id]
        if lm and not K.Found[cid][id] then
            if MySQL.insert.await('INSERT IGNORE INTO rm_carto_discoveries (cid, landmark, source, created_at) VALUES (?, ?, ?, ?)', { cid, id, 'learned', now() }) then
                K.Found[cid][id] = MySQL.scalar.await('SELECT source FROM rm_carto_discoveries WHERE cid = ? AND landmark = ?', { cid, id }) or 'learned'
                learned = learned + 1
                TriggerClientEvent(RES .. ':discovered', src, { landmark = landmarkOut(lm, 'learned'), learned = true })
            end
        end
    end
    K.Audit(src, 'map_studied', { serial = entry.doc.serial, learned = learned })
    return true, { view = K.View(src), result = { label = learned > 0 and ('%d Landmarke(n) gelernt'):format(learned) or 'Nichts Neues auf dieser Karte' } }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function K.View(src)
    local cid = K.Cid(src)
    local p = K.Profile(cid)
    local found = K.Found[cid] or {}
    local mine = {}
    for _, lm in ipairs(C.Landmarks) do
        if found[lm.id] then mine[#mine + 1] = landmarkOut(lm, found[lm.id]) end
    end
    local firsts = {}
    for _, r in ipairs(MySQL.query.await('SELECT landmark, name, created_at, cid FROM rm_carto_first ORDER BY created_at DESC LIMIT 40') or {}) do
        local lm = K.LandmarkById[r.landmark]
        if lm then firsts[#firsts + 1] = { label = lm.label, region = K.RegionLabel[lm.region] or lm.region, name = r.name, at = L.Int(r.created_at), mine = r.cid == cid } end
    end
    local regions = {}
    local have = {}
    for _, r in ipairs(MySQL.query.await('SELECT region, pct FROM rm_carto_milestones WHERE cid = ?', { cid }) or {}) do
        have[r.region] = have[r.region] or {}
        have[r.region][L.Int(r.pct)] = true
    end
    for key, cells in pairs(K.RegionCells) do
        local pct, n = K.Coverage(cid, key)
        local total, got = 0, 0
        for _, lm in ipairs(C.Landmarks) do
            if lm.region == key then
                total = total + 1
                if found[lm.id] then got = got + 1 end
            end
        end
        local ms = {}
        for _, m in ipairs(C.Rewards.Milestones) do ms[#ms + 1] = { pct = m.pct, reward = m.reward, done = have[key] and have[key][m.pct] == true } end
        regions[#regions + 1] = { key = key, label = K.RegionLabel[key] or key, pct = pct, cells = n, total = #cells, landmarks = got, landmarksTotal = total, milestones = ms }
    end
    table.sort(regions, function(a, b) return a.label < b.label end)
    local tbl = K.TableAt(src)
    local view = {
        grid = { cols = COLS, rows = ROWS, cell = G.Cell, minX = G.MinX, minY = G.MinY, maxX = G.MaxX, maxY = G.MaxY },
        cells = L.Encode(p.bits), cellCount = p.count, totalCells = TOTAL,
        landmarks = mine, landmarksTotal = #C.Landmarks, firsts = firsts, regions = regions,
        rewards = { landmark = C.Rewards.Landmark, first = C.Rewards.FirstDiscoverer },
        compass = K.Count(src, C.Items.Compass) > 0,
    }
    if tbl then
        view.table = { id = tbl.id, label = tbl.label, minCoverage = C.Draw.MinCoverage, paper = K.Count(src, C.Items.Paper), ink = K.Count(src, C.Items.Ink),
            quill = K.Count(src, C.Items.Quill) > 0, needPaper = C.Draw.Paper, needInk = C.Draw.Ink, maps = myMaps(src) }
    end
    return view
end

K.Callback('view', function(src) return true, K.View(src) end, { rate = 6, window = 10000 })

K.Callback('myLandmarks', function(src)
    local cid = K.Cid(src)
    K.Profile(cid)
    local out = {}
    for _, lm in ipairs(C.Landmarks) do
        local s = K.Found[cid] and K.Found[cid][lm.id]
        if s then out[#out + 1] = landmarkOut(lm, s) end
    end
    return true, out
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Exporte und Start
---------------------------------------------------------------------------
exports('IsReady', function() return K.Ready == true end)
exports('HasDiscovered', function(src, landmark)
    local cid = K.Cid(tonumber(src))
    if not cid then return false end
    K.Profile(cid)
    return K.Found[cid] ~= nil and K.Found[cid][landmark] ~= nil
end)
exports('GetCoverage', function(src, region)
    local cid = K.Cid(tonumber(src))
    if not cid then return 0 end
    return (K.Coverage(cid, region))
end)
exports('GetDiscoveredCells', function(src)
    local cid = K.Cid(tonumber(src))
    local p = cid and K.Profile(cid)
    return p and p.count or 0
end)

RegisterCommand(C.Commands.Book, function(src)
    if src <= 0 or not K.Ready then return end
    TriggerClientEvent(RES .. ':openBook', src)
end, false)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_cartography: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_cartography.sql' }) then
        RM.Log('ERROR', 'rm_cartography: Migration fehlgeschlagen.')
        return
    end
    local regions = RM.SafeExport('rm_core_bridge', 'GetRegions', {}) or {}
    for _, r in ipairs(regions) do K.RegionLabel[r.key] = r.label end
    K.RegionCells = L.RegionCells(G, function(x, y) return RM.GetRegionAt({ x = x, y = y }, regions) end)
    for key, cells in pairs(K.RegionCells) do
        for _, i in ipairs(cells) do cellRegion[i] = key end
        if not K.RegionLabel[key] then K.RegionLabel[key] = key end
    end
    for _, lm in ipairs(C.Landmarks) do
        lm.region = RM.GetRegionAt(lm.coords, regions)
        K.LandmarkById[lm.id] = lm
    end
    K.Ready = true
    RM.Log('INFO', 'rm_cartography bereit: Raster %dx%d (%d Zellen), %d Landmarken.', COLS, ROWS, TOTAL, #C.Landmarks)
end)
