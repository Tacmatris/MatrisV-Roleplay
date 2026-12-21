--[[
    rm_law :: server/main.lua
    Kern: Zustand, Hilfen, Lebenszyklus, Exports.

    Grundsaetze:
      * Rechte NUR ueber Capabilities des Job-Creators (law.*), nie ueber Job-Namen.
        UseCapability zaehlt Quoten, prueft Dienst, Zustaendigkeit, Mentor, Immunitaet und verbraucht Freigaben.
      * Jede Handlung: Rate-Limit (Callback), Abstand Beamter <-> Ziel, Zielzustand (gefesselt/tot), Lock je Ziel.
      * Zustaende (gefesselt, abgefuehrt, Aufgebot) setzt nur der Server ueber die Bridge (State-Bags, manipulationsgeschuetzt).
      * Gegenzeichnungen: Das Freigabe-Token wird an Beamten + Capability + Ziel gebunden gespeichert.
]]

Law = {
    Ready = false,
    Cuffed = {},      -- [targetSrc] = { by = src, byCid = cid, at = os.time() }
    Escort = {},      -- [targetSrc] = officerSrc
    Posse = {},       -- [memberCid] = { src, leaderCid, leaderName, job, expires }
    Jail = {},        -- [cid] = { src, station, cell, remaining, reason, lastTick, lastSave }
    Approvals = {},   -- [officerCid] = { [cap .. ':' .. targetCid] = { token, expires } }
    Signoffs = {},    -- [signoffId] = { kind, cap, requesterCid, data }
    SignoffHandlers = {},
    Hooks = { loaded = {}, dropped = {}, ready = {}, tick = {} },
}
local L = Law

function L.On(event, fn) table.insert(L.Hooks[event], fn) end
local function runHooks(event, ...)
    for _, fn in ipairs(L.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_law Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Allgemeine Hilfen
---------------------------------------------------------------------------
function L.Audit(src, action, data, sev) RM.Audit(src, 'law', action, data, sev or 0) end
function L.Cid(src) return src and RM.GetCid(src) or nil end
function L.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function L.SrcOf(cid)
    if type(cid) ~= 'string' then return nil end
    return RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid)
end
function L.Money(c) return RM.FormatMoney(c) end

--- Ziel-Server-ID pruefen: geladen, nicht man selbst, in Reichweite
function L.Target(src, target, maxDist)
    target = RM.V.ServerId(target)
    if not target then return nil, 'invalid_target' end
    if target == src then return nil, 'self' end
    if not RM.IsPlayerLoaded(target) then return nil, 'target_not_loaded' end
    if not RM.ArePlayersNear(src, target, maxDist or (Config.ActionDistance + 0.5)) then return nil, 'too_far' end
    return target
end

function L.ValidCid(cid)
    return RM.V.Str(cid, 64, '^[%w_%-:%.]+$')
end

function L.PersonName(cid)
    local src = L.SrcOf(cid)
    if src then return L.Name(src) end
    return MySQL.scalar.await('SELECT name FROM rm_law_people WHERE cid = ?', { cid })
end

function L.TouchPerson(src)
    local cid = L.Cid(src)
    if not cid then return end
    MySQL.insert('INSERT INTO rm_law_people (cid, name) VALUES (?, ?) ON DUPLICATE KEY UPDATE name = VALUES(name), last_seen = CURRENT_TIMESTAMP',
        { cid, L.Name(src):sub(1, 64) })
end

--- Eintrag in der Personenakte
function L.AddRecord(cid, kind, summary, data, officerSrc, job)
    if type(cid) ~= 'string' then return end
    MySQL.insert('INSERT INTO rm_law_records (cid, kind, summary, data, officer_cid, officer_name, job) VALUES (?, ?, ?, ?, ?, ?, ?)', {
        cid, tostring(kind):sub(1, 24), RM.V.Text(summary, 255) or '', RM.JsonEncode(data or {}),
        officerSrc and (L.Cid(officerSrc) or '') or '', officerSrc and L.Name(officerSrc):sub(1, 64) or 'System', job or '',
    })
end

