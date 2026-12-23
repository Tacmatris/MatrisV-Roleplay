--[[
    rm_vet_breeding :: server/care.lua
    Untersuchen und Behandeln (Feld und Stall), Hengst legen, Tierarztrechnungen, NPC-Tierarzt, Praxis-Uebersicht.

    Schutz:
      * Behandeln nur mit vet.treat (im Dienst), am Tier (Server-Distanz zur Entitaet), mit dem passenden Item (wird verbraucht).
      * Dauer misst der Server; Bewegung des Tierarztes oder des Tiers bricht ab, Item bleibt dann erhalten.
      * Rechnungen nur mit vet.bill (max_amount), Patient stimmt zu, Geld geht in die Praxis-Kasse.
      * NPC-Tierarzt nur ohne Tierarzt im Dienst; Gebuehr in die Stadtkasse.
]]

local V, C, L = Vet, Config, VetLogic

V.PracticeParts = {}

local function ownerName(cid)
    local s = V.SrcOf(cid)
    return s and V.Name(s) or nil
end

local function treatInfo(src, species, ailments)
    local out = {}
    for _, a in ipairs(ailments or {}) do
        local t = L.Treatment(C.Treatments, species, a)
        out[#out + 1] = { key = a, label = C.AilmentLabels[a] or a, treat = t and t.label or nil, item = t and t.item or nil,
            itemLabel = t and V.ItemLabel(t.item) or nil, have = t and (tonumber(RM.Bridge.GetItemCount(src, t.item)) or 0) or 0 }
    end
    return out
end

