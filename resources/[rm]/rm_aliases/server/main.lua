--[[
    rm_aliases :: server/main.lua
    Kern: Zustand, Hilfen, Rufzeichen-Datensaetze, Maske, Callback-Wrapper, Lebenszyklus.

    Grundsaetze:
      * Maskiert ist, wer ein Rufzeichen gewaehlt hat, das Halstuch im Gepaeck traegt und /maske benutzt. Nur der Server fuehrt diesen Zustand.
      * Taten melden andere Module serverseitig (Export AddNotoriety). Maskiert -> Rufzeichen, sonst -> Fahndung auf die Person (rm_law).
      * Kopfgeld = Treuhand aus der Staatskasse; jede Buchung ist ein bedingtes UPDATE auf die alte Treuhand.
      * Die Verbindung Rufzeichen -> Person sieht das Gesetz erst nach Enttarnung (Maske abgenommen, vor Zeugen demaskiert, ausgeliefert).
]]

Aliases = {
    Ready = false,
    Masked = {},      -- [src] = { cid, alias, since }
    Hooks = { ready = {}, tick = {}, dropped = {}, loaded = {} },
}
local A = Aliases
local C = Config
local AL = AliasLogic
local RES = GetCurrentResourceName()

function A.On(event, fn) table.insert(A.Hooks[event], fn) end
function A.RunHooks(event, ...)
    for _, fn in ipairs(A.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_aliases Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function A.Audit(src, action, data, sev) RM.Audit(src, 'aliases', action, data, sev or 0) end
function A.Cid(src) return src and RM.GetCid(src) or nil end
function A.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function A.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function A.Money(c) return RM.FormatMoney(c) end
function A.License(src) return RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) end
function A.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) == true end
function A.HasAny(src, caps)
    for _, cap in ipairs(caps) do
        if A.Has(src, cap) then return cap end
    end
    return nil
end
function A.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
function A.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
function A.Region(coords)
    if not coords then return 'unknown' end
    return RM.SafeExport('rm_core_bridge', 'GetRegionAt', 'unknown', { x = coords.x, y = coords.y, z = coords.z }) or 'unknown'
end
local regionLabels
function A.RegionLabel(key)
    if not regionLabels then
        regionLabels = {}
        for _, r in ipairs(RM.SafeExport('rm_core_bridge', 'GetRegions', {}) or {}) do regionLabels[r.key] = r.label end
    end
    return regionLabels[key] or (key ~= '' and key) or 'unbekannt'
end
function A.Payout(cid, amount, reason)
    if amount <= 0 then return true end
    local src = A.SrcOf(cid)
    if RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    if src then return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end
function A.LawNear(coords, radius)
    for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, 'law') or {}) do
        local c = RM.GetCoords(p.source)
        if c and #(c - coords) <= radius then return p.source end
    end
    return nil
end
function A.IsCuffed(src) return RM.SafeExport('rm_law', 'IsCuffed', false, src) == true end

---------------------------------------------------------------------------
-- Datensaetze
---------------------------------------------------------------------------
function A.Row(cid)
    if type(cid) ~= 'string' then return nil end
    local r = MySQL.single.await([[SELECT a.*, COALESCE(b.escrow, 0) AS escrow, COALESCE(b.paid_total, 0) AS paid_total
        FROM rm_aliases a LEFT JOIN rm_alias_bounties b ON b.cid = a.cid WHERE a.cid = ?]], { cid })
    if not r then return nil end
    r.notoriety = AL.Int(r.notoriety)
    r.escrow = AL.Int(r.escrow)
    r.regions = RM.JsonDecode(r.regions, {})
    if type(r.regions) ~= 'table' then r.regions = {} end
    r.revealed = tonumber(r.revealed) == 1
    for _, k in ipairs({ 'last_seen_at', 'last_crime_at', 'last_decay_at', 'protect_until', 'changed_at' }) do r[k] = AL.Int(r[k]) end
    return r
end

---------------------------------------------------------------------------
-- Maske
---------------------------------------------------------------------------
function A.SetMasked(src, rec)
    A.Masked[src] = rec
    RM.SafeExport('rm_core_bridge', 'SetPlayerState', false, src, 'rm_masked', rec and rec.alias or false)
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':masked', src, rec and rec.alias or false) end
end

--- Oeffentlicher Name fuer Meldungen: Rufzeichen, wenn maskiert, sonst nil (der Aufrufer nennt dann keinen Namen)
function A.PublicName(src)
    local m = A.Masked[tonumber(src) or -1]
    return m and m.alias or nil
end

--- Enttarnen (idempotent). how: unmasked | witnessed | claimed | admin
function A.Reveal(cid, bySrc, how)
    local aff = MySQL.update.await('UPDATE rm_aliases SET revealed = 1, revealed_by = ?, revealed_how = ? WHERE cid = ? AND revealed = 0',
        { bySrc and (A.Cid(bySrc) or '') or 'system', how, cid })
    if (aff or 0) ~= 1 then return false end
    local r = A.Row(cid)
    if r then
        RM.SafeExport('rm_law', 'AddRecord', false, cid, 'alias', ('Rufzeichen "%s" zugeordnet (%s)'):format(r.alias, how), { alias = r.alias, how = how }, '')
    end
    A.Audit(bySrc, 'alias_revealed', { cid = cid, how = how }, 1)
    return true
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Arbeit
---------------------------------------------------------------------------
A.Busy = {}
function A.Timed(src, opts)
    if A.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    A.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = opts.seconds, label = opts.label })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(opts.seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if opts.check then
            local okC, whyC = opts.check()
            if not okC then ok, why = false, whyC or 'cancelled' break end
        end
    end
    A.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

RM.RegisterCallback(RES .. ':cancel', function(src)
    local job = A.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

function A.Callback(name, handler, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not A.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    local job = A.Busy[src]
    if job then job.cancelled = true end
    A.Masked[src] = nil
    A.RunHooks('dropped', src)
end)

AddEventHandler('rm:playerUnloaded', function(src)
    if A.Masked[src] then A.SetMasked(src, nil) end
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_aliases startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_aliases startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_aliases.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    if not RM.SafeExport('rm_core_bridge', 'ItemExists', false, C.Mask.Item) then
        RM.Log('WARN', 'rm_aliases: Gegenstand %s fehlt in ox_inventory/data/items.lua - Maskieren unmoeglich.', C.Mask.Item)
    end
    A.RunHooks('ready')
    A.Ready = true
    RM.Log('INFO', 'rm_aliases bereit.')
    while true do
        Wait(C.TickSeconds * 1000)
        A.RunHooks('tick', os.time())
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for src in pairs(A.Masked) do pcall(RM.SafeExport, 'rm_core_bridge', 'SetPlayerState', false, src, 'rm_masked', false) end
end)
