--[[
    rm_stables :: server/horses.lua
    Pferde-Datensaetze, Zustandswechsel (Umstellen, Genesung), Stall-Uebersicht, Katalogkauf, Umbenennen,
    Pferdepapiere, Diebstahlmeldung, Pflege ueber ox_inventory-Items, Bindung und Vernachlaessigung, Brandzeichen-Pruefung.
]]

local V, C, L = Stables, Config, StablesLogic
local CARE = C.Care

V.OverviewParts = {}

---------------------------------------------------------------------------
-- Datensaetze
---------------------------------------------------------------------------
function V.Decode(r)
    if not r then return nil end
    local breed = C.Breeds[r.breed]
    return {
        id = L.Int(r.id), owner_cid = r.owner_cid, name = r.name, breed = r.breed, model = r.model, gender = r.gender,
        birth_at = L.Int(r.birth_at), stable = r.stable, status = r.status,
        stats = L.NormStats(RM.JsonDecode(r.stats, {}), breed and breed.stats),
        bond = L.Int(r.bond), hunger = L.Int(r.hunger), clean = L.Int(r.clean), care_at = L.Int(r.care_at),
        ailments = L.NormAilments(RM.JsonDecode(r.ailments, {}), C.Ailments),
        sale_price = L.Int(r.sale_price), sire_id = r.sire_id and L.Int(r.sire_id) or nil, dam_id = r.dam_id and L.Int(r.dam_id) or nil,
        generation = L.Int(r.generation), papers_serial = r.papers_serial or '', origin = r.origin or 'catalog', stolen = L.Int(r.stolen) == 1,
        transfer_at = L.Int(r.transfer_at), recover_at = L.Int(r.recover_at), renamed_at = L.Int(r.renamed_at),
        acquired_at = L.Int(r.acquired_at), created_at = L.Int(r.created_at),
    }
end

