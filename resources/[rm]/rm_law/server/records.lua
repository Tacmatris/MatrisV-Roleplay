--[[
    rm_law :: server/records.lua
    Lesezugriffe fuer das Dienstbuch (NUI). Sichtbarkeit nach Capabilities:
      Officer (Config.Access.Officer): alles.  Hunter (Config.Access.Hunter): Fahndungen + Kopfgelder.
      Buerger: nur eigene Bussgelder.
]]

local L = Law
local C = Config

local function hasOrSignoff(src, cap)
    local ok, r = L.Has(src, cap)
    return ok == true or r == 'signoff_required'
end

local function capFlags(src)
    return {
        wanted = L.Has(src, 'law.wanted_set') == true,
        warrant = hasOrSignoff(src, 'law.warrant_issue'),
        bounty = L.Has(src, 'law.bounty_post') == true,
        fine = L.Has(src, 'law.fine') == true,
        jail = L.Has(src, 'law.jail') == true,
        armory = L.Has(src, 'law.armory') == true,
        posse = L.Has(src, 'law.posse') == true,
    }
end

local function wantedList(limit)
    return MySQL.query.await([[SELECT id, cid, name, reason, level, job, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_law_wanted WHERE status = 'active' ORDER BY level DESC, id DESC LIMIT ?]], { limit or 100 }) or {}
end

local function bountyList(limit)
    return MySQL.query.await([[SELECT id, cid, name, amount, reason, job, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_law_bounties WHERE status = 'open' ORDER BY amount DESC LIMIT ?]], { limit or 100 }) or {}
end

local function warrantList(limit)
    return MySQL.query.await([[SELECT id, cid, name, wtype, reason, job, serial, expires_at AS expires, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_law_warrants WHERE status = 'active' ORDER BY id DESC LIMIT ?]], { limit or 100 }) or {}
end

local function jailList()
    local rows = MySQL.query.await('SELECT cid, name, station, cell, remaining_sec, reason, UNIX_TIMESTAMP(jailed_at) AS jailed FROM rm_law_jail ORDER BY jailed_at DESC') or {}
    for _, r in ipairs(rows) do
        local live = L.Jail[r.cid]
        if live then r.remaining_sec = live.remaining end
        r.online = live ~= nil
        r.stationLabel = (C.Stations[r.station] or {}).label or r.station
    end
    return rows
end

local function fineList(limit)
    return MySQL.query.await([[SELECT id, cid, name, amount, reason, city, job, officer_name, status, due_at, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_law_fines WHERE status IN ('open','overdue') ORDER BY status DESC, id DESC LIMIT ?]], { limit or 100 }) or {}
end

L.Callback('dashboard', function(src)
    local officer, hunter = L.IsOfficer(src), L.IsHunter(src)
    if not officer and not hunter then return false, 'no_capability' end
    local data = {
        officer = officer, hunter = hunter, caps = capFlags(src), me = L.Name(src),
        wanted = wantedList(), bounties = bountyList(),
        warrants = officer and warrantList() or {}, jail = officer and jailList() or {}, fines = officer and fineList() or {},
        maxWanted = C.Wanted.MaxLevel, maxJail = C.Jail.MaxMinutes, minBounty = C.Bounty.MinAmount,
        commands = C.Commands,
    }
    if data.caps.armory then
        local eq = MySQL.query.await("SELECT id, item, serial, UNIX_TIMESTAMP(issued_at) AS issued FROM rm_law_equipment WHERE cid = ? AND status = 'issued'", { L.Cid(src) }) or {}
        for _, r in ipairs(eq) do
            local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, r.item)
            r.label = d and d.label or r.item
        end
        data.equipment = eq
    end
    return true, data
end, { rate = 6, window = 10000 })

L.Callback('personSearch', function(src, query)
    if not L.IsOfficer(src) then return false, 'no_capability' end
    local q = RM.V.Text(query, 48)
    if not q or #q < 2 then return false, 'query_too_short' end
    local esc = q:gsub('[\\%%_]', '\\%0')
    local rows = MySQL.query.await([[SELECT cid, name, UNIX_TIMESTAMP(last_seen) AS seen FROM rm_law_people
        WHERE name LIKE ? ESCAPE '\\' OR cid = ? ORDER BY last_seen DESC LIMIT 25]], { '%' .. esc .. '%', q }) or {}
    for _, r in ipairs(rows) do
        r.wanted = L.WantedCache[r.cid] or 0
        r.warrant = L.HasWarrant(r.cid, nil)
        r.online = L.SrcOf(r.cid) ~= nil
    end
    return true, rows
end, { rate = 8, window = 10000 })

