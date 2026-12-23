--[[
    rm_core_bridge :: server/documents.lua
    Signierte Dokumente (Rezepte, Quittungen, Bescheide, Atteste, Totenscheine ...).

    Ein Dokument ist ein ox_inventory-Item (z.B. document_medical_note) mit Metadaten:
        {
          label = 'Rezept: Morphium', description = '...',
          rm_doc  = { type, serial, holder_cid, holder, issuer_cid, issuer, issuer_job, issued_at, valid_until, data = { ... } },
          rm_seal = HMAC-SHA256(Geheimnis, Itemname | kanonisches rm_doc)
        }
    * Das Siegel bindet Inhalt UND Itemname. Per Admin-Befehl oder Fremd-Script erzeugte bzw. veraenderte
      Dokumente fallen bei VerifyDocument als 'forged' / 'no_seal' auf (Forged-License-Bypass).
    * Register rm_documents: Widerruf ('revoked') und Einloesung ('redeemed'). Einloesung ist ein atomarer
      Zustandswechsel in der Datenbank -> eine duplizierte Kopie kann nicht ein zweites Mal eingeloest werden.
    * Anzeige-Texte (label/description) sind nicht Teil des Siegels; Pruefungen nutzen nur rm_doc.
]]

local CFG = Config.Documents
Docs = { secret = nil, cache = {} }

local STATUS_LABEL = {
    valid = 'gueltig', expired = 'abgelaufen', forged = 'gefaelscht', no_seal = 'ohne Siegel',
    not_document = 'kein Dokument', revoked = 'widerrufen', redeemed = 'bereits eingeloest', unavailable = 'nicht pruefbar',
}
Docs.StatusLabel = STATUS_LABEL

