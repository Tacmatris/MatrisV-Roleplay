--[[
    rm_archives :: server/main.lua
    Grundlagen, Archiv-Ansicht, Laden, Hinterlegung, Echtheitspruefung, beglaubigte Abschriften.
    Tagebuecher/Memoiren: server/journals.lua, Register und Lesesaal: server/records.lua.

    Anti-Exploit:
      - Jede Aktion prueft Naehe zum Archiv, Item im genannten Slot (Name + Metadaten) und Rate-Limits.
      - Hinterlegen: Item wird ZUERST entnommen, dann gespeichert (Rueckgabe bei Fehler); Abholen: bedingter Statuswechsel
        stored -> returned VOR der Ausgabe (Rueckbuchung bei vollem Inventar). Doppeltes Abholen scheitert am Status.
      - Abschriften: nur gueltig gesiegelte Dokumente (VerifyDocument) oder nicht versiegelte Register; Kunde stimmt zu und zahlt.
]]

Archive = { Ready = false }
local A = Archive
local C = Config
local L = ArchiveLogic
local RES = GetCurrentResourceName()

local ById = {}
for _, a in ipairs(C.Archives) do ById[a.id] = a end
A.ById = ById

function A.Now() return os.time() end
function A.Cid(src) return src and RM.GetCid(src) or nil end
function A.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function A.Audit(src, action, data, sev) RM.Audit(src, 'archive', action, data, sev or 0) end
function A.Money(c) return RM.FormatMoney(c) end
function A.ItemLabel(name)
    local d = RM.SafeExport('rm_core_bridge', 'GetItemData', nil, name)
    return d and d.label or name
end

function A.Callback(name, fn, opts)
    RM.RegisterCallback(RES .. ':' .. name, function(src, ...)
        if not A.Ready then return false, 'not_ready' end
        if not A.Cid(src) then return false, 'not_loaded' end
        return fn(src, ...)
    end, opts or { rate = 8, window = 10000 })
end

function A.Has(src, cap)
    if not RM.IsStarted('rm_job_creator') then return false, 'no_capability' end
    local ok, why = RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, { coords = RM.GetCoords(src) })
    return ok == true, why
end
function A.Use(src, cap, extra)
    if not RM.IsStarted('rm_job_creator') then return false, 'no_capability' end
    local ctx = { coords = RM.GetCoords(src) }
    for k, v in pairs(extra or {}) do ctx[k] = v end
    return RM.SafeExport('rm_job_creator', 'UseCapability', false, src, cap, ctx)
end

function A.Income(city, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return end
    if RM.IsStarted('rm_job_creator') and RM.SafeExport('rm_job_creator', 'GetJobDefinition', nil, C.Job) and RM.Jobs.AddJobFunds(C.Job, amount, reason) then return end
    RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, city or 'state', amount, reason)
end

function A.Charge(src, amount, reason)
    amount = L.Int(amount)
    if amount <= 0 then return true end
    if RM.IsStarted('rm_banking') then return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason) == true end
    return RM.Bridge.RemoveMoney(src, amount, 'cash', reason) == true
end
function A.Refund(src, amount, reason)
    amount = L.Int(amount)
    if amount > 0 and not RM.Bridge.AddMoney(src, amount, 'cash', reason) then
        RM.SafeExport('rm_core_bridge', 'AddMoneyOffline', false, A.Cid(src), amount, 'cash', reason)
    end
end

function A.Ask(src, title, text)
    return RM.AskClient(src, RES .. ':ask', C.AskTimeoutMs, { title = title, text = text }) == true
end

function A.At(src, id)
    local a = ById[RM.V.Key(id, 48) or '']
    if not a then return nil, 'invalid_archive' end
    if not RM.IsNear(src, a.coords, C.Radius + 2.0) then return nil, 'not_at_archive' end
    return a
end

function A.Nearby(src, target)
    target = RM.V.ServerId(target)
    if not target or target == src then return nil end
    local cid = A.Cid(target)
    if not cid or not RM.ArePlayersNear(src, target, C.NearbyRadius) then return nil end
    return target, cid, A.Name(target)
end

