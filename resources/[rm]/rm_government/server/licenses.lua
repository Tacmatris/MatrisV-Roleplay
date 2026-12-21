--[[
    rm_government :: server/licenses.lua
    Gewerbescheine: Antrag (Gebuehr) -> Erteilung (Stadtschreiber gov.issue_license oder Schalter bei einfachen Arten)
    -> Dokument (signiert, pruefbar) -> woechentliche Gewerbesteuer (als Steuerschuld) -> Verlaengerung / Entzug.
    Schutz: Gebuehr wird bei Ablehnung/Rueckzug erstattet (Treuhand), Status-Wechsel nur bedingt (WHERE status = ...),
    kein Selbst-Erteilen (gleicher Charakter oder gleiche Lizenz), Entzug macht das Dokument ungueltig.
]]

local G = Gov
local C = Config
local GL = GovLogic
local LC = C.Licenses

local function norm(r)
    if not r then return nil end
    for _, k in ipairs({ 'id', 'fee_paid', 'valid_until', 'next_tax_at', 'created_at', 'decided_at' }) do r[k] = G.Int(r[k]) end
    return r
end

local function getLic(id)
    id = math.tointeger(tonumber(id))
    if not id then return nil end
    return norm(MySQL.single.await('SELECT * FROM rm_gov_licenses WHERE id = ?', { id }))
end

local function publicLic(l, now)
    local t = LC.Types[l.type] or {}
    return {
        id = l.id, type = l.type, typeLabel = t.label or l.type, city = l.city, cityLabel = G.CityLabel(l.city), name = l.business_name,
        holder = l.holder, status = GL.LicenseState(l.status, l.valid_until, now or os.time()), validUntil = l.valid_until,
        serial = l.serial, note = l.note, weekly = t.weekly or 0, fee = t.fee or 0, created = l.created_at,
    }
end

--- Dokument ausstellen (Inhaber muss online sein); alter Schein wird widerrufen
local function issueDoc(holderSrc, l)
    local t = LC.Types[l.type] or {}
    local ok, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, holderSrc, LC.Item, {
        type = LC.Type, holder_cid = l.cid, holder = l.holder, issuer_cid = l.issued_by, issuer = G.CityLabel(l.city),
        issuer_job = 'mayor_office', valid_days = math.max(1, (l.valid_until - os.time()) // 86400),
        data = { license = l.id, kind = l.type, city = l.city, name = l.business_name },
    }, {
        label = ('Gewerbeschein: %s'):format(t.label or l.type),
        description = ('"%s" in %s, Inhaber %s. Gueltig bis %s.'):format(l.business_name, G.CityLabel(l.city), l.holder, os.date('%d.%m.%Y', l.valid_until)),
    })
    if not ok then return nil, serial end
    if l.serial ~= '' and l.serial ~= serial then
        RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, l.serial, 'license_reissued', holderSrc)
    end
    MySQL.update.await('UPDATE rm_gov_licenses SET serial = ? WHERE id = ?', { serial, l.id })
    l.serial = serial
    return serial
end

