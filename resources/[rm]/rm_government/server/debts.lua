--[[
    rm_government :: server/debts.lua
    Steuerschulden: entstehen aus Gewerbesteuer, Grundsteuer (rm_housing), Bussgeld-Umwandlungen u. a. (Export AddTaxDebt).
    Begleichen: selbst in der Amtsstube (Konto/Bar), automatischer Einzug vom Girokonto bei Faelligkeit,
    oder durch den Steuereintreiber vor Ort (economy.collect_tax, Zustimmung des Schuldners).
    Saeumnis: Zuschlag je Mahnlauf (gedeckelt), nach N Tagen Akteneintrag (rm_law). Stundung/Erlass mit gov.tax_debt.
    Jede Zahlung geht in die Stadtkasse der Schuld; Status-Wechsel nur bedingt (WHERE status = 'open' AND paid = ?).
]]

local G = Gov
local C = Config
local GL = GovLogic
local D = C.Debts

local KIND_LABEL = { business = 'Gewerbesteuer', property = 'Grundsteuer', fine = 'Bussgeld', income = 'Lohnsteuer', other = 'Abgabe' }

local function norm(r)
    if not r then return nil end
    for _, k in ipairs({ 'id', 'amount', 'late_fees', 'fee_count', 'paid', 'due_at', 'last_fee_at', 'reported', 'created_at', 'settled_at' }) do
        r[k] = G.Int(r[k])
    end
    r.rest = GL.DebtRest(r.amount, r.late_fees, r.paid)
    return r
end

local function getDebt(id)
    id = math.tointeger(tonumber(id))
    if not id then return nil end
    return norm(MySQL.single.await('SELECT * FROM rm_gov_debts WHERE id = ?', { id }))
end

local function publicDebt(d, now)
    return {
        id = d.id, city = d.city, cityLabel = G.CityLabel(d.city), kind = d.kind, kindLabel = KIND_LABEL[d.kind] or d.kind,
        amount = d.amount, lateFees = d.late_fees, paid = d.paid, rest = d.rest, reason = d.reason, status = d.status,
        dueAt = d.due_at, overdue = d.status == 'open' and d.due_at < (now or os.time()), created = d.created_at,
    }
end

--- Neue Schuld. Rueckgabe: id | nil, Grund
function G.AddDebt(cid, city, kind, amount, reason, dueDays, ref, createdBy)
    if not G.ValidCid(cid) then return nil, 'invalid_cid' end
    city = G.ValidCity(city) or 'state'
    amount = RM.V.Int(amount, 1, 1000000000)
    if not amount then return nil, 'invalid_amount' end
    kind = RM.V.Key(kind, 24) or 'other'
    dueDays = RM.V.Int(dueDays, 0, 90) or D.DueDays
    local now = os.time()
    local id = MySQL.insert.await([[INSERT INTO rm_gov_debts (cid, city, kind, amount, reason, ref, due_at, created_by, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]], { cid, city, kind, amount, RM.V.Text(reason, D.ReasonMax) or '', tostring(ref or ''):sub(1, 64),
        now + dueDays * 86400, tostring(createdBy or ''):sub(1, 64), now })
    if not id then return nil, 'db_error' end
    local s = G.SrcOf(cid)
    if s then RM.Notify(s, ('Steuerbescheid: %s (%s), faellig in %d Tagen.'):format(G.Money(amount), RM.V.Text(reason, 60) or KIND_LABEL[kind] or kind, dueDays), 'info', 8000) end
    return id
end

--- Offene Summe; overdueOnly = nur ueberfaellige
function G.OpenDebtTotal(cid, overdueOnly)
    if not G.ValidCid(cid) then return 0 end
    local sql = "SELECT COALESCE(SUM(amount + late_fees - paid), 0) FROM rm_gov_debts WHERE cid = ? AND status = 'open'"
    local params = { cid }
    if overdueOnly then sql = sql .. ' AND due_at < ?' params[2] = os.time() end
    return G.Int(MySQL.scalar.await(sql, params))
end

--- Zahlung buchen (Betrag ist bereits beim Schuldner abgebucht). Rueckgabe: true | false, Grund
local function settle(d, amount, actorSrc, how)
    local n = MySQL.update.await([[UPDATE rm_gov_debts SET paid = paid + ?,
            status = IF(paid >= amount + late_fees, 'paid', 'open'), settled_at = IF(paid >= amount + late_fees, ?, settled_at)
        WHERE id = ? AND status = 'open' AND paid = ? AND paid + ? <= amount + late_fees]], { amount, os.time(), d.id, d.paid, amount })
    if n ~= 1 then return false, 'debt_changed' end
    RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, d.city, amount, ('tax_debt:%d:%s'):format(d.id, how), actorSrc)
    G.Audit(actorSrc, 'debt_paid', { id = d.id, cid = d.cid, amount = amount, how = how })
    return true