--- Item im Slot des Spielers. Rueckgabe: Item-Tabelle | nil
function A.SlotItem(src, slot, name)
    slot = RM.V.Int(slot, 1, 1000)
    if not slot then return nil end
    local inv = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, src)
    for _, it in pairs(type(inv) == 'table' and inv or {}) do
        if type(it) == 'table' and math.tointeger(it.slot) == slot and (tonumber(it.count) or 0) > 0 then
            if name and it.name ~= name then return nil end
            it.metadata = type(it.metadata) == 'table' and it.metadata or {}
            return it
        end
    end
    return nil
end

local STATUS = { valid = 'Echt und gueltig', expired = 'Echt, aber abgelaufen', forged = 'FAELSCHUNG (Siegel stimmt nicht)', no_seal = 'Ohne Siegel',
    not_document = 'Kein amtliches Dokument', revoked = 'Echt, aber widerrufen', redeemed = 'Echt, bereits eingeloest', unavailable = 'Pruefung derzeit nicht moeglich' }
A.StatusLabel = STATUS

---------------------------------------------------------------------------
-- Ansicht
---------------------------------------------------------------------------
function A.Inventory(src)
    local out = {}
    local inv = RM.SafeExport('rm_core_bridge', 'GetInventoryItems', nil, src)
    for _, it in pairs(type(inv) == 'table' and inv or {}) do
        if type(it) == 'table' and math.tointeger(it.slot) and type(it.name) == 'string' then
            local meta = type(it.metadata) == 'table' and it.metadata or {}
            local isDoc = type(meta.rm_doc) == 'table'
            local journal = it.name == C.Journal.Item
            if isDoc or journal or it.name == C.Memoir.Item then
                out[#out + 1] = { slot = math.tointeger(it.slot), name = it.name, label = meta.label or it.label or A.ItemLabel(it.name), document = isDoc,
                    serial = isDoc and meta.rm_doc.serial or nil, journal = journal and L.Int(meta.journal) or nil,
                    depositable = L.Depositable(it.name, meta, C.Deposit.ExtraItems) }
            end
        end
    end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out
end