function L.CityOf(src)
    return RM.SafeExport('rm_core_bridge', 'GetPlayerCity', 'state', src) or 'state'
end

---------------------------------------------------------------------------
-- Rechte
---------------------------------------------------------------------------
function L.Has(src, cap, ctx)
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
end

function L.HasAny(src, caps, ctx)
    for _, c in ipairs(caps) do
        if L.Has(src, c, ctx) then return true, c end
    end
    return false
end

function L.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

function L.IsOfficer(src) return (L.HasAny(src, Config.Access.Officer)) end
function L.IsHunter(src) return (L.HasAny(src, Config.Access.Hunter)) end

--- Capability nutzen, ersatzweise als Mitglied eines Aufgebots (nur erlaubte Handlungen).
function L.UseOrPosse(src, cap, ctx, action)
    local p = L.PosseOf(src)
    if not p or L.Has(src, cap, ctx) then return L.Use(src, cap, ctx) end
    local leader = L.SrcOf(p.leaderCid)
    local dist
    if leader then
        local a, b = RM.GetCoords(src), RM.GetCoords(leader)
        if a and b then dist = #(a - b) end
    end
    local ok, why = LawLogic.PosseMayAct({
        expires = p.expires, distance = dist,
        leaderOnDuty = leader and RM.SafeExport('rm_job_creator', 'IsOnDuty', false, leader, p.job) or false,
    }, action, os.time(), Config.Posse)
    if not ok then return false, why end
    if ctx and ctx.target and RM.SafeExport('rm_job_creator', 'HasImmunity', false, ctx.target, 'detain', leader) then
        return false, 'target_immune'
    end
    L.Audit(src, 'posse_action', { action = action, leader = p.leaderCid, target = ctx and ctx.target }, 1)
    return true, nil, { source = 'posse', job = p.job, grade = -1, params = {} }
end

---------------------------------------------------------------------------
-- Dienststellen
---------------------------------------------------------------------------
--- kind: desk | armory | evidence | release | handover | cells. Rueckgabe: id, station, cellIndex
function L.StationNear(src, kind, extra)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    local r = Config.StationRadius + (extra or 1.5)
    for id, st in pairs(Config.Stations) do
        local p = st[kind]
        if kind == 'cells' and type(p) == 'table' then
            for i, c in ipairs(p) do
                if #(pc - c) <= r then return id, st, i end
            end
        elseif p and #(pc - p) <= r then
            return id, st
        end
    end
    return nil
end

--- Irgendwo in der Dienststelle (Schreibtisch oder Zellentrakt) im Umkreis `radius`
function L.InStation(src, radius)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, st in pairs(Config.Stations) do
        if #(pc - st.desk) <= radius then return id, st end
        for _, c in ipairs(st.cells or {}) do
            if #(pc - c) <= radius then return id, st end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Zustaende: gefesselt / abgefuehrt
---------------------------------------------------------------------------
function L.SetState(src, key, value)
    return RM.SafeExport('rm_core_bridge', 'SetPlayerState', false, src, key, value)
end

function L.StopEscort(target)
    if L.Escort[target] == nil then return end
    L.Escort[target] = nil
    L.SetState(target, 'rm_escorted_by', false)
end

function L.SetCuffed(target, on, bySrc)
    if on then
        L.Cuffed[target] = { by = bySrc, byCid = L.Cid(bySrc), at = os.time(), cid = L.Cid(target) }
    else
        L.Cuffed[target] = nil
        L.StopEscort(target)
    end
    L.SetState(target, 'rm_cuffed', on and true or false)
    if GetPlayerName(target) then
        local st = Player(target).state
        st:set('invBusy', on and true or false, true)     -- ox_inventory: kein Inventar / keine Hotkeys
        st:set('canUseWeapons', not on, true)            -- ox_inventory: entwaffnen
    end
end

function L.IsCuffed(src) return L.Cuffed[src] ~= nil end

---------------------------------------------------------------------------
-- Aufgebot
---------------------------------------------------------------------------
function L.EndPosse(cid, reason)
    local p = L.Posse[cid]
    if not p then return end
    L.Posse[cid] = nil
    if p.src and GetPlayerName(p.src) then
        L.SetState(p.src, 'rm_posse', false)
        RM.Notify(p.src, reason == 'expired' and 'Dein Aufgebot ist beendet (Zeit abgelaufen).' or 'Du gehoerst nicht mehr zum Aufgebot.', 'info')
    end
