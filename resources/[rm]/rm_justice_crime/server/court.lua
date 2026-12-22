--[[
    rm_justice_crime :: server/court.lua
    Verfahren: Anklage (justice.prosecute) -> Termin (justice.clerk/judge) -> Verteidigung (justice.defend, Zustimmung) ->
    Verhandlung & Urteil (justice.judge, Richtertisch, Grenzen aus dem Job-Creator) -> Vollzug ueber rm_law.
    Kaution (justice.bail): Treuhand, Entlassung aus der Haft, Rueckzahlung bei Erscheinen, Verfall bei Abwesenheit.
    Begnadigung (justice.pardon, Gegenzeichnung): Entlassung, Fahndungen aufgehoben.
]]

local J = Justice
local C = Config
local JL = JusticeLogic

local function now() return os.time() end
local STATUS = { filed = 'Anklage erhoben', scheduled = 'Termin angesetzt', closed = 'Urteil gesprochen', dismissed = 'Eingestellt' }
local BAIL = { none = 'keine', set = 'festgesetzt', held = 'hinterlegt', returned = 'zurueckgezahlt', forfeited = 'verfallen' }

local function caseRow(id)
    local r = MySQL.single.await('SELECT * FROM rm_court_cases WHERE id = ?', { id })
    if not r then return nil end
    r.id = JL.Int(r.id)
    r.charges = RM.JsonDecode(r.charges, {})
    r.verdict = r.verdict and RM.JsonDecode(r.verdict, nil) or nil
    r.hearing_at = JL.Int(r.hearing_at)
    r.bail_amount = JL.Int(r.bail_amount)
    r.created_at = JL.Int(r.created_at)
    return r
end

local function ref(r) return JL.CaseRef(r.id, tonumber(os.date('%Y', r.created_at)) or 1899) end

