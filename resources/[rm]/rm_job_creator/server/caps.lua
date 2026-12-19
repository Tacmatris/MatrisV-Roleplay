--[[
    rm_job_creator :: server/caps.lua
    Capability-Engine: KOENNEN/DUERFEN-Pruefung, Quoten, Immunitaet, Delegation.

    HasJobCapability(src, cap, ctx)  -> reine Pruefung (keine Nebenwirkungen)
    UseCapability(src, cap, ctx)     -> Pruefung + Verbrauch (Quote, Signoff-Token, Skill-Check) + Audit

    ctx (alles optional):
      job            nur Rechte aus diesem Job beruecksichtigen
      coords         Position (sonst Server-Ped-Position)
      target         Server-ID des Ziels (Immunitaets-Pruefung)
      amount         Betrag in Cent (gegen max_amount)
      percent        Prozentwert (gegen max_percent)
      level          angeforderte Stufe (gegen level / max_level)
      minutes        Dauer (gegen max_minutes)
      signoffToken   Token einer genehmigten Zwei-Personen-Freigabe
]]

JC.Caps = {}
JC.Delegations = {}       -- [id] = { id, jobKey, fromCid, fromGrade, toCid, capability, params, expiresAt }
JC.ImmunityOverrides = {} -- ['actorCid:targetCid'] = expiresAt

local REASON_RANK = {
    signoff_required = 100, signoff_invalid = 95, quota_exhausted = 90, target_immune = 85,
    amount_exceeds_limit = 80, level_exceeds_limit = 80, percent_exceeds_limit = 80, minutes_exceeds_limit = 80,
    escalation_too_low = 70, weather_forbidden = 60, too_cold = 60, too_hot = 60, wrong_time = 60,
    outside_jurisdiction = 50, mentor_required = 45, undercover_restricted = 40, suspended = 30,
    not_on_duty = 20, job_inactive = 10, no_capability = 0,
}

function JC.Caps.WindowKey(per)
    if per == 'hour' then return 'h:' .. os.date('!%Y%m%d%H') end
    if per == 'week' then return 'w:' .. os.date('!%Y-W%W') end
    return 'd:' .. os.date('!%Y%m%d')
end

function JC.IsProbation(m)
    return m and m.probationUntil ~= nil and os.time() < m.probationUntil
end

function JC.GetEscalation(jobKey)
    local e = JC.Escalation[jobKey]
    return e and e.level or 0
end

