--[[
    rm_events_rush :: server/main.lua
    Ereignisse (Planer, Admin, Ankuendigung), Claims, Arbeit aus dem gemeinsamen Vorrat, Sync per GlobalState.rm_rush.
    Probieramt: server/assay.lua.

    Anti-Exploit:
      - Vorrat wird nur per bedingtem UPDATE (pool_left >= n) abgebucht; Gegenstaende erst danach, bei Fehler zurueck in den Vorrat.
      - Arbeitsstellen, Claims und Ereignisgebiet liegen auf dem Server; der Client meldet nur "ich will an Stelle n arbeiten".
      - Zeitaufwand serverseitig (Timed, Bewegung/Tod bricht ab), Abklingzeit je Stelle, Aderladungen, Tagesgrenze je Charakter.
      - Fremder Claim sperrt die Arbeit (Hinweis an den Besitzer mit Abklingzeit); Claim-Gebuehr vor dem INSERT, Rueckbuchung bei Fehler.
]]

Rush = { Ready = false, Events = {}, Busy = {}, Cooldown = {}, Warned = {}, LastStart = 0 }
local R = Rush
local C = Config
local L = RushLogic
local RES = GetCurrentResourceName()

local SiteById = {}
for _, s in ipairs(C.Sites) do SiteById[s.id] = s end
R.SiteById = SiteById

function R.Now() return os.time() end
function R.Cid(src) return src and RM.GetCid(src) or nil end
function R.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function R.Audit(src, action, data, sev) RM.Audit(src, 'rush', action, data, sev or 0) end
function R.Count(src, item) return tonumber(RM.Bridge.GetItemCount(src, item)) or 0 end

function R.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not R.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 6, window = 10000 })
end

function R.Licensed(src)
    if not RM.IsStarted('rm_civil_licenses') then return true end
    return RM.SafeExport('rm_civil_licenses', 'HasLicenseItem', false, src, C.License) == true
end

---------------------------------------------------------------------------
-- Sync (nur bei Aenderung)
---------------------------------------------------------------------------
local dirty = true
function R.Dirty() dirty = true end