--- Erteilen. clerkSrc = nil -> Schalter. Rueckgabe: true | false, Grund
local function grant(l, clerkSrc, note)
    return RM.WithLock('gov:lic:' .. l.id, function()
        local cur = getLic(l.id)
        if not cur or cur.status ~= 'pending' then return false, 'license_not_pending' end
        if clerkSrc then
            if G.Cid(clerkSrc) == cur.cid then return false, 'self_approval' end
            local lic = G.License(clerkSrc)
            if lic and cur.license ~= '' and lic == cur.license then return false, 'self_approval' end
        end
        local now = os.time()
        local until_ = now + LC.ValidDays * 86400
        local by = clerkSrc and G.Cid(clerkSrc) or 'SCHALTER'
        local n = MySQL.update.await([[UPDATE rm_gov_licenses SET status = 'active', issued_by = ?, note = ?, valid_until = ?, next_tax_at = ?, decided_at = ?
            WHERE id = ? AND status = 'pending']], { by, RM.V.Text(note, 128) or '', until_, now + 7 * 86400, now, cur.id })
        if n ~= 1 then return false, 'license_not_pending' end
        -- Gebuehr aus der Treuhand in die Stadtkasse
        if cur.fee_paid > 0 then
            RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, cur.city, cur.fee_paid, 'license_fee:' .. cur.id, clerkSrc)
        end
        cur.status, cur.issued_by, cur.valid_until = 'active', by, until_
        local hs = G.SrcOf(cur.cid)
        if hs then
            local serial = issueDoc(hs, cur)
            RM.Notify(hs, serial and ('Gewerbeschein "%s" erteilt.'):format(cur.business_name)
                or 'Gewerbeschein erteilt - bitte in der Amtsstube abholen (Tasche voll?).', serial and 'success' or 'warning', 8000)
        end
        local t = LC.Types[cur.type] or {}
        G.Audit(clerkSrc or hs, 'license_granted', { id = cur.id, cid = cur.cid, type = cur.type, city = cur.city, by = by }, 1)
        G.Gazette(cur.city, 'license', ('Gewerbe angemeldet: %s'):format(cur.business_name),
            ('%s (%s) betreibt ab sofort "%s" in %s.'):format(cur.holder, t.label or cur.type, cur.business_name, G.CityLabel(cur.city)), 'Gewerbeamt')
        return true
    end)
end

local function refundFee(l, why)
    if l.fee_paid <= 0 then return end
    local ok = RM.SafeExport('rm_banking', 'Deposit', false, l.cid, l.fee_paid, 'Erstattung Gewerbeantrag ' .. l.id)
    if not ok then
        local s = G.SrcOf(l.cid)
        if s then ok = RM.Bridge.AddMoney(s, l.fee_paid, 'cash', 'gov_license_refund:' .. l.id) end
    end
    if not ok then
        ok = RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, l.cid, l.fee_paid, 'cash', 'gov_license_refund:' .. l.id)
    end
    if not ok then RM.Log('ERROR', 'Gewerbeantrag %d: Erstattung von %s fehlgeschlagen (%s)', l.id, G.Money(l.fee_paid), tostring(why)) end
end

