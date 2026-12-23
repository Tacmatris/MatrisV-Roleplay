--[[
    rm_church_legacy :: server/main.lua
    Grundlagen, Pult-Ansicht, Testament (Entwurf, Beglaubigung durch Notar ODER zwei Zeugen inkl. Geistlichem, Widerruf),
    Testamentsdepot, Kirchenladen, Spenden, Abholung von Erbstuecken. Nachlass: server/estate.lua, Trauung/Beerdigung: server/rites.lua.

    Anti-Exploit:
      - Erben werden serverseitig aufgeloest (anwesende Person per Server-ID in der Naehe ODER Kontonummer eines Girokontos);
        Zeugen duerfen keine Erben sein, Notar/Zeugen muessen anwesend sein und zustimmen, Rechte werden verbraucht (Quote).
      - Depot: Versionszaehler (bedingtes UPDATE); Ein-/Auslagern mit Rueckbuchung bei Fehlern; nach dem Tod gesperrt.
      - Ein neues gueltiges Testament ersetzt das alte (alte Abschrift wird widerrufen).
]]

Legacy = { Ready = false }
local G = Legacy
local C = Config
local L = LegacyLogic
local RES = GetCurrentResourceName()

local DeskById = {}
for _, d in ipairs(C.Desks) do DeskById[d.id] = d end
G.DeskById = DeskById

function G.Now() return os.time() end
function G.Cid(src) return src and RM.GetCid(src) or nil end
function G.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function G.SrcOf(cid) return type(cid) == 'string' and cid ~= '' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function G.Audit(src, action, data, sev) RM.Audit(src, 'legacy', action, data, sev or 0) end
function G.Money(c) return RM.FormatMoney(c) end
function G.ItemLabel(name)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, name)
    return d and d.label or name
end

function G.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not G.Ready then return false, 'not_ready' end
        if not G.Cid(src) then return false, 'not_loaded' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

--- Rechte (jobuebergreifend, mit Ort). Rueckgabe: ok, Grund
function G.Has(src, cap)
    if not RM.IsStarted('rm_job_creator') then return false, 'no_capability' end
    local ok, why = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { coords = RM.GetCoords(src) })
    return ok == true, why
end
function G.Use(src, cap)
    if not RM.IsStarted('rm_job_creator') then return false, 'no_capability' end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, { coords = RM.GetCoords(src) })
end

function G.Treasury(city, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return end
    RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city or 'state', amount, reason)
end

--- Einnahmen der Kirche (Job-Kasse der Gemeinde, sonst Stadtkasse)
function G.ChurchIncome(city, amount, reason, job)
    amount = L.Int(amount)
    if amount <= 0 then return end
    job = job or C.Job
    if RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, job) and RM.Jobs.AddJobFunds(job, amount, reason) then return end
    G.Treasury(city, amount, reason)
end

function G.PayOffline(cid, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'Deposit', false, cid, amount, reason) then return true end
    local ok = RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, cid, amount, 'cash', reason)
    if not ok then RM.Log('ERROR', 'rm_church_legacy: Zahlung %s an %s fehlgeschlagen (%s)', G.Money(amount), tostring(cid), tostring(reason)) end
    return ok == true
end

--- Gebuehr einziehen (Konto, sonst Bargeld). Rueckgabe: true | false
function G.Charge(src, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if RM.IsStarted('rm_banking') then return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason) == true end
    return RM.Bridge.RemoveMoney(src, amount, 'cash', reason) == true
end

function G.Ask(src, title, text)
    return RM.AskClient(src, RES .. ':ask', C.AskTimeoutMs, { title = title, text = text }) == true
end

function G.Gazette(city, title, body)
    if RM.IsStarted('rm_government') then RM.SafeExport('rm_government', 'PostGazette', false, city, 'notice', title, body) end
end

function G.IsDeceased(cid)
    local st = MySQL.scalar.await("SELECT status FROM rm_legacy_deaths WHERE cid = ?", { cid })
    return st == 'declared' or st == 'executing' or st == 'executed'
end

function G.ActiveMarriage(cid)
    return MySQL.single.await("SELECT * FROM rm_legacy_marriages WHERE (a_cid = ? OR b_cid = ?) AND status = 'married' ORDER BY id DESC LIMIT 1", { cid, cid })
end

