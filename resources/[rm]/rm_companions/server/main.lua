--[[
    rm_companions :: server/main.lua
    Kern: Zustand, Hilfen (Job-Creator, Geld, Steuern, Zustimmung), Zwinger-Erkennung, zeitgesteuerte Arbeit,
    Callback-Wrapper, Lebenszyklus.

    Grundsaetze:
      * Besitz, Status, Pflege, Gehorsam und Werte bestimmt allein der Server; Statuswechsel sind bedingte UPDATEs.
      * Ausgegebene Hunde meldet der Client mit Einmal-Token; der Server prueft Netz-ID, Modell, Typ, Besitzer und Spawnpunkt.
      * Befehle (Fuss, Sitz, Bleib, Wache) sind reine Darstellung beim Besitzer; sie beruehren keine Werte.
      * K9: nur mit law.k9 im Dienst und Job-Pool; Faehrten aus server-seitig gesammelten Positionen (kein Client-Input).
]]

Companions = {
    Ready = false,
    Out = {},          -- [dogId] = { src, cid, netId, kennel, downed, feedAt, brushAt, petAt, lastCall }
    Pending = {},      -- [token] = { kind, id, src, cid, model, spawn, expires, ... }
    K9 = {},           -- [netId] = { src, job, model, label }
    Crumbs = {},       -- [src] = { {t,x,y,z}, ... }
    Busy = {},
    Hooks = { ready = {}, tick = {}, dropped = {} },
}
local V = Companions
local C = Config
local L = CompanionLogic
local RES = GetCurrentResourceName()

function V.On(event, fn) table.insert(V.Hooks[event], fn) end
function V.RunHooks(event, ...)
    for _, fn in ipairs(V.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_companions Hook %s: %s', event, tostring(err)) end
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
function V.Audit(src, action, data, sev) RM.Audit(src, 'companions', action, data, sev or 0) end
function V.Cid(src) return src and RM.GetCid(src) or nil end
function V.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function V.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function V.ValidCid(cid) return RM.V.Str(cid, 64, '^[%w_%-:%.]+$') end
function V.Money(c) return RM.FormatMoney(c) end
function V.KennelLabel(id) return (C.Kennels[id] or {}).label or tostring(id) end
function V.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function V.ItemLabel(item)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    return type(d) == 'table' and d.label or item
end

-- Job-Creator
function V.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) == true end
function V.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
function V.OnDuty(src, job) return RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, job) == true end

-- Geld
function V.Pay(src, amount, reason)
    if amount <= 0 then return true, 'none' end
    if RM.IsStarted('rm_banking') then
        return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason)
    end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true, 'cash' end
    return false, why or 'insufficient_funds'
end
function V.Payout(cid, amount, reason, via)
    if amount <= 0 then return true end
    local src = V.SrcOf(cid)
    if via ~= 'cash' and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    if src then return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end
function V.GiveCash(src, amount, reason)
    if amount <= 0 then return true end
    return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true
end
function V.TaxOf(city, kind, gross)
    if not RM.IsStarted('rm_government') or gross <= 0 then return 0 end
    return math.max(0, math.min(gross, tonumber(RM.SafeExport('rm_government', 'CalcTax', 0, city, kind, gross)) or 0))
end
function V.BookTax(city, kind, tax, reason)
    if tax <= 0 then return true end
    if RM.IsStarted('rm_government') and RM.SafeExport('rm_government', 'BookTax', false, city, kind, tax, reason) == true then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, tax, ('companions:%s'):format(reason):sub(1, 128)) == true
end
function V.Treasury(city, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, ('companions:%s'):format(reason):sub(1, 128)) == true
end
function V.LogTrade(kind, dogId, from, to, price, tax, kennel)
    MySQL.insert('INSERT INTO rm_companion_trades (kind, dog_id, from_cid, to_cid, price, tax, kennel, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { kind, dogId, from or '', to or '', price or 0, tax or 0, kennel or '', os.time() })
end

---------------------------------------------------------------------------
-- Orte und Entitaeten
---------------------------------------------------------------------------
function V.KennelAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, k in pairs(C.Kennels) do
        if #(pc - k.coords) <= C.InteractRadius + 0.5 then return id, k end
    end
    return nil
end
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
local function u32(n) return (tonumber(n) or 0) & 0xFFFFFFFF end
function V.SameModel(ent, model) return u32(GetEntityModel(ent)) == u32(joaat(model)) end

---------------------------------------------------------------------------
-- Zustimmung (RedM-Prompt beim Gefragten)
---------------------------------------------------------------------------
function V.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Annehmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Arbeit (Server misst; Bewegung, Tod, Verlassen, weglaufender Hund brechen ab)
---------------------------------------------------------------------------
function V.Timed(src, opts)
    if V.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    V.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = opts.seconds, label = opts.label, anim = opts.anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(opts.seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
        if opts.ent and (not DoesEntityExist(opts.ent) or #(GetEntityCoords(opts.ent) - pos) > (opts.radius or 4.0) + 1.5) then ok, why = false, 'dog_moved' break end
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
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_companions startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_companions startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_companions.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    math.randomseed(os.time() ~ (GetGameTimer() & 0xffff))
    V.RunHooks('ready')
    V.Ready = true
    RM.Log('INFO', 'rm_companions bereit (%d Zwinger, %d Rassen).', RM.TableSize(C.Kennels), RM.TableSize(C.Breeds))
    while true do
        Wait(10000)
        V.RunHooks('tick', os.time())
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, o in pairs(V.Out) do pcall(V.DeleteNet, o.netId) end
    for netId in pairs(V.K9) do pcall(V.DeleteNet, netId) end
end)