function A.View(src, a, extra)
    local cid = A.Cid(src)
    local deposits = {}
    for _, r in ipairs(MySQL.query.await("SELECT id, archive, item, label, serial, created_at FROM rm_archive_deposits WHERE cid = ? AND status = 'stored' ORDER BY id ASC", { cid }) or {}) do
        deposits[#deposits + 1] = { id = L.Int(r.id), archive = ById[r.archive] and ById[r.archive].label or r.archive, label = r.label, serial = r.serial ~= '' and r.serial or nil,
            createdAt = L.Int(r.created_at), here = r.archive == a.id }
    end
    local v = { archive = a.id, label = a.label, city = a.city, now = A.Now(), cash = L.Int(RM.Bridge.GetMoney(src, 'cash')),
        inventory = A.Inventory(src), deposits = deposits,
        books = A.MyBooks and A.MyBooks(cid) or {},
        shop = a.shop and (function() local o = {} for _, s in ipairs(C.Shop) do o[#o + 1] = { item = s.item, label = A.ItemLabel(s.item), price = s.price } end return o end)() or nil,
        can = { write = (A.Has(src, C.Records.WriteCap)), certify = (A.Has(src, C.Copy.Cap)), sealed = (A.Has(src, C.Records.SealedCap)) },
        categories = (function() local o = {} for k, c in pairs(C.Records.Categories) do o[#o + 1] = { key = k, label = c.label, sealed = c.sealed or nil } end table.sort(o, function(x, y) return x.key < y.key end) return o end)(),
        limits = { depositFee = C.Deposit.Fee, maxDeposits = C.Deposit.MaxPerCid, copyFee = C.Copy.Fee, pricePerCopy = C.Memoir.PricePerCopy, maxCopies = C.Memoir.MaxCopies,
            minPages = C.Memoir.MinPages, titleMax = C.Records.TitleMax, bodyMax = C.Records.BodyMax },
    }
    for k, val in pairs(extra or {}) do v[k] = val end
    return v
end

function A.OkView(src, a, label, extra) return true, { view = A.View(src, a, extra), result = label and { label = label } or nil } end
local okView = A.OkView

A.Callback('aView', function(src, id)
    local a, err = A.At(src, id)
    if not a then return false, err end
    return true, A.View(src, a)
end)

A.Callback('aNearby', function(src, id)
    local a, err = A.At(src, id)
    if not a then return false, err end
    local out = {}
    for _, t in ipairs(RM.GetPlayersInRadius(a.coords, C.NearbyRadius + C.Radius, src)) do
        if A.Cid(t) then out[#out + 1] = { id = t, name = A.Name(t) } end
    end
    return true, out
end, { rate = 6, window = 10000 })

---------------------------------------------------------------------------
-- Laden
---------------------------------------------------------------------------
A.Callback('sBuy', function(src, id, item, qty)
    local a, err = A.At(src, id)
    if not a then return false, err end
    if not a.shop then return false, 'no_shop' end
    qty = RM.V.Int(qty, 1, 5)
    local entry
    for _, s in ipairs(C.Shop) do if s.item == item then entry = s end end
    if not entry or not qty then return false, 'invalid_input' end
    if not RM.Cooldown(src, 'archive_shop', 1500) then return false, 'rate_limited' end
    if not RM.Bridge.CanCarryItem(src, entry.item, qty) then return false, 'inventory_full' end
    local total = entry.price * qty
    if not RM.Bridge.RemoveMoney(src, total, 'cash', 'archive_shop') then return false, 'not_enough_money' end
    if not RM.Bridge.AddItem(src, entry.item, qty, nil, nil, 'archive_shop') then
        RM.Bridge.AddMoney(src, total, 'cash', 'archive_shop_refund')
        return false, 'inventory_full'
    end
    A.Income(a.city, total, 'archive_shop')
    return okView(src, a, ('Gekauft: %dx %s'):format(qty, A.ItemLabel(entry.item)))
end)

---------------------------------------------------------------------------
-- Hinterlegung
---------------------------------------------------------------------------
A.Callback('dStore', function(src, id, slot)
    local a, err = A.At(src, id)
    if not a then return false, err end
    local cid = A.Cid(src)
    return RM.WithLock('archive:deposit:' .. cid, function()
        local it = A.SlotItem(src, slot)
        if not it or not L.Depositable(it.name, it.metadata, C.Deposit.ExtraItems) then return false, 'not_depositable' end
        local n = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_archive_deposits WHERE cid = ? AND status = 'stored'", { cid }))
        if n >= C.Deposit.MaxPerCid then return false, 'deposit_limit' end
        if not A.Charge(src, C.Deposit.Fee, 'archive_deposit') then return false, 'not_enough_money' end
        local meta = it.metadata
        if not RM.Bridge.RemoveItem(src, it.name, 1, next(meta) and meta or nil, it.slot, 'archive_deposit') then
            A.Refund(src, C.Deposit.Fee, 'archive_deposit_refund')
            return false, 'item_changed'
        end
        local label = (meta.label or it.label or A.ItemLabel(it.name)):sub(1, 96)
        local serial = type(meta.rm_doc) == 'table' and tostring(meta.rm_doc.serial or ''):sub(1, 24) or ''
        local did = MySQL.insert.await("INSERT INTO rm_archive_deposits (cid, archive, item, metadata, label, serial, status, created_at) VALUES (?, ?, ?, ?, ?, ?, 'stored', ?)",
            { cid, a.id, it.name, RM.JsonEncode(meta), label, serial, A.Now() })
        if not did then
            RM.Bridge.AddItem(src, it.name, 1, next(meta) and meta or nil, nil, 'archive_deposit_rollback')
            A.Refund(src, C.Deposit.Fee, 'archive_deposit_refund')
            return false, 'db_error'
        end
        A.Income(a.city, C.Deposit.Fee, 'archive_deposit')
        A.Audit(src, 'deposit', { id = did, item = it.name, serial = serial })
        return okView(src, a, ('%s hinterlegt (Nr. %d).'):format(label, did))
    end)
end, { rate = 5, window = 10000 })

A.Callback('dTake', function(src, id, depId)
    local a, err = A.At(src, id)
    if not a then return false, err end
    local cid = A.Cid(src)
    depId = RM.V.Int(depId, 1)
    if not depId then return false, 'invalid_input' end
    return RM.WithLock('archive:deposit:' .. cid, function()
        local r = MySQL.single.await('SELECT * FROM rm_archive_deposits WHERE id = ?', { depId })
        if not r or r.cid ~= cid or r.status ~= 'stored' then return false, 'nothing_to_collect' end
        if r.archive ~= a.id then return false, 'other_archive' end
        local meta = RM.JsonDecode(r.metadata or '', nil)
        meta = type(meta) == 'table' and next(meta) and meta or nil
        if not RM.Bridge.CanCarryItem(src, r.item, 1, meta) then return false, 'inventory_full' end
        local n = MySQL.update.await("UPDATE rm_archive_deposits SET status = 'returned', returned_at = ? WHERE id = ? AND status = 'stored' AND cid = ?", { A.Now(), depId, cid })
        if (n or 0) ~= 1 then return false, 'nothing_to_collect' end
        if not RM.Bridge.AddItem(src, r.item, 1, meta, nil, 'archive_deposit_out') then
            MySQL.update.await("UPDATE rm_archive_deposits SET status = 'stored', returned_at = 0 WHERE id = ? AND status = 'returned'", { depId })
            return false, 'inventory_full'
        end
        A.Audit(src, 'deposit_out', { id = depId, item = r.item, serial = r.serial })
        return okView(src, a, ('%s abgeholt.'):format(r.label))
    end)
end, { rate = 5, window = 10000 })

---------------------------------------------------------------------------
-- Echtheitspruefung
---------------------------------------------------------------------------
function A.Check(meta, item)
    local status, d = RM.SafeExport('rm_core_bridge', 'VerifyDocument', 'unavailable', meta, item)
    local out = { status = status, label = STATUS[status] or tostring(status) }
    if d then
        out.serial, out.type, out.holder, out.issuer, out.issuerJob = d.serial, d.type, d.holder, d.issuer, d.issuer_job
        out.issuedAt, out.validUntil = L.Int(d.issued_at), L.Int(d.valid_until)
        if status ~= 'forged' then
            local row = RM.SafeExport('rm_core_bridge', 'GetDocument', nil, d.serial)
            if row then out.registered = true out.registerStatus = row.status end
        end
    end
    return out
end

A.Callback('vCheck', function(src, id, slot)
    local a, err = A.At(src, id)
    if not a then return false, err end
    if not RM.Cooldown(src, 'archive_verify', C.Verify.CooldownMs) then return false, 'rate_limited' end
    local it = A.SlotItem(src, slot)
    if not it then return false, 'invalid_slot' end
    local res = A.Check(it.metadata, it.name)
    res.item = it.metadata.label or it.label or A.ItemLabel(it.name)
    if res.status == 'forged' then A.Audit(src, 'forgery_presented', { item = it.name, serial = res.serial }, 2) end
    return true, { view = A.View(src, a), check = res }
end)

---------------------------------------------------------------------------
-- Beglaubigte Abschrift (Archivar mit archive.certify)
---------------------------------------------------------------------------
A.Callback('cCopy', function(src, id, targetRef, kind, ref)
    local a, err = A.At(src, id)
    if not a then return false, err end
    local ok, why = A.Has(src, C.Copy.Cap)
    if not ok then return false, why or 'no_capability' end
    local tSrc, tCid, tName = src, A.Cid(src), A.Name(src)
    if targetRef then
        tSrc, tCid, tName = A.Nearby(src, targetRef)
        if not tSrc then return false, 'target_not_present' end
    end
    local title, body, data
    if kind == 'record' then
        local r = MySQL.single.await('SELECT * FROM rm_archive_records WHERE id = ?', { RM.V.Int(ref, 1) or 0 })
        if not r then return false, 'unknown_record' end
        if r.category == 'sealed' and not (A.HasGrant and A.HasGrant(A.Cid(src), r.id)) then return false, 'record_sealed' end
        title = ('Abschrift Register Nr. %d: %s'):format(r.id, r.title)
        body = r.body
        data = { source = 'record', record = L.Int(r.id), category = r.category }
    elseif kind == 'document' then
        local it = A.SlotItem(tSrc, ref)
        if not it then return false, 'invalid_slot' end
        local chk = A.Check(it.metadata, it.name)
        if chk.status ~= 'valid' then return false, 'document_not_valid' end
        title = ('Abschrift: %s'):format(it.metadata.label or A.ItemLabel(it.name))
        body = ('%s. Inhaber: %s. Aussteller: %s (%s). Ausgestellt: %s. Seriennummer %s.'):format(it.metadata.description or '', chk.holder or '-', chk.issuer or '-',
            chk.issuerJob or '-', os.date('%d.%m.%Y', chk.issuedAt), chk.serial or '-')
        data = { source = 'document', serial = chk.serial, doc_type = chk.type }
    else
        return false, 'invalid_input'
    end
    if not RM.Bridge.CanCarryItem(tSrc, C.Copy.Item, 1) then return false, 'inventory_full' end
    if tSrc ~= src and not A.Ask(tSrc, 'Beglaubigte Abschrift', ('%s fuer %s anfertigen lassen?'):format(title, A.Money(C.Copy.Fee))) then return false, 'declined' end
    if not A.Charge(tSrc, C.Copy.Fee, 'archive_copy') then return false, 'customer_no_money' end
    local okU, whyU = A.Use(src, C.Copy.Cap)
    if not okU then
        A.Refund(tSrc, C.Copy.Fee, 'archive_copy_refund')
        return false, whyU or 'no_capability'
    end
    local okDoc, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, tSrc, C.Copy.Item, {
        type = 'certified_copy', holder_cid = tCid, holder = tName, issuer_cid = A.Cid(src), issuer = A.Name(src), issuer_job = C.Job, data = data,
    }, { label = title:sub(1, 64), description = (('Beglaubigt durch %s, %s. %s'):format(A.Name(src), a.label, body or '')):sub(1, 400) })
    if not okDoc then
        A.Refund(tSrc, C.Copy.Fee, 'archive_copy_refund')
        return false, serial or 'inventory_full'
    end
    A.Income(a.city, C.Copy.Fee, 'archive_copy')
    A.Audit(src, 'certified_copy', { target = tCid, kind = kind, serial = serial, source = data }, 1)
    if tSrc ~= src then RM.Notify(tSrc, ('Ihr habt eine beglaubigte Abschrift erhalten (%s).'):format(serial), 'success') end
    return okView(src, a, ('Abschrift ausgestellt (Nr. %s).'):format(serial))
end, { rate = 4, window = 15000 })

---------------------------------------------------------------------------
-- Exporte
---------------------------------------------------------------------------
exports('IsReady', function() return A.Ready end)

--- Hinterlegte Dokumente an einen Erben uebertragen (z. B. rm_church_legacy). Rueckgabe: Anzahl
exports('TransferDeposits', function(fromCid, toCid)
    if not A.Ready or type(fromCid) ~= 'string' or type(toCid) ~= 'string' or toCid == '' or fromCid == toCid then return 0 end
    local n = MySQL.update.await("UPDATE rm_archive_deposits SET cid = ? WHERE cid = ? AND status = 'stored'", { toCid, fromCid })
    if (n or 0) > 0 then A.Audit(nil, 'deposits_transferred', { from = fromCid, to = toCid, count = n, by = GetInvokingResource() }, 1) end
    return n or 0
end)

exports('DepositsOf', function(cid)
    if not A.Ready or type(cid) ~= 'string' then return {} end
    return MySQL.query.await("SELECT id, archive, item, label, serial, created_at FROM rm_archive_deposits WHERE cid = ? AND status = 'stored'", { cid }) or {}
end)

CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_archives.sql' }) then
        RM.Log('ERROR', 'rm_archives: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    A.Ready = true
    while true do
        if A.Maintain then
            local ok, e = pcall(A.Maintain)
            if not ok then RM.Log('ERROR', 'rm_archives: Wartung fehlgeschlagen: %s', tostring(e)) end
        end
        Wait(60000)
    end
end)