function G.AtDesk(src, id)
    local d = DeskById[RM.V.Key(id, 48) or '']
    if not d then return nil, 'invalid_desk' end
    if not RM.IsNear(src, d.coords, C.Radius + 2.0) then return nil, 'not_at_desk' end
    return d
end

--- Anwesende Person (Server-ID) in der Naehe. Rueckgabe: src, cid, name | nil
function G.Nearby(src, target)
    target = RM.V.ServerId(target)
    if not target or target == src then return nil end
    local cid = G.Cid(target)
    if not cid or not RM.ArePlayersNear(src, target, C.NearbyRadius) then return nil end
    return target, cid, G.Name(target)
end

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
local function testamentView(t)
    if not t then return nil end
    local heirs = RM.JsonDecode(t.heirs, {}) or {}
    local function nameOf(cid) for _, h in ipairs(heirs) do if h.cid == cid then return h.name end end return nil end
    return { id = L.Int(t.id), status = t.status, heirs = (function() local o = {} for _, h in ipairs(heirs) do o[#o + 1] = { name = h.name, share = h.share } end return o end)(),
        boxHeir = nameOf(t.box_heir), houseHeir = nameOf(t.house_heir), text = t.text, wish = t.wish ~= '' and t.wish or nil,
        certifiedKind = t.certified_kind, certifiedBy = t.certified_by ~= '' and t.certified_by or nil, certifiedAt = L.Int(t.certified_at), serial = t.serial ~= '' and t.serial or nil,
        createdAt = L.Int(t.created_at) }
end

function G.Depot(cid)
    local r = MySQL.single.await('SELECT * FROM rm_legacy_depots WHERE cid = ?', { cid })
    if not r then
        MySQL.insert.await("INSERT IGNORE INTO rm_legacy_depots (cid, items, cash, version, locked) VALUES (?, '[]', 0, 0, 0)", { cid })
        r = { cid = cid, items = '[]', cash = 0, version = 0, locked = 0 }
    end
    r.list = RM.Cargo.Decode(r.items) or {}
    return r
end

function G.InventoryFor(src)
    local out = {}
    local inv = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, src)
    for _, it in pairs(type(inv) == 'table' and inv or {}) do
        if type(it) == 'table' and math.tointeger(it.slot) and type(it.name) == 'string' and (tonumber(it.count) or 0) > 0 then
            local meta = type(it.metadata) == 'table' and it.metadata or nil
            local allowed = RM.Cargo.Allowed(it.name)
            if allowed and meta and RM.IsStarted('rm_civil_licenses') and RM.SafeExport('rm_civil_licenses', 'IsBoundItem', false, meta) then allowed = false end
            out[#out + 1] = { slot = math.tointeger(it.slot), name = it.name, label = (meta and meta.label) or it.label or G.ItemLabel(it.name), count = math.tointeger(it.count) or 1, allowed = allowed }
        end
    end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out
end

function G.DeskView(src, d)
    local cid = G.Cid(src)
    local draft = MySQL.single.await("SELECT * FROM rm_legacy_testaments WHERE cid = ? AND status = 'draft' ORDER BY id DESC LIMIT 1", { cid })
    local valid = MySQL.single.await("SELECT * FROM rm_legacy_testaments WHERE cid = ? AND status = 'valid' ORDER BY id DESC LIMIT 1", { cid })
    local dep = G.Depot(cid)
    local m = G.ActiveMarriage(cid)
    local claims = {}
    for _, r in ipairs(MySQL.query.await("SELECT * FROM rm_legacy_claims WHERE cid = ? AND status = 'pending' ORDER BY id ASC", { cid }) or {}) do
        local list = RM.Cargo.Decode(r.items) or {}
        claims[#claims + 1] = { id = L.Int(r.id), from = r.source_name, items = RM.Cargo.Summary(list, 6), count = #list, cash = L.Int(r.cash), untilAt = L.Int(r.created_at) + C.Estate.ClaimDays * 86400 }
    end
    local can = {
        certify = (G.Has(src, C.Testament.CertifyCap)), witness = (G.Has(src, C.Testament.WitnessCap)), marry = (G.Has(src, C.Marriage.Cap)),
        execute = (G.Has(src, C.Estate.ExecuteCap)), funeral = (G.Has(src, C.Funeral.Cap)),
    }
    can.divorce = false
    for _, cap in ipairs(C.Marriage.DivorceCaps) do if G.Has(src, cap) then can.divorce = true end end
    local v = { desk = d.id, label = d.label, city = d.city, now = G.Now(), cash = L.Int(RM.Bridge.GetMoney(src, 'cash')), name = G.Name(src),
        draft = testamentView(draft), valid = testamentView(valid), deceased = G.IsDeceased(cid),
        depot = { items = (function() local o = {} for i, e in ipairs(dep.list) do o[#o + 1] = { index = i, label = e.label or e.name, count = e.count } end return o end)(),
            cash = L.Int(dep.cash), locked = L.Int(dep.locked) == 1, maxStacks = C.Depot.MaxStacks },
        inventory = G.InventoryFor(src), claims = claims,
        marriage = m and { id = L.Int(m.id), partner = m.a_cid == cid and m.b_name or m.a_name, since = L.Int(m.married_at) } or nil,
        shop = d.shop and (function() local o = {} for _, s in ipairs(C.Shop) do o[#o + 1] = { item = s.item, label = G.ItemLabel(s.item), price = s.price } end return o end)() or nil,
        can = can,
        limits = { maxHeirs = C.Testament.MaxHeirs, textMax = C.Testament.TextMax, wishMax = C.Testament.WishMax, fee = C.Testament.Fee, witnesses = C.Testament.Witnesses,
            marriageFee = C.Marriage.Fee, divorceFee = C.Marriage.DivorceFee, unilateral = C.Marriage.UnilateralDivorce, donationMin = C.Donation.Min, donationMax = C.Donation.Max,
            waitHours = C.Estate.WaitHours, claimDays = C.Estate.ClaimDays },
    }
    if can.execute or can.marry or can.divorce or can.funeral then v.official = G.OfficialView and G.OfficialView(src, d) or nil end
    return v
end

function G.OkView(src, d, label) return true, { view = G.DeskView(src, d), result = label and { label = label } or nil } end
local okView = G.OkView

G.Callback('dView', function(src, id)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    return true, G.DeskView(src, d)
end)

--- Anwesende fuer Auswahl (Erben, Zeugen, Brautpaar)
G.Callback('dNearby', function(src, id)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local out = {}
    for _, t in ipairs(RM.GetPlayersInRadius(d.coords, C.NearbyRadius + C.Radius, src)) do
        if G.Cid(t) then out[#out + 1] = { id = t, name = G.Name(t) } end
    end
    return true, out
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Testament
---------------------------------------------------------------------------
--- Erben aufloesen: { ref = Server-ID } (anwesend) oder { account = Kontonummer }. Rueckgabe: Liste | nil, Grund
local function resolveHeirs(src, list)
    if type(list) ~= 'table' then return nil, 'no_heirs' end
    local out = {}
    for _, h in ipairs(list) do
        if type(h) ~= 'table' then return nil, 'invalid_heir' end
        local share = RM.V.Int(h.share, 1, 100)
        if h.ref then
            local _, cid, name = G.Nearby(src, h.ref)
            if not cid then return nil, 'heir_not_present' end
            out[#out + 1] = { cid = cid, name = name, share = share }
        elseif h.account then
            local number = RM.V.Str(h.account, 24, '^[%w%-]+$')
            local cid = number and RM.IsStarted('rm_banking') and RM.SafeExport('rm_banking', 'GetPersonalOwner', nil, number) or nil
            if not cid then return nil, 'unknown_account' end
            local info = RM.SafeExport('rm_banking', 'GetAccountInfo', nil, number) or {}
            out[#out + 1] = { cid = cid, name = L.Clean(h.name, 64) or L.Clean(info.label, 64) or ('Konto ' .. number), share = share }
        else
            return nil, 'invalid_heir'
        end
    end
    return out
end

G.Callback('tSave', function(src, id, input)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local cid = G.Cid(src)
    if type(input) ~= 'table' then return false, 'invalid_input' end
    if G.IsDeceased(cid) then return false, 'deceased' end
    local resolved, why = resolveHeirs(src, input.heirs)
    if not resolved then return false, why end
    local heirs, why2 = L.ValidHeirs(resolved, cid, C.Testament.MaxHeirs)
    if not heirs then return false, why2 end
    local bi, hi = RM.V.Int(input.boxHeir, 1, #heirs) or 1, RM.V.Int(input.houseHeir, 1, #heirs) or 1
    local text = L.CleanText(input.text, C.Testament.TextMax) or ''
    local wish = L.Clean(input.wish, C.Testament.WishMax) or ''
    return RM.WithLock('legacy:testament:' .. cid, function()
        MySQL.query.await("DELETE FROM rm_legacy_testaments WHERE cid = ? AND status = 'draft'", { cid })
        local tid = MySQL.insert.await([[INSERT INTO rm_legacy_testaments (cid, name, status, heirs, box_heir, house_heir, text, wish, desk, created_at)
            VALUES (?, ?, 'draft', ?, ?, ?, ?, ?, ?, ?)]], { cid, G.Name(src):sub(1, 64), RM.JsonEncode(heirs), heirs[bi].cid, heirs[hi].cid, text, wish, d.id, G.Now() })
        if not tid then return false, 'db_error' end
        G.Audit(src, 'testament_draft', { id = tid, heirs = #heirs })
        return okView(src, d, 'Entwurf gespeichert. Jetzt beglaubigen lassen (Notar oder zwei Zeugen mit Geistlichem).')
    end)
end, { rate = 4, window = 15000 })

G.Callback('tDiscard', function(src, id)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    MySQL.query.await("DELETE FROM rm_legacy_testaments WHERE cid = ? AND status = 'draft'", { G.Cid(src) })
    return okView(src, d, 'Entwurf verworfen.')
end)

--- Entwurf gueltig machen (unter Sperre). by = Text fuer certified_by
local function finalize(src, d, draft, kind, by, feeJob)
    local cid = G.Cid(src)
    if not G.Charge(src, C.Testament.Fee, 'testament_fee') then return false, 'not_enough_money' end
    local n = MySQL.update.await("UPDATE rm_legacy_testaments SET status = 'valid', certified_kind = ?, certified_by = ?, certified_at = ? WHERE id = ? AND status = 'draft' AND cid = ?",
        { kind, by:sub(1, 255), G.Now(), draft.id, cid })
    if (n or 0) ~= 1 then
        G.PayOffline(cid, C.Testament.Fee, 'testament_fee_refund')
        return false, 'invalid_draft'
    end
    G.ChurchIncome(d.city, C.Testament.Fee, 'testament_fee', feeJob)
    for _, old in ipairs(MySQL.query.await("SELECT id, serial FROM rm_legacy_testaments WHERE cid = ? AND status = 'valid' AND id <> ?", { cid, draft.id }) or {}) do
        MySQL.update.await("UPDATE rm_legacy_testaments SET status = 'superseded' WHERE id = ? AND status = 'valid'", { old.id })
        if old.serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, old.serial, 'Durch neues Testament ersetzt', src) end
    end
    local heirs = RM.JsonDecode(draft.heirs, {}) or {}
    local names = {}
    for _, h in ipairs(heirs) do names[#names + 1] = ('%s (%d %%)'):format(h.name, h.share) end
    local okDoc, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, C.Testament.DocumentItem, {
        type = 'testament', holder_cid = cid, holder = G.Name(src), issuer = by, issuer_job = kind == 'notary' and C.Testament.NotaryJob or C.Job,
        data = { testament = L.Int(draft.id), heirs = #heirs, kind = kind, desk = d.id },
    }, { label = ('Testament: %s'):format(G.Name(src)), description = ('Abschrift. Erben: %s. Beglaubigt: %s.'):format(table.concat(names, ', '), by):sub(1, 400) })
    if okDoc and serial then MySQL.update.await('UPDATE rm_legacy_testaments SET serial = ? WHERE id = ?', { serial, draft.id }) end
    G.Audit(src, 'testament_valid', { id = draft.id, kind = kind, by = by }, 1)
    return okView(src, d, okDoc and 'Das Testament ist gueltig. Ihr erhaltet eine Abschrift.' or 'Das Testament ist gueltig (Abschrift konnte nicht ausgehaendigt werden).')
end

G.Callback('tNotary', function(src, id, notaryRef)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local cid = G.Cid(src)
    local nSrc, nCid, nName = G.Nearby(src, notaryRef)
    if not nSrc then return false, 'notary_not_present' end
    if not G.Has(nSrc, C.Testament.CertifyCap) then return false, 'not_a_notary' end
    return RM.WithLock('legacy:testament:' .. cid, function()
        local draft = MySQL.single.await("SELECT * FROM rm_legacy_testaments WHERE cid = ? AND status = 'draft' ORDER BY id DESC LIMIT 1", { cid })
        if not draft then return false, 'invalid_draft' end
        for _, h in ipairs(RM.JsonDecode(draft.heirs, {}) or {}) do if h.cid == nCid then return false, 'heir_as_witness' end end
        if not G.Ask(nSrc, 'Testament beglaubigen', ('Testament von %s beglaubigen?'):format(G.Name(src))) then return false, 'declined' end
        local okU, whyU = G.Use(nSrc, C.Testament.CertifyCap)
        if not okU then return false, whyU or 'no_capability' end
        return finalize(src, d, draft, 'notary', ('Notar %s'):format(nName), C.Testament.NotaryJob)
    end)
end)

G.Callback('tWitness', function(src, id, refA, refB)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local cid = G.Cid(src)
    local aSrc, aCid, aName = G.Nearby(src, refA)
    local bSrc, bCid, bName = G.Nearby(src, refB)
    if not aSrc or not bSrc then return false, 'witness_not_present' end
    return RM.WithLock('legacy:testament:' .. cid, function()
        local draft = MySQL.single.await("SELECT * FROM rm_legacy_testaments WHERE cid = ? AND status = 'draft' ORDER BY id DESC LIMIT 1", { cid })
        if not draft then return false, 'invalid_draft' end
        local heirs = RM.JsonDecode(draft.heirs, {}) or {}
        local aClergy, bClergy = G.Has(aSrc, C.Testament.WitnessCap), G.Has(bSrc, C.Testament.WitnessCap)
        local ok, why = L.WitnessesOk(cid, heirs, { { cid = aCid, clergy = aClergy }, { cid = bCid, clergy = bClergy } }, C.Testament.Witnesses)
        if not ok then return false, why end
        local text = ('Als Zeuge das Testament von %s bezeugen?'):format(G.Name(src))
        if not G.Ask(aSrc, 'Testament bezeugen', text) or not G.Ask(bSrc, 'Testament bezeugen', text) then return false, 'declined' end
        local clergySrc = aClergy and aSrc or bSrc
        local okU, whyU = G.Use(clergySrc, C.Testament.WitnessCap)
        if not okU then return false, whyU or 'no_capability' end
        return finalize(src, d, draft, 'witnesses', ('Zeugen %s und %s'):format(aName, bName), C.Job)
    end)
end)

G.Callback('tRevoke', function(src, id)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local cid = G.Cid(src)
    if G.IsDeceased(cid) then return false, 'deceased' end
    local t = MySQL.single.await("SELECT * FROM rm_legacy_testaments WHERE cid = ? AND status = 'valid' ORDER BY id DESC LIMIT 1", { cid })
    if not t then return false, 'no_testament' end
    local n = MySQL.update.await("UPDATE rm_legacy_testaments SET status = 'revoked' WHERE id = ? AND status = 'valid'", { t.id })
    if (n or 0) ~= 1 then return false, 'no_testament' end
    if t.serial ~= '' then RM.SafeExport('rm_core_bridge', 'RevokeDocument', false, t.serial, 'Vom Erblasser widerrufen', src) end
    G.Audit(src, 'testament_revoked', { id = t.id }, 1)
    return okView(src, d, 'Testament widerrufen.')
end)

---------------------------------------------------------------------------
-- Testamentsdepot
---------------------------------------------------------------------------
G.Callback('pDeposit', function(src, id, picks, cash)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local cid = G.Cid(src)
    cash = RM.V.Int(cash, 0, C.Depot.MaxCash) or 0
    return RM.WithLock('legacy:depot:' .. cid, function()
        local dep = G.Depot(cid)
        if L.Int(dep.locked) == 1 then return false, 'depot_locked' end
        local list = dep.list
        local taken = {}
        if type(picks) == 'table' and #picks > 0 then
            if #list + #picks > C.Depot.MaxStacks then return false, 'depot_full' end
            local weight = RM.Cargo.Weight(list)
            local okT, got = RM.Cargo.Take(src, picks, { maxStacks = C.Depot.MaxStacks, maxWeight = C.Depot.MaxWeight - weight, reason = 'legacy_depot' })
            if not okT then return false, got end
            taken = got
        end
        if cash > 0 then
            if L.Int(dep.cash) + cash > C.Depot.MaxCash then
                if #taken > 0 then RM.Cargo.Give(src, taken, 'legacy_depot_rollback') end
                return false, 'depot_full'
            end
            if not RM.Bridge.RemoveMoney(src, cash, 'cash', 'legacy_depot') then
                if #taken > 0 then RM.Cargo.Give(src, taken, 'legacy_depot_rollback') end
                return false, 'not_enough_money'
            end
        end
        if #taken == 0 and cash == 0 then return false, 'nothing_selected' end
        for _, e in ipairs(taken) do list[#list + 1] = e end
        local n = MySQL.update.await('UPDATE rm_legacy_depots SET items = ?, cash = cash + ?, version = version + 1 WHERE cid = ? AND version = ? AND locked = 0',
            { RM.Cargo.Encode(list), cash, cid, dep.version })
        if (n or 0) ~= 1 then
            if #taken > 0 then RM.Cargo.Give(src, taken, 'legacy_depot_rollback') end
            if cash > 0 then RM.Bridge.AddMoney(src, cash, 'cash', 'legacy_depot_rollback') end
            return false, 'depot_changed'
        end
        G.Audit(src, 'depot_in', { items = RM.Cargo.Summary(taken, 6), cash = cash })
        return okView(src, d, 'Im Depot hinterlegt.')
    end)
end, { rate = 5, window = 10000 })

G.Callback('pWithdraw', function(src, id, index, cash)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local cid = G.Cid(src)
    index = RM.V.Int(index, 0, C.Depot.MaxStacks) or 0
    cash = RM.V.Int(cash, 0, C.Depot.MaxCash) or 0
    return RM.WithLock('legacy:depot:' .. cid, function()
        local dep = G.Depot(cid)
        if L.Int(dep.locked) == 1 then return false, 'depot_locked' end
        local list = dep.list
        local give = {}
        if index > 0 then
            if not list[index] then return false, 'invalid_slot' end
            give = { table.remove(list, index) }
            if not RM.Cargo.CanGive(src, give) then return false, 'inventory_full' end
        end
        if cash > L.Int(dep.cash) then return false, 'not_enough_money' end
        if #give == 0 and cash == 0 then return false, 'nothing_selected' end
        local n = MySQL.update.await('UPDATE rm_legacy_depots SET items = ?, cash = cash - ?, version = version + 1 WHERE cid = ? AND version = ? AND locked = 0 AND cash >= ?',
            { RM.Cargo.Encode(list), cash, cid, dep.version, cash })
        if (n or 0) ~= 1 then return false, 'depot_changed' end
        if #give > 0 and not RM.Cargo.Give(src, give, 'legacy_depot_out') then
            MySQL.update.await('UPDATE rm_legacy_depots SET items = ?, cash = cash + ?, version = version + 1 WHERE cid = ?', { dep.items, cash, cid })
            return false, 'inventory_full'
        end
        if cash > 0 and not RM.Bridge.AddMoney(src, cash, 'cash', 'legacy_depot_out') then G.PayOffline(cid, cash, 'legacy_depot_out') end
        G.Audit(src, 'depot_out', { items = RM.Cargo.Summary(give, 6), cash = cash })
        return okView(src, d, 'Aus dem Depot genommen.')
    end)
end, { rate = 5, window = 10000 })

---------------------------------------------------------------------------
-- Laden, Spenden, Erbstuecke
---------------------------------------------------------------------------
G.Callback('sBuy', function(src, id, item, qty)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    if not d.shop then return false, 'no_shop' end
    qty = RM.V.Int(qty, 1, 10)
    local entry
    for _, s in ipairs(C.Shop) do if s.item == item then entry = s end end
    if not entry or not qty then return false, 'invalid_input' end
    local total = entry.price * qty
    if not RM.Bridge.CanCarryItem(src, entry.item, qty) then return false, 'inventory_full' end
    if not RM.Cooldown(src, 'legacy_shop', 1500) then return false, 'rate_limited' end
    if not RM.Bridge.RemoveMoney(src, total, 'cash', 'church_shop') then return false, 'not_enough_money' end
    if not RM.Bridge.AddItem(src, entry.item, qty, nil, nil, 'church_shop') then
        RM.Bridge.AddMoney(src, total, 'cash', 'church_shop_refund')
        return false, 'inventory_full'
    end
    local tax = 0
    if RM.IsStarted('rm_government') then tax = L.Int(RM.SafeExport('rm_government', 'ApplyTax', 0, d.city, C.ShopTaxKind, total, 'church_shop')) end
    if tax < 0 or tax > total then tax = 0 end
    G.ChurchIncome(d.city, total - tax, 'church_shop')
    G.Audit(src, 'shop', { item = entry.item, qty = qty, total = total })
    return okView(src, d, ('Gekauft: %dx %s'):format(qty, G.ItemLabel(entry.item)))
end)

G.Callback('sDonate', function(src, id, amount)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    amount = RM.V.Int(amount, C.Donation.Min, C.Donation.Max)
    if not amount then return false, 'invalid_amount' end
    if not RM.Cooldown(src, 'legacy_donate', 5000) then return false, 'rate_limited' end
    if not RM.Bridge.RemoveMoney(src, amount, 'cash', 'church_donation') then return false, 'not_enough_money' end
    G.ChurchIncome(d.city, amount, 'church_donation')
    MySQL.insert.await('INSERT INTO rm_legacy_donations (cid, name, amount, desk, created_at) VALUES (?, ?, ?, ?, ?)', { G.Cid(src), G.Name(src):sub(1, 64), amount, d.id, G.Now() })
    G.Audit(src, 'donate', { amount = amount, desk = d.id })
    return okView(src, d, ('Vergelt\'s Gott fuer Eure Spende von %s.'):format(G.Money(amount)))
end)

G.Callback('cCollect', function(src, id, claimId)
    local d, err = G.AtDesk(src, id)
    if not d then return false, err end
    local cid = G.Cid(src)
    claimId = RM.V.Int(claimId, 1)
    if not claimId then return false, 'invalid_input' end
    return RM.WithLock('legacy:claim:' .. claimId, function()
        local r = MySQL.single.await('SELECT * FROM rm_legacy_claims WHERE id = ?', { claimId })
        if not r or r.cid ~= cid or r.status ~= 'pending' then return false, 'nothing_to_collect' end
        local list = RM.Cargo.Decode(r.items)
        if not list then return false, 'db_error' end
        if #list > 0 and not RM.Cargo.CanGive(src, list) then return false, 'inventory_full' end
        local n = MySQL.update.await("UPDATE rm_legacy_claims SET status = 'done', done_at = ? WHERE id = ? AND status = 'pending' AND cid = ?", { G.Now(), claimId, cid })
        if (n or 0) ~= 1 then return false, 'nothing_to_collect' end
        if #list > 0 and not RM.Cargo.Give(src, list, 'legacy_claim') then
            MySQL.update.await("UPDATE rm_legacy_claims SET status = 'pending', done_at = 0 WHERE id = ? AND status = 'done'", { claimId })
            return false, 'inventory_full'
        end
        if L.Int(r.cash) > 0 and not RM.Bridge.AddMoney(src, L.Int(r.cash), 'cash', 'legacy_claim') then G.PayOffline(cid, r.cash, 'legacy_claim') end
        G.Audit(src, 'claim', { claim = claimId, from = r.source_cid, items = RM.Cargo.Summary(list, 6), cash = L.Int(r.cash) })
        return okView(src, d, ('Erbstuecke von %s erhalten.'):format(r.source_name))
    end)
end)

exports('IsReady', function() return G.Ready end)
exports('IsDeceased', function(cid) return G.Ready and type(cid) == 'string' and G.IsDeceased(cid) or false end)
exports('GetSpouse', function(cid)
    local m = G.Ready and type(cid) == 'string' and G.ActiveMarriage(cid)
    if not m then return nil end
    return m.a_cid == cid and { cid = m.b_cid, name = m.b_name } or { cid = m.a_cid, name = m.a_name }
end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_legacy.sql' }) then
        RM.Log('ERROR', 'rm_church_legacy: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    G.Ready = true
    if G.AfterStart then G.AfterStart() end
    while true do
        if G.Maintain then
            local ok, err = pcall(G.Maintain)
            if not ok then RM.Log('ERROR', 'rm_church_legacy: Wartung fehlgeschlagen: %s', tostring(err)) end
        end
        Wait(60000)
    end
end)