---------------------------------------------------------------------------
-- Immunitaet
---------------------------------------------------------------------------
function JC.GetImmunities(src)
    local P = JC.Players[src]
    local out = {}
    if not P then return out end
    for jobKey, m in pairs(P.memberships) do
        local job = JC.Jobs[jobKey]
        if job and job.active and (m.status == 'active' or m.status == 'notice') then
            for _, im in ipairs(job.settings.immunity or {}) do
                if not RM.Contains(out, im) then out[#out + 1] = im end
            end
        end
    end
    return out
end

function JC.HasImmunity(targetSrc, immunityType, actorSrc)
    if not RM.Contains(JC.GetImmunities(targetSrc), immunityType) then return false end
    local A, T = JC.Players[actorSrc or -1], JC.Players[targetSrc]
    if A and T then
        local exp = JC.ImmunityOverrides[A.cid .. ':' .. T.cid]
        if exp and exp > os.time() then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Mentor-Pflicht
---------------------------------------------------------------------------
function JC.MentorNearby(src, m, job)
    if not m.mentorCid or m.mentorCid == '' then return false end
    local msrc = JC.CidToSrc[m.mentorCid]
    if not msrc then return false end
    local MP = JC.Players[msrc]
    if not MP or not MP.duty[job.key] then return false end
    local radius = (job.settings.mentor and job.settings.mentor.radius) or 50.0
    return RM.ArePlayersNear(src, msrc, radius)
end

---------------------------------------------------------------------------
-- Grant-Sammlung
---------------------------------------------------------------------------
function JC.Caps.GetGrants(P, capName, ctx)
    local grants = {}
    for jobKey, m in pairs(P.memberships) do
        if (not ctx.job or ctx.job == jobKey) and (m.status == 'active' or m.status == 'notice' or m.status == 'suspended') then
            local params = JC.GetGradeCaps(jobKey, m.grade)[capName]
            if params then
                grants[#grants + 1] = { source = 'job', jobKey = jobKey, grade = m.grade, params = params, member = m }
            end
        end
    end
    local now = os.time()
    for _, d in pairs(JC.Delegations) do
        if d.toCid == P.cid and d.capability == capName and d.expiresAt > now and (not ctx.job or ctx.job == d.jobKey) then
            grants[#grants + 1] = { source = 'delegation', jobKey = d.jobKey, grade = -1, params = d.params, delegation = d }
        end
    end
    return grants
end

local function inHours(h, from, to)
    if from == to then return true end
    if from < to then return h >= from and h < to end
    return h >= from or h < to
end

local function checkGrant(src, P, grant, capName, ctx, opts)
    local job = JC.Jobs[grant.jobKey]
    if not job or not job.active then return false, 'job_inactive' end
    local p = grant.params or {}
    local meta = JC.CapRegistry[capName]

    if grant.source == 'job' then
        local m = grant.member
        if m.status == 'suspended' then return false, 'suspended' end
        local mgmtCap = meta and meta.category == 'job' and p.duty ~= true
        if not p.offduty and not mgmtCap and not opts.ignoreDuty then
            local d = P.duty[grant.jobKey]
            if not d then return false, 'not_on_duty' end
            if d.state == 'undercover' and not p.undercover_ok then return false, 'undercover_restricted' end
        end
        if p.requires_mentor and JC.IsProbation(m) and not JC.MentorNearby(src, m, job) then
            return false, 'mentor_required'
        end
    end

    local zones = (type(p.zones) == 'table' and #p.zones > 0) and p.zones
        or ((not p.ignore_jurisdiction) and job.settings.jurisdiction) or {}
    if #zones > 0 and not opts.ignoreZones then
        local coords = ctx.coords or RM.GetCoords(src)
        if not JC.InAnyZone(zones, coords) then return false, 'outside_jurisdiction' end
    end

    if type(p.weather) == 'table' then
        if type(p.weather.forbid) == 'table' and #p.weather.forbid > 0 then
            local wtype = RM.SafeExport('rm_core_bridge', 'GetWeather', 'SUNNY', src)
            if RM.Contains(p.weather.forbid, wtype) then return false, 'weather_forbidden' end
        end
        if p.weather.minTemp or p.weather.maxTemp then
            local temp = RM.SafeExport('rm_core_bridge', 'GetWeatherTemp', 15.0, src)
            if p.weather.minTemp and temp < p.weather.minTemp then return false, 'too_cold' end
            if p.weather.maxTemp and temp > p.weather.maxTemp then return false, 'too_hot' end
        end
    end

    if type(p.hours) == 'table' and p.hours.from and p.hours.to then
        local h = RM.SafeExport('rm_core_bridge', 'GetGameTime', 12)
        if not inHours(h, p.hours.from, p.hours.to) then return false, 'wrong_time' end
    end

    if (p.min_escalation or 0) > 0 and JC.GetEscalation(grant.jobKey) < p.min_escalation then
        return false, 'escalation_too_low'
    end

    if ctx.amount and p.max_amount and ctx.amount > p.max_amount then return false, 'amount_exceeds_limit' end
    if ctx.percent and p.max_percent and math.abs(ctx.percent) > p.max_percent then return false, 'percent_exceeds_limit' end
    if ctx.minutes and p.max_minutes and ctx.minutes > p.max_minutes then return false, 'minutes_exceeds_limit' end
    if ctx.level then
        local granted = p.level or p.max_level or 1
        if ctx.level > granted then return false, 'level_exceeds_limit' end
    end

    if ctx.target and meta and meta.immunity and JC.HasImmunity(ctx.target, meta.immunity, src) then
        return false, 'target_immune'
    end

    if type(p.max_uses) == 'table' and p.max_uses.count then
        local wk = JC.Caps.WindowKey(p.max_uses.per)
        local used = (P.usage[capName] or {})[wk] or 0
        if used >= p.max_uses.count then return false, 'quota_exhausted' end
    end

    if p.signoff and not opts.ignoreSignoff then
        if not ctx.signoffToken then return false, 'signoff_required' end
        if not JC.Signoff.PeekToken(ctx.signoffToken, P.cid, capName) then return false, 'signoff_invalid' end
    end
    return true
end

local function summarize(grant)
    if not grant then return nil end
    return { source = grant.source, job = grant.jobKey, grade = grant.grade, params = RM.DeepCopy(grant.params or {}) }
end

--- Kern-Auswertung. Rueckgabe: ok, reason, grant (intern)
function JC.Caps.Evaluate(src, capName, ctx, opts)
    local P = JC.Players[src]
    if not P then return false, 'not_loaded' end
    if type(capName) ~= 'string' then return false, 'invalid_capability' end
    ctx = type(ctx) == 'table' and ctx or {}
    opts = opts or {}
    local grants = JC.Caps.GetGrants(P, capName, ctx)
    if #grants == 0 then return false, 'no_capability' end
    -- Bevorzugt: eigene Job-Rechte vor Delegation, hoeherer Rang zuerst
    table.sort(grants, function(a, b)
        if a.source ~= b.source then return a.source == 'job' end
        return (a.grade or 0) > (b.grade or 0)
    end)
    local bestReason, bestRank = 'no_capability', -1
    for _, g in ipairs(grants) do
        local ok, reason = checkGrant(src, P, g, capName, ctx, opts)
        if ok then return true, nil, g end
        local rank = REASON_RANK[reason] or 50
        if rank > bestRank then bestReason, bestRank = reason, rank end
    end
    return false, bestReason
end

function JC.Caps.Has(src, capName, ctx, opts)
    local ok, reason, grant = JC.Caps.Evaluate(src, capName, ctx, opts)
    return ok, reason, summarize(grant)
end

local function bumpUsage(P, capName, per)
    local wk = JC.Caps.WindowKey(per)
    P.usage[capName] = P.usage[capName] or {}
    P.usage[capName][wk] = (P.usage[capName][wk] or 0) + 1
    MySQL.insert('INSERT INTO rm_job_cap_usage (cid, capability, window_key, uses) VALUES (?, ?, ?, 1) ON DUPLICATE KEY UPDATE uses = uses + 1',
        { P.cid, capName, wk })
end

local function trackAbuse(src, P, capName, jobKey)
    local now = os.time()
    local log = P.capLog
    if now - log.windowStart >= 3600 then log.windowStart, log.count, log.flagged = now, 0, false end
    log.count = log.count + 1
    if log.count > Config.Obligations.SuspiciousUsesPerHour and not log.flagged then
        log.flagged = true
        JC.AddAuditFlag(P.cid, jobKey or 'system', 'capability_abuse', { capability = capName, uses = log.count }, 2)
    end
end

--- Pruefen + verbrauchen. Darf yielden (Skill-Check).
function JC.Caps.Use(src, capName, ctx)
    ctx = type(ctx) == 'table' and ctx or {}
    local ok, reason, grant = JC.Caps.Evaluate(src, capName, ctx)
    local P = JC.Players[src]
    if not ok then
        if P and reason ~= 'no_capability' and reason ~= 'not_loaded' then
            RM.Audit(src, 'jobs', 'capability_denied', { capability = capName, reason = reason, by = GetInvokingResource() }, 0)
        elseif P and reason == 'no_capability' then
            RM.Audit(src, 'security', 'capability_missing', { capability = capName, by = GetInvokingResource() }, 1)
        end
        return false, reason
    end
    local p = grant.params or {}

    if p.signoff then
        if not JC.Signoff.ConsumeToken(ctx.signoffToken, P.cid, capName) then return false, 'signoff_invalid' end
    end

    if type(p.skill) == 'table' then
        local passed = JC.SkillCheck.Run(src, p.skill.difficulty or 'medium')
        if not passed then
            RM.Audit(src, 'jobs', 'skill_failed', { capability = capName }, 0)
            return false, 'skill_failed'
        end
        -- Zustand kann sich waehrend des Skill-Checks geaendert haben -> erneut pruefen
        local ok2, r2 = JC.Caps.Evaluate(src, capName, ctx, { ignoreSignoff = true })
        if not ok2 then return false, r2 end
        P = JC.Players[src]
        if not P then return false, 'not_loaded' end
    end

    if type(p.max_uses) == 'table' and p.max_uses.count then bumpUsage(P, capName, p.max_uses.per) end

    if capName == 'law.override_immunity' and ctx.target then
        local T = JC.Players[ctx.target]
        if T then JC.ImmunityOverrides[P.cid .. ':' .. T.cid] = os.time() + 600 end
    end

    trackAbuse(src, P, capName, grant.jobKey)
    local meta = JC.CapRegistry[capName]
    local risk = meta and meta.risk or 'medium'
    if risk == 'high' or risk == 'critical' or grant.source == 'delegation' then
        RM.Audit(src, 'jobs', 'capability_used', {
            capability = capName, job = grant.jobKey, source = grant.source,
            target = ctx.target, amount = ctx.amount, level = ctx.level, by = GetInvokingResource(),
        }, risk == 'critical' and 2 or 1)
    end
    TriggerEvent('rm_job_creator:capabilityUsed', src, capName, grant.jobKey, { target = ctx.target, amount = ctx.amount, level = ctx.level })
    return true, nil, summarize(grant)
end

---------------------------------------------------------------------------
-- Durchsuchungsstufen
---------------------------------------------------------------------------
--- Rueckgabe: maxLevel (0 = keine), warrantlessNeedsSignoff (bool)
function JC.Caps.GetSearchLevel(src, ctx)
    ctx = type(ctx) == 'table' and ctx or {}
    local level = 0
    local ok, _, grant = JC.Caps.Evaluate(src, 'law.search', { job = ctx.job, coords = ctx.coords, target = ctx.target })
    if ok then level = math.min(grant.params.level or 1, 3) end
    local okW, reasonW, grantW = JC.Caps.Evaluate(src, 'law.search_warrantless', { job = ctx.job, coords = ctx.coords, target = ctx.target }, { ignoreSignoff = true })
    if okW then
        return 4, grantW.params.signoff == true
    end
    return level, reasonW == 'signoff_required'
end

---------------------------------------------------------------------------
-- Delegation
---------------------------------------------------------------------------
function JC.Caps.LoadDelegations()
    JC.Delegations = {}
    local rows = MySQL.query.await([[SELECT id, job_key, from_cid, to_cid, capability, params, UNIX_TIMESTAMP(expires_at) AS exp
        FROM rm_job_delegations WHERE revoked = 0 AND expires_at > NOW()]]) or {}
    for _, r in ipairs(rows) do
        local params = RM.JsonDecode(r.params, {})
        JC.Delegations[r.id] = { id = r.id, jobKey = r.job_key, fromCid = r.from_cid, fromGrade = params._fromGrade or 0,
            toCid = r.to_cid, capability = r.capability, params = params, expiresAt = tonumber(r.exp) }
    end
end

function JC.Caps.Revoke(id, reason)
    local d = JC.Delegations[id]
    if not d then return false end
    JC.Delegations[id] = nil
    MySQL.update('UPDATE rm_job_delegations SET revoked = 1 WHERE id = ?', { id })
    local toSrc = JC.CidToSrc[d.toCid]
    if toSrc then
        RM.Notify(toSrc, ('Delegiertes Recht entzogen: %s'):format((JC.CapRegistry[d.capability] or {}).label or d.capability), 'warning')
        JC.PublishPlayer(toSrc)
    end
    RM.Audit(nil, 'jobs', 'delegation_revoked', { id = id, reason = reason }, 0)
    return true
end

--- Wird bei Kuendigung/Degradierung/Job-Aenderung aufgerufen: ungueltige Delegationen widerrufen
function JC.Caps.RevalidateDelegations(fromCid, jobKey, newGrade)
    for id, d in pairs(JC.Delegations) do
        if (not jobKey or d.jobKey == jobKey) and (not fromCid or d.fromCid == fromCid) then
            local grade = (fromCid and d.fromCid == fromCid) and newGrade or d.fromGrade
            local params = grade and JC.GetGradeCaps(d.jobKey, grade)[d.capability]
            if not params or not params.delegable then
                JC.Caps.Revoke(id, 'delegator_lost_capability')
            elseif fromCid and d.fromCid == fromCid then
                d.fromGrade = grade
            end
        end
    end
end

function JC.Caps.Delegate(src, jobKey, targetSrc, capName, minutes)
    local P, T = JC.Players[src], JC.Players[targetSrc]
    if not P or not T then return false, 'not_loaded' end
    if src == targetSrc or P.cid == T.cid then return false, 'self_delegation' end
    local ok, reason, grant = JC.Caps.Evaluate(src, capName, { job = jobKey }, { ignoreSignoff = true })
    if not ok then return false, reason end
    if grant.source ~= 'job' then return false, 'cannot_redelegate' end
    if not grant.params.delegable then return false, 'not_delegable' end
    if not RM.ArePlayersNear(src, targetSrc, 10.0) then return false, 'target_too_far' end
    minutes = RM.V.Int(minutes, 1, Config.Delegation.MaxMinutes)
    if not minutes then return false, 'invalid_duration' end
    local active = 0
    for _, d in pairs(JC.Delegations) do if d.fromCid == P.cid then active = active + 1 end end
    if active >= Config.Delegation.MaxActivePerDelegator then return false, 'too_many_delegations' end

    local params = RM.DeepCopy(grant.params)
    params.delegable = nil          -- keine Weiter-Delegation (Eskalations-Schutz)
    params.offduty = true           -- Delegierte sind i.d.R. keine Mitglieder
    params._fromGrade = grant.grade
    local expiresAt = os.time() + minutes * 60
    local id = MySQL.insert.await([[INSERT INTO rm_job_delegations (job_key, from_cid, to_cid, capability, params, expires_at)
        VALUES (?, ?, ?, ?, ?, FROM_UNIXTIME(?))]], { jobKey, P.cid, T.cid, capName, RM.JsonEncode(params), expiresAt })
    if not id then return false, 'db_error' end
    JC.Delegations[id] = { id = id, jobKey = jobKey, fromCid = P.cid, fromGrade = grant.grade, toCid = T.cid,
        capability = capName, params = params, expiresAt = expiresAt }
    local label = (JC.CapRegistry[capName] or {}).label or capName
    RM.Notify(targetSrc, ('%s hat dir "%s" fuer %d Minuten uebertragen.'):format(P.name, label, minutes), 'info', 8000)
    RM.Notify(src, ('"%s" an %s delegiert (%d Min.).'):format(label, T.name, minutes), 'success')
    RM.Audit(src, 'jobs', 'delegation_created', { id = id, capability = capName, to = T.cid, minutes = minutes, job = jobKey }, 1)
    JC.PublishPlayer(targetSrc)
    return true, id
end

CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        for id, d in pairs(JC.Delegations) do
            if d.expiresAt <= now then
                JC.Delegations[id] = nil
                local toSrc = JC.CidToSrc[d.toCid]
                if toSrc then
                    RM.Notify(toSrc, 'Ein delegiertes Recht ist abgelaufen.', 'info')
                    JC.PublishPlayer(toSrc)
                end
            end
        end
        for k, exp in pairs(JC.ImmunityOverrides) do
            if exp <= now then JC.ImmunityOverrides[k] = nil end
        end
    end
end)
