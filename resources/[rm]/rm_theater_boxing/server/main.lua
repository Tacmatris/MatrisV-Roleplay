--[[
    rm_theater_boxing :: server/main.lua
    Gemeinsame Hilfen fuer Theater (server/theater.lua) und Boxclub (server/boxing.lua): Spielstaetten, Rechte ueber den
    Job-Creator, Kasse der Spielstaette (Job-Kasse), Vergnuegungssteuer, Buehnenzustand (GlobalState nur bei Aenderung), Start.

    Anti-Exploit: Jede Aktion prueft Naehe zur Spielstaette auf dem Server; Geld fliesst nur ueber Bridge-Exporte,
    Einlass und Wetten sind bedingte UPDATEs bzw. RM.Wagers (Token-Abrechnung, kein doppelter Topf).
]]

Stage = { Ready = false, Venues = {}, State = {}, StateDirty = false }
local S = Stage
local C = Config
local RES = GetCurrentResourceName()

function S.Now() return os.time() end
function S.Audit(src, action, data, sev) RM.Audit(src, 'stage', action, data, sev or 0) end
function S.Cid(src) return src and RM.GetCid(src) or nil end
function S.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function S.Money(c) return RM.FormatMoney(c) end

function S.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not S.Ready then return false, 'not_ready' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

function S.Venue(id) return type(id) == 'string' and S.Venues[id] or nil end

--- Punkte einer Spielstaette, an denen man "da" ist
local function points(v)
    if v.kind == 'theater' then return { v.boxOffice, v.entrance, v.stage } end
    return { v.office, v.bets, v.ring.center }
end

--- Steht der Spieler an einem Punkt der Spielstaette (oder im Saal/Zuschauerbereich, wenn wide)?
function S.AtVenue(src, v, wide)
    local pos = RM.GetCoords(src)
    if not pos or not v then return false end
    for _, p in ipairs(points(v)) do
        if #(pos - p) <= C.Radius + 1.5 then return true end
    end
    if wide then
        if v.kind == 'theater' then return #(pos - v.hall.center) <= v.hall.radius end
        return #(pos - v.ring.center) <= v.spectatorRadius
    end
    return false
end

function S.Near(src, point, radius)
    local pos = RM.GetCoords(src)
    return pos ~= nil and #(pos - point) <= (radius or (C.Radius + 1.5))
end

---------------------------------------------------------------------------
-- Job-Creator
---------------------------------------------------------------------------
function S.HasJob(v)
    return v.job ~= nil and RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, v.job) ~= nil
end

function S.Has(src, cap, v)
    if not S.HasJob(v) then return false end
    return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { job = v.job, coords = RM.GetCoords(src) }) == true
end

function S.Use(src, cap, v)
    if not S.HasJob(v) then return false, 'no_job' end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, { job = v.job, coords = RM.GetCoords(src) })
end

function S.IsMember(src, v)
    return S.HasJob(v) and RM.SafeExport('rm_job_creator', 'IsMember', false, src, v.job) == true
end

