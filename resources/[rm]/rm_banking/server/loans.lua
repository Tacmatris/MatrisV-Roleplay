--[[
    rm_banking :: server/loans.lua
    Kredite: Antrag -> Genehmigung (Schalter fuer Kleinkredite ohne Kreditberater, sonst bank.loan_approve mit
    Betragslimit und ggf. Gegenzeichnung) -> Auszahlung aus der Bankreserve -> woechentliche Raten vom Girokonto.
    Verpasste Raten: Verspaetungsgebuehr + Rueckstand; nach N Raten Zahlungsausfall (Akte, Bonitaet).
    Schutz: kein Selbst-Genehmigen (gleicher Charakter oder gleiches Konto/Lizenz), Status-Wechsel nur bedingt (WHERE status = ...).
]]

local B = Bank
local C = Config
local BL = BankLogic
local LC = C.Loans

local function loanLock(id) return 'bank:loan:' .. tostring(id) end

local function normLoan(r)
    if not r then return nil end
    for _, k in ipairs({ 'id', 'account_id', 'principal', 'weeks', 'rate_bp', 'total_due', 'installment', 'paid', 'late_fees',
        'missed', 'approved_at', 'next_due', 'closed_at' }) do
        r[k] = math.tointeger(tonumber(r[k])) or 0
    end
    return r
end

local function getLoan(id)
    id = math.tointeger(tonumber(id))
    if not id then return nil end
    return normLoan(MySQL.single.await('SELECT * FROM rm_bank_loans WHERE id = ?', { id }))
end

local function publicLoan(l)
    local p = LC.Products[l.product] or {}
    return {
        id = l.id, product = l.product, label = p.label or l.product, principal = l.principal, weeks = l.weeks, rateBp = l.rate_bp,
        total = l.total_due, paid = l.paid, installment = l.installment, lateFees = l.late_fees, missed = l.missed,
        status = l.status, purpose = l.purpose, nextDue = l.next_due, note = l.decision_note,
        due = l.status == 'active' and BL.InstallmentDue(l.installment * (1 + l.missed), l.total_due, l.paid) or (l.total_due - l.paid),
    }
end

local function notifyBorrower(cid, msg, ntype)
    local s = B.SrcOf(cid)
    if s then RM.Notify(s, msg, ntype or 'info', 8000) end
end

local function notifyBankers(msg)
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if B.Has(s, 'bank.loan_approve', {}) then RM.Notify(s, msg, 'info', 8000) end
    end
end

---------------------------------------------------------------------------
-- Uebersicht (Teil der Schalter-Ansicht)
---------------------------------------------------------------------------
B.OverviewParts.loans = function(src, cid)
    local rows = MySQL.query.await([[SELECT * FROM rm_bank_loans WHERE cid = ?
        AND (status IN ('pending','active','default') OR closed_at > ?) ORDER BY id DESC LIMIT 10]], { cid, os.time() - 14 * 86400 }) or {}
    local list = {}
    for _, r in ipairs(rows) do list[#list + 1] = publicLoan(normLoan(r)) end
    local products = {}
    for key, p in pairs(LC.Products) do
        products[#products + 1] = { key = key, label = p.label, min = p.min, max = p.max, minWeeks = p.minWeeks, maxWeeks = p.maxWeeks,
            rateBp = p.rateBp, npc = p.npcApproval == true, minScore = p.minScore }
    end
    table.sort(products, function(a, b) return a.min < b.min end)
    return {
        list = list, products = products, score = B.GetScore(cid), installmentDays = LC.InstallmentDays,
        bankerOnDuty = B.BankerOnDuty(src), lateFeeBp = LC.LateFeeBp, defaultAfter = LC.DefaultAfterMissed,
    }
end

---------------------------------------------------------------------------
-- Auszahlung (gemeinsam fuer Schalter-, Berater- und Freigabe-Genehmigung)
---------------------------------------------------------------------------
local function issueContract(src, l)
    if not src then return '' end
    local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, LC.ContractItem, {
        type = LC.ContractType, holder_cid = l.cid, holder = B.Name(src), issuer_cid = l.approver_cid, issuer = 'Bankgesellschaft',
        issuer_job = 'bank', data = { loan = l.id, principal = l.principal, total = l.total_due, weeks = l.weeks, installment = l.installment, bank = l.bank },
    }, {
        label = ('Kreditvertrag Nr. %d'):format(l.id),
        description = ('%s ueber %s, %d Wochenraten zu %s, Gesamt %s.'):format(
            (LC.Products[l.product] or {}).label or 'Kredit', B.Money(l.principal), l.weeks, B.Money(l.installment), B.Money(l.total_due)),
    })
    return ok and serial or ''
