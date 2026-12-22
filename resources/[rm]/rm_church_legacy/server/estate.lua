--[[
    rm_church_legacy :: server/estate.lua
    Todeserklaerung (Arzt mit medical.death_certificate + erfasster Todesfall + Zustimmung des Spielers, oder Admin),
    Sperren (Konto eingefroren, Depot gesperrt, Ehe verwitwet, Aemter beendet), Nachlass-Eroeffnung (Notar oder automatisch):
    Konto nach Anteilen, Depot an den Depot-Erben, Haeuser an den Haus-Erben (sonst naechster Erbe).

    Anti-Dupe: Statuswechsel declared -> executing -> executed nur bedingt; Fortschritt je Schritt (progress) wird VOR und NACH
    jeder Buchung gespeichert, damit ein Abbruch nie doppelt auszahlt. Inventar und Bargeld am Koerper werden nicht vererbt
    (bleiben beim verstorbenen Charakter), daher kein Doppel-Bestand.
]]

local G = Legacy
local C = Config
local L = LegacyLogic

local function archive(city, title, body, ref)
    if RM.IsStarted('rm_archives') then
        RM.SafeExport('rm_archives', 'AddRecord', false, { category = 'record', city = city or 'state', title = title, body = body, author = 'Kirchenbuch', ref = ref })
    end
end
G.Archive = archive

local function loadProgress(r) return RM.JsonDecode(r.progress or '', nil) or {} end
local function saveProgress(cid, p) MySQL.update.await('UPDATE rm_legacy_deaths SET progress = ? WHERE cid = ?', { RM.JsonEncode(p), cid }) end

local function bankAccount(cid)
    return RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'GetAccount', nil, cid) or nil
end