end

--- Geld vom Schuldner zurueckgeben, wenn die Buchung scheitert
local function refund(src, cid, amount, method)
    if method == 'bank' then
        if RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, 'Erstattung Steuerzahlung') then return end
    end
    if src and RM.Bridge.AddMoney(src, amount, 'cash', 'gov_debt_refund') then return end
    RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', 'gov_debt_refund')
end

G.OverviewParts.debts = function(_, cid)
    local now = os.time()
    local list = {}
    for _, r in ipairs(MySQL.query.await([[SELECT * FROM rm_gov_debts WHERE cid = ? AND (status = 'open' OR settled_at > ?)
        ORDER BY status = 'open' DESC, due_at LIMIT 30]], { cid, now - 7 * 86400 }) or {}) do
        list[#list + 1] = publicDebt(norm(r), now)
    end
    return { list = list, total = G.OpenDebtTotal(cid, false), lateFeeBp = D.LateFeeBp, maxDefer = D.MaxDeferDays }
end

---------------------------------------------------------------------------
-- Selbst bezahlen (Amtsstube)
---------------------------------------------------------------------------
G.Callback('debtPay', function(src, id)
    local officeId, _, why = G.RequireOffice(src)
    if not officeId then return false, why end
    local cid = G.Cid(src)
    local ok, err = RM.WithLock('gov:debt:' .. tostring(id), function()
        local d = getDebt(id)
        if not d or d.cid ~= cid or d.status ~= 'open' or d.rest <= 0 then return false, 'debt_not_found' end
        local okP, method = G.Pay(src, d.rest, 'gov_debt:' .. d.id)
        if not okP then return false, method end
        local okS, whyS = settle(d, d.rest, src, 'self')
        if not okS then refund(src, cid, d.rest, method) return false, whyS end
        return true
    end)
    if not ok then return false, err end
    return true, G.Overview(src, officeId)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Steuereintreiber vor Ort (economy.collect_tax) und Stundung/Erlass (gov.tax_debt)
---------------------------------------------------------------------------
G.Callback('debtLookup', function(src, target)
    local canCollect = G.Has(src, 'economy.collect_tax', {}) == true
    local canManage = G.CanOrSignoff(src, 'gov.tax_debt', {})
    if not canCollect and not canManage then return false, 'no_capability' end
    local t, terr = G.Target(src, target, 4.0)
    if not t then return false, terr end
    local cid = G.Cid(t)
    local now = os.time()
    local list = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_gov_debts WHERE cid = ? AND status = 'open' ORDER BY due_at LIMIT 30", { cid }) or {}) do
        list[#list + 1] = publicDebt(norm(r), now)
    end
    G.Audit(src, 'debt_lookup', { target = cid }, 0)
    return true, { target = t, name = G.Name(t), list = list, canCollect = canCollect, canManage = canManage }
end, { rate = 6, window = 10000 })

G.Callback('debtCollect', function(src, target, id)
    local t, terr = G.Target(src, target, 4.0)
    if not t then return false, terr end
    local tcid = G.Cid(t)
    local d = getDebt(id)
    if not d or d.cid ~= tcid or d.status ~= 'open' or d.rest <= 0 then return false, 'debt_not_found' end
    if G.Cid(src) == tcid then return false, 'self' end
    local ok, err = G.Use(src, 'economy.collect_tax', { amount = d.rest, target = t })
    if not ok then return false, err end
    local answer = RM.AskClient(t, 'rm_government:ask', C.ConsentTimeoutMs, {
        title = 'Steuereintreiber', text = ('%s fordert %s (%s). Jetzt bezahlen?'):format(G.Name(src), G.Money(d.rest), d.reason ~= '' and d.reason or (KIND_LABEL[d.kind] or d.kind)),
    })
    if answer ~= true then
        G.Audit(src, 'debt_collect_refused', { id = d.id, target = tcid }, 1)
        return false, 'consent_denied'
    end
    if not RM.ArePlayersNear(src, t, 5.0) then return false, 'too_far' end
    local okL, errL = RM.WithLock('gov:debt:' .. d.id, function()
        local cur = getDebt(d.id)
        if not cur or cur.status ~= 'open' or cur.rest <= 0 then return false, 'debt_not_found' end
        local okP, method = G.Pay(t, cur.rest, 'gov_debt_collect:' .. cur.id)
        if not okP then return false, method == 'insufficient_funds' and 'target_insufficient_funds' or method end
        local okS, whyS = settle(cur, cur.rest, src, 'collector')
        if not okS then refund(t, tcid, cur.rest, method) return false, whyS end
        RM.Notify(t, ('Steuerschuld %s beglichen (Quittung im Amt).'):format(G.Money(cur.rest)), 'success')
        return true
    end)
    if not okL then return false, errL end
    return true
end, { rate = 4, window = 10000 })

--- Stundung/Erlass ausfuehren (Capability bereits genutzt)
local function applyDecision(src, d, mode, days, note)
    local n
    if mode == 'waive' then
        n = MySQL.update.await("UPDATE rm_gov_debts SET status = 'waived', settled_at = ? WHERE id = ? AND status = 'open' AND paid = ?", { os.time(), d.id, d.paid })
    else
        n = MySQL.update.await("UPDATE rm_gov_debts SET due_at = GREATEST(due_at, ?) + ? WHERE id = ? AND status = 'open'", { os.time(), days * 86400, d.id })
    end
    if n ~= 1 then return false, 'debt_changed' end
    G.Audit(src, mode == 'waive' and 'debt_waived' or 'debt_deferred', { id = d.id, cid = d.cid, rest = d.rest, days = days, note = note }, 2)
    if mode == 'waive' then
        -- Transparenz: Erlasse erscheinen im Amtsblatt
        G.Gazette(d.city, 'debt', 'Steuererlass', ('Eine Steuerschuld ueber %s wurde erlassen (Vermerk: %s).'):format(G.Money(d.rest), note ~= '' and note or '-'), G.Name(src))
    end
    local hs = G.SrcOf(d.cid)
    if hs then
        RM.Notify(hs, mode == 'waive' and ('Deine Steuerschuld ueber %s wurde erlassen.'):format(G.Money(d.rest))
            or ('Deine Steuerschuld wurde um %d Tage gestundet.'):format(days), 'success', 8000)
    end
    return true
end

local function isSelf(src, d)
    if d.cid == G.Cid(src) then return true end
    local lic = G.License(src)
    local ts = G.SrcOf(d.cid)
    return lic ~= nil and ts ~= nil and G.License(ts) == lic
end

G.SignoffHandlers.debt = function(s, rsrc, token)
    local d = getDebt(s.data.id)
    if not d or d.status ~= 'open' or d.rest <= 0 then return false, 'debt_not_found' end
    if isSelf(rsrc, d) then return false, 'self_approval' end
    local ok, err = G.Use(rsrc, 'gov.tax_debt', { amount = d.rest, signoffToken = token })
    if not ok then return false, err end
    return applyDecision(rsrc, d, s.data.mode, s.data.days, s.data.note)
end

G.Callback('debtManage', function(src, id, mode, days, note)
    if mode ~= 'waive' and mode ~= 'defer' then return false, 'invalid_input' end
    local d = getDebt(id)
    if not d or d.status ~= 'open' or d.rest <= 0 then return false, 'debt_not_found' end
    if isSelf(src, d) then return false, 'self_approval' end
    days = mode == 'defer' and RM.V.Int(days, 1, D.MaxDeferDays) or 0
    if mode == 'defer' and not days then return false, 'invalid_days' end
    note = RM.V.Text(note, D.ReasonMax) or ''
    if mode == 'waive' and #note < 4 then return false, 'reason_required' end
    local ok, err = G.UseOrSignoff(src, 'gov.tax_debt', { amount = d.rest }, 'debt', { id = d.id, mode = mode, days = days, note = note },
        ('%s: Steuerschuld %d (%s)'):format(mode == 'waive' and 'Erlass' or 'Stundung', d.id, G.Money(d.rest)))
    if not ok then return false, err end
    return applyDecision(src, d, mode, days, note)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Takt: Einzug, Saeumniszuschlag, Akteneintrag
---------------------------------------------------------------------------
G.On('tick', function(now)
    if not G.Due('debt_tick', 900, now) then return end
    local rows = MySQL.query.await("SELECT * FROM rm_gov_debts WHERE status = 'open' AND due_at < ? ORDER BY due_at LIMIT 100", { now }) or {}
    for _, r in ipairs(rows) do
        RM.WithLock('gov:debt:' .. tostring(r.id), function()
            local d = getDebt(r.id)
            if not d or d.status ~= 'open' or d.rest <= 0 then return end
            -- 1) Einzug vom Girokonto (auch gesperrte Konten: Steuer geht vor)
            if D.AutoCollect and RM.IsStarted('rm_banking') then
                local ok = RM.SafeExport('rm_banking', 'Charge', false, d.cid, d.rest, ('Steuer %s Nr. %d'):format(KIND_LABEL[d.kind] or d.kind, d.id), true)
                if ok then
                    if settle(d, d.rest, nil, 'auto') then
                        local s = G.SrcOf(d.cid)
                        if s then RM.Notify(s, ('Steuerschuld %s vom Girokonto eingezogen.'):format(G.Money(d.rest)), 'info', 8000) end
                    else
                        RM.SafeExport('rm_banking', 'Deposit', false, d.cid, d.rest, 'Erstattung Steuereinzug')
                    end
                    return
                end
            end
            -- 2) Saeumniszuschlag je Frist (gedeckelt)
            if d.fee_count < D.MaxLateFees and now - math.max(d.due_at, d.last_fee_at) >= D.DueDays * 86400 then
                local fee = GL.LateFee(d.rest, D.LateFeeBp)
                MySQL.update.await('UPDATE rm_gov_debts SET late_fees = late_fees + ?, fee_count = fee_count + 1, last_fee_at = ? WHERE id = ? AND status = ?',
                    { fee, now, d.id, 'open' })
                local s = G.SrcOf(d.cid)
                if s then RM.Notify(s, ('Mahnung: Steuerschuld Nr. %d ueberfaellig, Zuschlag %s.'):format(d.id, G.Money(fee)), 'warning', 8000) end
            end
            -- 3) Akteneintrag
            if d.reported == 0 and now - d.due_at >= D.ReportAfterDays * 86400 then
                MySQL.update.await('UPDATE rm_gov_debts SET reported = 1 WHERE id = ?', { d.id })
                RM.SafeExport('rm_law', 'AddRecord', false, d.cid, 'tax_debt', ('Steuerschuld Nr. %d ueber %s seit %d Tagen ueberfaellig'):format(
                    d.id, G.Money(d.rest), (now - d.due_at) // 86400), { debt = d.id, city = d.city, rest = d.rest }, 'tax_collector')
                G.Audit(nil, 'debt_reported', { id = d.id, cid = d.cid, rest = d.rest }, 2)
            end
        end)
    end
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- Neue Steuerschuld (z. B. Grundsteuer aus rm_housing). Rueckgabe: id | nil, Grund
exports('AddTaxDebt', function(cid, city, kind, amount, reason, dueDays)
    if not G.Ready then return nil, 'not_ready' end
    return G.AddDebt(cid, city, kind, amount, reason, dueDays, GetInvokingResource() or '', GetInvokingResource() or '')
end)

--- Offene Steuerschuld (Cent); overdueOnly = nur ueberfaellige
exports('GetOpenTaxDebt', function(cid, overdueOnly)
    if not G.Ready then return 0 end
    return G.OpenDebtTotal(cid, overdueOnly == true)
end)
