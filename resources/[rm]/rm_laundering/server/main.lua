--[[
    rm_laundering :: server/main.lua
    Briefkastenfirmen und Geldwaesche.

    Geldfluss eines Waschgangs (alles serverseitig, Schwarzgeld wird SOFORT entfernt):
        money_dirty (n Stueck) -> brutto n*100 Cent
          - Gebuehr (FeePercent)  : verschwindet (Senke)
          - Umsatzsteuer          : sofort an die Stadtkasse der Firma (rm_government ApplyTax)
          = Auszahlung            : nach Reifezeit an den INHABER der Firma (Strohmann moeglich), Bank oder bar/offline
    Schutz: launder.operate (max_amount je Gang, Tagesquote), Firma muss aktiv sein und zur Bande gehoeren (oder der Inhaber waescht selbst),
    Tagesdeckel je Firma und Person, Auszahlung per bedingtem UPDATE (pending -> paid) genau einmal, Pruefung friert ein und beschlagnahmt.
]]

Launder = { Ready = false, Busy = {} }
local LD = Launder
local C = Config
local LL = LaunderLogic
local RES = GetCurrentResourceName()

local function now() return os.time() end
local function dayStart()
    local d = os.date('*t')
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
end

local function audit(src, action, data, sev) RM.Audit(src, 'laundering', action, data, sev or 0) end
local function cidOf(src) return src and RM.GetCid(src) or nil end
local function nameOf(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
local function srcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
local function money(c) return RM.FormatMoney(c) end
local function licenseOf(src) return RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) end

local function has(src, cap, ctx)
    local ok, why, sum = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {})
    return ok == true, why, sum
end
local function use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

local function criminalJob(src)
    for _, m in ipairs(RM.SafeExport('rm_job_creator', 'GetMemberships', {}, src) or {}) do
        if m.faction == 'criminal' then return m.name end
    end
    return nil
end

local function payout(cid, amount, reason)
    if amount <= 0 then return true end
    if RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    local s = srcOf(cid)
    if s then return RM.Bridge.AddMoney(s, amount, 'cash', reason) == true end
    return RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason) == true
end
local function pay(src, amount, reason)
    if amount <= 0 then return true end
    if RM.IsStarted('rm_banking') then return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason) end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true end
    return false, why or 'insufficient_funds'
end
local function treasury(city, amount, reason)
    if amount <= 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, ('launder:%s'):format(reason):sub(1, 128)) == true
end

local function placeAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, r in pairs(C.Registry) do if #(pc - r.coords) <= C.InteractRadius + 1.0 then return 'registry', id, r end end
    for id, o in pairs(C.Offices) do if #(pc - o.coords) <= C.InteractRadius + 1.0 then return 'office', id, o end end
    return nil
end

--- Firma laden, Verdacht dabei zerfallen lassen (nur Anzeige/Pruefung; gespeichert wird beim naechsten Schreiben)
local function company(id)
    local r = MySQL.single.await('SELECT * FROM rm_launder_companies WHERE id = ?', { id })
    if not r then return nil end
    r.id = LL.Int(r.id)
    r.heat = LL.Decay(r.heat, (now() - LL.Int(r.heat_at)) / 3600, C.Wash.HeatDecayPerHour)
    return r
end
local function companyOf(cid)
    local id = MySQL.scalar.await("SELECT id FROM rm_launder_companies WHERE owner_cid = ? AND status = 'active' ORDER BY id DESC LIMIT 1", { cid })
    return id and company(LL.Int(id)) or nil
end

