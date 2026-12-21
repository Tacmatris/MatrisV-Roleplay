--[[
    rm_vet_breeding :: server/breeding.lua
    Deckakt mit Beurkundung (Deckschein), Traechtigkeit, Abfohlen mit Vererbung.

    Schutz:
      * Nur ein Tierarzt mit vet.breed_certify, in einer Praxis oder an einem Stall, mit beiden Tieren vor Ort (Server-Distanzen).
      * Kein Selbst-Beurkunden: Tierarzt darf weder Stute noch Hengst besitzen (gleiche cid oder gleiche Lizenz) -> self_approval.
      * Beide Besitzer stimmen zu; Stuten-Seite zahlt Deckgeld + Beurkundung zuerst; Hengst-Seite erhaelt erst nach dem Eintrag.
      * Voraussetzungen (Alter, Gesundheit, Abkuehlzeiten, keine Traechtigkeit) prueft der Server; Doppel-Deckung verhindert das Register.
      * Das Fohlen entsteht genau einmal: bedingtes UPDATE pregnant -> born; scheitert die Anlage, wird zurueckgesetzt.
]]

local V, C, L = Vet, Config, VetLogic
local B = C.Breeding
local notified = {}

function V.PregnancyInfo(damId)
    local r = MySQL.single.await("SELECT id, sire_id, due_at, created_at FROM rm_vet_breedings WHERE dam_id = ? AND status = 'pregnant' ORDER BY id DESC LIMIT 1", { damId })
    if not r then return nil end
    local sire = RM.SafeExport('rm_stables', 'GetHorse', nil, r.sire_id)
    return { id = L.Int(r.id), dueAt = L.Int(r.due_at), due = L.Int(r.due_at) <= os.time(), sireName = sire and sire.name or ('Nr. ' .. tostring(r.sire_id)) }
end

local function isPregnant(damId)
    return L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_vet_breedings WHERE dam_id = ? AND status = 'pregnant'", { damId })) > 0
end
local function lastFoaling(damId) return L.Int(MySQL.scalar.await("SELECT MAX(born_at) FROM rm_vet_breedings WHERE dam_id = ? AND status = 'born'", { damId })) end
local function lastCover(sireId) return L.Int(MySQL.scalar.await('SELECT MAX(created_at) FROM rm_vet_breedings WHERE sire_id = ?', { sireId })) end

exports('IsPregnant', function(horseId)
    horseId = math.tointeger(tonumber(horseId))
    if not V.Ready or not horseId then return false end
    return isPregnant(horseId)
end)