local function view(r)
    local t = now()
    local charges = {}
    for _, code in ipairs(type(r.charges) == 'table' and r.charges or {}) do
        local p = C.Penal[code]
        if p then charges[#charges + 1] = { code = code, label = p.label, fine = p.fine, jail = p.jail } end
    end
    return {
        id = r.id, ref = ref(r), court = r.court, courtLabel = (C.Courts[r.court] or {}).label or r.court,
        defendant = r.defendant_name, prosecutor = r.prosecutor_name, defender = r.defender_name ~= '' and r.defender_name or nil,
        judge = r.judge_name ~= '' and r.judge_name or nil, charges = charges, summary = r.summary, status = r.status, statusLabel = STATUS[r.status],
        hearingAt = r.hearing_at, hearingIn = r.hearing_at > 0 and (r.hearing_at - t) or nil,
        bail = { amount = r.bail_amount, status = r.bail_status, label = BAIL[r.bail_status] },
        verdict = type(r.verdict) == 'table' and r.verdict or nil, fine = JL.Int(r.fine_total), jail = JL.Int(r.jail_total), absentia = tonumber(r.absentia) == 1,
        mine = nil,
    }
end

local function penalList()
    local out = {}
    for _, code in ipairs(C.PenalOrder) do
        local p = C.Penal[code]
        if p then out[#out + 1] = { code = code, label = p.label, fine = p.fine, jail = p.jail } end
    end
    return out
end

local function roles(src)
    return {
        prosecute = J.Has(src, 'justice.prosecute'), defend = J.Has(src, 'justice.defend'), clerk = J.Has(src, 'justice.clerk'),
        judge = J.Has(src, 'justice.judge'), bail = J.Has(src, 'justice.bail'), pardon = (J.Can(src, 'justice.pardon')),
    }
end
local function anyRole(r) return r.prosecute or r.defend or r.clerk or r.judge or r.bail or r.pardon end

local function openData(src)
    local cid = J.Cid(src)
    local courtId, court = J.CourtAt(src)
    local r = roles(src)
    local mine = {}
    for _, row in ipairs(MySQL.query.await('SELECT id FROM rm_court_cases WHERE defendant_cid = ? ORDER BY id DESC LIMIT 15', { cid }) or {}) do
        local c = caseRow(JL.Int(row.id))
        if c then mine[#mine + 1] = view(c) end
    end
    local cases = {}
    if courtId and anyRole(r) then
        for _, row in ipairs(MySQL.query.await([[SELECT id FROM rm_court_cases WHERE status IN ('filed','scheduled')
            OR (closed_at > ?) ORDER BY FIELD(status,'scheduled','filed','closed','dismissed'), hearing_at, id DESC LIMIT ?]],
            { now() - 7 * 86400, C.Case.ListLimit }) or {}) do
            local c = caseRow(JL.Int(row.id))
            if c then
                local v = view(c)
                v.isProsecutor = c.prosecutor_cid == cid
                v.isDefender = c.defender_cid == cid
                v.isDefendant = c.defendant_cid == cid
                v.present = c.defendant_cid and J.InCourtroom(J.SrcOf(c.defendant_cid), c.court) or false
                cases[#cases + 1] = v
            end
        end
    end
    local pardons = {}
    if courtId and r.pardon then
        pardons = MySQL.query.await("SELECT id, name, case_id, reason, created_at FROM rm_court_pardons WHERE status = 'requested' ORDER BY id LIMIT 30") or {}
    end
    local myPardon = MySQL.single.await('SELECT id, status, created_at FROM rm_court_pardons WHERE cid = ? ORDER BY id DESC LIMIT 1', { cid })
    return {
        court = courtId and { id = courtId, label = court.label } or nil, roles = r, mine = mine, cases = cases, pardons = pardons,
        myPardon = myPardon, penal = penalList(), cfg = { minHearing = C.Case.MinHearingMinutes, maxHearingDays = C.Case.MaxHearingDays,
            maxCharges = C.Case.MaxCharges, bailMin = C.Bail.Min, bailMax = C.Bail.Max }, now = now(),
    }
end

J.Callback('open', function(src) return true, openData(src) end, { rate = 4, window = 10000 })

local function needCourt(src)
    local id, c = J.CourtAt(src)
    if not id then return nil, nil, 'not_at_court' end
    return id, c
end

local function conflict(src, c, role)
    local a = J.Actor(src)
    return JL.RoleConflict(a, c, role)
end

---------------------------------------------------------------------------
-- Personen suchen (Akte von rm_law)
---------------------------------------------------------------------------
J.Callback('search', function(src, q)
    local r = roles(src)
    if not (r.prosecute or r.clerk or r.judge or r.defend) then return false, 'no_capability' end
    q = RM.V.Text(q, 40)
    if not q or utf8.len(q) < 3 then return false, 'invalid_input' end
    local like = '%' .. q:gsub('[%%_\\]', '\\%0') .. '%'
    local rows = MySQL.query.await('SELECT cid, name FROM rm_law_people WHERE name LIKE ? ORDER BY last_seen DESC LIMIT 15', { like }) or {}
    return true, rows
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Anklage
---------------------------------------------------------------------------
J.Callback('file', function(src, args)
    args = type(args) == 'table' and args or {}
    local courtId, _, why = needCourt(src)
    if not courtId then return false, why end
    local cid = RM.V.Str(args.cid, 64, '^[%w_%-:%.]+$')
    local charges, whyC = JL.CleanCharges(args.charges, C.Penal, C.Case.MaxCharges)
    local summary = RM.V.Text(args.summary, 500) or ''
    if not cid then return false, 'invalid_input' end
    if not charges then return false, whyC end
    if #summary < 10 then return false, 'summary_short' end
    local name = J.PersonName(cid)
    if not name then return false, 'unknown_person' end
    local dsrc = J.SrcOf(cid)
    local probe = { defendant_cid = cid, defendant_license = dsrc and J.License(dsrc) or '', prosecutor_cid = '', defender_cid = '', judge_cid = '' }
    local c = conflict(src, probe, 'prosecutor')
    if c then return false, c end
    if not J.Has(src, 'justice.prosecute') then return false, 'no_capability' end
    return RM.WithLock('court:def:' .. cid, function()
        local open = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM rm_court_cases WHERE defendant_cid = ? AND status IN ('filed','scheduled')", { cid })) or 0
        if open >= C.Case.MaxOpenPerDefendant then return false, 'too_many_cases' end
        local okU, whyU = J.Use(src, 'justice.prosecute', {})
        if not okU then return false, whyU end
        local id = MySQL.insert.await([[INSERT INTO rm_court_cases (court, defendant_cid, defendant_name, defendant_license, prosecutor_cid, prosecutor_name,
            charges, summary, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'filed', ?)]],
            { courtId, cid, name:sub(1, 64), probe.defendant_license, J.Cid(src), J.Name(src):sub(1, 64), RM.JsonEncode(charges), summary, now() })
        if not id then return false, 'db_error' end
        RM.SafeExport('rm_law', 'AddRecord', false, cid, 'charge', ('Anklage %s: %d Punkt(e)'):format(JL.CaseRef(id, tonumber(os.date('%Y')) or 1899), #charges),
            { case = id, charges = charges }, 'court')
        if dsrc then RM.Notify(dsrc, 'Gegen dich wurde Anklage erhoben. Einzelheiten mit /' .. C.Commands.Court .. '.', 'warning', 10000) end
        J.Audit(src, 'case_file', { case = id, defendant = cid, charges = charges }, 1)
        return true, openData(src)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Termin
---------------------------------------------------------------------------
J.Callback('schedule', function(src, idArg, minutesArg)
    local id = RM.V.Int(idArg, 1)
    local minutes = RM.V.Int(minutesArg, 1, 100000)
    if not id or not minutes or not JL.HearingOk(minutes, C.Case) then return false, 'invalid_hearing' end
    local courtId, _, why = needCourt(src)
    if not courtId then return false, why end
    if not J.Has(src, 'justice.clerk') and not J.Has(src, 'justice.judge') then return false, 'no_capability' end
    return RM.WithLock('court:case:' .. id, function()
        local c = caseRow(id)
        if not c then return false, 'not_found' end
        if c.status ~= 'filed' and c.status ~= 'scheduled' then return false, 'case_closed' end
        local cf = conflict(src, c, 'judge')
        if cf then return false, cf end
        local at = now() + minutes * 60
        local aff = MySQL.update.await("UPDATE rm_court_cases SET status = 'scheduled', hearing_at = ?, court = ? WHERE id = ? AND status IN ('filed','scheduled')",
            { at, courtId, id })
        if (aff or 0) ~= 1 then return false, 'case_closed' end
        local dsrc = J.SrcOf(c.defendant_cid)
        if dsrc then
            RM.SafeExport('rm_core_bridge', 'IssueDocument', false, dsrc, C.Case.SummonsItem, {
                type = 'court_summons', holder_cid = c.defendant_cid, holder = c.defendant_name, issuer = J.Name(src), issuer_job = 'court',
                data = { case = id, ref = ref(c), court = courtId, at = at },
            }, { label = 'Gerichtliche Vorladung', description = ('%s: Hauptverhandlung am %s im %s.'):format(ref(c), os.date('%d.%m. %H:%M', at),
                C.Courts[courtId].label) })
            RM.Notify(dsrc, ('Vorladung: %s, %s.'):format(ref(c), os.date('%d.%m. %H:%M', at)), 'warning', 10000)
        end
        J.Audit(src, 'case_schedule', { case = id, at = at }, 0)
        return true, openData(src)
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Verteidigung (Angeklagter stimmt zu)
---------------------------------------------------------------------------
J.Callback('defend', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_input' end
    local courtId, _, why = needCourt(src)
    if not courtId then return false, why end
    if not J.Has(src, 'justice.defend') then return false, 'no_capability' end
    local c = caseRow(id)
    if not c then return false, 'not_found' end
    if c.status ~= 'filed' and c.status ~= 'scheduled' then return false, 'case_closed' end
    local cf = conflict(src, c, 'defender')
    if cf then return false, cf end
    local dsrc = J.SrcOf(c.defendant_cid)
    if not dsrc or not RM.ArePlayersNear(src, dsrc, 6.0) then return false, 'defendant_absent' end
    if not J.Ask(dsrc, 'Verteidigung', ('%s moechte dich im Verfahren %s verteidigen.'):format(J.Name(src), ref(c)), 'Annehmen', 'Ablehnen') then
        return false, 'declined'
    end
    local okU, whyU = J.Use(src, 'justice.defend', {})
    if not okU then return false, whyU end
    local aff = MySQL.update.await("UPDATE rm_court_cases SET defender_cid = ?, defender_name = ? WHERE id = ? AND status IN ('filed','scheduled')",
        { J.Cid(src), J.Name(src):sub(1, 64), id })
    if (aff or 0) ~= 1 then return false, 'case_closed' end
    J.Audit(src, 'case_defend', { case = id }, 0)
    return true, openData(src)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Kaution
---------------------------------------------------------------------------
local function settleBail(c, outcome)
    if c.bail_status == 'set' then
        MySQL.update.await("UPDATE rm_court_cases SET bail_status = 'none' WHERE id = ? AND bail_status = 'set'", { c.id })
        return
    end
    if c.bail_status ~= 'held' or c.bail_amount <= 0 then return end
    local to = outcome == 'forfeit' and 'forfeited' or 'returned'
    local aff = MySQL.update.await("UPDATE rm_court_cases SET bail_status = ? WHERE id = ? AND bail_status = 'held'", { to, c.id })
    if (aff or 0) ~= 1 then return end
    if to == 'forfeited' then
        J.Treasury(C.Bail.City, c.bail_amount, 'bail_forfeit:' .. c.id)
    elseif not J.Payout(c.bail_payer_cid, c.bail_amount, 'bail_return:' .. c.id) then
        J.Treasury(C.Bail.City, c.bail_amount, 'bail_unreturnable:' .. c.id)
        J.Audit(nil, 'bail_return_failed', { case = c.id, payer = c.bail_payer_cid }, 2)
    end
end

J.Callback('setBail', function(src, idArg, amountArg)
    local id = RM.V.Int(idArg, 1)
    local amount = RM.V.Int(amountArg, C.Bail.Min, C.Bail.Max)
    if not id or not amount then return false, 'invalid_amount' end
    local courtId, _, why = needCourt(src)
    if not courtId then return false, why end
    if not J.Has(src, 'justice.bail', { amount = amount }) then return false, 'no_capability' end
    return RM.WithLock('court:case:' .. id, function()
        local c = caseRow(id)
        if not c then return false, 'not_found' end
        if c.status ~= 'filed' and c.status ~= 'scheduled' then return false, 'case_closed' end
        if c.bail_status ~= 'none' and c.bail_status ~= 'set' then return false, 'bail_locked' end
        local cf = conflict(src, c, 'judge')
        if cf then return false, cf end
        local okU, whyU = J.Use(src, 'justice.bail', { amount = amount })
        if not okU then return false, whyU end
        local aff = MySQL.update.await("UPDATE rm_court_cases SET bail_amount = ?, bail_status = 'set' WHERE id = ? AND bail_status IN ('none','set')", { amount, id })
        if (aff or 0) ~= 1 then return false, 'bail_locked' end
        local dsrc = J.SrcOf(c.defendant_cid)
        if dsrc then RM.Notify(dsrc, ('Kaution fuer %s: %s (zahlbar in der Gerichtskanzlei).'):format(ref(c), J.Money(amount)), 'info', 10000) end
        J.Audit(src, 'bail_set', { case = id, amount = amount }, 1)
        return true, openData(src)
    end)
end, { rate = 4, window = 10000 })

J.Callback('payBail', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_input' end
    local courtId, _, why = needCourt(src)
    if not courtId then return false, why end
    return RM.WithLock('court:case:' .. id, function()
        local c = caseRow(id)
        if not c then return false, 'not_found' end
        if c.bail_status ~= 'set' or c.bail_amount <= 0 then return false, 'no_bail' end
        if c.status ~= 'filed' and c.status ~= 'scheduled' then return false, 'case_closed' end
        local okP, via = J.Pay(src, c.bail_amount, 'bail:' .. id)
        if not okP then return false, via or 'insufficient_funds' end
        local aff = MySQL.update.await("UPDATE rm_court_cases SET bail_status = 'held', bail_payer_cid = ? WHERE id = ? AND bail_status = 'set'", { J.Cid(src), id })
        if (aff or 0) ~= 1 then
            J.Payout(J.Cid(src), c.bail_amount, 'bail_refund:' .. id)
            return false, 'no_bail'
        end
        RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Bail.ReceiptItem, {
            type = 'bail_receipt', holder_cid = J.Cid(src), holder = J.Name(src), issuer = (C.Courts[courtId] or {}).label or 'Gericht', issuer_job = 'court',
            data = { case = id, ref = ref(c), amount = c.bail_amount },
        }, { label = 'Kautionsquittung', description = ('%s: Kaution %s fuer %s hinterlegt.'):format(ref(c), J.Money(c.bail_amount), c.defendant_name) })
        local released = false
        if RM.SafeExport('rm_law', 'IsJailed', false, c.defendant_cid) then
            released = RM.SafeExport('rm_law', 'ReleaseFromJail', false, c.defendant_cid, 'bail') == true
        end
        J.Audit(src, 'bail_paid', { case = id, amount = c.bail_amount, released = released }, 1)
        return true, openData(src)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Einstellen
---------------------------------------------------------------------------
J.Callback('dismiss', function(src, idArg, reasonArg)
    local id = RM.V.Int(idArg, 1)
    local reason = RM.V.Text(reasonArg, 200)
    if not id or not reason or #reason < 5 then return false, 'invalid_input' end
    local courtId, _, why = needCourt(src)
    if not courtId then return false, why end
    return RM.WithLock('court:case:' .. id, function()
        local c = caseRow(id)
        if not c then return false, 'not_found' end
        if c.status ~= 'filed' and c.status ~= 'scheduled' then return false, 'case_closed' end
        local isProsecutor = c.prosecutor_cid == J.Cid(src) and J.Has(src, 'justice.prosecute')
        if not isProsecutor and not J.Has(src, 'justice.judge') then return false, 'no_capability' end
        local cf = conflict(src, c, isProsecutor and 'prosecutor' or 'judge')
        if cf then return false, cf end
        local aff = MySQL.update.await("UPDATE rm_court_cases SET status = 'dismissed', closed_at = ?, verdict = ? WHERE id = ? AND status IN ('filed','scheduled')",
            { now(), RM.JsonEncode({ dismissed = true, reason = reason, by = J.Name(src) }), id })
        if (aff or 0) ~= 1 then return false, 'case_closed' end
        settleBail(c, 'return')
        RM.SafeExport('rm_law', 'AddRecord', false, c.defendant_cid, 'case_dismissed', ('%s eingestellt: %s'):format(ref(c), reason), { case = id }, 'court')
        local dsrc = J.SrcOf(c.defendant_cid)
        if dsrc then RM.Notify(dsrc, ('Das Verfahren %s wurde eingestellt.'):format(ref(c)), 'success', 8000) end
        J.Audit(src, 'case_dismiss', { case = id }, 1)
        return true, openData(src)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Urteil
---------------------------------------------------------------------------
J.Callback('verdict', function(src, idArg, items)
    local id = RM.V.Int(idArg, 1)
    if not id or type(items) ~= 'table' then return false, 'invalid_verdict' end
    if not J.Has(src, 'justice.judge') then return false, 'no_capability' end
    return RM.WithLock('court:case:' .. id, function()
        local c = caseRow(id)
        if not c then return false, 'not_found' end
        if c.status ~= 'scheduled' then return false, c.status == 'filed' and 'not_scheduled' or 'case_closed' end
        if not J.AtBench(src, c.court) then return false, 'not_at_bench' end
        local cf = conflict(src, c, 'judge')
        if cf then return false, cf end
        local dsrc = J.SrcOf(c.defendant_cid)
        local present = dsrc ~= nil and J.InCourtroom(dsrc, c.court)
        local okH, absentia = JL.CanHear(now(), c.hearing_at, present, C.Case)
        if not okH then return false, absentia end
        local v, whyV = JL.Verdict(c.charges, items, C.Penal, C.Case.MaxJailTotal)
        if not v then return false, whyV end
        local okU, whyU = J.Use(src, 'justice.judge', { amount = v.fine, minutes = v.jail, target = dsrc })
        if not okU then return false, whyU end
        local record = { lines = v.lines, fine = v.fine, jail = v.jail, guilty = v.guilty, absentia = absentia, judge = J.Name(src), at = now() }
        local aff = MySQL.update.await([[UPDATE rm_court_cases SET status = 'closed', verdict = ?, fine_total = ?, jail_total = ?, absentia = ?,
            judge_cid = ?, judge_name = ?, closed_at = ? WHERE id = ? AND status = 'scheduled']],
            { RM.JsonEncode(record), v.fine, v.jail, absentia and 1 or 0, J.Cid(src), J.Name(src):sub(1, 64), now(), id })
        if (aff or 0) ~= 1 then return false, 'case_closed' end
        -- Vollzug
        local caseRef = ref(c)
        local city = (C.Courts[c.court] or {}).city or 'state'
        local fineOk, jailOk = true, true
        if v.fine > 0 then
            fineOk = RM.SafeExport('rm_law', 'IssueFine', false, c.defendant_cid, v.fine, ('Urteil %s'):format(caseRef), 'court', city) == true
        end
        if v.jail > 0 then
            jailOk = RM.SafeExport('rm_law', 'Imprison', false, c.defendant_cid, v.jail, ('Urteil %s'):format(caseRef)) == true
        end
        if not fineOk or not jailOk then J.Audit(src, 'verdict_enforce_failed', { case = id, fine = fineOk, jail = jailOk }, 3) end
        settleBail(c, absentia and 'forfeit' or 'return')
        RM.SafeExport('rm_law', 'AddRecord', false, c.defendant_cid, 'verdict',
            v.guilty > 0 and ('%s: schuldig in %d Punkt(en), %s, %d Min. Haft%s'):format(caseRef, v.guilty, J.Money(v.fine), v.jail, absentia and ' (in Abwesenheit)' or '')
            or ('%s: Freispruch'):format(caseRef), { case = id, fine = v.fine, jail = v.jail }, 'court')
        if dsrc then
            RM.SafeExport('rm_core_bridge', 'IssueDocument', false, dsrc, C.Case.VerdictItem, {
                type = 'verdict', holder_cid = c.defendant_cid, holder = c.defendant_name, issuer = J.Name(src), issuer_job = 'court',
                data = { case = id, ref = caseRef, fine = v.fine, jail = v.jail, guilty = v.guilty },
            }, { label = 'Urteilsausfertigung', description = v.guilty > 0 and ('%s: %s Bussgeld, %d Min. Haft.'):format(caseRef, J.Money(v.fine), v.jail)
                or ('%s: Freispruch.'):format(caseRef) })
            RM.Notify(dsrc, v.guilty > 0 and ('Urteil %s: %s Bussgeld, %d Minuten Haft.'):format(caseRef, J.Money(v.fine), v.jail) or ('Freispruch in %s.'):format(caseRef),
                v.guilty > 0 and 'error' or 'success', 12000)
        end
        J.Audit(src, 'verdict', { case = id, fine = v.fine, jail = v.jail, guilty = v.guilty, absentia = absentia }, 2)
        return true, openData(src)
    end)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Begnadigung
---------------------------------------------------------------------------
J.Callback('pardonRequest', function(src, reasonArg)
    local reason = RM.V.Text(reasonArg, 300)
    if not reason or #reason < 10 then return false, 'summary_short' end
    local courtId, _, why = needCourt(src)
    if not courtId then return false, why end
    local cid = J.Cid(src)
    local last = JL.Int(MySQL.scalar.await('SELECT MAX(created_at) FROM rm_court_pardons WHERE cid = ?', { cid }))
    if not JL.CooldownOver(last, now(), C.Pardon.RequestCooldownHours * 3600) then return false, 'cooldown' end
    local lastCase = MySQL.scalar.await("SELECT id FROM rm_court_cases WHERE defendant_cid = ? AND status = 'closed' ORDER BY id DESC LIMIT 1", { cid })
    MySQL.insert.await('INSERT INTO rm_court_pardons (cid, name, case_id, reason, created_at) VALUES (?, ?, ?, ?, ?)',
        { cid, J.Name(src):sub(1, 64), JL.Int(lastCase), reason, now() })
    J.Audit(src, 'pardon_request', {}, 0)
    return true, openData(src)
end, { rate = 2, window = 10000 })

local function grant(rsrc, pid)
    local p = MySQL.single.await("SELECT * FROM rm_court_pardons WHERE id = ? AND status = 'requested'", { pid })
    if not p then return false, 'not_found' end
    local aff = MySQL.update.await("UPDATE rm_court_pardons SET status = 'granted', decided_by = ?, decided_at = ? WHERE id = ? AND status = 'requested'",
        { rsrc and J.Cid(rsrc) or 'system', now(), pid })
    if (aff or 0) ~= 1 then return false, 'not_found' end
    local released = false
    if RM.SafeExport('rm_law', 'IsJailed', false, p.cid) then released = RM.SafeExport('rm_law', 'ReleaseFromJail', false, p.cid, 'pardon') == true end
    RM.SafeExport('rm_law', 'ClearWanted', false, p.cid)
    RM.SafeExport('rm_law', 'AddRecord', false, p.cid, 'pardon', 'Begnadigt', { pardon = pid }, 'court')
    local tsrc = J.SrcOf(p.cid)
    if tsrc then
        RM.SafeExport('rm_core_bridge', 'IssueDocument', false, tsrc, C.Pardon.Item, {
            type = 'pardon', holder_cid = p.cid, holder = p.name, issuer = rsrc and J.Name(rsrc) or 'Gericht', issuer_job = 'court', data = { pardon = pid },
        }, { label = 'Gnadenerlass', description = ('Gnadenerlass fuer %s.'):format(p.name) })
        RM.Notify(tsrc, 'Dein Gnadengesuch wurde bewilligt.', 'success', 10000)
    end
    J.Audit(rsrc, 'pardon_granted', { pardon = pid, cid = p.cid, released = released }, 2)
    return true
end

J.SignoffHandlers.pardon = function(s, rsrc, token)
    if not rsrc then return end
    local okU, whyU = J.Use(rsrc, 'justice.pardon', { signoffToken = token })
    if not okU then return RM.Notify(rsrc, 'Begnadigung nicht moeglich: ' .. tostring(whyU), 'error') end
    local ok, why = RM.WithLock('court:pardon:' .. s.data.id, grant, rsrc, s.data.id)
    RM.Notify(rsrc, ok and 'Begnadigung vollzogen.' or ('Begnadigung fehlgeschlagen: ' .. tostring(why)), ok and 'success' or 'error', 8000)
end

J.Callback('pardonDecide', function(src, idArg, grantArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_input' end
    local courtId, _, why = needCourt(src)
    if not courtId then return false, why end
    local can, whyCan = J.Can(src, 'justice.pardon')
    if not can then return false, whyCan or 'no_capability' end
    local p = MySQL.single.await("SELECT id, cid, name FROM rm_court_pardons WHERE id = ? AND status = 'requested'", { id })
    if not p then return false, 'not_found' end
    local tsrc = J.SrcOf(p.cid)
    if p.cid == J.Cid(src) or (tsrc and J.License(tsrc) == J.License(src)) then return false, 'self_case' end
    if grantArg ~= true then
        local aff = MySQL.update.await("UPDATE rm_court_pardons SET status = 'denied', decided_by = ?, decided_at = ? WHERE id = ? AND status = 'requested'",
            { J.Cid(src), now(), id })
        if (aff or 0) ~= 1 then return false, 'not_found' end
        if tsrc then RM.Notify(tsrc, 'Dein Gnadengesuch wurde abgelehnt.', 'error', 8000) end
        J.Audit(src, 'pardon_denied', { pardon = id }, 1)
        return true, openData(src)
    end
    local okU, whyU = J.Use(src, 'justice.pardon', {})
    if okU then
        local ok, w = RM.WithLock('court:pardon:' .. id, grant, src, id)
        if not ok then return false, w end
        return true, openData(src)
    end
    if whyU ~= 'signoff_required' then return false, whyU end
    -- Kein Stapel offener Gegenzeichnungen fuer dasselbe Gesuch (wirksam waere ohnehin nur die erste: requested -> granted bedingt)
    if not RM.Cooldown(src, 'pardon_signoff:' .. id, 300000) then return false, 'cooldown' end
    local okR, idOr = J.RequestSignoff(src, 'justice.pardon', 'pardon', { id = id }, ('Begnadigung von %s'):format(p.name))
    if not okR then
        RM.ResetCooldown(src, 'pardon_signoff:' .. id)
        return false, idOr
    end
    return false, 'signoff_requested'
end, { rate = 3, window = 10000 })
