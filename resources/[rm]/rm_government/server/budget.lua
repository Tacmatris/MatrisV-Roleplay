--[[
    rm_government :: server/budget.lua
    Haushalt: Stadtkassen einsehen (gov.treasury_view), Zuweisung an Dienststellen-Kassen (gov.treasury_withdraw, meist mit
    Gegenzeichnung) und Subventionen an Betriebe oder Buergerkonten (economy.subsidy). Jede Bewegung steht im Amtsblatt.
    Geld wird nur umgebucht (Stadtkasse -> Job-Kasse/Konto); scheitert die Gutschrift, wird die Kasse zurueckgebucht.
]]

local G = Gov
local C = Config
local BU = C.Budget

local function jobLabel(jobKey)
    local jobs = RM.SafeExport('rm_job_creator', 'GetJobs', {}) or {}
    return jobs[jobKey] and jobs[jobKey].label or nil
end

G.OverviewParts.budget = function(src, _, _, office)
    if not G.Has(src, 'gov.treasury_view', {}) then return nil end
    local cities = RM.SafeExport('rm_core_bridge', 'GetCities', {}) or {}
    local list = {}
    for _, c in ipairs(office.cities) do
        list[#list + 1] = { city = c, label = (cities[c] or {}).label or c, balance = (cities[c] or {}).balance or 0 }
    end
    local jobs = {}
    for key, j in pairs(RM.SafeExport('rm_job_creator', 'GetJobs', {}) or {}) do
        if j.active ~= false then jobs[#jobs + 1] = { key = key, label = j.label } end
    end
    table.sort(jobs, function(a, b) return a.label < b.label end)
    return { cities = list, jobs = jobs, min = BU.MinAllocation }
end

G.Callback('ledger', function(src, city)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    city = G.ValidCity(city)
    if not city or not G.Manages(office, city) then return false, 'not_responsible' end
    if not G.Has(src, 'gov.treasury_view', {}) then return false, 'no_capability' end
    local rows = MySQL.query.await([[SELECT delta, balance_after, reason, resource, UNIX_TIMESTAMP(created_at) AS at
        FROM rm_treasury_ledger WHERE city = ? ORDER BY id DESC LIMIT ?]], { city, BU.LedgerRows }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        out[#out + 1] = { delta = G.Int(r.delta), balance = G.Int(r.balance_after), reason = r.reason, resource = r.resource, at = G.Int(r.at) }
    end
    local sums = MySQL.single.await([[SELECT COALESCE(SUM(GREATEST(delta, 0)), 0) AS income, COALESCE(SUM(LEAST(delta, 0)), 0) AS spend
        FROM rm_treasury_ledger WHERE city = ? AND created_at >= NOW() - INTERVAL 7 DAY]], { city }) or {}
    return true, { city = city, rows = out, income7 = G.Int(sums.income), spend7 = -G.Int(sums.spend), balance = RM.SafeExport('rm_core_bridge', 'GetCityTreasury', 0, city) }
end, { rate = 5, window = 10000 })

--- Umbuchung Stadtkasse -> Ziel. target = { kind = 'job', key } | { kind = 'account', number }
local function transfer(src, city, target, amount, reason, what)
    local okR, whyR = RM.SafeExport('rm_core_bridge', 'RemoveCityTreasury', false, city, amount, ('%s:%s'):format(what, reason):sub(1, 128), src)
    if not okR then return false, whyR == 'insufficient_funds' and 'treasury_insufficient' or (whyR or 'treasury_error') end
    local okT, whyT
    if target.kind == 'job' then
        okT, whyT = RM.SafeExport('rm_job_creator', 'AddJobFunds', false, target.key, amount, ('%s %s: %s'):format(what, G.CityLabel(city), reason))
    else
        okT, whyT = RM.SafeExport('rm_banking', 'DepositToNumber', false, target.number, amount, ('%s %s: %s'):format(what, G.CityLabel(city), reason))
    end
    if not okT then
        RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city, amount, 'refund:' .. what, src)
        return false, whyT or 'target_failed'
    end
    return true
end

local function validTarget(kind, value)
    if kind == 'job' then
        local key = RM.V.Key(value, 64)
        if not key or not jobLabel(key) then return nil, 'unknown_job' end
        return { kind = 'job', key = key, label = jobLabel(key) }
    elseif kind == 'account' then
        if not RM.IsStarted('rm_banking') then return nil, 'banking_unavailable' end
        local acc = RM.SafeExport('rm_banking', 'GetAccountInfo', nil, value)
        if not acc then return nil, 'account_not_found' end
        return { kind = 'account', number = acc.number, label = acc.label }
    end
    return nil, 'invalid_input'
end

local function execute(src, d)
    local ok, why = transfer(src, d.city, d.target, d.amount, d.reason, d.what)
    if not ok then return false, why end
    G.Audit(src, d.what, { city = d.city, target = d.target, amount = d.amount, reason = d.reason }, 2)
    G.Gazette(d.city, 'budget', d.what == 'allocation' and 'Haushaltszuweisung' or 'Subvention',
        ('%s: %s an %s. Zweck: %s'):format(G.CityLabel(d.city), G.Money(d.amount), d.target.label or '?', d.reason), G.Name(src))
    return true
end

G.SignoffHandlers.budget = function(s, rsrc, token)
    local d = s.data
    local office = C.Offices[d.office]
    if not office or G.OfficeAt(rsrc) ~= d.office then return false, 'not_at_office' end
    local cap = d.what == 'allocation' and 'gov.treasury_withdraw' or 'economy.subsidy'
    local ok, why = G.Use(rsrc, cap, { amount = d.amount, coords = office.coords, signoffToken = token })
    if not ok then return false, why end
    return execute(rsrc, d)
end

--- what = 'allocation' (an Dienststelle, gov.treasury_withdraw) | 'subsidy' (Betrieb/Konto, economy.subsidy)
G.Callback('budgetMove', function(src, what, city, targetKind, targetValue, amount, reason)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    if what ~= 'allocation' and what ~= 'subsidy' then return false, 'invalid_input' end
    if what == 'allocation' and targetKind ~= 'job' then return false, 'invalid_input' end
    city = G.ValidCity(city)
    if not city or not G.Manages(office, city) then return false, 'not_responsible' end
    amount = RM.V.Int(amount, BU.MinAllocation, 100000000)
    if not amount then return false, 'invalid_amount' end
    reason = RM.V.Text(reason, BU.ReasonMax)
    if not reason or #reason < 4 then return false, 'reason_required' end
    local target, terr = validTarget(targetKind, targetValue)
    if not target then return false, terr end
    if (RM.SafeExport('rm_core_bridge', 'GetCityTreasury', 0, city) or 0) < amount then return false, 'treasury_insufficient' end
    local cap = what == 'allocation' and 'gov.treasury_withdraw' or 'economy.subsidy'
    local d = { office = officeId, city = city, target = target, amount = amount, reason = reason, what = what }
    local ok, err = G.UseOrSignoff(src, cap, { amount = amount, coords = office.coords }, 'budget', d,
        ('%s %s: %s an %s (%s)'):format(what == 'allocation' and 'Zuweisung' or 'Subvention', G.CityLabel(city), G.Money(amount), target.label or '?', reason))
    if not ok then return false, err end
    local okE, whyE = execute(src, d)
    if not okE then return false, whyE end
    return true, G.Overview(src, officeId)
end, { rate = 3, window = 10000 })
