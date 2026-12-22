--[[
    rm_smuggler_tunnels :: server/main.lua
    Tunnel: Zustand, Sichtbarkeit (Eingaenge nur fuer Berechtigte), Durchgang, Schluessel, Instandsetzung, Tunnelsuche und Versiegelung.

    Geheimhaltung: Eingaenge stehen in server_config.lua (nicht an Clients verteilt). 'mine' liefert je Spieler nur:
      * Nutzer   : Tunnel der eigenen Bande (smuggle.tunnel_use aus dem Halter-Job) oder mit gueltigem Schluessel, wenn nutzbar
      * Erbauer  : smuggle.tunnel_build -> eigene Tunnel in jedem Zustand und herrenlose Tunnel ("Geruechte")
      * Gesetz   : law.tunnel_seal -> entdeckte und versiegelte Tunnel
]]

Tunnels = { Ready = false, Rows = {}, Busy = {} }
local TN = Tunnels
local C = Config
local SC = ServerConfig
local TLg = TunnelLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end
function TN.Audit(src, action, data, sev) RM.Audit(src, 'tunnels', action, data, sev or 0) end
function TN.Cid(src) return src and RM.GetCid(src) or nil end
function TN.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end

--- Recht + Job, aus dem es stammt
function TN.Cap(src, cap, ctx)
    local ok, why, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
    if not ok then return false, why or 'no_capability' end
    return true, type(sum) == 'table' and sum.job or nil
end
function TN.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
function TN.JobLabel(job)
    local d = job and job ~= '' and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, job)
    return d and d.label or (job ~= '' and job or 'niemand')
end
function TN.NotifyJob(job, msg, kind)
    if not job or job == '' then return end
    for _, id in ipairs(GetPlayers()) do
        local p = tonumber(id)
        if RM.SafeExport('rm_job_creator', 'IsMember', false, p, job) then RM.Notify(p, msg, kind or 'info', 9000) end
    end
end

function TN.Log(tunnel, kind, src, job)
    MySQL.insert('INSERT INTO rm_tunnel_log (tunnel, kind, cid, job, created_at) VALUES (?, ?, ?, ?, ?)', { tunnel, kind, src and TN.Cid(src) or '', job or '', now() })
end
function TN.Uses24h(tunnel)
    return TLg.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_tunnel_log WHERE tunnel = ? AND kind = 'travel' AND created_at >= ?", { tunnel, now() - 86400 }))
end

function TN.Save(id)
    local r = TN.Rows[id]
    MySQL.update([[UPDATE rm_tunnels SET owner_job = ?, status = ?, `condition` = ?, key_gen = ?, discovered_by = ?, discovered_at = ?, sealed_at = ?, repaired_at = ?
        WHERE id = ?]], { r.owner_job, r.status, r.condition, r.key_gen, r.discovered_by, r.discovered_at, r.sealed_at, r.repaired_at, id })
end

