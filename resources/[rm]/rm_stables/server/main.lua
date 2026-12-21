--[[
    rm_stables :: server/main.lua
    Kern: Zustand, Hilfen (Geld, Steuern, Job-Kasse, Kappen, Zustimmung), Stall-Erkennung, Callback-Wrapper, Lebenszyklus.

    Grundsaetze:
      * Besitz, Ort, Status, Preise und Werte bestimmt allein der Server; jede Statusaenderung ist ein bedingtes UPDATE.
      * Ausgegebene Tiere/Wagen meldet der Client mit Einmal-Token; der Server prueft Netz-ID, Modell und Spawnpunkt.
      * Satteltaschen und Ladeflaechen sind an den Besitzer gebunden (Bridge-Guard, ox_inventory openInventory-Hook).
      * Rechte nur ueber Capabilities aus rm_job_creator (stable.*, law.*), Geldraender per max_amount.
]]

Stables = {
    Ready = false,
    Out = {},          -- [horseId] = { src, cid, netId, stable, downed, downedStable, lastWhistle, feedAt, brushAt }
    WagonsOut = {},    -- [wagonId] = { src, cid, netId }
    Pending = {},      -- [token] = { kind, id, src, cid, expires, spawn, model, ... }
    Pool = {},         -- [netId] = { job, model, type, src, slot, label }
    Caps = {},
    Hooks = { ready = {}, tick = {}, dropped = {} },
    StartedAt = os.time(),
}
local V = Stables
local C = Config
local L = StablesLogic
local RES = GetCurrentResourceName()

function V.On(event, fn) table.insert(V.Hooks[event], fn) end
function V.RunHooks(event, ...)
    for _, fn in ipairs(V.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_stables Hook %s: %s', event, tostring(err)) end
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
function V.Audit(src, action, data, sev) RM.Audit(src, 'stables', action, data, sev or 0) end
function V.Cid(src) return src and RM.GetCid(src) or nil end
function V.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function V.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function V.ValidCid(cid) return RM.V.Str(cid, 64, '^[%w_%-:%.]+$') end
function V.Money(c) return RM.FormatMoney(c) end
function V.CityLabel(city)
    local cities = RM.SafeExport('rm_core_bridge', 'GetCities', {}) or {}
    local c = cities[city]
    return (type(c) == 'table' and c.label) or (type(c) == 'string' and c) or city
end
function V.StableLabel(id) return (C.Stables[id] or {}).label or tostring(id) end
function V.Vec(v) return vector3(v.x, v.y, v.z) end

-- Job-Creator
function V.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) == true end
function V.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
function V.IsMember(src, job) return RM.SafeExport('rm_job_creator', 'IsMember', false, src, job) == true end
function V.OnDuty(src, job) return RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, job) == true end
function V.JobFunds(job) return tonumber(RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, job)) or 0 end
function V.JobTake(job, amount, reason)
    if amount <= 0 then return true end
    local ok, why = RM.SafeExport('rm_job_creator', 'RemoveJobFunds', false, job, amount, ('stables:%s'):format(reason):sub(1, 128))
    if ok then return true end
    return false, why or 'insufficient_job_funds'
end
function V.JobPut(job, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_job_creator', 'AddJobFunds', false, job, amount, ('stables:%s'):format(reason):sub(1, 128)) == true
end

-- Geld: Bank bevorzugt (rm_banking), sonst Bargeld
function V.Pay(src, amount, reason)
    if amount <= 0 then return true, 'none' end
    if RM.IsStarted('rm_banking') then
        return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason)
    end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true, 'cash' end
    return false, why or 'insufficient_funds'
end
--- Gutschrift an einen Charakter (online oder offline). via = 'cash' erzwingt Bargeld.
function V.Payout(cid, amount, reason, via)
    if amount <= 0 then return true end
    local src = V.SrcOf(cid)
    if via ~= 'cash' and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    if src then return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end
--- NPC-Geld (Geldschoepfung, nur mit Kappe aufrufen)
function V.GiveCash(src, amount, reason)
    if amount <= 0 then return true end
    return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true
end

-- Steuern (rm_government)
function V.TaxOf(city, kind, gross)
    if not RM.IsStarted('rm_government') or gross <= 0 then return 0 end
    return math.max(0, tonumber(RM.SafeExport('rm_government', 'CalcTax', 0, city, kind, gross)) or 0)
end
function V.BookTax(city, kind, tax, reason)
    if tax <= 0 then return true end
    if RM.IsStarted('rm_government') and RM.SafeExport('rm_government', 'BookTax', false, city, kind, tax, reason) == true then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, tax, ('stables:%s'):format(reason):sub(1, 128)) == true
end