---------------------------------------------------------------------------
-- Zeitgesteuerte Arbeit, Zustimmung
---------------------------------------------------------------------------
local function timed(src, seconds, label)
    if LD.Busy[src] then return false, 'busy' end
    local job = { cancelled = false }
    LD.Busy[src] = job
    TriggerClientEvent(RES .. ':progress', src, { seconds = seconds, label = label })
    local anchor = RM.GetCoords(src)
    local ok, why = true, nil
    local deadline = GetGameTimer() + seconds * 1000
    while GetGameTimer() < deadline do
        Wait(500)
        if job.cancelled then ok, why = false, 'cancelled' break end
        if not GetPlayerName(src) then ok, why = false, 'left' break end
        local pos = RM.GetCoords(src)
        if not pos or not anchor or #(pos - anchor) > 2.25 then ok, why = false, 'moved' break end
    end
    LD.Busy[src] = nil
    if GetPlayerName(src) then TriggerClientEvent(RES .. ':progressEnd', src, ok) end
    return ok, why
end
RM.RegisterCallback(RES .. ':cancel', function(src)
    local job = LD.Busy[src]
    if job then job.cancelled = true end
    return true
end, { rate = 4, window = 2000 })

local function ask(src, title, text, yes, no)
    local ok, answer = pcall(RM.AskClient, src, RES .. ':ask', C.ConsentTimeoutMs, { title = title, text = text, yes = yes, no = no })
    return ok and answer == true
end

local function callback(name, handler, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not LD.Ready then return false, 'not_ready' end
        if not RM.IsPlayerLoaded(src) then return false, 'not_loaded' end
        return handler(src, ...)
    end, opts)
end

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function usedToday(where, val)
    return LL.Int(MySQL.scalar.await(('SELECT COALESCE(SUM(dirty),0) FROM rm_launder_batches WHERE %s = ? AND created_at >= ?'):format(where), { val, dayStart() }))
end

local function companyView(r, full)
    local v = { id = r.id, name = r.name, city = r.city, front = C.Fronts[r.front] or r.front, status = r.status, owner = r.owner_name, created = LL.Int(r.created_at) }
    if full then
        v.heat = LL.HeatLabel(r.heat)
        v.washed = LL.Int(r.washed_total)
        v.pending = MySQL.query.await("SELECT id, payout, matures_at FROM rm_launder_batches WHERE company_id = ? AND status = 'pending' ORDER BY matures_at LIMIT 20", { r.id }) or {}
    end
    return v
end