end

--- Genehmigt und zahlt aus. approverSrc = nil -> Schalter (automatisch). Rueckgabe: true | false, Grund
function B.ApproveLoan(loanId, approverSrc, note)
    return RM.WithLock(loanLock(loanId), function()
        local l = getLoan(loanId)
        if not l or l.status ~= 'pending' then return false, 'loan_not_pending' end
        if approverSrc then
            local acid = B.Cid(approverSrc)
            if acid == l.cid then return false, 'self_approval' end
            local lic = B.License(approverSrc)
            if lic and l.license ~= '' and lic == l.license then return false, 'self_approval' end
        end
        local active = B.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_bank_loans WHERE cid = ? AND status IN ('active','default')", { l.cid }))
        if active >= LC.MaxActivePerChar then return false, 'loan_limit' end
        local acc = B.GetAccountById(l.account_id)
        if not acc or acc.closed then return false, 'account_not_found' end
        if B.ReserveBalance() < math.max(C.Reserve.MinForLoans, l.principal) then return false, 'reserve_insufficient' end
        local okP, why = B.PayFromReserve(acc.id, l.principal, 'loan_payout', ('Kredit Nr. %d'):format(l.id), approverSrc and B.Cid(approverSrc) or '')
        if not okP then return false, why end
        local now = os.time()
        local approver = approverSrc and B.Cid(approverSrc) or 'SCHALTER'
        local n = MySQL.update.await([[UPDATE rm_bank_loans SET status = 'active', approved_at = ?, next_due = ?, approver_cid = ?, decision_note = ?
            WHERE id = ? AND status = 'pending']], { now, now + LC.InstallmentDays * 86400, approver, RM.V.Text(note, 128) or '', l.id })
        if n ~= 1 then
            -- Paralleler Statuswechsel: Auszahlung zurueck
            B.Debit(acc.id, l.principal, 'loan_reversal', ('Kredit Nr. %d storniert'):format(l.id), 'BANK', '', { allowFrozen = true })
            B.ReserveAdd(l.principal, 'loan_reversal')
            return false, 'loan_not_pending'
        end
        l.status, l.approver_cid = 'active', approver
        local bsrc = B.SrcOf(l.cid)
        local serial = issueContract(bsrc, l)
        if serial ~= '' then MySQL.update.await('UPDATE rm_bank_loans SET contract_serial = ? WHERE id = ?', { serial, l.id }) end
        B.Audit(approverSrc or bsrc, 'loan_approved', { id = l.id, cid = l.cid, principal = l.principal, approver = approver }, 1)
        notifyBorrower(l.cid, ('Kredit Nr. %d genehmigt: %s auf %s gutgeschrieben. Erste Rate %s in %d Tagen.'):format(
            l.id, B.Money(l.principal), acc.number, B.Money(l.installment), LC.InstallmentDays), 'success')
        return true
    end)
end

---------------------------------------------------------------------------
-- Antrag
---------------------------------------------------------------------------
B.Callback('loanQuote', function(src, product, amount, weeks)
    local terms, why = BL.LoanTerms(product, LC.Products, amount, weeks)
    if not terms then return false, why end
    return true, terms
end, { rate = 10, window = 5000 })

