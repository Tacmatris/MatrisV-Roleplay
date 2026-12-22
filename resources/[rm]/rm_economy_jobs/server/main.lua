--[[
    rm_economy_jobs :: server/main.lua
    Kern: Zustand, Hilfen, Betriebe & Lager, Kappen, zeitgesteuerte Taetigkeiten, Callback-Wrapper, Lebenszyklus.

    Grundsaetze:
      * Rechte nur ueber Capabilities aus rm_job_creator (eco.*, job.storage) bzw. Scheine aus rm_civil_licenses.
      * Ort, Dauer, Werkzeug, Zutaten, Beute, Preise und Auszahlung bestimmt allein der Server.
      * Geld aus der Job-Kasse wird vor der Ware reserviert (Treuhand) und bei Fehlschlag zurueckgebucht.
      * NPC-Erloese (Boerse) sind je Charakter/Betrieb und Tag gedeckelt; Preise fallen mit steigendem Lager.
]]

Eco = {
    Ready = false,
    Busy = {},            -- [src] = laufende Taetigkeit
    Caps = {},            -- [cid|bucket] = { start, sum } | false
    Freight = {},         -- [job] = true (Frachtlager registriert)
    Hooks = { ready = {}, tick = {}, dropped = {} },
}
local V = Eco
local C = Config
local L = EcoLogic
local RES = GetCurrentResourceName()
V.DAY, V.HOUR = 86400, 3600

function V.On(event, fn) table.insert(V.Hooks[event], fn) end
function V.RunHooks(event, ...)
    for _, fn in ipairs(V.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_economy_jobs Hook %s: %s', event, tostring(err)) end
    end
end
local lastRun = {}
function V.Due(key, interval, now)
    now = now or os.time()
    if (lastRun[key] or 0) + interval <= now then lastRun[key] = now return true end
    return false
end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function V.Audit(src, action, data, sev) RM.Audit(src, 'economy', action, data, sev or 0) end
function V.Cid(src) return src and RM.GetCid(src) or nil end
function V.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function V.License(src) return RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) or '' end
function V.Season() return RM.SafeExport('rm_core_bridge', 'GetSeason', 'summer') or 'summer' end
--- Ereignis-Ertragsfaktor aus rm_seasons (Duerre, Flut, Schneesturm ...). Die Jahreszeit selbst steckt schon in den
--- eigenen Saisontabellen dieses Moduls, deshalb nur der Ereignisanteil (eventsOnly). Ohne rm_seasons: 1.0
function V.EventYield(activity, where)
    if not RM.IsStarted('rm_seasons') then return 1.0 end
    local f = tonumber(RM.SafeExport('rm_seasons', 'GetYieldFactor', 1.0, activity, where, true)) or 1.0
    if f ~= f then return 1.0 end
    return math.max(0, math.min(3.0, f))
end
function V.ItemLabel(item) return (RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item) or {}).label or item end
function V.CityLabel(city)
    local cities = RM.SafeExport('rm_core_bridge', 'GetCities', {}) or {}
    local c = cities[city]
    return (type(c) == 'table' and c.label) or (type(c) == 'string' and c) or city
end
function V.FindById(list, id)
    if type(id) ~= 'string' then return nil end
    for _, e in ipairs(list) do if e.id == id then return e end end
    return nil
end
function V.Near(src, coords, radius)
    return coords ~= nil and RM.IsNear(src, coords, (radius or C.InteractRadius) + 0.5)
end

-- Job-Creator
function V.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) == true end
function V.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
function V.IsMember(src, job) return RM.SafeExport('rm_job_creator', 'IsMember', false, src, job) == true end
function V.OnDuty(src, job) return RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, job) == true end
function V.JobLabel(job)
    local b = C.Businesses[job]
    if b then return b.label end
    local def = RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, job)
    return type(def) == 'table' and def.label or job
end
function V.JobFunds(job) return tonumber(RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, job)) or 0 end
function V.JobTake(job, amount, reason)
    if amount <= 0 then return true end
    local ok, why = RM.SafeExport('rm_job_creator', 'RemoveJobFunds', false, job, amount, ('eco:%s'):format(reason):sub(1, 128))
    if ok then return true end
    return false, why or 'insufficient_funds'
