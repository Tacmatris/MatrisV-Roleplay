--[[
    rm_job_creator :: server/members.lua
    Mitgliedschaften: Laden, Einstellen (mit Zustimmung), Kuendigung mit Frist, Probezeit,
    Mentoren, Befoerderung entlang Karrierepfaden, Admin-SetJob, Status-Sync.
]]

local MEMBER_SELECT = [[SELECT cid, job_key, grade, status, mentor_cid, is_primary, char_name,
    UNIX_TIMESTAMP(hired_at) AS hired_ts, UNIX_TIMESTAMP(probation_until) AS prob_ts,
    UNIX_TIMESTAMP(notice_until) AS notice_ts, UNIX_TIMESTAMP(grade_since) AS grade_ts
    FROM rm_job_members]]
JC.MEMBER_SELECT = MEMBER_SELECT

local function rowToMember(r)
    return {
        jobKey = r.job_key,
        grade = r.grade,
        status = r.status,
        mentorCid = (r.mentor_cid ~= '' and r.mentor_cid) or nil,
        isPrimary = tonumber(r.is_primary) == 1,
        name = r.char_name,
        hiredAt = tonumber(r.hired_ts) or os.time(),
        probationUntil = tonumber(r.prob_ts),
        noticeUntil = tonumber(r.notice_ts),
        gradeSince = tonumber(r.grade_ts) or os.time(),
    }
end
JC.RowToMember = rowToMember

---------------------------------------------------------------------------
-- Laden / Entladen
---------------------------------------------------------------------------
function JC.LoadPlayer(src, cid, name)
    local license = RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src)
    local P = {
        src = src, cid = cid, name = name or ('#' .. cid), license = license,
        memberships = {}, duty = {}, usage = {}, capLog = { windowStart = os.time(), count = 0 },
    }
    local rows = MySQL.query.await(MEMBER_SELECT .. ' WHERE cid = ?', { cid }) or {}
    local now = os.time()
    for _, r in ipairs(rows) do
        local m = rowToMember(r)
        if m.status == 'notice' and m.noticeUntil and m.noticeUntil <= now then
            MySQL.update('DELETE FROM rm_job_members WHERE cid = ? AND job_key = ?', { cid, m.jobKey })
        elseif JC.Jobs[m.jobKey] then
            P.memberships[m.jobKey] = m
        end
    end
    for _, u in ipairs(MySQL.query.await('SELECT capability, window_key, uses FROM rm_job_cap_usage WHERE cid = ?', { cid }) or {}) do
        P.usage[u.capability] = P.usage[u.capability] or {}
        P.usage[u.capability][u.window_key] = tonumber(u.uses) or 0
    end
    if name then MySQL.update('UPDATE rm_job_members SET char_name = ? WHERE cid = ?', { name:sub(1, 80), cid }) end
    JC.Players[src] = P
    JC.CidToSrc[cid] = src
    JC.PublishPlayer(src)
    JC.Signoff.NotifyPendingFor(src)
end

function JC.UnloadPlayer(src)
    local P = JC.Players[src]
    if not P then return end
    for jobKey in pairs(P.duty) do JC.EndDuty(src, jobKey, true) end
    JC.CidToSrc[P.cid] = nil
    JC.Players[src] = nil
    JC.PublishCounts()
end

---------------------------------------------------------------------------
-- Status-Infos
---------------------------------------------------------------------------
local function primaryJobKey(P)
    for jobKey, d in pairs(P.duty) do
        if d.state == 'on' then return jobKey end
    end
    for jobKey, d in pairs(P.duty) do
        if d.state == 'undercover' then return jobKey end
    end
    local best, bestHired
    for jobKey, m in pairs(P.memberships) do
        if m.isPrimary then return jobKey end
        if not bestHired or m.hiredAt < bestHired then best, bestHired = jobKey, m.hiredAt end
    end
    return best
end
JC.PrimaryJobKey = primaryJobKey

local UNEMPLOYED = { name = 'unemployed', label = 'Arbeitslos', grade = 0, gradeLabel = '-', onDuty = false,
    dutyState = 'off', faction = 'civil', isBoss = false, undercover = false }