B.Callback('loanApply', function(src, product, amount, weeks, purpose)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    local terms, terr = BL.LoanTerms(product, LC.Products, amount, weeks)
    if not terms then return false, terr end
    purpose = RM.V.Text(purpose, LC.PurposeMax) or ''
    if #purpose < 4 then return false, 'purpose_required' end
    local cid = B.Cid(src)
    if (RM.SafeExport('rm_core_bridge', 'GetPlaytimeMinutes', 0, src) or 0) < LC.MinPlaytimeMinutes then return false, 'playtime_too_low' end
    local acc = B.EnsurePersonal(cid, B.Name(src), bankId)
    if not acc then return false, 'account_not_found' end
    if acc.frozen then return false, 'account_frozen' end
    local id, applyErr = RM.WithLock('bank:loanapply:' .. cid, function()
        local counts = MySQL.single.await([[SELECT SUM(status IN ('active','default')) AS act, SUM(status = 'pending') AS pend,
            SUM(status = 'default') AS dflt FROM rm_bank_loans WHERE cid = ?]], { cid }) or {}
        if B.Int(counts.dflt) > 0 then return nil, 'has_default' end
        if B.Int(counts.act) >= LC.MaxActivePerChar then return nil, 'loan_limit' end
        if B.Int(counts.pend) >= LC.MaxPendingPerChar then return nil, 'loan_pending' end
        if B.ReserveBalance() < math.max(C.Reserve.MinForLoans, terms.principal) then return nil, 'reserve_insufficient' end
        local newId = MySQL.insert.await([[INSERT INTO rm_bank_loans (cid, applicant, license, account_id, bank, product, principal, weeks, rate_bp,
            total_due, installment, purpose) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
            cid, B.Name(src):sub(1, 64), B.License(src) or '', acc.id, bankId, terms.product, terms.principal, terms.weeks, terms.rateBp,
            terms.total, terms.installment, purpose,
        })
        if not newId then return nil, 'db_error' end
        return newId
    end)
    if not id then return false, applyErr or 'db_error' end
    B.Audit(src, 'loan_applied', { id = id, product = terms.product, principal = terms.principal, weeks = terms.weeks })

    local p = LC.Products[terms.product]
    local npcOk = BL.NpcApproval(p, B.GetScore(cid), B.BankerOnDuty(src))
    if npcOk then
        local ok, res = B.ApproveLoan(id, nil, 'Schalter')
        if ok then return true, B.Overview(src, bankId), 'approved' end
        RM.Log('INFO', 'Kredit %d: Schalterfreigabe nicht moeglich (%s) - bleibt beantragt.', id, tostring(res))
    end
    notifyBankers(('Neuer Kreditantrag Nr. %d: %s, %s ueber %d Wochen.'):format(id, B.Name(src), B.Money(terms.principal), terms.weeks))
    return true, B.Overview(src, bankId), 'pending'
end, { rate = 3, window = 10000 })

B.Callback('loanCancel', function(src, id)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    local n = MySQL.update.await("UPDATE rm_bank_loans SET status = 'cancelled', closed_at = ? WHERE id = ? AND cid = ? AND status = 'pending'",
        { os.time(), id, B.Cid(src) })
    if n ~= 1 then return false, 'loan_not_pending' end
    return true, B.Overview(src, bankId)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Tilgung
---------------------------------------------------------------------------
--- Zahlung auf einen Kredit aus einem Konto. opts.auto = Rateneinzug (darf eingefrorene Konten belasten)
local function applyPayment(l, acc, amount, actorCid, opts)
    local auto = type(opts) == 'table' and opts.auto == true
    local okD, why = B.Debit(acc.id, amount, 'loan_payment', ('Kredit Nr. %d'):format(l.id), 'BANK', actorCid or '', { allowFrozen = auto })
    if not okD then return false, why end
    B.ReserveAdd(amount, 'loan_payment:' .. l.id)
    local paid = l.paid + amount
    local repaid = paid >= l.total_due
    local now = os.time()
    if repaid then
        MySQL.update.await("UPDATE rm_bank_loans SET paid = ?, missed = 0, status = 'repaid', closed_at = ? WHERE id = ?", { paid, now, l.id })
        B.AdjustScore(l.cid, C.Score.LoanRepaid, 'repaid')
        notifyBorrower(l.cid, ('Kredit Nr. %d ist vollstaendig getilgt.'):format(l.id), 'success')
    else
        MySQL.update.await('UPDATE rm_bank_loans SET paid = ? WHERE id = ?', { paid, l.id })
    end
    l.paid = paid
    return true, repaid
end

B.Callback('loanRepay', function(src, id, amount)
    local bankId, _, why = B.RequireDesk(src)
    if not bankId then return false, why end
    id = RM.V.Int(id, 1)
    amount = RM.V.Int(amount, 1, 1000000000)
    if not id or not amount then return false, 'invalid_amount' end
    local cid = B.Cid(src)
    return RM.WithLock(loanLock(id), function()
        local l = getLoan(id)
        if not l or l.cid ~= cid or (l.status ~= 'active' and l.status ~= 'default') then return false, 'loan_not_found' end
        local rest = l.total_due - l.paid
        if amount > rest then amount = rest end
        local acc = B.GetPersonal(cid)
        if not acc then return false, 'account_not_found' end
        local arrears = BL.InstallmentDue(l.installment * (1 + l.missed), l.total_due, l.paid)
        local ok, res = applyPayment(l, acc, amount, cid)
        if not ok then return false, res end
        if l.status == 'active' and l.missed > 0 and amount >= arrears and not res then
            MySQL.update.await('UPDATE rm_bank_loans SET missed = 0 WHERE id = ?', { l.id })
        end
        B.Audit(src, 'loan_repay', { id = l.id, amount = amount })
        return true, B.Overview(src, bankId)
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Rateneinzug (Takt)
---------------------------------------------------------------------------
local function reportDefault(l)
    if not LC.ReportDefaultToLaw then return end
    RM.SafeExport('rm_law', 'AddRecord', false, l.cid, 'debt',
        ('Zahlungsausfall Kredit Nr. %d (%s offen)'):format(l.id, B.Money(l.total_due - l.paid)),
        { loan = l.id, open = l.total_due - l.paid }, 'bank')
end

local function collect(l, now)
    local acc = B.GetAccountById(l.account_id)
    if not acc or acc.closed then acc = B.GetPersonal(l.cid) end
    local day = 86400
    if l.status == 'default' then
        -- Zahlungsausfall: taeglich so viel wie moeglich einziehen
        local rest = l.total_due - l.paid
        local take = acc and math.min(acc.balance, rest) or 0
        if take > 0 then applyPayment(l, acc, take, '', { auto = true }) end
        if l.paid < l.total_due then MySQL.update.await('UPDATE rm_bank_loans SET next_due = ? WHERE id = ?', { now + day, l.id }) end
        return
    end
    local due = BL.InstallmentDue(l.installment * (1 + l.missed), l.total_due, l.paid)
    if due <= 0 then
        MySQL.update.await("UPDATE rm_bank_loans SET status = 'repaid', closed_at = ? WHERE id = ? AND status = 'active'", { now, l.id })
        return
    end
    local ok, repaid = false, false
    if acc and acc.balance >= due then ok, repaid = applyPayment(l, acc, due, '', { auto = true }) end
    if ok then
        if not repaid then
            MySQL.update.await('UPDATE rm_bank_loans SET missed = 0, next_due = ? WHERE id = ?', { l.next_due + LC.InstallmentDays * day, l.id })
            B.AdjustScore(l.cid, C.Score.InstallmentOnTime)
            notifyBorrower(l.cid, ('Kreditrate %s fuer Kredit Nr. %d eingezogen.'):format(B.Money(due), l.id), 'info')
        end
        return
    end
    local fee = BL.LateFee(l.installment, LC.LateFeeBp)
    local missed = l.missed + 1
    B.AdjustScore(l.cid, C.Score.Missed)
    if missed >= LC.DefaultAfterMissed then
        MySQL.update.await([[UPDATE rm_bank_loans SET missed = ?, total_due = total_due + ?, late_fees = late_fees + ?, status = 'default', next_due = ?
            WHERE id = ? AND status = 'active']], { missed, fee, fee, now + day, l.id })
        B.AdjustScore(l.cid, C.Score.Default, 'default')
        l.total_due = l.total_due + fee
        reportDefault(l)
        B.Audit(B.SrcOf(l.cid), 'loan_default', { id = l.id, open = l.total_due - l.paid }, 2)
        notifyBorrower(l.cid, ('Kredit Nr. %d: Zahlungsausfall. Die Restschuld wird von deinem Konto eingezogen.'):format(l.id), 'error')
    else
        MySQL.update.await([[UPDATE rm_bank_loans SET missed = ?, total_due = total_due + ?, late_fees = late_fees + ?, next_due = ?
            WHERE id = ? AND status = 'active']], { missed, fee, fee, l.next_due + LC.InstallmentDays * day, l.id })
        notifyBorrower(l.cid, ('Kreditrate fuer Kredit Nr. %d nicht gedeckt (%s). Mahngebuehr %s, Rueckstand wird mit der naechsten Rate faellig.'):format(
            l.id, B.Money(due), B.Money(fee)), 'error')
    end
end

B.On('tick', function(now)
    if not B.Due('loan_collect', 300, now) then return end
    local rows = MySQL.query.await("SELECT * FROM rm_bank_loans WHERE status IN ('active','default') AND next_due > 0 AND next_due <= ? ORDER BY next_due LIMIT 50",
        { now }) or {}
    for _, r in ipairs(rows) do
        local l = normLoan(r)
        RM.WithLock(loanLock(l.id), function()
            local fresh = getLoan(l.id)
            if fresh and (fresh.status == 'active' or fresh.status == 'default') and fresh.next_due <= now then collect(fresh, now) end
        end)
    end
end)

---------------------------------------------------------------------------
-- Kreditberater
---------------------------------------------------------------------------
B.Callback('loanQueue', function(src)
    if not B.Has(src, 'bank.loan_approve', {}) and not B.Has(src, 'bank.manage', {}) then return false, 'no_capability' end
    local rows = MySQL.query.await([[SELECT l.*, COALESCE(s.score, ?) AS score, COALESCE(s.defaults, 0) AS defaults, COALESCE(s.loans_repaid, 0) AS repaid
        FROM rm_bank_loans l LEFT JOIN rm_bank_scores s ON s.cid = l.cid
        WHERE l.status IN ('pending','default') OR (l.status = 'active' AND l.missed > 0) ORDER BY FIELD(l.status, 'pending', 'active', 'default'), l.id LIMIT 60]],
        { C.Score.Start }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local l = normLoan(r)
        local pl = publicLoan(l)
        pl.applicant = l.applicant
        pl.score = B.Int(r.score)
        pl.defaults = B.Int(r.defaults)
        pl.repaid = B.Int(r.repaid)
        pl.bank = l.bank
        pl.online = B.SrcOf(l.cid) ~= nil
        out[#out + 1] = pl
    end
    return true, { list = out, reserve = B.Has(src, 'bank.manage', {}) and B.ReserveBalance() or nil }
end, { rate = 6, window = 10000 })

B.SignoffHandlers.loan = function(s, rsrc, token)
    local l = getLoan(s.data.loanId)
    if not l or l.status ~= 'pending' then return end
    local ok, why = B.Use(rsrc, 'bank.loan_approve', { amount = l.principal, signoffToken = token })
    if not ok then
        RM.Notify(rsrc, 'Freigabe verfallen: ' .. tostring(why), 'error')
        return
    end
    local okA, whyA = B.ApproveLoan(l.id, rsrc, s.data.note)
    RM.Notify(rsrc, okA and ('Kredit Nr. %d genehmigt und ausgezahlt.'):format(l.id) or ('Genehmigung fehlgeschlagen: ' .. tostring(whyA)),
        okA and 'success' or 'error')
end

B.Callback('loanDecide', function(src, id, approve, note)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    note = RM.V.Text(note, 120) or ''
    local l = getLoan(id)
    if not l or l.status ~= 'pending' then return false, 'loan_not_pending' end
    if B.Cid(src) == l.cid then return false, 'self_approval' end
    local lic = B.License(src)
    if lic and l.license ~= '' and lic == l.license then return false, 'self_approval' end
    if approve ~= true then
        if not B.Has(src, 'bank.loan_approve', {}) then return false, 'no_capability' end
        local n = MySQL.update.await("UPDATE rm_bank_loans SET status = 'rejected', decision_note = ?, approver_cid = ?, closed_at = ? WHERE id = ? AND status = 'pending'",
            { note, B.Cid(src), os.time(), id })
        if n ~= 1 then return false, 'loan_not_pending' end
        B.Audit(src, 'loan_rejected', { id = id, cid = l.cid })
        notifyBorrower(l.cid, ('Kreditantrag Nr. %d abgelehnt%s'):format(id, note ~= '' and (': ' .. note) or '.'), 'warning')
        return true
    end
    local ok, why = B.Use(src, 'bank.loan_approve', { amount = l.principal })
    if not ok and why == 'signoff_required' then
        local okS, sres = B.RequestSignoff(src, 'bank.loan_approve', 'loan', { loanId = id, note = note },
            ('Kredit Nr. %d ueber %s fuer %s'):format(id, B.Money(l.principal), l.applicant), { amount = l.principal })
        if not okS then return false, sres end
        return false, 'signoff_requested'
    end
    if not ok then return false, why end
    local okA, whyA = B.ApproveLoan(id, src, note)
    if not okA then return false, whyA end
    return true
end, { rate = 5, window = 10000 })
