--[[
    rm_job_creator :: server/api.lua
    Exports (Single Source of Truth fuer alle Module), NUI-Callbacks (Spieler, Leitung, Admin), Events, Start.
]]

local ADMIN = Config.AdminAce

local function isAdmin(src) return RM.IsAdmin(src, ADMIN) end
local function actorName(src)
    local P = JC.Players[src]
    return P and P.cid or ('src:' .. tostring(src))
end

---------------------------------------------------------------------------
-- EXPORTS
---------------------------------------------------------------------------
JC.Export('IsReady', function() return JC.Ready end)

JC.Export('RegisterCapability', function(name, meta)
    local key = RM.V.Key(name, 64)
    if not key or type(meta) ~= 'table' then return false end
    JC.CapRegistry[key] = {
        label = RM.V.Text(meta.label, 80) or key, category = RM.V.Key(meta.category, 32) or 'custom',
        risk = RM.V.Enum(meta.risk, { 'low', 'medium', 'high', 'critical' }) or 'medium',
        immunity = ImmunityTypes[meta.immunity] and meta.immunity or nil, economic = meta.economic == true,
        params = JC.SanitizeValue(meta.params or {}), module = GetInvokingResource(),
    }
    return true
end)
JC.Export('GetCapabilities', function() return RM.DeepCopy(JC.CapRegistry) end)

