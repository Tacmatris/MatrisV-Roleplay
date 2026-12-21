--[[
    rm_civil_licenses :: server/licenses.lua
    Scheine & Ausweise: Register, Pruefungen, Ausstellung (Meldeamt, Beamte, Sheriff), Verlaengerung, Ersatz,
    Kontrolle (Faelschung / fremder Inhaber / widerrufen / abgelaufen), Exports.

    Faelschungsschutz in drei Stufen:
      1. Siegel (HMAC der Bridge)  -> gefaelschte Metadaten fallen auf
      2. Inhaber (holder_cid)      -> geliehene Scheine gelten nicht
      3. Register (Seriennummer)   -> ersetzte, widerrufene oder eingezogene Scheine gelten nicht
]]

local V, C, L = Civil, Config, CivilLogic

V.LicCache = {}    -- [cid] = { [key] = row (nur aktive) }
V.Quiz = {}        -- [src] = { key, session, expires, desk }
local quizFail = {}   -- [cid|key] = gesperrt bis
local quizPass = {}   -- [cid|key] = gueltig bis
local docStatus = {}  -- [serial] = { status, t }

local function docType(key) return 'lic_' .. key end
V.LicenseDocType = docType

local function dateStr(ts) return os.date('%d.%m.%Y', ts) end

---------------------------------------------------------------------------
-- Register
---------------------------------------------------------------------------
local function loadLicenses(cid)
    local map = {}
    local rows = MySQL.query.await([[SELECT id, license, serial, status, issued_by, issuer_name, issuer_job, desk, valid_until, created_at
        FROM rm_civil_licenses WHERE cid = ? AND status = 'active' ORDER BY id]], { cid }) or {}
    for _, r in ipairs(rows) do
        if C.Licenses[r.license] then
            map[r.license] = { id = L.Int(r.id), license = r.license, serial = r.serial, status = r.status, issuedBy = r.issued_by,
                issuer = r.issuer_name, issuerJob = r.issuer_job, desk = r.desk, valid_until = L.Int(r.valid_until), created = L.Int(r.created_at) }
        end
    end
    V.LicCache[cid] = map
    return map
end

function V.GetLicense(cid, key)
    if type(cid) ~= 'string' then return nil end
    local map = V.LicCache[cid] or loadLicenses(cid)
    return map[key]
end

--- Status des Dokuments im Bridge-Register (Einzug durch rm_law widerruft die Seriennummer)
local function bridgeStatus(serial)
    if type(serial) ~= 'string' or serial == '' then return 'unknown' end
    local c = docStatus[serial]
    if c and os.time() - c.t < 60 then return c.status end
    local row = RM.SafeExport('rm_core_bridge', 'GetDocument', nil, serial)
    local st = type(row) == 'table' and row.status or 'unknown'
    docStatus[serial] = { status = st, t = os.time() }
    return st
end

--- 'valid' | 'expired' | 'revoked' | 'none'
function V.LicenseState(cid, key, now)
    local row = V.GetLicense(cid, key)
    if not row then return 'none', nil end
    local st = L.LicenseState(row, now or os.time())
    if st == 'valid' and bridgeStatus(row.serial) == 'revoked' then return 'revoked', row end
    return st, row
end

function V.HasValid(cid, key)
    return (V.LicenseState(cid, key)) == 'valid'
end

--- Traegt der Spieler einen echten, eigenen, gueltigen Schein bei sich? Rueckgabe: true | false, Grund
function V.HasLicenseItem(src, key)
    local cfg = C.Licenses[key]
    local cid = V.Cid(src)
    if not cfg or not cid then return false, 'unknown_license' end
    local state, row = V.LicenseState(cid, key)
    if state ~= 'valid' then return false, state == 'none' and 'no_license' or ('license_' .. state) end
    local list = RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, cfg.item, { type = docType(key), holder_cid = cid }) or {}
    local seen = false
    for _, d in ipairs(list) do
        seen = true
        if d.status == 'valid' and d.doc and d.doc.serial == row.serial then return true end
    end
    return false, seen and 'license_invalid' or 'license_not_carried'