function JC.JobInfo(src, jobKey)
    local P = JC.Players[src]
    if not P then return RM.DeepCopy(UNEMPLOYED) end
    jobKey = jobKey or primaryJobKey(P)
    local m = jobKey and P.memberships[jobKey]
    local job = jobKey and JC.Jobs[jobKey]
    if not m or not job then return RM.DeepCopy(UNEMPLOYED) end
    local g = JC.GetGrade(jobKey, m.grade) or { label = '?', boss = false, salary = 0 }
    local d = P.duty[jobKey]
    return {
        name = jobKey, label = job.label, grade = m.grade, gradeLabel = g.label, onDuty = d ~= nil,
        dutyState = d and d.state or 'off', undercover = d and d.state == 'undercover' or false,
        faction = job.faction, department = job.department, isBoss = g.boss, status = m.status,
        probation = JC.IsProbation(m), salary = g.salary,
    }
end

--- Oeffentliche Sicht (Undercover zeigt Tarnung)
function JC.PublicJobInfo(src)
    local info = JC.JobInfo(src)
    if info.undercover then
        local job = JC.Jobs[info.name]
        return { name = 'unemployed', label = job and job.settings.undercover.coverLabel or 'Zivilist', grade = 0,
            gradeLabel = '-', onDuty = false, dutyState = 'off', faction = 'civil', isBoss = false, undercover = false }
    end
    return info
end

