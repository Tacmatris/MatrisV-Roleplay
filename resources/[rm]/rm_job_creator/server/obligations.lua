--[[
    rm_job_creator :: server/obligations.lua
    SOLLEN: Duty-Quoten, Liefervertraege, Rivalitaets-Quoten (Aktivitaetsregeln), Mentoren-Pflicht,
    Kuendigungsfristen, Audit-Flags.
]]

---------------------------------------------------------------------------
-- Audit-Flags
---------------------------------------------------------------------------
--- Legt ein Flag an (dedupliziert: max. ein offenes Flag je cid/job/flag)
function JC.AddAuditFlag(cid, jobKey, flag, details, severity)
    cid, jobKey, flag = tostring(cid or 'system'), tostring(jobKey or 'system'), tostring(flag):sub(1, 48)
    severity = RM.V.Int(severity, 0, 3) or 1
    MySQL.insert([[INSERT INTO rm_job_audit_flags (cid, job_key, flag, details, severity)
        SELECT ?, ?, ?, ?, ? FROM DUAL WHERE NOT EXISTS
        (SELECT 1 FROM rm_job_audit_flags WHERE cid = ? AND job_key = ? AND flag = ? AND resolved = 0)]],
        { cid, jobKey, flag, RM.JsonEncode(details or {}), severity, cid, jobKey, flag })
    RM.Audit(JC.CidToSrc[cid], 'jobs_flag', flag, { cid = cid, job = jobKey, details = details }, severity)
    for osrc, P in pairs(JC.Players) do
        local m = P.memberships[jobKey]
        if m and JC.GetGradeCaps(jobKey, m.grade)['job.audit_view'] and P.cid ~= cid and severity >= 1 then
            TriggerClientEvent('rm_job_creator:flagNew', osrc, { job = jobKey, flag = flag })
        end
    end
end

function JC.ResolveFlag(src, flagId)
    local row = MySQL.single.await('SELECT id, job_key, cid FROM rm_job_audit_flags WHERE id = ? AND resolved = 0', { flagId })
    if not row then return false, 'unknown_flag' end
    local P = JC.Players[src]
    if P and row.cid == P.cid then return false, 'own_flag' end
    local ok, reason = JC.EvaluateManagement(src, row.job_key, 'job.audit_view')
    if not ok then return false, reason end
    MySQL.update.await('UPDATE rm_job_audit_flags SET resolved = 1, resolved_by = ? WHERE id = ?', { P.cid, flagId })
    RM.Audit(src, 'jobs', 'flag_resolved', { id = flagId }, 0)
    return true
end

---------------------------------------------------------------------------
-- Aktivitaetsregeln (Rivalitaets-Quoten)
---------------------------------------------------------------------------
--- participants: Anzahl der Akteure (z.B. Raeuber). Rueckgabe: ok, reason, info
function JC.CheckActivityRule(activityKey, participants)
    local r = JC.Activity[activityKey]
    if not r then return true, nil, { rule = false } end
    local current = JC.CountOnDuty(r.requiredType, r.requiredValue, true)
    local info = { required = r.minOnDuty, current = current, ratio = r.ratio, label = r.label }
    if current < r.minOnDuty then return false, 'not_enough_rivals', info end
    participants = RM.V.Int(participants, 0, 500)
    if participants and r.ratio > 0 and participants > math.floor(current * r.ratio) then
        info.maxParticipants = math.floor(current * r.ratio)
        return false, 'too_many_participants', info
    end
    return true, nil, info
end

