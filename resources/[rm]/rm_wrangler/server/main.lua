--[[
    rm_wrangler :: server/main.lua
    Kern: Zustand, Hilfen (Job-Creator, Geld, Steuern, Job-Kassen), Koppel-Erkennung, zeitgesteuerte Arbeit,
    Callback-Wrapper, Lebenszyklus.

    Grundsaetze:
      * Wildpferde vergibt allein der Server (Modell, Werte, Punkt, Einmal-Token); gemeldete Entitaeten werden geprueft.
      * Einfangen nur mit wrangler.capture (Quote), Lasso und Halfter im Inventar, Server-Distanz und Geschicklichkeitstest.
      * Jeder Statuswechsel ist ein bedingtes UPDATE (leading -> corral -> broken -> sold/kept/released); Geld fliesst erst danach.
      * Geldschoepfung (Haendler) nur in die Betriebskasse und gedeckelt je Betrieb und Verkaeufer in 24 h.
]]

Wrangler = {
    Ready = false,
    Wild = {},         -- [netId] = { zone, model, tier, gender, stats, spawnedAt, spookUntil, claim }
    WildPending = {},  -- [token] = { zone, model, tier, gender, stats, src, x, y, z, expires }
    Herd = {},         -- [zoneId] = { nextSpawn, idleSince }
    Leading = {},      -- [netId] = { id, src, cid, expires, label }
    Busy = {},         -- [src] = { cancelled }
    FailUntil = {},    -- [src] = os.time() bis zum naechsten Fangversuch
    Hooks = { ready = {}, tick = {}, dropped = {} },
}
local V = Wrangler
local C = Config
local L = WranglerLogic
local RES = GetCurrentResourceName()

function V.On(event, fn) table.insert(V.Hooks[event], fn) end
function V.RunHooks(event, ...)
    for _, fn in ipairs(V.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_wrangler Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function V.Audit(src, action, data, sev) RM.Audit(src, 'wrangler', action, data, sev or 0) end
function V.Cid(src) return src and RM.GetCid(src) or nil end
function V.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function V.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function V.Money(c) return RM.FormatMoney(c) end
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
function V.IsMember(src, job) return RM.SafeExport('rm_job_creator', 'IsMember', false, src, job) == true end
function V.OnDuty(src, job) return RM.SafeExport('rm_job_creator', 'IsOnDuty', false, src, job) == true end
function V.JobFunds(job) return tonumber(RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, job)) or 0 end
function V.JobTake(job, amount, reason)
    if amount <= 0 then return true end
    local ok, why = RM.SafeExport('rm_job_creator', 'RemoveJobFunds', false, job, amount, ('wrangler:%s'):format(reason):sub(1, 128))
    if ok then return true end
    return false, why or 'insufficient_job_funds'
end
function V.JobPut(job, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_job_creator', 'AddJobFunds', false, job, amount, ('wrangler:%s'):format(reason):sub(1, 128)) == true
end
function V.SkillCheck(src, difficulty)
    return RM.SafeExport('rm_job_creator', 'StartSkillCheck', false, src, difficulty or 'medium') == true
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
function V.Payout(cid, amount, reason, via)
    if amount <= 0 then return true end
    local src = V.SrcOf(cid)
    if via ~= 'cash' and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    if src then return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end

-- Steuern (rm_government)
function V.TaxOf(city, kind, gross)
    if not RM.IsStarted('rm_government') or gross <= 0 then return 0 end
    return math.max(0, math.min(gross, tonumber(RM.SafeExport('rm_government', 'CalcTax', 0, city, kind, gross)) or 0))
end
function V.BookTax(city, kind, tax, reason)
    if tax <= 0 then return true end
    if RM.IsStarted('rm_government') and RM.SafeExport('rm_government', 'BookTax', false, city, kind, tax, reason) == true then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, tax, ('wrangler:%s'):format(reason):sub(1, 128)) == true
end

-- Inventar
function V.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function V.HasLasso(src)
    for _, w in ipairs(C.Capture.Lassos) do
        if V.Count(src, w) > 0 then return true end
    end
    return false
end

-- rm_stables
function V.BreedInfo(model) return RM.SafeExport('rm_stables', 'GetBreedInfo', nil, model) end
function V.Value(model, stats) return math.max(0, tonumber(RM.SafeExport('rm_stables', 'EstimateValue', 0, model, stats)) or 0) end

---------------------------------------------------------------------------
-- Orte und Entitaeten
---------------------------------------------------------------------------
function V.CorralAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, c in pairs(C.Corrals) do
        if #(pc - c.coords) <= c.radius then return id, c end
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
-- Datensaetze
---------------------------------------------------------------------------
function V.GetRow(id)
    local r = MySQL.single.await('SELECT * FROM rm_wrangler_horses WHERE id = ?', { id })
    if not r then return nil end
    r.id = L.Int(r.id)
    r.stats = RM.JsonDecode(r.stats, {})
    r.progress = L.Int(r.progress)
    r.sessions = L.Int(r.sessions)
    r.last_session = L.Int(r.last_session)
    return r
end
function V.BreedLabel(model)
    local b = V.BreedInfo(model)
    return b and b.label or model
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Arbeit (Server misst; Bewegung, Tod, Verlassen brechen ab)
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
    V.FailUntil[src] = nil
    V.RunHooks('dropped', src)
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_wrangler startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_wrangler startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_stables', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_stables nicht bereit - rm_wrangler startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_wrangler.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    -- Modelle pruefen: nur Pferde, die rm_stables kennt (sonst koennten sie nie eingetragen werden)
    for zoneId, z in pairs(C.Herds) do
        for _, e in ipairs(z.horses) do
            if not V.BreedInfo(e.model) then
                RM.Log('WARN', 'rm_wrangler: Modell %s (Herde %s) ist in rm_stables unbekannt und wird nie erscheinen.', e.model, zoneId)
                e.weight = 0
            end
            if not C.Tiers[e.tier] then e.tier = 'common' end
        end
    end
    math.randomseed(os.time() ~ (GetGameTimer() & 0xffff))
    V.RunHooks('ready')
    V.Ready = true
    RM.Log('INFO', 'rm_wrangler bereit (%d Herden, %d Koppeln).', RM.TableSize(C.Herds), RM.TableSize(C.Corrals))
    while true do
        Wait(C.Spawn.TickSeconds * 1000)
        V.RunHooks('tick', os.time())
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for netId in pairs(V.Wild) do pcall(V.DeleteNet, netId) end
    for netId in pairs(V.Leading) do pcall(V.DeleteNet, netId) end
end)