local function public(ev)
    local site, kind = SiteById[ev.site], C.Kinds[ev.kind]
    local claims = {}
    for _, c in ipairs(ev.claims) do claims[#claims + 1] = { x = c.x, y = c.y, z = c.z, r = c.radius, id = c.id } end
    local spots = {}
    for i, p in ipairs(site.spots) do spots[i] = { x = p.x, y = p.y, z = p.z } end
    return { id = ev.id, kind = ev.kind, label = kind.label, method = kind.method, site = ev.site, siteLabel = site.label,
        center = { x = site.center.x, y = site.center.y, z = site.center.z }, radius = site.radius, stage = L.Stage(ev.left, ev.total),
        endsAt = ev.endsAt, spots = spots, claims = claims, blip = kind.blip }
end

CreateThread(function()
    while true do
        Wait(2000)
        if dirty and R.Ready then
            dirty = false
            local list = {}
            for _, ev in pairs(R.Events) do list[#list + 1] = public(ev) end
            table.sort(list, function(a, b) return a.id < b.id end)
            GlobalState.rm_rush = { list = list, v = R.Now() }
        end
    end
end)

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
local function loadClaims(ev)
    ev.claims = {}
    for _, c in ipairs(MySQL.query.await('SELECT id, cid, name, x, y, z, radius FROM rm_rush_claims WHERE event_id = ?', { ev.id }) or {}) do
        ev.claims[#ev.claims + 1] = { id = tonumber(c.id), cid = c.cid, name = c.name, x = tonumber(c.x), y = tonumber(c.y), z = tonumber(c.z), radius = tonumber(c.radius) }
    end
end

function R.ActiveAtSite(site)
    for _, ev in pairs(R.Events) do if ev.site == site then return ev end end
    return nil
end

function R.Start(kindKey, siteId, hours, by)
    local kind, site = C.Kinds[kindKey], SiteById[siteId]
    if not kind then return false, 'invalid_kind' end
    if not site then return false, 'invalid_site' end
    if not site.kinds[kindKey] then return false, 'kind_not_at_site' end
    if R.ActiveAtSite(siteId) then return false, 'site_busy' end
    hours = tonumber(hours) or math.random(C.Planner.Hours[1], C.Planner.Hours[2])
    hours = math.max(1, math.min(48, math.floor(hours)))
    local pool = math.random(kind.pool[1], kind.pool[2])
    local now = R.Now()
    local id = MySQL.insert.await('INSERT INTO rm_rush_events (kind, site, pool_total, pool_left, starts_at, ends_at, started_by) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { kindKey, siteId, pool, pool, now, now + hours * 3600, tostring(by or 'planner'):sub(1, 64) })
    if not id then return false, 'db_error' end
    local ev = { id = id, kind = kindKey, site = siteId, total = pool, left = pool, startsAt = now, endsAt = now + hours * 3600, claims = {}, nodes = {} }
    R.Events[id] = ev
    R.LastStart = now
    R.Dirty()
    local title = ('%s: %s!'):format(kind.label, site.label)
    local body = ('Bei %s wurde ein Vorkommen gemeldet. Wer einen Schuerfschein mitfuehrt, darf dort arbeiten und einen Claim abstecken '
        .. '(Gebuehr an die Stadtkasse). Das Vorkommen ist begrenzt; voraussichtlich %d Stunden.'):format(site.label, hours)
    if C.Announce.Gazette and RM.IsStarted('rm_government') then RM.SafeExport('rm_government', 'PostGazette', false, site.city or C.City, 'rush', title, body) end
    if C.Announce.Notify then
        for _, p in ipairs(GetPlayers()) do RM.Notify(tonumber(p), title .. ' Der Ort ist auf der Karte markiert.', 'info', 10000) end
    end
    R.Audit(nil, 'start', { event = id, kind = kindKey, site = siteId, pool = pool, hours = hours, by = by }, 1)
    return true, ev
end

function R.End(ev, reason)
    local n = MySQL.update.await("UPDATE rm_rush_events SET status = 'ended', ended_reason = ? WHERE id = ? AND status = 'active'", { reason, ev.id })
    R.Events[ev.id] = nil
    R.Dirty()
    if (n or 0) ~= 1 then return false end
    local site, kind = SiteById[ev.site], C.Kinds[ev.kind]
    local msg = reason == 'exhausted' and ('%s bei %s: Das Vorkommen ist erschoepft.'):format(kind.label, site.label)
        or ('%s bei %s ist vorbei.'):format(kind.label, site.label)
    for _, id in ipairs(RM.GetPlayersInRadius(site.center, site.radius + 150.0) or {}) do RM.Notify(id, msg, 'info', 8000) end
    R.Audit(nil, 'end', { event = ev.id, reason = reason, left = ev.left })
    return true
end

-- Laufzeit und Planer
CreateThread(function()
    local lastPlan = 0
    while true do
        Wait(30000)
        if R.Ready then
            local now = R.Now()
            for _, ev in pairs(R.Events) do if now >= ev.endsAt then RM.WithLock('rush:ev:' .. ev.id, R.End, ev, 'expired') end end
            local P = C.Planner
            if P.Enabled and now - lastPlan >= P.CheckMinutes * 60 then
                lastPlan = now
                local active = 0
                for _ in pairs(R.Events) do active = active + 1 end
                if active < P.MaxActive and #GetPlayers() >= P.MinPlayers and now - R.LastStart >= P.MinGapHours * 3600
                    and math.random() < L.ChancePerCheck(P.ChancePerHour, P.CheckMinutes) then
                    local options = {}
                    for _, s in ipairs(C.Sites) do
                        if not R.ActiveAtSite(s.id) then for k in pairs(s.kinds) do if C.Kinds[k] then options[#options + 1] = { k, s.id } end end end
                    end
                    if #options > 0 then
                        local pick = options[math.random(1, #options)]
                        R.Start(pick[1], pick[2], nil, 'planner')
                    end
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Tagesgrenze
---------------------------------------------------------------------------
function R.Daily(cid)
    local r = MySQL.single.await('SELECT units, sold FROM rm_rush_daily WHERE cid = ? AND day = ?', { cid, L.DayKey(R.Now()) })
    return r and tonumber(r.units) or 0, r and tonumber(r.sold) or 0
end

function R.AddDaily(cid, units, sold)
    MySQL.insert.await('INSERT INTO rm_rush_daily (cid, day, units, sold) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE units = units + VALUES(units), sold = sold + VALUES(sold)',
        { cid, L.DayKey(R.Now()), L.Int(units), L.Int(sold) })
end

---------------------------------------------------------------------------
-- Zeitaufwand (serverseitig)
---------------------------------------------------------------------------
function R.Timed(src, seconds, label, anim, check)
    if R.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    R.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label, anim = anim })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + math.floor(seconds * 1000)
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
        if RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then ok, why = false, 'dead' break end
        if check then
            local okC, whyC = check()
            if not okC then ok, why = false, whyC or 'interrupted' break end
        end
    end
    R.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

R.Callback('rCancel', function(src)
    local job = R.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 10, window = 10000 })

AddEventHandler('playerDropped', function()
    local src = source
    if R.Busy[src] then R.Busy[src].cancelled = true end
end)

---------------------------------------------------------------------------
-- Ansicht am Ereignis
---------------------------------------------------------------------------
local function getEvent(id)
    local ev = R.Events[RM.V.Int(id, 1, 2 ^ 31) or -1]
    if not ev then return nil, 'rush_over' end
    return ev
end

local function inArea(src, ev)
    local site = SiteById[ev.site]
    return RM.IsNear(src, site.center, site.radius + 5.0)
end

function R.View(src, ev)
    local cid = R.Cid(src)
    local site, kind = SiteById[ev.site], C.Kinds[ev.kind]
    local used = R.Daily(cid)
    local mine
    for _, c in ipairs(ev.claims) do if c.cid == cid then mine = { id = c.id, x = c.x, y = c.y } end end
    local pos = RM.GetCoords(src)
    local here = pos and L.ClaimAt(ev.claims, pos, C.Claims.Radius)
    local yields = {}
    for _, y in ipairs(kind.yields) do if y.item then yields[#yields + 1] = { item = y.item, label = (C.Assay.Prices[y.item] or {}).label or y.item } end end
    local canHere, whyHere = false, nil
    if pos then canHere, whyHere = L.ClaimOk(site.center, site.radius, ev.claims, pos, C.Claims.Radius, C.Claims.MinDistance) end
    return {
        id = ev.id, kind = ev.kind, label = kind.label, method = kind.method, siteLabel = site.label, stage = L.Stage(ev.left, ev.total), endsAt = ev.endsAt,
        claims = #ev.claims, mine = mine, here = here and { owner = here.cid == cid and 'Euer Claim' or here.name } or nil,
        canStake = (not mine) and canHere, stakeWhy = (not mine) and not canHere and whyHere or nil,
        licensed = R.Licensed(src), stakes = R.Count(src, C.Claims.Item), tool = R.Count(src, kind.tool) > 0, toolLabel = kind.tool,
        fee = C.Claims.Fee, bonusBp = C.Claims.BonusBp, claimRadius = C.Claims.Radius, dailyUsed = used, dailyCap = C.Work.DailyUnits,
        yields = yields, now = R.Now(),
    }
end

R.Callback('rView', function(src, id)
    local ev, err = getEvent(id)
    if not ev then return false, err end
    if not inArea(src, ev) then return false, 'not_in_rush' end
    return true, R.View(src, ev)
end)

---------------------------------------------------------------------------
-- Claims
---------------------------------------------------------------------------
R.Callback('rStake', function(src, id)
    local ev, err = getEvent(id)
    if not ev then return false, err end
    if not inArea(src, ev) then return false, 'not_in_rush' end
    if not R.Licensed(src) then return false, 'no_license' end
    if R.Busy[src] then return false, 'busy' end
    local cid = R.Cid(src)
    if not cid then return false, 'not_loaded' end
    if R.Count(src, C.Claims.Item) < 1 then return false, 'no_stakes' end
    local okT, whyT = R.Timed(src, 8, 'Claim abstecken', 'mine')
    if not okT then return false, whyT end
    local site = SiteById[ev.site]
    return RM.WithLock('rush:ev:' .. ev.id, function()
        if R.Events[ev.id] ~= ev then return false, 'rush_over' end
        for _, c in ipairs(ev.claims) do if c.cid == cid then return false, 'already_claimed' end end
        local pos = RM.GetCoords(src)
        local okC, whyC = L.ClaimOk(site.center, site.radius, ev.claims, pos, C.Claims.Radius, C.Claims.MinDistance)
        if not okC then return false, whyC end
        local fee = C.Claims.Fee
        if fee > 0 and not RM.Bridge.RemoveMoney(src, fee, 'cash', 'rush_claim_fee') then return false, 'not_enough_money' end
        if not RM.Bridge.RemoveItem(src, C.Claims.Item, 1, nil, nil, 'rush_claim') then
            if fee > 0 then RM.Bridge.AddMoney(src, fee, 'cash', 'rush_claim_refund') end
            return false, 'no_stakes'
        end
        local okI, cidRow = pcall(MySQL.insert.await, 'INSERT INTO rm_rush_claims (event_id, cid, name, x, y, z, radius, fee, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { ev.id, cid, R.Name(src), pos.x, pos.y, pos.z, C.Claims.Radius, fee, R.Now() })
        if not okI or not cidRow then
            if fee > 0 then RM.Bridge.AddMoney(src, fee, 'cash', 'rush_claim_refund') end
            RM.Bridge.AddItem(src, C.Claims.Item, 1, nil, nil, 'rush_claim_refund')
            return false, 'already_claimed'
        end
        if fee > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, site.city or C.City, fee, ('rush_claim:%d'):format(ev.id)) end
        ev.claims[#ev.claims + 1] = { id = cidRow, cid = cid, name = R.Name(src), x = pos.x, y = pos.y, z = pos.z, radius = C.Claims.Radius }
        R.Dirty()
        R.Audit(src, 'stake', { event = ev.id, claim = cidRow, fee = fee })
        return true, { view = R.View(src, ev), result = { label = 'Claim abgesteckt. Hier arbeitet nur Ihr.' } }
    end)
end)

R.Callback('rAbandon', function(src, id)
    local ev, err = getEvent(id)
    if not ev then return false, err end
    local cid = R.Cid(src)
    return RM.WithLock('rush:ev:' .. ev.id, function()
        local keep, found = {}, nil
        for _, c in ipairs(ev.claims) do if c.cid == cid then found = c else keep[#keep + 1] = c end end
        if not found then return false, 'no_claim' end
        MySQL.update.await('DELETE FROM rm_rush_claims WHERE id = ? AND cid = ?', { found.id, cid })
        ev.claims = keep
        R.Dirty()
        R.Audit(src, 'abandon', { event = ev.id, claim = found.id })
        return true, { view = inArea(src, ev) and R.View(src, ev) or nil, result = { label = 'Claim aufgegeben (keine Erstattung).' } }
    end)
end)

---------------------------------------------------------------------------
-- Arbeit
---------------------------------------------------------------------------
local function warnOwner(claim, ev)
    local now = R.Now()
    if (R.Warned[claim.id] or 0) > now then return end
    R.Warned[claim.id] = now + C.Claims.WarnCooldown
    local p = RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, claim.cid)
    local s = tonumber(type(p) == 'table' and (p.source or p.src) or p)
    if s and GetPlayerName(s) then RM.Notify(s, ('Jemand versucht, auf Eurem Claim (%s) zu arbeiten.'):format(SiteById[ev.site].label), 'error', 8000) end
end

R.Callback('rWork', function(src, id, spot)
    local ev, err = getEvent(id)
    if not ev then return false, err end
    local site, kind = SiteById[ev.site], C.Kinds[ev.kind]
    spot = RM.V.Int(spot, 1, #site.spots)
    if not spot then return false, 'invalid_spot' end
    local sp = site.spots[spot]
    if not RM.IsNear(src, sp, C.Work.SpotRadius) then return false, 'not_at_spot' end
    local cid = R.Cid(src)
    if not cid then return false, 'not_loaded' end
    if not R.Licensed(src) then return false, 'no_license' end
    if R.Count(src, kind.tool) < 1 then return false, 'no_tool' end
    local pos = RM.GetCoords(src)
    local claim = L.ClaimAt(ev.claims, pos, C.Claims.Radius) or L.ClaimAt(ev.claims, sp, C.Claims.Radius)
    if claim and claim.cid ~= cid then
        warnOwner(claim, ev)
        return false, 'foreign_claim'
    end
    local now = R.Now()
    local ckey = ('%s:%d:%d'):format(cid, ev.id, spot)
    if (R.Cooldown[ckey] or 0) > now then return false, 'spot_cooldown' end
    local node
    if kind.method == 'mine' then
        node = ev.nodes[spot] or { charges = C.Work.NodeCharges, since = now }
        node.charges, node.since = L.Recharge(node.charges, node.since, now, C.Work.NodeCharges, C.Work.NodeRechargeMinutes)
        ev.nodes[spot] = node
        if node.charges <= 0 then return false, 'node_empty' end
    end
    local used = R.Daily(cid)
    if L.Remaining(used, C.Work.DailyUnits) <= 0 then return false, 'daily_limit' end
    local label = kind.method == 'pan' and 'Gold waschen' or (kind.method == 'sieve' and 'Sieben' or 'Erz abbauen')
    local okT, whyT = R.Timed(src, kind.seconds, label, kind.anim, function()
        if R.Events[ev.id] ~= ev then return false, 'rush_over' end
        return true
    end)
    if not okT then return false, whyT end
    R.Cooldown[ckey] = R.Now() + C.Work.SpotCooldown
    return RM.WithLock('rush:ev:' .. ev.id, function()
        if R.Events[ev.id] ~= ev then return false, 'rush_over' end
        if node then
            if node.charges <= 0 then return false, 'node_empty' end
            node.charges = node.charges - 1
            if node.charges == C.Work.NodeCharges - 1 then node.since = R.Now() end
        end
        local own = claim and claim.cid == cid
        local y = L.Roll(kind.yields, math.random(), own and C.Claims.BonusBp or 0)
        local wear = math.random() < C.Work.ToolWearChance
        if wear then RM.Bridge.RemoveItem(src, kind.tool, 1, nil, nil, 'rush_tool_wear') end
        if not y or not y.item then
            return true, { found = false, wear = wear, label = 'Nichts gefunden.' }
        end
        local units = math.max(1, L.Int(y.units))
        local free = L.Remaining(R.Daily(cid), C.Work.DailyUnits)
        if units > free then return true, { found = false, wear = wear, label = 'Tagesgrenze erreicht - der Fund bleibt liegen.' } end
        if not RM.Bridge.CanCarryItem(src, y.item, 1) then return false, 'inventory_full' end
        local n = MySQL.update.await("UPDATE rm_rush_events SET pool_left = pool_left - ? WHERE id = ? AND status = 'active' AND pool_left >= ?", { units, ev.id, units })
        if (n or 0) ~= 1 then
            R.End(ev, 'exhausted')
            return true, { found = false, wear = wear, label = 'Das Vorkommen ist erschoepft.' }
        end
        if not RM.Bridge.AddItem(src, y.item, 1, nil, nil, 'rush_find') then
            MySQL.update.await('UPDATE rm_rush_events SET pool_left = pool_left + ? WHERE id = ?', { units, ev.id })
            return false, 'inventory_full'
        end
        local before = L.Stage(ev.left, ev.total)
        ev.left = ev.left - units
        if L.Stage(ev.left, ev.total) ~= before then R.Dirty() end
        R.AddDaily(cid, units, 0)
        if own then MySQL.update.await('UPDATE rm_rush_claims SET yield_units = yield_units + ? WHERE id = ?', { units, claim.id }) end
        local itemLabel = (C.Assay.Prices[y.item] or {}).label or y.item
        if ev.left <= 0 then R.End(ev, 'exhausted') end
        return true, { found = true, item = y.item, label = ('Fund: %s%s'):format(itemLabel, own and ' (Claim)' or ''), wear = wear }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Admin
---------------------------------------------------------------------------
local function reply(src, msg, kind)
    if src > 0 then RM.Notify(src, msg, kind or 'info', 8000) else print(('[rm_events_rush] %s'):format(msg)) end
end

RegisterCommand(C.Commands.Admin, function(src, args)
    if src > 0 and not RM.IsAdmin(src) then return end
    if not R.Ready then return reply(src, 'Noch nicht bereit.', 'error') end
    local sub = args[1]
    if sub == 'start' and args[2] and args[3] then
        local ok, res = R.Start(args[2], args[3], tonumber(args[4]), src > 0 and ('admin:' .. tostring(R.Cid(src))) or 'console')
        reply(src, ok and ('Gestartet: #%d %s (%s), Vorrat %d.'):format(res.id, C.Kinds[res.kind].label, SiteById[res.site].label, res.total)
            or ('Nicht gestartet: %s'):format(tostring(res)), ok and 'success' or 'error')
        if ok and src > 0 then R.Audit(src, 'admin_start', { event = res.id }, 1) end
    elseif sub == 'stop' and args[2] then
        local ev = R.Events[tonumber(args[2]) or -1]
        if not ev then return reply(src, 'Kein aktives Ereignis mit dieser Nummer.', 'error') end
        RM.WithLock('rush:ev:' .. ev.id, R.End, ev, 'admin')
        reply(src, 'Beendet.', 'success')
        if src > 0 then R.Audit(src, 'admin_stop', { event = ev.id }, 1) end
    else
        local act = {}
        for _, ev in pairs(R.Events) do act[#act + 1] = ('#%d %s @ %s (%d/%d)'):format(ev.id, ev.kind, ev.site, ev.left, ev.total) end
        local kinds, sites = {}, {}
        for k in pairs(C.Kinds) do kinds[#kinds + 1] = k end
        for _, s in ipairs(C.Sites) do sites[#sites + 1] = s.id end
        table.sort(kinds)
        reply(src, ('Aktiv: %s | /%s start <art> <ort> [stunden] | stop <nr> | Arten: %s | Orte: %s'):format(#act > 0 and table.concat(act, ', ') or 'keine',
            C.Commands.Admin, table.concat(kinds, ', '), table.concat(sites, ', ')))
    end
end, false)

---------------------------------------------------------------------------
-- Exporte und Start
---------------------------------------------------------------------------
exports('IsReady', function() return R.Ready end)
exports('GetActiveRushes', function()
    local out = {}
    for _, ev in pairs(R.Events) do
        local p = public(ev)
        out[#out + 1] = { id = p.id, kind = p.kind, label = p.label, site = p.site, siteLabel = p.siteLabel, stage = p.stage, endsAt = p.endsAt, claims = #p.claims }
    end
    return out
end)
exports('IsInRush', function(coords)
    if type(coords) ~= 'vector3' and type(coords) ~= 'table' then return nil end
    for _, ev in pairs(R.Events) do
        local site = SiteById[ev.site]
        if L.Dist2(site.center, coords) <= site.radius then return ev.id, ev.kind end
    end
    return nil
end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_rush.sql' }) then
        RM.Log('ERROR', 'rm_events_rush: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    local now = R.Now()
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_rush_events WHERE status = 'active'") or {}) do
        local ev = { id = tonumber(r.id), kind = r.kind, site = r.site, total = tonumber(r.pool_total), left = tonumber(r.pool_left), startsAt = tonumber(r.starts_at),
            endsAt = tonumber(r.ends_at), claims = {}, nodes = {} }
        if not C.Kinds[ev.kind] or not SiteById[ev.site] or ev.endsAt <= now or ev.left <= 0 then
            MySQL.update.await("UPDATE rm_rush_events SET status = 'ended', ended_reason = 'restart' WHERE id = ?", { ev.id })
        else
            loadClaims(ev)
            R.Events[ev.id] = ev
            R.LastStart = math.max(R.LastStart, ev.startsAt)
        end
    end
    local last = MySQL.scalar.await('SELECT MAX(starts_at) FROM rm_rush_events')
    R.LastStart = math.max(R.LastStart, tonumber(last) or 0)
    if R.LoadMarket then R.LoadMarket() end
    R.Ready = true
    R.Dirty()
end)