--- Rechte eines Spielers einmal abfragen (fuer mehrere Tunnel wiederverwendbar)
function TN.Ctx(src)
    local okB, jobB = TN.Cap(src, C.Access.BuildCap)
    local okU, jobU = TN.Cap(src, C.Access.UseCap)
    local keys = {}
    for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(it) == 'table' and it.name == C.Access.KeyItem and type(it.metadata) == 'table' then keys[#keys + 1] = it.metadata end
    end
    return { jobB = okB and jobB or nil, jobU = okU and jobU or nil, law = TN.Cap(src, C.Access.SealCap) == true, keys = keys }
end

--- Rolle eines Spielers fuer einen Tunnel: 'owner'|'key'|'builder'|'law'|nil (+ Job)
function TN.Role(src, id, ctx)
    local row = TN.Rows[id]
    if not row then return nil end
    ctx = ctx or TN.Ctx(src)
    if ctx.jobB and (row.owner_job == ctx.jobB or row.owner_job == '') then return 'builder', ctx.jobB end
    if ctx.jobU and row.owner_job ~= '' and row.owner_job == ctx.jobU then return 'owner', ctx.jobU end
    for _, meta in ipairs(ctx.keys) do
        if TLg.KeyValid(meta, id, row) then return 'key', ctx.jobU end
    end
    if ctx.law and (row.status == 'discovered' or row.status == 'sealed') then return 'law', nil end
    return nil
end

local STATUS = { hidden = 'verborgen', discovered = 'entdeckt', sealed = 'versiegelt', collapsed = 'eingestuerzt' }

function TN.View(id, role)
    local t, r = SC.Tunnels[id], TN.Rows[id]
    return { id = id, label = t.label, region = t.region, a = t.a, b = t.b, status = r.status, statusLabel = STATUS[r.status], condition = r.condition,
        owner = r.owner_job ~= '' and TN.JobLabel(r.owner_job) or nil, role = role, usable = TLg.Usable(r) }
end

function TN.Mine(src)
    local out = {}
    local ctx = TN.Ctx(src)
    for id in pairs(SC.Tunnels) do
        local role = TN.Role(src, id, ctx)
        if role and (role ~= 'key' or TLg.Usable(TN.Rows[id])) then out[#out + 1] = TN.View(id, role) end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end

--- Eingang, an dem der Spieler steht
function TN.EntranceOf(src)
    local pos = RM.GetCoords(src)
    for id, t in pairs(SC.Tunnels) do
        local side, dest = TLg.EntranceAt(pos, t, C.EntranceRadius)
        if side then return id, side, dest end
    end
    return nil
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Arbeit, Callbacks
---------------------------------------------------------------------------
function TN.Timed(src, seconds, label)
    if TN.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    TN.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + seconds * 1000
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
    end
    TN.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end
RM.RegisterCallback(RES .. ':cancel', function(src)
    local job = TN.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

function TN.Callback(name, handler, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not TN.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

TN.Callback('mine', function(src) return true, TN.Mine(src) end, { rate = 3, window = 10000 })

TN.Callback('open', function(src)
    local list = TN.Mine(src)
    local okL = TN.Cap(src, C.Access.SealCap)
    if #list == 0 and not okL then return false, 'no_tunnels' end
    local okB, jobB = TN.Cap(src, C.Access.BuildCap)
    for _, v in ipairs(list) do
        v.a, v.b = nil, nil -- Koordinaten zeigt das Buch nicht (die Eingaenge stehen als Punkte in der Welt)
        v.canKeys = okB and jobB ~= nil and TN.Rows[v.id].owner_job == jobB
    end
    return true, { tunnels = list, isLaw = okL, materials = C.Build.Materials }
end, { rate = 3, window = 10000 })

--- Moegliche Handlungen am Eingang
TN.Callback('entrance', function(src)
    local id, side = TN.EntranceOf(src)
    if not id then return false, 'no_entrance' end
    local role = TN.Role(src, id)
    if not role then return false, 'no_entrance' end
    local r = TN.Rows[id]
    local v = TN.View(id, role)
    v.a, v.b = nil, nil
    v.side = side
    v.actions = {
        travel = (role == 'owner' or role == 'key' or role == 'builder') and TLg.Usable(r),
        repair = role == 'builder' and TLg.CanRepair(r, select(2, TN.Cap(src, C.Access.BuildCap)), now(), C.Build.SealedBlockHours) == true,
        seal = role == 'law' and r.status == 'discovered',
    }
    v.materials = C.Build.Materials
    return true, v
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Durchgang
---------------------------------------------------------------------------
TN.Callback('travel', function(src)
    local id, _, dest = TN.EntranceOf(src)
    if not id then return false, 'no_entrance' end
    local role, job = TN.Role(src, id)
    if role ~= 'owner' and role ~= 'key' and role ~= 'builder' then return false, 'no_access' end
    if not TLg.Usable(TN.Rows[id]) then return false, 'not_usable' end
    if RM.SafeExport('rm_law', 'IsCuffed', false, src) then return false, 'cuffed' end
    if role == 'owner' then
        local okU, whyU = TN.Use(src, C.Access.UseCap, {})
        if not okU then return false, whyU end
    end
    local okT, whyT = TN.Timed(src, C.Travel.Seconds, 'Durch den Tunnel')
    if not okT then return false, whyT end
    return RM.WithLock('tunnel:' .. id, function()
        local r = TN.Rows[id]
        if not TLg.Usable(r) then return false, 'not_usable' end
        r.condition, r.status = TLg.Wear(r.condition, C.Travel.Wear, r.status)
        TN.Save(id)
        TN.Log(id, 'travel', src, job or '')
        MySQL.update("UPDATE rm_tunnel_runs SET used_tunnel = 1 WHERE cid = ? AND status = 'open'", { TN.Cid(src) })
        TriggerClientEvent(RES .. ':teleport', src, dest)
        if r.status == 'collapsed' then TN.NotifyJob(r.owner_job, ('Der %s ist eingestuerzt.'):format(SC.Tunnels[id].label), 'error') end
        return true, { condition = r.condition }
    end)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Instandsetzen (Erbauer)
---------------------------------------------------------------------------
local function hasMaterials(src)
    for _, m in ipairs(C.Build.Materials) do
        if (tonumber(RM.Bridge.GetItemCount(src, m.item)) or 0) < m.count then return false end
    end
    return true
end

TN.Callback('repair', function(src)
    local id = TN.EntranceOf(src)
    if not id then return false, 'no_entrance' end
    local okB, job = TN.Cap(src, C.Access.BuildCap)
    if not okB or not job then return false, 'no_capability' end
    local okR, whyR = TLg.CanRepair(TN.Rows[id], job, now(), C.Build.SealedBlockHours)
    if not okR then return false, whyR end
    if not hasMaterials(src) then return false, 'need_materials' end
    local okT, whyT = TN.Timed(src, C.Build.Seconds, 'Tunnel abstuetzen')
    if not okT then return false, whyT end
    return RM.WithLock('tunnel:' .. id, function()
        local r = TN.Rows[id]
        local ok2, why2 = TLg.CanRepair(r, job, now(), C.Build.SealedBlockHours)
        if not ok2 then return false, why2 end
        if not hasMaterials(src) then return false, 'need_materials' end
        local okU, whyU = TN.Use(src, C.Access.BuildCap, {})
        if not okU then return false, whyU end
        for _, m in ipairs(C.Build.Materials) do
            if not RM.Bridge.RemoveItem(src, m.item, m.count, nil, nil, 'tunnel_repair:' .. id) then return false, 'need_materials' end
        end
        local claimed = r.owner_job == ''
        r.owner_job = job
        -- Ein entdeckter Tunnel bleibt entdeckt (Abstuetzen versteckt ihn nicht wieder); eingestuerzt/versiegelt -> neu verborgen
        if r.status ~= 'discovered' then
            r.status = 'hidden'
            r.discovered_by, r.discovered_at = '', 0
        end
        r.condition, r.repaired_at = 100, now()
        if r.key_gen == 0 then r.key_gen = 1 end
        TN.Save(id)
        TN.Log(id, 'repair', src, job)
        TN.Audit(src, 'tunnel_repair', { tunnel = id, job = job, claimed = claimed }, 1)
        return true, { claimed = claimed }
    end)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Schluessel (Erbauer des Halters)
---------------------------------------------------------------------------
TN.Callback('issueKey', function(src, idArg)
    local id = RM.V.Key(idArg, 48)
    if not id or not SC.Tunnels[id] then return false, 'invalid_tunnel' end
    local okB, job = TN.Cap(src, C.Access.BuildCap)
    if not okB or not job or TN.Rows[id].owner_job ~= job then return false, 'no_capability' end
    local okCd = RM.Cooldown(src, 'tunnel:key', C.Access.KeyCooldownMinutes * 60000)
    if not okCd then return false, 'cooldown' end
    local r = TN.Rows[id]
    if r.key_gen == 0 then
        r.key_gen = 1
        TN.Save(id)
    end
    local ok = RM.Bridge.AddItem(src, C.Access.KeyItem, 1, { tunnel = id, gen = r.key_gen, label = 'Eiserner Schluessel', description = 'Passt in ein altes Schloss.' }, nil, 'tunnel_key:' .. id)
    if not ok then
        RM.ResetCooldown(src, 'tunnel:key')
        return false, 'cannot_carry'
    end
    TN.Audit(src, 'tunnel_key', { tunnel = id, gen = r.key_gen }, 1)
    return true
end, { rate = 2, window = 10000 })

TN.Callback('revokeKeys', function(src, idArg)
    local id = RM.V.Key(idArg, 48)
    if not id or not SC.Tunnels[id] then return false, 'invalid_tunnel' end
    local okB, job = TN.Cap(src, C.Access.BuildCap)
    if not okB or not job or TN.Rows[id].owner_job ~= job then return false, 'no_capability' end
    return RM.WithLock('tunnel:' .. id, function()
        TN.Rows[id].key_gen = TN.Rows[id].key_gen + 1
        TN.Save(id)
        TN.Audit(src, 'tunnel_keys_revoked', { tunnel = id }, 1)
        return true
    end)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Gesetz: Suchen und Versiegeln
---------------------------------------------------------------------------
TN.Callback('search', function(src)
    if not TN.Cap(src, C.Access.SealCap) then return false, 'no_capability' end
    local okCd = RM.Cooldown(src, 'tunnel:search', C.Search.CooldownSeconds * 1000)
    if not okCd then return false, 'cooldown' end
    local okT, whyT = TN.Timed(src, C.Search.Seconds, 'Gelaende absuchen')
    if not okT then return false, whyT end
    local pos = RM.GetCoords(src)
    if not pos then return false, 'not_loaded' end
    local okU, whyU = TN.Use(src, C.Access.SealCap, {})
    if not okU then return false, whyU end
    local bestId, bestD
    for id, t in pairs(SC.Tunnels) do
        local r = TN.Rows[id]
        if r.status == 'hidden' and r.owner_job ~= '' then
            local d = math.min(TLg.Dist(pos, t.a), TLg.Dist(pos, t.b))
            if d <= C.Search.Radius and (not bestD or d < bestD) then bestId, bestD = id, d end
        end
    end
    if not bestId then
        TN.Audit(src, 'tunnel_search', { found = false }, 0)
        return true, { found = false }
    end
    local chance = TLg.SearchChance(bestD, C.Search.Radius, TN.Uses24h(bestId), C.Search)
    if math.random() >= chance then
        TN.Audit(src, 'tunnel_search', { found = false, near = true }, 0)
        return true, { found = false, hint = true }
    end
    return RM.WithLock('tunnel:' .. bestId, function()
        local r = TN.Rows[bestId]
        if r.status ~= 'hidden' then return true, { found = false } end
        r.status, r.discovered_by, r.discovered_at = 'discovered', TN.Cid(src), now()
        TN.Save(bestId)
        TN.Log(bestId, 'discovered', src, '')
        RM.SafeExport('rm_law', 'NotifyLaw', false, 'Tunnel entdeckt', ('%s (%s) - Eingang markiert.'):format(SC.Tunnels[bestId].label, SC.Tunnels[bestId].region), pos)
        TN.Audit(src, 'tunnel_discovered', { tunnel = bestId }, 2)
        return true, { found = true, label = SC.Tunnels[bestId].label }
    end)
end, { rate = 2, window = 10000 })

TN.Callback('seal', function(src)
    local id = TN.EntranceOf(src)
    if not id then return false, 'no_entrance' end
    if not TN.Cap(src, C.Access.SealCap) then return false, 'no_capability' end
    if TN.Rows[id].status ~= 'discovered' then return false, 'not_discovered' end
    local okT, whyT = TN.Timed(src, C.Seal.Seconds, 'Tunnel versiegeln')
    if not okT then return false, whyT end
    return RM.WithLock('tunnel:' .. id, function()
        local r = TN.Rows[id]
        if r.status ~= 'discovered' then return false, 'not_discovered' end
        local okU, whyU = TN.Use(src, C.Access.SealCap, {})
        if not okU then return false, whyU end
        r.status, r.sealed_at = 'sealed', now()
        r.key_gen = r.key_gen + 1 -- alle Schluessel ungueltig
        TN.Save(id)
        TN.Log(id, 'sealed', src, '')
        TN.NotifyJob(r.owner_job, ('Der %s wurde vom Gesetz versiegelt.'):format(SC.Tunnels[id].label), 'error')
        TN.Audit(src, 'tunnel_sealed', { tunnel = id, owner = r.owner_job }, 2)
        return true
    end)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local job = TN.Busy[source]
    if job then job.cancelled = true end
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_smuggler_tunnels startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_smuggler_tunnels startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_tunnels.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    local rows = MySQL.query.await('SELECT * FROM rm_tunnels') or {}
    local byId = {}
    for _, r in ipairs(rows) do byId[r.id] = r end
    for id in pairs(SC.Tunnels) do
        local r = byId[id]
        if not r then
            MySQL.insert.await("INSERT IGNORE INTO rm_tunnels (id, status, `condition`) VALUES (?, 'collapsed', 0)", { id })
            r = { id = id, owner_job = '', status = 'collapsed', condition = 0, key_gen = 0, discovered_by = '', discovered_at = 0, sealed_at = 0, repaired_at = 0 }
        end
        for _, k in ipairs({ 'condition', 'key_gen', 'discovered_at', 'sealed_at', 'repaired_at' }) do r[k] = TLg.Int(r[k]) end
        r.owner_job = r.owner_job or ''
        r.discovered_by = r.discovered_by or ''
        TN.Rows[id] = r
    end
    for _, item in ipairs({ C.Access.KeyItem, C.Smuggling.CrateItem, C.Smuggling.DirtyItem }) do
        if not RM.SafeExport('rm_core_bridge', 'ItemExists', false, item) then RM.Log('WARN', 'rm_smuggler_tunnels: Gegenstand %s fehlt.', item) end
    end
    TN.Ready = true
    RM.Log('INFO', 'rm_smuggler_tunnels bereit (%d Tunnel).', RM.TableSize(SC.Tunnels))
    while true do
        Wait(60000)
        MySQL.update("UPDATE rm_tunnel_runs SET status = 'expired' WHERE status = 'open' AND started_at < ?", { now() - C.Smuggling.ExpireMinutes * 60 })
    end
end)
