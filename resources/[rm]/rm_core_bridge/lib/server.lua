--[[
    rm_core_bridge :: lib/server.lua
    Server-Bibliothek fuer ALLE rm_* Ressourcen.
    Einbinden per:
        server_scripts { '@oxmysql/lib/MySQL.lua', '@rm_core_bridge/lib/server.lua', ... }
    (lib/shared.lua muss vorher als shared_script geladen sein)

    Bietet:
      * Export-Proxys:  RM.Bridge, RM.Jobs, RM.Inventory (= RM.Bridge, ox_inventory-Adapter)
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
RM.Inventory = RM.Bridge -- Inventar-Funktionen liegen im ox_inventory-Adapter der Bridge

function RM.IsStarted(resource)
    return GetResourceState(resource) == 'started'
end

--- Ruft einen Export nur auf, wenn die Ziel-Ressource laeuft. Gibt sonst `fallback` zurueck.
function RM.SafeExport(resource, fnName, fallback, ...)
    if RM.Resource ~= resource and not RM.IsStarted(resource) then return fallback end
    local results = table.pack(pcall(function(...)
        if RM.Resource == resource then
            local apiName = ({ rm_core_bridge = 'BridgeAPI', rm_job_creator = 'JobsAPI' })[resource]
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

---------------------------------------------------------------------------
-- Fracht & Pakete (rm_railroad, rm_postal_stagecoach): Gegenstaende aus Inventar-Plaetzen entnehmen und spaeter
-- wieder ausgeben, jeweils alles oder nichts. Reihenfolge beim Ausgeben ist Sache des Aufrufers:
-- erst den Zustand der Sendung atomar umstellen (UPDATE ... WHERE status = ?), dann ausgeben, bei Fehler zuruecksetzen.
-- So kann eine Sendung nie zweimal ausgegeben werden (im schlimmsten Fall geht sie verloren, nie doppelt).
---------------------------------------------------------------------------
RM.Cargo = {
    Deny = { money = true, gold = true, money_dirty = true },   -- Geld laeuft ueber Konten, nicht ueber Pakete
    DenyPrefix = { 'container_' },                               -- Behaelter mit eigenem Inhalt
}

function RM.Cargo.Allowed(name, extra)
    if type(name) ~= 'string' or RM.Cargo.Deny[name] then return false end
    for _, p in ipairs(RM.Cargo.DenyPrefix) do
        if name:sub(1, #p) == p then return false end
    end
    if type(extra) == 'table' and extra[name] then return false end
    return true
end

local function cargoEntry(e)
    if type(e) ~= 'table' then return nil end
    local name = RM.V.Str(e.name, 64, '^[%w_]+$')
    local count = RM.V.Int(e.count, 1, 100000)
    if not name or not count then return nil end
    local meta = type(e.metadata) == 'table' and next(e.metadata) ~= nil and e.metadata or nil
    return { name = name, count = count, metadata = meta, label = RM.V.Text(e.label, 64) or name, weight = RM.V.Int(e.weight, 0, 100000000) or 0 }
end

--- Gespeicherte Liste pruefen (aus der Datenbank). Rueckgabe: Liste | nil
function RM.Cargo.Decode(s)
    local raw = type(s) == 'table' and s or RM.JsonDecode(s, nil)
    if type(raw) ~= 'table' then return nil end
    local out = {}
    for _, e in ipairs(raw) do
        local c = cargoEntry(e)
        if not c then return nil end
        out[#out + 1] = c
    end
    return out
end

function RM.Cargo.Encode(list) return RM.JsonEncode(list or {}) end

function RM.Cargo.Weight(list)
    local w = 0
    for _, e in ipairs(list or {}) do w = w + (tonumber(e.weight) or 0) end
    return math.floor(w)
end

function RM.Cargo.Summary(list, max)
    local parts = {}
    for i, e in ipairs(list or {}) do
        if i > (max or 4) then parts[#parts + 1] = ('+%d weitere'):format(#list - (max or 4)) break end
        parts[#parts + 1] = ('%dx %s'):format(e.count, e.label or e.name)
    end
    return table.concat(parts, ', ')
end

--- picks = { { slot = n, count = n }, ... }. opts: maxStacks, maxWeight, deny (Set), reason
--- Rueckgabe: true, Liste, Gewicht | false, Grund[, Item]
function RM.Cargo.Take(src, picks, opts)
    opts = type(opts) == 'table' and opts or {}
    if type(picks) ~= 'table' or #picks == 0 then return false, 'nothing_selected' end
    if #picks > (opts.maxStacks or 10) then return false, 'too_many_items' end
    local inv = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, src)
    if type(inv) ~= 'table' then return false, 'inventory_unavailable' end
    local bySlot = {}
    for _, it in pairs(inv) do
        if type(it) == 'table' and math.tointeger(it.slot) then bySlot[math.tointeger(it.slot)] = it end
    end
    local list, seen, weight = {}, {}, 0
    for _, p in ipairs(picks) do
        local slot = type(p) == 'table' and RM.V.Int(p.slot, 1, 1000) or nil
        if not slot or seen[slot] then return false, 'invalid_slot' end
        seen[slot] = true
        local it = bySlot[slot]
        if not it or type(it.name) ~= 'string' or (tonumber(it.count) or 0) < 1 then return false, 'invalid_slot' end
        local n = RM.V.Int(p.count, 1, math.tointeger(it.count) or 0)
        if not n then return false, 'invalid_count' end
        if not RM.Cargo.Allowed(it.name, opts.deny) then return false, 'item_not_allowed', it.name end
        local unit = (tonumber(it.weight) or 0) / math.max(1, tonumber(it.count) or 1)
        local w = math.floor(unit * n + 0.5)
        weight = weight + w
        local meta = type(it.metadata) == 'table' and next(it.metadata) ~= nil and it.metadata or nil
        list[#list + 1] = { name = it.name, count = n, metadata = meta, slot = slot, weight = w,
            label = RM.V.Text(meta and meta.label or it.label or it.name, 64) or it.name }
    end
    if opts.maxWeight and weight > opts.maxWeight then return false, 'too_heavy' end
    local reason = tostring(opts.reason or 'cargo')
    local taken = {}
    for _, e in ipairs(list) do
        local ok = RM.Bridge.RemoveItem(src, e.name, e.count, e.metadata, e.slot, reason)
        if not ok then
            for _, x in ipairs(taken) do RM.Bridge.AddItem(src, x.name, x.count, x.metadata, nil, reason .. '_rollback') end
            return false, 'item_changed'
        end
        taken[#taken + 1] = e
    end
    for _, e in ipairs(list) do e.slot = nil end
    return true, list, weight
end

--- Grobe Vorpruefung, ob ein Inventar die Liste aufnehmen kann (je Gegenstand; Give prueft endgueltig)
function RM.Cargo.CanGive(inv, list)
    local plain = {}
    for _, e in ipairs(list or {}) do
        if e.metadata then
            if not RM.Bridge.CanCarryItem(inv, e.name, e.count, e.metadata) then return false end
        else
            plain[e.name] = (plain[e.name] or 0) + e.count
        end
    end
    for name, n in pairs(plain) do
        if not RM.Bridge.CanCarryItem(inv, name, n) then return false end
    end
    return true
end

--- Alles ausgeben oder nichts (bereits Gegebenes wird bei Fehler wieder entnommen)
function RM.Cargo.Give(inv, list, reason)
    reason = tostring(reason or 'cargo')
    local given = {}
    for _, e in ipairs(list or {}) do
        local ok = RM.Bridge.AddItem(inv, e.name, e.count, e.metadata, nil, reason)
        if not ok then
            for _, x in ipairs(given) do RM.Bridge.RemoveItem(inv, x.name, x.count, x.metadata, nil, reason .. '_rollback') end
            return false
        end
        given[#given + 1] = e
    end
    return true
end

---------------------------------------------------------------------------
-- Schnellreise mit Abblende (Bahn, Postkutsche, Dampfer). Der Server haelt die Reise, setzt die Position am Ende
-- und meldet dem Client 'arrive'. Der Client blendet ab, friert ein und zieht nach der Ankunft die Kollision nach.
---------------------------------------------------------------------------
RM.Travel = { active = {} }

function RM.Travel.IsTraveling(src) return RM.Travel.active[src] ~= nil end

function RM.Travel.Cancel(src)
    local t = RM.Travel.active[src]
    if not t then return false end
    t.cancelled = true
    return true
end

--- dest = { x, y, z, h }. opts.onArrive(src), opts.onAbort(src, why)
function RM.Travel.Start(src, dest, seconds, label, opts)
    opts = type(opts) == 'table' and opts or {}
    if RM.Travel.active[src] then return false, 'traveling' end
    local x, y, z = RM.V.Num(dest and dest.x), RM.V.Num(dest and dest.y), RM.V.Num(dest and dest.z)
    if not (x and y and z) then return false, 'invalid_destination' end
    seconds = math.max(3, math.min(600, math.floor(tonumber(seconds) or 10)))
    local t = { cancelled = false, ends = GetGameTimer() + seconds * 1000 }
    RM.Travel.active[src] = t
    local d = { x = x, y = y, z = z, h = RM.V.Num(dest.h) or 0.0 }
    TriggerClientEvent(RM.Resource .. ':rm_travel', src, { phase = 'start', seconds = seconds, label = RM.V.Text(label, 64) or 'Reise' })
    CreateThread(function()
        local why
        while GetGameTimer() < t.ends do
            Wait(500)
            if not GetPlayerName(src) then why = 'left' break end
            if t.cancelled then why = 'cancelled' break end
        end
        if why then
            RM.Travel.active[src] = nil
            if GetPlayerName(src) then TriggerClientEvent(RM.Resource .. ':rm_travel', src, { phase = 'abort' }) end
            if opts.onAbort then pcall(opts.onAbort, src, why) end
            return
        end
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then SetEntityCoords(ped, d.x, d.y, d.z, false, false, false, false) end
        TriggerClientEvent(RM.Resource .. ':rm_travel', src, { phase = 'arrive', dest = d })
        Wait(2500)
        RM.Travel.active[src] = nil
        if opts.onArrive then pcall(opts.onArrive, src) end
    end)
    return true, seconds
end

AddEventHandler('playerDropped', function()
    local t = RM.Travel.active[source]
    if t then t.cancelled = true end
end)

--- Geschwindigkeit einer Entitaet in m/s auf dem Server (ueber die Geschwindigkeitsvektor-Native; 0 wenn unbekannt)
function RM.EntitySpeed(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return 0.0 end
    local ok, v = pcall(GetEntityVelocity, ent)
    if not ok or not v then return 0.0 end
    return #vector3(v.x or 0.0, v.y or 0.0, v.z or 0.0)
end

---------------------------------------------------------------------------
-- Wett-Treuhand (Tabelle rm_wagers der Bridge). Einsatz wird sofort abgebucht und liegt bis zur Abrechnung
-- in der Datenbank. Abrechnen/Erstatten markiert die Zeilen zuerst mit einem Token (bedingtes UPDATE): ein Topf
-- kann so nie doppelt ausgezahlt werden. Auszahlung ueber AddMoneyOffline (online wie offline).
---------------------------------------------------------------------------
RM.Wagers = {}

local function wagerPay(cid, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end

--- Einsatz platzieren. opts = { min, max, maxPerCid, maxBets, label }. Rueckgabe: id | false, Grund
function RM.Wagers.Place(src, pool, pick, amount, opts)
    opts = opts or {}
    pool = RM.V.Str(pool, 96, '^[%w_:%-]+$')
    pick = RM.V.Str(pick, 64, '^[%w_:%-]+$')
    if not pool or not pick then return false, 'invalid_bet' end
    amount = RM.V.Int(amount, math.max(1, opts.min or 1), opts.max or 100000000)
    if not amount then return false, 'invalid_amount' end
    local cid = RM.GetCid(src)
    if not cid then return false, 'not_loaded' end
    return RM.WithLock('wager:' .. pool .. ':' .. cid, function()
        local row = MySQL.single.await("SELECT COALESCE(SUM(amount), 0) AS s, COUNT(*) AS n FROM rm_wagers WHERE pool = ? AND cid = ? AND status = 'open'", { pool, cid })
        local sum, n = tonumber(row and row.s) or 0, tonumber(row and row.n) or 0
        if opts.maxPerCid and sum + amount > opts.maxPerCid then return false, 'bet_limit' end
        if opts.maxBets and n >= opts.maxBets then return false, 'bet_limit' end
        if not RM.Bridge.RemoveMoney(src, amount, 'cash', 'wager:' .. pool) then return false, 'not_enough_money' end
        local name = RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ''
        local ok, id = pcall(MySQL.insert.await, 'INSERT INTO rm_wagers (resource, pool, cid, name, pick, pick_label, amount, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            { RM.Resource, pool, cid, tostring(name):sub(1, 96), pick, tostring(opts.label or pick):sub(1, 96), amount, os.time() })
        if not ok or not id then
            RM.Bridge.AddMoney(src, amount, 'cash', 'wager_refund:' .. pool)
            return false, 'db_error'
        end
        return id
    end)
end

--- Summen eines Topfs: { total, count, picks = { [pick] = { amount, count, label } } }
function RM.Wagers.Totals(pool)
    local out = { total = 0, count = 0, picks = {} }
    for _, r in ipairs(MySQL.query.await("SELECT pick, MAX(pick_label) AS label, SUM(amount) AS s, COUNT(*) AS n FROM rm_wagers WHERE pool = ? AND status = 'open' GROUP BY pick", { pool }) or {}) do
        local s, n = tonumber(r.s) or 0, tonumber(r.n) or 0
        out.picks[r.pick] = { amount = s, count = n, label = r.label }
        out.total = out.total + s
        out.count = out.count + n
    end
    return out
end

--- Offene Einsaetze eines Charakters in einem Topf
function RM.Wagers.Mine(pool, cid)
    return MySQL.query.await("SELECT id, pick, pick_label, amount FROM rm_wagers WHERE pool = ? AND cid = ? AND status = 'open' ORDER BY id", { pool, tostring(cid) }) or {}
end

local function claimPool(pool)
    local token = RM.Crypto.Token():sub(1, 32)
    MySQL.update.await("UPDATE rm_wagers SET status = 'settling', token = ? WHERE pool = ? AND status = 'open'", { token, pool })
    return token, MySQL.query.await("SELECT id, cid, pick, amount FROM rm_wagers WHERE token = ? AND status = 'settling'", { token }) or {}
end

--- Topf abrechnen. winners = { [pick] = true }. Rueckgabe: { cut, total, paid, refund, winners = n }
--- Der Hausanteil (cut) wird NICHT gebucht: der Aufrufer schreibt ihn seiner Kasse gut.
function RM.Wagers.Settle(pool, winners, cutBp, reason)
    local token, rows = claimPool(pool)
    local res = RM.Pari.Payouts(rows, winners or {}, cutBp)
    local paid, nWin = 0, 0
    for _, r in ipairs(rows) do
        local p = res.payouts[r.id] or 0
        local status = res.refund and 'refunded' or (p > 0 and 'won' or (winners and winners[r.pick] and 'won' or 'lost'))
        MySQL.update.await("UPDATE rm_wagers SET status = ?, payout = ?, settled_at = ? WHERE id = ? AND token = ? AND status = 'settling'", { status, p, os.time(), r.id, token })
        if p > 0 then
            if wagerPay(r.cid, p, (reason or 'wager') .. ':' .. pool) then paid = paid + p
            else RM.Log('ERROR', 'Wett-Auszahlung fehlgeschlagen: %s an %s (%d)', pool, r.cid, p) end
            if not res.refund then nWin = nWin + 1 end
        end
    end
    return { cut = res.cut, total = res.total, paid = paid, refund = res.refund, winners = nWin }
end

--- Alle offenen Einsaetze eines Topfs zurueckzahlen. Rueckgabe: erstattete Summe
function RM.Wagers.Refund(pool, reason)
    local token, rows = claimPool(pool)
    local sum = 0
    for _, r in ipairs(rows) do
        local amt = tonumber(r.amount) or 0
        MySQL.update.await("UPDATE rm_wagers SET status = 'refunded', payout = ?, settled_at = ? WHERE id = ? AND token = ? AND status = 'settling'", { amt, os.time(), r.id, token })
        if wagerPay(r.cid, amt, (reason or 'wager_refund') .. ':' .. pool) then sum = sum + amt end
    end
    return sum
end

--- Beim Start: offene oder haengende Toepfe dieser Ressource erstatten (der Kampf/das Turnier lebt nicht mehr)
function RM.Wagers.RefundStale(reason)
    local pools = MySQL.query.await("SELECT DISTINCT pool FROM rm_wagers WHERE resource = ? AND status IN ('open','settling')", { RM.Resource }) or {}
    local sum = 0
    for _, p in ipairs(pools) do
        MySQL.update.await("UPDATE rm_wagers SET status = 'open', token = '' WHERE pool = ? AND status = 'settling'", { p.pool })
        sum = sum + RM.Wagers.Refund(p.pool, reason or 'wager_restart')
    end
    if sum > 0 then RM.Log('INFO', '%s: %d offene Wetttoepfe nach Neustart erstattet (%s)', RM.Resource, #pools, RM.FormatMoney(sum)) end
    return sum
end