---------------------------------------------------------------------------
-- Uebersicht
---------------------------------------------------------------------------
G.OverviewParts.licenses = function(src, cid, officeId, office)
    local now = os.time()
    local mine = {}
    for _, r in ipairs(MySQL.query.await([[SELECT * FROM rm_gov_licenses WHERE cid = ? AND (status IN ('pending','active') OR decided_at > ?)
        ORDER BY id DESC LIMIT 12]], { cid, now - 14 * 86400 }) or {}) do
        local l = norm(r)
        -- Schein fehlt (z. B. Tasche war voll) -> beim Besuch ausstellen
        if l.status == 'active' and l.serial == '' and l.valid_until > now and G.Manages(office, l.city) then issueDoc(src, l) end
        mine[#mine + 1] = publicLic(l, now)
    end
    local types = {}
    for key, t in pairs(LC.Types) do
        types[#types + 1] = { key = key, label = t.label, fee = t.fee, weekly = t.weekly, npc = t.npc == true }
    end
    table.sort(types, function(a, b) return a.fee < b.fee end)
    return { mine = mine, types = types, validDays = LC.ValidDays, clerkOnDuty = G.ClerkOnDuty(office, src) }
end

--- Stadtschreiber (gov.issue_license) im Dienst und in der Naehe dieser Amtsstube?
function G.ClerkOnDuty(office, exclude)
    for _, id in ipairs(GetPlayers()) do
        local s = tonumber(id)
        if s ~= exclude and RM.IsNear(s, office.coords, 25.0) and G.Has(s, 'gov.issue_license', { coords = office.coords }) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Antrag
---------------------------------------------------------------------------
G.Callback('licenseApply', function(src, kind, city, name)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    local t = LC.Types[kind]
    if not t then return false, 'unknown_license' end
    city = G.ValidCity(city)
    if not city or city == 'state' or not G.Manages(office, city) then return false, 'not_responsible' end
    name = GL.CleanName(name, LC.NameMax)
    if not name then return false, 'invalid_name' end
    local cid = G.Cid(src)
    local debt = G.OpenDebtTotal and G.OpenDebtTotal(cid, true) or 0
    if debt > 0 then return false, 'tax_debt_open' end
    local id, err = RM.WithLock('gov:licapply:' .. cid, function()
        local c = MySQL.single.await([[SELECT SUM(status = 'active' AND valid_until > ?) AS act, SUM(status = 'pending') AS pend,
            SUM(status IN ('pending','active') AND type = ? AND city = ?) AS same FROM rm_gov_licenses WHERE cid = ?]], { os.time(), kind, city, cid }) or {}
        if G.Int(c.act) >= LC.MaxPerChar then return nil, 'license_limit' end
        if G.Int(c.pend) >= LC.MaxPending then return nil, 'license_pending' end
        if G.Int(c.same) > 0 then return nil, 'license_exists' end
        local okP, payWhy = G.Pay(src, t.fee, 'gov_license_fee:' .. kind)
        if not okP then return nil, payWhy == 'insufficient_funds' and 'insufficient_funds' or payWhy end
        local newId = MySQL.insert.await([[INSERT INTO rm_gov_licenses (cid, holder, license, city, type, business_name, fee_paid, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)]], { cid, G.Name(src):sub(1, 64), G.License(src) or '', city, kind, name, t.fee, os.time() })
        if not newId then
            refundFee({ id = 0, cid = cid, fee_paid = t.fee }, 'db_error')
            return nil, 'db_error'
        end
        return newId
    end)
    if not id then return false, err or 'db_error' end
    G.Audit(src, 'license_applied', { id = id, type = kind, city = city, name = name, fee = t.fee })
    if t.npc and not G.ClerkOnDuty(office, src) then
        local l = getLic(id)
        local ok, res = grant(l, nil, 'Schalter')
        if ok then return true, G.Overview(src, officeId), 'granted' end
        RM.Log('INFO', 'Gewerbeantrag %d: Schalter-Erteilung nicht moeglich (%s)', id, tostring(res))
    end
    for _, pid in ipairs(GetPlayers()) do
        local s = tonumber(pid)
        if s ~= src and G.Has(s, 'gov.issue_license', {}) then
            RM.Notify(s, ('Neuer Gewerbeantrag Nr. %d: %s (%s) in %s.'):format(id, name, t.label, G.CityLabel(city)), 'info', 8000)
        end
    end
    return true, G.Overview(src, officeId), 'pending'
end, { rate = 3, window = 10000 })

G.Callback('licenseCancel', function(src, id)
    local officeId, _, why = G.RequireOffice(src)
    if not officeId then return false, why end
    local l = getLic(id)
    if not l or l.cid ~= G.Cid(src) then return false, 'license_not_found' end
    local ok, err = RM.WithLock('gov:lic:' .. l.id, function()
        local n = MySQL.update.await("UPDATE rm_gov_licenses SET status = 'cancelled', decided_at = ? WHERE id = ? AND status = 'pending'", { os.time(), l.id })
        if n ~= 1 then return false, 'license_not_pending' end
        refundFee(l, 'cancelled')
        return true
    end)
    if not ok then return false, err end
    return true, G.Overview(src, officeId)
end, { rate = 3, window = 10000 })

--- Verlaengern: halbe Antragsgebuehr, nur ohne offene Steuerschuld
G.Callback('licenseRenew', function(src, id)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    local l = getLic(id)
    local cid = G.Cid(src)
    if not l or l.cid ~= cid then return false, 'license_not_found' end
    if l.status ~= 'active' then return false, 'license_not_active' end
    if not G.Manages(office, l.city) then return false, 'not_responsible' end
    if (G.OpenDebtTotal and G.OpenDebtTotal(cid, true) or 0) > 0 then return false, 'tax_debt_open' end
    local t = LC.Types[l.type] or { fee = 0 }
    local now = os.time()
    if l.valid_until - now > 7 * 86400 then return false, 'renew_too_early' end
    local fee = t.fee // 2
    local ok, err = RM.WithLock('gov:lic:' .. l.id, function()
        if fee > 0 then
            local okP, payWhy = G.Pay(src, fee, 'gov_license_renew:' .. l.id)
            if not okP then return false, payWhy end
        end
        local base = math.max(now, l.valid_until)
        local n = MySQL.update.await("UPDATE rm_gov_licenses SET valid_until = ? WHERE id = ? AND status = 'active'", { base + LC.ValidDays * 86400, l.id })
        if n ~= 1 then
            if fee > 0 then refundFee({ id = l.id, cid = cid, fee_paid = fee }, 'renew_failed') end
            return false, 'license_not_active'
        end
        if fee > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, l.city, fee, 'license_renew:' .. l.id, src) end
        l.valid_until = base + LC.ValidDays * 86400
        issueDoc(src, l)
        return true
    end)
    if not ok then return false, err end
    G.Audit(src, 'license_renewed', { id = l.id, fee = fee })
    return true, G.Overview(src, officeId)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Stadtschreiber / Buergermeister
---------------------------------------------------------------------------
G.Callback('licenseQueue', function(src)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    local canIssue = G.Has(src, 'gov.issue_license', { coords = office.coords })
    local canRevoke = G.Has(src, 'gov.revoke_license', { coords = office.coords })
    if not canIssue and not canRevoke then return false, 'no_capability' end
    local marks, params = {}, {}
    for _, c in ipairs(office.cities) do marks[#marks + 1] = '?' params[#params + 1] = c end
    local rows = MySQL.query.await(('SELECT * FROM rm_gov_licenses WHERE city IN (%s) AND status IN (\'pending\',\'active\') ORDER BY FIELD(status, \'pending\', \'active\'), id DESC LIMIT 80')
        :format(table.concat(marks, ',')), params) or {}
    local now = os.time()
    local out = {}
    for _, r in ipairs(rows) do
        local p = publicLic(norm(r), now)
        p.online = G.SrcOf(r.cid) ~= nil
        out[#out + 1] = p
    end
    return true, { list = out, canIssue = canIssue == true, canRevoke = canRevoke == true }
end, { rate = 6, window = 10000 })

G.Callback('licenseDecide', function(src, id, approve, note)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    local l = getLic(id)
    if not l or l.status ~= 'pending' then return false, 'license_not_pending' end
    if not G.Manages(office, l.city) then return false, 'not_responsible' end
    if G.Cid(src) == l.cid then return false, 'self_approval' end
    note = RM.V.Text(note, 120) or ''
    local ok, err = G.Use(src, 'gov.issue_license', { coords = office.coords })
    if not ok then return false, err end
    if approve == true then
        local okG, whyG = grant(l, src, note)
        if not okG then return false, whyG end
    else
        local okR, whyR = RM.WithLock('gov:lic:' .. l.id, function()
            local n = MySQL.update.await("UPDATE rm_gov_licenses SET status = 'rejected', note = ?, issued_by = ?, decided_at = ? WHERE id = ? AND status = 'pending'",
                { note, G.Cid(src), os.time(), l.id })
            if n ~= 1 then return false, 'license_not_pending' end
            refundFee(l, 'rejected')
            return true
        end)
        if not okR then return false, whyR end
        G.Audit(src, 'license_rejected', { id = l.id, cid = l.cid, note = note })
        local hs = G.SrcOf(l.cid)
        if hs then RM.Notify(hs, ('Gewerbeantrag "%s" abgelehnt%s Gebuehr erstattet.'):format(l.business_name, note ~= '' and (': ' .. note .. '.') or '.'), 'warning', 8000) end
    end
    return true
end, { rate = 5, window = 10000 })

G.Callback('licenseRevoke', function(src, id, reason)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    reason = RM.V.Text(reason, 120)
    if not reason or #reason < 4 then return false, 'reason_required' end
    local l = getLic(id)
    if not l or l.status ~= 'active' then return false, 'license_not_active' end
    if not G.Manages(office, l.city) then return false, 'not_responsible' end
    if G.Cid(src) == l.cid then return false, 'self_approval' end
    local ok, err = G.Use(src, 'gov.revoke_license', { coords = office.coords })
    if not ok then return false, err end
    local n = MySQL.update.await("UPDATE rm_gov_licenses SET status = 'revoked', note = ?, decided_at = ? WHERE id = ? AND status = 'active'",
        { reason, os.time(), l.id })
    if n ~= 1 then return false, 'license_not_active' end
    if l.serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, l.serial, 'license_revoked', src) end
    G.Audit(src, 'license_revoked', { id = l.id, cid = l.cid, reason = reason }, 2)
    G.Gazette(l.city, 'license', ('Gewerbe entzogen: %s'):format(l.business_name), ('Der Gewerbeschein von %s fuer "%s" ist entzogen. Grund: %s')
        :format(l.holder, l.business_name, reason), G.Name(src))
    local hs = G.SrcOf(l.cid)
    if hs then RM.Notify(hs, ('Dein Gewerbeschein "%s" wurde entzogen: %s'):format(l.business_name, reason), 'error', 10000) end
    TriggerEvent('rm_government:licenseRevoked', l.id, l.cid, l.type, l.city)
    return true
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Takt: Ablauf und woechentliche Gewerbesteuer
---------------------------------------------------------------------------
G.On('tick', function(now)
    if not G.Due('license_tick', 600, now) then return end
    local expired = MySQL.query.await("SELECT id, cid, serial, business_name FROM rm_gov_licenses WHERE status = 'active' AND valid_until < ? LIMIT 100", { now }) or {}
    for _, r in ipairs(expired) do
        local n = MySQL.update.await("UPDATE rm_gov_licenses SET status = 'expired' WHERE id = ? AND status = 'active'", { r.id })
        if n == 1 then
            local hs = G.SrcOf(r.cid)
            if hs then RM.Notify(hs, ('Dein Gewerbeschein "%s" ist abgelaufen.'):format(r.business_name), 'warning', 8000) end
        end
    end
    local due = MySQL.query.await("SELECT * FROM rm_gov_licenses WHERE status = 'active' AND next_tax_at > 0 AND next_tax_at <= ? LIMIT 100", { now }) or {}
    for _, r in ipairs(due) do
        local l = norm(r)
        local t = LC.Types[l.type]
        local n = MySQL.update.await("UPDATE rm_gov_licenses SET next_tax_at = ? WHERE id = ? AND next_tax_at = ?", { l.next_tax_at + 7 * 86400, l.id, l.next_tax_at })
        if n == 1 and t and t.weekly > 0 and G.AddDebt then
            G.AddDebt(l.cid, l.city, 'business', t.weekly, ('Gewerbesteuer "%s"'):format(l.business_name), C.Debts.DueDays, 'license:' .. l.id, 'SYSTEM')
        end
    end
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- Hat der Charakter einen gueltigen Gewerbeschein? kind/city optional (nil = beliebig)
exports('HasBusinessLicense', function(cid, kind, city)
    if not G.ValidCid(cid) or not G.Ready then return false end
    local sql = "SELECT 1 FROM rm_gov_licenses WHERE cid = ? AND status = 'active' AND valid_until > ?"
    local params = { cid, os.time() }
    if kind then sql = sql .. ' AND type = ?' params[#params + 1] = tostring(kind) end
    if city then sql = sql .. ' AND city = ?' params[#params + 1] = tostring(city) end
    return MySQL.scalar.await(sql .. ' LIMIT 1', params) ~= nil
end)

exports('GetBusinessLicenses', function(cid)
    if not G.ValidCid(cid) or not G.Ready then return {} end
    local out = {}
    local now = os.time()
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_gov_licenses WHERE cid = ? AND status = 'active' AND valid_until > ?", { cid, now }) or {}) do
        out[#out + 1] = publicLic(norm(r), now)
    end
    return out
end)