---------------------------------------------------------------------------
-- Untersuchen
---------------------------------------------------------------------------
V.Callback('examine', function(src, netId)
    local a = V.AnimalByNet(netId)
    if not a then return false, 'no_animal' end
    local pc = RM.GetCoords(src)
    if not pc or #(GetEntityCoords(a.ent) - pc) > C.TreatRadius + 0.5 then return false, 'too_far' end
    if not RM.Cooldown(src, 'vet_exam', 1500) then return false, 'rate_limited' end
    local isVet = V.Has(src, 'vet.treat', { job = C.Job, coords = pc })
    local cid = V.Cid(src)
    if not isVet and a.rec.owner_cid ~= cid then return false, 'no_capability' end
    local r = a.rec
    local out = {
        species = a.species, id = a.id, netId = a.netId, name = r.name, breedLabel = r.breedLabel, gender = r.gender, stage = r.stage,
        hunger = r.hunger, clean = r.clean, bond = r.bond, stats = r.stats, isVet = isVet, own = r.owner_cid == cid,
        ailments = treatInfo(src, a.species, r.ailments), downed = r.downed == true,
    }
    if isVet then
        out.ownerName = ownerName(r.owner_cid) or 'nicht anwesend'
        out.records = V.Records(a.species, a.id, 6)
        local practice = V.PracticeAt(src)
        out.atPractice = practice ~= nil
        out.canGeld = a.species == 'horse' and r.gender == 'stallion' and practice ~= nil
        local ownerSrc = V.SrcOf(r.owner_cid)
        if ownerSrc and ownerSrc ~= src and RM.ArePlayersNear(src, ownerSrc, 10.0) then out.ownerSrc = ownerSrc end
        out.canBill = out.ownerSrc ~= nil and V.Has(src, 'vet.bill', { job = C.Job })
        out.canBreed = a.species == 'horse' and r.gender == 'mare' and V.Has(src, 'vet.breed_certify', { job = C.Job })
    end
    if a.species == 'horse' and r.gender == 'mare' then out.pregnancy = V.PregnancyInfo(a.id) end
    V.Audit(src, 'examine', { species = a.species, id = a.id }, 0)
    return true, out
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Behandeln (am ausgegebenen Tier)
---------------------------------------------------------------------------
local function doTreat(src, a, ailment, ent)
    local t = L.Treatment(C.Treatments, a.species, ailment)
    if not t then return false, 'no_treatment' end
    local has = false
    for _, x in ipairs(a.rec.ailments or {}) do if x == ailment then has = true break end end
    if not has then return false, 'no_ailment' end
    if (tonumber(RM.Bridge.GetItemCount(src, t.item)) or 0) < 1 then return false, 'item_missing' end
    local okT, why = V.Timed(src, { seconds = t.seconds, label = ('%s: %s'):format(t.label, a.rec.name), anim = 'treat', ent = ent })
    if not okT then return false, why end
    if not RM.Bridge.RemoveItem(src, t.item, 1, nil, nil, 'vet_treat') then return false, 'item_missing' end
    local okR, rWhy = V.RemoveAilment(a, ailment, src)
    if not okR then
        RM.Bridge.AddItem(src, t.item, 1, nil, nil, 'vet_treat_refund')
        return false, rWhy
    end
    V.Record(a.species, a.id, 'treat', ('%s (%s)'):format(C.AilmentLabels[ailment] or ailment, V.ItemLabel(t.item)), src)
    V.Audit(src, 'treat', { species = a.species, id = a.id, ailment = ailment }, 0)
    local owner = V.SrcOf(a.rec.owner_cid)
    if owner and owner ~= src then RM.Notify(owner, ('%s wurde behandelt: %s.'):format(a.rec.name, C.AilmentLabels[ailment] or ailment), 'success') end
    return true
end

V.Callback('treat', function(src, netId, ailment)
    ailment = RM.V.Key(ailment, 24)
    local a = V.AnimalByNet(netId)
    if not a or not ailment then return false, 'no_animal' end
    local pc = RM.GetCoords(src)
    if not pc or #(GetEntityCoords(a.ent) - pc) > C.TreatRadius + 0.5 then return false, 'too_far' end
    local okCap, capWhy = V.Use(src, 'vet.treat', { job = C.Job, coords = pc })
    if not okCap then return false, capWhy or 'no_capability' end
    return RM.WithLock('vet:' .. a.species .. ':' .. a.id, function()
        local ok, why = doTreat(src, a, ailment, a.ent)
        if not ok then return false, why end
        local fresh = V.AnimalByNet(netId)
        return true, fresh and { ailments = treatInfo(src, fresh.species, fresh.rec.ailments) } or {}
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Stall-Patienten (eingestellte/verletzte Pferde am Stall der Praxis)
---------------------------------------------------------------------------
V.PracticeParts.patients = function(src, cid, practice)
    if not V.Has(src, 'vet.treat', { job = C.Job, coords = practice.coords }) then return nil end
    local out = {}
    local list = MySQL.query.await([[SELECT id FROM rm_horses WHERE stable = ? AND status IN ('stabled','injured') AND ailments <> '[]' ORDER BY id LIMIT 40]],
        { practice.stable }) or {}
    for _, r in ipairs(list) do
        local h = RM.SafeExport('rm_stables', 'GetHorse', nil, r.id)
        if h and not h.out and #h.ailments > 0 then
            out[#out + 1] = { id = h.id, name = h.name, breedLabel = h.breedLabel, status = h.status, ownerName = ownerName(h.owner_cid) or '-',
                ailments = treatInfo(src, 'horse', h.ailments) }
        end
    end
    return out
end

V.Callback('treatStabled', function(src, id, ailment)
    id = RM.V.Int(id, 1)
    ailment = RM.V.Key(ailment, 24)
    if not id or not ailment then return false, 'invalid_input' end
    local practice = V.PracticeAt(src)
    if not practice then return false, 'not_at_practice' end
    local okCap, capWhy = V.Use(src, 'vet.treat', { job = C.Job, coords = practice.coords })
    if not okCap then return false, capWhy or 'no_capability' end
    return RM.WithLock('vet:horse:' .. id, function()
        local a = V.AnimalById('horse', id)
        if not a or a.rec.out or a.rec.stable ~= practice.stable then return false, 'not_here' end
        local ok, why = doTreat(src, a, ailment, nil)
        if not ok then return false, why end
        return true, V.Practice(src, practice)
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Hengst legen (Praxis, Besitzer stimmt zu)
---------------------------------------------------------------------------
V.Callback('geld', function(src, netId)
    local a = V.AnimalByNet(netId)
    if not a or a.species ~= 'horse' then return false, 'no_animal' end
    local pc = RM.GetCoords(src)
    if not pc or #(GetEntityCoords(a.ent) - pc) > C.TreatRadius + 0.5 then return false, 'too_far' end
    if a.rec.gender ~= 'stallion' then return false, 'not_a_stallion' end
    local practice = V.PracticeAt(src)
    if not practice then return false, 'not_at_practice' end
    local okCap, capWhy = V.Use(src, 'vet.treat', { job = C.Job, coords = pc })
    if not okCap then return false, capWhy or 'no_capability' end
    local owner = V.SrcOf(a.rec.owner_cid)
    if not owner then return false, 'owner_offline' end
    if owner ~= src and not V.Ask(owner, 'Hengst legen', ('%s moechte %s zum Wallach machen. Das ist endgueltig.'):format(V.Name(src), a.rec.name), 'Einverstanden', 'Nein') then
        return false, 'declined'
    end
    local okT, why = V.Timed(src, { seconds = C.GeldSeconds, label = ('Hengst legen: %s'):format(a.rec.name), anim = 'treat', ent = a.ent })
    if not okT then return false, why end
    if not RM.SafeExport('rm_stables', 'GeldHorse', false, a.id) then return false, 'not_a_stallion' end
    V.Record('horse', a.id, 'gelding', 'Zum Wallach gemacht', src)
    V.Audit(src, 'geld', { horse = a.id, owner = a.rec.owner_cid }, 0)
    return true
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Rechnungen
---------------------------------------------------------------------------
local function payBill(src, id)
    local cid = V.Cid(src)
    return RM.WithLock('vet:bill:' .. id, function()
        local b = MySQL.single.await("SELECT * FROM rm_vet_bills WHERE id = ? AND cid = ? AND status = 'open'", { id, cid })
        if not b then return false, 'bill_not_found' end
        local amount = math.tointeger(b.amount) or 0
        local okPay, via = V.Pay(src, amount, ('Tierarztrechnung #%d'):format(id))
        if not okPay then return false, via or 'insufficient_funds' end
        local n = MySQL.update.await("UPDATE rm_vet_bills SET status = 'paid', paid_at = ? WHERE id = ? AND status = 'open'", { os.time(), id })
        if (n or 0) ~= 1 then
            V.Payout(cid, amount, 'Tierarztrechnung erstattet', via)
            return false, 'bill_not_found'
        end
        if not V.JobPut(amount, 'bill:' .. id) then RM.Log('ERROR', 'Tierarztrechnung %d: Praxis-Kasse nicht erreichbar.', id) end
        local vet = V.SrcOf(b.vet_cid)
        if vet then RM.Notify(vet, ('%s hat die Tierarztrechnung #%d bezahlt.'):format(V.Name(src), id), 'success') end
        V.Audit(src, 'bill_paid', { id = id, amount = amount }, 0)
        return true
    end)
end

V.Callback('bill', function(src, target, amount, reason)
    target = RM.V.ServerId(target)
    amount = RM.V.Int(amount, C.Bills.Min, C.Bills.Max)
    reason = RM.V.Text(reason, 160) or 'Tierarztliche Behandlung'
    if not target or not amount or target == src then return false, 'invalid_input' end
    if not RM.IsPlayerLoaded(target) or not RM.ArePlayersNear(src, target, 10.0) then return false, 'target_too_far' end
    local okCap, capWhy = V.Use(src, 'vet.bill', { job = C.Job, amount = amount })
    if not okCap then return false, capWhy or 'no_capability' end
    local tcid = V.Cid(target)
    local open = MySQL.scalar.await("SELECT COUNT(*) FROM rm_vet_bills WHERE cid = ? AND status = 'open'", { tcid }) or 0
    if open >= C.Bills.MaxOpenPerOwner then return false, 'too_many_open_bills' end
    local id = MySQL.insert.await('INSERT INTO rm_vet_bills (cid, name, amount, reason, vet_cid, vet_name, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { tcid, V.Name(target):sub(1, 64), amount, reason, V.Cid(src), V.Name(src):sub(1, 64), os.time() })
    if not id then return false, 'db_error' end
    V.Audit(src, 'bill_issue', { target = tcid, id = id, amount = amount }, 0)
    if V.Ask(target, 'Tierarztrechnung', ('%s stellt %s in Rechnung: %s.'):format(V.Name(src), V.Money(amount), reason), 'Bezahlen', 'Spaeter') then
        local okP, pWhy = payBill(target, id)
        if okP then return true, { id = id, paid = true } end
        RM.Notify(target, 'Bezahlung fehlgeschlagen - die Rechnung bleibt offen (zahlbar in jeder Tierarztpraxis).', 'warning')
        return true, { id = id, paid = false, why = pWhy }
    end
    RM.Notify(target, ('Offene Tierarztrechnung #%d ueber %s - zahlbar in jeder Tierarztpraxis.'):format(id, V.Money(amount)), 'info', 8000)
    return true, { id = id, paid = false }
end, { rate = 3, window = 10000 })

V.PracticeParts.bills = function(src, cid)
    return MySQL.query.await("SELECT id, amount, reason, vet_name, created_at FROM rm_vet_bills WHERE cid = ? AND status = 'open' ORDER BY id", { cid }) or {}
end

V.Callback('billPay', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local clinicId, clinic = V.ClinicAt(src)
    if not clinicId then return false, 'not_at_clinic' end
    local ok, why = payBill(src, id)
    if not ok then return false, why end
    return true, V.Practice(src, { kind = 'clinic', id = clinicId, coords = clinic.coords, city = clinic.city, stable = clinic.stable, label = clinic.label })
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- NPC-Tierarzt (nur ohne Tierarzt im Dienst)
---------------------------------------------------------------------------
local function npcCandidates(src, cid, clinic)
    local out = {}
    for _, h in ipairs(RM.SafeExport('rm_stables', 'GetHorsesOf', {}, cid) or {}) do
        if #h.ailments > 0 then
            local here = (not h.out and h.stable == clinic.stable)
            if h.out and h.netId then
                local ent = V.Entity(h.netId)
                here = ent ~= nil and #(GetEntityCoords(ent) - clinic.coords) <= C.NpcVet.NearRadius
            end
            out[#out + 1] = { species = 'horse', id = h.id, name = h.name, label = h.breedLabel, here = here, ailments = V.Labels(h.ailments),
                fee = L.NpcFee(C.NpcVet.FeePerAilment, h.ailments) }
        end
    end
    if RM.IsStarted('rm_companions') then
        for _, d in ipairs(RM.SafeExport('rm_companions', 'GetCompanionsOf', {}, cid) or {}) do
            if #(d.ailments or {}) > 0 then
                local here = not d.out
                if d.out and d.netId then
                    local ent = V.Entity(d.netId)
                    here = ent ~= nil and #(GetEntityCoords(ent) - clinic.coords) <= C.NpcVet.NearRadius
                end
                out[#out + 1] = { species = 'dog', id = d.id, name = d.name, label = d.breedLabel, here = here, ailments = V.Labels(d.ailments),
                    fee = L.NpcFee(C.NpcVet.FeePerAilment, d.ailments) }
            end
        end
    end
    return out
end

V.PracticeParts.npc = function(src, cid, practice)
    if practice.kind ~= 'clinic' or not C.NpcVet.Enabled then return nil end
    local vets = V.VetsOnDuty()
    return { available = not (C.NpcVet.OnlyWithoutVets and vets > 0), vets = vets, animals = npcCandidates(src, cid, practice) }
end

V.Callback('npcTreat', function(src, species, id)
    species = RM.V.Enum(species, { 'horse', 'dog' })
    id = RM.V.Int(id, 1)
    if not species or not id then return false, 'invalid_input' end
    local clinicId, clinic = V.ClinicAt(src)
    if not clinicId then return false, 'not_at_clinic' end
    if not C.NpcVet.Enabled then return false, 'not_available' end
    if C.NpcVet.OnlyWithoutVets and V.VetsOnDuty() > 0 then return false, 'vet_on_duty' end
    if not RM.Cooldown(src, 'vet_npc', 5000) then return false, 'rate_limited' end
    local cid = V.Cid(src)
    return RM.WithLock('vet:' .. species .. ':' .. id, function()
        local cand
        for _, x in ipairs(npcCandidates(src, cid, clinic)) do
            if x.species == species and x.id == id then cand = x break end
        end
        if not cand then return false, 'not_owner' end
        if not cand.here then return false, 'not_here' end
        local okPay, via = V.Pay(src, cand.fee, ('Tierarzt %s'):format(cand.name))
        if not okPay then return false, via or 'insufficient_funds' end
        local okT, why = V.Timed(src, { seconds = C.NpcVet.Seconds, label = ('Der Tierarzt versorgt %s'):format(cand.name), anim = 'wait' })
        if not okT then
            V.Payout(cid, cand.fee, 'Tierarzt erstattet', via)
            return false, why
        end
        local a = V.AnimalById(species, id)
        local healed = 0
        for _, ail in ipairs(a and a.rec.ailments or {}) do
            if V.RemoveAilment(a, ail, src) then healed = healed + 1 end
        end
        local fee = math.min(cand.fee, C.NpcVet.FeePerAilment * healed)
        if cand.fee - fee > 0 then V.Payout(cid, cand.fee - fee, 'Tierarzt teilweise erstattet', via) end
        V.Treasury(clinic.city, fee, 'npc_vet')
        V.Record(species, id, 'npc_treat', ('Praxis-Versorgung (%d Leiden)'):format(healed), nil)
        V.Audit(src, 'npc_treat', { species = species, id = id, healed = healed, fee = fee }, 0)
        return true, V.Practice(src, { kind = 'clinic', id = clinicId, coords = clinic.coords, city = clinic.city, stable = clinic.stable, label = clinic.label })
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Praxis-Uebersicht
---------------------------------------------------------------------------
function V.Practice(src, practice)
    local cid = V.Cid(src)
    local data = { practice = { kind = practice.kind, id = practice.id, label = practice.label }, cash = tonumber(RM.Bridge.GetMoney(src, 'cash')) or 0 }
    for name, fn in pairs(V.PracticeParts) do
        local ok, part = pcall(fn, src, cid, practice)
        if ok then data[name] = part else RM.Log('ERROR', 'rm_vet_breeding Praxis %s: %s', name, tostring(part)) end
    end
    return data
end

V.Callback('open', function(src)
    local clinicId, clinic = V.ClinicAt(src)
    if not clinicId then return false, 'not_at_clinic' end
    return true, V.Practice(src, { kind = 'clinic', id = clinicId, coords = clinic.coords, city = clinic.city, stable = clinic.stable, label = clinic.label })
end, { rate = 6, window = 10000 })
