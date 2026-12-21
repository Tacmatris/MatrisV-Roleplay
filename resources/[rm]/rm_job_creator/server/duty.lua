--[[
    rm_job_creator :: server/duty.lua
    Dienst (on/undercover/off), Dienst-Log, Zaehler-Sync, Job-Kassen, Gehalts-Mixer/Payroll, Eskalation.
]]

---------------------------------------------------------------------------
-- Zaehler (GlobalState nur bei Aenderung)
---------------------------------------------------------------------------
local lastCountsEnc

function JC.CountOnDuty(filterType, value, includeUndercover)
    local n = 0
    for _, P in pairs(JC.Players) do
        for jobKey, d in pairs(P.duty) do
            if includeUndercover or d.state == 'on' then
                local job = JC.Jobs[jobKey]
                if job and ((filterType == 'job' and jobKey == value) or (filterType == 'faction' and job.faction == value)) then
                    n = n + 1
                    break
                end
            end
        end
    end
    return n
end

function JC.PublishCounts()
    local jobs, factions = {}, {}
    for _, P in pairs(JC.Players) do
        local countedFactions = {}
        for jobKey, d in pairs(P.duty) do
            if d.state == 'on' then
                local job = JC.Jobs[jobKey]
                jobs[jobKey] = (jobs[jobKey] or 0) + 1
                if job and not countedFactions[job.faction] then
                    countedFactions[job.faction] = true
                    factions[job.faction] = (factions[job.faction] or 0) + 1
                end
            end
        end
    end
    local state = { jobs = jobs, factions = factions }
    local enc = RM.CanonicalJSON(state)
    if enc ~= lastCountsEnc then
        lastCountsEnc = enc
        GlobalState.rm_duty = state
    end
end

---------------------------------------------------------------------------
-- Dienst
---------------------------------------------------------------------------
local function startLog(P, jobKey, state)
    return MySQL.insert.await('INSERT INTO rm_job_duty_log (cid, job_key, state) VALUES (?, ?, ?)', { P.cid, jobKey, state })
end

function JC.EndDuty(src, jobKey, silent)
    local P = JC.Players[src]
    if not P then return end
    local d = P.duty[jobKey]
    if not d then return end
    P.duty[jobKey] = nil
    if d.logId then
        MySQL.update('UPDATE rm_job_duty_log SET ended_at = NOW(), minutes = TIMESTAMPDIFF(MINUTE, started_at, NOW()) WHERE id = ?', { d.logId })
    end
    if not silent then
        JC.PublishPlayer(src)
        JC.PublishCounts()
        TriggerEvent('rm_job_creator:dutyChanged', src, jobKey, 'off')
    end
end

--- state: 'on' | 'undercover' | 'off'. force = Server/Modul ohne Zonen-/Cooldown-Pruefung
function JC.SetDuty(src, jobKey, state, force)
    local P = JC.Players[src]
    if not P then return false, 'not_loaded' end
    local m = P.memberships[jobKey]
    local job = JC.Jobs[jobKey]
    if not m or not job then return false, 'not_member' end
    if state == 'off' then
        if not P.duty[jobKey] then return false, 'not_on_duty' end
        JC.EndDuty(src, jobKey)
        return true
    end
    if state ~= 'on' and state ~= 'undercover' then return false, 'invalid_state' end
    if not job.active then return false, 'job_inactive' end
    if m.status == 'suspended' then return false, 'suspended' end
    if P.duty[jobKey] and P.duty[jobKey].state == state then return false, 'already_on_duty' end

    if not force then
        local okCd = RM.Cooldown(src, 'duty_toggle', Config.Duty.ToggleCooldownMs)
        if not okCd then return false, 'cooldown' end
        local coords = RM.GetCoords(src)
        if Config.Duty.DutyZoneCheck and #job.settings.dutyZones > 0 and not JC.InAnyZone(job.settings.dutyZones, coords) then
            RM.ResetCooldown(src, 'duty_toggle')
            return false, 'not_in_duty_zone'
        end
        local forbid = job.settings.dutyWeather and job.settings.dutyWeather.forbid or {}
        if #forbid > 0 then
            local wtype = RM.SafeExport('rm_core_bridge', 'GetWeather', 'SUNNY', src)
            if RM.Contains(forbid, wtype) then return false, 'weather_forbidden' end
        end
    end

    if state == 'undercover' then
        local uc = job.settings.undercover
        if not uc.enabled then return false, 'undercover_disabled' end
        if m.grade < uc.minGrade then return false, 'grade_too_low' end
        local okUc, reason = JC.Caps.Use(src, 'job.undercover', { job = jobKey })
        if not okUc then return false, reason end
        if #uc.zones > 0 and not JC.InAnyZone(uc.zones, RM.GetCoords(src)) then return false, 'outside_undercover_zone' end
    end

    -- Paralleldienst nur, wenn beide Jobs multiDuty erlauben und die Matrix 'allow' sagt
    for otherKey in pairs(P.duty) do
        if otherKey ~= jobKey then
            local other = JC.Jobs[otherKey]
            local parallel = job.settings.multiDuty and other and other.settings.multiDuty and JC.MatrixRule(jobKey, otherKey) == 'allow'
            if not parallel then JC.EndDuty(src, otherKey, true) end
        end
    end
    if P.duty[jobKey] then JC.EndDuty(src, jobKey, true) end

    local logId = startLog(P, jobKey, state)
    if not JC.Players[src] then return false, 'not_loaded' end
    P.duty[jobKey] = { state = state, since = os.time(), logId = logId, afkTicks = 0 }
    JC.PublishPlayer(src)
    JC.PublishCounts()
    TriggerEvent('rm_job_creator:dutyChanged', src, jobKey, state)
    RM.Audit(src, 'jobs', 'duty_' .. state, { job = jobKey }, state == 'undercover' and 1 or 0)
    return true