--- Mitglieder im Dienst in der Naehe (fuer Ensemble/Ansetzung). Rueckgabe: Liste { id, cid, name }
function S.OnDutyNear(v, center, radius)
    local out = {}
    if not S.HasJob(v) then return out end
    for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, v.job) or {}) do
        local psrc = tonumber(type(p) == 'table' and (p.src or p.source) or p)
        if psrc and GetPlayerName(psrc) and RM.IsNear(psrc, center, radius) then
            out[#out + 1] = { id = psrc, cid = S.Cid(psrc), name = S.Name(psrc) }
        end
    end
    return out
end

function S.Ask(target, title, text, yes, no)
    return RM.AskClient(target, RES .. ':ask', C.ConsentTimeoutMs, { title = title, text = text, yes = yes, no = no }) == true
end

function S.Target(src, target, radius)
    target = RM.V.ServerId(target)
    if not target or target == src or not GetPlayerName(target) or not RM.IsPlayerLoaded(target) then return nil, 'invalid_target' end
    local a, b = RM.GetCoords(src), RM.GetCoords(target)
    if not a or not b or #(a - b) > (radius or 6.0) then return nil, 'target_too_far' end
    return target
end

--- Spieler in einem Bereich (Liste { id, name }), ohne den Fragenden
function S.PlayersNear(center, radius, exclude)
    local out = {}
    for _, id in ipairs(RM.GetPlayersInRadius(center, radius, exclude) or {}) do
        if RM.IsPlayerLoaded(id) then out[#out + 1] = { id = id, name = S.Name(id) } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

---------------------------------------------------------------------------
-- Kasse der Spielstaette und Steuer
---------------------------------------------------------------------------
function S.Funds(v)
    if not S.HasJob(v) then return 0 end
    return tonumber(RM.SafeExport('rm_job_creator', 'GetJobFunds', 0, v.job)) or 0
end

function S.Take(v, amount, reason)
    amount = StageLogic.Int(amount)
    if amount <= 0 then return true end
    if not S.HasJob(v) then return false end
    return RM.Jobs.RemoveJobFunds(v.job, amount, reason) == true
end

function S.Give(v, amount, reason)
    amount = StageLogic.Int(amount)
    if amount <= 0 then return true end
    if S.HasJob(v) and RM.Jobs.AddJobFunds(v.job, amount, reason) then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, v.city, amount, reason) == true
end

--- Einnahme: Vergnuegungssteuer an die Stadt, Rest in die Kasse. Rueckgabe: Steuer
function S.Income(v, gross, reason)
    gross = StageLogic.Int(gross)
    if gross <= 0 then return 0 end
    local tax = 0
    if RM.IsStarted('rm_government') then tax = StageLogic.Int(RM.SafeExport('rm_government', 'ApplyTax', 0, v.city, 'amusement', gross, reason)) end
    if tax < 0 or tax > gross then tax = 0 end
    S.Give(v, gross - tax, reason)
    return tax
end

--- Geld an einen Charakter (online oder offline)
function S.PayCid(cid, amount, reason)
    amount = StageLogic.Int(amount)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end

---------------------------------------------------------------------------
-- Buehnenzustand (GlobalState.rm_stages), nur bei Aenderung
---------------------------------------------------------------------------
function S.SetState(venueId, data)
    local cur = S.State[venueId]
    local a, b = RM.JsonEncode(cur or false), RM.JsonEncode(data or false)
    if a == b then return end
    S.State[venueId] = data
    S.StateDirty = true
end

CreateThread(function()
    while true do
        Wait(1000)
        if S.StateDirty then
            S.StateDirty = false
            local out = {}
            for k, v in pairs(S.State) do out[k] = v end
            GlobalState.rm_stages = out
        end
    end
end)

--- Zustand an alle Spieler im Bereich der Spielstaette schicken (offene Ansicht aktualisiert sich)
function S.Push(v, event, payload)
    local center = v.kind == 'theater' and v.hall.center or v.ring.center
    local radius = (v.kind == 'theater' and v.hall.radius or v.spectatorRadius) + 10.0
    for _, id in ipairs(RM.GetPlayersInRadius(center, radius) or {}) do
        TriggerClientEvent(RES .. ':' .. event, id, v.id, payload)
    end
end

---------------------------------------------------------------------------
-- Exporte
---------------------------------------------------------------------------
exports('IsReady', function() return S.Ready end)
exports('GetShow', function(id) return Theater and Theater.GetShow(id) or nil end)
exports('GetBoxerRecord', function(cid) return Boxing and Boxing.Record(cid) or nil end)
exports('GetCurrentBout', function(venueId) return Boxing and Boxing.Current(venueId) or nil end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
CreateThread(function()
    for _, v in ipairs(C.Venues) do S.Venues[v.id] = v end
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_theater_boxing.sql' }) then
        RM.Log('ERROR', 'rm_theater_boxing: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    if Theater then Theater.Load() end
    if Boxing then Boxing.Recover() end -- erstattet auch verwaiste Wetttoepfe
    S.Ready = true
    GlobalState.rm_theater_boxing_ready = true
    for _, v in ipairs(C.Venues) do
        if not S.HasJob(v) then RM.Log('WARN', 'rm_theater_boxing: Job %s fuer %s fehlt im Job-Creator - Verwaltung gesperrt.', tostring(v.job), v.id) end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    GlobalState.rm_theater_boxing_ready = false
end)
