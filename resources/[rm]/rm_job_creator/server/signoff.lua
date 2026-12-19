--[[
    rm_job_creator :: server/signoff.lua
    Zwei-Personen-Freigabe (Double-Signoff) mit Veto-Recht.

    Ablauf fuer Module:
      1) local ok, reason = exports.rm_job_creator:UseCapability(src, 'bank.vault_open', ctx)
         -> reason == 'signoff_required'
      2) exports.rm_job_creator:RequestSignoff(src, 'bank.vault_open', payload, 'rm_banking:vaultSignoff', ctx)
      3) AddEventHandler('rm_banking:vaultSignoff', function(signoffId, requesterSrc, payload, token, status)
             if status ~= 'approved' then return end
             local ok = exports.rm_job_creator:UseCapability(requesterSrc, 'bank.vault_open', { signoffToken = token, ... })
         end)
      WICHTIG: Der Callback-Event MUSS per AddEventHandler (nicht RegisterNetEvent) registriert werden,
      sonst koennten Clients ihn ausloesen. Das Token ist einmalig, an Charakter + Capability gebunden und laeuft ab.

    Schutz gegen Bypass: Antragsteller kann nicht selbst freigeben, gleiche Lizenz (Zweitaccount) ist
    ausgeschlossen, Freigebende muessen zum Zeitpunkt der Entscheidung berechtigt + im Dienst sein,
    optional in Reichweite; pro Person nur eine Stimme.
]]

JC.Signoff = { Pending = {}, Tokens = {} }
local S = JC.Signoff

function S.PeekToken(token, cid, cap)
    if type(token) ~= 'string' then return false end
    local t = S.Tokens[token]
    if not t or t.used or t.expires < os.time() then return false end
    return t.cid == cid and t.cap == cap
end

function S.ConsumeToken(token, cid, cap)
    if not S.PeekToken(token, cid, cap) then return false end
    S.Tokens[token].used = true
    S.Tokens[token] = nil
    return true
end

local function capLabel(cap)
    return (JC.CapRegistry[cap] or {}).label or cap
end

local function publicView(s)
    return {
        id = s.id, job = s.jobKey, jobLabel = JC.Jobs[s.jobKey] and JC.Jobs[s.jobKey].label or s.jobKey,
        capability = s.capability, capabilityLabel = capLabel(s.capability), requester = s.requesterName,
        summary = s.summary, approvals = #s.approvals, required = s.count, expiresIn = math.max(0, s.expiresAt - os.time()),
    }
end
S.PublicView = publicView

function S.IsEligible(s, src2)
    local P2 = JC.Players[src2]
    if not P2 then return false, 'not_loaded' end
    if P2.cid == s.requesterCid then return false, 'self_approval' end
    if s.requesterLicense and P2.license and s.requesterLicense == P2.license then return false, 'same_account' end
    for _, a in ipairs(s.approvals) do
        if a.cid == P2.cid or (a.license and a.license == P2.license) then return false, 'already_voted' end
    end
    local m = P2.memberships[s.approverJob]
    if not m or (m.status ~= 'active' and m.status ~= 'notice') then return false, 'not_member' end
    if m.grade < s.minGrade then return false, 'grade_too_low' end
    if not P2.duty[s.approverJob] then return false, 'not_on_duty' end
    local caps = JC.GetGradeCaps(s.approverJob, m.grade)
    if not caps['job.signoff_approve'] and not caps[s.capability] then return false, 'no_approve_right' end
    if s.radius and s.radius > 0 then
        local rsrc = JC.CidToSrc[s.requesterCid]
        if not rsrc or not RM.ArePlayersNear(rsrc, src2, s.radius) then return false, 'too_far' end
    end
    return true
end