end

--- Haengende Dienst-Logs nach Absturz schliessen
function JC.CloseDanglingDutyLogs()
    MySQL.update.await('UPDATE rm_job_duty_log SET ended_at = NOW(), minutes = LEAST(TIMESTAMPDIFF(MINUTE, started_at, NOW()), 720) WHERE ended_at IS NULL')
end

---------------------------------------------------------------------------
-- Job-Kassen
---------------------------------------------------------------------------
local JLedger

function JC.InitAccounts()
    JLedger = RM.CreateBatchWriter('rm_job_ledger', { 'job_key', 'delta', 'balance_after', 'reason', 'actor_cid', 'resource' }, 5000, 250)
end

local function persistAccount(jobKey, a)
    a.seq = a.seq + 1
    MySQL.update('INSERT INTO rm_job_accounts (job_key, balance, seq) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE balance = IF(seq < VALUES(seq), VALUES(balance), balance), seq = GREATEST(seq, VALUES(seq))',
        { jobKey, a.balance, a.seq })
end

function JC.AddJobFunds(jobKey, amount, reason, actorCid)
    local a = JC.Accounts[jobKey]
    if not a or not JC.Jobs[jobKey] then return false, 'unknown_job' end
    amount = RM.V.Int(amount, 1, 100000000)
    if not amount then return false, 'invalid_amount' end
    a.balance = a.balance + amount
    persistAccount(jobKey, a)
    if JLedger then JLedger.Push({ jobKey, amount, a.balance, tostring(reason or ''):sub(1, 128), JC.NZ(actorCid), GetInvokingResource() or RM.Resource }) end
    return true, a.balance
end

function JC.RemoveJobFunds(jobKey, amount, reason, actorCid)
    local a = JC.Accounts[jobKey]
    if not a or not JC.Jobs[jobKey] then return false, 'unknown_job' end
    amount = RM.V.Int(amount, 1, 100000000)
    if not amount then return false, 'invalid_amount' end
    if a.balance < amount then return false, 'insufficient_funds' end
    a.balance = a.balance - amount
    persistAccount(jobKey, a)
    if JLedger then JLedger.Push({ jobKey, -amount, a.balance, tostring(reason or ''):sub(1, 128), JC.NZ(actorCid), GetInvokingResource() or RM.Resource }) end
    return true, a.balance
end

function JC.GetJobFunds(jobKey)
    local a = JC.Accounts[jobKey]
    return a and a.balance or 0
end

--- Leitung: Ein-/Auszahlung zwischen eigenem Bargeld und Job-Kasse
function JC.BossFunds(src, jobKey, direction, amount, signoffToken)
    local P = JC.Players[src]
    if not P then return false, 'not_loaded' end
    amount = RM.V.Int(amount, 1, 100000000)
    if not amount then return false, 'invalid_amount' end
    if direction == 'deposit' then
        local ok, reason = JC.EvaluateManagement(src, jobKey, 'job.funds_deposit', { amount = amount })
        if not ok then return false, reason end
        local okM = RM.Bridge.RemoveMoney(src, amount, 'cash', 'job_deposit:' .. jobKey)
        if not okM then return false, 'insufficient_funds' end
        JC.AddJobFunds(jobKey, amount, 'deposit', P.cid)
        return true
    elseif direction == 'withdraw' then
        local ok, reason = JC.EvaluateManagement(src, jobKey, 'job.funds_withdraw', { amount = amount, signoffToken = signoffToken })
        if not ok then return false, reason end
        local okR, err = JC.RemoveJobFunds(jobKey, amount, 'withdraw', P.cid)
        if not okR then return false, err end
        local okM = RM.Bridge.AddMoney(src, amount, 'cash', 'job_withdraw:' .. jobKey)
        if not okM then
            JC.AddJobFunds(jobKey, amount, 'refund_withdraw', P.cid)
            return false, 'payout_failed'
        end
        RM.Audit(src, 'jobs', 'funds_withdraw', { job = jobKey, amount = amount }, 1)
        return true
    end
    return false, 'invalid_direction'