---------------------------------------------------------------------------
-- Liefervertraege (Escrow: Belohnung wird bei Anlage vom Auftraggeber reserviert)
---------------------------------------------------------------------------
--- src: Leitung des AUFTRAGGEBERS (clientJob). data: supplierJob, title, item, quantity, reward, penalty, days
function JC.CreateContract(src, clientJob, data)
    if type(data) ~= 'table' then return false, 'invalid_data' end
    local ok, reason = JC.EvaluateManagement(src, clientJob, 'job.manage_contracts')
    if not ok then return false, reason end
    local supplier = RM.V.Key(data.supplierJob, 48)
    if not supplier or not JC.Jobs[supplier] or supplier == clientJob then return false, 'invalid_supplier' end
    local title = RM.V.Text(data.title, 120)
    local item = RM.V.Key(data.item, 64)
    local qty = RM.V.Int(data.quantity, 1, 100000)
    local reward = RM.V.Int(data.reward, 0, 100000000)
    local penalty = RM.V.Int(data.penalty, 0, 100000000)
    local days = RM.V.Int(data.days, 1, 60)
    if not title or not item or not qty or not reward or not penalty or not days then return false, 'invalid_data' end
    if reward > 0 then
        local okEscrow = JC.RemoveJobFunds(clientJob, reward, 'contract_escrow')
        if not okEscrow then return false, 'insufficient_funds' end
    end
    local P = JC.Players[src]
    local id = MySQL.insert.await([[INSERT INTO rm_job_contracts (job_key, client_job, title, item, quantity, reward, penalty, due_at, created_by)
        VALUES (?, ?, ?, ?, ?, ?, ?, FROM_UNIXTIME(?), ?)]], { supplier, clientJob, title, item, qty, reward, penalty, os.time() + days * 86400, P.cid })
    if not id then
        if reward > 0 then JC.AddJobFunds(clientJob, reward, 'contract_escrow_refund') end
        return false, 'db_error'
    end
    RM.Audit(src, 'jobs', 'contract_created', { id = id, supplier = supplier, client = clientJob, item = item, qty = qty, reward = reward }, 0)
    TriggerEvent('rm_job_creator:contractCreated', id, supplier, clientJob, item, qty)
    return true, id
end

local function settleContract(c, status)
    local affected = MySQL.update.await("UPDATE rm_job_contracts SET status = ? WHERE id = ? AND status = 'open'", { status, c.id })
    if (affected or 0) == 0 then return false end -- bereits abgerechnet (Doppel-Abrechnung verhindert)
    local reward, penalty = tonumber(c.reward) or 0, tonumber(c.penalty) or 0
    if status == 'fulfilled' then
        if reward > 0 then JC.AddJobFunds(c.job_key, reward, 'contract_reward:' .. c.id) end
    else
        if reward > 0 and c.client_job and JC.Jobs[c.client_job] then JC.AddJobFunds(c.client_job, reward, 'contract_refund:' .. c.id) end
        if penalty > 0 then
            local pay = math.min(penalty, JC.GetJobFunds(c.job_key))
            if pay > 0 then
                JC.RemoveJobFunds(c.job_key, pay, 'contract_penalty:' .. c.id)
                if c.client_job and JC.Jobs[c.client_job] then JC.AddJobFunds(c.client_job, pay, 'contract_penalty_in:' .. c.id) end
            end
            if pay < penalty then JC.AddAuditFlag('job', c.job_key, 'contract_penalty_unpaid', { id = c.id, missing = penalty - pay }, 1) end
        end
        JC.AddAuditFlag('job', c.job_key, 'contract_failed', { id = c.id, title = c.title, delivered = c.delivered, quantity = c.quantity }, 1)
    end
    TriggerEvent('rm_job_creator:contractSettled', c.id, c.job_key, status)
    return true
end

