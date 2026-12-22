--[[
    rm_civil_licenses :: server/main.lua
    Kern: Zustand, Hilfen, Zahlungen (Stadtkasse / NPC / Spieler), Verdienst-Kappen, zeitgesteuerte Taetigkeiten,
    Zustimmungen, Callback-Wrapper, Meldeamt-Uebersicht, Lebenszyklus.

    Grundsaetze:
      * Jede Taetigkeit laeuft serverseitig: Ort, Dauer, Bewegung, Werkzeug, Schein und Kappen prueft der Server.
      * Der Client meldet nur "ich will" - Zeitmessung, Beute und Lohn bestimmt allein der Server.
      * Lohn aus der Stadtkasse wird bei Annahme reserviert (keine Doppelverplanung), bei Abbruch zurueckgebucht.
]]

Civil = {
    Ready = false,
    Busy = {},            -- [src] = laufende Taetigkeit
    Caps = {},            -- [cid|bucket] = { start, sum }
    OverviewParts = {},
    Hooks = { ready = {}, tick = {}, loaded = {}, dropped = {} },
}
local V = Civil
local C = Config
local L = CivilLogic

function V.On(event, fn) table.insert(V.Hooks[event], fn) end
local lastRun = {}
function V.Due(key, interval, now)
    now = now or os.time()
    if (lastRun[key] or 0) + interval <= now then lastRun[key] = now return true end
    return false
end
function V.RunHooks(event, ...)
    for _, fn in ipairs(V.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_civil_licenses Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function V.Audit(src, action, data, sev) RM.Audit(src, 'civil', action, data, sev or 0) end
function V.Cid(src) return src and RM.GetCid(src) or nil end
function V.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function V.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function V.License(src) return RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) end
function V.ValidCid(cid) return RM.V.Str(cid, 64, '^[%w_%-:%.]+$') end
function V.Money(c) return RM.FormatMoney(c) end
function V.Playtime(src) return tonumber(RM.SafeExport('rm_core_bridge', 'GetPlaytimeMinutes', 0, src)) or 0 end
function V.Season() return RM.SafeExport('rm_core_bridge', 'GetSeason', 'summer') or 'summer' end
--- Ereignis-Ertragsfaktor aus rm_seasons (Duerre, Flut, Schneesturm ...). Die Jahreszeit selbst steckt schon in den
--- eigenen Saisontabellen dieses Moduls, deshalb nur der Ereignisanteil (eventsOnly). Ohne rm_seasons: 1.0
function V.EventYield(activity, where)
    if not RM.IsStarted('rm_seasons') then return 1.0 end
    local f = tonumber(RM.SafeExport('rm_seasons', 'GetYieldFactor', 1.0, activity, where, true)) or 1.0
    if f ~= f then return 1.0 end
    return math.max(0, math.min(3.0, f))
end
function V.Hour()
    local h = RM.SafeExport('rm_core_bridge', 'GetGameTime', 12)
    return tonumber(h) or 12
end
function V.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) end
function V.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end
--- Erste vorhandene Capability aus einer Liste. Rueckgabe: cap | nil
function V.HasAny(src, caps, ctx)
    for _, cap in ipairs(caps) do
        if V.Has(src, cap, ctx) == true then return cap end
    end
    return nil
end
function V.CityLabel(city)
    local cities = RM.SafeExport('rm_core_bridge', 'GetCities', {}) or {}
    return (cities[city] and cities[city].label) or city
end
function V.ItemLabel(item)
    return (RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item) or {}).label or item
end

--- Ort pruefen
function V.Near(src, coords, radius)
    return coords ~= nil and RM.IsNear(src, coords, (radius or C.InteractRadius) + 0.5)
end
function V.DeskAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, d in pairs(C.Desks) do
        if #(pc - d.coords) <= C.InteractRadius + 0.5 then return id, d end
    end
    return nil
end
function V.RequireDesk(src)
    local id, d = V.DeskAt(src)
    if not id then return nil, nil, 'not_at_desk' end
    return id, d
end
--- Eintrag mit .id aus einer Liste finden
function V.FindById(list, id)
    if type(id) ~= 'string' then return nil end
    for _, e in ipairs(list) do if e.id == id then return e end end
    return nil