---------------------------------------------------------------------------
-- Kanonische Serialisierung (stabil gegen JSON-Roundtrip: 5.0 == 5)
---------------------------------------------------------------------------
local function canon(v)
    local t = type(v)
    if t == 'table' then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        local parts = {}
        for _, k in ipairs(keys) do
            local val = v[k]
            if val == nil then val = v[tonumber(k)] end
            parts[#parts + 1] = ('%q'):format(k) .. '=' .. canon(val)
        end
        return '{' .. table.concat(parts, ',') .. '}'
    elseif t == 'string' then
        return ('%q'):format(v)
    elseif t == 'number' then
        local i = math.tointeger(v)
        if i then return tostring(i) end
        return ('%.4f'):format(v)
    elseif t == 'boolean' then
        return v and 'true' or 'false'
    end
    return 'null'
end
Docs.Canon = canon

local function sealOf(item, doc)
    return RM.Crypto.Hmac(Docs.secret, tostring(item) .. '|' .. canon(doc))
end

---------------------------------------------------------------------------
-- Normalisierung
---------------------------------------------------------------------------
local function cleanScalar(v)
    local t = type(v)
    if t == 'string' then
        v = v:gsub('[%c]', ' ')
        if #v > 256 then v = v:sub(1, 256) end
        return v
    elseif t == 'number' then
        if v ~= v or v == math.huge or v == -math.huge then return nil end
        return math.tointeger(v) or tonumber(('%.4f'):format(v))
    elseif t == 'boolean' then
        return v
    end
    return nil
end

local function newSerial()
    -- RM-XXXX-XXXX-XXXX (hex, 12 Zeichen Entropie aus RM.Crypto.Token)
    local t = RM.Crypto.Token():upper()
    return ('RM-%s-%s-%s'):format(t:sub(1, 4), t:sub(5, 8), t:sub(9, 12))
end

--- doc: type, holder_cid, holder, issuer_cid, issuer, issuer_job, valid_days | valid_until, data
local function normDoc(doc)
    if type(doc) ~= 'table' then return nil, 'invalid_document' end
    local dtype = RM.V.Key(doc.type, 32)
    if not dtype then return nil, 'invalid_type' end
    local now = os.time()
    local validUntil = 0
    if doc.valid_until ~= nil and doc.valid_until ~= false then
        validUntil = RM.V.Int(doc.valid_until, now + 60, now + 3650 * 86400)
        if not validUntil then return nil, 'invalid_validity' end
    elseif doc.valid_days ~= nil and doc.valid_days ~= false then
        local days = RM.V.Int(doc.valid_days, 1, 3650)
        if not days then return nil, 'invalid_validity' end
        validUntil = now + days * 86400
    end
    local data = {}
    if doc.data ~= nil then
        if type(doc.data) ~= 'table' then return nil, 'invalid_data' end
        local n = 0
        for k, v in pairs(doc.data) do
            if type(k) ~= 'string' or #k > 32 or not k:match('^[%a_][%w_]*$') then return nil, 'invalid_data' end
            local c = cleanScalar(v)
            if c == nil then return nil, 'invalid_data' end
            n = n + 1
            if n > CFG.MaxDataFields then return nil, 'invalid_data' end
            data[k] = c
        end
    end
    return {
        type = dtype,
        serial = newSerial(),
        holder_cid = RM.V.Str(tostring(doc.holder_cid or ''), 64) or '',
        holder = RM.V.Text(doc.holder, 64) or '',
        issuer_cid = RM.V.Str(tostring(doc.issuer_cid or ''), 64) or '',
        issuer = RM.V.Text(doc.issuer, 64) or '',
        issuer_job = RM.V.Key(doc.issuer_job, 64) or '',
        issued_at = now,
        valid_until = validUntil,
        data = data,
    }
end

---------------------------------------------------------------------------
-- Geheimnis
---------------------------------------------------------------------------
function Docs.Init()
    local s = GetConvar(CFG.SecretConvar, '')
    local good, why = RM.Crypto.CheckSecret(s, CFG.MinSecretLength)
    if good then
        Docs.secret = s
        Docs.secretSource = 'convar'
        RM.Log('INFO', 'Dokument-Siegel: Geheimnis aus Convar %s', CFG.SecretConvar)
        return true
    end
    if #s > 0 then
        -- Platzhalter aus der Vorlage oder zu schwach: nie verwenden, sonst waeren Siegel faelschbar
        RM.Log('ERROR', 'Convar %s wird ignoriert (%s). Mindestens %d zufaellige Zeichen eintragen, nicht den Platzhalter.', CFG.SecretConvar, why, CFG.MinSecretLength)
        Docs.secretRejected = why
    end
    Docs.secretSource = 'database'
    local row = MySQL.single.await('SELECT v FROM rm_kv WHERE namespace = ? AND k = ?', { 'bridge', 'document_secret' })
    if not (row and type(row.v) == 'string' and #row.v >= CFG.MinSecretLength) then
        local gen = RM.Crypto.Token() .. RM.Crypto.Token()
        -- "v = v": bei gleichzeitigem Start nie ein bestehendes Geheimnis ueberschreiben
        MySQL.insert.await('INSERT INTO rm_kv (namespace, k, v) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE v = v',
            { 'bridge', 'document_secret', gen })
        row = MySQL.single.await('SELECT v FROM rm_kv WHERE namespace = ? AND k = ?', { 'bridge', 'document_secret' })
        RM.Log('WARN', 'Dokument-Siegel: neues Geheimnis in rm_kv erzeugt. Empfehlung: set %s "<geheim>" in der server.cfg.', CFG.SecretConvar)
    end
    if not (row and type(row.v) == 'string' and #row.v >= CFG.MinSecretLength) then
        RM.Log('ERROR', 'Dokument-Siegel: kein Geheimnis verfuegbar - Dokumente sind deaktiviert.')
        return false
    end
    Docs.secret = row.v
    return true
end

---------------------------------------------------------------------------
-- Register / Status
---------------------------------------------------------------------------
local function cacheSet(serial, status)
    Docs.cache[serial] = { status = status, t = os.time() }
end

function Docs.GetStatus(serial)
    if type(serial) ~= 'string' or #serial > 24 then return nil end
    local c = Docs.cache[serial]
    if c and os.time() - c.t < CFG.CacheSeconds then return c.status end
    local st = MySQL.scalar.await('SELECT status FROM rm_documents WHERE serial = ?', { serial })
    st = st or 'unknown'
    cacheSet(serial, st)
    return st
end

--- Signiert ein Dokument und traegt es ins Register ein, ohne Item zu erzeugen.
--- Rueckgabe: true, metadata, serial | false, Grund
function Docs.Sign(item, doc, opts)
    opts = type(opts) == 'table' and opts or {}
    if not Docs.secret then return false, 'documents_unavailable' end
    item = Inv.V.Item(item)
    if not item then return false, 'invalid_item' end
    local d, err = normDoc(doc)
    if not d then return false, err end
    local meta = {
        label = RM.V.Text(opts.label or doc.label, 64),
        description = RM.V.Text(opts.description or doc.description, 400),
        rm_doc = d,
        rm_seal = sealOf(item, d),
    }
    local ok = MySQL.insert.await([[INSERT INTO rm_documents
        (serial, item, doc_type, holder_cid, issuer_cid, issuer_job, resource, data, status, issued_at, valid_until)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'valid', ?, ?)]], {
        d.serial, item, d.type, d.holder_cid, d.issuer_cid, d.issuer_job, Bridge.InvokingResource(),
        RM.JsonEncode(d.data), d.issued_at, d.valid_until,
    })
    if not ok then return false, 'db_error' end
    cacheSet(d.serial, 'valid')
    return true, meta, d.serial
end

--- Erzeugt ein signiertes Dokument-Item im Inventar `inv` (Spieler-ID oder Lager).
--- Rueckgabe: true, serial, metadata | false, Grund
function Docs.Issue(inv, item, doc, opts)
    local ok, meta, serial = Docs.Sign(item, doc, opts)
    if not ok then return false, meta end
    local okAdd, why = Inv.AddItem(inv, item, 1, meta, nil, 'document:' .. meta.rm_doc.type)
    if not okAdd then
        MySQL.update.await('DELETE FROM rm_documents WHERE serial = ?', { serial })
        Docs.cache[serial] = nil
        return false, why
    end
    Bridge.Audit(tonumber(inv), 'documents', 'issue', {
        serial = serial, item = item, type = meta.rm_doc.type, holder = meta.rm_doc.holder_cid, issuer = meta.rm_doc.issuer_cid,
    }, 0)
    return true, serial, meta
end

--- Prueft Metadaten eines Dokument-Items. Rueckgabe: status, rm_doc (Kopie)
--- status: valid | expired | forged | no_seal | not_document | revoked | redeemed | unavailable
function Docs.Verify(metadata, item)
    if type(metadata) ~= 'table' or type(metadata.rm_doc) ~= 'table' then return 'not_document', nil end
    local d = metadata.rm_doc
    if type(metadata.rm_seal) ~= 'string' then return 'no_seal', RM.DeepCopy(d) end
    if not Docs.secret then return 'unavailable', RM.DeepCopy(d) end
    if not RM.Crypto.Equals(sealOf(item, d), metadata.rm_seal) then return 'forged', RM.DeepCopy(d) end
    local st = Docs.GetStatus(d.serial)
    if st == 'revoked' then return 'revoked', RM.DeepCopy(d) end
    if st == 'redeemed' then return 'redeemed', RM.DeepCopy(d) end
    local vu = tonumber(d.valid_until) or 0
    if vu > 0 and os.time() > vu then return 'expired', RM.DeepCopy(d) end
    return 'valid', RM.DeepCopy(d)
end

local function matches(d, filter)
    if not filter then return true end
    if filter.type and d.type ~= filter.type then return false end
    if filter.holder_cid and d.holder_cid ~= filter.holder_cid then return false end
    if type(filter.data) == 'table' then
        for k, v in pairs(filter.data) do
            if type(d.data) ~= 'table' or d.data[k] ~= v then return false end
        end
    end
    return true
end

--- Sucht Dokumente eines Typs im Inventar und prueft jedes.
--- filter: { type, holder_cid, data = { k = v }, status = 'valid' }
--- Rueckgabe: Liste { slot, item, status, statusLabel, doc, label }
function Docs.Find(inv, item, filter)
    local out = {}
    item = Inv.V.Item(item)
    if not item then return out end
    local slots = Inv.SearchItems(inv, 'slots', item)
    if type(slots) ~= 'table' then return out end
    for _, s in pairs(slots) do
        if type(s) == 'table' and type(s.metadata) == 'table' and type(s.metadata.rm_doc) == 'table' then
            local status, d = Docs.Verify(s.metadata, s.name or item)
            if d and matches(d, filter) and (not (filter and filter.status) or filter.status == status) then
                out[#out + 1] = {
                    slot = s.slot, item = s.name or item, status = status, statusLabel = STATUS_LABEL[status] or status,
                    doc = d, label = s.metadata.label,
                }
            end
        end
    end
    table.sort(out, function(a, b) return (a.doc.issued_at or 0) > (b.doc.issued_at or 0) end)
    return out
end

--- Zwei-Phasen-Einloesung, Phase 1: reserviert ein gueltiges Dokument atomar (valid -> redeemed).
--- Eine zweite Kopie desselben Dokuments (Dupe) scheitert hier. Rueckgabe: true | false, Grund
function Docs.Reserve(serial, note)
    if type(serial) ~= 'string' or #serial > 24 then return false, 'invalid_serial' end
    local affected = MySQL.update.await(
        "UPDATE rm_documents SET status = 'redeemed', status_note = ? WHERE serial = ? AND status = 'valid'",
        { tostring(note or ''):sub(1, 128), serial })
    if (affected or 0) ~= 1 then
        Docs.cache[serial] = nil
        return false, 'document_not_redeemable'
    end
    cacheSet(serial, 'redeemed')
    return true
end

--- Phase 1 rueckgaengig machen (z.B. Zahlung fehlgeschlagen)
function Docs.Release(serial)
    if type(serial) ~= 'string' or #serial > 24 then return false end
    MySQL.update.await("UPDATE rm_documents SET status = 'valid', status_note = '' WHERE serial = ? AND status = 'redeemed'", { serial })
    cacheSet(serial, 'valid')
    return true
end

--- Loest ein gueltiges Dokument ein (atomar) und entfernt das Item aus dem Slot.
--- Rueckgabe: true | false, Grund
function Docs.Redeem(inv, item, slot, serial, note)
    item = Inv.V.Item(item)
    slot = RM.V.Int(slot, 1, 1000)
    if not item or not slot or type(serial) ~= 'string' then return false, 'invalid_args' end
    local ok, why = Docs.Reserve(serial, note)
    if not ok then
        Bridge.Audit(tonumber(inv), 'security', 'document_redeem_rejected', { serial = serial, item = item }, 2)
        return false, why
    end
    local okRm, whyRm = Inv.RemoveItem(inv, item, 1, nil, slot, 'document_redeem')
    if not okRm then
        Docs.Release(serial)
        return false, whyRm or 'remove_failed'
    end
    Bridge.Audit(tonumber(inv), 'documents', 'redeem', { serial = serial, item = item, note = note }, 0)
    return true
end

function Docs.Revoke(serial, note, actorSrc)
    if type(serial) ~= 'string' or #serial > 24 then return false, 'invalid_serial' end
    local affected = MySQL.update.await("UPDATE rm_documents SET status = 'revoked', status_note = ? WHERE serial = ? AND status <> 'revoked'",
        { tostring(note or ''):sub(1, 128), serial })
    if (affected or 0) < 1 then return false, 'not_found' end
    cacheSet(serial, 'revoked')
    Bridge.Audit(tonumber(actorSrc), 'documents', 'revoke', { serial = serial, note = note }, 1)
    return true
end

function Docs.Get(serial)
    if type(serial) ~= 'string' or #serial > 24 then return nil end
    local row = MySQL.single.await('SELECT * FROM rm_documents WHERE serial = ?', { serial })
    if row then row.data = RM.JsonDecode(row.data, {}) end
    return row
end

--- Register-Auszug einer Person (z.B. Personenakte). docType optional.
function Docs.List(holderCid, docType, limit)
    holderCid = RM.V.Str(tostring(holderCid or ''), 64)
    if not holderCid then return {} end
    limit = RM.V.Int(limit, 1, 200) or 50
    local rows
    if docType then
        rows = MySQL.query.await('SELECT serial, item, doc_type, issuer_cid, issuer_job, status, issued_at, valid_until, data FROM rm_documents WHERE holder_cid = ? AND doc_type = ? ORDER BY issued_at DESC LIMIT ?',
            { holderCid, tostring(docType), limit })
    else
        rows = MySQL.query.await('SELECT serial, item, doc_type, issuer_cid, issuer_job, status, issued_at, valid_until, data FROM rm_documents WHERE holder_cid = ? ORDER BY issued_at DESC LIMIT ?',
            { holderCid, limit })
    end
    rows = rows or {}
    for _, r in ipairs(rows) do r.data = RM.JsonDecode(r.data, {}) end
    return rows
end

Bridge.Export('SignDocument', Docs.Sign)
Bridge.Export('IssueDocument', Docs.Issue)
Bridge.Export('VerifyDocument', Docs.Verify)
Bridge.Export('FindDocuments', Docs.Find)
Bridge.Export('RedeemDocument', Docs.Redeem)
Bridge.Export('ReserveDocument', Docs.Reserve)
Bridge.Export('ReleaseDocument', Docs.Release)
Bridge.Export('RevokeDocument', Docs.Revoke)
Bridge.Export('GetDocument', Docs.Get)
Bridge.Export('ListDocuments', Docs.List)
Bridge.Export('GetDocumentStatusLabel', function(status) return STATUS_LABEL[status] or tostring(status) end)