--- Handelsprotokoll
function V.LogTrade(kind, horseId, wagonId, from, to, price, tax, stable)
    MySQL.insert('INSERT INTO rm_stable_trades (kind, horse_id, wagon_id, from_cid, to_cid, price, tax, stable, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { kind, horseId, wagonId, from or '', to or '', price or 0, tax or 0, stable or '', os.time() })
end

---------------------------------------------------------------------------
-- Kappen (je Charakter & Topf, ueberleben Neustarts)
---------------------------------------------------------------------------
local function capKey(who, bucket) return who .. '|' .. bucket end
local function capEntry(who, bucket)
    local k = capKey(who, bucket)
    local e = V.Caps[k]
    if e == nil then
        local row = MySQL.single.await('SELECT window_start, amount FROM rm_stable_caps WHERE cid = ? AND bucket = ?', { who, bucket })
        e = row and { start = L.Int(row.window_start), sum = L.Int(row.amount) } or false
        V.Caps[k] = e
    end
    return e or nil
end
function V.CapRoom(who, bucket, window, cap)
    local e = capEntry(who, bucket)
    if not e or os.time() - e.start >= window then return cap end
    return math.max(0, cap - e.sum)
end
--- Bucht amount auf die Kappe (vorher CapRoom pruefen)
function V.CapAdd(who, bucket, window, amount)
    local now = os.time()
    local e = capEntry(who, bucket)
    if not e or now - e.start >= window then e = { start = now, sum = 0 } end
    e.sum = e.sum + amount
    V.Caps[capKey(who, bucket)] = e
    MySQL.insert([[INSERT INTO rm_stable_caps (cid, bucket, window_start, amount) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE window_start = VALUES(window_start), amount = VALUES(amount)]], { who, bucket, e.start, e.sum })
end
function V.CapGiveBack(who, bucket, amount)
    local e = V.Caps[capKey(who, bucket)]
    if not e or amount <= 0 then return end
    e.sum = math.max(0, e.sum - amount)
    MySQL.update('UPDATE rm_stable_caps SET amount = ? WHERE cid = ? AND bucket = ?', { e.sum, who, bucket })
end

---------------------------------------------------------------------------
-- Orte
---------------------------------------------------------------------------
function V.StableAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, s in pairs(C.Stables) do
        if #(pc - s.coords) <= C.InteractRadius + 0.5 then return id, s end
    end
    return nil
end
function V.RequireStable(src)
    local id, s = V.StableAt(src)
    if not id then return nil, nil, 'not_at_stable' end
    return id, s
end
--- Naechster Stall zu einer Position
function V.NearestStable(coords)
    local best, bestD
    for id, s in pairs(C.Stables) do
        local d = #(coords - s.coords)
        if not bestD or d < bestD then best, bestD = id, d end
    end
    return best, bestD
end

--- Entitaet zu einer Netz-ID (oder nil)
function V.Entity(netId)
    netId = L.Int(netId)
    if netId <= 0 then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) then return ent end
    return nil
end
function V.DeleteNet(netId)
    local ent = V.Entity(netId)
    if ent then DeleteEntity(ent) end
end

---------------------------------------------------------------------------
-- Zustimmung (RedM-Prompt beim Gefragten, kein NUI-Fokus)
---------------------------------------------------------------------------
function V.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Annehmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

---------------------------------------------------------------------------
-- Inventar-Hilfen
---------------------------------------------------------------------------
--- Satteltaschen/Ladeflaeche leer? (geladenes ox-Inventar oder gespeicherte Zeile)
function V.EntityInvEmpty(kind, id)
    local invId = RM.SafeExport('rm_core_bridge', 'EntityInventoryId', nil, kind, id)
    if not invId then return true end
    if RM.IsStarted('ox_inventory') then
        local ok, inv = pcall(function() return exports.ox_inventory:GetInventory(invId, false) end)
        if ok and type(inv) == 'table' and type(inv.items) == 'table' then
            return next(inv.items) == nil
        end
    end
    local ok, data = pcall(MySQL.scalar.await, 'SELECT data FROM ox_inventory WHERE name = ? LIMIT 1', { invId })
    if not ok or data == nil or data == '' then return true end
    local list = RM.JsonDecode(data, {})
    return type(list) ~= 'table' or next(list) == nil
end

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
    V.RunHooks('dropped', source)
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_stables startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_stables startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_stables.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    math.randomseed(os.time() ~ (GetGameTimer() & 0xffff))
    V.StartedAt = os.time()
    V.RunHooks('ready')
    V.Ready = true
    RM.Log('INFO', 'rm_stables bereit (%d Staelle, %d Katalogpferde, %d Wagen).', RM.TableSize(C.Stables), #C.Catalog, #C.Wagons)
    while true do
        Wait(15000)
        V.RunHooks('tick', os.time())
        if V.Due('caps_gc', 3600) then
            local now = os.time()
            for k, e in pairs(V.Caps) do
                if e == false or now - e.start > 2 * 86400 then V.Caps[k] = nil end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    -- Ausgegebene Tiere/Wagen entfernen; Status bleibt 'out' und wird beim naechsten Start bereinigt
    for _, o in pairs(V.Out) do pcall(V.DeleteNet, o.netId) end
    for _, o in pairs(V.WagonsOut) do pcall(V.DeleteNet, o.netId) end
    for netId in pairs(V.Pool) do pcall(V.DeleteNet, netId) end
end)