--- Offene Liefervertraege eines Lieferanten (fuer Lieferstellen anderer Module)
function JC.GetOpenContracts(jobKey)
    if not JC.Jobs[jobKey] then return {} end
    local rows = MySQL.query.await([[SELECT id, job_key, client_job, title, item, quantity, delivered, reward, penalty, UNIX_TIMESTAMP(due_at) AS due
        FROM rm_job_contracts WHERE job_key = ? AND status = 'open' AND due_at > NOW() ORDER BY due_at ASC LIMIT 50]], { jobKey }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        out[#out + 1] = { id = r.id, job = r.job_key, client = r.client_job, title = r.title, item = r.item, quantity = r.quantity,
            delivered = r.delivered, reward = tonumber(r.reward) or 0, penalty = tonumber(r.penalty) or 0, due = tonumber(r.due) or 0 }
    end
    return out
end

--- Lieferung an genau einen Vertrag (damit das liefernde Modul weiss, wohin die Ware geht).
--- Rueckgabe: true, angerechnete Menge, Auftraggeber-Job | false, Grund
function JC.DeliverToContract(contractId, supplierJob, qty, src)
    contractId = RM.V.Int(contractId, 1)
    qty = RM.V.Int(qty, 1, 100000)
    if not contractId or not qty or not JC.Jobs[supplierJob] then return false, 'invalid' end
    local c = MySQL.single.await("SELECT * FROM rm_job_contracts WHERE id = ? AND status = 'open' AND due_at > NOW()", { contractId })
    if not c or c.job_key ~= supplierJob then return false, 'unknown_contract' end
    local take = math.min(c.quantity - c.delivered, qty)
    if take <= 0 then return false, 'contract_full' end
    local affected = MySQL.update.await("UPDATE rm_job_contracts SET delivered = delivered + ? WHERE id = ? AND status = 'open' AND delivered + ? <= quantity",
        { take, c.id, take })
    if (affected or 0) == 0 then return false, 'contract_changed' end
    c.delivered = c.delivered + take
    if c.delivered >= c.quantity then settleContract(c, 'fulfilled') end
    if src then RM.Audit(src, 'jobs', 'contract_delivery', { id = c.id, job = supplierJob, item = c.item, qty = take }, 0) end
    return true, take, c.client_job
end

--- Von Modulen aufgerufen, wenn ein Lieferant liefert (z.B. rm_blacksmith uebergibt Hufeisen an den Stall)
function JC.ReportContractProgress(jobKey, item, qty, src)
    qty = RM.V.Int(qty, 1, 100000)
    if not qty or not JC.Jobs[jobKey] then return false, 'invalid' end
    local rows = MySQL.query.await([[SELECT * FROM rm_job_contracts WHERE job_key = ? AND item = ? AND status = 'open'
        AND due_at > NOW() ORDER BY due_at ASC]], { jobKey, item }) or {}
    local remaining = qty
    for _, c in ipairs(rows) do
        if remaining <= 0 then break end
        local open = c.quantity - c.delivered
        local take = math.min(open, remaining)
        if take > 0 then
            local affected = MySQL.update.await('UPDATE rm_job_contracts SET delivered = delivered + ? WHERE id = ? AND delivered + ? <= quantity',
                { take, c.id, take })
            if (affected or 0) > 0 then
                remaining = remaining - take
                c.delivered = c.delivered + take
                if c.delivered >= c.quantity then settleContract(c, 'fulfilled') end
            end
        end
    end
    if src then RM.Audit(src, 'jobs', 'contract_progress', { job = jobKey, item = item, qty = qty - remaining }, 0) end
    return true, qty - remaining
end

function JC.CancelContract(src, contractId)
    local c = MySQL.single.await("SELECT * FROM rm_job_contracts WHERE id = ? AND status = 'open'", { contractId })
    if not c then return false, 'unknown_contract' end
    local ok, reason = JC.EvaluateManagement(src, c.client_job or c.job_key, 'job.manage_contracts')
    if not ok then return false, reason end
    local affected = MySQL.update.await("UPDATE rm_job_contracts SET status = 'cancelled' WHERE id = ? AND status = 'open'", { contractId })
    if (affected or 0) == 0 then return false, 'already_settled' end
    if (tonumber(c.reward) or 0) > 0 and c.client_job and JC.Jobs[c.client_job] then
        JC.AddJobFunds(c.client_job, tonumber(c.reward), 'contract_cancel_refund:' .. c.id)
    end
    return true
end

---------------------------------------------------------------------------
-- Periodische Pruefungen
---------------------------------------------------------------------------
local function weekStart(t)
    local d = os.date('*t', t)
    local sinceMonday = (d.wday + 5) % 7
    return os.time({ year = d.year, month = d.month, day = d.day - sinceMonday, hour = 0, min = 0, sec = 0 })
end
JC.WeekStart = weekStart

local function evaluateQuotas()
    local thisStart = weekStart(os.time())
    local row = MySQL.single.await("SELECT v FROM rm_job_kv WHERE k = 'quota_week'")
    local last = row and tonumber(RM.JsonDecode(row.v, 0)) or 0
    if last == thisStart then return end
    JC.SaveKV('quota_week', thisStart)
    if last == 0 then return end -- erster Lauf: nur Marker setzen
    local prevStart = thisStart - 7 * 86400
    for jobKey, job in pairs(JC.Jobs) do
        local quota = job.settings.dutyQuota
        if job.active and quota and quota.minutesPerWeek > 0 then
            local members = MySQL.query.await([[SELECT cid, char_name FROM rm_job_members
                WHERE job_key = ? AND status = 'active' AND hired_at < FROM_UNIXTIME(?)]], { jobKey, prevStart }) or {}
            local sums = {}
            for _, s in ipairs(MySQL.query.await([[SELECT cid, SUM(minutes) AS total FROM rm_job_duty_log
                WHERE job_key = ? AND started_at >= FROM_UNIXTIME(?) AND started_at < FROM_UNIXTIME(?) GROUP BY cid]],
                { jobKey, prevStart, thisStart }) or {}) do
                sums[s.cid] = tonumber(s.total) or 0
            end
            for _, m in ipairs(members) do
                local have = sums[m.cid] or 0
                if have < quota.minutesPerWeek then
                    JC.AddAuditFlag(m.cid, jobKey, 'duty_quota_missed', { have = have, need = quota.minutesPerWeek, week = prevStart }, 1)
                    local src = JC.CidToSrc[m.cid]
                    if quota.penalty == 'warn' and src then
                        RM.Notify(src, ('Dienstquote verfehlt (%s): %d/%d Minuten.'):format(job.label, have, quota.minutesPerWeek), 'warning', 10000)
                    elseif quota.penalty == 'suspend' then
                        JC.SetMemberStatus(m.cid, jobKey, 'suspended', nil)
                        if src then RM.Notify(src, ('Suspendiert (%s): Dienstquote verfehlt.'):format(job.label), 'error', 10000) end
                    end
                end
            end
        end
    end
end

local function runObligations()
    -- 1) Abgelaufene Kuendigungsfristen
    for _, r in ipairs(MySQL.query.await("SELECT cid, job_key FROM rm_job_members WHERE status = 'notice' AND notice_until <= NOW()") or {}) do
        JC.RemoveMember(r.cid, r.job_key, 'notice_expired')
    end
    -- 2) Mentoren-Pflicht in der Probezeit
    for _, r in ipairs(MySQL.query.await([[SELECT cid, job_key FROM rm_job_members WHERE probation_until > NOW()
        AND (mentor_cid IS NULL OR mentor_cid = '') AND hired_at < NOW() - INTERVAL 1 DAY]]) or {}) do
        local job = JC.Jobs[r.job_key]
        if job and job.settings.mentor.required then
            JC.AddAuditFlag(r.cid, r.job_key, 'mentor_missing', {}, 1)
        end
    end
    -- 3) Faellige Liefervertraege
    for _, c in ipairs(MySQL.query.await("SELECT * FROM rm_job_contracts WHERE status = 'open' AND due_at <= NOW()") or {}) do
        settleContract(c, c.delivered >= c.quantity and 'fulfilled' or 'failed')
    end
    -- 4) Wochen-Quoten
    evaluateQuotas()
    -- 5) Alte Quoten-Zaehler aufraeumen
    MySQL.update(([[DELETE FROM rm_job_cap_usage WHERE (window_key LIKE 'h:%%' AND window_key < '%s')
        OR (window_key LIKE 'd:%%' AND window_key < '%s') OR (window_key LIKE 'w:%%' AND window_key < '%s')]]):format(
        JC.Caps.WindowKey('hour'), JC.Caps.WindowKey('day'), JC.Caps.WindowKey('week')))
end

CreateThread(function()
    while not JC.Ready do Wait(1000) end
    Wait(30000)
    while true do
        local ok, err = pcall(runObligations)
        if not ok then RM.Log('ERROR', 'Pflichten-Pruefung fehlgeschlagen: %s', tostring(err)) end
        Wait(Config.Obligations.CheckIntervalMinutes * 60000)
    end
end)