end

---------------------------------------------------------------------------
-- Gehalts-Mixer / Payroll
---------------------------------------------------------------------------
local function takeFromSource(source, jobKey, amount)
    if source == 'job_account' then
        return JC.RemoveJobFunds(jobKey, amount, 'payroll')
    elseif source == 'mint' then
        return Config.Payroll.MintSourceAllowed, 'mint_disabled'
    elseif source:sub(1, 9) == 'treasury:' then
        return RM.Bridge.RemoveCityTreasury(source:sub(10), amount, 'payroll:' .. jobKey)
    end
    return false, 'unknown_source'
end

local function refundSource(source, jobKey, amount)
    if source == 'job_account' then JC.AddJobFunds(jobKey, amount, 'payroll_refund')
    elseif source:sub(1, 9) == 'treasury:' then RM.Bridge.AddCityTreasury(source:sub(10), amount, 'payroll_refund:' .. jobKey) end
end

local underfundedFlagged = {}

function JC.PaySalary(src, P, job, amount)
    local mix = job.settings.salaryMix
    if not mix or #mix == 0 then mix = { { source = 'job_account', share = 100 } } end
    local paid, taken, failed = 0, {}, {}
    local remaining = amount
    for i, part in ipairs(mix) do
        local portion = (i == #mix) and remaining or math.floor(amount * part.share / 100)
        remaining = remaining - portion
        if portion > 0 then
            local ok = takeFromSource(part.source, job.key, portion)
            if ok then
                paid = paid + portion
                taken[#taken + 1] = { source = part.source, amount = portion }
            else
                failed[#failed + 1] = part.source
            end
        end
    end
    if paid > 0 then
        -- Lohnsteuer (rm_government) einbehalten; Auszahlung aufs Girokonto (rm_banking), sonst bar
        local tax = math.tointeger(tonumber(RM.SafeExport('rm_government', 'WithholdIncomeTax', 0, src, job.key, paid))) or 0
        if tax < 0 or tax >= paid then tax = 0 end
        local net = paid - tax
        local where = 'bar'
        local okPay = false
        if RM.SafeExport('rm_banking', 'PaySalary', false, src, net, 'Lohn ' .. job.label) == true then
            okPay, where = true, 'aufs Konto'
        else
            okPay = RM.Bridge.AddMoney(src, net, 'cash', 'payroll:' .. job.key)
        end
        if not okPay then
            for _, t in ipairs(taken) do refundSource(t.source, job.key, t.amount) end
            return 0
        end
        if tax > 0 and not RM.SafeExport('rm_government', 'BookTax', false, 'state', 'income', tax, 'payroll:' .. job.key) then
            -- Verwaltung nicht erreichbar: Steuer nicht vernichten, sondern auszahlen
            RM.Bridge.AddMoney(src, tax, 'cash', 'payroll_tax_refund:' .. job.key)
            net, tax = paid, 0
        end
        RM.Notify(src, ('Lohn (%s): %s %s%s'):format(job.label, RM.FormatMoney(net), where,
            tax > 0 and (' (Lohnsteuer %s)'):format(RM.FormatMoney(tax)) or ''), 'success', 4000)
    end
    if #failed > 0 then
        local key = job.key .. ':' .. os.date('!%Y%m%d%H')
        if not underfundedFlagged[key] then
            underfundedFlagged[key] = true
            JC.AddAuditFlag('job', job.key, 'payroll_underfunded', { sources = failed }, 1)
        end
    end
    return paid
end

CreateThread(function()
    while true do
        Wait(Config.Payroll.IntervalMinutes * 60000)
        if JC.Ready then
            for src, P in pairs(JC.Players) do
                for jobKey, d in pairs(P.duty) do
                    local job = JC.Jobs[jobKey]
                    local m = P.memberships[jobKey]
                    if job and m then
                        local c = RM.GetCoords(src)
                        if d.lastPos and c and #(c - d.lastPos) < Config.Payroll.AfkDistance then
                            d.afkTicks = (d.afkTicks or 0) + 1
                        else
                            d.afkTicks = 0
                        end
                        d.lastPos = c
                        if d.afkTicks >= Config.Payroll.AfkTicks then
                            if d.afkTicks == Config.Payroll.AfkTicks then
                                JC.AddAuditFlag(P.cid, jobKey, 'afk_on_duty', { minutes = d.afkTicks * Config.Payroll.IntervalMinutes }, 1)
                                RM.Notify(src, 'Kein Lohn: Du scheinst im Dienst abwesend zu sein.', 'warning')
                            end
                        else
                            local g = JC.GetGrade(jobKey, m.grade)
                            local factor = JC.IsProbation(m) and job.settings.probationSalaryFactor or 1.0
                            local amount = math.floor((g and g.salary or 0) * Config.Payroll.IntervalMinutes / 60 * factor)
                            if amount > 0 then JC.PaySalary(src, P, job, amount) end
                        end
                    end
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Eskalation
---------------------------------------------------------------------------
local function publishEscalation()
    local out = {}
    for jobKey, e in pairs(JC.Escalation) do
        if e.level and e.level > 0 then out[jobKey] = e.level end
    end
    GlobalState.rm_escalation = out
end
JC.PublishEscalation = publishEscalation

local function levelDef(job, level)
    for _, lv in ipairs(job.settings.escalation.levels or {}) do
        if lv.level == level then return lv end
    end
    return nil
end

function JC.SetEscalation(src, jobKey, level, signoffToken)
    local job = JC.Jobs[jobKey]
    if not job then return false, 'unknown_job' end
    level = RM.V.Int(level, 0, 5)
    if not level then return false, 'invalid_level' end
    if level > 0 and not levelDef(job, level) then return false, 'level_not_defined' end
    local ok, reason = JC.Caps.Use(src, 'job.set_escalation', { job = jobKey, level = level, signoffToken = signoffToken })
    if not ok then return false, reason end
    local P = JC.Players[src]
    JC.Escalation[jobKey] = { level = level, setAt = os.time(), setBy = P and P.cid }
    JC.SaveKV('escalation', JC.Escalation)
    publishEscalation()
    TriggerEvent('rm_job_creator:escalationChanged', jobKey, level)
    local lv = levelDef(job, level)
    for osrc, OP in pairs(JC.Players) do
        if OP.duty[jobKey] then
            RM.Notify(osrc, ('Eskalationsstufe %s: %s'):format(job.label, lv and lv.label or 'Normal'), level > 0 and 'warning' or 'info', 8000)
        end
    end
    return true
end

function JC.GetEscalationEquipment(jobKey)
    local job = JC.Jobs[jobKey]
    if not job then return {} end
    local current, out = JC.GetEscalation(jobKey), {}
    for _, lv in ipairs(job.settings.escalation.levels or {}) do
        if lv.level <= current then
            for _, item in ipairs(lv.equipment or {}) do
                if not RM.Contains(out, item) then out[#out + 1] = item end
            end
        end
    end
    return out
end

CreateThread(function()
    while true do
        Wait(60000)
        local changed = false
        for jobKey, e in pairs(JC.Escalation) do
            local job = JC.Jobs[jobKey]
            local decay = job and job.settings.escalation.decayMinutes or 0
            if e.level and e.level > 0 and decay > 0 and os.time() - (e.setAt or 0) >= decay * 60 then
                e.level, e.setAt = 0, os.time()
                changed = true
                TriggerEvent('rm_job_creator:escalationChanged', jobKey, 0)
            end
        end
        if changed then
            JC.SaveKV('escalation', JC.Escalation)
            publishEscalation()
        end
    end
end)

---------------------------------------------------------------------------
-- Fahrzeug-/Tier-Pools
---------------------------------------------------------------------------
function JC.GetPool(src, poolType, includeOffDuty)
    local P = JC.Players[src]
    local out = {}
    if not P then return out end
    for jobKey, m in pairs(P.memberships) do
        local job = JC.Jobs[jobKey]
        if job and job.active and m.status ~= 'suspended' and (includeOffDuty or P.duty[jobKey]) then
            for _, p in ipairs(job.pools) do
                if (not poolType or p.type == poolType) and m.grade >= p.minGrade then
                    out[#out + 1] = { job = jobKey, type = p.type, model = p.model, label = p.label, maxOut = p.maxOut }
                end
            end
        end
    end
    return out
end