--- Rueckgabe: ok, signoffId|reason
function S.Request(src, capName, payload, eventName, ctx)
    local P = JC.Players[src]
    if not P then return false, 'not_loaded' end
    eventName = RM.V.Str(eventName, 96, '^[%w_:%-%.]+$')
    if not eventName then return false, 'invalid_event' end
    ctx = type(ctx) == 'table' and ctx or {}
    ctx.signoffToken = nil
    local ok, reason, grant = JC.Caps.Evaluate(src, capName, ctx, { ignoreSignoff = true })
    if not ok then return false, reason end
    if not grant.params.signoff then return false, 'signoff_not_required' end
    local open = 0
    for _, s in pairs(S.Pending) do if s.requesterCid == P.cid then open = open + 1 end end
    if open >= 3 then return false, 'too_many_pending' end

    local p = grant.params
    local approverJob = RM.V.Key(p.signoff_job, 48) or grant.jobKey
    if not JC.Jobs[approverJob] then return false, 'approver_job_missing' end
    local id = RM.Crypto.Token():sub(1, 16)
    local cleanPayload = JC.SanitizeValue(type(payload) == 'table' and payload or { value = payload }) or {}
    local s = {
        id = id, jobKey = grant.jobKey, capability = capName, requesterCid = P.cid, requesterName = P.name,
        requesterLicense = P.license, payload = cleanPayload, eventName = eventName, approverJob = approverJob,
        minGrade = p.signoff_min_grade or 0, count = math.max(1, math.min(p.signoff_count or 1, 3)),
        radius = p.signoff_radius, approvals = {}, status = 'pending', createdAt = os.time(),
        expiresAt = os.time() + Config.Signoff.ExpireSeconds, resource = GetInvokingResource() or RM.Resource,
        summary = RM.V.Text(cleanPayload.summary, 160) or capLabel(capName),
    }
    S.Pending[id] = s
    MySQL.insert('INSERT INTO rm_job_signoffs (id, job_key, capability, requester_cid, payload, status, approvals) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { id, s.jobKey, capName, P.cid, RM.JsonEncode(cleanPayload), 'pending', '[]' })
    local notified = 0
    for osrc in pairs(JC.Players) do
        if S.IsEligible(s, osrc) then
            notified = notified + 1
            RM.Notify(osrc, ('Gegenzeichnung angefragt: %s (%s). /%s'):format(s.summary, P.name, Config.Commands.Signoffs), 'warning', 10000)
            TriggerClientEvent('rm_job_creator:signoffNew', osrc, publicView(s))
        end
    end
    RM.Notify(src, notified > 0 and ('Freigabe angefragt (%d moegliche Gegenzeichner).'):format(notified)
        or 'Freigabe angefragt - derzeit ist niemand Berechtigtes im Dienst.', notified > 0 and 'info' or 'warning', 7000)
    RM.Audit(src, 'jobs', 'signoff_requested', { id = id, capability = capName, approverJob = approverJob }, 1)
    return true, id
end

function S.Close(id, status, reason, deciderCid)
    local s = S.Pending[id]
    if not s then return end
    S.Pending[id] = nil
    s.status = status
    MySQL.update('UPDATE rm_job_signoffs SET status = ?, decided_by = ?, reason = ?, approvals = ?, decided_at = NOW() WHERE id = ?',
        { status, JC.NZ(deciderCid), tostring(reason or ''):sub(1, 255), RM.JsonEncode(s.approvals), id })
    local rsrc = JC.CidToSrc[s.requesterCid]
    local token
    if status == 'approved' then
        token = RM.Crypto.Token()
        S.Tokens[token] = { signoffId = id, cid = s.requesterCid, cap = s.capability, expires = os.time() + Config.Signoff.TokenTTLSeconds }
    end
    if rsrc then
        local msg = ({ approved = 'Freigabe ERTEILT', vetoed = 'Freigabe ABGELEHNT (Veto)', expired = 'Freigabe abgelaufen', cancelled = 'Freigabe abgebrochen' })[status] or status
        RM.Notify(rsrc, ('%s: %s'):format(msg, s.summary), status == 'approved' and 'success' or 'error', 8000)
    end
    -- Modul-Callback (serverseitig, nicht per Client ausloesbar)
    TriggerEvent(s.eventName, id, rsrc, s.payload, token, status)
    TriggerEvent('rm_job_creator:signoffClosed', id, s.capability, status)
    for osrc in pairs(JC.Players) do TriggerClientEvent('rm_job_creator:signoffClosed', osrc, id) end
end

function S.Decide(src, id, approve, reason)
    local s = S.Pending[id]
    if not s then return false, 'unknown_signoff' end
    if s.expiresAt < os.time() then
        S.Close(id, 'expired')
        return false, 'expired'
    end
    local ok, why = S.IsEligible(s, src)
    if not ok then
        RM.Audit(src, 'security', 'signoff_ineligible_vote', { id = id, reason = why }, (why == 'self_approval' or why == 'same_account') and 2 or 1)
        return false, why
    end
    local P2 = JC.Players[src]
    if approve then
        s.approvals[#s.approvals + 1] = { cid = P2.cid, license = P2.license, name = P2.name, at = os.time() }
        RM.Audit(src, 'jobs', 'signoff_approve', { id = id, capability = s.capability }, 1)
        if #s.approvals >= s.count then
            S.Close(id, 'approved', reason, P2.cid)
        else
            MySQL.update('UPDATE rm_job_signoffs SET approvals = ? WHERE id = ?', { RM.JsonEncode(s.approvals), id })
        end
    else
        RM.Audit(src, 'jobs', 'signoff_veto', { id = id, capability = s.capability, reason = reason }, 1)
        JC.AddAuditFlag(s.requesterCid, s.jobKey, 'signoff_vetoed', { capability = s.capability, by = P2.cid, reason = reason }, 0)
        S.Close(id, 'vetoed', reason, P2.cid)
    end
    return true
end

function S.ListFor(src)
    local out = {}
    for _, s in pairs(S.Pending) do
        if S.IsEligible(s, src) then out[#out + 1] = publicView(s) end
    end
    return out
end

function S.NotifyPendingFor(src)
    local n = #S.ListFor(src)
    if n > 0 then RM.Notify(src, ('%d offene Gegenzeichnung(en). /%s'):format(n, Config.Commands.Signoffs), 'info', 8000) end
end

CreateThread(function()
    while true do
        Wait(15000)
        local now = os.time()
        for id, s in pairs(S.Pending) do
            if s.expiresAt < now then S.Close(id, 'expired') end
        end
        for token, t in pairs(S.Tokens) do
            if t.expires < now then S.Tokens[token] = nil end
        end
    end
end)