---------------------------------------------------------------------------
-- Todeserklaerung
---------------------------------------------------------------------------
--- Rueckgabe: true, serial|nil | false, Grund
function G.Declare(cid, name, byCid, byName, cause, issuerSrc, city)
    return RM.WithLock('legacy:death:' .. cid, function()
        local row = MySQL.single.await('SELECT status FROM rm_legacy_deaths WHERE cid = ?', { cid })
        if row and row.status ~= 'revoked' then return false, 'already_deceased' end
        local now = G.Now()
        local t = MySQL.single.await("SELECT id FROM rm_legacy_testaments WHERE cid = ? AND status = 'valid' ORDER BY id DESC LIMIT 1", { cid })
        local m = G.ActiveMarriage(cid)
        local spouse = m and (m.a_cid == cid and m.b_cid or m.a_cid) or ''
        local progress = { marriage = m and L.Int(m.id) or nil, city = city or 'state' }
        local n
        if row then
            n = MySQL.update.await([[UPDATE rm_legacy_deaths SET name = ?, status = 'declared', declared_at = ?, declared_by = ?, declared_name = ?, cause = ?,
                testament_id = ?, spouse_cid = ?, serial = '', executed_at = 0, executed_by = '', progress = ?, buried = 0 WHERE cid = ? AND status = 'revoked']],
                { name:sub(1, 64), now, byCid or '', (byName or ''):sub(1, 64), (cause or ''):sub(1, 120), t and t.id or 0, spouse, RM.JsonEncode(progress), cid })
        else
            n = MySQL.update.await([[INSERT IGNORE INTO rm_legacy_deaths (cid, name, status, declared_at, declared_by, declared_name, cause, testament_id, spouse_cid, progress)
                VALUES (?, ?, 'declared', ?, ?, ?, ?, ?, ?, ?)]], { cid, name:sub(1, 64), now, byCid or '', (byName or ''):sub(1, 64), (cause or ''):sub(1, 120), t and t.id or 0, spouse, RM.JsonEncode(progress) })
        end
        if (n or 0) ~= 1 then return false, 'already_deceased' end
        -- Sperren
        G.Depot(cid)
        MySQL.update.await('UPDATE rm_legacy_depots SET locked = 1, version = version + 1 WHERE cid = ?', { cid })
        local acc = bankAccount(cid)
        if acc and acc.number then RM.SafeExport('rm_banking', 'FreezeAccount', false, acc.number, true, 'Nachlass') end
        if m then MySQL.update.await("UPDATE rm_legacy_marriages SET status = 'widowed', ended_at = ? WHERE id = ? AND status = 'married'", { now, m.id }) end
        local jobs = MySQL.query.await('SELECT job_key FROM rm_job_members WHERE cid = ?', { cid }) or {}
        for _, j in ipairs(jobs) do RM.SafeExport('rm_job_creator', 'RemoveMember', false, cid, j.job_key, 'deceased') end
        -- Sterbeurkunde an den feststellenden Arzt (zur Weitergabe an die Familie)
        local serial
        if issuerSrc then
            local okDoc, s = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, issuerSrc, C.Death.CertificateItem, {
                type = 'death_certificate', holder_cid = cid, holder = name, issuer_cid = byCid, issuer = byName, issuer_job = 'medical',
                data = { cause = cause, declared = now },
            }, { label = ('Sterbeurkunde: %s'):format(name), description = ('Verstorben am %s. Festgestellt von %s.'):format(os.date('%d.%m.%Y', now), byName or 'Amt') })
            if okDoc and s then serial = s MySQL.update.await('UPDATE rm_legacy_deaths SET serial = ? WHERE cid = ?', { s, cid }) end
        end
        G.Gazette(city or 'state', ('Todesanzeige: %s'):format(name), ('Wir nehmen Abschied von %s. %s'):format(name, cause and cause ~= '' and ('Todesursache: ' .. cause .. '.') or ''))
        archive(city, ('Sterbefall: %s'):format(name), ('%s wurde am %s fuer verstorben erklaert (festgestellt von %s). Testament: %s. Ehepartner: %s.'):format(
            name, os.date('%d.%m.%Y', now), byName or 'Amt', t and ('Nr. ' .. t.id) or 'keines', spouse ~= '' and 'ja' or 'nein'), 'death:' .. cid)
        G.Audit(nil, 'death_declared', { cid = cid, by = byCid, testament = t and t.id, jobs = #jobs }, 2)
        local live = G.SrcOf(cid)
        if live then RM.Notify(live, 'Euer Charakter wurde fuer verstorben erklaert. Der Nachlass wird eroeffnet.', 'error', 12000) end
        if G.SyncGraves then G.SyncGraves() end
        return true, serial
    end)
end

--- Arzt: Charaktertod feststellen (Zielperson anwesend, Todesfall erfasst, Spieler stimmt zu)
G.Callback('xDeclare', function(src, target)
    local ok, why = G.Has(src, C.Death.Cap)
    if not ok then return false, why or 'no_capability' end
    local tSrc, tCid, tName = G.Nearby(src, target)
    if not tSrc then return false, 'target_not_present' end
    if G.IsDeceased(tCid) then return false, 'already_deceased' end
    local death = RM.IsStarted('rm_doctor') and RM.SafeExport('rm_doctor', 'GetLastDeath', nil, tCid, C.Death.RecentMinutes) or nil
    if not death then return false, 'no_recorded_death' end
    if C.Death.RequireOwnerConsent and not G.Ask(tSrc, 'Charaktertod', ('%s endgueltig fuer verstorben erklaeren? Das kann nur ein Admin rueckgaengig machen.'):format(tName)) then
        return false, 'declined'
    end
    local okU, whyU = G.Use(src, C.Death.Cap)
    if not okU then return false, whyU or 'no_capability' end
    local city = 'state'
    for _, d in ipairs(C.Desks) do if RM.IsNear(src, d.coords, 400.0) then city = d.city break end end
    local okD, res = G.Declare(tCid, tName, G.Cid(src), G.Name(src), death.cause or '', src, city)
    if not okD then return false, res end
    G.Audit(src, 'declare', { target = tCid, death = death.id }, 2)
    return true, { label = ('%s ist fuer verstorben erklaert. Ihr habt die Sterbeurkunde erhalten.'):format(tName) }
end, { rate = 3, window = 20000 })

--- Admin: Aufhebung vor der Nachlass-Eroeffnung
function G.RevokeDeath(cid, by)
    return RM.WithLock('legacy:death:' .. cid, function()
        local r = MySQL.single.await('SELECT * FROM rm_legacy_deaths WHERE cid = ?', { cid })
        if not r or r.status ~= 'declared' then return false, 'not_revocable' end
        local n = MySQL.update.await("UPDATE rm_legacy_deaths SET status = 'revoked' WHERE cid = ? AND status = 'declared'", { cid })
        if (n or 0) ~= 1 then return false, 'not_revocable' end
        local p = loadProgress(r)
        MySQL.update.await('UPDATE rm_legacy_depots SET locked = 0, version = version + 1 WHERE cid = ?', { cid })
        local acc = bankAccount(cid)
        if acc and acc.number then RM.SafeExport('rm_banking', 'FreezeAccount', false, acc.number, false, '') end
        if p.marriage then MySQL.update.await("UPDATE rm_legacy_marriages SET status = 'married', ended_at = 0 WHERE id = ? AND status = 'widowed'", { p.marriage }) end
        if r.serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, r.serial, 'Todeserklaerung aufgehoben', nil) end
        MySQL.update.await('DELETE FROM rm_legacy_graves WHERE cid = ?', { cid })
        G.Audit(nil, 'death_revoked', { cid = cid, by = by }, 2)
        if G.SyncGraves then G.SyncGraves() end
        return true
    end)