---------------------------------------------------------------------------
-- Hengste neben einer Stute
---------------------------------------------------------------------------
local function stallionsNear(mareEnt)
    local out = {}
    local mpos = GetEntityCoords(mareEnt)
    for _, ped in ipairs(GetAllPeds()) do
        if ped ~= mareEnt and Entity(ped).state.rm_horse and #(GetEntityCoords(ped) - mpos) <= B.PairRadius then
            local netId = NetworkGetNetworkIdFromEntity(ped)
            local h = RM.SafeExport('rm_stables', 'GetHorseByNet', nil, netId)
            if h and h.gender == 'stallion' then out[#out + 1] = { netId = netId, h = h } end
        end
    end
    return out
end

V.Callback('breedCandidates', function(src, mareNet)
    local practice = V.PracticeAt(src)
    if not practice then return false, 'not_at_practice' end
    if not V.Has(src, 'vet.breed_certify', { job = C.Job, coords = practice.coords }) then return false, 'no_capability' end
    local m = V.AnimalByNet(mareNet)
    if not m or m.species ~= 'horse' or m.rec.gender ~= 'mare' then return false, 'not_a_mare' end
    local pc = RM.GetCoords(src)
    if #(GetEntityCoords(m.ent) - pc) > C.TreatRadius + 0.5 then return false, 'too_far' end
    local out, now = {}, os.time()
    local preg = isPregnant(m.id)
    local lf = lastFoaling(m.id)
    for _, x in ipairs(stallionsNear(m.ent)) do
        local ok, why = L.CanBreed(B, m.rec, x.h, now, lf, lastCover(x.h.id), preg)
        out[#out + 1] = { netId = x.netId, id = x.h.id, name = x.h.name, breedLabel = x.h.breedLabel, stats = x.h.stats, ok = ok, why = why,
            sameOwner = x.h.owner_cid == m.rec.owner_cid }
    end
    return true, { mare = { netId = m.netId, id = m.id, name = m.rec.name, breedLabel = m.rec.breedLabel, stats = m.rec.stats },
        stallions = out, certifyFee = B.CertifyFee, maxStudFee = B.MaxStudFee }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Beurkundeter Deckakt
---------------------------------------------------------------------------
V.Callback('certify', function(src, mareNet, stallionNet, studFee)
    studFee = RM.V.Int(studFee, 0, B.MaxStudFee)
    if not studFee then return false, 'invalid_input' end
    local practice = V.PracticeAt(src)
    if not practice then return false, 'not_at_practice' end
    if not RM.Cooldown(src, 'vet_certify', 10000) then return false, 'rate_limited' end
    local m, s = V.AnimalByNet(mareNet), V.AnimalByNet(stallionNet)
    if not m or not s or m.species ~= 'horse' or s.species ~= 'horse' then return false, 'invalid_input' end
    local pc = RM.GetCoords(src)
    if #(GetEntityCoords(m.ent) - pc) > C.TreatRadius + 0.5 then return false, 'too_far' end
    if #(GetEntityCoords(s.ent) - GetEntityCoords(m.ent)) > B.PairRadius then return false, 'pair_too_far' end
    local mOwner, sOwner = m.rec.owner_cid, s.rec.owner_cid
    local mSrc, sSrc = V.SrcOf(mOwner), V.SrcOf(sOwner)
    if not mSrc or not sSrc then return false, 'owner_offline' end
    local vetCid = V.Cid(src)
    if L.SelfApproval(vetCid, V.License(src), mOwner, sOwner, V.License(mSrc), V.License(sSrc)) then
        V.Audit(src, 'breed_self_approval', { mare = m.id, stallion = s.id }, 2)
        return false, 'self_approval'
    end
    if mOwner == sOwner then studFee = 0 end
    local now = os.time()
    local okB, whyB = L.CanBreed(B, m.rec, s.rec, now, lastFoaling(m.id), lastCover(s.id), isPregnant(m.id))
    if not okB then return false, whyB end
    local okCap, capWhy = V.Use(src, 'vet.breed_certify', { job = C.Job, coords = practice.coords })
    if not okCap then return false, capWhy or 'no_capability' end
    local total = studFee + B.CertifyFee
    local textM = ('%s beurkundet den Deckakt von %s mit %s. Du zahlst %s (Deckgeld %s, Beurkundung %s).'):format(V.Name(src), m.rec.name, s.rec.name,
        V.Money(total), V.Money(studFee), V.Money(B.CertifyFee))
    if not V.Ask(mSrc, 'Deckakt', textM, 'Einverstanden', 'Ablehnen') then return false, 'declined' end
    if sOwner ~= mOwner then
        local tax = V.TaxOf(practice.city, B.TaxKind, studFee)
        local textS = ('Dein Hengst %s soll die Stute %s decken. Deckgeld %s, abzgl. Abgabe %s.'):format(s.rec.name, m.rec.name, V.Money(studFee), V.Money(tax))
        if not V.Ask(sSrc, 'Deckakt', textS, 'Einverstanden', 'Ablehnen') then return false, 'declined' end
    end
    return RM.WithLock('vet:horse:' .. m.id, function()
        return RM.WithLock('vet:horse:' .. s.id, function()
            if isPregnant(m.id) then return false, 'already_pregnant' end
            local okT, why = V.Timed(src, { seconds = 15, label = ('Deckakt: %s & %s'):format(m.rec.name, s.rec.name), anim = 'treat', ent = m.ent })
            if not okT then return false, why end
            local okPay, via = V.Pay(mSrc, total, ('Deckakt %s'):format(m.rec.name))
            if not okPay then return false, 'owner_insufficient_funds' end
            local id = MySQL.insert.await([[INSERT INTO rm_vet_breedings (dam_id, sire_id, dam_owner, sire_owner, vet_cid, vet_name, clinic, stud_fee, due_at, status, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'pregnant', ?)]], { m.id, s.id, mOwner, sOwner, vetCid, V.Name(src):sub(1, 64), practice.id, studFee,
                now + B.GestationHours * 3600, now })
            if not id then
                V.Payout(mOwner, total, 'Deckakt erstattet', via)
                return false, 'db_error'
            end
            if studFee > 0 then
                local tax = V.TaxOf(practice.city, B.TaxKind, studFee)
                if not V.Payout(sOwner, studFee - tax, ('Deckgeld %s'):format(s.rec.name)) then
                    V.Audit(sSrc, 'stud_payout_failed', { breeding = id, amount = studFee - tax }, 2)
                end
                V.BookTax(practice.city, B.TaxKind, tax, 'stud_fee')
            end
            if not V.JobPut(B.CertifyFee, 'certify:' .. id) then V.Treasury(practice.city, B.CertifyFee, 'certify') end
            local okDoc, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, mSrc, B.CertItem, {
                type = 'breeding_cert', holder_cid = mOwner, holder = V.Name(mSrc), issuer_cid = vetCid, issuer = V.Name(src), issuer_job = C.Job,
                data = { breeding = id, dam = m.rec.name, dam_id = m.id, sire = s.rec.name, sire_id = s.id, due = os.date('%d.%m.%Y %H:%M', now + B.GestationHours * 3600),
                    place = practice.label },
            }, {
                label = ('Deckschein: %s x %s'):format(m.rec.name, s.rec.name),
                description = ('Beurkundeter Deckakt Nr. %d: Stute %s (Nr. %d) mit Hengst %s (Nr. %d). Tierarzt: %s, %s.'):format(id, m.rec.name, m.id, s.rec.name, s.id,
                    V.Name(src), practice.label),
            })
            if okDoc then MySQL.update.await('UPDATE rm_vet_breedings SET cert_serial = ? WHERE id = ?', { serial, id }) end
            V.Record('horse', m.id, 'covered', ('Gedeckt von %s (Nr. %d), Deckakt Nr. %d'):format(s.rec.name, s.id, id), src)
            V.Record('horse', s.id, 'cover', ('Deckt %s (Nr. %d), Deckakt Nr. %d'):format(m.rec.name, m.id, id), src)
            V.Audit(src, 'breed_certify', { breeding = id, mare = m.id, stallion = s.id, stud = studFee }, 0)
            RM.Notify(mSrc, ('%s ist traechtig. Das Fohlen kommt in etwa %d Stunden - abzuholen in einer Tierarztpraxis.'):format(m.rec.name, B.GestationHours), 'success', 10000)
            return true, { id = id }
        end)
    end)
end, { rate = 2, window = 15000 })

---------------------------------------------------------------------------
-- Abfohlen (in einer Praxis; Fohlen steht danach im Stall der Praxis)
---------------------------------------------------------------------------
V.PracticeParts.pregnancies = function(src, cid)
    local mine = {}
    local ids = {}
    for _, h in ipairs(RM.SafeExport('rm_stables', 'GetHorsesOf', {}, cid) or {}) do
        if h.gender == 'mare' then ids[#ids + 1] = h.id mine[h.id] = h end
    end
    if #ids == 0 then return {} end
    local out = {}
    local rows = MySQL.query.await(("SELECT id, dam_id, sire_id, due_at FROM rm_vet_breedings WHERE status = 'pregnant' AND dam_id IN (%s) ORDER BY due_at")
        :format(table.concat(ids, ',')), {}) or {}
    for _, r in ipairs(rows) do
        local dam = mine[L.Int(r.dam_id)]
        out[#out + 1] = { id = L.Int(r.id), damName = dam and dam.name or '?', dueAt = L.Int(r.due_at), due = L.Int(r.due_at) <= os.time() }
    end
    return out
end

V.Callback('claimFoal', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local clinicId, clinic = V.ClinicAt(src)
    if not clinicId then return false, 'not_at_clinic' end
    local cid = V.Cid(src)
    return RM.WithLock('vet:breeding:' .. id, function()
        local r = MySQL.single.await("SELECT * FROM rm_vet_breedings WHERE id = ? AND status = 'pregnant'", { id })
        if not r then return false, 'already_claimed' end
        if L.Int(r.due_at) > os.time() then return false, 'not_due' end
        local dam = RM.SafeExport('rm_stables', 'GetHorse', nil, r.dam_id)
        if not dam or dam.owner_cid ~= cid then return false, 'not_owner' end
        local sire = RM.SafeExport('rm_stables', 'GetHorse', nil, r.sire_id) or dam
        local n = MySQL.update.await("UPDATE rm_vet_breedings SET status = 'born', born_at = ? WHERE id = ? AND status = 'pregnant'", { os.time(), id })
        if (n or 0) ~= 1 then return false, 'already_claimed' end
        local model = L.FoalModel(sire.model, dam.model, math.random)
        local info = RM.SafeExport('rm_stables', 'GetBreedInfo', nil, model) or {}
        local stats = L.Inherit(sire.stats, dam.stats, info.stats, math.random, B.Mutation, B.MaxAboveBase)
        local foalId, why = RM.SafeExport('rm_stables', 'CreateHorse', false, {
            owner_cid = cid, name = L.FoalName(dam.name), model = model, gender = L.FoalGender(math.random), stats = stats, birth_at = os.time(),
            stable = clinic.stable, origin = 'bred', sire_id = sire.id, dam_id = dam.id, generation = L.Generation(dam.generation, sire.generation),
        })
        if not foalId then
            MySQL.update.await("UPDATE rm_vet_breedings SET status = 'pregnant', born_at = 0 WHERE id = ? AND status = 'born'", { id })
            return false, why or 'create_failed'
        end
        MySQL.update.await('UPDATE rm_vet_breedings SET foal_id = ? WHERE id = ?', { foalId, id })
        RM.SafeExport('rm_stables', 'IssuePapers', nil, foalId, src, clinic.label)
        V.Record('horse', dam.id, 'foaling', ('Fohlen Nr. %d geboren'):format(foalId), nil)
        V.Record('horse', foalId, 'born', ('Mutter %s (Nr. %d), Vater %s (Nr. %d)'):format(dam.name, dam.id, sire.name, sire.id), nil)
        V.Audit(src, 'foal_born', { breeding = id, foal = foalId, dam = dam.id, sire = sire.id, stats = stats }, 0)
        notified[id] = nil
        RM.Notify(src, ('Ein Fohlen ist da! Es steht im Stall %s. Die Papiere liegen in deiner Tasche.'):format(clinic.label), 'success', 10000)
        return true, V.Practice(src, { kind = 'clinic', id = clinicId, coords = clinic.coords, city = clinic.city, stable = clinic.stable, label = clinic.label })
    end)
end, { rate = 3, window = 10000 })

-- Hinweis an Besitzer, sobald ein Fohlen abholbereit ist
V.On('tick', function(now)
    if not V.Due('foal_notify', 300, now) then return end
    for _, r in ipairs(MySQL.query.await("SELECT id, dam_id FROM rm_vet_breedings WHERE status = 'pregnant' AND due_at <= ? LIMIT 100", { now }) or {}) do
        local id = L.Int(r.id)
        if not notified[id] then
            local dam = RM.SafeExport('rm_stables', 'GetHorse', nil, r.dam_id)
            local s = dam and V.SrcOf(dam.owner_cid)
            if s then
                notified[id] = true
                RM.Notify(s, ('%s hat abgefohlt - hol das Fohlen in einer Tierarztpraxis ab.'):format(dam.name), 'info', 10000)
            end
        end
    end
end)
