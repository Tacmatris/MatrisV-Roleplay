--[[
    rm_stables :: server/api.lua
    Exports fuer andere Module (rm_vet_breeding, rm_wrangler, rm_law ...). Alle pruefen ihre Eingaben selbst;
    der Aufrufer prueft Rechte (Capabilities) und Ort, bevor er schreibt.
]]

local V, C, L = Stables, Config, StablesLogic

--- Oeffentliche Kopie eines Pferds (ohne interne Felder)
local function public(h)
    if not h then return nil end
    local now = os.time()
    local o = V.Out[h.id]
    local hunger, clean = L.CareNow(C.Care, h, now, o ~= nil)
    return {
        id = h.id, owner_cid = h.owner_cid, name = h.name, breed = h.breed, breedLabel = (C.Breeds[h.breed] or {}).label or h.breed,
        model = h.model, gender = h.gender, birth_at = h.birth_at, stage = L.AgeStage(C.Age, h.birth_at, now), stable = h.stable,
        status = h.status, stats = RM.DeepCopy(h.stats), bond = h.bond, hunger = hunger, clean = clean, ailments = RM.DeepCopy(h.ailments),
        generation = h.generation, sire_id = h.sire_id, dam_id = h.dam_id, origin = h.origin, stolen = h.stolen,
        value = V.HorseValue(h, now), out = o ~= nil, netId = o and o.netId or nil, downed = o ~= nil and o.downed ~= nil,
        papers_serial = h.papers_serial,
    }
end

exports('IsReady', function() return V.Ready == true end)

exports('GetHorse', function(id)
    if not V.Ready then return nil end
    return public(V.GetHorse(id))
end)

--- Pferd zu einer Netz-ID (nur ausgegebene Pferde dieses Moduls)
exports('GetHorseByNet', function(netId)
    if not V.Ready then return nil end
    local ent = V.Entity(netId)
    if not ent then return nil end
    local id = math.tointeger(Entity(ent).state.rm_horse)
    if not id or not V.Out[id] or V.Out[id].netId ~= math.tointeger(netId) then return nil end
    return public(V.GetHorse(id))
end)

--- Ausgegebener Wagen zu einer Netz-ID (rm_convoys): { id, owner_cid, model, label, name } | nil
exports('GetWagonByNet', function(netId)
    if not V.Ready then return nil end
    local ent = V.Entity(netId)
    if not ent then return nil end
    local id = math.tointeger(Entity(ent).state.rm_wagon)
    local o = id and V.WagonsOut[id]
    if not o or o.netId ~= math.tointeger(netId) then return nil end
    local w = V.GetWagon(id)
    if not w then return nil end
    local label = w.model
    for _, d in ipairs(C.Wagons) do if d.model == w.model then label = d.label break end end
    return { id = w.id, owner_cid = w.owner_cid, model = w.model, label = label, name = w.name }
end)