end

--- Ziel pruefen: geladen, nicht man selbst, in Reichweite
function V.Target(src, target, maxDist)
    target = RM.V.ServerId(target)
    if not target then return nil, 'invalid_target' end
    if target == src then return nil, 'self' end
    if not RM.IsPlayerLoaded(target) then return nil, 'target_not_loaded' end
    if not RM.ArePlayersNear(src, target, maxDist or 3.0) then return nil, 'too_far' end
    return target
end

---------------------------------------------------------------------------
-- Geld
---------------------------------------------------------------------------
--- Spieler zahlt: Girokonto (rm_banking) oder Bargeld. Rueckgabe: true, 'bank'|'cash' | false, Grund
function V.Pay(src, amount, reason)
    if amount <= 0 then return true, 'none' end
    if RM.IsStarted('rm_banking') then
        return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason)
    end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true, 'cash' end
    return false, why or 'insufficient_funds'
end

--- Rueckzahlung an einen Charakter (online oder offline). Bankkonto bevorzugt, sonst Bargeld.
function V.Refund(cid, amount, reason, via)
    if amount <= 0 then return true end
    local src = V.SrcOf(cid)
    if via ~= 'cash' and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    if src then return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end

--- Bargeld von NPC-Kundschaft (Geldschoepfung, immer mit Kappe aufrufen)
function V.GiveCash(src, amount, reason)
    if amount <= 0 then return true end
    return RM.Bridge.AddMoney(src, amount, 'cash', reason) == true
end

function V.TreasuryTake(city, amount, reason, src)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, city, amount, ('civil:%s'):format(reason):sub(1, 128), src) == true
end
function V.TreasuryPut(city, amount, reason, src)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, ('civil:%s'):format(reason):sub(1, 128), src) == true
end

--- Auszahlung aus bereits reservierten Kassenmitteln; bei Fehlschlag zurueck in die Kasse
function V.PayReserved(src, city, amount, reason)
    if amount <= 0 then return true end
    if V.GiveCash(src, amount, reason) then return true end
    V.TreasuryPut(city, amount, 'refund:' .. reason, src)
    return false
end

--- Direkt aus der Stadtkasse auszahlen. Rueckgabe: true | false, 'treasury_empty'|'payout_failed'
function V.PayFromTreasury(src, city, amount, reason)
    if amount <= 0 then return true end
    if not V.TreasuryTake(city, amount, reason, src) then return false, 'treasury_empty' end
    if not V.PayReserved(src, city, amount, reason) then return false, 'payout_failed' end
    return true
end

---------------------------------------------------------------------------
-- Verdienst-Kappen (je Charakter & Topf, ueberleben Neustarts)
---------------------------------------------------------------------------
local function capKey(cid, bucket) return cid .. '|' .. bucket end

--- Eintrag aus Cache oder DB (nil = noch nichts verdient)
local function capEntry(cid, bucket)
    local k = capKey(cid, bucket)
    local entry = V.Caps[k]
    if entry == nil then
        local row = MySQL.single.await('SELECT window_start, amount FROM rm_civil_caps WHERE cid = ? AND bucket = ?', { cid, bucket })
        entry = row and { start = L.Int(row.window_start), sum = L.Int(row.amount) } or false
        V.Caps[k] = entry
    end
    return entry or nil
end

