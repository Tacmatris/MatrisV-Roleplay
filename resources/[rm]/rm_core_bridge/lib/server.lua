--[[
    rm_core_bridge :: lib/server.lua
    Server-Bibliothek fuer ALLE rm_* Ressourcen.
    Einbinden per:
        server_scripts { '@oxmysql/lib/MySQL.lua', '@rm_core_bridge/lib/server.lua', ... }
    (lib/shared.lua muss vorher als shared_script geladen sein)

    Bietet:
      * Export-Proxys:  RM.Bridge, RM.Jobs, RM.Inventory (lokale Abkuerzung in der eigenen Ressource)
      * Sichere Callbacks mit Rate-Limit, Lade-Check, Admin-Check und pcall-Schutz
      * Rate-Limits, Cooldowns, Locks, Distanz-Pruefungen (OneSync)
      * SQL-Migrationen (CREATE TABLE IF NOT EXISTS, Checksummen-Tracking)
]]

assert(RM, 'rm_core_bridge/lib/shared.lua muss vor lib/server.lua geladen werden')

---------------------------------------------------------------------------
-- Export-Proxys
---------------------------------------------------------------------------

local function makeProxy(resource, localApiName)
    return setmetatable({}, {
        __index = function(self, fnName)
            local f = function(...)
                if RM.Resource == resource then
                    local api = rawget(_G, localApiName)
                    if api and api[fnName] then return api[fnName](...) end
                end
                local e = exports[resource]
                return e[fnName](e, ...)
            end
            rawset(self, fnName, f)
            return f
        end
    })
end

RM.Bridge = makeProxy('rm_core_bridge', 'BridgeAPI')
RM.Jobs = makeProxy('rm_job_creator', 'JobsAPI')
RM.Inventory = makeProxy('rm_inventory', 'InventoryAPI')

function RM.IsStarted(resource)
    return GetResourceState(resource) == 'started'
end

--- Ruft einen Export nur auf, wenn die Ziel-Ressource laeuft. Gibt sonst `fallback` zurueck.
function RM.SafeExport(resource, fnName, fallback, ...)
    if RM.Resource ~= resource and not RM.IsStarted(resource) then return fallback end
    local results = table.pack(pcall(function(...)
        if RM.Resource == resource then
            local apiName = ({ rm_core_bridge = 'BridgeAPI', rm_job_creator = 'JobsAPI', rm_inventory = 'InventoryAPI' })[resource]
            local api = apiName and rawget(_G, apiName)
            if api and api[fnName] then return api[fnName](...) end
        end
        local e = exports[resource]
        return e[fnName](e, ...)
    end, ...))
    if not results[1] then
        RM.Log('WARN', 'Export %s:%s fehlgeschlagen: %s', resource, fnName, tostring(results[2]))
        return fallback
    end
    return table.unpack(results, 2, results.n)
end

--- Wartet (blockierend im Thread), bis eine Ressource gestartet und bereit ist.
function RM.WaitForResource(resource, timeoutMs, readyExport)
    local waited = 0
    timeoutMs = timeoutMs or 30000
    while GetResourceState(resource) ~= 'started' do
        Wait(100)
        waited = waited + 100
        if waited >= timeoutMs then return false end
    end
    if readyExport then
        while not RM.SafeExport(resource, readyExport, false) do
            Wait(100)
            waited = waited + 100
            if waited >= timeoutMs then return false end
        end
    end
    return true
end

function RM.WaitForBridge(timeoutMs)
    return RM.WaitForResource('rm_core_bridge', timeoutMs or 60000, 'IsReady')
end

---------------------------------------------------------------------------
-- Spieler-Helfer
---------------------------------------------------------------------------

function RM.IsPlayerLoaded(src)
    return RM.SafeExport('rm_core_bridge', 'IsPlayerLoaded', false, src) == true
end

function RM.GetCid(src)
    return RM.SafeExport('rm_core_bridge', 'GetCid', nil, src)
end

function RM.Notify(src, msg, ntype, duration)
    TriggerClientEvent('rm_core_bridge:notify', src, { msg = msg, type = ntype or 'info', duration = duration })
end