--- Faellige Zustandswechsel nachziehen (Umstellung angekommen, Genesung abgeschlossen)
function V.Normalize(h, now)
    if not h then return nil end
    now = now or os.time()
    if h.status == 'transfer' and h.transfer_at > 0 and h.transfer_at <= now then
        local n = MySQL.update.await("UPDATE rm_horses SET status = 'stabled', transfer_at = 0 WHERE id = ? AND status = 'transfer' AND transfer_at <= ?", { h.id, now })
        if (n or 0) == 1 then h.status, h.transfer_at = 'stabled', 0 end
    elseif h.status == 'injured' and h.recover_at > 0 and h.recover_at <= now and not V.Out[h.id] then
        local list = {}
        for _, a in ipairs(h.ailments) do if a ~= 'knocked_out' then list[#list + 1] = a end end
        local n = MySQL.update.await("UPDATE rm_horses SET status = 'stabled', recover_at = 0, ailments = ? WHERE id = ? AND status = 'injured' AND recover_at > 0 AND recover_at <= ?",
            { json.encode(list), h.id, now })
        if (n or 0) == 1 then h.status, h.recover_at, h.ailments = 'stabled', 0, list end
    end
    return h
end

function V.GetHorse(id)
    id = math.tointeger(tonumber(id))
    if not id or id < 1 then return nil end
    return V.Normalize(V.Decode(MySQL.single.await('SELECT * FROM rm_horses WHERE id = ?', { id })))
end

function V.HorsesOf(owner)
    local rows = MySQL.query.await("SELECT * FROM rm_horses WHERE owner_cid = ? AND status <> 'sold' ORDER BY id", { owner }) or {}
    local out, now = {}, os.time()
    for _, r in ipairs(rows) do out[#out + 1] = V.Normalize(V.Decode(r), now) end
    return out
end

function V.CountHorses(owner)
    return L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_horses WHERE owner_cid = ? AND status <> 'sold'", { owner }))
end

function V.HorseValue(h, now) return L.HorseValue(C, h, now or os.time()) end

function V.IsPregnant(id)
    if not RM.IsStarted('rm_vet_breeding') then return false end
    return RM.SafeExport('rm_vet_breeding', 'IsPregnant', false, id) == true
end

--- Leiden setzen (sortiert, nur bekannte)
function V.SetAilments(id, list)
    list = L.NormAilments(list, C.Ailments)
    MySQL.update.await('UPDATE rm_horses SET ailments = ? WHERE id = ?', { json.encode(list), id })
    return list
end
function V.AddAilment(id, a)
    if not C.Ailments[a] then return false end
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or L.HasAilment(h.ailments, a) then return false end
        h.ailments[#h.ailments + 1] = a
        V.SetAilments(id, h.ailments)
        return true
    end)
end

---------------------------------------------------------------------------
-- Ausgabe an die NUI
---------------------------------------------------------------------------
local STATUS_LABEL = { stabled = 'im Stall', out = 'unterwegs', injured = 'verletzt', transfer = 'wird umgestellt', sold = 'verkauft' }
V.STATUS_LABEL = STATUS_LABEL

function V.AilmentList(list)
    local out = {}
    for _, a in ipairs(list or {}) do out[#out + 1] = { key = a, label = C.Ailments[a] or a } end
    return out
end

function V.HorseOut(h, stableId, now)
    now = now or os.time()
    local o = V.Out[h.id]
    local hunger, clean = L.CareNow(CARE, h, now, o ~= nil)
    local value = V.HorseValue(h, now)
    local cat = L.CatalogEntry(C, h.model)
    local stage = L.AgeStage(C.Age, h.birth_at, now)
    local here = h.stable == stableId
    local out = {
        id = h.id, name = h.name, breed = h.breed, breedLabel = (C.Breeds[h.breed] or {}).label or h.breed, coat = cat and cat.coat or '',
        model = h.model, gender = h.gender, genderLabel = L.GENDERS[h.gender] or h.gender, stage = stage, ageDays = math.floor(L.AgeDays(h.birth_at, now)),
        stable = h.stable, stableLabel = V.StableLabel(h.stable), here = here, status = h.status, statusLabel = STATUS_LABEL[h.status] or h.status,
        out = o ~= nil, downed = o ~= nil and o.downed ~= nil, stats = h.stats, bond = h.bond, hunger = hunger, clean = clean,
        ailments = V.AilmentList(h.ailments), value = value, origin = h.origin, generation = h.generation, stolen = h.stolen,
        papers = h.papers_serial ~= '', transferAt = h.transfer_at, recoverAt = h.recover_at, salePrice = h.sale_price,
        ridable = stage == 'adult', buyback = L.Buyback(C, value, h.origin),
    }
    if stableId and not here and h.status == 'stabled' then
        local from, to = C.Stables[h.stable], C.Stables[stableId]
        if from and to then out.transferFee = L.TransferFee(C.Transfer, #(from.coords - to.coords)) end
    end
    if h.status == 'injured' and not o and h.recover_at == 0 then out.recoverFee = CARE.RecoveryFee end
    return out
end

function V.Overview(src, stableId)
    local stable = C.Stables[stableId]
    local cid = V.Cid(src)
    local data = {
        stable = { id = stableId, label = stable.label, city = stable.city, cityLabel = V.CityLabel(stable.city), wagons = stable.wagons == true },
        limits = { horses = C.Limits.MaxHorses, wagons = C.Limits.MaxWagons },
        fees = { transferMinutes = C.Transfer.Minutes, papers = C.PapersFee, recoveryHours = CARE.RecoveryHours },
    }
    for name, fn in pairs(V.OverviewParts) do
        local ok, part = pcall(fn, src, cid, stableId, stable)
        if ok then data[name] = part else RM.Log('ERROR', 'rm_stables Uebersicht %s: %s', name, tostring(part)) end
    end
    return data
end

V.OverviewParts.horses = function(src, cid, stableId)
    local out, now = {}, os.time()
    for _, h in ipairs(V.HorsesOf(cid)) do out[#out + 1] = V.HorseOut(h, stableId, now) end
    return out
end

V.OverviewParts.catalog = function(src, cid, stableId, stable)
    local out = {}
    for i, e in ipairs(C.Catalog) do
        if stable.tiers and stable.tiers[e.tier] then
            local breed = C.Breeds[e.breed] or {}
            out[#out + 1] = { idx = i, model = e.model, breed = e.breed, breedLabel = breed.label or e.breed, coat = e.coat, tier = e.tier,
                price = e.price, tax = V.TaxOf(stable.city, 'sales', e.price), stats = breed.stats }
        end
    end
    return out
end

V.OverviewParts.cash = function(src)
    return tonumber(RM.Bridge.GetMoney(src, 'cash')) or 0
end

V.Callback('open', function(src)
    local stableId, _, why = V.RequireStable(src)
    if not stableId then return false, why end
    return true, V.Overview(src, stableId)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Pferdepapiere
---------------------------------------------------------------------------
--- Stellt neue Papiere aus (alte werden widerrufen). Rueckgabe: serial | nil, Grund
function V.IssueHorsePapers(src, h, issuer)
    local cid = V.Cid(src)
    if not cid or cid ~= h.owner_cid then return nil, 'not_owner' end
    local holder = V.Name(src)
    local cat = L.CatalogEntry(C, h.model)
    local breedLabel = (C.Breeds[h.breed] or {}).label or h.breed
    local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.HorsePapers, {
        type = 'horse_papers', holder_cid = cid, holder = holder, issuer = issuer or 'Stallregister', issuer_job = C.Job,
        data = { horse = h.id, name = h.name, breed = breedLabel, coat = cat and cat.coat or '', gender = L.GENDERS[h.gender] or h.gender,
            born = os.date('%d.%m.%Y', h.birth_at), sire = h.sire_id or 0, dam = h.dam_id or 0, generation = h.generation, owner = holder },
    }, {
        label = ('Pferdepapiere: %s'):format(h.name),
        description = ('%s, %s (%s). Eigentuemer: %s. Brandzeichen Nr. %d. Ausgestellt: %s.'):format(h.name, breedLabel, L.GENDERS[h.gender] or h.gender,
            holder, h.id, issuer or 'Stallregister'),
    })
    if not ok then return nil, serial or 'issue_failed' end
    if h.papers_serial ~= '' then
        RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, h.papers_serial, 'Ersetzt durch ' .. serial, src)
    end
    MySQL.update.await('UPDATE rm_horses SET papers_serial = ? WHERE id = ?', { serial, h.id })
    h.papers_serial = serial
    return serial
end

--- Alte Papiere ungueltig machen (Verkauf ohne neue Papiere, NPC-Ankauf)
function V.RevokePapers(h, note, src)
    if h.papers_serial ~= '' then
        RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, h.papers_serial, note, src)
        MySQL.update.await("UPDATE rm_horses SET papers_serial = '' WHERE id = ?", { h.id })
        h.papers_serial = ''
    end
end

V.Callback('papers', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'stb_papers', 5000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.owner_cid ~= cid or h.status == 'sold' then return false, 'not_owner' end
        if not RM.Bridge.CanCarryItem(src, C.HorsePapers, 1) then return false, 'cannot_carry' end
        local okPay, via = V.Pay(src, C.PapersFee, ('Pferdepapiere %s'):format(h.name))
        if not okPay then return false, via or 'insufficient_funds' end
        local serial, err = V.IssueHorsePapers(src, h, stable.label)
        if not serial then
            V.Payout(cid, C.PapersFee, 'Pferdepapiere erstattet', via)
            return false, err
        end
        V.BookTax(stable.city, 'sales', C.PapersFee, 'horse_papers')
        V.Audit(src, 'papers_reissued', { horse = id, serial = serial })
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Katalogkauf
---------------------------------------------------------------------------
V.Callback('buyHorse', function(src, idx, gender, name)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    idx = RM.V.Int(idx, 1, #C.Catalog)
    local entry = idx and C.Catalog[idx]
    if not entry or not (stable.tiers and stable.tiers[entry.tier]) then return false, 'invalid_input' end
    gender = L.ValidGender(gender)
    name = L.ValidName(name, C.Limits.NameMin, C.Limits.NameMax)
    if not gender or not name then return false, 'invalid_name' end
    local cid = V.Cid(src)
    if not RM.Cooldown(src, 'stb_buy', 4000) then return false, 'rate_limited' end
    return RM.WithLock('stables:owner:' .. cid, function()
        if V.CountHorses(cid) >= C.Limits.MaxHorses then return false, 'horse_limit' end
        local tax = V.TaxOf(stable.city, 'sales', entry.price)
        local total = entry.price + tax
        local okPay, via = V.Pay(src, total, ('Pferdekauf %s'):format(entry.coat))
        if not okPay then return false, via or 'insufficient_funds' end
        local breed = C.Breeds[entry.breed] or { stats = {} }
        local stats = {}
        for _, k in ipairs(L.STATS) do stats[k] = (breed.stats[k] or 50) + math.random(-3, 3) end
        stats = L.NormStats(stats)
        local now = os.time()
        local id = MySQL.insert.await([[INSERT INTO rm_horses (owner_cid, name, breed, model, gender, birth_at, stable, status, stats, bond, hunger, clean, care_at,
            origin, acquired_at, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, 'stabled', ?, 0, 100, 100, ?, 'catalog', ?, ?)]],
            { cid, name, entry.breed, entry.model, gender, now - C.Age.CatalogAgeDays * 86400, stableId, json.encode(stats), now, now, now })
        if not id then
            V.Payout(cid, total, 'Pferdekauf storniert', via)
            return false, 'db_error'
        end
        V.BookTax(stable.city, 'sales', tax, 'horse_buy')
        V.LogTrade('buy', id, nil, 'npc', cid, entry.price, tax, stableId)
        local h = V.GetHorse(id)
        local serial = V.IssueHorsePapers(src, h, stable.label)
        V.Audit(src, 'horse_buy', { horse = id, model = entry.model, price = entry.price, tax = tax })
        RM.Notify(src, serial and ('%s gehoert jetzt dir. Die Pferdepapiere liegen in deiner Tasche.'):format(name)
            or ('%s gehoert jetzt dir. Papiere bitte am Stall neu ausstellen lassen (kein Platz).'):format(name), 'success', 8000)
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Umbenennen, Diebstahl melden
---------------------------------------------------------------------------
V.Callback('rename', function(src, id, name)
    local stableId, _, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    name = L.ValidName(name, C.Limits.NameMin, C.Limits.NameMax)
    if not id or not name then return false, 'invalid_name' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.owner_cid ~= cid or h.status == 'sold' then return false, 'not_owner' end
        if os.time() - h.renamed_at < C.Limits.RenameCooldownHours * 3600 then return false, 'rename_cooldown' end
        MySQL.update.await('UPDATE rm_horses SET name = ?, renamed_at = ? WHERE id = ? AND owner_cid = ?', { name, os.time(), id, cid })
        V.Audit(src, 'horse_rename', { horse = id, from = h.name, to = name })
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })

V.Callback('reportStolen', function(src, id, flag)
    local stableId, _, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = V.Cid(src)
    local n = MySQL.update.await("UPDATE rm_horses SET stolen = ? WHERE id = ? AND owner_cid = ? AND status <> 'sold'", { flag == true and 1 or 0, id, cid })
    if (n or 0) ~= 1 then return false, 'not_owner' end
    V.Audit(src, flag == true and 'horse_reported_stolen' or 'horse_stolen_cleared', { horse = id }, flag == true and 1 or 0)
    return true, V.Overview(src, stableId)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Genesung (niedergestrecktes Pferd im Stall)
---------------------------------------------------------------------------
V.Callback('recover', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = V.Cid(src)
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.owner_cid ~= cid then return false, 'not_owner' end
        if h.status ~= 'injured' or V.Out[id] then return false, 'not_injured' end
        if h.stable ~= stableId then return false, 'wrong_stable' end
        if h.recover_at > 0 then return false, 'already_recovering' end
        local okPay, via = V.Pay(src, CARE.RecoveryFee, ('Genesung %s'):format(h.name))
        if not okPay then return false, via or 'insufficient_funds' end
        local n = MySQL.update.await("UPDATE rm_horses SET recover_at = ? WHERE id = ? AND status = 'injured' AND recover_at = 0",
            { os.time() + CARE.RecoveryHours * 3600, id })
        if (n or 0) ~= 1 then
            V.Payout(cid, CARE.RecoveryFee, 'Genesung erstattet', via)
            return false, 'already_recovering'
        end
        if not V.JobPut(C.Job, CARE.RecoveryFee, 'recovery:' .. id) then V.BookTax(stable.city, 'sales', CARE.RecoveryFee, 'horse_recovery') end
        V.Audit(src, 'horse_recovery', { horse = id, fee = CARE.RecoveryFee })
        return true, V.Overview(src, stableId)
    end)
end, { rate = 3, window = 10000 })

--- Stallbursche (stable.care) versorgt ein Pferd in Genesung sofort
V.Callback('careRecover', function(src, id)
    local stableId, stable, why = V.RequireStable(src)
    if not stableId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local okCap, capWhy = V.Use(src, 'stable.care', { job = C.Job, coords = stable.coords })
    if not okCap then return false, capWhy or 'no_capability' end
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.status ~= 'injured' or V.Out[id] or h.stable ~= stableId then return false, 'not_injured' end
        if h.recover_at == 0 then return false, 'not_recovering' end
        if h.owner_cid == V.Cid(src) then return false, 'self_approval' end
        MySQL.update.await("UPDATE rm_horses SET recover_at = ? WHERE id = ? AND status = 'injured' AND recover_at > 0", { os.time(), id })
        V.Normalize(V.GetHorse(id))
        V.Audit(src, 'horse_care_recover', { horse = id, owner = h.owner_cid })
        local ownerSrc = V.SrcOf(h.owner_cid)
        if ownerSrc then RM.Notify(ownerSrc, ('%s wurde im %s versorgt und ist wieder auf den Beinen.'):format(h.name, stable.label), 'success') end
        return true, V.Overview(src, stableId)
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Pflege ueber ox_inventory (Futter, Buerste, Wiederbelebungstonikum)
---------------------------------------------------------------------------
--- Naechstes ausgegebenes Pferd im Radius um den Spieler. Rueckgabe: id, o, entity
function V.NearestOutHorse(src, radius, pred)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    local best, bestD
    for id, o in pairs(V.Out) do
        local ent = V.Entity(o.netId)
        if ent and (not pred or pred(o)) then
            local d = #(GetEntityCoords(ent) - pc)
            if d <= radius and (not bestD or d < bestD) then best, bestD = id, d end
        end
    end
    if not best then return nil end
    return best, V.Out[best], V.Entity(V.Out[best].netId)
end

local function feedHorse(src, item)
    local feed = CARE.Feed[item]
    local id, o = V.NearestOutHorse(src, 3.5, function(x) return not x.downed end)
    if not id then return end
    local now = os.time()
    if o.feedAt and now - o.feedAt < CARE.FeedCooldownSec then return end
    o.feedAt = now
    RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.status ~= 'out' then return end
        local hunger, clean = L.CareNow(CARE, h, now, true)
        hunger = L.AddCapped(hunger, feed.hunger, 100)
        local bond = h.bond
        if h.owner_cid == V.Cid(src) then bond = L.AddCapped(bond, feed.bond, CARE.BondMax) end
        MySQL.update.await("UPDATE rm_horses SET hunger = ?, clean = ?, bond = ?, care_at = ? WHERE id = ? AND status = 'out'", { hunger, clean, bond, now, id })
    end)
end

local function brushHorse(src)
    local id, o = V.NearestOutHorse(src, 3.5, function(x) return not x.downed end)
    if not id then return end
    local now = os.time()
    if o.brushAt and now - o.brushAt < CARE.Brush.cooldownSec then
        RM.Notify(src, 'Das Fell glaenzt schon.', 'info')
        return
    end
    o.brushAt = now
    RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or h.status ~= 'out' then return end
        local hunger = L.CareNow(CARE, h, now, true)
        local bond = h.bond
        if h.owner_cid == V.Cid(src) then bond = L.AddCapped(bond, CARE.Brush.bond, CARE.BondMax) end
        MySQL.update.await("UPDATE rm_horses SET hunger = ?, clean = ?, bond = ?, care_at = ? WHERE id = ? AND status = 'out'",
            { hunger, CARE.Brush.clean, bond, now, id })
    end)
end

local careHandlers = {}
local function registerCareHook()
    if not RM.IsStarted('ox_inventory') then return end
    local filter = { [CARE.Brush.item] = true, [CARE.Reviver] = true }
    for item in pairs(CARE.Feed) do filter[item] = true end
    local ok, hookId = pcall(function()
        return exports.ox_inventory:registerHook('usingItem', function() end, { itemFilter = filter })
    end)
    if not ok or not hookId then
        RM.Log('WARN', 'rm_stables: usingItem-Hook konnte nicht registriert werden.')
        return
    end
    -- ox vergibt nach einem Neustart dieselben IDs: Handler nur einmal anmelden
    if careHandlers[hookId] then return end
    careHandlers[hookId] = true
    AddEventHandler(hookId, function(success, payload)
        if not success or type(payload) ~= 'table' or not V.Ready then return end
        local src = tonumber(payload.source)
        local item = type(payload.item) == 'table' and payload.item.name or nil
        if not src or type(item) ~= 'string' then return end
        if item == CARE.Reviver then
            local id = V.NearestOutHorse(src, 3.5, function(x) return x.downed ~= nil end)
            if id then V.ReviveHorse(id, src, 'reviver') end
        elseif item == CARE.Brush.item then
            brushHorse(src)
        elseif CARE.Feed[item] then
            feedHorse(src, item)
        end
    end)
end

V.On('ready', registerCareHook)
AddEventHandler('onResourceStart', function(res)
    if res == 'ox_inventory' and V.Ready then SetTimeout(1000, registerCareHook) end
end)

---------------------------------------------------------------------------
-- Bindung & Vernachlaessigung (alle BondTickMinutes)
---------------------------------------------------------------------------
V.On('tick', function(now)
    if not V.Due('bond_tick', CARE.BondTickMinutes * 60, now) then return end
    for id, o in pairs(V.Out) do
        if not o.downed then
            RM.WithLock('stables:h:' .. id, function()
                local h = V.GetHorse(id)
                if not h or h.status ~= 'out' then return end
                local hunger, clean = L.CareNow(CARE, h, now, true)
                local bond = h.bond
                local ent = V.Entity(o.netId)
                local ped = GetPlayerName(o.src) and GetPlayerPed(o.src) or 0
                if ent and ped ~= 0 and #(GetEntityCoords(ent) - GetEntityCoords(ped)) <= CARE.BondRadius then
                    bond = L.AddCapped(bond, CARE.BondPerTick, CARE.BondMax)
                end
                local list, changed = h.ailments, false
                if hunger == 0 and not L.HasAilment(list, CARE.StarvingAilment) and math.random() < CARE.NeglectChance then
                    list[#list + 1] = CARE.StarvingAilment
                    changed = true
                end
                if clean == 0 and not L.HasAilment(list, CARE.DirtyAilment) and math.random() < CARE.NeglectChance then
                    list[#list + 1] = CARE.DirtyAilment
                    changed = true
                end
                if changed then
                    list = L.NormAilments(list, C.Ailments)
                    if GetPlayerName(o.src) then RM.Notify(o.src, ('%s geht es nicht gut - ein Tierarzt sollte es ansehen.'):format(h.name), 'warning', 8000) end
                    V.Audit(o.src, 'horse_neglect', { horse = id, ailments = list }, 0)
                end
                MySQL.update.await("UPDATE rm_horses SET hunger = ?, clean = ?, bond = ?, ailments = ?, care_at = ? WHERE id = ? AND status = 'out'",
                    { hunger, clean, bond, json.encode(list), now, id })
            end)
        end
    end
end)

---------------------------------------------------------------------------
-- Brandzeichen pruefen (Gesetz: law.inspect_documents; Eigentuemer: eigene Pferde)
---------------------------------------------------------------------------
local function ownerName(h)
    local s = V.SrcOf(h.owner_cid)
    if s then return V.Name(s) end
    if h.papers_serial ~= '' then
        local doc = RM.SafeExport('rm_core_bridge', 'GetDocument', nil, h.papers_serial)
        if type(doc) == 'table' and type(doc.data) == 'table' and type(doc.data.owner) == 'string' and doc.data.owner ~= '' then return doc.data.owner end
    end
    return 'unbekannt'
end

V.Callback('brand', function(src, netId)
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    local ent = netId and V.Entity(netId)
    if not ent then return false, 'no_horse' end
    local pc = RM.GetCoords(src)
    if not pc or #(GetEntityCoords(ent) - pc) > C.Law.InspectRadius + 0.5 then return false, 'too_far' end
    if not RM.Cooldown(src, 'stb_brand', 2000) then return false, 'rate_limited' end
    local state = Entity(ent).state
    local poolJob = state.rm_pool
    if poolJob then
        return true, { pool = true, jobLabel = (RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, poolJob) or {}).label or poolJob }
    end
    local id = math.tointeger(state.rm_horse)
    if not id then return true, { unbranded = true } end
    local h = V.GetHorse(id)
    if not h then return true, { unbranded = true } end
    local cid = V.Cid(src)
    local isOwner = h.owner_cid == cid
    local isLaw = V.Has(src, C.Law.InspectCap, { coords = pc })
    local base = { id = h.id, breedLabel = (C.Breeds[h.breed] or {}).label or h.breed, genderLabel = L.GENDERS[h.gender] or h.gender,
        stage = L.AgeStage(C.Age, h.birth_at, os.time()) }
    if not isOwner and not isLaw then
        base.foreign = true
        return true, base
    end
    base.name = h.name
    base.owner = isOwner
    base.ownerName = h.owner_cid == C.JobOwner and 'Stall-Bestand' or ownerName(h)
    base.stolen = h.stolen
    base.papers = h.papers_serial ~= ''
    base.serial = isLaw and h.papers_serial or nil
    base.stableLabel = V.StableLabel(h.stable)
    base.ailments = V.AilmentList(h.ailments)
    if isLaw and not isOwner then V.Audit(src, 'brand_inspect', { horse = id, stolen = h.stolen }, 0) end
    return true, base
end, { rate = 6, window = 10000 })