--- Rueckgabe: erlaubter Betrag (0..amount). Bucht ihn sofort ein.
function V.CapTake(cid, bucket, window, cap, amount)
    if not cid or amount <= 0 then return 0 end
    local take, newEntry = L.CapTake(capEntry(cid, bucket), os.time(), window, cap, amount)
    V.Caps[capKey(cid, bucket)] = newEntry
    if take > 0 then
        MySQL.insert([[INSERT INTO rm_civil_caps (cid, bucket, window_start, amount) VALUES (?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE window_start = VALUES(window_start), amount = VALUES(amount)]], { cid, bucket, newEntry.start, newEntry.sum })
    end
    return take
end

--- Nicht genutzten Teil zurueckgeben (z. B. Auszahlung fehlgeschlagen)
function V.CapGiveBack(cid, bucket, amount)
    local e = V.Caps[capKey(cid, bucket)]
    if not e or amount <= 0 then return end
    e.sum = math.max(0, e.sum - amount)
    MySQL.update('UPDATE rm_civil_caps SET amount = ? WHERE cid = ? AND bucket = ?', { e.sum, cid, bucket })
end

--- Wie viel ist im Topf noch frei (ohne zu buchen)?
function V.CapRoom(cid, bucket, window, cap)
    if not cid then return 0 end
    local e = capEntry(cid, bucket)
    if not e or os.time() - e.start >= window then return cap end
    return math.max(0, cap - e.sum)
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
function V.GiveItem(src, item, count, meta, reason)
    if not RM.Bridge.CanCarryItem(src, item, count, meta) then return false, 'cannot_carry' end
    local ok, why = RM.Bridge.AddItem(src, item, count, meta, nil, reason)
    if not ok then return false, why or 'add_failed' end
    return true
end
function V.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end
--- Erste Slot-Daten eines Items mit passenden Metadaten (Teilmenge)
function V.FindSlot(src, item, meta)
    local slots = RM.Bridge.SearchItems(src, 'slots', item, meta)
    if type(slots) ~= 'table' then return nil end
    for _, s in pairs(slots) do
        if type(s) == 'table' and s.slot then return s end
    end
    return nil
end

--- Sammler-Fund (Muenzen/Briefmarken) mit Wahrscheinlichkeit chance
function V.MaybeCollectible(src, chance, reason)
    if math.random() >= (chance or 0) then return nil end
    local d = C.Collectors.Drops
    local pool = math.random() < d.RareShare and d.rare or d.common
    local item = L.WeightedPick(pool, math.random())
    if not item or not RM.SafeExport('rm_core_bridge', 'ItemExists', false, item) then return nil end
    if V.GiveItem(src, item, 1, nil, reason or 'civil_find') then
        RM.Notify(src, ('Fund: %s'):format(V.ItemLabel(item)), 'success')
        return item
    end
    return nil
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Taetigkeit (Server misst die Zeit; Client zeigt Balken + Szenario, [X] bricht ab)
-- opts: seconds, label, anim, anchor (vector3, Standard = Startposition), radius (erlaubte Bewegung),
--       target (Server-ID, muss in targetRadius bleiben), tick (s) + onTick(elapsed) -> false beendet,
--       stopOk (Abbruch durch den Spieler gilt als normales Ende, z. B. Strassenmusik)
-- Rueckgabe: true | false, Grund
---------------------------------------------------------------------------
function V.Timed(src, opts)
    if V.Busy[src] or (opts.target and V.Busy[opts.target]) then return false, 'busy' end
    local job = { cancelled = false }
    V.Busy[src] = job
    if opts.target then V.Busy[opts.target] = job end
    local seconds = opts.seconds
    TriggerClientEvent('rm_civil_licenses:progress', src, { seconds = seconds, label = opts.label, anim = opts.anim, open = opts.tick ~= nil })
    if opts.target then TriggerClientEvent('rm_civil_licenses:progress', opts.target, { seconds = seconds, label = opts.label, passive = true }) end
    local anchor = opts.anchor or RM.GetCoords(src)
    local radius = opts.radius or 1.25
    local ok, why = true, nil
    local started = GetGameTimer()
    local deadline = started + math.floor(seconds * 1000)
    local nextTick = opts.tick and (started + opts.tick * 1000) or nil
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then
            if opts.stopOk then ok, why = true, 'stopped' else ok, why = false, 'cancelled' end
            break
        end
        if not GetPlayerName(src) or (opts.target and not GetPlayerName(opts.target)) then ok, why = false, 'target_left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > radius + 0.75 then ok, why = false, 'moved' break end
        if opts.target and not RM.ArePlayersNear(src, opts.target, (opts.targetRadius or 3.0) + 1.0) then ok, why = false, 'too_far' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
        if nextTick and GetGameTimer() >= nextTick then
            nextTick = nextTick + opts.tick * 1000
            local okT, cont = pcall(opts.onTick, (GetGameTimer() - started) // 1000)
            if not okT then RM.Log('ERROR', 'rm_civil_licenses Tick: %s', tostring(cont)) cont = false end
            if cont == false then ok, why = true, 'stopped' break end
        end
    end
    V.Busy[src] = nil
    if opts.target then V.Busy[opts.target] = nil end
    if GetPlayerName(src) then TriggerClientEvent('rm_civil_licenses:progressEnd', src, ok) end
    if opts.target and GetPlayerName(opts.target) then TriggerClientEvent('rm_civil_licenses:progressEnd', opts.target, ok) end
    return ok, why
end

RM.RegisterCallback('rm_civil_licenses:cancel', function(src)
    local job = V.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Zustimmung (RedM-Prompt beim Gefragten, kein NUI-Fokus)
---------------------------------------------------------------------------
function V.Ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, 'rm_civil_licenses:ask', C.ConsentTimeoutMs,
        { title = title, text = text, yes = yes or 'Annehmen', no = no or 'Ablehnen' })
    return ok and answer == true
end

---------------------------------------------------------------------------
-- Callback-Wrapper
---------------------------------------------------------------------------
function V.Callback(name, handler, opts)
    RM.RegisterCallback('rm_civil_licenses:' .. name, function(src, ...)
        if not V.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

--- Log fuer Auftraege
function V.LogJob(cid, kind, ref, city, paid, status)
    MySQL.insert('INSERT INTO rm_civil_jobs_log (cid, kind, ref, city, paid, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { cid, kind, tostring(ref or ''):sub(1, 48), city or '', paid or 0, status or 'done', os.time() })
end

---------------------------------------------------------------------------
-- Meldeamt-Uebersicht
---------------------------------------------------------------------------
function V.Overview(src, deskId)
    local desk = C.Desks[deskId]
    local cid = V.Cid(src)
    local data = {
        desk = { id = deskId, label = desk.label, city = desk.city, cityLabel = V.CityLabel(desk.city), cart = desk.cartSpawn ~= nil },
        me = { cid = cid, name = V.Name(src), playtime = V.Playtime(src) },
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash'), banking = RM.IsStarted('rm_banking'),
        season = V.Season(),
    }
    for key, fn in pairs(V.OverviewParts) do
        local ok, part = pcall(fn, src, cid, deskId, desk)
        if ok then data[key] = part else RM.Log('ERROR', 'rm_civil_licenses Uebersicht %s: %s', key, tostring(part)) end
    end
    return data
end

V.Callback('open', function(src)
    local deskId, _, why = V.RequireDesk(src)
    if not deskId then return false, why end
    return true, V.Overview(src, deskId)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_civil_licenses startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_civil_licenses startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_civil.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    math.randomseed(os.time() ~ (GetGameTimer() & 0xffff))
    V.StartedAt = os.time() - math.floor(GetGameTimer() / 1000)   -- Serverstart (nicht Ressourcenstart)
    V.Ready = true
    V.RunHooks('ready')
    RM.Log('INFO', 'rm_civil_licenses bereit (%d Meldeaemter, %d Scheine).', RM.TableSize(C.Desks), RM.TableSize(C.Licenses))
end)

CreateThread(function()
    while true do
        Wait(60000)
        if V.Ready then V.RunHooks('tick', os.time()) end
    end
end)

AddEventHandler('rm:playerLoaded', function(src, pub)
    if not V.Ready then return end
    V.RunHooks('loaded', src, type(pub) == 'table' and pub or {})
end)

AddEventHandler('playerDropped', function()
    local src = source
    local job = V.Busy[src]
    if job then job.cancelled = true end
    V.RunHooks('dropped', src)
end)

-- Kappen-Cache klein halten (abgelaufene Fenster verwerfen)
V.On('tick', function(now)
    if not V.Due('caps_gc', 3600, now) then return end
    for k, e in pairs(V.Caps) do
        if not e or now - e.start > 2 * 86400 then V.Caps[k] = nil end
    end
    MySQL.update('DELETE FROM rm_civil_caps WHERE window_start < ?', { now - 3 * 86400 })
end)
