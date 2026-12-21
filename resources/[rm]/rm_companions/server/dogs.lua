--[[
    rm_companions :: server/dogs.lua
    Daten, Zwinger-Uebersicht, Kauf, Umbenennen, Papiere, Verkauf (Zwinger / Spieler), Erholung,
    Pflege (Futter, Buerste, Arznei per ox usingItem-Hook), Streicheln, Ausbildung, Bindung & Vernachlaessigung.
]]

local V, C, L = Companions, Config, CompanionLogic
local CARE, T, TR = C.Care, C.Trade, C.Training
local RES = GetCurrentResourceName()

V.OverviewParts = {}

---------------------------------------------------------------------------
-- Daten
---------------------------------------------------------------------------
function V.Decode(r)
    if not r then return nil end
    r.id = L.Int(r.id)
    r.birth_at, r.care_at, r.acquired_at = L.Int(r.birth_at), L.Int(r.care_at), L.Int(r.acquired_at)
    r.hunger, r.clean, r.bond, r.obedience = L.Int(r.hunger), L.Int(r.clean), L.Int(r.bond), L.Int(r.obedience)
    r.last_train, r.injured_at, r.renamed_at = L.Int(r.last_train), L.Int(r.injured_at), L.Int(r.renamed_at)
    r.ailments = L.NormAilments(RM.JsonDecode(r.ailments, {}), C.Ailments)
    r.papers_serial = r.papers_serial or ''
    return r
end
function V.GetDog(id)
    id = L.Int(id)
    if id <= 0 then return nil end
    return V.Decode(MySQL.single.await("SELECT * FROM rm_companions WHERE id = ? AND status <> 'sold'", { id }))
end
function V.DogsOf(cid)
    local out = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_companions WHERE owner_cid = ? AND status <> 'sold' ORDER BY id", { cid }) or {}) do
        out[#out + 1] = V.Decode(r)
    end
    return out
end
function V.CountDogs(cid)
    return L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_companions WHERE owner_cid = ? AND status <> 'sold'", { cid }))
end
function V.SetAilments(id, list)
    MySQL.update.await('UPDATE rm_companions SET ailments = ? WHERE id = ?', { json.encode(L.NormAilments(list, C.Ailments)), id })
end
function V.AddAilment(id, a)
    local d = V.GetDog(id)
    if not d or not C.Ailments[a] or L.HasAilment(d.ailments, a) then return false end
    d.ailments[#d.ailments + 1] = a
    V.SetAilments(id, d.ailments)
    return true
end
function V.BreedLabel(breed) return (C.Breeds[breed] or {}).label or breed end

--- Oeffentliche Sicht (NUI, Exporte fuer rm_vet_breeding)
function V.Public(d, now)
    now = now or os.time()
    local o = V.Out[d.id]
    local hunger, clean = L.CareNow(CARE, d, now, d.status == 'out')
    local value = L.Value(C, d, now)
    local labels = {}
    for _, a in ipairs(d.ailments) do labels[#labels + 1] = { key = a, label = C.Ailments[a] or a } end
    return {
        id = d.id, owner_cid = d.owner_cid, name = d.name, breed = d.breed, breedLabel = V.BreedLabel(d.breed), model = d.model,
        gender = d.gender, genderLabel = L.GENDERS[d.gender] or d.gender, stage = L.AgeStage(C.Age, d.birth_at, now),
        ageDays = math.floor(L.AgeDays(d.birth_at, now)), status = d.status, kennel = d.kennel, kennelLabel = V.KennelLabel(d.kennel),
        hunger = hunger, clean = clean, bond = d.bond, obedience = d.obedience, ailments = d.ailments, ailmentLabels = labels,
        out = o ~= nil, netId = o and o.netId or nil, downed = o ~= nil and o.downed ~= nil, papers = d.papers_serial ~= '',
        acquired_at = d.acquired_at, value = value, buyback = L.Buyback(C, value), unlocked = L.Unlocked(C.Unlock, d.obedience),
        injured_at = d.injured_at, recoverAt = d.status == 'injured' and d.injured_at + C.Downed.RecoveryHours * 3600 or nil,
    }
end

---------------------------------------------------------------------------
-- Papiere
---------------------------------------------------------------------------
function V.IssuePapers(src, d, issuer)
    local cid = V.Cid(src)
    if not cid or cid ~= d.owner_cid then return nil, 'not_owner' end
    local holder = V.Name(src)
    local breedLabel = V.BreedLabel(d.breed)
    local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Papers.Item, {
        type = 'dog_papers', holder_cid = cid, holder = holder, issuer = issuer or C.Papers.Issuer,
        data = { dog = d.id, name = d.name, breed = breedLabel, gender = L.GENDERS[d.gender] or d.gender, born = os.date('%d.%m.%Y', d.birth_at), owner = holder },
    }, {
        label = ('Hundepapiere: %s'):format(d.name),
        description = ('%s, %s (%s). Halter: %s. Marke Nr. %d.'):format(d.name, breedLabel, L.GENDERS[d.gender] or d.gender, holder, d.id),
    })
    if not ok then return nil, serial or 'issue_failed' end
    if d.papers_serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, d.papers_serial, 'Ersetzt durch ' .. serial, src) end
    MySQL.update.await('UPDATE rm_companions SET papers_serial = ? WHERE id = ?', { serial, d.id })
    d.papers_serial = serial
    return serial
end
function V.RevokePapers(d, note, src)
    if d.papers_serial ~= '' then
        RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, d.papers_serial, note, src)
        MySQL.update.await("UPDATE rm_companions SET papers_serial = '' WHERE id = ?", { d.id })
        d.papers_serial = ''
    end