end
function V.JobPut(job, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_job_creator', 'AddJobFunds', false, job, amount, ('eco:%s'):format(reason):sub(1, 128)) == true
end

--- Mitgliedschaften des Spielers in Betrieben dieses Moduls (und beliebigen Jobs fuer Vertraege/Fracht)
function V.MyJobs(src)
    local out = {}
    local list = RM.SafeExport('rm_job_creator', 'GetMemberships', {}, src) or {}
    for _, m in pairs(list) do
        local key = type(m) == 'table' and m.name or nil
        if type(key) == 'string' then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

-- Steuern (rm_government): Handelsabgabe der Stadt
function V.TaxOf(city, gross)
    if not RM.IsStarted('rm_government') then return 0 end
    return tonumber(RM.SafeExport('rm_government', 'CalcTax', 0, city, C.Market.TaxKind, gross)) or 0
end
function V.BookTax(city, tax, reason)
    if tax <= 0 then return true end
    if not RM.IsStarted('rm_government') then return false end
    return RM.SafeExport('rm_government', 'BookTax', false, city, C.Market.TaxKind, tax, reason) == true
end

---------------------------------------------------------------------------
-- Orte
---------------------------------------------------------------------------
function V.ExchangeAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for _, ex in ipairs(C.Market.Exchanges) do
        if #(pc - ex.coords) <= C.InteractRadius + 0.5 then return ex end
    end
    return nil
end
function V.RequireExchange(src)
    local ex = V.ExchangeAt(src)
    if not ex then return nil, 'not_at_exchange' end
    return ex
end
function V.OfficeAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for job, b in pairs(C.Businesses) do
        if #(pc - b.office) <= C.InteractRadius + 0.5 then return job, b end
    end
    return nil
end

---------------------------------------------------------------------------
-- Lager
---------------------------------------------------------------------------
function V.StashId(job) return 'rm_eco_' .. job end
function V.FreightId(job) return 'rm_eco_freight_' .. job end

local function exchangeCoords()
    local list = {}
    for _, ex in ipairs(C.Market.Exchanges) do list[#list + 1] = ex.coords end
    return list
end

function V.RegisterBusinessStashes()
    for job, b in pairs(C.Businesses) do
        local ok, why = RM.Bridge.RegisterStash('eco_' .. job, {
            label = b.label .. ' - Betriebslager', slots = b.stashSlots or 60, maxWeight = b.stashWeight or 1000000,
            coords = b.stash, radius = 2.5, job = job, cap = 'job.storage',
        })
        if not ok then RM.Log('WARN', 'Betriebslager %s nicht registriert: %s', job, tostring(why)) end
    end
end

--- Frachtlager eines Auftraggebers (an allen Boersen erreichbar), bei Bedarf anlegen
function V.EnsureFreight(job)
    if V.Freight[job] then return true end
    if not RM.V.Key(job, 48) then return false end
    local ok, why = RM.Bridge.RegisterStash('eco_freight_' .. job, {
        label = ('Frachtlager %s'):format(V.JobLabel(job)), slots = C.Freight.Slots, maxWeight = C.Freight.MaxWeight,
        coords = exchangeCoords(), radius = 2.5, job = job, cap = 'job.storage',
    })
    if not ok then
        RM.Log('WARN', 'Frachtlager %s nicht registriert: %s', job, tostring(why))
        return false
    end
    V.Freight[job] = true
    return true
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
function V.Count(inv, item) return tonumber(RM.Bridge.GetItemCount(inv, item)) or 0 end
function V.GiveItem(inv, item, count, reason)
    if count <= 0 then return true end
    if not RM.Bridge.CanCarryItem(inv, item, count) then return false, 'cannot_carry' end
    local ok, why = RM.Bridge.AddItem(inv, item, count, nil, nil, reason)
    if not ok then return false, why or 'add_failed' end
    return true
end
function V.TakeItem(inv, item, count, reason)
    if count <= 0 then return true end
    if V.Count(inv, item) < count then return false, 'missing_items' end
    local ok, why = RM.Bridge.RemoveItem(inv, item, count, nil, nil, reason)
    if not ok then return false, why or 'remove_failed' end
    return true
end
--- Mehrere Zutaten nehmen; bei Fehlschlag alles zurueck. inputs: { [item] = n }
function V.TakeInputs(src, inputs, mult, reason)
    local taken = {}
    for item, n in pairs(inputs) do
        local ok = V.TakeItem(src, item, n * mult, reason)
        if not ok then
            for _, t in ipairs(taken) do RM.Bridge.AddItem(src, t.item, t.count, nil, nil, reason .. ':rollback') end
            return false, 'missing_items'
        end
        taken[#taken + 1] = { item = item, count = n * mult }
    end
    return true, taken
end
function V.ReturnItems(src, taken, reason)
    for _, t in ipairs(taken or {}) do
        if not RM.Bridge.AddItem(src, t.item, t.count, nil, nil, reason) then
            RM.Log('ERROR', 'Rueckgabe fehlgeschlagen: %s x%d an %s', t.item, t.count, tostring(src))
            V.Audit(src, 'return_failed', { item = t.item, count = t.count }, 2)
        end
    end
end

---------------------------------------------------------------------------
-- Kappen (je Charakter oder Betrieb & Topf, ueberleben Neustarts)
---------------------------------------------------------------------------
local function capKey(who, bucket) return who .. '|' .. bucket end
local function capEntry(who, bucket)
    local k = capKey(who, bucket)
    local entry = V.Caps[k]
    if entry == nil then
        local row = MySQL.single.await('SELECT window_start, amount FROM rm_eco_caps WHERE cid = ? AND bucket = ?', { who, bucket })
        entry = row and { start = L.Int(row.window_start), sum = L.Int(row.amount) } or false
        V.Caps[k] = entry
    end
    return entry or nil
end
function V.CapTake(who, bucket, window, cap, amount)
    if not who or amount <= 0 then return 0 end
    local take, newEntry = L.CapTake(capEntry(who, bucket), os.time(), window, cap, amount)
    V.Caps[capKey(who, bucket)] = newEntry
    if take > 0 then
        MySQL.insert([[INSERT INTO rm_eco_caps (cid, bucket, window_start, amount) VALUES (?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE window_start = VALUES(window_start), amount = VALUES(amount)]], { who, bucket, newEntry.start, newEntry.sum })
    end
    return take
end
function V.CapGiveBack(who, bucket, amount)
    local e = V.Caps[capKey(who, bucket)]
    if not e or amount <= 0 then return end
    e.sum = math.max(0, e.sum - amount)
    MySQL.update('UPDATE rm_eco_caps SET amount = ? WHERE cid = ? AND bucket = ?', { e.sum, who, bucket })
end
function V.CapRoom(who, bucket, window, cap)
    if not who then return 0 end
    local e = capEntry(who, bucket)
    if not e or os.time() - e.start >= window then return cap end
    return math.max(0, cap - e.sum)
end

--- Handelsprotokoll
function V.LogTrade(cid, job, kind, item, qty, amount, tax, place, ref)
    MySQL.insert('INSERT INTO rm_eco_trades (cid, job_key, kind, item, qty, amount, tax, place, ref, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { cid or '', job or '', kind, item, qty, amount, tax or 0, place or '', tostring(ref or ''):sub(1, 48), os.time() })
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Taetigkeit (Server misst die Zeit; Client zeigt Balken + Szenario, [X] bricht ab)
---------------------------------------------------------------------------
function V.Timed(src, opts)
    if V.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    V.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = opts.seconds, label = opts.label, anim = opts.anim })
    local anchor = opts.anchor or RM.GetCoords(src)
    local radius = opts.radius or 1.5
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(opts.seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > radius + 0.75 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
    end
    V.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

RM.RegisterCallback(RES .. ':cancel', function(src)
    local job = V.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Callback-Wrapper
---------------------------------------------------------------------------
function V.Callback(name, handler, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not V.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    local job = V.Busy[src]
    if job then job.cancelled = true end
    V.RunHooks('dropped', src)
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_economy_jobs startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_economy_jobs startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_economy.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    math.randomseed(os.time() ~ (GetGameTimer() & 0xffff))
    V.RegisterBusinessStashes()
    V.RunHooks('ready')
    V.Ready = true
    RM.Log('INFO', 'rm_economy_jobs bereit (%d Betriebe, %d Waren, %d Boersen).', RM.TableSize(C.Businesses),
        RM.TableSize(C.Market.Commodities), #C.Market.Exchanges)
    while true do
        Wait(60000)
        V.RunHooks('tick', os.time())
        if V.Due('caps_gc', 3600) then
            local now = os.time()
            for k, e in pairs(V.Caps) do
                if e == false or now - e.start > 2 * V.DAY then V.Caps[k] = nil end
            end
        end
    end
end)