function RM.Audit(src, category, action, data, severity)
    RM.SafeExport('rm_core_bridge', 'Audit', nil, src, category, action, data, severity)
end

function RM.IsAdmin(src, perm)
    if src == 0 then return true end
    if perm and IsPlayerAceAllowed(src, perm) then return true end
    return IsPlayerAceAllowed(src, 'rm.admin')
end

function RM.GetCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

function RM.IsNear(src, coords, maxDist)
    local pc = RM.GetCoords(src)
    if not pc or not coords then return false end
    return #(pc - vector3(coords.x, coords.y, coords.z)) <= maxDist
end

function RM.ArePlayersNear(a, b, maxDist)
    local ca, cb = RM.GetCoords(a), RM.GetCoords(b)
    if not ca or not cb then return false end
    return #(ca - cb) <= maxDist
end

--- Liste von Spielern im Umkreis (Server-IDs)
function RM.GetPlayersInRadius(coords, radius, exclude)
    local out = {}
    for _, id in ipairs(GetPlayers()) do
        local sid = tonumber(id)
        if sid ~= exclude then
            local c = RM.GetCoords(sid)
            if c and #(c - vector3(coords.x, coords.y, coords.z)) <= radius then out[#out + 1] = sid end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Rate-Limits, Cooldowns, Locks
---------------------------------------------------------------------------

local rateBuckets = {}
local cooldowns = {}

--- Sliding-Window light: max `limit` Aufrufe je `windowMs` pro Spieler+Schluessel
function RM.RateLimit(src, key, limit, windowMs)
    local now = GetGameTimer()
    local pb = rateBuckets[src]
    if not pb then pb = {} rateBuckets[src] = pb end
    local b = pb[key]
    if not b or now >= b.reset then
        pb[key] = { count = 1, reset = now + (windowMs or 1000) }
        return true
    end
    if b.count >= limit then
        b.violations = (b.violations or 0) + 1
        if b.violations == 5 then
            RM.Audit(src, 'security', 'rate_limit_abuse', { key = key, resource = RM.Resource }, 2)
        end
        return false
    end
    b.count = b.count + 1
    return true
end

--- true = erlaubt (Cooldown wird gesetzt), false = noch im Cooldown (+ Restzeit ms)
function RM.Cooldown(src, key, ms)
    local now = GetGameTimer()
    local pc = cooldowns[src]
    if not pc then pc = {} cooldowns[src] = pc end
    local untilT = pc[key]
    if untilT and now < untilT then return false, untilT - now end
    pc[key] = now + ms
    return true, 0
end

function RM.ResetCooldown(src, key)
    if cooldowns[src] then cooldowns[src][key] = nil end
end

AddEventHandler('playerDropped', function()
    local src = source
    rateBuckets[src] = nil
    cooldowns[src] = nil
end)

local locks = {}
--- Fuehrt fn exklusiv fuer `key` aus (fuer Abschnitte mit await/yield). Gibt die Rueckgaben von fn zurueck.
function RM.WithLock(key, fn, ...)
    local waited = 0
    while locks[key] do
        Wait(5)
        waited = waited + 5
        if waited > 8000 then return false, 'lock_timeout' end
    end
    locks[key] = true
    local res = table.pack(pcall(fn, ...))
    locks[key] = nil
    if not res[1] then
        RM.Log('ERROR', 'Fehler im Lock %s: %s', tostring(key), tostring(res[2]))
        return false, 'internal_error'
    end
    return table.unpack(res, 2, res.n)
end

---------------------------------------------------------------------------
-- Sichere Callbacks (Client -> Server -> Client)
-- Konvention: Handler gibt (true, data) oder (false, 'grund') zurueck.
---------------------------------------------------------------------------

RM.Callbacks = RM.Callbacks or {}