end

function L.PosseOf(src)
    local cid = L.Cid(src)
    local p = cid and L.Posse[cid]
    if not p then return nil end
    if p.expires <= os.time() then
        L.EndPosse(cid, 'expired')
        return nil
    end
    return p
end

---------------------------------------------------------------------------
-- Gegenzeichnung (Double-Signoff) ueber den Job-Creator
---------------------------------------------------------------------------
function L.StoreApproval(cid, key, token)
    L.Approvals[cid] = L.Approvals[cid] or {}
    L.Approvals[cid][key] = { token = token, expires = os.time() + Config.ApprovalSeconds }
end

function L.TakeApproval(cid, key)
    local bucket = cid and L.Approvals[cid]
    local a = bucket and bucket[key]
    if not a then return nil end
    bucket[key] = nil
    if a.expires < os.time() then return nil end
    return a.token
end

--- Fordert eine Freigabe an. data wird serverseitig gehalten (nicht aus dem Payload rekonstruiert).
function L.RequestSignoff(src, cap, kind, data, summary, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    local ok, idOrReason = RM.Jobs.RequestSignoff(src, cap, { summary = summary, kind = kind }, 'rm_law:signoff', ctx or {})
    if not ok then return false, idOrReason end
    L.Signoffs[idOrReason] = { kind = kind, cap = cap, requesterCid = L.Cid(src), data = data or {}, created = os.time() }
    L.Audit(src, 'signoff_requested', { kind = kind, cap = cap, id = idOrReason }, 1)
    return true, idOrReason
end

-- Nur serverseitig (AddEventHandler, kein RegisterNetEvent) -> nicht vom Client ausloesbar
AddEventHandler('rm_law:signoff', function(id, rsrc, _, token, status)
    local s = L.Signoffs[id]
    if not s then return end
    L.Signoffs[id] = nil
    if status ~= 'approved' or not token then return end
    local handler = L.SignoffHandlers[s.kind]
    if handler then
        local ok, err = pcall(handler, s, rsrc, token)
        if not ok then RM.Log('ERROR', 'rm_law Freigabe %s: %s', s.kind, tostring(err)) end
        return
    end
    -- Standard: Freigabe fuer den naechsten Versuch des Beamten am selben Ziel bereitlegen
    L.StoreApproval(s.requesterCid, s.cap .. ':' .. tostring(s.data.targetCid or ''), token)
    if rsrc then
        RM.Notify(rsrc, ('Freigabe erteilt - Handlung innerhalb von %d Sekunden erneut ausfuehren.'):format(Config.ApprovalSeconds), 'success', 8000)
    end
end)

---------------------------------------------------------------------------
-- Callback-Wrapper: Bereitschaft + einheitliche Fehler
---------------------------------------------------------------------------
function L.Callback(name, handler, opts)
    RM.RegisterCallback('rm_law:' .. name, function(src, ...)
        if not L.Ready then return false, 'not_ready' end
        return handler(src, ...)
    end, opts)
end

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('rm:playerLoaded', function(src)
    if not L.Ready then return end
    L.TouchPerson(src)
    runHooks('loaded', src, L.Cid(src))
end)

AddEventHandler('rm:playerUnloaded', function(src, cid)
    runHooks('dropped', src, cid)
end)

AddEventHandler('playerDropped', function()
    local src = source
    local cid = L.Cid(src)
    runHooks('dropped', src, cid)
end)

-- Aufraeumen je Spieler (laeuft bei Unload und Disconnect; idempotent)
L.CuffedOnDrop = {}   -- [cid] = Zeitpunkt (Ausloggen in Fesseln -> beim naechsten Login wieder gefesselt)

L.On('dropped', function(src, cid)
    local c = L.Cuffed[src]
    if c and c.cid then
        L.CuffedOnDrop[c.cid] = os.time()
        L.AddRecord(c.cid, 'combat_log', 'In Fesseln ausgeloggt', {}, nil, '')
        L.Audit(src, 'logout_while_cuffed', { cid = c.cid }, 1)
    end
    L.Cuffed[src] = nil
    L.Escort[src] = nil
    for target, officer in pairs(L.Escort) do
        if officer == src then L.StopEscort(target) end
    end
    if cid then
        L.Approvals[cid] = nil
        if L.Posse[cid] then L.Posse[cid] = nil end
        for mcid, p in pairs(L.Posse) do
            if p.leaderCid == cid then L.EndPosse(mcid, 'leader_left') end
        end
    end
end)

L.On('loaded', function(src, cid)
    local t = cid and L.CuffedOnDrop[cid]
    if not t then return end
    L.CuffedOnDrop[cid] = nil
    if os.time() - t > 1800 then return end
    SetTimeout(6000, function()
        if GetPlayerName(src) and not (L.JailOf and L.JailOf(src)) then
            L.SetCuffed(src, true, nil)
            RM.Notify(src, 'Du hast dich in Fesseln ausgeloggt - du bist weiterhin gefesselt.', 'warning', 8000)
        end
    end)
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_law startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_law startet nicht (Rechte kommen nur von dort).')
        return
    end
    if not RM.WaitForResource('ox_inventory', 60000) then
        RM.Log('WARN', 'ox_inventory laeuft nicht - Durchsuchen/Ausruestung eingeschraenkt.')
    end
    if not RM.RunMigrations({ 'sql/001_law.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    L.Ready = true
    runHooks('ready')
    -- Bereits verbundene Spieler (Ressourcen-Neustart)
    for _, p in ipairs(RM.SafeExport('rm_core_bridge', 'GetLoadedPlayers', {}) or {}) do
        L.TouchPerson(p.source)
        runHooks('loaded', p.source, p.cid)
    end
    RM.Log('INFO', 'rm_law bereit (%d Dienststellen).', RM.TableSize(Config.Stations))
end)

-- Sekundentakt fuer Haft/Abfuehren (nur Arbeit, wenn es etwas zu tun gibt)
CreateThread(function()
    while true do
        Wait(1000)
        if L.Ready then runHooks('tick', os.time()) end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    for target in pairs(L.Cuffed) do
        if GetPlayerName(target) then
            local st = Player(target).state
            st:set('invBusy', false, true)
            st:set('canUseWeapons', true, true)
        end
    end
end)

---------------------------------------------------------------------------
-- Exports (fuer rm_justice_crime, rm_doctor, rm_gangs_turf ...)
---------------------------------------------------------------------------
exports('IsCuffed', function(src) return L.Cuffed[tonumber(src)] ~= nil end)
exports('IsEscorted', function(src) return L.Escort[tonumber(src)] ~= nil end)
--- Anzahl Akteneintraege bestimmter Arten in den letzten `days` Tagen (z. B. fuer Waffenscheine: sauberes Fuehrungszeugnis)
exports('GetRecordCount', function(cid, kinds, days)
    if not L.ValidCid(cid) or type(kinds) ~= 'table' then return 0 end
    local list = {}
    for _, k in ipairs(kinds) do
        if RM.V.Key(k, 24) then list[#list + 1] = k end
        if #list >= 16 then break end
    end
    if #list == 0 then return 0 end
    days = math.max(1, math.min(3650, math.floor(tonumber(days) or 30)))
    local params = { cid }
    for _, k in ipairs(list) do params[#params + 1] = k end
    params[#params + 1] = days
    local n = MySQL.scalar.await(('SELECT COUNT(*) FROM rm_law_records WHERE cid = ? AND kind IN (%s) AND created_at >= NOW() - INTERVAL ? DAY')
        :format(('?,'):rep(#list):sub(1, -2)), params)
    return tonumber(n) or 0
end)
exports('AddRecord', function(cid, kind, summary, data, job)
    if not L.ValidCid(cid) or not RM.V.Key(kind, 24) then return false end
    L.AddRecord(cid, kind, summary, type(data) == 'table' and data or {}, nil, RM.V.Key(job, 64) or GetInvokingResource() or '')
    return true
end)
