--[[
    rm_gangs_turf :: server/war.lua
    Angesagter Revierkrieg: gang.turf_war + Rivalitaetsquote (CheckActivityRule 'turf_war') -> Vorlauf (Ankuendigung an beide
    Banden und das Gesetz) -> Wertung durch Praesenz (lebende Mitglieder im Dienst in der Zone, gedeckelt) -> Sieger uebernimmt.
    Keine Wertung von Toetungen (kein Anreiz zum Abschlachten, kein Client-Wert). Ein Krieg je Zone, eine Bande in hoechstens einem Krieg.
]]

local T = Turf
local C = Config
local TL = TurfLogic

local function now() return os.time() end

T.Wars = {}   -- [zone] = row (prep|active)

function T.WarIn(zone) return T.Wars[zone] end
local function gangAtWar(job)
    for _, w in pairs(T.Wars) do if w.attacker == job or w.defender == job then return true end end
    return false
end

local function saveWar(w)
    MySQL.update('UPDATE rm_turf_wars SET status = ?, score = ?, winner = ? WHERE id = ?', { w.status, RM.JsonEncode(w.score), w.winner or '', w.id })
end

T.On('ready', function()
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_turf_wars WHERE status IN ('prep','active')") or {}) do
        if C.Zones[r.zone] then
            local score = RM.JsonDecode(r.score, {})
            r.id = TL.Int(r.id)
            r.starts_at, r.ends_at = TL.Int(r.starts_at), TL.Int(r.ends_at)
            r.score = type(score) == 'table' and score or {}
            T.Wars[r.zone] = r
        else
            MySQL.update("UPDATE rm_turf_wars SET status = 'cancelled' WHERE id = ?", { r.id })
        end
    end
end)

--- Beteiligte (online, im Dienst) beider Seiten
local function sideCount(job)
    return #(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, job) or {})
end

T.Callback('declareWar', function(src, zoneArg)
    local id = RM.V.Key(zoneArg, 48)
    local cfg = id and C.Zones[id]
    if not cfg then return false, 'invalid_zone' end
    if not TL.InZone(RM.GetCoords(src), cfg) then return false, 'not_in_zone' end
    local job, why = T.CapJob(src, 'gang.turf_war')
    if not job then return false, why end
    return RM.WithLock('turf:' .. id, function()
        local z = T.Zones[id]
        if not z.owner then return false, 'zone_free' end
        if z.owner == job then return false, 'already_owner' end
        if T.Wars[id] then return false, 'war_running' end
        if gangAtWar(job) or gangAtWar(z.owner) then return false, 'gang_at_war' end
        local t = now()
        if z.lastWarAt > 0 and t < z.lastWarAt + C.War.ZoneCooldownHours * 3600 then return false, 'zone_cooldown', { left = z.lastWarAt + C.War.ZoneCooldownHours * 3600 - t } end
        if TL.Int(z.inf[job]) < C.War.MinInfluence then return false, 'not_enough_influence' end
        local participants = sideCount(job) + sideCount(z.owner)
        local okRule, whyRule, info = RM.SafeExport('rm_job_creator', 'CheckActivityRule', true, 'turf_war', participants)
        if not okRule then return false, whyRule, info end
        local okU, whyU = T.Use(src, 'gang.turf_war', {})
        if not okU then return false, whyU end
        local starts = t + C.War.PrepMinutes * 60
        local ends = starts + C.War.DurationMinutes * 60
        local wid = MySQL.insert.await("INSERT INTO rm_turf_wars (zone, attacker, defender, declared_by, status, starts_at, ends_at, score, created_at) VALUES (?, ?, ?, ?, 'prep', ?, ?, '{}', ?)",
            { id, job, z.owner, T.Cid(src), starts, ends, t })
        if not wid then return false, 'db_error' end
        T.Wars[id] = { id = wid, zone = id, attacker = job, defender = z.owner, status = 'prep', starts_at = starts, ends_at = ends, score = { attacker = 0, defender = 0 } }
        T.Sync()
        T.Log(id, 'war_declared', job, z.owner)
        local when = os.date('%H:%M', starts)
        T.NotifyGang(job, ('Revierkrieg um %s gegen %s ab %s Uhr. Haltet die Stellung!'):format(cfg.label, T.JobLabel(z.owner), when), 'warning')
        T.NotifyGang(z.owner, ('%s greift euer Revier %s an - ab %s Uhr!'):format(T.JobLabel(job), cfg.label, when), 'error')
        T.NotifyLaw('Bandenkrieg angekuendigt', ('%s: %s gegen %s ab %s Uhr.'):format(cfg.label, T.JobLabel(job), T.JobLabel(z.owner), when), cfg.center)
        T.Audit(src, 'war_declare', { zone = id, attacker = job, defender = z.owner, participants = participants }, 2)
        return true, T.OpenData(src)
    end)
end, { rate = 2, window = 10000 })

local function presence(job, zone)
    local n = 0
    for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, job) or {}) do
        if not RM.SafeExport('rm_core_bridge', 'IsDead', false, p.source) and TL.InZone(RM.GetCoords(p.source), zone) then n = n + 1 end
    end
    return n
end

local function finish(w)
    local cfg = C.Zones[w.zone]
    local z = T.Zones[w.zone]
    local winner = TL.Winner(w.score, w.attacker, w.defender)
    local loser = winner == w.attacker and w.defender or w.attacker
    w.status, w.winner = 'done', winner
    saveWar(w)
    T.Wars[w.zone] = nil
    z.owner = winner
    z.claimedAt = winner == w.attacker and now() or z.claimedAt
    z.lastWarAt = now()
    z.inf[winner] = math.max(TL.Int(z.inf[winner]), C.War.WinnerInfluence)
    z.inf[loser] = math.min(TL.Int(z.inf[loser]), C.War.LoserInfluence)
    T.Save(w.zone)
    T.Sync()
    T.Log(w.zone, 'war_end', winner, ('%d:%d'):format(TL.Int(w.score.attacker), TL.Int(w.score.defender)))
    local msg = ('Revierkrieg um %s beendet: %s haelt das Revier (%d : %d).'):format(cfg.label, T.JobLabel(winner), TL.Int(w.score.attacker), TL.Int(w.score.defender))
    T.NotifyGang(w.attacker, msg, winner == w.attacker and 'success' or 'error')
    T.NotifyGang(w.defender, msg, winner == w.defender and 'success' or 'error')
    T.NotifyLaw('Bandenkrieg beendet', msg, cfg.center)
    T.Audit(nil, 'war_end', { zone = w.zone, winner = winner, score = w.score }, 1)
end

local lastWarTick = 0
T.On('tick', function(t)
    if not next(T.Wars) or t - lastWarTick < C.War.TickSeconds then return end
    lastWarTick = t
    for zone, w in pairs(T.Wars) do
        local cfg = C.Zones[zone]
        if w.status == 'prep' and t >= w.starts_at then
            w.status = 'active'
            saveWar(w)
            T.Sync()
            T.NotifyGang(w.attacker, ('Der Kampf um %s beginnt!'):format(cfg.label), 'warning')
            T.NotifyGang(w.defender, ('Der Kampf um %s beginnt!'):format(cfg.label), 'warning')
        elseif w.status == 'active' then
            TL.Score(w.score, 'attacker', presence(w.attacker, cfg), C.War.MaxCountedPerSide)
            TL.Score(w.score, 'defender', presence(w.defender, cfg), C.War.MaxCountedPerSide)
            if t >= w.ends_at then finish(w) else saveWar(w) end
        end
    end
end)

exports('IsAtWar', function(zoneId) return T.Wars[zoneId] ~= nil end)