local function openData(src)
    local place, placeId, p = placeAt(src)
    local cid = cidOf(src)
    local mine = companyOf(cid)
    local data = {
        place = place, placeLabel = p and p.label or nil, city = p and p.city or nil, company = mine and companyView(mine, true) or nil,
        fronts = {}, cfg = { fee = C.Company.FoundFee, nameMin = C.Company.NameMin, nameMax = C.Company.NameMax, washFee = C.Wash.FeePercent,
            minDollars = C.Wash.MinDollars, mature = C.Wash.MatureMinutes }, now = now(),
    }
    for k, l in pairs(C.Fronts) do data.fronts[#data.fronts + 1] = { value = k, label = l } end
    table.sort(data.fronts, function(a, b) return a.label < b.label end)
    if place == 'office' then
        local okCap, _, sum = has(src, C.Wash.Cap)
        local job = okCap and type(sum) == 'table' and sum.job or nil
        local list = {}
        local rows = job and MySQL.query.await("SELECT * FROM rm_launder_companies WHERE status = 'active' AND (job = ? OR owner_cid = ?) ORDER BY name LIMIT 30", { job, cid })
            or (mine and { mine } or {})
        for _, r in ipairs(rows or {}) do list[#list + 1] = companyView(r, false) end
        local capCents = okCap and type(sum) == 'table' and type(sum.params) == 'table' and LL.Int(sum.params.max_amount) or 0
        data.wash = {
            allowed = okCap or mine ~= nil, companies = list, have = LL.Int(RM.Bridge.GetItemCount(src, C.Wash.Item)),
            capDollars = capCents > 0 and math.floor(capCents / 100) or math.floor(C.Wash.DailyChar / 100),
            charLeft = math.max(0, C.Wash.DailyChar - usedToday('cid', cid)),
        }
    elseif place == 'registry' and has(src, C.Audit.Cap) then
        local list = {}
        for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_launder_companies WHERE status = 'active' AND city = ? ORDER BY name LIMIT 50", { p.city }) or {}) do
            local v = companyView(r, false)
            v.auditedAt = LL.Int(r.audited_at)
            list[#list + 1] = v
        end
        data.audit = { companies = list, cooldownHours = C.Audit.CompanyCooldownHours }
    end
    return data
end

callback('open', function(src)
    if not placeAt(src) then return false, 'not_at_place' end
    return true, openData(src)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Handelsregister: Gruenden, Uebertragen, Aufloesen
---------------------------------------------------------------------------
callback('found', function(src, args)
    args = type(args) == 'table' and args or {}
    local place, _, reg = placeAt(src)
    if place ~= 'registry' then return false, 'not_at_registry' end
    local name, key = LL.CleanName(args.name, C.Company.NameMin, C.Company.NameMax)
    if not name then return false, key end
    local front = RM.V.Key(args.front, 24)
    if not front or not C.Fronts[front] then return false, 'invalid_front' end
    local cid = cidOf(src)
    return RM.WithLock('launder:owner:' .. cid, function()
        if companyOf(cid) then return false, 'has_company' end
        local frozen = LL.Int(MySQL.scalar.await("SELECT MAX(frozen_at) FROM rm_launder_companies WHERE owner_cid = ? AND status = 'frozen'", { cid }))
        if frozen > 0 and now() < frozen + C.Company.RefoundBlockDays * 86400 then return false, 'refound_blocked' end
        if MySQL.scalar.await('SELECT id FROM rm_launder_companies WHERE name_key = ?', { key }) then return false, 'name_taken' end
        local okP, why = pay(src, C.Company.FoundFee, 'company_found')
        if not okP then return false, why or 'insufficient_funds' end
        local id = MySQL.insert.await([[INSERT INTO rm_launder_companies (name, name_key, owner_cid, owner_name, job, city, front, heat_at, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]], { name, key, cid, nameOf(src):sub(1, 64), criminalJob(src) or '', reg.city, front, now(), now() })
        if not id then
            payout(cid, C.Company.FoundFee, 'company_found_refund')
            return false, 'name_taken'
        end
        treasury(reg.city, C.Company.FoundFee, 'found')
        local okD, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Company.CharterItem, {
            type = 'company_charter', holder_cid = cid, holder = nameOf(src), issuer = reg.label, issuer_job = 'registry',
            data = { company = id, name = name, front = front, city = reg.city },
        }, { label = 'Gruendungsurkunde', description = ('%s (%s), eingetragen im %s.'):format(name, C.Fronts[front], reg.label) })
        if okD and serial then MySQL.update('UPDATE rm_launder_companies SET charter_serial = ? WHERE id = ?', { tostring(serial):sub(1, 64), id }) end
        audit(src, 'company_found', { company = id, name = name, city = reg.city }, 1)
        return true, openData(src)
    end)
end, { rate = 2, window = 10000 })

callback('transfer', function(src, targetArg)
    local target = RM.V.ServerId(targetArg)
    if not target or target == src then return false, 'invalid_target' end
    if placeAt(src) ~= 'registry' then return false, 'not_at_registry' end
    if not RM.ArePlayersNear(src, target, C.Company.TransferRadius) then return false, 'target_too_far' end
    if licenseOf(src) == licenseOf(target) then return false, 'self' end
    local cid, tcid = cidOf(src), cidOf(target)
    local c = companyOf(cid)
    if not c then return false, 'no_company' end
    if companyOf(tcid) then return false, 'target_has_company' end
    if not ask(target, 'Firma uebernehmen', ('%s ueberschreibt dir "%s" (%s). Du bist dann Inhaber - mit allen Pflichten.'):format(nameOf(src), c.name, C.Fronts[c.front] or c.front),
        'Uebernehmen', 'Ablehnen') then
        return false, 'declined'
    end
    local aff = MySQL.update.await("UPDATE rm_launder_companies SET owner_cid = ?, owner_name = ? WHERE id = ? AND owner_cid = ? AND status = 'active'",
        { tcid, nameOf(target):sub(1, 64), c.id, cid })
    if (aff or 0) ~= 1 then return false, 'no_company' end
    RM.Notify(target, ('Du bist jetzt Inhaber von "%s".'):format(c.name), 'success', 8000)
    audit(src, 'company_transfer', { company = c.id, to = tcid }, 2)
    return true, openData(src)
end, { rate = 2, window = 10000 })

callback('dissolve', function(src)
    if placeAt(src) ~= 'registry' then return false, 'not_at_registry' end
    local c = companyOf(cidOf(src))
    if not c then return false, 'no_company' end
    if MySQL.scalar.await("SELECT id FROM rm_launder_batches WHERE company_id = ? AND status = 'pending' LIMIT 1", { c.id }) then return false, 'pending_batches' end
    local aff = MySQL.update.await("UPDATE rm_launder_companies SET status = 'dissolved' WHERE id = ? AND status = 'active'", { c.id })
    if (aff or 0) ~= 1 then return false, 'no_company' end
    audit(src, 'company_dissolve', { company = c.id }, 1)
    return true, openData(src)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Waschen (Kontor)
---------------------------------------------------------------------------
local function washCheck(src, cidN, dollars)
    local cid = cidOf(src)
    local gross = dollars * 100
    local okCap, whyCap, sum = has(src, C.Wash.Cap, { amount = gross })
    local c = company(cidN)
    if not c or c.status ~= 'active' then return nil, 'company_unavailable' end
    local capJob = okCap and type(sum) == 'table' and sum.job or nil
    if c.owner_cid ~= cid and not (capJob and capJob == c.job) then return nil, okCap and 'not_your_company' or (whyCap or 'no_capability') end
    if not okCap then return nil, whyCap or 'no_capability' end -- auch Inhaber brauchen das Recht (Banden-Rang)
    if LL.Int(RM.Bridge.GetItemCount(src, C.Wash.Item)) < dollars then return nil, 'not_enough_dirty' end
    if usedToday('company_id', c.id) + gross > C.Wash.DailyCompany then return nil, 'company_daily_cap' end
    if usedToday('cid', cid) + gross > C.Wash.DailyChar then return nil, 'char_daily_cap' end
    return c
end

callback('wash', function(src, companyArg, dollarsArg)
    local cidN = RM.V.Int(companyArg, 1)
    local dollars = RM.V.Int(dollarsArg, C.Wash.MinDollars, 1000000)
    if not cidN or not dollars then return false, 'invalid_amount' end
    if placeAt(src) ~= 'office' then return false, 'not_at_office' end
    local pre, whyPre = washCheck(src, cidN, dollars)
    if not pre then return false, whyPre end
    -- Arbeit zuerst (ohne Lock, ohne Verbrauch), danach alles erneut pruefen und atomar buchen
    local okT, whyT = timed(src, C.Wash.Seconds, 'Buecher frisieren')
    if not okT then return false, whyT end
    if placeAt(src) ~= 'office' then return false, 'not_at_office' end
    local cid = cidOf(src)
    return RM.WithLock('launder:co:' .. cidN, function()
        local c, why = washCheck(src, cidN, dollars)
        if not c then return false, why end
        local gross = dollars * 100
        local okU, whyU = use(src, C.Wash.Cap, { amount = gross })
        if not okU then return false, whyU end
        -- Schwarzgeld sofort und vollstaendig entfernen; erst dann buchen
        if not RM.Bridge.RemoveItem(src, C.Wash.Item, dollars, nil, nil, 'launder:' .. c.id) then return false, 'not_enough_dirty' end
        local bp = LL.Int(RM.SafeExport('rm_government', 'GetTaxRateBp', 0, c.city, C.Wash.TaxKind))
        local s = LL.Split(dollars, C.Wash.FeePercent, bp)
        local matures = now() + math.random(C.Wash.MatureMinutes[1], C.Wash.MatureMinutes[2]) * 60
        local bid = MySQL.insert.await('INSERT INTO rm_launder_batches (company_id, cid, dirty, fee, tax, payout, status, created_at, matures_at) VALUES (?, ?, ?, ?, ?, ?, \'pending\', ?, ?)',
            { c.id, cid, s.gross, s.fee, s.tax, s.payout, now(), matures })
        if not bid then
            RM.Bridge.AddItem(src, C.Wash.Item, dollars, nil, nil, 'launder_revert:' .. c.id)
            return false, 'db_error'
        end
        if s.tax > 0 then
            if RM.IsStarted('rm_government') then RM.SafeExport('rm_government', 'BookTax', false, c.city, C.Wash.TaxKind, s.tax, 'launder:' .. c.id)
            else treasury(c.city, s.tax, 'tax:' .. c.id) end
        end
        local heat = LL.AddHeat(c.heat, dollars, C.Wash.HeatPerDollar, C.Wash.HeatMax)
        MySQL.update('UPDATE rm_launder_companies SET heat = ?, heat_at = ?, washed_total = washed_total + ? WHERE id = ?', { heat, now(), s.gross, c.id })
        RM.SafeExport('rm_aliases', 'AddNotoriety', nil, src, nil, 'laundering', nil)
        audit(src, 'wash', { company = c.id, dirty = s.gross, fee = s.fee, tax = s.tax, payout = s.payout, batch = bid }, 1)
        return true, { payout = s.payout, fee = s.fee, tax = s.tax, matures = matures, data = openData(src) }
    end)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Auszahlungen nach Reifezeit
---------------------------------------------------------------------------
local function settle()
    local rows = MySQL.query.await([[SELECT b.id, b.payout, b.company_id, c.owner_cid, c.name, c.status FROM rm_launder_batches b
        JOIN rm_launder_companies c ON c.id = b.company_id WHERE b.status = 'pending' AND b.matures_at <= ? ORDER BY b.matures_at LIMIT 50]], { now() }) or {}
    for _, b in ipairs(rows) do
        if b.status == 'active' then
            local aff = MySQL.update.await("UPDATE rm_launder_batches SET status = 'paid' WHERE id = ? AND status = 'pending'", { b.id })
            if (aff or 0) == 1 then
                if payout(b.owner_cid, LL.Int(b.payout), ('Umsatz %s'):format(b.name):sub(1, 64)) then
                    local s = srcOf(b.owner_cid)
                    if s then RM.Notify(s, ('"%s": Umsatz %s gutgeschrieben.'):format(b.name, money(b.payout)), 'success', 8000) end
                else
                    MySQL.update("UPDATE rm_launder_batches SET status = 'pending', matures_at = ? WHERE id = ? AND status = 'paid'", { now() + 600, b.id })
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Betriebspruefung (Handelsregister)
---------------------------------------------------------------------------
callback('audit', function(src, companyArg)
    local id = RM.V.Int(companyArg, 1)
    if not id then return false, 'invalid_input' end
    local place, _, reg = placeAt(src)
    if place ~= 'registry' then return false, 'not_at_registry' end
    if not has(src, C.Audit.Cap) then return false, 'no_capability' end
    local c0 = company(id)
    if not c0 or c0.status ~= 'active' then return false, 'company_unavailable' end
    if c0.city ~= reg.city then return false, 'other_city' end
    if c0.owner_cid == cidOf(src) then return false, 'self' end
    local t = now()
    if LL.Int(c0.audited_at) + C.Audit.CompanyCooldownHours * 3600 > t then return false, 'audit_cooldown' end
    -- Sperre setzen (atomar), damit parallel nicht zweimal geprueft wird
    local aff = MySQL.update.await('UPDATE rm_launder_companies SET audited_at = ? WHERE id = ? AND audited_at = ?', { t, id, LL.Int(c0.audited_at) })
    if (aff or 0) ~= 1 then return false, 'audit_cooldown' end
    local okU, whyU = use(src, C.Audit.Cap, {})
    if not okU then
        MySQL.update('UPDATE rm_launder_companies SET audited_at = ? WHERE id = ? AND audited_at = ?', { LL.Int(c0.audited_at), id, t })
        return false, whyU
    end
    local okT, whyT = timed(src, C.Audit.Seconds, 'Buecher pruefen')
    if not okT then return false, whyT end
    return RM.WithLock('launder:co:' .. id, function()
        local c = company(id)
        if not c or c.status ~= 'active' then return false, 'company_unavailable' end
        local chance = LL.AuditChance(c.heat, C.Audit)
        if math.random() >= chance then
            audit(src, 'audit_clean', { company = id }, 0)
            return true, { found = false, name = c.name, data = openData(src) }
        end
        local okF = MySQL.update.await("UPDATE rm_launder_companies SET status = 'frozen', frozen_at = ? WHERE id = ? AND status = 'active'", { now(), id })
        if (okF or 0) ~= 1 then return false, 'company_unavailable' end
        -- Ausstehende Auszahlungen beschlagnahmen (an die Staatskasse)
        local seized = 0
        for _, b in ipairs(MySQL.query.await("SELECT id, payout FROM rm_launder_batches WHERE company_id = ? AND status = 'pending'", { id }) or {}) do
            local a = MySQL.update.await("UPDATE rm_launder_batches SET status = 'seized' WHERE id = ? AND status = 'pending'", { b.id })
            if (a or 0) == 1 then seized = seized + LL.Int(b.payout) end
        end
        treasury('state', seized, 'seized:' .. id)
        local washed7 = LL.Int(MySQL.scalar.await('SELECT COALESCE(SUM(dirty),0) FROM rm_launder_batches WHERE company_id = ? AND created_at >= ?', { id, now() - 7 * 86400 }))
        local fine = LL.Fine(washed7, C.Audit)
        if fine > 0 then RM.SafeExport('rm_law', 'IssueFine', false, c.owner_cid, fine, ('Betriebspruefung "%s"'):format(c.name), 'economy', c.city) end
        RM.SafeExport('rm_law', 'AddRecord', false, c.owner_cid, 'laundering', ('Firma "%s" eingefroren, %s beschlagnahmt'):format(c.name, money(seized)),
            { company = id, seized = seized, fine = fine }, 'economy')
        local os_ = srcOf(c.owner_cid)
        if os_ then RM.Notify(os_, ('Die Firma "%s" wurde bei einer Pruefung eingefroren.'):format(c.name), 'error', 10000) end
        audit(src, 'audit_hit', { company = id, seized = seized, fine = fine }, 2)
        return true, { found = true, name = c.name, seized = seized, fine = fine, data = openData(src) }
    end)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Exporte, Lebenszyklus
---------------------------------------------------------------------------
exports('GetCompany', function(cid)
    local c = type(cid) == 'string' and companyOf(cid) or nil
    if not c then return nil end
    return { id = c.id, name = c.name, city = c.city, front = c.front, status = c.status }
end)

AddEventHandler('playerDropped', function()
    local job = LD.Busy[source]
    if job then job.cancelled = true end
end)

CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_laundering startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_laundering startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_laundering.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    for _, item in ipairs({ C.Wash.Item, C.Company.CharterItem }) do
        if not RM.SafeExport('rm_core_bridge', 'ItemExists', false, item) then RM.Log('WARN', 'rm_laundering: Gegenstand %s fehlt.', item) end
    end
    LD.Ready = true
    RM.Log('INFO', 'rm_laundering bereit (%d Register, %d Kontore).', RM.TableSize(C.Registry), RM.TableSize(C.Offices))
    while true do
        Wait(C.TickSeconds * 1000)
        local ok, err = pcall(settle)
        if not ok then RM.Log('ERROR', 'rm_laundering Auszahlung: %s', tostring(err)) end
    end
end)