JC.Export('HasJobCapability', function(src, cap, ctx) return JC.Caps.Has(tonumber(src), cap, ctx) end)
JC.Export('UseCapability', function(src, cap, ctx) return JC.Caps.Use(tonumber(src), cap, ctx) end)
JC.Export('GetActiveJob', function(src) return JC.PublicJobInfo(tonumber(src)) end)
JC.Export('GetRealJob', function(src) return JC.JobInfo(tonumber(src)) end)
JC.Export('GetPublicJob', function(src) return JC.PublicJobInfo(tonumber(src)) end)
JC.Export('GetMemberships', function(src)
    local P = JC.Players[tonumber(src)]
    local out = {}
    if P then for k in pairs(P.memberships) do out[#out + 1] = JC.JobInfo(P.src, k) end end
    return out
end)
JC.Export('IsMember', function(src, jobKey)
    local P = JC.Players[tonumber(src)]
    return P ~= nil and P.memberships[jobKey] ~= nil
end)
JC.Export('IsOnDuty', function(src, jobOrFaction)
    local P = JC.Players[tonumber(src)]
    if not P then return false end
    for jobKey in pairs(P.duty) do
        if not jobOrFaction or jobKey == jobOrFaction or (JC.Jobs[jobKey] and JC.Jobs[jobKey].faction == jobOrFaction) then return true end
    end
    return false
end)
JC.Export('IsUndercover', function(src)
    local P = JC.Players[tonumber(src)]
    if not P then return false end
    for _, d in pairs(P.duty) do if d.state == 'undercover' then return true end end
    return false
end)
JC.Export('SetDuty', function(src, jobKey, state) return JC.SetDuty(tonumber(src), jobKey, state, true) end)
JC.Export('GetOnDutyCount', function(jobOrFaction, includeUndercover)
    if JC.Jobs[jobOrFaction] then return JC.CountOnDuty('job', jobOrFaction, includeUndercover) end
    return JC.CountOnDuty('faction', jobOrFaction, includeUndercover)
end)
JC.Export('GetOnDutyPlayers', function(jobOrFaction, includeUndercover)
    local out = {}
    for src, P in pairs(JC.Players) do
        for jobKey, d in pairs(P.duty) do
            local job = JC.Jobs[jobKey]
            if (includeUndercover or d.state == 'on') and job and (jobKey == jobOrFaction or job.faction == jobOrFaction or not jobOrFaction) then
                out[#out + 1] = { source = src, cid = P.cid, job = jobKey, grade = P.memberships[jobKey] and P.memberships[jobKey].grade or 0 }
                break
            end
        end
    end
    return out
end)
JC.Export('AdminSetJob', function(target, jobKey, grade, invoker) return JC.AdminSetJob(target, jobKey, grade, invoker or GetInvokingResource()) end)
JC.Export('RemoveMember', function(cid, jobKey, reason) return JC.RemoveMember(tostring(cid), jobKey, reason or GetInvokingResource()) end)
JC.Export('GetSearchLevel', function(src, ctx) return JC.Caps.GetSearchLevel(tonumber(src), ctx) end)
JC.Export('GetImmunities', function(src) return JC.GetImmunities(tonumber(src)) end)
JC.Export('HasImmunity', function(targetSrc, immunityType, actorSrc) return JC.HasImmunity(tonumber(targetSrc), immunityType, tonumber(actorSrc)) end)
JC.Export('RequestSignoff', function(src, cap, payload, eventName, ctx) return JC.Signoff.Request(tonumber(src), cap, payload, eventName, ctx) end)
JC.Export('GetPool', function(src, poolType, includeOffDuty) return JC.GetPool(tonumber(src), poolType, includeOffDuty) end)
JC.Export('CheckActivityRule', function(activity, participants) return JC.CheckActivityRule(activity, participants) end)
JC.Export('ReportContractProgress', function(jobKey, item, qty, src) return JC.ReportContractProgress(jobKey, item, qty, src) end)
JC.Export('GetOpenContracts', function(jobKey) return JC.GetOpenContracts(jobKey) end)
JC.Export('DeliverToContract', function(contractId, supplierJob, qty, src) return JC.DeliverToContract(contractId, supplierJob, qty, src) end)
JC.Export('AddJobFunds', function(jobKey, amount, reason) return JC.AddJobFunds(jobKey, amount, reason or GetInvokingResource()) end)
JC.Export('RemoveJobFunds', function(jobKey, amount, reason) return JC.RemoveJobFunds(jobKey, amount, reason or GetInvokingResource()) end)
JC.Export('GetJobFunds', function(jobKey) return JC.GetJobFunds(jobKey) end)
--- kind: 'set_tax' | 'price_cap' | ... oder voller Capability-Name. value: Prozent oder Cent
JC.Export('CheckEconomicIntervention', function(src, kind, value, ctx)
    local cap = (type(kind) == 'string' and kind:find('%.')) and kind or ('economy.' .. tostring(kind))
    local meta = JC.CapRegistry[cap]
    if not meta or not meta.economic then return false, 'not_economic' end
    ctx = type(ctx) == 'table' and ctx or {}
    local params = meta.params or {}
    if params.max_percent then ctx.percent = tonumber(value) else ctx.amount = RM.V.Int(value, 0) end
    return JC.Caps.Use(tonumber(src), cap, ctx)
end)
JC.Export('AddAuditFlag', function(cid, jobKey, flag, details, severity) return JC.AddAuditFlag(cid, jobKey, flag, details, severity) end)
JC.Export('GetEscalation', function(jobKey) return JC.GetEscalation(jobKey) end)
JC.Export('GetEscalationEquipment', function(jobKey) return JC.GetEscalationEquipment(jobKey) end)
JC.Export('StartSkillCheck', function(src, difficulty) return JC.SkillCheck.Run(tonumber(src), difficulty) end)
JC.Export('GetJobDefinition', function(jobKey) return JC.Jobs[jobKey] and RM.DeepCopy(JC.Jobs[jobKey]) or nil end)
JC.Export('GetJobs', function()
    local out = {}
    for k, j in pairs(JC.Jobs) do out[k] = { key = k, label = j.label, faction = j.faction, department = j.department, active = j.active } end
    return out
end)
JC.Export('ZoneContains', function(zoneKey, coords) return JC.ZoneContains(zoneKey, coords) end)

---------------------------------------------------------------------------
-- Spieler-Callbacks
---------------------------------------------------------------------------
local function myJobsPayload(src)
    local P = JC.Players[src]
    if not P then return nil end
    local list = {}
    for jobKey, m in pairs(P.memberships) do
        local job = JC.Jobs[jobKey]
        local info = JC.JobInfo(src, jobKey)
        info.description = job.description
        info.probationUntil = m.probationUntil
        info.noticeUntil = m.noticeUntil
        info.isPrimary = m.isPrimary
        info.undercoverAvailable = job.settings.undercover.enabled and m.grade >= job.settings.undercover.minGrade
            and JC.GetGradeCaps(jobKey, m.grade)['job.undercover'] ~= nil
        info.escalation = JC.GetEscalation(jobKey)
        local caps = {}
        for cap in pairs(JC.GetGradeCaps(jobKey, m.grade)) do caps[#caps + 1] = { key = cap, label = (JC.CapRegistry[cap] or {}).label or cap } end
        table.sort(caps, function(a, b) return a.key < b.key end)
        info.capabilities = caps
        local isBossUi = false
        for _, c in ipairs({ 'job.hire', 'job.fire', 'job.promote', 'job.view_members', 'job.funds_view', 'job.audit_view' }) do
            if JC.GetGradeCaps(jobKey, m.grade)[c] then isBossUi = true break end
        end
        info.canManage = isBossUi
        list[#list + 1] = info
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    local delegations = {}
    for id, d in pairs(JC.Delegations) do
        if d.toCid == P.cid then
            delegations[#delegations + 1] = { id = id, capability = d.capability, label = (JC.CapRegistry[d.capability] or {}).label, expiresIn = d.expiresAt - os.time(), job = d.jobKey }
        end
    end
    return { name = P.name, jobs = list, delegations = delegations, signoffs = JC.Signoff.ListFor(src), isAdmin = isAdmin(src) }
end

RM.RegisterCallback('rm_job_creator:myJobs', function(src)
    return true, myJobsPayload(src)
end, { rate = 10, window = 5000 })

RM.RegisterCallback('rm_job_creator:setDuty', function(src, jobKey, state)
    jobKey = RM.V.Key(jobKey, 48)
    state = RM.V.Enum(state, { 'on', 'off', 'undercover' })
    if not jobKey or not state then return false, 'invalid_input' end
    local ok, reason = JC.SetDuty(src, jobKey, state, false)
    if not ok then return false, reason end
    return true, myJobsPayload(src)
end, { rate = 4, window = 5000 })

RM.RegisterCallback('rm_job_creator:toggleDuty', function(src)
    local P = JC.Players[src]
    if not P then return false, 'not_loaded' end
    for jobKey in pairs(P.duty) do
        JC.SetDuty(src, jobKey, 'off')
        return true, 'off'
    end
    local key = JC.PrimaryJobKey(P)
    if not key then return false, 'no_job' end
    local ok, reason = JC.SetDuty(src, key, 'on', false)
    if not ok then return false, reason end
    return true, 'on'
end, { rate = 3, window = 5000 })

RM.RegisterCallback('rm_job_creator:resign', function(src, jobKey)
    jobKey = RM.V.Key(jobKey, 48)
    if not jobKey then return false, 'invalid_input' end
    local ok, mode = JC.Resign(src, jobKey)
    if not ok then return false, mode end
    return true, { mode = mode, data = myJobsPayload(src) }
end, { rate = 2, window = 10000 })

RM.RegisterCallback('rm_job_creator:setPrimary', function(src, jobKey)
    local ok, reason = JC.SetPrimary(src, RM.V.Key(jobKey, 48))
    if not ok then return false, reason end
    return true, myJobsPayload(src)
end, { rate = 3, window = 5000 })

RM.RegisterCallback('rm_job_creator:signoffList', function(src)
    return true, JC.Signoff.ListFor(src)
end, { rate = 10, window = 5000 })

RM.RegisterCallback('rm_job_creator:signoffDecide', function(src, id, approve, reason)
    id = RM.V.Str(id, 32, '^[%x]+$')
    if not id or type(approve) ~= 'boolean' then return false, 'invalid_input' end
    local ok, why = JC.Signoff.Decide(src, id, approve, RM.V.Text(reason, 200))
    if not ok then return false, why end
    return true, JC.Signoff.ListFor(src)
end, { rate = 5, window = 5000 })

---------------------------------------------------------------------------
-- Leitungs-Callbacks
---------------------------------------------------------------------------
local function hasAnyGrant(src, jobKey, caps)
    local out = {}
    for _, c in ipairs(caps) do
        local ok = JC.Caps.Has(src, c, { job = jobKey }, { ignoreSignoff = true, ignoreZones = true })
        if ok then out[c] = true end
    end
    return out
end

local BOSS_CAPS = { 'job.hire', 'job.fire', 'job.fire_immediate', 'job.promote', 'job.promote_override', 'job.set_mentor', 'job.view_members',
    'job.funds_view', 'job.funds_deposit', 'job.funds_withdraw', 'job.manage_contracts', 'job.set_escalation', 'job.audit_view' }

RM.RegisterCallback('rm_job_creator:bossData', function(src, jobKey)
    jobKey = RM.V.Key(jobKey, 48)
    local job = jobKey and JC.Jobs[jobKey]
    if not job then return false, 'unknown_job' end
    local perms = hasAnyGrant(src, jobKey, BOSS_CAPS)
    local deptOk = false
    if not next(perms) then
        local dept = job.department and JC.Departments[job.department]
        if dept and dept.headJob and JC.Caps.Has(src, 'dept.manage', { job = dept.headJob }) then
            deptOk = true
            for _, c in ipairs(BOSS_CAPS) do perms[c] = true end
        end
    end
    if not next(perms) and not isAdmin(src) then return false, 'no_permission' end
    local data = { job = { key = jobKey, label = job.label, grades = {}, maxMembers = job.maxMembers, noticeDays = job.noticeDays,
        probationDays = job.probationDays, escalationLevels = job.settings.escalation.levels, mentor = job.settings.mentor },
        perms = perms, viaDepartment = deptOk, myGrade = JC.ActorGrade(src, jobKey), escalation = JC.GetEscalation(jobKey) }
    for _, g in ipairs(job.grades) do data.job.grades[#data.job.grades + 1] = { grade = g.grade, label = g.label, salary = g.salary, boss = g.boss } end
    if perms['job.view_members'] or perms['job.hire'] or perms['job.fire'] or perms['job.promote'] then
        local rows = MySQL.query.await(JC.MEMBER_SELECT .. ' WHERE job_key = ? ORDER BY grade DESC, char_name ASC', { jobKey }) or {}
        data.members = {}
        for _, r in ipairs(rows) do
            local m = JC.RowToMember(r)
            local osrc = JC.CidToSrc[r.cid]
            local duty = osrc and JC.Players[osrc] and JC.Players[osrc].duty[jobKey]
            data.members[#data.members + 1] = { cid = r.cid, name = m.name or r.cid, grade = m.grade, status = m.status,
                probation = JC.IsProbation(m), noticeUntil = m.noticeUntil, mentorCid = m.mentorCid, online = osrc ~= nil,
                onDuty = duty ~= nil and duty.state == 'on', hiredAt = m.hiredAt, gradeSince = m.gradeSince }
        end
        data.dutyWeek = {}
        for _, d in ipairs(MySQL.query.await([[SELECT cid, SUM(minutes) AS total FROM rm_job_duty_log WHERE job_key = ?
            AND started_at >= FROM_UNIXTIME(?) GROUP BY cid]], { jobKey, JC.WeekStart(os.time()) }) or {}) do
            data.dutyWeek[d.cid] = tonumber(d.total) or 0
        end
        data.quota = job.settings.dutyQuota
    end
    if perms['job.funds_view'] then data.funds = JC.GetJobFunds(jobKey) end
    if perms['job.manage_contracts'] then
        data.contracts = MySQL.query.await([[SELECT id, job_key, client_job, title, item, quantity, delivered, reward, penalty, status,
            UNIX_TIMESTAMP(due_at) AS due FROM rm_job_contracts WHERE (job_key = ? OR client_job = ?) AND status = 'open' ORDER BY due_at]], { jobKey, jobKey }) or {}
        data.jobsList = {}
        for k, j in pairs(JC.Jobs) do if k ~= jobKey then data.jobsList[#data.jobsList + 1] = { key = k, label = j.label } end end
    end
    if perms['job.audit_view'] then
        data.flags = MySQL.query.await([[SELECT id, cid, flag, details, severity, UNIX_TIMESTAMP(created_at) AS ts FROM rm_job_audit_flags
            WHERE job_key = ? AND resolved = 0 ORDER BY created_at DESC LIMIT 100]], { jobKey }) or {}
    end
    local P = JC.Players[src]
    data.delegations = {}
    data.delegable = {}
    if P then
        for id, d in pairs(JC.Delegations) do
            if d.fromCid == P.cid and d.jobKey == jobKey then
                data.delegations[#data.delegations + 1] = { id = id, capability = d.capability, toCid = d.toCid, expiresIn = d.expiresAt - os.time() }
            end
        end
        local m = P.memberships[jobKey]
        if m then
            for cap, params in pairs(JC.GetGradeCaps(jobKey, m.grade)) do
                if params.delegable then data.delegable[#data.delegable + 1] = { key = cap, label = (JC.CapRegistry[cap] or {}).label or cap } end
            end
        end
    end
    return true, data
end, { rate = 6, window = 5000 })

local function bossAction(name, fn, opts)
    RM.RegisterCallback('rm_job_creator:' .. name, function(src, ...)
        local ok, a, b = fn(src, ...)
        if not ok then return false, a, b end
        return true, a
    end, opts or { rate = 4, window = 5000 })
end

bossAction('bossHire', function(src, jobKey, targetSid, grade)
    jobKey, targetSid = RM.V.Key(jobKey, 48), RM.V.ServerId(targetSid)
    if not jobKey or not targetSid then return false, 'invalid_input' end
    return JC.Hire(src, jobKey, targetSid, grade)
end, { rate = 2, window = 10000 })

bossAction('bossFire', function(src, jobKey, cid, immediate)
    jobKey, cid = RM.V.Key(jobKey, 48), RM.V.Str(cid, 64)
    if not jobKey or not cid then return false, 'invalid_input' end
    return JC.Fire(src, jobKey, cid, immediate == true)
end)

bossAction('bossReinstate', function(src, jobKey, cid)
    jobKey, cid = RM.V.Key(jobKey, 48), RM.V.Str(cid, 64)
    if not jobKey or not cid then return false, 'invalid_input' end
    return JC.Reinstate(src, jobKey, cid)
end)

bossAction('bossSetGrade', function(src, jobKey, cid, grade)
    jobKey, cid = RM.V.Key(jobKey, 48), RM.V.Str(cid, 64)
    if not jobKey or not cid then return false, 'invalid_input' end
    return JC.SetGrade(src, jobKey, cid, grade)
end)

bossAction('bossSetMentor', function(src, jobKey, cid, mentorCid)
    jobKey, cid = RM.V.Key(jobKey, 48), RM.V.Str(cid, 64)
    if not jobKey or not cid then return false, 'invalid_input' end
    return JC.SetMentor(src, jobKey, cid, RM.V.Str(mentorCid, 64))
end)

bossAction('bossFunds', function(src, jobKey, direction, amount)
    jobKey = RM.V.Key(jobKey, 48)
    if not jobKey then return false, 'invalid_input' end
    return JC.BossFunds(src, jobKey, RM.V.Enum(direction, { 'deposit', 'withdraw' }), amount)
end)

bossAction('delegate', function(src, jobKey, targetSid, cap, minutes)
    jobKey, targetSid, cap = RM.V.Key(jobKey, 48), RM.V.ServerId(targetSid), RM.V.Key(cap, 64)
    if not jobKey or not targetSid or not cap then return false, 'invalid_input' end
    return JC.Caps.Delegate(src, jobKey, targetSid, cap, minutes)
end, { rate = 3, window = 10000 })

bossAction('revokeDelegation', function(src, id)
    id = RM.V.Int(id, 1)
    local d = id and JC.Delegations[id]
    local P = JC.Players[src]
    if not d or not P then return false, 'unknown_delegation' end
    if d.fromCid ~= P.cid and not isAdmin(src) then return false, 'no_permission' end
    return JC.Caps.Revoke(id, 'revoked_by_delegator')
end)

bossAction('setEscalation', function(src, jobKey, level)
    jobKey = RM.V.Key(jobKey, 48)
    if not jobKey then return false, 'invalid_input' end
    return JC.SetEscalation(src, jobKey, level)
end)

bossAction('contractCreate', function(src, jobKey, data)
    jobKey = RM.V.Key(jobKey, 48)
    if not jobKey then return false, 'invalid_input' end
    return JC.CreateContract(src, jobKey, data)
end, { rate = 2, window = 10000 })

bossAction('contractCancel', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    return JC.CancelContract(src, id)
end)

bossAction('resolveFlag', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    return JC.ResolveFlag(src, id)
end)

--- Freigabe-Anfrage aus der UI (Kassen-Entnahme, Eskalation). Aktion wird nach Genehmigung serverseitig ausgefuehrt.
bossAction('requestSignoff', function(src, action, jobKey, value)
    jobKey = RM.V.Key(jobKey, 48)
    if not jobKey or not JC.Jobs[jobKey] then return false, 'invalid_input' end
    if action == 'funds_withdraw' then
        local amount = RM.V.Int(value, 1, 100000000)
        if not amount then return false, 'invalid_amount' end
        return JC.Signoff.Request(src, 'job.funds_withdraw', { action = action, job = jobKey, amount = amount,
            summary = ('Kassen-Entnahme %s: %s'):format(JC.Jobs[jobKey].label, RM.FormatMoney(amount)) }, 'rm_job_creator:internalSignoff', { job = jobKey, amount = amount })
    elseif action == 'escalation' then
        local level = RM.V.Int(value, 0, 5)
        if not level then return false, 'invalid_level' end
        return JC.Signoff.Request(src, 'job.set_escalation', { action = action, job = jobKey, level = level,
            summary = ('Eskalation %s auf Stufe %d'):format(JC.Jobs[jobKey].label, level) }, 'rm_job_creator:internalSignoff', { job = jobKey, level = level })
    end
    return false, 'invalid_action'
end, { rate = 2, window = 10000 })

AddEventHandler('rm_job_creator:internalSignoff', function(_, rsrc, payload, token, status)
    if status ~= 'approved' or not rsrc or type(payload) ~= 'table' then return end
    local ok, reason
    if payload.action == 'funds_withdraw' then
        ok, reason = JC.BossFunds(rsrc, payload.job, 'withdraw', payload.amount, token)
    elseif payload.action == 'escalation' then
        ok, reason = JC.SetEscalation(rsrc, payload.job, payload.level, token)
    end
    RM.Notify(rsrc, ok and 'Freigegebene Aktion ausgefuehrt.' or ('Aktion fehlgeschlagen: ' .. tostring(reason)), ok and 'success' or 'error')
end)

---------------------------------------------------------------------------
-- Admin-Callbacks
---------------------------------------------------------------------------
local function adminCb(name, fn, opts)
    opts = opts or {}
    opts.admin = ADMIN
    opts.rate = opts.rate or 15
    opts.window = opts.window or 10000
    RM.RegisterCallback('rm_job_creator:' .. name, fn, opts)
end

adminCb('adminList', function()
    local jobs = {}
    for k, j in pairs(JC.Jobs) do
        jobs[#jobs + 1] = { key = k, label = j.label, faction = j.faction, department = j.department, active = j.active, version = j.version, grades = #j.grades }
    end
    table.sort(jobs, function(a, b) return a.label < b.label end)
    local presets = {}
    for k, p in pairs(Presets) do presets[#presets + 1] = { key = k, label = p._label or p.label, template = p._template == true } end
    table.sort(presets, function(a, b) return a.label < b.label end)
    local matrix = {}
    for pk, rule in pairs(JC.Matrix) do
        local a, b = pk:match('^(.-)|(.-)$')
        matrix[#matrix + 1] = { a = a, b = b, rule = rule }
    end
    local activity = {}
    for _, r in pairs(JC.Activity) do activity[#activity + 1] = r end
    local zones, depts = {}, {}
    for _, z in pairs(JC.Zones) do zones[#zones + 1] = z end
    for _, d in pairs(JC.Departments) do depts[#depts + 1] = d end
    table.sort(zones, function(a, b) return a.key < b.key end)
    table.sort(depts, function(a, b) return a.key < b.key end)
    local regions = {}
    for _, r in ipairs(RM.SafeExport('rm_core_bridge', 'GetRegions', {}) or {}) do regions[#regions + 1] = { key = 'region:' .. r.key, label = r.label } end
    return true, {
        jobs = jobs, presets = presets, matrix = matrix, activity = activity, zones = zones, regions = regions, departments = depts,
        capabilities = JC.CapRegistry, commonParams = CapabilityCommonParams, factions = Factions, immunity = ImmunityTypes,
        searchLevels = SearchLevels, cities = RM.SafeExport('rm_core_bridge', 'GetCities', {}), skillDifficulties = RM.Keys(Config.SkillCheck.Difficulty),
    }
end)

adminCb('adminGetJob', function(_, jobKey)
    local def = JC.Jobs[RM.V.Key(jobKey, 48) or '']
    if not def then return false, 'unknown_job' end
    return true, { def = def, versions = JC.ListVersions(def.key), conflicts = JC.CheckConflicts(def), funds = JC.GetJobFunds(def.key),
        memberCount = JC.CountMembers(def.key) }
end)

adminCb('adminCheck', function(_, draft)
    local def, err = JC.NormalizeJob(draft)
    if not def then return true, { { level = 'error', code = 'invalid', message = err } } end
    return true, JC.CheckConflicts(def, { checkMembers = true })
end, { rate = 30, window = 10000 })

adminCb('adminCheckAll', function() return true, JC.CheckAll() end)

adminCb('adminSaveJob', function(src, draft, comment)
    local def, err = JC.NormalizeJob(draft)
    if not def then return false, err end
    local conflicts = JC.CheckConflicts(def, { checkMembers = true })
    if JC.HasErrors(conflicts) then return false, 'conflicts', conflicts end
    local ok, version = JC.SaveJob(def, actorName(src), RM.V.Text(comment, 200) or 'Admin-UI')
    if not ok then return false, version end
    JC.Caps.RevalidateDelegations(nil, def.key, nil)
    for osrc, P in pairs(JC.Players) do
        if P.memberships[def.key] then JC.PublishPlayer(osrc) end
    end
    RM.Audit(src, 'admin', 'job_saved', { job = def.key, version = version }, 1)
    return true, { version = version, conflicts = conflicts }
end, { rate = 6, window = 10000 })

adminCb('adminDeleteJob', function(src, jobKey, confirmKey)
    jobKey = RM.V.Key(jobKey, 48)
    if not jobKey or not JC.Jobs[jobKey] then return false, 'unknown_job' end
    if confirmKey ~= jobKey then return false, 'confirm_mismatch' end
    for osrc, P in pairs(JC.Players) do
        if P.memberships[jobKey] then
            if P.duty[jobKey] then JC.EndDuty(osrc, jobKey) end
            P.memberships[jobKey] = nil
            JC.PublishPlayer(osrc)
        end
    end
    local ok = JC.DeleteJob(jobKey)
    RM.Audit(src, 'admin', 'job_deleted', { job = jobKey }, 2)
    return ok, ok and nil or 'db_error'
end, { rate = 3, window = 10000 })

adminCb('adminExport', function(_, keys, format)
    format = RM.V.Enum(format, { 'json', 'yaml' }) or 'json'
    if keys ~= 'all' then
        local list = {}
        for _, k in ipairs(type(keys) == 'table' and keys or { keys }) do
            local key = RM.V.Key(k, 48)
            if key then list[#list + 1] = key end
        end
        keys = list
    end
    return true, JC.ExportBundle(keys, format)
end)

adminCb('adminImport', function(src, text, format, overwrite, dryRun)
    format = RM.V.Enum(format, { 'json', 'yaml' }) or 'json'
    local ok, report = JC.ImportBundle(text, format, { overwrite = overwrite == true, dryRun = dryRun == true }, actorName(src))
    return ok, report
end, { rate = 4, window = 10000 })

adminCb('adminRollback', function(src, jobKey, version)
    jobKey, version = RM.V.Key(jobKey, 48), RM.V.Int(version, 1)
    if not jobKey or not version then return false, 'invalid_input' end
    local ok, res, conflicts = JC.Rollback(jobKey, version, actorName(src))
    if not ok then return false, res, conflicts end
    RM.Audit(src, 'admin', 'job_rollback', { job = jobKey, to = version }, 1)
    return true, res
end)

adminCb('adminFromPreset', function(src, presetKey, newKey, label)
    local ok, res, conflicts = JC.FromPreset(RM.V.Key(presetKey, 48), RM.V.Key(newKey, 48), RM.V.Text(label, 80), actorName(src))
    if not ok then return false, res, conflicts end
    return true, res
end)

adminCb('adminSaveZone', function(src, raw)
    local z, err = JC.NormalizeZone(raw)
    if not z then return false, err end
    JC.SaveZone(z)
    RM.Audit(src, 'admin', 'zone_saved', { zone = z.key }, 0)
    return true, z
end)

adminCb('adminZoneHere', function(src, key, label, radius)
    local c = RM.GetCoords(src)
    if not c then return false, 'no_coords' end
    local z, err = JC.NormalizeZone({ key = key, label = label, type = 'circle', center = { x = c.x, y = c.y, z = c.z }, radius = radius })
    if not z then return false, err end
    JC.SaveZone(z)
    return true, z
end)

adminCb('adminDeleteZone', function(_, key)
    key = RM.V.Key(key, 48)
    if not key or not JC.Zones[key] then return false, 'unknown_zone' end
    MySQL.update.await('DELETE FROM rm_job_zones WHERE zone_key = ?', { key })
    JC.Zones[key] = nil
    return true
end)

adminCb('adminSaveDepartment', function(_, raw)
    if type(raw) ~= 'table' then return false, 'invalid_input' end
    local key = RM.V.Key(raw.key, 48)
    if not key then return false, 'invalid_key' end
    local d = { key = key, label = RM.V.Text(raw.label, 80) or key, parent = RM.V.Key(raw.parent, 48), headJob = RM.V.Key(raw.headJob, 48),
        description = RM.V.Text(raw.description, 255) or '' }
    if d.parent == key then return false, 'self_parent' end
    -- Zyklen verhindern
    local cursor, guard = d.parent, 0
    while cursor and guard < 16 do
        if cursor == key then return false, 'department_cycle' end
        cursor = JC.Departments[cursor] and JC.Departments[cursor].parent
        guard = guard + 1
    end
    JC.SaveDepartment(d)
    return true, d
end)

adminCb('adminDeleteDepartment', function(_, key)
    key = RM.V.Key(key, 48)
    if not key or not JC.Departments[key] then return false, 'unknown_department' end
    for _, j in pairs(JC.Jobs) do if j.department == key then return false, 'department_in_use' end end
    MySQL.update.await('DELETE FROM rm_job_departments WHERE dept_key = ?', { key })
    JC.Departments[key] = nil
    return true
end)

adminCb('adminSaveMatrix', function(_, a, b, rule)
    a, b = RM.V.Key(a, 48), RM.V.Key(b, 48)
    if not a or not b or a == b or not JC.Jobs[a] or not JC.Jobs[b] then return false, 'invalid_jobs' end
    if rule ~= 'default' and not RM.Contains(JC.MATRIX_RULES, rule) then return false, 'invalid_rule' end
    JC.SaveMatrixRule(a, b, rule)
    return true
end)

adminCb('adminSaveActivity', function(_, raw)
    if type(raw) ~= 'table' then return false, 'invalid_input' end
    local key = RM.V.Key(raw.key, 48)
    if not key then return false, 'invalid_key' end
    local r = { key = key, label = RM.V.Text(raw.label, 80) or key, requiredType = RM.V.Enum(raw.requiredType, { 'faction', 'job' }) or 'faction',
        requiredValue = RM.V.Key(raw.requiredValue, 48) or 'law', minOnDuty = RM.V.Int(raw.minOnDuty, 0, 100) or 0, ratio = RM.V.Num(raw.ratio, 0, 100) or 0 }
    JC.SaveActivityRule(r)
    return true, r
end)

adminCb('adminDeleteActivity', function(_, key)
    key = RM.V.Key(key, 48)
    if not key then return false, 'invalid_key' end
    MySQL.update.await('UPDATE rm_job_activity_rules SET active = 0 WHERE activity_key = ?', { key })
    JC.Activity[key] = nil
    return true
end)

adminCb('adminSetMember', function(src, target, jobKey, grade)
    local sid = RM.V.ServerId(target)
    local t = sid or RM.V.Str(target, 64)
    if not t then return false, 'invalid_target' end
    return JC.AdminSetJob(t, RM.V.Key(jobKey, 48) or 'unemployed', grade, actorName(src))
end)

adminCb('adminFlags', function()
    return true, MySQL.query.await([[SELECT id, cid, job_key, flag, details, severity, UNIX_TIMESTAMP(created_at) AS ts
        FROM rm_job_audit_flags WHERE resolved = 0 ORDER BY created_at DESC LIMIT 200]]) or {}
end)

adminCb('adminResolveFlag', function(src, id)
    id = RM.V.Int(id, 1)
    if not id then return false, 'invalid_input' end
    MySQL.update.await('UPDATE rm_job_audit_flags SET resolved = 1, resolved_by = ? WHERE id = ?', { actorName(src), id })
    return true
end)

---------------------------------------------------------------------------
-- Lebenszyklus-Events
---------------------------------------------------------------------------
AddEventHandler('rm:playerLoaded', function(src, data)
    if not JC.Ready or type(data) ~= 'table' then return end
    local P = JC.Players[src]
    if P and P.cid == data.cid then return end
    if P then JC.UnloadPlayer(src) end
    JC.LoadPlayer(src, data.cid, data.name)
end)

AddEventHandler('rm:playerUnloaded', function(src)
    JC.UnloadPlayer(src)
end)

AddEventHandler('rm:playerRenamed', function(src, cid, name)
    local P = JC.Players[src]
    if P then P.name = name end
    MySQL.update('UPDATE rm_job_members SET char_name = ? WHERE cid = ?', { tostring(name):sub(1, 80), cid })
end)

AddEventHandler('playerDropped', function()
    local src = source
    if JC.Players[src] then JC.UnloadPlayer(src) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    for src, P in pairs(JC.Players) do
        for jobKey, d in pairs(P.duty) do
            if d.logId then
                MySQL.update('UPDATE rm_job_duty_log SET ended_at = NOW(), minutes = TIMESTAMPDIFF(MINUTE, started_at, NOW()) WHERE id = ?', { d.logId })
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - Job-Creator startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_job_creator.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    JC.InitAccounts()
    JC.LoadAll()
    JC.SeedIfEmpty()
    JC.SeedLatePresets()
    JC.Caps.LoadDelegations()
    JC.CloseDanglingDutyLogs()
    JC.PublishEscalation()
    JC.Ready = true
    GlobalState.rm_jobs_ready = true
    local n = 0
    for _ in pairs(JC.Jobs) do n = n + 1 end
    RM.Log('INFO', 'Bereit: %d Jobs, %d Zonen, %d Capabilities.', n, RM.TableSize(JC.Zones), RM.TableSize(JC.CapRegistry))
    for _, p in ipairs(RM.Bridge.GetLoadedPlayers() or {}) do
        if not JC.Players[p.source] then JC.LoadPlayer(p.source, p.cid, p.name) end
    end
    JC.PublishCounts()
    TriggerEvent('rm_job_creator:ready')
end)