exports('GetHorsesOf', function(cid)
    if not V.Ready or not V.ValidCid(cid) then return {} end
    local out = {}
    for _, h in ipairs(V.HorsesOf(cid)) do out[#out + 1] = public(h) end
    return out
end)

exports('CountHorses', function(cid)
    if not V.Ready or not V.ValidCid(cid) then return 0 end
    return V.CountHorses(cid)
end)

exports('CanOwnMore', function(cid)
    if not V.Ready or not V.ValidCid(cid) then return false end
    return V.CountHorses(cid) < C.Limits.MaxHorses
end)

--- Ist das (ausgegebene) Pferd naeher als radius an coords? Rueckgabe: true | false, Grund
exports('IsHorseNear', function(id, coords, radius)
    if not V.Ready then return false, 'not_ready' end
    local o = V.Out[math.tointeger(tonumber(id)) or 0]
    if not o then return false, 'not_out' end
    local ent = V.Entity(o.netId)
    if not ent or type(coords) ~= 'vector3' then return false, 'horse_gone' end
    return #(GetEntityCoords(ent) - coords) <= (tonumber(radius) or 4.0)
end)

exports('GetStables', function()
    local out = {}
    for id, s in pairs(C.Stables) do out[#out + 1] = { id = id, label = s.label, city = s.city, coords = s.coords } end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end)

exports('StableAt', function(src)
    src = tonumber(src)
    if not src then return nil end
    return (V.StableAt(src))
end)

exports('HorseValue', function(id)
    local h = V.Ready and V.GetHorse(id)
    return h and V.HorseValue(h) or 0
end)

---------------------------------------------------------------------------
-- Leiden (rm_vet_breeding)
---------------------------------------------------------------------------
exports('AddAilment', function(id, ailment)
    if not V.Ready or type(ailment) ~= 'string' or ailment == 'knocked_out' then return false end
    id = math.tointeger(tonumber(id))
    return id and V.AddAilment(id, ailment) or false
end)

--- Leiden entfernen. 'knocked_out' belebt ein niedergestrecktes Pferd wieder bzw. beendet die Genesung im Stall.
exports('RemoveAilment', function(id, ailment, bySrc)
    if not V.Ready or type(ailment) ~= 'string' then return false, 'invalid_input' end
    id = math.tointeger(tonumber(id))
    if not id then return false, 'invalid_input' end
    if ailment == 'knocked_out' then
        local o = V.Out[id]
        if o and o.downed then return V.ReviveHorse(id, tonumber(bySrc), 'vet') end
        return RM.WithLock('stables:h:' .. id, function()
            local h = V.GetHorse(id)
            if not h or h.status ~= 'injured' or V.Out[id] then return false, 'not_injured' end
            MySQL.update.await("UPDATE rm_horses SET recover_at = ? WHERE id = ? AND status = 'injured'", { os.time(), id })
            V.Normalize(V.GetHorse(id))
            return true
        end)
    end
    return RM.WithLock('stables:h:' .. id, function()
        local h = V.GetHorse(id)
        if not h or not L.HasAilment(h.ailments, ailment) then return false, 'no_ailment' end
        local list = {}
        for _, a in ipairs(h.ailments) do if a ~= ailment then list[#list + 1] = a end end
        V.SetAilments(id, list)
        return true
    end)
end)

exports('ReviveHorse', function(id, bySrc, how)
    if not V.Ready then return false, 'not_ready' end
    return V.ReviveHorse(math.tointeger(tonumber(id)) or 0, tonumber(bySrc), type(how) == 'string' and how:sub(1, 16) or 'export')
end)

--- Hengst zum Wallach machen (Tierarzt)
exports('GeldHorse', function(id)
    if not V.Ready then return false, 'not_ready' end
    id = math.tointeger(tonumber(id))
    if not id then return false, 'invalid_input' end
    local n = MySQL.update.await("UPDATE rm_horses SET gender = 'gelding' WHERE id = ? AND gender = 'stallion'", { id })
    return (n or 0) == 1
end)

---------------------------------------------------------------------------
-- Neue Pferde (Zucht, Wildfang)
---------------------------------------------------------------------------
--- data: owner_cid, name, model, gender, stats, birth_at, stable, origin ('bred'|'wild'), sire_id, dam_id, generation, ignoreLimit
--- Rueckgabe: id | false, Grund. Papiere stellt IssuePapers aus (Besitzer muss online sein).
exports('CreateHorse', function(data)
    if not V.Ready then return false, 'not_ready' end
    if type(data) ~= 'table' then return false, 'invalid_input' end
    local owner = data.owner_cid
    if owner ~= C.JobOwner and not V.ValidCid(owner) then return false, 'invalid_owner' end
    local model = type(data.model) == 'string' and data.model:lower() or nil
    local breed = L.ModelBreed(C, model)
    if not breed then return false, 'invalid_model' end
    local gender = L.ValidGender(data.gender, true)
    local name = L.ValidName(data.name, C.Limits.NameMin, C.Limits.NameMax)
    local stable = type(data.stable) == 'string' and C.Stables[data.stable] and data.stable or nil
    local origin = (data.origin == 'bred' or data.origin == 'wild') and data.origin or nil
    if not gender or not name or not stable or not origin then return false, 'invalid_input' end
    local now = os.time()
    local birth = math.tointeger(tonumber(data.birth_at)) or now
    if birth > now or birth < now - 3650 * 86400 then return false, 'invalid_input' end
    local stats = L.NormStats(data.stats, (C.Breeds[breed] or {}).stats)
    return RM.WithLock('stables:owner:' .. owner, function()
        if owner == C.JobOwner then
            if L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_horses WHERE owner_cid = ? AND status <> 'sold'", { owner })) >= C.Limits.StockMax then
                return false, 'stock_full'
            end
        elseif not data.ignoreLimit and V.CountHorses(owner) >= C.Limits.MaxHorses then
            return false, 'horse_limit'
        end
        local id = MySQL.insert.await([[INSERT INTO rm_horses (owner_cid, name, breed, model, gender, birth_at, stable, status, stats, bond, hunger, clean, care_at,
            sire_id, dam_id, generation, origin, acquired_at, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, 'stabled', ?, 0, 100, 100, ?, ?, ?, ?, ?, ?, ?)]], {
            owner, name, breed, model, gender, birth, stable, json.encode(stats), now,
            math.tointeger(tonumber(data.sire_id)), math.tointeger(tonumber(data.dam_id)), RM.Clamp(math.tointeger(tonumber(data.generation)) or 0, 0, 255),
            origin, now, now })
        if not id then return false, 'db_error' end
        V.Audit(V.SrcOf(owner), 'horse_created', { horse = id, origin = origin, model = model, owner = owner })
        return id
    end)
end)

--- Papiere fuer ein Pferd ausstellen (Besitzer src muss online und Eigentuemer sein)
exports('IssuePapers', function(id, src, issuer)
    if not V.Ready then return nil, 'not_ready' end
    local h = V.GetHorse(id)
    src = tonumber(src)
    if not h or not src then return nil, 'invalid_input' end
    return V.IssueHorsePapers(src, h, type(issuer) == 'string' and issuer:sub(1, 64) or nil)
end)

--- Wert eines (noch nicht eingetragenen) erwachsenen, gesunden Pferds: fuer Ankaufspreise anderer Module (rm_wrangler).
--- Rueckgabe: Cent | 0 (unbekanntes Modell)
exports('EstimateValue', function(model, stats)
    model = type(model) == 'string' and model:lower() or nil
    local breed = model and L.ModelBreed(C, model)
    if not breed then return 0 end
    local now = os.time()
    return L.HorseValue(C, { breed = breed, model = model, stats = stats, birth_at = now - (C.Age.CatalogAgeDays or 30) * 86400, ailments = {} }, now)
end)

--- Rasse eines Modells mit Grundwerten (Zucht: Obergrenze der Vererbung). Rueckgabe: { breed, label, stats } | nil
exports('GetBreedInfo', function(model)
    local breed = L.ModelBreed(C, model)
    local b = breed and C.Breeds[breed]
    if not b then return nil end
    return { breed = breed, label = b.label, stats = RM.DeepCopy(b.stats) }
end)