end

---------------------------------------------------------------------------
-- Voraussetzungen (Vorschein, Spielzeit, Fuehrungszeugnis ueber rm_law)
---------------------------------------------------------------------------
function V.CheckEligibility(src, cid, key)
    local cfg = C.Licenses[key]
    local okReq, missing = L.RequirementsMet(cfg, function(k) return V.HasValid(cid, k) end)
    if not okReq then return false, 'missing_requirement', { license = missing, label = C.Licenses[missing] and C.Licenses[missing].label or missing } end
    if cfg.minPlaytime and V.Playtime(src) < cfg.minPlaytime then return false, 'playtime_required', { minutes = cfg.minPlaytime } end
    if cfg.noWarrant or cfg.noFines or cfg.cleanDays then
        -- Fail closed: Ist rm_law weg oder schlaegt ein Export fehl, wird nicht ausgestellt.
        if not RM.IsStarted('rm_law') then return false, 'records_unavailable' end
        local ERR = {}
        if cfg.noWarrant then
            local w = RM.SafeExport('rm_law', 'HasActiveWarrant', ERR, cid)
            if w == ERR then return false, 'records_unavailable' end
            if w then return false, 'active_warrant' end
        end
        if cfg.noFines then
            local f = tonumber(RM.SafeExport('rm_law', 'GetOpenFinesTotal', ERR, cid))
            if not f then return false, 'records_unavailable' end
            if f > 0 then return false, 'open_fines' end
        end
        if cfg.cleanDays then
            local n = tonumber(RM.SafeExport('rm_law', 'GetRecordCount', ERR, cid, C.DisqualifyingRecords, cfg.cleanDays))
            if not n then return false, 'records_unavailable' end
            if n > 0 then return false, 'criminal_record', { days = cfg.cleanDays } end
        end
    end
    return true
end

--- Was wuerde eine Ausstellung jetzt bedeuten? Rueckgabe: mode ('new'|'renew'), fee, validUntil | nil, Grund
local function terms(cid, key, now)
    local cfg = C.Licenses[key]
    local state, row = V.LicenseState(cid, key, now)
    if state == 'valid' then
        if not L.CanRenew(row.valid_until, now, C.LicenseRenewDays) then return nil, 'already_valid' end
        return 'renew', L.RenewFee(cfg.fee, C.LicenseRenewFactor), L.RenewedUntil(row.valid_until, now, cfg.validDays)
    end
    return 'new', cfg.fee, now + cfg.validDays * 86400
end