--- opts: rate (Anzahl), window (ms), admin (ace-string|true), loaded (bool, default true), cooldown (ms)
function RM.RegisterCallback(name, handler, opts)
    opts = opts or {}
    RM.Callbacks[name] = true
    RegisterNetEvent('rm:cb:' .. name, function(reqId, ...)
        local src = source
        if math.type(reqId) ~= 'integer' then return end
        local function reply(...)
            TriggerClientEvent('rm:cbr:' .. name, src, reqId, ...)
        end
        if not RM.RateLimit(src, 'cb:' .. name, opts.rate or 8, opts.window or 5000) then
            return reply(false, 'rate_limited')
        end
        if opts.loaded ~= false and not RM.IsPlayerLoaded(src) then
            return reply(false, 'not_loaded')
        end
        if opts.admin and not RM.IsAdmin(src, type(opts.admin) == 'string' and opts.admin or nil) then
            RM.Audit(src, 'security', 'admin_callback_denied', { callback = name }, 2)
            return reply(false, 'no_permission')
        end
        if opts.cooldown then
            local ok = RM.Cooldown(src, 'cbcd:' .. name, opts.cooldown)
            if not ok then return reply(false, 'cooldown') end
        end
        local res = table.pack(pcall(handler, src, ...))
        if not res[1] then
            RM.Log('ERROR', 'Callback %s (src %s) Fehler: %s', name, tostring(src), tostring(res[2]))
            return reply(false, 'internal_error')
        end
        reply(table.unpack(res, 2, res.n))
    end)
end

--- Einfaches Netz-Event ohne Antwort, aber mit denselben Schutzmechanismen.
function RM.RegisterNet(name, handler, opts)
    opts = opts or {}
    RegisterNetEvent(name, function(...)
        local src = source
        if not RM.RateLimit(src, 'net:' .. name, opts.rate or 8, opts.window or 5000) then return end
        if opts.loaded ~= false and not RM.IsPlayerLoaded(src) then return end
        if opts.admin and not RM.IsAdmin(src, type(opts.admin) == 'string' and opts.admin or nil) then return end
        local ok, err = pcall(handler, src, ...)
        if not ok then RM.Log('ERROR', 'Net-Event %s Fehler: %s', name, tostring(err)) end
    end)
end

--- Server -> Client Anfrage mit Antwort (z.B. Bestaetigungsdialog, Skill-Check).
--- Der Client antwortet mit TriggerServerEvent('rm:sreq:<resource>', reqId, ...).
local pendingClientReq = {}
local clientReqId = 0
RegisterNetEvent('rm:sreq:' .. RM.Resource, function(reqId, ...)
    local src = source
    local p = pendingClientReq[reqId]
    if not p or p.src ~= src then return end
    pendingClientReq[reqId] = nil
    p.promise:resolve(table.pack(...))
end)

function RM.AskClient(src, eventName, timeoutMs, ...)
    clientReqId = clientReqId + 1
    local id = clientReqId
    local p = promise.new()
    pendingClientReq[id] = { src = src, promise = p }
    TriggerClientEvent(eventName, src, id, ...)
    SetTimeout(timeoutMs or 15000, function()
        if pendingClientReq[id] then
            pendingClientReq[id] = nil
            p:resolve(table.pack(nil, 'timeout'))
        end
    end)
    local res = Citizen.Await(p)
    return table.unpack(res, 1, res.n)
end

---------------------------------------------------------------------------
-- SQL-Migrationen
---------------------------------------------------------------------------

