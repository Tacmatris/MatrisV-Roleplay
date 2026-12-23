--[[
    rm_justice_crime :: server/main.lua
    Kern: Zustand, Hilfen (Job-Creator, Geld, rm_law, rm_aliases), Orte, Zustimmung, zeitgesteuerte Arbeit,
    Gegenzeichnung (Begnadigung), Callback-Wrapper, Lebenszyklus.

    Grundsaetze:
      * Jede Amtshandlung prueft die Capability im Job-Creator (justice.prosecute/defend/clerk/judge/bail/pardon) - keine Job-Strings.
      * Niemand richtet in eigener Sache: gleiche cid oder gleiche Lizenz (Zweitcharakter) wird abgewiesen.
      * Urteile laufen ueber rm_law (Bussgeld, Haft); Statuswechsel zuerst (bedingtes UPDATE), Folgen danach.
      * Ueberfaelle: Feuerwaffe in der Hand, Rivalitaetsquote (CheckActivityRule), Sperren je Ziel, Tagesdeckel, Beute = Schwarzgeld.
]]

Justice = {
    Ready = false,
    Busy = {},
    Signoffs = {},    -- [id] = { kind, data, requesterCid }
    Hooks = { ready = {}, tick = {}, dropped = {} },
}
local J = Justice
local C = Config
local RES = GetCurrentResourceName()

function J.On(event, fn) table.insert(J.Hooks[event], fn) end
function J.RunHooks(event, ...)
    for _, fn in ipairs(J.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_justice_crime Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function J.Audit(src, action, data, sev) RM.Audit(src, 'justice', action, data, sev or 0) end
function J.Cid(src) return src and RM.GetCid(src) or nil end
function J.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function J.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function J.License(src) return RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) or '' end
function J.Money(c) return RM.FormatMoney(c) end
function J.Actor(src) return { cid = J.Cid(src), license = J.License(src) } end

function J.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) == true end
--- Recht vorhanden, ggf. nur mit Gegenzeichnung (signoff_required zaehlt als "darf beantragen")
function J.Can(src, cap, ctx)
    local ok, why = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
    return ok == true or why == 'signoff_required', why
end
function J.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
function J.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end

-- Geld
function J.Pay(src, amount, reason)
    if amount <= 0 then return true, 'none' end
    if RM.IsStarted('rm_banking') then return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason) end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true, 'cash' end
    return false, why or 'insufficient_funds'
end
function J.Payout(cid, amount, reason)
    if amount <= 0 then return true end
    local src = J.SrcOf(cid)
    if RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    if src then return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end
function J.Treasury(city, amount, reason)
    if amount <= 0 then return true end
    if RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, ('justice:%s'):format(reason):sub(1, 128)) == true then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, 'state', amount, ('justice:%s'):format(reason):sub(1, 128)) == true
end

-- rm_law / rm_aliases
function J.NotifyLaw(title, msg, coords) RM.SafeExport('rm_law', 'NotifyLaw', false, title, msg, coords) end
function J.Notoriety(src, kind, coords) return RM.SafeExport('rm_aliases', 'AddNotoriety', nil, src, nil, kind, coords) end
function J.PublicName(src) return RM.SafeExport('rm_aliases', 'PublicName', nil, src) end
function J.PersonName(cid)
    local s = J.SrcOf(cid)
    if s then return J.Name(s) end
    return MySQL.scalar.await('SELECT name FROM rm_law_people WHERE cid = ?', { cid })
end

--- Erster krimineller Beruf eines Spielers (im Dienst bevorzugt)
function J.CriminalJob(src)
    local best
    for _, m in ipairs(RM.SafeExport('rm_job_creator', 'GetMemberships', {}, src) or {}) do
        if m.faction == 'criminal' then
            if m.onDuty then return m.name end
            best = best or m.name
        end
    end
    return best
end

---------------------------------------------------------------------------
-- Orte
---------------------------------------------------------------------------
function J.CourtAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, c in pairs(C.Courts) do
        if #(pc - c.clerk) <= C.InteractRadius + 1.0 or #(pc - c.bench) <= C.InteractRadius + 1.0 then return id, c end
    end
    return nil
end
function J.AtBench(src, courtId)
    local c = C.Courts[courtId]
    local pc = RM.GetCoords(src)
    return c ~= nil and pc ~= nil and #(pc - c.bench) <= C.InteractRadius + 2.0
end
function J.InCourtroom(src, courtId)
    local c = C.Courts[courtId]
    local pc = src and RM.GetCoords(src)
    return c ~= nil and pc ~= nil and #(pc - c.bench) <= c.radius
end

---------------------------------------------------------------------------
-- Zustimmung, zeitgesteuerte Arbeit
---------------------------------------------------------------------------
function J.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Zustimmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

function J.Timed(src, opts)
    if J.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    J.Busy[src] = job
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
        if opts.check then
            local okC, whyC = opts.check()
            if not okC then ok, why = false, whyC or 'cancelled' break end
        end
    end
    J.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

RM.RegisterCallback(RES .. ':cancel', function(src)
    local job = J.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Gegenzeichnung (Begnadigung) ueber den Job-Creator
---------------------------------------------------------------------------
J.SignoffHandlers = {}

function J.RequestSignoff(src, cap, kind, data, summary)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    local ok, idOrReason = RM.Jobs.RequestSignoff(src, cap, { summary = summary, kind = kind }, RES .. ':signoff', {})
    if not ok then return false, idOrReason end
    J.Signoffs[idOrReason] = { kind = kind, cap = cap, requesterCid = J.Cid(src), data = data or {}, created = os.time() }
    J.Audit(src, 'signoff_requested', { kind = kind, id = idOrReason }, 1)
    return true, idOrReason
end

-- Nur serverseitig (AddEventHandler, kein RegisterNetEvent) -> nicht vom Client ausloesbar
AddEventHandler(RES .. ':signoff', function(id, rsrc, _, token, status)
    local s = J.Signoffs[id]
    if not s then return end
    J.Signoffs[id] = nil
    if status ~= 'approved' or not token then
        if rsrc then RM.Notify(rsrc, 'Die Gegenzeichnung wurde verweigert oder ist abgelaufen.', 'error') end
        return
    end
    local handler = J.SignoffHandlers[s.kind]
    if handler then
        local ok, err = pcall(handler, s, rsrc, token)
        if not ok then RM.Log('ERROR', 'rm_justice_crime Freigabe %s: %s', s.kind, tostring(err)) end
    end
end)

function J.Callback(name, handler, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not J.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    local job = J.Busy[src]
    if job then job.cancelled = true end
    J.RunHooks('dropped', src)
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_justice_crime startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_justice_crime startet nicht.')
        return
    end
    RM.WaitForResource('rm_law', 60000)
    if not RM.RunMigrations({ 'sql/001_justice.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    for _, item in ipairs({ C.Robbery.DirtyItem, C.Case.SummonsItem, C.Case.VerdictItem, C.Bail.ReceiptItem, C.Pardon.Item, C.BankRobbery.Charge }) do
        if not RM.SafeExport('rm_core_bridge', 'ItemExists', false, item) then
            RM.Log('WARN', 'rm_justice_crime: Gegenstand %s fehlt in ox_inventory/data/items.lua.', item)
        end
    end
    J.RunHooks('ready')
    J.Ready = true
    RM.Log('INFO', 'rm_justice_crime bereit (%d Gerichte, %d Laeden, %d Banken).', RM.TableSize(C.Courts), RM.TableSize(C.Stores), RM.TableSize(C.Banks))
    while true do
        Wait(5000)
        J.RunHooks('tick', os.time())
    end
end)