L.Callback('personFile', function(src, cidArg)
    if not L.IsOfficer(src) then return false, 'no_capability' end
    local cid = L.ValidCid(cidArg)
    if not cid then return false, 'invalid_args' end
    local person = MySQL.single.await('SELECT cid, name, UNIX_TIMESTAMP(last_seen) AS seen FROM rm_law_people WHERE cid = ?', { cid })
    if not person then return false, 'unknown_person' end
    person.online = L.SrcOf(cid) ~= nil
    person.wanted = L.WantedCache[cid] or 0
    local docs = RM.SafeExport('rm_core_bridge', 'ListDocuments', {}, cid, nil, 30) or {}
    for _, d in ipairs(docs) do
        d.statusLabel = RM.SafeExport('rm_core_bridge', 'GetDocumentStatusLabel', d.status, d.status)
        d.issued_at = tonumber(d.issued_at)
        d.valid_until = tonumber(d.valid_until)
    end
    L.Audit(src, 'file_viewed', { cid = cid }, 0)
    return true, {
        person = person,
        records = MySQL.query.await('SELECT id, kind, summary, officer_name, job, UNIX_TIMESTAMP(created_at) AS created FROM rm_law_records WHERE cid = ? ORDER BY id DESC LIMIT 60', { cid }) or {},
        fines = MySQL.query.await('SELECT id, amount, reason, status, due_at, officer_name, UNIX_TIMESTAMP(created_at) AS created FROM rm_law_fines WHERE cid = ? ORDER BY id DESC LIMIT 30', { cid }) or {},
        wanted = MySQL.query.await("SELECT id, level, reason, UNIX_TIMESTAMP(created_at) AS created FROM rm_law_wanted WHERE cid = ? AND status = 'active' ORDER BY id DESC", { cid }) or {},
        warrants = MySQL.query.await('SELECT id, wtype, reason, status, expires_at AS expires, UNIX_TIMESTAMP(created_at) AS created FROM rm_law_warrants WHERE cid = ? ORDER BY id DESC LIMIT 20', { cid }) or {},
        bounties = MySQL.query.await('SELECT id, amount, reason, status, UNIX_TIMESTAMP(created_at) AS created FROM rm_law_bounties WHERE cid = ? ORDER BY id DESC LIMIT 20', { cid }) or {},
        jail = MySQL.single.await('SELECT station, remaining_sec, reason FROM rm_law_jail WHERE cid = ?', { cid }),
        documents = docs,
        caps = capFlags(src),
    }
end, { rate = 8, window = 10000 })

L.Callback('addNote', function(src, cidArg, textArg)
    if not L.IsOfficer(src) then return false, 'no_capability' end
    local cid = L.ValidCid(cidArg)
    local text = RM.V.Text(textArg, 255)
    if not cid or not text or #text < 3 then return false, 'invalid_args' end
    if not L.PersonName(cid) then return false, 'unknown_person' end
    local job = (RM.SafeExport('rm_job_creator', 'GetRealJob', nil, src) or {}).name
    L.AddRecord(cid, 'note', text, {}, src, job)
    return true
end, { rate = 4, window = 10000 })

L.Callback('myFines', function(src)
    local cid = L.Cid(src)
    local rows = MySQL.query.await([[SELECT id, amount, reason, status, due_at, officer_name, UNIX_TIMESTAMP(created_at) AS created
        FROM rm_law_fines WHERE cid = ? AND (status IN ('open','overdue') OR created_at > NOW() - INTERVAL 30 DAY)
        ORDER BY FIELD(status, 'overdue', 'open', 'paid', 'cancelled'), id DESC LIMIT 40]], { cid }) or {}
    local stationId, st = L.StationNear(src, 'desk', 1.5)
    return true, { fines = rows, atDesk = stationId ~= nil, station = st and st.label or nil, now = os.time() }
end, { rate = 6, window = 10000 })

--- Anzeige-Profil fuer den Client (welche Optionen eingeblendet werden). Der Server prueft jede Handlung erneut.
L.Callback('profile', function(src)
    local maxLevel = RM.SafeExport('rm_job_creator', 'GetSearchLevel', 0, src, {}) or 0
    local posse = L.PosseOf(src)
    return true, {
        officer = L.IsOfficer(src), hunter = L.IsHunter(src),
        cuff = L.Has(src, 'law.cuff') == true or posse ~= nil,
        escort = L.Has(src, 'law.escort') == true or posse ~= nil,
        search = maxLevel, warrantless = maxLevel >= 4,
        docs = L.Has(src, 'law.inspect_documents') == true,
        fine = L.Has(src, 'law.fine') == true,
        jail = L.Has(src, 'law.jail') == true,
        posse = L.Has(src, 'law.posse') == true,
        override = hasOrSignoff(src, 'law.override_immunity'),
        handover = (L.HasAny(src, C.Bounty.HunterCaps)) == true,
        armory = L.Has(src, 'law.armory') == true,
        evidence = L.Has(src, 'law.seize') == true,
        posseLeader = posse and posse.leaderName or nil,
    }
end, { rate = 10, window = 10000 })