function RM.SplitSQL(sql)
    local stmts, buf = {}, {}
    local i, n = 1, #sql
    local inS, inD, inB, lineC, blockC = false, false, false, false, false
    while i <= n do
        local c = sql:sub(i, i)
        local nx = sql:sub(i + 1, i + 1)
        if lineC then
            if c == '\n' then lineC = false buf[#buf + 1] = c end
        elseif blockC then
            if c == '*' and nx == '/' then blockC = false i = i + 1 end
        elseif inS or inD or inB then
            buf[#buf + 1] = c
            if c == '\\' and not inB then
                buf[#buf + 1] = nx
                i = i + 1
            elseif (inS and c == "'") or (inD and c == '"') or (inB and c == '`') then
                inS, inD, inB = false, false, false
            end
        else
            if c == '-' and nx == '-' then
                lineC = true
                i = i + 1
            elseif c == '#' then
                lineC = true
            elseif c == '/' and nx == '*' then
                blockC = true
                i = i + 1
            elseif c == "'" then
                inS = true buf[#buf + 1] = c
            elseif c == '"' then
                inD = true buf[#buf + 1] = c
            elseif c == '`' then
                inB = true buf[#buf + 1] = c
            elseif c == ';' then
                local s = RM.Trim(table.concat(buf))
                if s ~= '' then stmts[#stmts + 1] = s end
                buf = {}
            else
                buf[#buf + 1] = c
            end
        end
        i = i + 1
    end
    local s = RM.Trim(table.concat(buf))
    if s ~= '' then stmts[#stmts + 1] = s end
    return stmts
end

--- Fuehrt die angegebenen .sql-Dateien der aktuellen Ressource genau einmal aus.
function RM.RunMigrations(files)
    assert(MySQL, '@oxmysql/lib/MySQL.lua muss vor @rm_core_bridge/lib/server.lua geladen werden')
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS rm_migrations (
            resource VARCHAR(64) NOT NULL,
            file VARCHAR(128) NOT NULL,
            checksum CHAR(64) NOT NULL,
            applied_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (resource, file)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    local rows = MySQL.query.await('SELECT file, checksum FROM rm_migrations WHERE resource = ?', { RM.Resource }) or {}
    local applied = {}
    for _, r in ipairs(rows) do applied[r.file] = r.checksum end

    for _, file in ipairs(files) do
        local content = LoadResourceFile(RM.Resource, file)
        if not content then
            RM.Log('ERROR', 'Migration %s nicht gefunden', file)
            return false
        end
        local sum = RM.Crypto.Sha256(content)
        if applied[file] then
            if applied[file] ~= sum then
                RM.Log('WARN', 'Migration %s wurde nach dem Anwenden veraendert und wird NICHT erneut ausgefuehrt. Aenderungen bitte als neue Datei (z.B. 002_*.sql) anlegen.', file)
            end
        else
            for idx, stmt in ipairs(RM.SplitSQL(content)) do
                local ok, err = pcall(MySQL.query.await, stmt)
                if not ok then
                    RM.Log('ERROR', 'Migration %s, Statement %d fehlgeschlagen: %s', file, idx, tostring(err))
                    return false
                end
            end
            MySQL.insert.await('INSERT INTO rm_migrations (resource, file, checksum) VALUES (?, ?, ?)', { RM.Resource, file, sum })
            RM.Log('INFO', 'Migration angewendet: %s', file)
        end
    end
    return true
end

---------------------------------------------------------------------------
-- Gepufferter Batch-Writer (Logs/Ledger) -> 1 INSERT je Intervall statt N
---------------------------------------------------------------------------

function RM.CreateBatchWriter(tableName, columns, intervalMs, maxBatch)
    local queue = {}
    local writer = {}
    local placeholder = '(' .. string.rep('?', #columns, ',') .. ')'
    local base = ('INSERT INTO %s (%s) VALUES '):format(tableName, table.concat(columns, ','))

    function writer.Push(row)
        queue[#queue + 1] = row
    end

    function writer.Flush()
        if #queue == 0 then return end
        local batch = queue
        queue = {}
        local limit = maxBatch or 200
        local idx = 1
        while idx <= #batch do
            local params, holders = {}, {}
            for i = idx, math.min(idx + limit - 1, #batch) do
                holders[#holders + 1] = placeholder
                local row = batch[i]
                for c = 1, #columns do
                    -- WICHTIG: keine nil-Loecher im Parameter-Array (msgpack wuerde sonst eine Map senden).
                    -- Nullable Textspalten erhalten '' (Zahlenspalten muessen vom Aufrufer gesetzt werden).
                    local v = row[c]
                    if v == nil then v = '' end
                    params[#params + 1] = v
                end
            end
            local ok, err = pcall(MySQL.insert.await, base .. table.concat(holders, ','), params)
            if not ok then RM.Log('ERROR', 'Batch-Insert %s fehlgeschlagen: %s', tableName, tostring(err)) end
            idx = idx + limit
        end
    end

    CreateThread(function()
        while true do
            Wait(intervalMs or 5000)
            writer.Flush()
        end
    end)

    AddEventHandler('onResourceStop', function(res)
        if res == RM.Resource then writer.Flush() end
    end)

    return writer
end
