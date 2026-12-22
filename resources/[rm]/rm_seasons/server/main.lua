--[[
    rm_seasons :: server/main.lua
    Kalender (Datum aus Jahreszeit und Saisonfortschritt), Preis- und Ertragsfaktoren, saisonale Ereignisse,
    Stadtbedarf (Ankauf aus der Stadtkasse) und Almanach.

    Sicherheit:
      * Faktoren und Ereignisse entstehen nur hier; Clients sehen sie nur ueber den Almanach.
      * Stadtbedarf: Abstand zum Depot, Sperre je Charakter, bedingtes UPDATE der Restmenge, Ware zuerst entnehmen,
        Zahlung nur aus der Stadtkasse (kein neues Geld), Tagesdeckel je Charakter, Stueckpreis nie ueber dem
        Einkaufspreis der Warenboerse. Jeder Fehlschritt wird rueckgaengig gemacht.
]]

Seasons = { Ready = false, State = nil, Events = {}, EvCache = {}, Drive = false, Demand = {}, LastRoll = 0 }
local S = Seasons
local C = Config
local L = SeasonLogic
local RES = GetCurrentResourceName()
local CatIndex = L.BuildIndex(C.Categories)
local RegionLabels, CityLabels, ItemLabels = {}, {}, {}

local function now() return os.time() end
local function period() return math.max(1, C.Calendar.DaysPerSeason) * 86400 end
function S.Audit(src, action, data, sev) RM.Audit(src, 'seasons', action, data, sev or 0) end
function S.Cid(src) return src and src > 0 and RM.GetCid(src) or nil end

local function kvGet(k)
    local row = MySQL.single.await('SELECT v FROM rm_kv WHERE namespace = ? AND k = ?', { 'seasons', k })
    return row and row.v or nil
end
local function kvSet(k, v)
    MySQL.insert('INSERT INTO rm_kv (namespace, k, v) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)', { 'seasons', k, v })
end

function S.ItemLabel(item)
    if ItemLabels[item] then return ItemLabels[item] end
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item)
    ItemLabels[item] = type(d) == 'table' and d.label or item
    return ItemLabels[item]
end

--- Region aus Regionsschluessel, Koordinaten oder Server-ID
function S.RegionOf(where)
    if where == nil then return nil end
    if type(where) == 'string' then return RegionLabels[where] and where or nil end
    return RM.SafeExport('rm_core_bridge', 'GetRegionAt', nil, where)
end

---------------------------------------------------------------------------
-- Kalender
---------------------------------------------------------------------------
local function saveState() kvSet('state', RM.JsonEncode(S.State)) end

function S.Calendar()
    local st = S.State
    local d = L.Date(st.season, st.started_at, now(), period(), st.year)
    d.season = st.season
    d.seasonLabel = C.SeasonLabels[st.season] or st.season
    d.nextSeason = L.Next(C.SeasonOrder, st.season)
    d.nextLabel = C.SeasonLabels[d.nextSeason] or d.nextSeason
    d.startedAt = st.started_at
    d.drive = S.Drive
    return d
end

local function eventView(rec)
    local e = C.Events[rec.key] or {}
    return { key = rec.key, label = e.label or rec.key, region = rec.region ~= '' and rec.region or nil,
        regionLabel = rec.region ~= '' and (RegionLabels[rec.region] or rec.region) or 'landesweit', endsAt = rec.ends_at, startedAt = rec.started_at, text = e.text }
end