function JC.PublishPlayer(src)
    local P = JC.Players[src]
    if not P then return end
    local pub = JC.PublicJobInfo(src)
    RM.SafeExport('rm_core_bridge', 'SetPlayerState', nil, src, 'rm_job', {
        name = pub.name, label = pub.label, grade = pub.grade, gradeLabel = pub.gradeLabel, onDuty = pub.onDuty, faction = pub.faction,
    })
    local private = { active = JC.JobInfo(src), memberships = {}, delegations = {} }
    for jobKey in pairs(P.memberships) do private.memberships[#private.memberships + 1] = JC.JobInfo(src, jobKey) end
    for _, d in pairs(JC.Delegations) do
        if d.toCid == P.cid then
            private.delegations[#private.delegations + 1] = { capability = d.capability, label = (JC.CapRegistry[d.capability] or {}).label, expiresAt = d.expiresAt }
        end
    end
    TriggerClientEvent('rm_job_creator:state', src, private)
    if Config.MirrorFrameworkJob then
        RM.SafeExport('rm_core_bridge', 'MirrorFrameworkJob', nil, src, pub.name, pub.grade, pub.label)
    end
    TriggerEvent('rm_job_creator:playerJobChanged', src, private.active)
end

---------------------------------------------------------------------------
-- Mitgliedschafts-Operationen (online + offline)
---------------------------------------------------------------------------
function JC.CountMembers(jobKey)
    return tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM rm_job_members WHERE job_key = ? AND status <> 'removed'", { jobKey })) or 0
end

function JC.GetMemberRow(cid, jobKey)
    local r = MySQL.single.await(MEMBER_SELECT .. ' WHERE cid = ? AND job_key = ?', { cid, jobKey })
    return r and rowToMember(r) or nil
end

--- Prueft Doppeljob-Matrix + Max-Jobs gegen bestehende Mitgliedschaften
function JC.CanJoin(existingKeys, newKey)
    if #existingKeys >= Config.MaxJobsPerCharacter then return false, 'max_jobs_reached' end
    for _, k in ipairs(existingKeys) do
        if k == newKey then return false, 'already_member' end
        local rule = JC.MatrixRule(k, newKey)
        if rule == 'deny' then return false, 'job_matrix_denied:' .. k end
    end
    return true
end

function JC.MembershipKeysOf(cid)
    local src = JC.CidToSrc[cid]
    local keys = {}
    if src and JC.Players[src] then
        for k in pairs(JC.Players[src].memberships) do keys[#keys + 1] = k end
        return keys
    end
    for _, r in ipairs(MySQL.query.await('SELECT job_key FROM rm_job_members WHERE cid = ?', { cid }) or {}) do keys[#keys + 1] = r.job_key end
    return keys
end

function JC.AddMember(cid, jobKey, grade, hiredBy, name, skipProbation)
    local job = JC.Jobs[jobKey]
    if not job then return false, 'unknown_job' end
    if not JC.GetGrade(jobKey, grade) then return false, 'unknown_grade' end
    local probationUntil = (not skipProbation and job.probationDays > 0) and (os.time() + job.probationDays * 86400) or nil
    local ok = MySQL.insert.await([[INSERT INTO rm_job_members (cid, job_key, grade, status, char_name, hired_by, probation_until, grade_since)
        VALUES (?, ?, ?, 'active', ?, ?, IF(? = 0, NULL, FROM_UNIXTIME(?)), NOW())]],
        { cid, jobKey, grade, (name or ''):sub(1, 80), JC.NZ(hiredBy), probationUntil or 0, probationUntil or 0 })
    if ok == nil then return false, 'db_error' end
    local src = JC.CidToSrc[cid]
    if src and JC.Players[src] then
        JC.Players[src].memberships[jobKey] = {
            jobKey = jobKey, grade = grade, status = 'active', isPrimary = false, name = name, hiredAt = os.time(),
            probationUntil = probationUntil, gradeSince = os.time(),
        }
        JC.PublishPlayer(src)
    end
    RM.Audit(src, 'jobs', 'member_added', { cid = cid, job = jobKey, grade = grade, by = hiredBy }, 1)
    TriggerEvent('rm_job_creator:memberAdded', cid, jobKey, grade)
    return true
end

function JC.RemoveMember(cid, jobKey, reason, actorCid)
    MySQL.update.await('DELETE FROM rm_job_members WHERE cid = ? AND job_key = ?', { cid, jobKey })
    local src = JC.CidToSrc[cid]
    if src and JC.Players[src] then
        if JC.Players[src].duty[jobKey] then JC.EndDuty(src, jobKey) end
        JC.Players[src].memberships[jobKey] = nil
        JC.PublishPlayer(src)
        local job = JC.Jobs[jobKey]
        RM.Notify(src, ('Du bist nicht mehr Mitglied: %s'):format(job and job.label or jobKey), 'warning', 8000)
    end
    JC.Caps.RevalidateDelegations(cid, jobKey, nil)
    for id, s in pairs(JC.Signoff.Pending) do
        if s.requesterCid == cid and s.jobKey == jobKey then JC.Signoff.Close(id, 'cancelled', 'member_removed') end
    end
    RM.Audit(src, 'jobs', 'member_removed', { cid = cid, job = jobKey, reason = reason, by = actorCid }, 1)
    TriggerEvent('rm_job_creator:memberRemoved', cid, jobKey, reason)
    return true
end

function JC.SetMemberGrade(cid, jobKey, grade, actorCid)
    if not JC.GetGrade(jobKey, grade) then return false, 'unknown_grade' end
    MySQL.update.await("UPDATE rm_job_members SET grade = ?, grade_since = NOW(), status = IF(status = 'suspended', 'active', status) WHERE cid = ? AND job_key = ?",
        { grade, cid, jobKey })
    local src = JC.CidToSrc[cid]
    if src and JC.Players[src] and JC.Players[src].memberships[jobKey] then
        local m = JC.Players[src].memberships[jobKey]
        m.grade, m.gradeSince = grade, os.time()
        if m.status == 'suspended' then m.status = 'active' end
        JC.PublishPlayer(src)
        RM.Notify(src, ('Neuer Rang: %s'):format(JC.GetGrade(jobKey, grade).label), 'success')
    end
    JC.Caps.RevalidateDelegations(cid, jobKey, grade)
    RM.Audit(src, 'jobs', 'member_grade', { cid = cid, job = jobKey, grade = grade, by = actorCid }, 1)
    return true
end

function JC.SetMemberStatus(cid, jobKey, status, noticeUntil)
    MySQL.update.await('UPDATE rm_job_members SET status = ?, notice_until = IF(? = 0, NULL, FROM_UNIXTIME(?)) WHERE cid = ? AND job_key = ?',
        { status, noticeUntil or 0, noticeUntil or 0, cid, jobKey })
    local src = JC.CidToSrc[cid]
    if src and JC.Players[src] and JC.Players[src].memberships[jobKey] then
        local m = JC.Players[src].memberships[jobKey]
        m.status, m.noticeUntil = status, noticeUntil
        if status == 'suspended' and JC.Players[src].duty[jobKey] then JC.EndDuty(src, jobKey) end
        JC.PublishPlayer(src)
    end
end

---------------------------------------------------------------------------
-- Rang-/Hierarchie-Pruefungen fuer Leitungs-Aktionen
---------------------------------------------------------------------------
--- Darf src die Leitungs-Capability fuer jobKey nutzen? (direkt oder ueber Department-Leitung)
function JC.EvaluateManagement(src, jobKey, capName, ctx)
    ctx = ctx or {}
    ctx.job = jobKey
    local ok, reason, grant = JC.Caps.Use(src, capName, ctx)
    if ok then return true, nil, grant, false end
    -- Department-Leitung: dept.manage in einem Job, der head_job des Departments (oder eines Eltern-Departments) ist
    local job = JC.Jobs[jobKey]
    local dept = job and job.department and JC.Departments[job.department]
    local guard = 0
    while dept and guard < 8 do
        guard = guard + 1
        if dept.headJob and dept.headJob ~= jobKey then
            local okD = JC.Caps.Use(src, 'dept.manage', { job = dept.headJob })
            if okD then return true, nil, grant, true end
        end
        dept = dept.parent and JC.Departments[dept.parent] or nil
    end
    return false, reason
end

function JC.ActorGrade(src, jobKey)
    local P = JC.Players[src]
    local m = P and P.memberships[jobKey]
    return m and m.grade or -1
end

---------------------------------------------------------------------------
-- Einstellung mit Zustimmung des Ziels
---------------------------------------------------------------------------
function JC.Hire(src, jobKey, targetSrc, grade)
    local P, T = JC.Players[src], JC.Players[targetSrc]
    local job = JC.Jobs[jobKey]
    if not P or not T then return false, 'not_loaded' end
    if not job or not job.active then return false, 'unknown_job' end
    grade = RM.V.Int(grade, 0, 50) or job.defaultGrade
    if not JC.GetGrade(jobKey, grade) then return false, 'unknown_grade' end
    if src == targetSrc then return false, 'self_hire' end
    if not RM.ArePlayersNear(src, targetSrc, Config.Hire.MaxDistance) then return false, 'target_too_far' end

    local ok, reason, _, viaDept = JC.EvaluateManagement(src, jobKey, 'job.hire')
    if not ok then return false, reason end
    if not viaDept and grade >= JC.ActorGrade(src, jobKey) then return false, 'grade_too_high' end
    if job.maxMembers > 0 and JC.CountMembers(jobKey) >= job.maxMembers then return false, 'job_full' end
    local keys = {}
    for k in pairs(T.memberships) do keys[#keys + 1] = k end
    local okJoin, joinReason = JC.CanJoin(keys, jobKey)
    if not okJoin then return false, joinReason end

    local accepted = RM.AskClient(targetSrc, 'rm_job_creator:hireOffer', (Config.Hire.OfferTimeoutSec + 5) * 1000, {
        job = job.label, grade = JC.GetGrade(jobKey, grade).label, from = P.name,
        probationDays = job.probationDays, noticeDays = job.noticeDays, salary = JC.GetGrade(jobKey, grade).salary,
    })
    if accepted ~= true then return false, 'offer_declined' end
    -- Zustand nach dem Warten erneut pruefen (TOCTOU-Schutz)
    if not JC.Players[targetSrc] or JC.Players[targetSrc].cid ~= T.cid then return false, 'not_loaded' end
    if JC.Players[targetSrc].memberships[jobKey] then return false, 'already_member' end
    if job.maxMembers > 0 and JC.CountMembers(jobKey) >= job.maxMembers then return false, 'job_full' end
    local added, err = JC.AddMember(T.cid, jobKey, grade, P.cid, T.name)
    if not added then return false, err end
    RM.Notify(targetSrc, ('Willkommen: %s (%s)'):format(job.label, JC.GetGrade(jobKey, grade).label), 'success', 8000)
    return true
end

---------------------------------------------------------------------------
-- Kuendigung / Entlassung
---------------------------------------------------------------------------
function JC.Fire(src, jobKey, targetCid, immediate)
    local P = JC.Players[src]
    if not P then return false, 'not_loaded' end
    if targetCid == P.cid then return false, 'use_resign' end
    local job = JC.Jobs[jobKey]
    if not job then return false, 'unknown_job' end
    local target = JC.GetMemberRow(targetCid, jobKey)
    if not target then return false, 'not_member' end

    local cap = immediate and 'job.fire_immediate' or 'job.fire'
    local inProbation = JC.IsProbation(target)
    local ok, reason, _, viaDept = JC.EvaluateManagement(src, jobKey, (inProbation and not immediate) and 'job.fire' or cap)
    if not ok then return false, reason end
    if not viaDept and target.grade >= JC.ActorGrade(src, jobKey) then return false, 'target_outranks' end

    if immediate or inProbation or job.noticeDays == 0 then
        JC.RemoveMember(targetCid, jobKey, immediate and 'fired_immediate' or 'fired', P.cid)
    else
        local untilT = os.time() + job.noticeDays * 86400
        JC.SetMemberStatus(targetCid, jobKey, 'notice', untilT)
        local tsrc = JC.CidToSrc[targetCid]
        if tsrc then RM.Notify(tsrc, ('Dir wurde gekuendigt (%s). Frist: %d Tage.'):format(job.label, job.noticeDays), 'warning', 10000) end
        RM.Audit(src, 'jobs', 'member_notice', { cid = targetCid, job = jobKey, days = job.noticeDays }, 1)
    end
    return true
end

function JC.Resign(src, jobKey)
    local P = JC.Players[src]
    local m = P and P.memberships[jobKey]
    local job = JC.Jobs[jobKey]
    if not m or not job then return false, 'not_member' end
    if m.status == 'notice' then return false, 'already_in_notice' end
    if JC.IsProbation(m) or job.noticeDays == 0 then
        JC.RemoveMember(P.cid, jobKey, 'resigned', P.cid)
        return true, 'immediate'
    end
    local untilT = os.time() + job.noticeDays * 86400
    JC.SetMemberStatus(P.cid, jobKey, 'notice', untilT)
    RM.Audit(src, 'jobs', 'member_resigned', { job = jobKey, days = job.noticeDays }, 0)
    return true, 'notice'
end

--- Rueckzug der Kuendigung (nur Leitung)
function JC.Reinstate(src, jobKey, targetCid)
    local ok, reason = JC.EvaluateManagement(src, jobKey, 'job.fire')
    if not ok then return false, reason end
    local target = JC.GetMemberRow(targetCid, jobKey)
    if not target then return false, 'not_member' end
    if target.status ~= 'notice' and target.status ~= 'suspended' then return false, 'not_in_notice' end
    JC.SetMemberStatus(targetCid, jobKey, 'active', nil)
    RM.Audit(src, 'jobs', 'member_reinstated', { cid = targetCid, job = jobKey }, 0)
    return true
end

---------------------------------------------------------------------------
-- Befoerderung (Karrierepfad)
---------------------------------------------------------------------------
local function dutyMinutesSince(cid, jobKey, since)
    return tonumber(MySQL.scalar.await([[SELECT COALESCE(SUM(minutes), 0) FROM rm_job_duty_log
        WHERE cid = ? AND job_key = ? AND started_at >= FROM_UNIXTIME(?)]], { cid, jobKey, since })) or 0
end

--- Rueckgabe: ok, reason, details
function JC.CheckCareerPath(target, jobKey, newGrade)
    local job = JC.Jobs[jobKey]
    if newGrade <= target.grade then return true end -- Degradierung braucht keinen Pfad
    local path = job.settings.careerPath or {}
    if #path == 0 then return true end
    local step
    for _, s in ipairs(path) do
        if s.from == target.grade and s.to == newGrade then step = s break end
    end
    if not step then return false, 'no_career_step', { from = target.grade, to = newGrade } end
    local days = (os.time() - target.gradeSince) / 86400
    if days < step.minDays then return false, 'career_min_days', { have = math.floor(days), need = step.minDays } end
    if step.minDutyHours > 0 then
        local hours = dutyMinutesSince(target.cid, jobKey, target.gradeSince) / 60
        if hours < step.minDutyHours then return false, 'career_min_duty', { have = math.floor(hours), need = step.minDutyHours } end
    end
    if step.license then
        if not RM.IsStarted('rm_civil_licenses') then return false, 'license_module_missing', { license = step.license } end
        if not RM.SafeExport('rm_civil_licenses', 'HasValidLicense', false, target.cid, step.license) then
            return false, 'career_license_missing', { license = step.license }
        end
    end
    if step.mentorApproval then
        if not target.mentorCid then return false, 'career_mentor_missing' end
        if not JC.CidToSrc[target.mentorCid] then return false, 'career_mentor_offline' end
    end
    return true
end

function JC.SetGrade(src, jobKey, targetCid, newGrade)
    local P = JC.Players[src]
    if not P then return false, 'not_loaded' end
    local job = JC.Jobs[jobKey]
    if not job then return false, 'unknown_job' end
    newGrade = RM.V.Int(newGrade, 0, 50)
    if not newGrade or not JC.GetGrade(jobKey, newGrade) then return false, 'unknown_grade' end
    if targetCid == P.cid then return false, 'self_promotion' end
    local target = JC.GetMemberRow(targetCid, jobKey)
    if not target then return false, 'not_member' end
    target.cid = targetCid
    local ok, reason, _, viaDept = JC.EvaluateManagement(src, jobKey, 'job.promote')
    if not ok then return false, reason end
    if not viaDept then
        local mine = JC.ActorGrade(src, jobKey)
        if target.grade >= mine or newGrade >= mine then return false, 'grade_too_high' end
    end
    local okPath, pathReason, details = JC.CheckCareerPath(target, jobKey, newGrade)
    if not okPath then
        local override = JC.Caps.Use(src, 'job.promote_override', { job = jobKey })
        if not override then return false, pathReason, details end
        RM.Audit(src, 'jobs', 'career_override', { cid = targetCid, job = jobKey, grade = newGrade, reason = pathReason }, 1)
    end
    return JC.SetMemberGrade(targetCid, jobKey, newGrade, P.cid)
end

function JC.SetMentor(src, jobKey, targetCid, mentorCid)
    local ok, reason = JC.EvaluateManagement(src, jobKey, 'job.set_mentor')
    if not ok then return false, reason end
    local job = JC.Jobs[jobKey]
    local target = JC.GetMemberRow(targetCid, jobKey)
    if not target then return false, 'not_member' end
    if mentorCid and mentorCid ~= '' then
        if mentorCid == targetCid then return false, 'self_mentor' end
        local mentor = JC.GetMemberRow(mentorCid, jobKey)
        if not mentor then return false, 'mentor_not_member' end
        if mentor.grade < (job.settings.mentor.minGrade or 0) then return false, 'mentor_grade_too_low' end
    else
        mentorCid = nil
    end
    MySQL.update.await("UPDATE rm_job_members SET mentor_cid = NULLIF(?, '') WHERE cid = ? AND job_key = ?", { JC.NZ(mentorCid), targetCid, jobKey })
    local tsrc = JC.CidToSrc[targetCid]
    if tsrc and JC.Players[tsrc] and JC.Players[tsrc].memberships[jobKey] then
        JC.Players[tsrc].memberships[jobKey].mentorCid = mentorCid
    end
    RM.Audit(src, 'jobs', 'mentor_set', { cid = targetCid, mentor = mentorCid, job = jobKey }, 0)
    return true
end

function JC.SetPrimary(src, jobKey)
    local P = JC.Players[src]
    if not P or not P.memberships[jobKey] then return false, 'not_member' end
    MySQL.update.await('UPDATE rm_job_members SET is_primary = IF(job_key = ?, 1, 0) WHERE cid = ?', { jobKey, P.cid })
    for k, m in pairs(P.memberships) do m.isPrimary = (k == jobKey) end
    JC.PublishPlayer(src)
    return true
end

---------------------------------------------------------------------------
-- Admin / Bridge: SetJob
---------------------------------------------------------------------------
--- target: Server-ID oder cid. jobKey 'unemployed' entfernt alle Mitgliedschaften.
function JC.AdminSetJob(target, jobKey, grade, invoker)
    local cid = type(target) == 'number' and (JC.Players[target] and JC.Players[target].cid) or (target and tostring(target))
    if not cid then return false, 'unknown_target' end
    if jobKey == nil or jobKey == 'unemployed' then
        for _, k in ipairs(JC.MembershipKeysOf(cid)) do JC.RemoveMember(cid, k, 'admin_unemployed', invoker) end
        return true
    end
    local job = JC.Jobs[jobKey]
    if not job then return false, 'unknown_job' end
    grade = RM.V.Int(grade, 0, 50) or job.defaultGrade
    if not JC.GetGrade(jobKey, grade) then return false, 'unknown_grade' end
    local keys = JC.MembershipKeysOf(cid)
    if RM.Contains(keys, jobKey) then
        JC.SetMemberGrade(cid, jobKey, grade, invoker)
    else
        local ok, reason = JC.CanJoin(keys, jobKey)
        if not ok then return false, reason end
        local src = JC.CidToSrc[cid]
        local ok2, err = JC.AddMember(cid, jobKey, grade, invoker or 'admin', src and JC.Players[src] and JC.Players[src].name or nil, true)
        if not ok2 then return false, err end
    end
    MySQL.update.await('UPDATE rm_job_members SET is_primary = IF(job_key = ?, 1, 0) WHERE cid = ?', { jobKey, cid })
    local src = JC.CidToSrc[cid]
    if src and JC.Players[src] then
        for k, m in pairs(JC.Players[src].memberships) do m.isPrimary = (k == jobKey) end
        JC.PublishPlayer(src)
    end
    RM.Audit(type(target) == 'number' and target or nil, 'admin', 'set_job', { cid = cid, job = jobKey, grade = grade, by = invoker }, 1)
    return true
end
