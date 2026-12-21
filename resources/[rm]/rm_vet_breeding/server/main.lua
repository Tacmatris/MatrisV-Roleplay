--[[
    rm_vet_breeding :: server/main.lua
    Kern: Zustand, Hilfen (Geld, Job-Kasse, Zustimmung), Tier-Aufloesung (Pferd aus rm_stables, Hund aus rm_companions),
    zeitgesteuerte Behandlung (Server misst die Zeit), Behandlungsakte, Callback-Wrapper, Lebenszyklus.
]]

Vet = {
    Ready = false,
    Busy = {},
    Hooks = { ready = {}, tick = {}, dropped = {} },
}
local V = Vet
local C = Config
local RES = GetCurrentResourceName()

function V.On(event, fn) table.insert(V.Hooks[event], fn) end
function V.RunHooks(event, ...)
    for _, fn in ipairs(V.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_vet_breeding Hook %s: %s', event, tostring(err)) end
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
function V.Audit(src, action, data, sev) RM.Audit(src, 'vet', action, data, sev or 0) end
function V.Cid(src) return src and RM.GetCid(src) or nil end
function V.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function V.License(src) return RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) or '' end
function V.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function V.Money(c) return RM.FormatMoney(c) end
function V.ItemLabel(item) return (RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item) or {}).label or item end

function V.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) == true end
function V.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
function V.VetsOnDuty() return tonumber(RM.SafeExport('rm_job_creator', 'GetOnDutyCount', 0, C.Job)) or 0 end
function V.JobPut(amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_job_creator', 'AddJobFunds', false, C.Job, amount, ('vet:%s'):format(reason):sub(1, 128)) == true
end

function V.Pay(src, amount, reason)
    if amount <= 0 then return true, 'none' end
    if RM.IsStarted('rm_banking') then return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason) end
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
function V.TaxOf(city, kind, gross)
    if not RM.IsStarted('rm_government') or gross <= 0 then return 0 end
    return math.max(0, tonumber(RM.SafeExport('rm_government', 'CalcTax', 0, city, kind, gross)) or 0)
end
function V.Treasury(city, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, ('vet:%s'):format(reason):sub(1, 128)) == true
end
function V.BookTax(city, kind, tax, reason)
    if tax <= 0 then return true end
    if RM.IsStarted('rm_government') and RM.SafeExport('rm_government', 'BookTax', false, city, kind, tax, reason) == true then return true end
    return V.Treasury(city, tax, reason)
end

function V.Entity(netId)
    netId = math.tointeger(tonumber(netId)) or 0
    if netId <= 0 then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) then return ent end
    return nil
end

---------------------------------------------------------------------------
-- Orte
---------------------------------------------------------------------------
function V.ClinicAt(src, radius)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, c in pairs(C.Clinics) do
        if #(pc - c.coords) <= (radius or C.InteractRadius) + 0.5 then return id, c end
    end
    return nil
end
--- In einer Praxis oder an einem Stall (fuer Beurkundung, Stall-Patienten). Rueckgabe: { kind, id, coords, city, stable }
function V.PracticeAt(src)
    local id, c = V.ClinicAt(src, C.PracticeRadius)
    if id then return { kind = 'clinic', id = id, coords = c.coords, city = c.city, stable = c.stable, label = c.label } end
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for _, s in ipairs(RM.SafeExport('rm_stables', 'GetStables', {}) or {}) do
        if #(pc - s.coords) <= C.PracticeRadius then return { kind = 'stable', id = s.id, coords = s.coords, city = s.city, stable = s.id, label = s.label } end
    end
    return nil
end

---------------------------------------------------------------------------
-- Tiere (Pferd: rm_stables, Hund: rm_companions)
---------------------------------------------------------------------------
--- Rueckgabe: { species, id, rec, ent, netId } | nil
function V.AnimalByNet(netId)
    local ent = V.Entity(netId)
    if not ent then return nil end
    local state = Entity(ent).state
    if state.rm_horse and RM.IsStarted('rm_stables') then
        local h = RM.SafeExport('rm_stables', 'GetHorseByNet', nil, netId)
        if h then return { species = 'horse', id = h.id, rec = h, ent = ent, netId = math.tointeger(netId) } end
    end
    if state.rm_dog and RM.IsStarted('rm_companions') then
        local d = RM.SafeExport('rm_companions', 'GetCompanionByNet', nil, netId)
        if d then return { species = 'dog', id = d.id, rec = d, ent = ent, netId = math.tointeger(netId) } end
    end
    return nil
end

function V.AnimalById(species, id)
    if species == 'horse' then
        local h = RM.SafeExport('rm_stables', 'GetHorse', nil, id)
        return h and { species = 'horse', id = h.id, rec = h } or nil
    elseif species == 'dog' and RM.IsStarted('rm_companions') then
        local d = RM.SafeExport('rm_companions', 'GetCompanion', nil, id)
        return d and { species = 'dog', id = d.id, rec = d } or nil
    end
    return nil
end

function V.RemoveAilment(a, ailment, bySrc)
    local res = a.species == 'horse' and 'rm_stables' or 'rm_companions'
    local ok, why = RM.SafeExport(res, 'RemoveAilment', false, a.id, ailment, bySrc)
    if ok then return true end
    return false, why or 'treat_failed'
end

function V.Labels(list)
    local out = {}
    for _, a in ipairs(list or {}) do out[#out + 1] = { key = a, label = C.AilmentLabels[a] or a } end
    return out
end

---------------------------------------------------------------------------
-- Behandlungsakte
---------------------------------------------------------------------------
function V.Record(species, id, kind, note, src)
    MySQL.insert('INSERT INTO rm_vet_records (species, animal_id, kind, note, vet_cid, vet_name, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { species, id, kind, tostring(note or ''):sub(1, 160), src and V.Cid(src) or '', src and V.Name(src):sub(1, 64) or 'Praxis', os.time() })
end
function V.Records(species, id, limit)
    return MySQL.query.await('SELECT kind, note, vet_name, created_at FROM rm_vet_records WHERE species = ? AND animal_id = ? ORDER BY id DESC LIMIT ?',
        { species, id, limit or 8 }) or {}
end

---------------------------------------------------------------------------
-- Zustimmung (RedM-Prompt beim Gefragten)
---------------------------------------------------------------------------
function V.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Annehmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Behandlung (Server misst; Tierarzt muss stehen bleiben, Tier muss bleiben)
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
        if opts.ent and (not DoesEntityExist(opts.ent) or #(GetEntityCoords(opts.ent) - pos) > C.TreatRadius + 1.5) then ok, why = false, 'animal_moved' break end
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
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_vet_breeding startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_vet_breeding startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_stables', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_stables nicht bereit - rm_vet_breeding startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_vet.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    math.randomseed(os.time() ~ (GetGameTimer() & 0xffff))
    V.RunHooks('ready')
    V.Ready = true
    RM.Log('INFO', 'rm_vet_breeding bereit (%d Praxen).', RM.TableSize(C.Clinics))
    while true do
        Wait(60000)
        V.RunHooks('tick', os.time())
    end
end)