--- Zustand an Clients (nur bei Aenderung)
function S.Publish()
    local st = S.State
    GlobalState.rm_calendar = { year = st.year, season = st.season, startedAt = st.started_at, period = period() }
    local list = {}
    for _, rec in pairs(S.Events) do
        local v = eventView(rec)
        list[#list + 1] = { key = v.key, label = v.label, region = v.region, endsAt = v.endsAt }
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    GlobalState.rm_season_events = list
end

local function rebuildEventCache()
    local list = {}
    for _, rec in pairs(S.Events) do
        local e = C.Events[rec.key]
        if e then list[#list + 1] = { key = rec.key, region = rec.region ~= '' and rec.region or nil, price = e.price, yield = e.yield } end
    end
    S.EvCache = list
end

local function announce(title, body)
    if C.Announce.Notify then RM.Notify(-1, ('%s - %s'):format(title, body), 'info', 12000) end
    if C.Announce.Gazette and RM.IsStarted('rm_government') then
        RM.SafeExport('rm_government', 'PostGazette', false, 'state', 'season', title, body)
    end
end

--- Saisonbeginn, wenn die Bridge im Zyklus laeuft und die Laenge passt (Datum ab dem echten Wechsel)
local function cycleStart(season)
    local epoch = tonumber((MySQL.single.await("SELECT v FROM rm_kv WHERE namespace = 'bridge' AND k = 'season_epoch'") or {}).v)
    if not epoch then return nil end
    local p = period()
    local k = (now() - epoch) // p
    if C.SeasonOrder[k % #C.SeasonOrder + 1] ~= season then return nil end
    return epoch + k * p
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
function S.StartEvent(key, hours, region, by)
    local e = C.Events[key]
    if not e then return false, 'unknown_event' end
    if S.Events[key] then return false, 'already_active' end
    if region ~= nil and region ~= '' then
        if not RegionLabels[region] then return false, 'unknown_region' end
    elseif e.regions and #e.regions > 0 then
        region = e.regions[math.random(#e.regions)]
    else
        region = ''
    end
    hours = RM.V.Int(hours, 1, 24 * 14) or L.RollHours(e.hours, math.random())
    local t = now()
    local rec = { key = key, region = region, started_at = t, ends_at = t + hours * 3600 }
    rec.id = MySQL.insert.await('INSERT INTO rm_season_events (ev_key, region, started_by, started_at, ends_at) VALUES (?, ?, ?, ?, ?)',
        { key, region, tostring(by or 'random'):sub(1, 64), rec.started_at, rec.ends_at })
    if not rec.id then return false, 'db_error' end
    S.Events[key] = rec
    rebuildEventCache()
    S.Publish()
    if e.weather and region ~= '' then RM.SafeExport('rm_core_bridge', 'SetWeather', false, region, e.weather) end
    announce(e.label, (region ~= '' and ('(%s) '):format(RegionLabels[region] or region) or '') .. (e.text or ''))
    TriggerEvent('rm_seasons:eventStarted', key, region ~= '' and region or nil, rec.ends_at)
    RM.Log('INFO', 'rm_seasons: Ereignis %s gestartet (%s, %d h, %s).', key, region ~= '' and region or 'landesweit', hours, tostring(by or 'random'))
    return true, eventView(rec)
end

function S.StopEvent(key, reason)
    local rec = S.Events[key]
    if not rec then return false, 'not_active' end
    S.Events[key] = nil
    MySQL.update("UPDATE rm_season_events SET status = 'ended', ends_at = LEAST(ends_at, ?) WHERE id = ?", { now(), rec.id })
    rebuildEventCache()
    S.Publish()
    local e = C.Events[key] or {}
    if C.Announce.Notify then RM.Notify(-1, ('%s ist vorbei.'):format(e.label or key), 'info', 8000) end
    TriggerEvent('rm_seasons:eventEnded', key, rec.region ~= '' and rec.region or nil, reason)
    return true
end

local function rollEvents()
    if RM.TableSize(S.Events) >= C.MaxActiveEvents then return end
    local cands = L.EventCandidates(C.Events, S.State.season, S.Events)
    for i = #cands, 2, -1 do
        local j = math.random(i)
        cands[i], cands[j] = cands[j], cands[i]
    end
    for _, key in ipairs(cands) do
        if math.random() < L.HourlyChance(C.Events[key].chance) then
            S.StartEvent(key, nil, nil, 'random')
            return
        end
    end
end

---------------------------------------------------------------------------
-- Faktoren
---------------------------------------------------------------------------
function S.Factor(kind, key, where, eventsOnly)
    if not S.Ready then return 1.0 end
    return L.Factor(C.Seasons[S.State.season], kind, key, S.EvCache, S.RegionOf(where), C.FactorRange, eventsOnly == true)
end

function S.PriceFactor(item, where, eventsOnly)
    local cat = L.CategoryOf(item, C.Categories, CatIndex)
    if not cat then return 1.0 end
    return S.Factor('price', cat, where, eventsOnly)
end

---------------------------------------------------------------------------
-- Stadtbedarf
---------------------------------------------------------------------------
local function depotRegion(city)
    for _, d in ipairs(C.Demand.Depots) do
        if d.city == city then return S.RegionOf(d.coords) end
    end
    return nil
end

local function quoteOf(item)
    if not RM.IsStarted('rm_economy_jobs') then return nil end
    local q = RM.SafeExport('rm_economy_jobs', 'GetQuote', nil, item)
    return type(q) == 'table' and q or nil
end

function S.EnsureDemand()
    S.Demand = {}
    if not C.Demand.Enabled then return end
    local st = S.State
    local list = C.Demand.Seasons[st.season] or {}
    for _, city in ipairs(C.Demand.Cities) do
        local region = depotRegion(city)
        for _, d in ipairs(list) do
            local q = quoteOf(d.item)
            local unit = L.DemandBase(q and q.base or d.base, S.PriceFactor(d.item, region), d.premium)
            MySQL.insert.await('INSERT IGNORE INTO rm_season_demand (year, season, city, item, qty, unit_price, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
                { st.year, st.season, city, d.item, math.max(1, L.Int(d.qty)), unit, now() })
        end
    end
    local rows = MySQL.query.await('SELECT * FROM rm_season_demand WHERE year = ? AND season = ?', { st.year, st.season }) or {}
    for _, r in ipairs(rows) do
        r.id, r.qty, r.delivered, r.unit_price = L.Int(r.id), L.Int(r.qty), L.Int(r.delivered), L.Int(r.unit_price)
        S.Demand[r.id] = r
    end
end

function S.DepotAt(src)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for _, d in ipairs(C.Demand.Depots) do
        if #(pos - d.coords) <= C.Demand.Radius + 1.0 then return d end
    end
    return nil
end

local function dailyPaid(cid)
    return L.Int(MySQL.scalar.await('SELECT paid FROM rm_season_daily WHERE cid = ? AND day = ?', { cid, L.DayKey(now()) }))
end

local function demandView(r)
    local q = quoteOf(r.item)
    return { id = r.id, city = r.city, cityLabel = CityLabels[r.city] or r.city, item = r.item, label = S.ItemLabel(r.item),
        qty = r.qty, delivered = r.delivered, left = math.max(0, r.qty - r.delivered), unit = L.DemandUnit(r.unit_price, q and q.buy) }
end

---------------------------------------------------------------------------
-- Saisonwechsel
---------------------------------------------------------------------------
local function applySeason(new, reason, startAt)
    local st = S.State
    if not st or new == st.season or not L.IndexOf(C.SeasonOrder, new) then return end
    local old = st.season
    st.year = L.YearAfter(C.SeasonOrder, old, new, st.year)
    st.season = new
    st.started_at = startAt or S.PendingStart or cycleStart(new) or now()
    saveState()
    for key in pairs(S.Events) do
        local okSeason = false
        for _, s in ipairs((C.Events[key] or {}).seasons or {}) do if s == new then okSeason = true break end end
        if not okSeason then S.StopEvent(key, 'season_over') end
    end
    S.EnsureDemand()
    S.Publish()
    local cal = S.Calendar()
    announce(('%s %d'):format(cal.seasonLabel, cal.year), (C.Seasons[new] or {}).text or '')
    TriggerEvent('rm_seasons:seasonStarted', new, old, cal.year)
    RM.Log('INFO', 'rm_seasons: %s -> %s (%s), Jahr %d.', tostring(old), new, tostring(reason), st.year)
end

AddEventHandler('rm:seasonChanged', function(season, _, reason)
    if S.Ready then applySeason(season, reason) end
end)

local function tick()
    local st, t = S.State, now()
    if S.Drive and L.ShouldAdvance(st.started_at, t, period()) then
        local nxt = L.Next(C.SeasonOrder, st.season)
        -- naechster Beginn genau eine Saisonlaenge nach dem letzten (kein Verschieben durch den Takt);
        -- die Bridge meldet den Wechsel per rm:seasonChanged, der Handler uebernimmt PendingStart
        local start = st.started_at + period()
        S.PendingStart = (t - start < period()) and start or t
        local ok, why = RM.SafeExport('rm_core_bridge', 'SetSeason', false, nxt, RES)
        if ok then applySeason(nxt, 'drive', S.PendingStart) end
        S.PendingStart = nil
        if not ok and why == 'cycle_mode_active' then
            S.Drive = false
            RM.Log('WARN', 'rm_seasons: rm_core_bridge laeuft im Zyklus (Config.Season.Mode = cycle) - rm_seasons folgt statt zu fuehren.')
        end
    end
    for key, rec in pairs(S.Events) do
        if rec.ends_at <= t then S.StopEvent(key, 'expired') end
    end
    if t - S.LastRoll >= 3600 then
        S.LastRoll = t
        rollEvents()
    end
end

---------------------------------------------------------------------------
-- Almanach
---------------------------------------------------------------------------
function S.Almanac(src)
    local pos = RM.GetCoords(src)
    local region = S.RegionOf(pos)
    local cal = S.Calendar()
    local weather = {}
    local w = GlobalState.rm_weather
    if type(w) == 'table' then
        for key, v in pairs(w) do
            if type(v) == 'table' and key ~= 'guarma' then
                weather[#weather + 1] = { region = key, label = RegionLabels[key] or key, type = v.type, temp = v.temp, here = key == region }
            end
        end
        table.sort(weather, function(a, b) return a.label < b.label end)
    end
    local events = {}
    for _, rec in pairs(S.Events) do events[#events + 1] = eventView(rec) end
    table.sort(events, function(a, b) return a.endsAt < b.endsAt end)
    local trends = {}
    for key, c in pairs(C.Categories) do
        local f = S.Factor('price', key, region)
        trends[#trends + 1] = { key = key, label = c.label, factor = f, trend = L.Trend(f) }
    end
    table.sort(trends, function(a, b) return a.factor > b.factor end)
    local yields = {}
    for key, label in pairs(C.Activities) do
        local f = S.Factor('yield', key, region)
        yields[#yields + 1] = { key = key, label = label, factor = f, trend = L.Trend(f) }
    end
    table.sort(yields, function(a, b) return a.factor > b.factor end)
    local depot = S.DepotAt(src)
    local demand = {}
    for _, r in pairs(S.Demand) do demand[#demand + 1] = demandView(r) end
    table.sort(demand, function(a, b)
        if a.cityLabel ~= b.cityLabel then return a.cityLabel < b.cityLabel end
        return a.label < b.label
    end)
    local cid = S.Cid(src)
    return {
        calendar = cal, region = region, regionLabel = region and (RegionLabels[region] or region) or nil,
        seasonText = (C.Seasons[cal.season] or {}).text, weather = weather, events = events, trends = trends, yields = yields,
        demand = demand, demandEnabled = C.Demand.Enabled,
        depot = depot and { id = depot.id, label = depot.label, city = depot.city, cityLabel = CityLabels[depot.city] or depot.city } or nil,
        dailyLeft = cid and math.max(0, C.Demand.PersonalDailyCap - dailyPaid(cid)) or 0, maxPerDelivery = C.Demand.MaxPerDelivery,
    }
end

function S.Callback(name, handler, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not S.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

S.Callback('almanac', function(src) return true, S.Almanac(src) end, { rate = 4, window = 10000 })

S.Callback('deliver', function(src, idArg, countArg)
    if not C.Demand.Enabled then return false, 'demand_disabled' end
    local id = RM.V.Int(idArg, 1)
    local count = RM.V.Int(countArg, 1, C.Demand.MaxPerDelivery)
    if not id or not count then return false, 'invalid_amount' end
    if not S.Demand[id] then return false, 'unknown_demand' end
    local depot = S.DepotAt(src)
    if not depot or depot.city ~= S.Demand[id].city then return false, 'not_at_depot' end
    if not RM.Cooldown(src, 'season_deliver', 1500) then return false, 'rate_limited' end
    local cid = S.Cid(src)
    if not cid then return false, 'not_loaded' end
    return RM.WithLock('season_cid:' .. cid, function()
        local r = S.Demand[id]
        if not r then return false, 'unknown_demand' end
        local left = r.qty - r.delivered
        if left <= 0 then return false, 'demand_full' end
        local have = L.Int(RM.Bridge.GetItemCount(src, r.item))
        if have <= 0 then return false, 'missing_items' end
        local q = quoteOf(r.item)
        local unit = L.DemandUnit(r.unit_price, q and q.buy)
        local capLeft = C.Demand.PersonalDailyCap - dailyPaid(cid)
        local n = L.DeliverCount(count, have, left, C.Demand.MaxPerDelivery, capLeft, unit)
        if n <= 0 then return false, 'daily_cap' end
        local amount = n * unit
        if L.Int(RM.SafeExport('rm_core_bridge', 'GetCityTreasury', 0, r.city)) < amount then return false, 'treasury_empty' end
        -- 1) Ware entnehmen
        if not RM.Bridge.RemoveItem(src, r.item, n, nil, nil, 'season_demand:' .. id) then return false, 'missing_items' end
        local function giveBack() RM.Bridge.AddItem(src, r.item, n, nil, nil, 'season_demand_revert:' .. id) end
        -- 2) Restmenge bedingt buchen
        local upd = MySQL.update.await('UPDATE rm_season_demand SET delivered = delivered + ? WHERE id = ? AND delivered + ? <= qty', { n, id, n })
        if (upd or 0) ~= 1 then giveBack() return false, 'demand_full' end
        local function unbook() MySQL.update.await('UPDATE rm_season_demand SET delivered = delivered - ? WHERE id = ? AND delivered >= ?', { n, id, n }) end
        -- 3) Stadtkasse zahlt
        local okT = RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, r.city, amount, ('Stadtbedarf %s'):format(r.item), src)
        if not okT then unbook() giveBack() return false, 'treasury_empty' end
        -- 4) Auszahlung
        if not RM.Bridge.AddMoney(src, amount, 'cash', 'Stadtbedarf') then
            RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, r.city, amount, 'Stadtbedarf (Rueckbuchung)', src)
            unbook() giveBack()
            return false, 'payout_failed'
        end
        r.delivered = r.delivered + n
        MySQL.insert.await('INSERT INTO rm_season_daily (cid, day, paid) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE paid = paid + VALUES(paid)',
            { cid, L.DayKey(now()), amount })
        MySQL.insert('INSERT INTO rm_season_deliveries (demand_id, cid, qty, amount, created_at) VALUES (?, ?, ?, ?, ?)', { id, cid, n, amount, now() })
        S.Audit(src, 'demand_delivered', { id = id, city = r.city, item = r.item, qty = n, amount = amount }, 0)
        local view = S.Almanac(src)
        view.result = { qty = n, amount = amount, label = S.ItemLabel(r.item) }
        return true, view
    end)
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Admin
---------------------------------------------------------------------------
local function reply(src, msg, kind)
    if src > 0 then RM.Notify(src, msg, kind or 'info', 8000) else print(('[rm_seasons] %s'):format(msg)) end
end

RegisterCommand(C.Commands.Event, function(src, args)
    if src > 0 and not RM.IsAdmin(src) then return end
    if not S.Ready then return reply(src, 'Noch nicht bereit.', 'error') end
    local sub, key = args[1], args[2]
    if sub == 'start' and key then
        local ok, res = S.StartEvent(key, tonumber(args[3]), args[4], src > 0 and ('admin:' .. tostring(S.Cid(src))) or 'console')
        reply(src, ok and ('Ereignis gestartet: %s (%s).'):format(res.label, res.regionLabel) or ('Nicht gestartet: %s'):format(tostring(res)), ok and 'success' or 'error')
        if ok and src > 0 then S.Audit(src, 'event_start', { key = key, region = res.region }, 1) end
    elseif sub == 'stop' and key then
        local ok, why = S.StopEvent(key, 'admin')
        reply(src, ok and 'Ereignis beendet.' or ('Nicht beendet: %s'):format(tostring(why)), ok and 'success' or 'error')
    else
        local names = {}
        for k in pairs(C.Events) do names[#names + 1] = k .. (S.Events[k] and ' (aktiv)' or '') end
        table.sort(names)
        reply(src, ('Ereignisse: %s'):format(table.concat(names, ', ')))
    end
end, false)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
exports('IsReady', function() return S.Ready end)
exports('GetCalendar', function() return S.Ready and S.Calendar() or nil end)
exports('GetSeasonDay', function() return S.Ready and S.Calendar().seasonDay or 1 end)
--- kind = 'price' (key = Warengruppe) | 'yield' (key = Taetigkeit); where = Region | Koordinaten | Server-ID; eventsOnly = nur Ereignisse
exports('GetModifier', function(kind, key, where, eventsOnly)
    if (kind ~= 'price' and kind ~= 'yield') or type(key) ~= 'string' then return 1.0 end
    return S.Factor(kind, key, where, eventsOnly)
end)
exports('GetPriceFactor', function(item, where, eventsOnly) return S.Ready and S.PriceFactor(item, where, eventsOnly) or 1.0 end)
exports('GetYieldFactor', function(activity, where, eventsOnly)
    if type(activity) ~= 'string' then return 1.0 end
    return S.Factor('yield', activity, where, eventsOnly)
end)
exports('GetCategory', function(item) return L.CategoryOf(item, C.Categories, CatIndex) end)
exports('GetActiveEvents', function()
    local out = {}
    for _, rec in pairs(S.Events) do out[#out + 1] = eventView(rec) end
    return out
end)
exports('IsEventActive', function(key, where)
    local rec = S.Events[key]
    if not rec then return false end
    if where == nil or rec.region == '' then return true end
    return rec.region == S.RegionOf(where)
end)
exports('StartEvent', function(key, hours, region) return S.StartEvent(key, hours, region, 'res:' .. (GetInvokingResource() or '?')) end)
exports('StopEvent', function(key) return S.StopEvent(key, 'res:' .. (GetInvokingResource() or '?')) end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_seasons startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_seasons.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    for _, r in ipairs(RM.SafeExport('rm_core_bridge', 'GetRegions', {}) or {}) do RegionLabels[r.key] = r.label end
    for k, c in pairs(RM.SafeExport('rm_core_bridge', 'GetCities', {}) or {}) do CityLabels[k] = c.label end

    local bridge = RM.SafeExport('rm_core_bridge', 'GetSeason', nil)
    if not L.IndexOf(C.SeasonOrder, bridge) then bridge = C.SeasonOrder[1] end
    local st = RM.JsonDecode(kvGet('state') or '', nil)
    if type(st) ~= 'table' or not L.IndexOf(C.SeasonOrder, st.season) then
        st = { year = C.Calendar.StartYear, season = bridge, started_at = cycleStart(bridge) or now() }
    end
    st.year, st.started_at = math.max(1800, L.Int(st.year)), L.Int(st.started_at)
    S.State = st
    S.Drive = C.Calendar.Drive == true
    if st.season ~= bridge then
        if S.Drive then
            -- rm_seasons fuehrt: die Bridge auf den gespeicherten Stand bringen
            local ok, why = RM.SafeExport('rm_core_bridge', 'SetSeason', false, st.season, RES)
            if not ok then
                if why == 'cycle_mode_active' then S.Drive = false end
                RM.Log('WARN', 'rm_seasons: Jahreszeit der Bridge nicht setzbar (%s) - folge der Bridge.', tostring(why))
            end
        end
        if not S.Drive then
            st.year = L.YearAfter(C.SeasonOrder, st.season, bridge, st.year)
            st.season, st.started_at = bridge, cycleStart(bridge) or now()
        end
    end
    saveState()

    local rows = MySQL.query.await("SELECT * FROM rm_season_events WHERE status = 'active' AND ends_at > ?", { now() }) or {}
    for _, r in ipairs(rows) do
        if C.Events[r.ev_key] and not S.Events[r.ev_key] then
            S.Events[r.ev_key] = { id = L.Int(r.id), key = r.ev_key, region = r.region or '', started_at = L.Int(r.started_at), ends_at = L.Int(r.ends_at) }
        end
    end
    MySQL.update("UPDATE rm_season_events SET status = 'ended' WHERE status = 'active' AND ends_at <= ?", { now() })
    rebuildEventCache()
    S.LastRoll = now()
    S.Ready = true
    S.EnsureDemand()
    S.Publish()
    for _, list in pairs(C.Demand.Seasons) do
        for _, d in ipairs(list) do
            if not RM.SafeExport('rm_core_bridge', 'ItemExists', false, d.item) then RM.Log('WARN', 'rm_seasons: Gegenstand %s fehlt.', d.item) end
        end
    end
    local cal = S.Calendar()
    RM.Log('INFO', 'rm_seasons bereit: %s, %s (%s).', cal.label, cal.seasonLabel, S.Drive and 'fuehrt' or 'folgt der Bridge')
    while true do
        Wait(math.max(15, C.Calendar.TickSeconds) * 1000)
        local ok, err = pcall(tick)
        if not ok then RM.Log('ERROR', 'rm_seasons Takt: %s', tostring(err)) end
    end
end)