end

---------------------------------------------------------------------------
-- Nachlass
---------------------------------------------------------------------------
local function beneficiaries(r)
    local testament
    if L.Int(r.testament_id) > 0 then
        local t = MySQL.single.await("SELECT * FROM rm_legacy_testaments WHERE id = ? AND status IN ('valid','executed')", { r.testament_id })
        if t then testament = { heirs = RM.JsonDecode(t.heirs, {}) or {}, box_heir = t.box_heir, house_heir = t.house_heir } end
    end
    local spouse
    if r.spouse_cid ~= '' then
        local m = MySQL.single.await('SELECT a_cid, a_name, b_cid, b_name FROM rm_legacy_marriages WHERE (a_cid = ? AND b_cid = ?) OR (a_cid = ? AND b_cid = ?) ORDER BY id DESC LIMIT 1',
            { r.cid, r.spouse_cid, r.spouse_cid, r.cid })
        spouse = { cid = r.spouse_cid, name = m and (m.a_cid == r.cid and m.b_name or m.a_name) or 'Ehepartner' }
    end
    return L.Beneficiaries(testament, spouse, function(cid) return G.IsDeceased(cid) end)
end

local function nameOf(b, cid)
    for _, h in ipairs(b.heirs) do if h.cid == cid then return h.name end end
    return cid
end

local function stepBank(r, b, p)
    if p.bank and p.bank.done then return end
    local acc = bankAccount(r.cid)
    if not p.bank then
        local amount = acc and math.max(0, L.Int(acc.balance)) or 0
        p.bank = { amount = amount, charged = amount == 0, paid = {} }
        saveProgress(r.cid, p)
    end
    if not p.bank.charged then
        local ok, why = RM.SafeExport('rm_banking', 'Charge', false, r.cid, p.bank.amount, 'Nachlass ' .. r.name, true)
        if not ok then
            -- Schon belastet (Abbruch nach der Buchung)? Dann ist der Saldo kleiner als der Betrag.
            local now = bankAccount(r.cid)
            if why ~= 'insufficient_funds' or (now and L.Int(now.balance) >= p.bank.amount) then error('Nachlass-Belastung fehlgeschlagen: ' .. tostring(why)) end
        end
        p.bank.charged = true
        saveProgress(r.cid, p)
    end
    local amount = p.bank.amount
    if amount > 0 then
        if b.intestate then
            if not p.bank.paid.city then
                p.bank.paid.city = true
                saveProgress(r.cid, p)
                G.Treasury(C.Estate.IntestateCity, amount, 'estate_intestate')
            end
        else
            local parts = L.Split(amount, b.heirs)
            for i, h in ipairs(b.heirs) do
                if not p.bank.paid[h.cid] and parts[i] > 0 then
                    p.bank.paid[h.cid] = parts[i]
                    saveProgress(r.cid, p)
                    G.PayOffline(h.cid, parts[i], ('Erbe von %s'):format(r.name))
                    local live = G.SrcOf(h.cid)
                    if live then RM.Notify(live, ('Aus dem Nachlass von %s: %s'):format(r.name, G.Money(parts[i])), 'success', 10000) end
                end
            end
        end
    end
    p.bank.done = true
    saveProgress(r.cid, p)
