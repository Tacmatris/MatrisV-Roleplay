--[[
    rm_hunting_tanning :: server/main.lua
    Kern: Hilfen, Erfahrung, Quoten, Gesetzeslage, Haeuten, Fallen, Jagdbuch-Ansicht.

    Haeuten (Server-Autoritaet):
      Client meldet nur die Netz-ID. Server prueft: Entity existiert, Ped, kein Spieler, tot, Modell in der Beutetabelle,
      Populationstyp (kein Skript-Ped), Abstand, nicht schon gehaeutet, Messer im Inventar. Zeit laeuft serverseitig.
      Qualitaet wuerfelt der Server (Stufe + Messer-Qualitaet + Zufall). Danach wird der Kadaver geloescht.
      Gesetzeslage (Jagdschein, Schonzeit, Tagesquote, geschuetzte Art) entscheidet ueber Metadaten poached = true.
]]

Hunt = { Ready = false, Busy = {}, Xp = {}, Skinned = {}, Models = {} }
local H = Hunt
local C = Config
local L = HuntLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function H.Audit(src, action, data, sev) RM.Audit(src, 'hunting', action, data, sev or 0) end
function H.Cid(src) return src and RM.GetCid(src) or nil end
function H.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function H.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function H.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function H.ItemLabel(item)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    return type(d) == 'table' and d.label or item
end
function H.Items(src)
    local out = {}
    for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(it) == 'table' and it.name and L.Int(it.count) > 0 then out[#out + 1] = it end
    end
    table.sort(out, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
    return out
end

function H.Has(src, cap, ctx)
    local ok, why, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
    return ok == true, why, type(sum) == 'table' and sum.job or nil
end
function H.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

function H.Season() return RM.SafeExport('rm_core_bridge', 'GetSeason', 'summer') or 'summer' end
--- Ertragsfaktor aus rm_seasons (Jahreszeit + Ereignisse); ohne rm_seasons 1.0
function H.Yield(activity, where)
    if not RM.IsStarted('rm_seasons') then return 1.0 end
    local f = tonumber(RM.SafeExport('rm_seasons', 'GetYieldFactor', 1.0, activity, where, false)) or 1.0
    if f ~= f then return 1.0 end
    return math.max(0, math.min(3.0, f))
end
function H.PriceFactor(item, where)
    if not RM.IsStarted('rm_seasons') then return 1.0 end
    local f = tonumber(RM.SafeExport('rm_seasons', 'GetPriceFactor', 1.0, item, where, false)) or 1.0
    if f ~= f then return 1.0 end
    return math.max(0.2, math.min(3.0, f))
end

function H.Licensed(src)
    if not RM.IsStarted('rm_civil_licenses') then return true end   -- ohne Lizenzmodul gilt die Jagd als frei
    return RM.SafeExport('rm_civil_licenses', 'HasLicenseItem', false, src, C.License) == true
end

function H.Timed(src, seconds, label, anim, check)
    if H.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    H.Busy[src] = job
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
    H.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

function H.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not H.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

H.Callback('cancel', function(src)
    local job = H.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

--- Alle Gegenstaende hinzufuegen oder keinen (bei Fehler wird das bereits Gegebene wieder entfernt)
function H.GiveAll(src, list, reason)
    local given = {}
    for _, g in ipairs(list) do
        if g.count > 0 then
            if not RM.Bridge.AddItem(src, g.item, g.count, g.meta, nil, reason) then
                for _, x in ipairs(given) do RM.Bridge.RemoveItem(src, x.item, x.count, x.meta, nil, reason .. '_rollback') end
                return false
            end
            given[#given + 1] = g
        end
    end
    return true
end

function H.CanCarryAll(src, list)
    for _, g in ipairs(list) do
        if g.count > 0 and not RM.Bridge.CanCarryItem(src, g.item, g.count) then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Erfahrung & Quoten
---------------------------------------------------------------------------
function H.GetXp(cid)
    if not cid then return 0 end
    if H.Xp[cid] == nil then H.Xp[cid] = L.Int(MySQL.scalar.await('SELECT xp FROM rm_hunt_xp WHERE cid = ?', { cid })) end
    return H.Xp[cid]
end
function H.AddXp(cid, xp, poached)
    xp = L.Int(xp)
    if not cid then return end
    H.Xp[cid] = H.GetXp(cid) + math.max(0, xp)
    MySQL.insert([[INSERT INTO rm_hunt_xp (cid, xp, skins, poached) VALUES (?, ?, 1, ?)
        ON DUPLICATE KEY UPDATE xp = xp + VALUES(xp), skins = skins + 1, poached = poached + VALUES(poached)]], { cid, math.max(0, xp), poached and 1 or 0 })
end
function H.Level(cid) return L.Level(H.GetXp(cid), C.Levels) end

function H.Taken(cid, animal)
    return L.Int(MySQL.scalar.await('SELECT n FROM rm_hunt_quota WHERE cid = ? AND day = ? AND animal = ?', { cid, L.DayKey(now()), animal }))
end
function H.CountTaken(cid, animal)
    MySQL.insert.await('INSERT INTO rm_hunt_quota (cid, day, animal, n) VALUES (?, ?, ?, 1) ON DUPLICATE KEY UPDATE n = n + 1', { cid, L.DayKey(now()), animal })
end

--- Gesetzeslage fuer eine Art -> legal, Gruende
function H.Legal(src, animalKey)
    local a = C.Animals[animalKey]
    if not a then return false, { 'unknown' } end
    return L.Legality(a, { licensed = H.Licensed(src), season = H.Season(), taken = H.Taken(H.Cid(src), animalKey), quota = a.quota, defaultQuota = C.DefaultQuota })
end

local WHY_TEXT = { protected = 'geschuetzte Art', no_license = 'ohne Jagdschein', closed_season = 'Schonzeit', over_quota = 'Tagesquote ueberschritten' }
function H.WhyText(list)
    local t = {}
    for _, w in ipairs(list or {}) do t[#t + 1] = WHY_TEXT[w] or w end
    return table.concat(t, ', ')
end

--- Wilderei: Zeugen, Gesetz, Ruf
function H.PoachingWitness(src, animal, why, coords)
    local cid = H.Cid(src)
    H.Audit(src, 'poaching', { animal = animal.label, why = why, coords = coords and { x = coords.x, y = coords.y } or nil }, 1)
    if math.random() < C.Poaching.DetectChance then
        if RM.IsStarted('rm_law') then
            RM.SafeExport('rm_law', 'NotifyLaw', false, 'Wilderei gemeldet', ('Ein Zeuge meldet gewildertes Wild (%s, %s).'):format(animal.label, H.WhyText(why)), coords)
        end
        if RM.IsStarted('rm_aliases') then RM.SafeExport('rm_aliases', 'AddNotoriety', false, src, C.Poaching.Notoriety, 'poaching', coords) end
        H.Audit(src, 'poaching_witnessed', { animal = animal.label, cid = cid }, 1)
    end
end

--- Produkte eines Tiers (Fell/Ganztier, Fleisch, Beigaben). quality fuer Felle; meta bei Wilderei
function H.Products(animal, tier, meta, yieldFactor)
    local list = {}
    if animal.legendary then
        list[#list + 1] = { item = animal.legendary, count = 1, meta = meta }
    elseif animal.carcass then
        list[#list + 1] = { item = animal.carcass, count = 1, meta = meta }
    elseif animal.pelt then
        list[#list + 1] = { item = L.PeltItem(animal.pelt, tier), count = 1, meta = meta }
    end
    if animal.meat then
        local n = L.Scaled(math.random(animal.meat.min, animal.meat.max), yieldFactor)
        if n > 0 then list[#list + 1] = { item = animal.meat.item, count = n, meta = meta } end
    end
    for _, e in ipairs(animal.extras or {}) do
        if math.random() < e.chance then list[#list + 1] = { item = e.item, count = math.random(e.min, e.max), meta = meta } end
    end
    return list
end

---------------------------------------------------------------------------
-- Haeuten
---------------------------------------------------------------------------
function H.KnifeBonus(src)
    local best
    for _, it in ipairs(H.Items(src)) do
        for _, k in ipairs(C.Knives) do
            if it.name == k then
                local q = type(it.metadata) == 'table' and it.metadata.quality or 'good'
                local b = C.KnifeBonus[q] or 0
                if best == nil or b > best then best = b end
            end
        end
    end
    return best
end

local function animalEntity(src, netId)
    netId = RM.V.Int(netId, 1, 0x7FFFFFFF)
    if not netId then return nil, 'invalid_input' end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil, 'no_animal' end
    if GetEntityType(ent) ~= 1 or IsPedAPlayer(ent) then return nil, 'no_animal' end
    local key = H.Models[L.U32(GetEntityModel(ent))]
    if not key then return nil, 'not_huntable' end
    if C.RejectScriptPeds then
        local okP, pop = pcall(GetEntityPopulationType, ent)
        if okP and tonumber(pop) == 7 then return nil, 'not_huntable' end
    end
    if (GetEntityHealth(ent) or 0) > 0 then return nil, 'not_dead' end
    local pos = RM.GetCoords(src)
    local ec = GetEntityCoords(ent)
    if not pos or #(pos - ec) > C.SkinRadius + 1.0 then return nil, 'too_far' end
    return ent, key, ec
end

H.Callback('skin', function(src, netId)
    local ent, key, ec = animalEntity(src, netId)
    if not ent then return false, key end
    if H.Skinned[ent] then return false, 'already_skinned' end
    local bonus = H.KnifeBonus(src)
    if bonus == nil then return false, 'no_knife' end
    local a = C.Animals[key]
    if not RM.Cooldown(src, 'hunt_skin', 2000) then return false, 'rate_limited' end
    H.Skinned[ent] = { by = src, at = now(), pending = true }
    local okT, whyT = H.Timed(src, C.SkinSeconds[a.size] or 10, ('%s haeuten'):format(a.label), 'skin', function()
        if not DoesEntityExist(ent) then return false, 'no_animal' end
        return true
    end)
    if not okT then
        H.Skinned[ent] = nil
        return false, whyT
    end
    return RM.WithLock('hunt_skin:' .. tostring(ent), function()
        if not DoesEntityExist(ent) then H.Skinned[ent] = nil return false, 'no_animal' end
        local cid = H.Cid(src)
        local legal, why = H.Legal(src, key)
        local tier = a.legendary and 'legendary' or L.TierOf(L.QualityScore(H.Level(cid), bonus, math.random(), C.Quality), C.Quality)
        local meta = (not legal) and { poached = true } or nil
        local products = H.Products(a, tier, meta, H.Yield('hunting', ec))
        if not H.CanCarryAll(src, products) then H.Skinned[ent] = nil return false, 'cannot_carry' end
        if not H.GiveAll(src, products, 'hunt_skin') then H.Skinned[ent] = nil return false, 'cannot_carry' end
        H.Skinned[ent] = { by = src, at = now() }
        pcall(DeleteEntity, ent)
        H.CountTaken(cid, key)
        H.AddXp(cid, a.xp + (tier == 'perfect' and 2 or 0), not legal)
        if RM.IsStarted('rm_immersion') then RM.SafeExport('rm_immersion', 'AddDirt', false, src, a.size == 'large' and 8 or 4) end
        local labels = {}
        for _, p in ipairs(products) do labels[#labels + 1] = ('%dx %s'):format(p.count, H.ItemLabel(p.item)) end
        H.Audit(src, 'skin', { animal = key, tier = tier, legal = legal, why = why })
        if not legal then
            H.PoachingWitness(src, a, why, ec)
            RM.Notify(src, ('Achtung: Das war Wilderei (%s).'):format(H.WhyText(why)), 'warning', 8000)
        end
        return true, { label = a.label, tier = tier, legal = legal, why = why, items = labels }
    end)
end, { rate = 4, window = 10000 })

-- Gehaeutet-Liste aufraeumen (Entity-Handles werden wiederverwendet)
CreateThread(function()
    while true do
        Wait(60000)
        local t = now()
        for ent, s in pairs(H.Skinned) do
            if not s.pending and (t - s.at > 600 or not DoesEntityExist(ent)) then H.Skinned[ent] = nil end
            if s.pending and t - s.at > 120 then H.Skinned[ent] = nil end
        end
    end
end)

---------------------------------------------------------------------------
-- Fallen (privat: der Server schickt jedem nur die eigenen)
---------------------------------------------------------------------------
function H.TrapsOf(cid)
    return MySQL.query.await('SELECT * FROM rm_hunt_traps WHERE cid = ? ORDER BY id', { cid }) or {}
end

local function trapOut(r, pos)
    local k = C.Traps.Kinds[r.kind] or {}
    local c = vector3(r.x, r.y, r.z)
    local ready = r.ready_at and L.Int(r.ready_at) <= now()
    return { id = r.id, kind = r.kind, label = k.label or r.kind, prop = k.prop, x = r.x, y = r.y, z = r.z, heading = r.heading,
        bait = r.bait and H.ItemLabel(r.bait) or nil, placedAt = L.Int(r.placed_at), readyAt = r.ready_at and L.Int(r.ready_at) or nil,
        ready = ready == true, dist = pos and math.floor(#(pos - c)) or nil }
end

H.Callback('traps', function(src)
    local pos = RM.GetCoords(src)
    local out = {}
    for _, r in ipairs(H.TrapsOf(H.Cid(src))) do out[#out + 1] = trapOut(r, pos) end
    return true, out
end, { rate = 6, window = 10000 })

local function readyAt(kind, bait, coords, t)
    local k = C.Traps.Kinds[kind]
    return L.TrapReadyAt(t, k.hours, bait and C.Traps.Baits[bait] or 1.0, H.Yield('trapping', coords))
end

H.Callback('placeTrap', function(src, kind, where, heading, bait)
    local k = type(kind) == 'string' and C.Traps.Kinds[kind]
    if not k then return false, 'invalid_input' end
    local p = RM.V.Vec3(where)
    heading = RM.V.Num(heading, 0, 360) or 0.0
    if not p then return false, 'invalid_input' end
    if type(bait) == 'string' and bait ~= '' then
        if not C.Traps.Baits[bait] then return false, 'invalid_bait' end
    else
        bait = nil   -- NUI schickt false statt nil
    end
    local pos = RM.GetCoords(src)
    if not pos or #(pos - p) > 3.0 then return false, 'too_far' end
    if L.InZone(p, C.Traps.Towns) then return false, 'in_town' end
    local cid = H.Cid(src)
    if H.Count(src, k.item) < 1 then return false, 'missing_trap' end
    if bait and H.Count(src, bait) < 1 then return false, 'missing_bait' end
    local okT, whyT = H.Timed(src, C.Traps.Seconds, ('%s aufstellen'):format(k.label), 'trap')
    if not okT then return false, whyT end
    return RM.WithLock('hunt_traps', function()
        if L.Int(MySQL.scalar.await('SELECT COUNT(*) FROM rm_hunt_traps WHERE cid = ?', { cid })) >= C.Traps.MaxPerCharacter then return false, 'trap_limit' end
        local d = C.Traps.MinDistance
        local near = MySQL.scalar.await('SELECT id FROM rm_hunt_traps WHERE x BETWEEN ? AND ? AND y BETWEEN ? AND ? LIMIT 1', { p.x - d, p.x + d, p.y - d, p.y + d })
        if near then return false, 'trap_too_close' end
        if not RM.Bridge.RemoveItem(src, k.item, 1, nil, nil, 'hunt_trap_place') then return false, 'missing_trap' end
        if bait and not RM.Bridge.RemoveItem(src, bait, 1, nil, nil, 'hunt_trap_bait') then
            RM.Bridge.AddItem(src, k.item, 1, nil, nil, 'hunt_trap_rollback')
            return false, 'missing_bait'
        end
        local t = now()
        local id = MySQL.insert.await('INSERT INTO rm_hunt_traps (cid, kind, x, y, z, heading, bait, placed_at, ready_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { cid, kind, p.x, p.y, p.z, heading, bait, t, readyAt(kind, bait, p, t) })
        if not id then
            RM.Bridge.AddItem(src, k.item, 1, nil, nil, 'hunt_trap_rollback')
            if bait then RM.Bridge.AddItem(src, bait, 1, nil, nil, 'hunt_trap_rollback') end
            return false, 'db_error'
        end
        H.Audit(src, 'trap_place', { id = id, kind = kind, bait = bait })
        return true, { id = id }
    end)
end, { rate = 3, window = 10000 })

local function ownTrapNear(src, id)
    id = RM.V.Int(id, 1)
    if not id then return nil, 'invalid_input' end
    local r = MySQL.single.await('SELECT * FROM rm_hunt_traps WHERE id = ?', { id })
    if not r or r.cid ~= H.Cid(src) then return nil, 'unknown_trap' end
    local pos = RM.GetCoords(src)
    if not pos or #(pos - vector3(r.x, r.y, r.z)) > C.Traps.Radius + 1.0 then return nil, 'too_far' end
    return r
end

H.Callback('checkTrap', function(src, id, rebait)
    local r, why = ownTrapNear(src, id)
    if not r then return false, why end
    if type(rebait) ~= 'string' or rebait == '' then rebait = nil end
    if rebait and not C.Traps.Baits[rebait] then return false, 'invalid_bait' end
    local t = now()
    if not r.ready_at or L.Int(r.ready_at) > t then return false, 'trap_not_ready', { readyAt = r.ready_at and L.Int(r.ready_at) or nil } end
    local okT, whyT = H.Timed(src, C.Traps.Seconds, 'Falle leeren', 'trap')
    if not okT then return false, whyT end
    return RM.WithLock('hunt_trap:' .. r.id, function()
        local k = C.Traps.Kinds[r.kind]
        local c = vector3(r.x, r.y, r.z)
        local yield = H.Yield('trapping', c)
        local products, caught, legal, whyL = {}, nil, true, nil
        if math.random() >= L.EmptyChance(C.Traps.EmptyChance, yield) then
            local pick = L.Pick(k.catches, math.random())
            caught = pick and C.Animals[pick.animal] and pick.animal or nil
        end
        if caught then
            local a = C.Animals[caught]
            legal, whyL = H.Legal(src, caught)
            local tier = L.TierOf(L.QualityScore(H.Level(H.Cid(src)), 0, math.random(), C.Quality), C.Quality)
            products = H.Products(a, tier, (not legal) and { poached = true } or nil, 1.0)
            if not H.CanCarryAll(src, products) then return false, 'cannot_carry' end
        end
        local useBait = rebait and H.Count(src, rebait) > 0 and rebait or nil
        local n = MySQL.update.await('UPDATE rm_hunt_traps SET placed_at = ?, ready_at = ?, bait = ? WHERE id = ? AND ready_at = ?',
            { t, readyAt(r.kind, useBait, c, t), useBait, r.id, r.ready_at })
        if n ~= 1 then return false, 'trap_not_ready' end
        if useBait then RM.Bridge.RemoveItem(src, useBait, 1, nil, nil, 'hunt_trap_bait') end
        if not caught then
            H.Audit(src, 'trap_empty', { id = r.id })
            return true, { empty = true }
        end
        if not H.GiveAll(src, products, 'hunt_trap') then return false, 'cannot_carry' end
        local a = C.Animals[caught]
        H.CountTaken(H.Cid(src), caught)
        H.AddXp(H.Cid(src), math.max(1, math.floor(a.xp / 2)), not legal)
        if not legal then H.PoachingWitness(src, a, whyL, c) end
        local labels = {}
        for _, p in ipairs(products) do labels[#labels + 1] = ('%dx %s'):format(p.count, H.ItemLabel(p.item)) end
        H.Audit(src, 'trap_catch', { id = r.id, animal = caught, legal = legal })
        return true, { label = a.label, legal = legal, why = whyL, items = labels }
    end)
end, { rate = 4, window = 10000 })

H.Callback('pickupTrap', function(src, id)
    local r, why = ownTrapNear(src, id)
    if not r then return false, why end
    local k = C.Traps.Kinds[r.kind]
    if not k then return false, 'unknown_trap' end
    if not RM.Bridge.CanCarryItem(src, k.item, 1) then return false, 'cannot_carry' end
    return RM.WithLock('hunt_trap:' .. r.id, function()
        local n = MySQL.update.await('DELETE FROM rm_hunt_traps WHERE id = ? AND cid = ?', { r.id, r.cid })
        if n ~= 1 then return false, 'unknown_trap' end
        RM.Bridge.AddItem(src, k.item, 1, nil, nil, 'hunt_trap_pickup')
        H.Audit(src, 'trap_pickup', { id = r.id })
        return true, {}
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Jagdbuch
---------------------------------------------------------------------------
function H.Journal(src)
    local cid = H.Cid(src)
    local xp = H.GetXp(cid)
    local lv = L.Level(xp, C.Levels)
    local season = H.Season()
    local taken = {}
    for _, r in ipairs(MySQL.query.await('SELECT animal, n FROM rm_hunt_quota WHERE cid = ? AND day = ?', { cid, L.DayKey(now()) }) or {}) do taken[r.animal] = L.Int(r.n) end
    local animals = {}
    for key, a in pairs(C.Animals) do
        animals[#animals + 1] = { key = key, label = a.label, quota = a.quota or C.DefaultQuota, taken = taken[key] or 0,
            closed = L.Contains(a.closed, season), protected = a.protected == true, legendary = a.legendary ~= nil }
    end
    table.sort(animals, function(x, y) return x.label < y.label end)
    local pos = RM.GetCoords(src)
    local traps = {}
    for _, r in ipairs(H.TrapsOf(cid)) do traps[#traps + 1] = trapOut(r, pos) end
    local kinds = {}
    for key, k in pairs(C.Traps.Kinds) do kinds[#kinds + 1] = { key = key, label = k.label, have = H.Count(src, k.item), hours = k.hours } end
    table.sort(kinds, function(x, y) return x.label < y.label end)
    local baits = {}
    for item, f in pairs(C.Traps.Baits) do baits[#baits + 1] = { item = item, label = H.ItemLabel(item), have = H.Count(src, item), factor = f } end
    table.sort(baits, function(x, y) return x.label < y.label end)
    return {
        level = { xp = xp, level = lv, name = C.LevelNames[lv], next = L.NextLevel(xp, C.Levels) },
        licensed = H.Licensed(src), season = season, seasonLabel = H.SeasonLabel(season), animals = animals,
        traps = traps, trapKinds = kinds, baits = baits, maxTraps = C.Traps.MaxPerCharacter, knife = H.KnifeBonus(src) ~= nil,
    }
end

local SEASON_LABEL = { spring = 'Fruehling', summer = 'Sommer', autumn = 'Herbst', winter = 'Winter' }
function H.SeasonLabel(s) return SEASON_LABEL[s] or s end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_hunting_tanning: rm_core_bridge nicht bereit.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_hunting.sql' }) then
        RM.Log('ERROR', 'rm_hunting_tanning: Migration fehlgeschlagen.')
        return
    end
    local n = 0
    for key, a in pairs(C.Animals) do
        for _, m in ipairs(a.models) do
            H.Models[L.U32(GetHashKey(m))] = key
            n = n + 1
        end
    end
    H.Ready = true
    RM.Log('INFO', 'rm_hunting_tanning bereit: %d Arten, %d Modelle.', RM.TableSize(C.Animals), n)
end)

AddEventHandler('playerDropped', function()
    local src = source
    local job = H.Busy[src]
    if job then job.cancelled = true end
end)