end

---------------------------------------------------------------------------
-- Uebersicht
---------------------------------------------------------------------------
function V.Overview(src, kennelId)
    local cid = V.Cid(src)
    local now = os.time()
    local data = { kennel = { id = kennelId, label = V.KennelLabel(kennelId) }, cash = tonumber(RM.Bridge.GetMoney(src, 'cash')) or 0 }
    for name, fn in pairs(V.OverviewParts) do
        local ok, part = pcall(fn, src, cid, kennelId, now)
        if ok then data[name] = part else RM.Log('ERROR', 'rm_companions Uebersicht %s: %s', name, tostring(part)) end
    end
    return data
end

V.OverviewParts.dogs = function(src, cid, kennelId, now)
    local out = {}
    for _, d in ipairs(V.DogsOf(cid)) do
        local p = V.Public(d, now)
        p.here = d.kennel == kennelId
        p.tooNew = now - d.acquired_at < T.BuybackMinOwnedHours * 3600
        p.recoverReady = d.status == 'injured' and now >= (p.recoverAt or 0)
        out[#out + 1] = p
    end
    return out
end
V.OverviewParts.catalog = function()
    local out = {}
    for _, key in ipairs(C.BreedOrder) do
        local b = C.Breeds[key]
        if b then out[#out + 1] = { key = key, label = b.label, price = b.price, learn = b.learn } end
    end
    return out
end
V.OverviewParts.info = function(src, cid, kennelId, now)
    local used = L.Int(MySQL.scalar.await("SELECT COALESCE(SUM(price), 0) FROM rm_companion_trades WHERE kind = 'npc' AND from_cid = ? AND created_at >= ?",
        { cid, now - 86400 }))
    return { maxDogs = C.Limits.MaxDogs, papersFee = C.Papers.Fee, recoveryFee = C.Downed.RecoveryFee, buybackLeft = math.max(0, T.BuybackDailyCap - used),
        unlock = C.Unlock, nameMin = C.Limits.NameMin, nameMax = C.Limits.NameMax, p2pMax = T.P2PMaxPrice }
end

local function requireKennel(src)
    local id, k = V.KennelAt(src)
    if not id then return nil, nil, 'not_at_kennel' end
    return id, k
end
local function ownDog(cid, id)
    local d = V.GetDog(id)
    if not d or d.owner_cid ~= cid then return nil, 'not_owner' end
    return d
end

V.Callback('open', function(src)
    local kennelId, _, why = requireKennel(src)
    if not kennelId then return false, why end
    return true, V.Overview(src, kennelId)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Kauf
---------------------------------------------------------------------------
V.Callback('buy', function(src, breed, gender, name)
    local kennelId, kennel, why = requireKennel(src)
    if not kennelId then return false, why end
    breed = RM.V.Key(breed, 32)
    gender = L.ValidGender(gender)
    name = L.ValidName(name, C.Limits.NameMin, C.Limits.NameMax)
    local b = breed and C.Breeds[breed]
    if not b or not gender then return false, 'invalid_input' end
    if not name then return false, 'invalid_name' end
    if not RM.Cooldown(src, 'cmp_buy', 4000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('companions:owner:' .. cid, function()
        if V.CountDogs(cid) >= C.Limits.MaxDogs then return false, 'dog_limit' end
        local tax = V.TaxOf(kennel.city, T.TaxKind, b.price)
        local okPay, via = V.Pay(src, b.price + tax, ('Hund %s'):format(b.label))
        if not okPay then return false, via or 'insufficient_funds' end
        local now = os.time()
        local id = MySQL.insert.await([[INSERT INTO rm_companions (owner_cid, name, breed, model, gender, birth_at, kennel, status, care_at, acquired_at, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, 'kennel', ?, ?, ?)]], { cid, name, breed, b.model, gender, now - C.Age.CatalogAgeDays * 86400, kennelId, now, now, now })
        if not id then
            V.Payout(cid, b.price + tax, 'Hundekauf erstattet', via)
            return false, 'db_error'
        end
        V.BookTax(kennel.city, T.TaxKind, tax, 'dog_buy')
        V.LogTrade('buy', id, 'npc', cid, b.price, tax, kennelId)
        local d = V.GetDog(id)
        local serial = d and V.IssuePapers(src, d, kennel.label)
        V.Audit(src, 'dog_buy', { dog = id, breed = breed, price = b.price, tax = tax })
        RM.Notify(src, ('%s wartet im Zwinger.%s'):format(name, serial and ' Die Papiere liegen in deiner Tasche.' or ''), 'success')
        return true, V.Overview(src, kennelId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Umbenennen, Papiere
---------------------------------------------------------------------------
V.Callback('rename', function(src, id, name)
    local kennelId, kennel, why = requireKennel(src)
    if not kennelId then return false, why end
    id = RM.V.Int(id, 1)
    name = L.ValidName(name, C.Limits.NameMin, C.Limits.NameMax)
    if not id then return false, 'invalid_input' end
    if not name then return false, 'invalid_name' end
    local cid = V.Cid(src)
    return RM.WithLock('companions:d:' .. id, function()
        local d, err = ownDog(cid, id)
        if not d then return false, err end
        if os.time() - d.renamed_at < C.Limits.RenameCooldownHours * 3600 then return false, 'rename_cooldown' end
        MySQL.update.await('UPDATE rm_companions SET name = ?, renamed_at = ? WHERE id = ?', { name, os.time(), id })
        d.name = name
        if d.papers_serial ~= '' then V.IssuePapers(src, d, kennel.label) end
        local o = V.Out[id]
        if o then TriggerClientEvent(RES .. ':renamed', src, o.netId, name) end
        return true, V.Overview(src, kennelId)
    end)
end, { rate = 3, window = 10000 })

V.Callback('papers', function(src, id)
    local kennelId, kennel, why = requireKennel(src)
    if not kennelId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = V.Cid(src)
    local d, err = ownDog(cid, id)
    if not d then return false, err end
    local okPay, via = V.Pay(src, C.Papers.Fee, 'Hundepapiere')
    if not okPay then return false, via or 'insufficient_funds' end
    local serial, sWhy = V.IssuePapers(src, d, kennel.label)
    if not serial then
        V.Payout(cid, C.Papers.Fee, 'Hundepapiere erstattet', via)
        return false, sWhy
    end
    V.Treasury(kennel.city, C.Papers.Fee, 'dog_papers')
    return true, V.Overview(src, kennelId)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Verkauf an den Zwinger (Geldschoepfung: gedeckelt, erst nach Mindestbesitz)
---------------------------------------------------------------------------
V.Callback('sellNpc', function(src, id)
    local kennelId, _, why = requireKennel(src)
    if not kennelId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = V.Cid(src)
    return RM.WithLock('companions:d:' .. id, function()
        local d, err = ownDog(cid, id)
        if not d then return false, err end
        if d.status ~= 'kennel' or V.Out[id] then return false, 'not_in_kennel' end
        if d.kennel ~= kennelId then return false, 'wrong_kennel' end
        local now = os.time()
        if now - d.acquired_at < T.BuybackMinOwnedHours * 3600 then return false, 'too_new' end
        local price = L.Buyback(C, L.Value(C, d, now))
        local used = L.Int(MySQL.scalar.await("SELECT COALESCE(SUM(price), 0) FROM rm_companion_trades WHERE kind = 'npc' AND from_cid = ? AND created_at >= ?",
            { cid, now - 86400 }))
        if price <= 0 or used + price > T.BuybackDailyCap then return false, 'daily_cap' end
        local n = MySQL.update.await("UPDATE rm_companions SET status = 'sold', owner_cid = 'npc' WHERE id = ? AND owner_cid = ? AND status = 'kennel'", { id, cid })
        if (n or 0) ~= 1 then return false, 'dog_changed' end
        if not V.GiveCash(src, price, ('Hund %s verkauft'):format(d.name)) then
            MySQL.update.await("UPDATE rm_companions SET status = 'kennel', owner_cid = ? WHERE id = ? AND status = 'sold'", { cid, id })
            return false, 'payout_failed'
        end
        V.RevokePapers(d, 'An den Zwinger verkauft', src)
        V.LogTrade('npc', id, cid, 'npc', price, 0, kennelId)
        V.Audit(src, 'dog_sell_npc', { dog = id, price = price })
        RM.Notify(src, ('%s an den Zwinger verkauft: %s.'):format(d.name, V.Money(price)), 'success')
        return true, V.Overview(src, kennelId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Verkauf an einen Spieler (Zustimmung, Kaeufer zahlt zuerst, neue Papiere)
---------------------------------------------------------------------------
V.Callback('sellPlayer', function(src, id, target, price)
    local kennelId, kennel, why = requireKennel(src)
    if not kennelId then return false, why end
    id = RM.V.Int(id, 1)
    target = RM.V.ServerId(target)
    price = RM.V.Int(price, 1, T.P2PMaxPrice)
    if not id or not target or not price or target == src then return false, 'invalid_input' end
    if not RM.IsPlayerLoaded(target) or not RM.ArePlayersNear(src, target, 8.0) then return false, 'target_too_far' end
    if not RM.Cooldown(src, 'cmp_p2p', 8000) then return false, 'rate_limited' end
    local cid, tcid = V.Cid(src), V.Cid(target)
    if not tcid or tcid == cid then return false, 'invalid_input' end
    return RM.WithLock('companions:d:' .. id, function()
        local d, err = ownDog(cid, id)
        if not d then return false, err end
        if d.status ~= 'kennel' or V.Out[id] then return false, 'not_in_kennel' end
        if d.kennel ~= kennelId then return false, 'wrong_kennel' end
        if os.time() - d.acquired_at < T.SaleCooldownHours * 3600 then return false, 'sale_cooldown' end
        if V.CountDogs(tcid) >= C.Limits.MaxDogs then return false, 'buyer_dog_limit' end
        local tax = V.TaxOf(kennel.city, T.TaxKind, price)
        local text = ('%s bietet dir %s an (%s, %s, Gehorsam %d) fuer %s.'):format(V.Name(src), d.name, V.BreedLabel(d.breed),
            L.GENDERS[d.gender] or d.gender, d.obedience, V.Money(price))
        if not V.Ask(target, 'Hundekauf', text, 'Kaufen', 'Ablehnen') then return false, 'declined' end
        if not RM.ArePlayersNear(src, target, 8.0) or V.KennelAt(src) ~= kennelId then return false, 'target_too_far' end
        return RM.WithLock('companions:owner:' .. tcid, function()
            if V.CountDogs(tcid) >= C.Limits.MaxDogs then return false, 'buyer_dog_limit' end
            local okPay, via = V.Pay(target, price, ('Hundekauf %s'):format(d.name))
            if not okPay then return false, 'buyer_insufficient_funds' end
            local n = MySQL.update.await("UPDATE rm_companions SET owner_cid = ?, acquired_at = ? WHERE id = ? AND owner_cid = ? AND status = 'kennel'",
                { tcid, os.time(), id, cid })
            if (n or 0) ~= 1 then
                V.Payout(tcid, price, 'Hundekauf erstattet', via)
                return false, 'dog_changed'
            end
            if not V.Payout(cid, price - tax, ('Hundeverkauf %s'):format(d.name)) then
                RM.Log('ERROR', 'Hundeverkauf %d: Erloes %d fuer %s nicht gutgeschrieben.', id, price - tax, cid)
                V.Audit(src, 'dog_payout_failed', { dog = id, amount = price - tax }, 2)
            end
            V.BookTax(kennel.city, T.TaxKind, tax, 'dog_p2p')
            d.owner_cid = tcid
            if not V.IssuePapers(target, d, kennel.label) then V.RevokePapers(d, 'Verkauft an ' .. tcid, src) end
            V.LogTrade('p2p', id, cid, tcid, price, tax, kennelId)
            V.Audit(src, 'dog_p2p', { dog = id, buyer = tcid, price = price, tax = tax })
            RM.Notify(target, ('%s gehoert jetzt dir.'):format(d.name), 'success')
            return true, V.Overview(src, kennelId)
        end)
    end)
end, { rate = 3, window = 15000 })

---------------------------------------------------------------------------
-- Erholung im Zwinger (bewusstlos eingeliefert)
---------------------------------------------------------------------------
V.Callback('recover', function(src, id)
    local kennelId, kennel, why = requireKennel(src)
    if not kennelId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local cid = V.Cid(src)
    return RM.WithLock('companions:d:' .. id, function()
        local d, err = ownDog(cid, id)
        if not d then return false, err end
        if d.status ~= 'injured' then return false, 'not_injured' end
        if d.kennel ~= kennelId then return false, 'wrong_kennel' end
        if os.time() < d.injured_at + C.Downed.RecoveryHours * 3600 then return false, 'not_ready_yet' end
        local okPay, via = V.Pay(src, C.Downed.RecoveryFee, ('Erholung %s'):format(d.name))
        if not okPay then return false, via or 'insufficient_funds' end
        local rest = {}
        for _, a in ipairs(d.ailments) do if a ~= 'knocked_out' then rest[#rest + 1] = a end end
        local n = MySQL.update.await("UPDATE rm_companions SET status = 'kennel', ailments = ?, injured_at = 0 WHERE id = ? AND status = 'injured'",
            { json.encode(rest), id })
        if (n or 0) ~= 1 then
            V.Payout(cid, C.Downed.RecoveryFee, 'Erholung erstattet', via)
            return false, 'dog_changed'
        end
        V.Treasury(kennel.city, C.Downed.RecoveryFee, 'dog_recover')
        return true, V.Overview(src, kennelId)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Pflege am ausgefuehrten Hund
---------------------------------------------------------------------------
--- Naechster ausgefuehrter Hund im Radius. Rueckgabe: id, o, entity
function V.NearestOutDog(src, radius, pred)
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

local function alive(o) return o.downed == nil end

local function feedDog(src, item)
    local food = CARE.Food[item]
    local id, o = V.NearestOutDog(src, CARE.ActionRadius, alive)
    if not id then return end
    local now = os.time()
    if o.feedAt and now - o.feedAt < CARE.FeedCooldownSec then return end
    o.feedAt = now
    RM.WithLock('companions:d:' .. id, function()
        local d = V.GetDog(id)
        if not d or d.status ~= 'out' then return end
        local hunger, clean = L.CareNow(CARE, d, now, true)
        hunger = L.AddCapped(hunger, food.hunger, 100)
        local bond = d.bond
        if d.owner_cid == V.Cid(src) then bond = L.AddCapped(bond, food.bond, CARE.BondMax) end
        MySQL.update.await("UPDATE rm_companions SET hunger = ?, clean = ?, bond = ?, care_at = ? WHERE id = ? AND status = 'out'", { hunger, clean, bond, now, id })
    end)
end

local function brushDog(src)
    local id, o = V.NearestOutDog(src, CARE.ActionRadius, alive)
    if not id then return end
    local now = os.time()
    if o.brushAt and now - o.brushAt < CARE.Brush.cooldownSec then
        RM.Notify(src, 'Das Fell glaenzt schon.', 'info')
        return
    end
    o.brushAt = now
    RM.WithLock('companions:d:' .. id, function()
        local d = V.GetDog(id)
        if not d or d.status ~= 'out' then return end
        local hunger = L.CareNow(CARE, d, now, true)
        local bond = d.bond
        if d.owner_cid == V.Cid(src) then bond = L.AddCapped(bond, CARE.Brush.bond, CARE.BondMax) end
        MySQL.update.await("UPDATE rm_companions SET hunger = ?, clean = ?, bond = ?, care_at = ? WHERE id = ? AND status = 'out'",
            { hunger, CARE.Brush.clean, bond, now, id })
    end)
    RM.Notify(src, 'Gebuerstet.', 'success')
end

--- Vor-Pruefung des Hooks: ohne passenden Hund wird das Item nicht verbraucht
local function hasTarget(src, item)
    if item == C.Downed.Reviver then
        return V.NearestOutDog(src, CARE.ActionRadius, function(o) return o.downed ~= nil end) ~= nil
    end
    return V.NearestOutDog(src, CARE.ActionRadius, alive) ~= nil
end

local careHandlers = {}
local function registerCareHook()
    if not RM.IsStarted('ox_inventory') then return end
    local filter = { [CARE.Brush.item] = true, [C.Downed.Reviver] = true }
    for item in pairs(CARE.Food) do filter[item] = true end
    local ok, hookId = pcall(function()
        return exports.ox_inventory:registerHook('usingItem', function(payload)
            local src = tonumber(payload and payload.source)
            local item = type(payload) == 'table' and type(payload.item) == 'table' and payload.item.name or nil
            if not src or not item or not V.Ready then return false end
            if not hasTarget(src, item) then
                RM.Notify(src, item == C.Downed.Reviver and 'Kein bewusstloser Hund in der Naehe.' or 'Kein Hund in der Naehe.', 'error')
                return false
            end
            return true
        end, { itemFilter = filter })
    end)
    if not ok or not hookId then
        RM.Log('WARN', 'rm_companions: usingItem-Hook konnte nicht registriert werden.')
        return
    end
    if careHandlers[hookId] then return end
    careHandlers[hookId] = true
    AddEventHandler(hookId, function(success, payload)
        if not success or type(payload) ~= 'table' or not V.Ready then return end
        local src = tonumber(payload.source)
        local item = type(payload.item) == 'table' and payload.item.name or nil
        if not src or type(item) ~= 'string' then return end
        if item == C.Downed.Reviver then
            local id = V.NearestOutDog(src, CARE.ActionRadius, function(o) return o.downed ~= nil end)
            if id then V.ReviveDog(id, src, 'reviver') end
        elseif item == CARE.Brush.item then
            brushDog(src)
        elseif CARE.Food[item] then
            feedDog(src, item)
        end
    end)
end
V.On('ready', registerCareHook)
AddEventHandler('onResourceStart', function(res)
    if res == 'ox_inventory' and V.Ready then SetTimeout(1000, registerCareHook) end
end)

---------------------------------------------------------------------------
-- Streicheln (Bindung), Ausbildung
---------------------------------------------------------------------------
V.Callback('pet', function(src, netId)
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    local cid = V.Cid(src)
    local id, o = V.NearestOutDog(src, CARE.ActionRadius, function(x) return x.netId == netId and x.cid == cid and x.downed == nil end)
    if not id then return false, 'no_dog' end
    local now = os.time()
    if o.petAt and now - o.petAt < CARE.PetCooldownSec then return true, { bond = nil } end
    o.petAt = now
    return RM.WithLock('companions:d:' .. id, function()
        local d = V.GetDog(id)
        if not d or d.status ~= 'out' then return false, 'no_dog' end
        local bond = L.AddCapped(d.bond, CARE.PetBond, CARE.BondMax)
        MySQL.update.await("UPDATE rm_companions SET bond = ? WHERE id = ? AND status = 'out'", { bond, id })
        return true, { bond = bond }
    end)
end, { rate = 6, window = 10000 })

V.Callback('train', function(src, netId)
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    if not netId then return false, 'invalid_input' end
    local id, o, ent = V.NearestOutDog(src, TR.Radius, function(x) return x.netId == netId and x.downed == nil end)
    if not id then return false, 'no_dog' end
    local cid = V.Cid(src)
    local own = o.cid == cid
    if not own and not V.Has(src, TR.Cap, { coords = RM.GetCoords(src) }) then return false, 'no_capability' end
    if V.Count(src, TR.Treat) < 1 then return false, 'no_treat' end
    local d = V.GetDog(id)
    if not d or d.status ~= 'out' then return false, 'no_dog' end
    if d.obedience >= 100 then return false, 'fully_trained' end
    local ready = L.TrainReady(d.last_train, os.time(), TR.CooldownMinutes)
    if not ready then return false, 'dog_tired' end
    if not own then
        local owner = V.SrcOf(d.owner_cid)
        if not owner or not RM.ArePlayersNear(src, owner, 15.0) then return false, 'owner_not_here' end
        if not V.Ask(owner, 'Ausbildung', ('%s moechte %s ausbilden.'):format(V.Name(src), d.name), 'Einverstanden', 'Nein') then return false, 'declined' end
        local okCap, capWhy = V.Use(src, TR.Cap, { coords = RM.GetCoords(src) })
        if not okCap then return false, capWhy or 'no_capability' end
    end
    local okT, tWhy = V.Timed(src, { seconds = TR.Seconds, label = ('Ausbildung: %s'):format(d.name), anim = 'train', ent = ent, radius = TR.Radius })
    if not okT then return false, tWhy end
    if not RM.Bridge.RemoveItem(src, TR.Treat, 1, nil, nil, 'companion_train') then return false, 'no_treat' end
    return RM.WithLock('companions:d:' .. id, function()
        local fresh = V.GetDog(id)
        if not fresh or fresh.status ~= 'out' then return false, 'no_dog' end
        local learn = (C.Breeds[fresh.breed] or {}).learn or 1.0
        local obedience, gain = L.TrainStep(fresh.obedience, fresh.bond, learn, math.random(TR.Gain[1], TR.Gain[2]))
        local bond = own and L.AddCapped(fresh.bond, 1, CARE.BondMax) or fresh.bond
        local n = MySQL.update.await("UPDATE rm_companions SET obedience = ?, bond = ?, last_train = ? WHERE id = ? AND status = 'out' AND last_train = ?",
            { obedience, bond, os.time(), id, fresh.last_train })
        if (n or 0) ~= 1 then return false, 'dog_tired' end
        V.Audit(src, 'train', { dog = id, gain = gain, obedience = obedience, own = own })
        local unlocked = L.Unlocked(C.Unlock, obedience)
        local ownerSrc = V.SrcOf(fresh.owner_cid)
        if ownerSrc then TriggerClientEvent(RES .. ':trained', ownerSrc, o.netId, unlocked) end
        return true, { obedience = obedience, gain = gain, unlocked = unlocked, name = fresh.name }
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Takt: Bindung (alle BondTickMinutes) und Vernachlaessigung (stuendlich)
---------------------------------------------------------------------------
V.On('tick', function(now)
    if V.Due('bond_tick', CARE.BondTickMinutes * 60, now) then
        for id, o in pairs(V.Out) do
            if not o.downed then
                local ent = V.Entity(o.netId)
                local pc = RM.GetCoords(o.src)
                if ent and pc and #(GetEntityCoords(ent) - pc) <= CARE.BondRadius then
                    MySQL.update("UPDATE rm_companions SET bond = LEAST(?, bond + ?) WHERE id = ? AND status = 'out'", { CARE.BondMax, CARE.BondPerTick, id })
                end
            end
        end
    end
    if V.Due('neglect_tick', 3600, now) then
        for id, o in pairs(V.Out) do
            if not o.downed then
                RM.WithLock('companions:d:' .. id, function()
                    local d = V.GetDog(id)
                    if not d or d.status ~= 'out' then return end
                    local hunger, clean = L.CareNow(CARE, d, now, true)
                    if hunger <= 0 and math.random() < CARE.NeglectChance and V.AddAilment(id, 'sick') then
                        RM.Notify(o.src, ('%s ist krank - es hat zu lange nichts gefressen.'):format(d.name), 'warning')
                    end
                    if clean <= 0 and math.random() < CARE.NeglectChance and V.AddAilment(id, math.random() < 0.5 and 'worms' or 'infection') then
                        RM.Notify(o.src, ('%s ist krank - das Fell ist verwahrlost.'):format(d.name), 'warning')
                    end
                end)
            end
        end
    end
end)
