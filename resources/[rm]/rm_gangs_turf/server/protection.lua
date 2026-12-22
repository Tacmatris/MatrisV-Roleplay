--[[
    rm_gangs_turf :: server/protection.lua
    Schutzgeld:
      * Vertrag: Bande (gang.collect_protection, Betrag gegen max_amount) bietet einem Geschaeft (Job der Fraktionen commerce/craft/transport)
        im eigenen Revier an; die Leitung des Geschaefts stimmt vor Ort zu. Zahlung je Periode von Job-Kasse zu Job-Kasse (kein neues Geld).
        Nicht gezahlt -> Druck (Einfluss-Bonus der Bande), nach zwei Ausfaellen endet der Vertrag. Kuendbar durch beide Seiten.
      * Erpressung: Laden im eigenen Revier, einmal je Laden und Tag, Beute = Schwarzgeld, Ladenbesitzer meldet es mit Wahrscheinlichkeit.
]]

local T = Turf
local C = Config
local TL = TurfLogic
local P = C.Protection
local RES = GetCurrentResourceName()

local function now() return os.time() end

local function isBusinessFaction(f)
    for _, x in ipairs(P.BusinessFactions) do if x == f then return true end end
    return false
end

--- Geschaefte, die ein Spieler leitet
local function bossOf(src)
    local out = {}
    for _, m in ipairs(RM.SafeExport('rm_job_creator', 'GetMemberships', {}, src) or {}) do
        if m.isBoss and isBusinessFaction(m.faction) then out[#out + 1] = m end
    end
    return out
end

local function contractView(r)
    local due = TL.Int(r.period_start) + P.PeriodDays * 86400
    return { id = TL.Int(r.id), zone = r.zone, zoneLabel = (C.Zones[r.zone] or {}).label or r.zone, business = T.JobLabel(r.business_job), gang = T.JobLabel(r.gang_job),
        amount = TL.Int(r.amount), paid = TL.Int(r.paid_total), missed = TL.Int(r.missed), dueAt = due }
end

function T.ProtectionData(src, job)
    local out = { gang = {}, business = {}, businesses = {} }
    if job then
        for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_turf_protection WHERE gang_job = ? AND status = 'active' ORDER BY id", { job }) or {}) do
            out.gang[#out.gang + 1] = contractView(r)
        end
    end
    local mine = bossOf(src)
    for _, m in ipairs(mine) do
        out.businesses[#out.businesses + 1] = { key = m.name, label = m.label }
        for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_turf_protection WHERE business_job = ? AND status = 'active' ORDER BY id", { m.name }) or {}) do
            local v = contractView(r)
            v.cancelable = true
            out.business[#out.business + 1] = v
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Arbeit
---------------------------------------------------------------------------
function T.Timed(src, opts)
    if T.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    T.Busy[src] = job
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
    T.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end

RM.RegisterCallback(RES .. ':cancel', function(src)
    local job = T.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

---------------------------------------------------------------------------
-- Vertrag anbieten
---------------------------------------------------------------------------
local function transfer(c, reason)
    local ok = RM.SafeExport('rm_job_creator', 'RemoveJobFunds', false, c.business_job, c.amount, reason)
    if not ok then return false end
    if not RM.SafeExport('rm_job_creator', 'AddJobFunds', false, c.gang_job, c.amount, reason) then
        RM.SafeExport('rm_job_creator', 'AddJobFunds', false, c.business_job, c.amount, reason .. ':revert')
        return false
    end
    return true
end

-- Vorbereitung: welche Geschaefte leitet die Person vor mir? (nur fuer Banden mit dem Recht, nur in Reichweite)
T.Callback('offerTarget', function(src, targetArg)
    local target = RM.V.ServerId(targetArg)
    if not target or target == src then return false, 'invalid_target' end
    local zid = TL.ZoneAt(RM.GetCoords(src), C.Zones)
    if not zid then return false, 'not_in_zone' end
    local job, why = T.CapJob(src, 'gang.collect_protection')
    if not job then return false, why end
    if T.Zones[zid].owner ~= job then return false, 'not_your_turf' end
    if not RM.ArePlayersNear(src, target, P.OfferRadius) then return false, 'target_too_far' end
    local list = {}
    for _, m in ipairs(bossOf(target)) do list[#list + 1] = { key = m.name, label = m.label } end
    if #list == 0 then return false, 'not_business_boss' end
    return true, { target = target, name = T.Name(target), zone = C.Zones[zid].label, businesses = list, min = P.MinWeekly, max = P.MaxWeekly, days = P.PeriodDays }
end, { rate = 3, window = 10000 })

T.Callback('offer', function(src, args)
    args = type(args) == 'table' and args or {}
    local target = RM.V.ServerId(args.target)
    local amount = RM.V.Int(args.amount, P.MinWeekly, P.MaxWeekly)
    local bizJob = RM.V.Key(args.business, 64)
    if not target or target == src or not amount or not bizJob then return false, 'invalid_input' end
    local zid = TL.ZoneAt(RM.GetCoords(src), C.Zones)
    if not zid then return false, 'not_in_zone' end
    local job, why = T.CapJob(src, 'gang.collect_protection', { amount = amount })
    if not job then return false, why end
    if T.Zones[zid].owner ~= job then return false, 'not_your_turf' end
    if not RM.ArePlayersNear(src, target, P.OfferRadius) then return false, 'target_too_far' end
    local biz
    for _, m in ipairs(bossOf(target)) do if m.name == bizJob then biz = m end end
    if not biz then return false, 'not_business_boss' end
    if RM.SafeExport('rm_job_creator', 'IsMember', false, src, bizJob) then return false, 'own_business' end
    if RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) == RM.SafeExport('rm_core_bridge', 'GetLicense', nil, target) then return false, 'self' end
    return RM.WithLock('turf:prot:' .. job, function()
        local active = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM rm_turf_protection WHERE gang_job = ? AND status = 'active'", { job })) or 0
        if active >= P.MaxPerGang then return false, 'too_many_contracts' end
        if MySQL.scalar.await("SELECT id FROM rm_turf_protection WHERE gang_job = ? AND business_job = ? AND status = 'active'", { job, bizJob }) then return false, 'already_protected' end
        local text = ('%s bietet "%s" Schutz fuer %s je %d Tage. Die erste Zahlung geht sofort aus der Geschaeftskasse.'):format(T.JobLabel(job), biz.label, T.Money(amount), P.PeriodDays)
        local okAsk, answer = pcall(RM.AskClient, target, RES .. ':ask', C.ConsentTimeoutMs, { title = 'Schutzgeld', text = text, yes = 'Zahlen', no = 'Ablehnen' })
        if not okAsk or answer ~= true then return false, 'declined' end
        local okU, whyU = T.Use(src, 'gang.collect_protection', { amount = amount })
        if not okU then return false, whyU end
        local c = { business_job = bizJob, gang_job = job, amount = amount }
        if not transfer(c, 'protection_first') then return false, 'business_broke' end
        local id = MySQL.insert.await([[INSERT INTO rm_turf_protection (zone, business_job, gang_job, amount, period_start, status, paid_total, agreed_by, offered_by, created_at)
            VALUES (?, ?, ?, ?, ?, 'active', ?, ?, ?, ?)]], { zid, bizJob, job, amount, now(), amount, T.Cid(target), T.Cid(src), now() })
        if not id then
            RM.SafeExport('rm_job_creator', 'RemoveJobFunds', false, job, amount, 'protection_revert')
            RM.SafeExport('rm_job_creator', 'AddJobFunds', false, bizJob, amount, 'protection_revert')
            return false, 'db_error'
        end
        T.Log(zid, 'protection', job, ('%s %d'):format(bizJob, amount))
        RM.Notify(target, ('Schutzvertrag mit %s: %s je %d Tage.'):format(T.JobLabel(job), T.Money(amount), P.PeriodDays), 'info', 9000)
        T.Audit(src, 'protection_offer', { zone = zid, business = bizJob, amount = amount, contract = id }, 2)
        return true, T.OpenData(src)
    end)
end, { rate = 2, window = 10000 })

T.Callback('cancelProtection', function(src, idArg)
    local id = RM.V.Int(idArg, 1)
    if not id then return false, 'invalid_input' end
    local c = MySQL.single.await("SELECT * FROM rm_turf_protection WHERE id = ? AND status = 'active'", { id })
    if not c then return false, 'not_found' end
    local byBusiness = false
    for _, m in ipairs(bossOf(src)) do if m.name == c.business_job then byBusiness = true end end
    if not byBusiness and T.CapJob(src, 'gang.collect_protection') ~= c.gang_job then return false, 'no_capability' end
    local aff = MySQL.update.await("UPDATE rm_turf_protection SET status = 'cancelled' WHERE id = ? AND status = 'active'", { id })
    if (aff or 0) ~= 1 then return false, 'not_found' end
    if byBusiness then
        -- Kuendigung durch das Geschaeft: Die Bande "macht Druck" (Einfluss), das Gesetz erfaehrt nichts automatisch
        local z = T.Zones[c.zone]
        if z then
            z.inf[c.gang_job] = math.min(C.Influence.Max, TL.Int(z.inf[c.gang_job]) + P.DefaultPressure)
            T.Save(c.zone)
        end
        T.NotifyGang(c.gang_job, ('%s zahlt nicht mehr fuer euren Schutz.'):format(T.JobLabel(c.business_job)), 'warning')
    end
    T.Log(c.zone, 'protection_cancel', c.gang_job, c.business_job)
    T.Audit(src, 'protection_cancel', { contract = id, byBusiness = byBusiness }, 1)
    return true, T.OpenData(src)
end, { rate = 3, window = 10000 })

-- Faelligkeiten (alle 10 Minuten pruefen)
local lastDue = 0
T.On('tick', function(t)
    if t - lastDue < 600 then return end
    lastDue = t
    local len = P.PeriodDays * 86400
    for _, c in ipairs(MySQL.query.await("SELECT * FROM rm_turf_protection WHERE status = 'active' AND period_start <= ?", { t - len }) or {}) do
        c.amount, c.period_start, c.missed = TL.Int(c.amount), TL.Int(c.period_start), TL.Int(c.missed)
        local z = T.Zones[c.zone]
        if not z or z.owner ~= c.gang_job then
            MySQL.update("UPDATE rm_turf_protection SET status = 'ended' WHERE id = ? AND status = 'active'", { c.id })
            T.NotifyGang(c.gang_job, ('Schutzvertrag mit %s erloschen: Das Revier gehoert euch nicht mehr.'):format(T.JobLabel(c.business_job)), 'warning')
        else
            local periods = math.min(TL.DuePeriods(c.period_start, t, P.PeriodDays), 4)
            for _ = 1, periods do
                -- bedingtes Fortschreiben: nur eine Instanz verarbeitet diese Periode
                local aff = MySQL.update.await('UPDATE rm_turf_protection SET period_start = period_start + ? WHERE id = ? AND period_start = ? AND status = \'active\'',
                    { len, c.id, c.period_start })
                if (aff or 0) ~= 1 then break end
                c.period_start = c.period_start + len
                if transfer(c, 'protection:' .. c.id) then
                    MySQL.update('UPDATE rm_turf_protection SET paid_total = paid_total + ? WHERE id = ?', { c.amount, c.id })
                else
                    c.missed = c.missed + 1
                    z.inf[c.gang_job] = math.min(C.Influence.Max, TL.Int(z.inf[c.gang_job]) + P.DefaultPressure)
                    T.Save(c.zone)
                    MySQL.update("UPDATE rm_turf_protection SET missed = ?, status = IF(? >= 2, 'ended', status) WHERE id = ?", { c.missed, c.missed, c.id })
                    T.NotifyGang(c.gang_job, ('%s ist mit dem Schutzgeld im Rueckstand.'):format(T.JobLabel(c.business_job)), 'warning')
                    if c.missed >= 2 then break end
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Erpressung eines Ladens im eigenen Revier
---------------------------------------------------------------------------
local function storeAt(pos)
    if not pos then return nil end
    for zid, z in pairs(C.Zones) do
        for i, s in ipairs(z.stores or {}) do
            if #(pos - s.coords) <= C.Extort.Radius then return zid, ('%s:%d'):format(zid, i), s end
        end
    end
    return nil
end

T.Callback('extort', function(src)
    local zid, storeId, store = storeAt(RM.GetCoords(src))
    if not zid then return false, 'no_store' end
    local maxCents = C.Extort.Payout[2] * 100
    local job, why = T.CapJob(src, 'gang.collect_protection', { amount = maxCents })
    if not job then return false, why end
    if T.Zones[zid].owner ~= job then return false, 'not_your_turf' end
    if RM.SafeExport('rm_law', 'IsCuffed', false, src) then return false, 'cuffed' end
    local t = now()
    MySQL.insert.await('INSERT IGNORE INTO rm_turf_extortions (store, last_at) VALUES (?, 0)', { storeId })
    local aff = MySQL.update.await('UPDATE rm_turf_extortions SET last_at = ? WHERE store = ? AND last_at <= ?', { t, storeId, t - C.Extort.CooldownHours * 3600 })
    if (aff or 0) ~= 1 then return false, 'store_paid' end
    local okU, whyU = T.Use(src, 'gang.collect_protection', { amount = maxCents })
    if not okU then
        MySQL.update('UPDATE rm_turf_extortions SET last_at = 0 WHERE store = ? AND last_at = ?', { storeId, t })
        return false, whyU
    end
    local okT, whyT = T.Timed(src, { seconds = C.Extort.Seconds, label = 'Schutzgeld eintreiben', anim = 'WORLD_HUMAN_STAND_WAITING' })
    if not okT then return false, whyT end
    local dollars = TL.Roll(math.random(), C.Extort.Payout)
    local okAdd = RM.Bridge.AddItem(src, C.Extort.DirtyItem, dollars, nil, nil, 'extortion:' .. storeId)
    if not okAdd then return false, 'cannot_carry' end
    RM.SafeExport('rm_aliases', 'AddNotoriety', nil, src, nil, 'protection', store.coords)
    if math.random() < C.Extort.ReportChance then
        T.NotifyLaw('Erpressung', ('%s meldet eine Schutzgeld-Erpressung.'):format(store.label), store.coords)
    end
    T.Log(zid, 'extort', job, storeId)
    T.Audit(src, 'extort', { store = storeId, dollars = dollars }, 1)
    return true, { dollars = dollars, store = store.label }
end, { rate = 2, window = 10000 })