---------------------------------------------------------------------------
-- Ausstellung
-- issuer: { src, cid, name, job }  (NPC-Beamter: src = nil, cid = 'npc:<desk>')
---------------------------------------------------------------------------
function V.IssueLicense(targetSrc, key, issuer, deskId, fee, validUntil, note)
    local cid = V.Cid(targetSrc)
    local cfg = C.Licenses[key]
    if not cid or not cfg then return false, 'invalid_args' end
    return RM.WithLock('civil:lic:' .. cid .. ':' .. key, function()
        local holder = V.Name(targetSrc)
        local desk = deskId and C.Desks[deskId]
        local stamp = desk and desk.label or issuer.name
        local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, targetSrc, cfg.item, {
            type = docType(key), holder_cid = cid, holder = holder, issuer_cid = issuer.cid, issuer = issuer.name, issuer_job = issuer.job or '',
            valid_until = validUntil, data = { license = key, desk = deskId or '', stamp = stamp },
        }, {
            label = ('%s: %s'):format(cfg.label, holder),
            description = ('Inhaber: %s. Gueltig bis %s. Ausgestellt von %s (%s).'):format(holder, dateStr(validUntil), issuer.name, stamp),
        })
        if not ok then return false, serial or 'issue_failed' end
        local old = V.GetLicense(cid, key)
        MySQL.update.await("UPDATE rm_civil_licenses SET status = 'replaced', note = ? WHERE cid = ? AND license = ? AND status = 'active'",
            { ('ersetzt durch %s'):format(serial), cid, key })
        if old and old.serial ~= '' then
            RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, old.serial, 'Ersetzt durch ' .. serial, issuer.src)
            docStatus[old.serial] = nil
        end
        MySQL.insert.await([[INSERT INTO rm_civil_licenses (cid, holder, license, serial, status, issued_by, issuer_name, issuer_job, desk, fee_paid,
            valid_until, note, created_at) VALUES (?, ?, ?, ?, 'active', ?, ?, ?, ?, ?, ?, ?, ?)]],
            { cid, holder:sub(1, 64), key, serial, tostring(issuer.cid or ''):sub(1, 64), tostring(issuer.name or ''):sub(1, 64),
              tostring(issuer.job or ''):sub(1, 64), deskId or '', fee or 0, validUntil, tostring(note or ''):sub(1, 255), os.time() })
        V.LicCache[cid] = nil
        V.Audit(issuer.src or targetSrc, 'license_issued', { cid = cid, license = key, serial = serial, fee = fee, by = issuer.cid, replaced = old and old.serial }, 1)
        TriggerEvent('rm_civil_licenses:licenseIssued', cid, key, serial, validUntil)
        return true, serial
    end)
end

--- Zahlen -> ausstellen -> Gebuehr an die Kasse. Rueckgabe: true, serial | false, Grund
local function payAndIssue(payerSrc, targetSrc, key, issuer, deskId, fee, validUntil, city, note)
    local cfg = C.Licenses[key]
    local okPay, via = V.Pay(payerSrc, fee, ('Gebuehr %s'):format(cfg.label))
    if not okPay then return false, via or 'insufficient_funds' end
    local ok, serial = V.IssueLicense(targetSrc, key, issuer, deskId, fee, validUntil, note)
    if not ok then
        V.Refund(V.Cid(payerSrc), fee, ('Erstattung %s'):format(cfg.label), via)
        return false, serial
    end
    if not V.TreasuryPut(city or 'state', fee, 'license:' .. key, payerSrc) then
        RM.Log('WARN', 'Scheingebuehr %s konnte nicht gebucht werden (%s).', key, tostring(city))
    end
    return true, serial
end

local function npcIssuer(deskId)
    return { src = nil, cid = 'npc:' .. deskId, name = ('Beamter, %s'):format(C.Desks[deskId].label), job = 'meldeamt' }
end

---------------------------------------------------------------------------
-- Pruefungen
---------------------------------------------------------------------------
local function qk(cid, key) return cid .. '|' .. key end

V.Callback('quizStart', function(src, key)
    local deskId, _, why = V.RequireDesk(src)
    if not deskId then return false, why end
    local cfg = type(key) == 'string' and C.Licenses[key]
    if not cfg or not cfg.desk or not cfg.quiz or not C.Quizzes[cfg.quiz] then return false, 'no_quiz' end
    local cid = V.Cid(src)
    local now = os.time()
    if (quizFail[qk(cid, key)] or 0) > now then return false, 'quiz_cooldown', { seconds = quizFail[qk(cid, key)] - now } end
    if (quizPass[qk(cid, key)] or 0) > now then return false, 'quiz_already_passed' end
    local mode, err = terms(cid, key, now)
    if not mode then return false, err end
    local okE, whyE, extra = V.CheckEligibility(src, cid, key)
    if not okE then return false, whyE, extra end
    local quiz = C.Quizzes[cfg.quiz]
    local session, public = L.QuizBuild(quiz, math.random)
    V.Quiz[src] = { key = key, session = session, expires = now + C.Quiz.TimeLimitSeconds, desk = deskId }
    return true, { key = key, label = quiz.label, questions = public, pass = quiz.pass, seconds = C.Quiz.TimeLimitSeconds }
end, { rate = 3, window = 10000 })