end

local function stepDepot(r, b, p)
    if p.depot then return end
    local dep = G.Depot(r.cid)
    local list = dep.list
    local cash = L.Int(dep.cash)
    if b.intestate or not b.box then
        local okT = MySQL.transaction.await({
            { query = "UPDATE rm_legacy_depots SET items = '[]', cash = 0, version = version + 1 WHERE cid = ? AND version = ?", values = { r.cid, dep.version } },
        })
        if not okT then error('Depot konnte nicht geleert werden') end
        if cash > 0 then G.Treasury(C.Estate.IntestateCity, cash, 'estate_intestate_depot') end
        p.depot = { to = 'city', items = #list, cash = cash }
    elseif #list > 0 or cash > 0 then
        local okT = MySQL.transaction.await({
            { query = "INSERT IGNORE INTO rm_legacy_claims (cid, source_cid, source_name, items, cash, status, created_at) VALUES (?, ?, ?, ?, ?, 'pending', ?)",
              values = { b.box, r.cid, r.name, RM.Cargo.Encode(list), cash, G.Now() } },
            { query = "UPDATE rm_legacy_depots SET items = '[]', cash = 0, version = version + 1 WHERE cid = ? AND version = ?", values = { r.cid, dep.version } },
        })
        if not okT then error('Depot-Uebergabe fehlgeschlagen') end
        p.depot = { to = b.box, items = #list, cash = cash }
        local live = G.SrcOf(b.box)
        if live then RM.Notify(live, ('Erbstuecke von %s liegen fuer Euch in der Kirche bereit.'):format(r.name), 'info', 10000) end
    else
        p.depot = { to = b.box, items = 0, cash = 0 }
    end
    saveProgress(r.cid, p)
end

local function stepHouses(r, b, p)
    if p.houses then return end
    local result = {}
    if RM.IsStarted('rm_housing') and not b.intestate then
        for _, prop in ipairs(RM.SafeExport('rm_housing', 'GetProperties', {}, r.cid) or {}) do
            if prop.role == 'owner' then
                local done
                for _, heir in ipairs(b.houses) do
                    local ok = RM.SafeExport('rm_housing', 'TransferOwner', false, prop.id, r.cid, heir, nameOf(b, heir), 'Erbe von ' .. r.name)
                    if ok then done = heir break end
                end
                result[#result + 1] = { id = prop.id, label = prop.label, to = done and nameOf(b, done) or nil }
            end
        end
    end
    p.houses = result
    saveProgress(r.cid, p)
end

--- Im Archiv hinterlegte Dokumente gehen an den Depot-Erben
local function stepArchive(r, b, p)
    if p.archive ~= nil then return end
    local n = 0
    if RM.IsStarted('rm_archives') and not b.intestate and b.box then n = L.Int(RM.SafeExport('rm_archives', 'TransferDeposits', 0, r.cid, b.box)) end
    p.archive = n
    saveProgress(r.cid, p)
end

--- Nachlass eroeffnen. Rueckgabe: true, Zusammenfassung | false, Grund
function G.Execute(cid, byCid, byName)
    return RM.WithLock('legacy:death:' .. cid, function()
        local r = MySQL.single.await('SELECT * FROM rm_legacy_deaths WHERE cid = ?', { cid })
        if not r or (r.status ~= 'declared' and r.status ~= 'executing') then return false, 'not_executable' end
        if r.status == 'declared' then
            local n = MySQL.update.await("UPDATE rm_legacy_deaths SET status = 'executing', executed_by = ? WHERE cid = ? AND status = 'declared'", { byCid or 'auto', cid })
            if (n or 0) ~= 1 then return false, 'not_executable' end
        end
        local p = loadProgress(r)
        local b = beneficiaries(r)
        local ok, err = pcall(function()
            if RM.IsStarted('rm_banking') then stepBank(r, b, p) else p.bank = p.bank or { amount = 0, done = true } end
            stepDepot(r, b, p)
            stepHouses(r, b, p)
            stepArchive(r, b, p)
        end)
        if not ok then
            RM.Log('ERROR', 'rm_church_legacy: Nachlass %s unterbrochen: %s', cid, tostring(err))
            return false, 'estate_interrupted'
        end
        MySQL.update.await("UPDATE rm_legacy_deaths SET status = 'executed', executed_at = ? WHERE cid = ? AND status = 'executing'", { G.Now(), cid })
        if L.Int(r.testament_id) > 0 then MySQL.update.await("UPDATE rm_legacy_testaments SET status = 'executed' WHERE id = ? AND status = 'valid'", { r.testament_id }) end
        local names = {}
        for _, h in ipairs(b.heirs) do names[#names + 1] = ('%s (%d %%)'):format(h.name, h.share) end
        local houses = {}
        for _, x in ipairs(p.houses or {}) do houses[#houses + 1] = ('%s -> %s'):format(x.label, x.to or 'nicht uebertragbar') end
        local summary = b.intestate and ('Erbloser Nachlass: %s an die Kasse.'):format(G.Money((p.bank and p.bank.amount or 0) + (p.depot and p.depot.cash or 0)))
            or ('Erben: %s. Konto: %s. Depot: %d Posten an %s. Haeuser: %s. Archiv: %d Dokument(e).'):format(table.concat(names, ', '), G.Money(p.bank and p.bank.amount or 0),
                p.depot and p.depot.items or 0, nameOf(b, b.box or ''), #houses > 0 and table.concat(houses, '; ') or 'keine', L.Int(p.archive))
        archive(p.city, ('Nachlass: %s'):format(r.name), ('Eroeffnet am %s durch %s. %s'):format(os.date('%d.%m.%Y', G.Now()), byName or 'Fristablauf', summary), 'estate:' .. cid)
        G.Audit(nil, 'estate_executed', { cid = cid, by = byCid, intestate = b.intestate, heirs = #b.heirs, bank = p.bank and p.bank.amount }, 2)
        return true, summary
    end)
end

--- Nachlass-Uebersicht fuer Notar/Geistliche am Pult
function G.OfficialView(src, d)
    local now = G.Now()
    local out = { estates = {}, unburied = {} }
    for _, r in ipairs(MySQL.query.await("SELECT cid, name, status, declared_at, testament_id, spouse_cid, buried FROM rm_legacy_deaths WHERE status IN ('declared','executing','executed') ORDER BY declared_at DESC LIMIT 40") or {}) do
        local hasHeirs = L.Int(r.testament_id) > 0 or r.spouse_cid ~= ''
        local t = L.EstateTimes(r.declared_at, hasHeirs, C.Estate)
        if r.status ~= 'executed' then
            out.estates[#out.estates + 1] = { cid = r.cid, name = r.name, status = r.status, declaredAt = L.Int(r.declared_at), manualAt = t.manualAt, autoAt = t.autoAt,
                testament = L.Int(r.testament_id) > 0, spouse = r.spouse_cid ~= '', intestate = t.intestate, ready = now >= t.manualAt }
        end
        if L.Int(r.buried) == 0 then out.unburied[#out.unburied + 1] = { cid = r.cid, name = r.name, declaredAt = L.Int(r.declared_at) } end
    end
    return out
end

G.Callback('xExecute', function(src, id, cid)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local ok, why = G.Has(src, C.Estate.ExecuteCap)
    if not ok then return false, why or 'no_capability' end
    cid = RM.V.Str(cid, 64)
    local r = cid and MySQL.single.await('SELECT * FROM rm_legacy_deaths WHERE cid = ?', { cid })
    if not r or r.status ~= 'declared' then return false, 'not_executable' end
    local t = L.EstateTimes(r.declared_at, L.Int(r.testament_id) > 0 or r.spouse_cid ~= '', C.Estate)
    if G.Now() < t.manualAt then return false, 'too_early' end
    local okU, whyU = G.Use(src, C.Estate.ExecuteCap)
    if not okU then return false, whyU or 'no_capability' end
    local okE, res = G.Execute(cid, G.Cid(src), G.Name(src))
    if not okE then return false, res end
    G.Audit(src, 'execute', { cid = cid }, 2)
    return G.OkView(src, d, 'Nachlass eroeffnet. ' .. res)
end, { rate = 3, window = 15000 })

---------------------------------------------------------------------------
-- Admin-Befehle, Login-Hinweis, Wartung
---------------------------------------------------------------------------
local function isAdmin(src) return src == 0 or IsPlayerAceAllowed(src, C.Death.AdminAce) or IsPlayerAceAllowed(src, 'rm.admin') end

RegisterCommand('legacy_declare', function(src, args)
    if not isAdmin(src) then return end
    local cid = RM.V.Str(args[1], 64)
    if not cid then return RM.Log('INFO', 'Nutzung: legacy_declare <cid> [Ursache]') end
    local live = G.SrcOf(cid)
    local name = live and G.Name(live) or (MySQL.scalar.await('SELECT name FROM rm_legacy_testaments WHERE cid = ? ORDER BY id DESC LIMIT 1', { cid }) or cid)
    local ok, why = G.Declare(cid, name, 'admin', 'Verwaltung', table.concat(args, ' ', 2):sub(1, 120), nil, 'state')
    local msg = ok and ('%s fuer verstorben erklaert.'):format(name) or ('Fehler: %s'):format(tostring(why))
    if src == 0 then RM.Log('INFO', msg) else RM.Notify(src, msg, ok and 'success' or 'error') end
end, false)

RegisterCommand('legacy_revoke', function(src, args)
    if not isAdmin(src) then return end
    local cid = RM.V.Str(args[1], 64)
    if not cid then return RM.Log('INFO', 'Nutzung: legacy_revoke <cid>') end
    local ok, why = G.RevokeDeath(cid, src == 0 and 'console' or G.Cid(src))
    local msg = ok and 'Todeserklaerung aufgehoben (Aemter muessen neu vergeben werden).' or ('Fehler: %s'):format(tostring(why))
    if src == 0 then RM.Log('INFO', msg) else RM.Notify(src, msg, ok and 'success' or 'error') end
end, false)

AddEventHandler('rm:playerLoaded', function(src, pub)
    if not G.Ready then return end
    local cid = type(pub) == 'table' and pub.cid or G.Cid(src)
    if not cid or not G.IsDeceased(cid) then return end
    if C.Death.OnLogin == 'kick' then
        DropPlayer(src, 'Dieser Charakter ist verstorben. Bitte waehlt einen anderen Charakter.')
    else
        SetTimeout(5000, function() RM.Notify(src, 'Dieser Charakter ist verstorben. Bitte spielt ihn nicht weiter und waehlt einen neuen Charakter.', 'error', 15000) end)
    end
end)

function G.MaintainEstates()
    local now = G.Now()
    for _, r in ipairs(MySQL.query.await("SELECT cid, name, status, declared_at, testament_id, spouse_cid FROM rm_legacy_deaths WHERE status IN ('declared','executing') LIMIT 20") or {}) do
        local t = L.EstateTimes(r.declared_at, L.Int(r.testament_id) > 0 or r.spouse_cid ~= '', C.Estate)
        if r.status == 'executing' or now >= t.autoAt then
            local ok, res = G.Execute(r.cid, 'auto', nil)
            if not ok then RM.Log('WARN', 'rm_church_legacy: Nachlass %s: %s', r.cid, tostring(res)) end
        end
    end
    -- Nicht abgeholte Erbstuecke verfallen (Gegenstaende geloescht, Bargeld an die Kasse)
    for _, c in ipairs(MySQL.query.await("SELECT id, cash FROM rm_legacy_claims WHERE status = 'pending' AND created_at < ? LIMIT 20", { now - C.Estate.ClaimDays * 86400 }) or {}) do
        local n = MySQL.update.await("UPDATE rm_legacy_claims SET status = 'forfeit', done_at = ? WHERE id = ? AND status = 'pending'", { now, c.id })
        if (n or 0) == 1 and L.Int(c.cash) > 0 then G.Treasury(C.Estate.IntestateCity, c.cash, 'estate_claim_forfeit') end
    end
end

exports('DeclareDeath', function(cid, name, cause)
    if not G.Ready or type(cid) ~= 'string' then return false, 'not_ready' end
    return G.Declare(cid, tostring(name or cid), GetInvokingResource() or 'export', 'Verwaltung', tostring(cause or ''), nil, 'state')
end)