V.Callback('quizSubmit', function(src, answers)
    local q = V.Quiz[src]
    V.Quiz[src] = nil
    if not q then return false, 'no_quiz' end
    local now = os.time()
    if now > q.expires then return false, 'quiz_timeout' end
    if type(answers) ~= 'table' or #answers > 20 then return false, 'invalid_input' end
    local cfg = C.Licenses[q.key]
    local quiz = C.Quizzes[cfg.quiz]
    local cid = V.Cid(src)
    local correct, total = L.QuizGrade(quiz, q.session, answers)
    local passed = correct >= quiz.pass
    V.Audit(src, 'quiz', { license = q.key, correct = correct, total = total, passed = passed })
    if not passed then
        quizFail[qk(cid, q.key)] = now + C.Quiz.FailCooldownMinutes * 60
        return true, { passed = false, correct = correct, total = total, cooldown = C.Quiz.FailCooldownMinutes }
    end
    quizPass[qk(cid, q.key)] = now + 900
    return true, { passed = true, correct = correct, total = total }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Meldeamt: beantragen / verlaengern / Ersatz
---------------------------------------------------------------------------
V.Callback('licenseBuy', function(src, key)
    local deskId, desk, why = V.RequireDesk(src)
    if not deskId then return false, why end
    local cfg = type(key) == 'string' and C.Licenses[key]
    if not cfg or not cfg.desk then return false, 'not_at_desk_license' end
    local cid = V.Cid(src)
    local now = os.time()
    local mode, fee, validUntil = terms(cid, key, now)
    if not mode then return false, fee end
    if mode == 'new' and cfg.quiz and (quizPass[qk(cid, key)] or 0) < now then return false, 'quiz_required' end
    local okE, whyE, extra = V.CheckEligibility(src, cid, key)
    if not okE then return false, whyE, extra end
    if not RM.Cooldown(src, 'civil_lic_buy', 3000) then return false, 'rate_limited' end
    local ok, serial = payAndIssue(src, src, key, npcIssuer(deskId), deskId, fee, validUntil, desk.city, mode)
    if not ok then return false, serial end
    quizPass[qk(cid, key)] = nil
    RM.Notify(src, ('%s %s (gueltig bis %s).'):format(cfg.label, mode == 'renew' and 'verlaengert' or 'ausgestellt', dateStr(validUntil)), 'success')
    return true, V.Overview(src, deskId)
end, { rate = 3, window = 10000 })

--- Ersatz fuer einen verlorenen Schein (Register gueltig, Item fehlt). Gleiche Gueltigkeit, alte Nummer wird gesperrt.
V.Callback('licenseReplace', function(src, key)
    local deskId, desk, why = V.RequireDesk(src)
    if not deskId then return false, why end
    local cfg = type(key) == 'string' and C.Licenses[key]
    if not cfg then return false, 'invalid_input' end
    local cid = V.Cid(src)
    local state, row = V.LicenseState(cid, key)
    if state ~= 'valid' then return false, 'no_license' end
    local has, reason = V.HasLicenseItem(src, key)
    if has then return false, 'license_present' end
    if reason ~= 'license_not_carried' and reason ~= 'license_invalid' then return false, reason end
    if not RM.Cooldown(src, 'civil_lic_buy', 3000) then return false, 'rate_limited' end
    local fee = math.max(100, math.floor(cfg.fee * 0.25 + 0.5))
    local ok, serial = payAndIssue(src, src, key, npcIssuer(deskId), deskId, fee, row.valid_until, desk.city, 'ersatz')
    if not ok then return false, serial end
    RM.Notify(src, ('Ersatz fuer %s ausgestellt. Die alte Nummer ist gesperrt.'):format(cfg.label), 'success')
    return true, V.Overview(src, deskId)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Ausstellung durch Spieler (Meldebeamter: civil.issue_id am Meldeamt | Sheriff: issuerCap, z. B. Waffenschein)
---------------------------------------------------------------------------
V.Callback('issueTo', function(src, targetArg, key)
    local cfg = type(key) == 'string' and C.Licenses[key]
    if not cfg then return false, 'invalid_input' end
    local target, why = V.Target(src, targetArg, 3.0)
    if not target then return false, why end
    local cap = cfg.issuerCap or 'civil.issue_id'
    local deskId, desk = V.DeskAt(src)
    if not cfg.issuerCap and not deskId then return false, 'not_at_desk' end
    local okHas, reason = V.Has(src, cap, { target = target })
    if okHas ~= true then return false, reason or 'no_capability' end
    local tcid = V.Cid(target)
    if tcid == V.Cid(src) then return false, 'self' end
    local now = os.time()
    local mode, fee, validUntil = terms(tcid, key, now)
    if not mode then return false, fee end
    local okE, whyE, extra = V.CheckEligibility(target, tcid, key)
    if not okE then return false, whyE, extra end
    if not RM.Cooldown(src, 'civil_issue_to', 5000) then return false, 'rate_limited' end
    if not V.Ask(target, cfg.label, ('%s stellt dir einen %s aus (%s). Gebuehr %s.'):format(V.Name(src), cfg.label,
        mode == 'renew' and 'Verlaengerung' or 'neu', V.Money(fee)), 'Bezahlen', 'Ablehnen') then
        return false, 'declined'
    end
    if not V.Target(src, target, 4.0) then return false, 'too_far' end
    local okUse, r, sum = V.Use(src, cap, { target = target })
    if not okUse then return false, r end
    local city = desk and desk.city or (RM.SafeExport('rm_core_bridge', 'GetPlayerCity', 'state', src) or 'state')
    local issuer = { src = src, cid = V.Cid(src), name = V.Name(src), job = (type(sum) == 'table' and sum.job) or '' }
    local ok, serial = payAndIssue(target, target, key, issuer, deskId, fee, validUntil, city, mode .. ':player')
    if not ok then return false, serial end
    RM.Notify(target, ('%s erhalten (gueltig bis %s).'):format(cfg.label, dateStr(validUntil)), 'success')
    return true, { serial = serial, name = V.Name(target), label = cfg.label }
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Kontrolle (Meldeamt, Sheriff/Marshal, Zoll). Einziehen erfolgt ueber rm_law (law.confiscate_license).
---------------------------------------------------------------------------
local REG_LABEL = { active = 'im Register', replaced = 'ersetzt (alte Nummer)', revoked = 'widerrufen', unknown = 'nicht im Register' }

local function registryOf(serial)
    if type(serial) ~= 'string' or serial == '' then return 'unknown' end
    local st = MySQL.scalar.await('SELECT status FROM rm_civil_licenses WHERE serial = ? LIMIT 1', { serial })
    return st or 'unknown'
end

function V.CollectLicenses(inv, holderCid)
    local out = {}
    for key, cfg in pairs(C.Licenses) do
        local list = RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, inv, cfg.item, nil) or {}
        for _, d in ipairs(list) do
            local doc = d.doc or {}
            local lic = type(doc.data) == 'table' and doc.data.license or nil
            if doc.type == docType(key) or lic == key then
                local reg = registryOf(doc.serial)
                local status = d.status
                if status == 'valid' and reg ~= 'active' then status = reg == 'replaced' and 'replaced' or 'unregistered' end
                out[#out + 1] = {
                    slot = d.slot, item = cfg.item, key = key, label = cfg.label, status = status,
                    statusLabel = status == 'replaced' and 'Ersetzt' or status == 'unregistered' and 'Nicht im Register'
                        or RM.SafeExport('rm_core_bridge', 'GetDocumentStatusLabel', status, status),
                    serial = doc.serial, holder = doc.holder, holderMatches = doc.holder_cid ~= nil and doc.holder_cid ~= '' and doc.holder_cid == holderCid,
                    issuer = doc.issuer, issuedAt = doc.issued_at, validUntil = doc.valid_until, stamp = type(doc.data) == 'table' and doc.data.stamp or nil,
                    registry = REG_LABEL[reg] or reg,
                }
            end
        end
    end
    table.sort(out, function(a, b) return (C.Licenses[a.key].order or 99) < (C.Licenses[b.key].order or 99) end)
    return out
end

V.Callback('inspect', function(src, targetArg)
    local target, why = V.Target(src, targetArg, 3.0)
    if not target then return false, why end
    local cap = V.HasAny(src, C.InspectCaps, { target = target })
    if not cap then return false, 'no_capability' end
    if not RM.Cooldown(src, 'civil_inspect', 4000) then return false, 'rate_limited' end
    if not V.Ask(target, 'Kontrolle', ('%s moechte deine Scheine pruefen.'):format(V.Name(src)), 'Vorzeigen', 'Verweigern') then
        return false, 'declined'
    end
    if not V.Target(src, target, 4.0) then return false, 'too_far' end
    local okUse, r, sum = V.Use(src, cap, { target = target })
    if not okUse then return false, r end
    local tcid = V.Cid(target)
    local docs = V.CollectLicenses(target, tcid)
    local forged, foreign = 0, 0
    for _, d in ipairs(docs) do
        if d.status == 'forged' then forged = forged + 1 end
        if not d.holderMatches then foreign = foreign + 1 end
    end
    if forged > 0 or foreign > 0 then
        V.Audit(src, 'inspect_findings', { target = target, forged = forged, foreign = foreign }, 2)
        if RM.IsStarted('rm_law') then
            RM.SafeExport('rm_law', 'AddRecord', false, tcid, 'forgery',
                ('Kontrolle: %d gefaelschte(r), %d fremde(r) Schein(e)'):format(forged, foreign), { forged = forged, foreign = foreign },
                type(sum) == 'table' and sum.job or 'civil')
        end
    end
    RM.Notify(target, ('%s hat deine Scheine geprueft.'):format(V.Name(src)), 'info')
    return true, { name = V.Name(target), docs = docs }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Eigene Papiere (ueberall, z. B. /scheine)
---------------------------------------------------------------------------
local function licenseList(src, cid)
    local now = os.time()
    local list = {}
    for key, cfg in pairs(C.Licenses) do
        local state, row = V.LicenseState(cid, key, now)
        local entry = {
            key = key, label = cfg.label, fee = cfg.fee, renewFee = L.RenewFee(cfg.fee, C.LicenseRenewFactor), validDays = cfg.validDays,
            state = state, validUntil = row and row.valid_until or nil, issuer = row and row.issuer or nil, order = cfg.order or 99,
            renewable = state == 'valid' and L.CanRenew(row.valid_until, now, C.LicenseRenewDays) or false,
            desk = cfg.desk == true, issuerOnly = cfg.issuerCap ~= nil, quiz = cfg.quiz and C.Quizzes[cfg.quiz] and C.Quizzes[cfg.quiz].label or nil,
            quizPassed = (quizPass[qk(cid, key)] or 0) > now, quizCooldown = math.max(0, (quizFail[qk(cid, key)] or 0) - now),
            requires = {}, minPlaytime = cfg.minPlaytime, record = cfg.noWarrant or cfg.noFines or cfg.cleanDays ~= nil,
        }
        for _, req in ipairs(cfg.requires or {}) do
            entry.requires[#entry.requires + 1] = { key = req, label = C.Licenses[req] and C.Licenses[req].label or req, ok = V.HasValid(cid, req) }
        end
        if state == 'valid' then
            local has = V.HasLicenseItem(src, key)
            entry.carried = has == true
        end
        list[#list + 1] = entry
    end
    table.sort(list, function(a, b) return a.order < b.order end)
    return list
end

V.OverviewParts.licenses = function(src, cid)
    return licenseList(src, cid)
end

V.OverviewParts.office = function(src)
    return {
        clerk = V.Has(src, 'civil.issue_id', {}) == true,
        weapon = V.Has(src, 'civil.issue_weapon_license', {}) == true,
        inspect = V.HasAny(src, C.InspectCaps, {}) ~= nil,
    }
end

V.Callback('myPapers', function(src)
    return true, { licenses = licenseList(src, V.Cid(src)), name = V.Name(src) }
end, { rate = 3, window = 10000 })

--- Fuer Sheriffs ausserhalb des Meldeamts (Waffen-Trageschein): kleine Uebersicht
V.Callback('officeTools', function(src)
    local office = V.OverviewParts.office(src)
    if not office.clerk and not office.weapon and not office.inspect then return false, 'no_capability' end
    local issuable = {}
    local atDesk = V.DeskAt(src) ~= nil
    for key, cfg in pairs(C.Licenses) do
        if (cfg.issuerCap and V.Has(src, cfg.issuerCap, {}) == true) or (not cfg.issuerCap and office.clerk and atDesk) then
            issuable[#issuable + 1] = { key = key, label = cfg.label, fee = cfg.fee, order = cfg.order or 99 }
        end
    end
    table.sort(issuable, function(a, b) return a.order < b.order end)
    return true, { office = office, issuable = issuable, name = V.Name(src) }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
V.On('dropped', function(src)
    V.Quiz[src] = nil
    local cid = V.Cid(src)
    if cid then V.LicCache[cid] = nil end
end)

V.On('tick', function(now)
    if not V.Due('lic_gc', 600, now) then return end
    for k, t in pairs(quizFail) do if t < now then quizFail[k] = nil end end
    for k, t in pairs(quizPass) do if t < now then quizPass[k] = nil end end
    for s, c in pairs(docStatus) do if now - c.t > 300 then docStatus[s] = nil end end
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- Registerpruefung (z. B. Karrierestufen im Job-Creator). Der Schein muss nicht mitgefuehrt werden.
exports('HasValidLicense', function(cid, key)
    if not V.Ready or not V.ValidCid(cid) or not C.Licenses[key] then return false end
    return V.HasValid(cid, key)
end)

--- Mitgefuehrter echter, eigener Schein (z. B. Jagd, Angeln, Markt). Rueckgabe: true | false, Grund
exports('HasLicenseItem', function(src, key)
    src = tonumber(src)
    if not V.Ready or not src or not C.Licenses[key] then return false, 'not_ready' end
    return V.HasLicenseItem(src, key)
end)

exports('GetLicenses', function(cid)
    if not V.Ready or not V.ValidCid(cid) then return {} end
    local out = {}
    for key in pairs(C.Licenses) do
        local state, row = V.LicenseState(cid, key)
        if row then out[key] = { state = state, validUntil = row.valid_until, serial = row.serial, issuer = row.issuer } end
    end
    return out
end)

--- Widerruf (z. B. Gericht, rm_justice_crime). Rueckgabe: true | false, Grund
exports('RevokeLicense', function(cid, key, reason)
    if not V.Ready or not V.ValidCid(cid) or not C.Licenses[key] then return false, 'invalid_args' end
    local row = V.GetLicense(cid, key)
    if not row then return false, 'no_license' end
    local affected = MySQL.update.await("UPDATE rm_civil_licenses SET status = 'revoked', note = ? WHERE id = ? AND status = 'active'",
        { tostring(reason or 'widerrufen'):sub(1, 255), row.id })
    if (affected or 0) ~= 1 then return false, 'no_license' end
    if row.serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, row.serial, tostring(reason or 'Widerruf'), nil) end
    docStatus[row.serial] = nil
    V.LicCache[cid] = nil
    V.Audit(nil, 'license_revoked', { cid = cid, license = key, reason = reason, by = GetInvokingResource() }, 2)
    local src = V.SrcOf(cid)
    if src then RM.Notify(src, ('Dein %s wurde widerrufen: %s'):format(C.Licenses[key].label, tostring(reason or '')), 'warning') end
    return true
end)
