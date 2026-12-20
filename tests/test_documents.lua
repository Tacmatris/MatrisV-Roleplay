-- Tests: rm_core_bridge/server/documents.lua (Siegel, Faelschungs-Erkennung, Zwei-Phasen-Einloesung gegen Dupes)
SetTestResource('rm_core_bridge')
local B = 'resources/[rm]/rm_core_bridge/'

-- In-Memory-Datenbank fuer rm_kv + rm_documents
local db = { kv = {}, docs = {} }
local function q(sql) return sql:gsub('%s+', ' ') end
MySQL = {
    single = { await = function(sql, p)
        sql = q(sql)
        if sql:find('FROM rm_kv') then local v = db.kv[p[1] .. '|' .. p[2]] return v and { v = v } or nil end
        if sql:find('SELECT %* FROM rm_documents') then return db.docs[p[1]] end
    end },
    scalar = { await = function(sql, p)
        if q(sql):find('SELECT status FROM rm_documents') then return db.docs[p[1]] and db.docs[p[1]].status or nil end
    end },
    insert = { await = function(sql, p)
        sql = q(sql)
        if sql:find('INTO rm_kv') then
            local k = p[1] .. '|' .. p[2]
            if not db.kv[k] then db.kv[k] = p[3] end
            return 1
        end
        if sql:find('INTO rm_documents') then
            if db.docs[p[1]] then return nil end
            db.docs[p[1]] = { serial = p[1], item = p[2], doc_type = p[3], holder_cid = p[4], status = 'valid' }
            return 1
        end
    end },
    update = { await = function(sql, p)
        sql = q(sql)
        if sql:find("status = 'redeemed'") and sql:find("status = 'valid'$") then
            local d = db.docs[p[2]]
            if d and d.status == 'valid' then d.status = 'redeemed' return 1 end
            return 0
        end
        if sql:find("SET status = 'valid'") then
            local d = db.docs[p[1]]
            if d and d.status == 'redeemed' then d.status = 'valid' return 1 end
            return 0
        end
        if sql:find("SET status = 'revoked'") then
            local d = db.docs[p[2]]
            if d and d.status ~= 'revoked' then d.status = 'revoked' return 1 end
            return 0
        end
        if sql:find('DELETE FROM rm_documents') then db.docs[p[1]] = nil return 1 end
        return 0
    end },
    query = { await = function() return {} end },
}
function GetConvar(_, def) return def end
local now = 1700000000
local realTime = os.time
os.time = function() return now end

dofile(B .. 'config.lua')
dofile(B .. 'lib/shared.lua')
dofile(B .. 'lib/server.lua')
dofile(B .. 'server/core.lua')
function Bridge.Audit() end
dofile(B .. 'server/inventory.lua')
dofile(B .. 'server/documents.lua')
Config.Documents.CacheSeconds = 0

print('== documents')
Check('Init erzeugt Geheimnis', Docs.Init() == true and #Docs.secret >= 32)
local first = Docs.secret
Docs.secret = nil
Docs.Init()
Check('Init behaelt bestehendes Geheimnis', Docs.secret == first)

local base = {
    type = 'prescription', holder_cid = 'C7', holder = 'Ada Lovelace', issuer_cid = 'D1', issuer = 'Dr. Holliday',
    issuer_job = 'doctor', valid_days = 3, data = { item = 'tonic_morphine', qty = 2 },
}
local ok, meta, serial = Docs.Sign('document_medical_note', base)
Check('Sign ok', ok == true and type(meta) == 'table' and serial:match('^RM%-%w%w%w%w%-%w%w%w%w%-%w%w%w%w$') ~= nil, tostring(serial))
Check('Register-Eintrag', db.docs[serial] and db.docs[serial].status == 'valid')
Check('Verify gueltig', Docs.Verify(meta, 'document_medical_note') == 'valid')

-- JSON-Roundtrip (5 vs 5.0) bricht das Siegel nicht
local rt = RM.DeepCopy(meta)
rt.rm_doc.data.qty = 2.0
rt.rm_doc.issued_at = rt.rm_doc.issued_at + 0.0
Check('Verify nach Zahl-Roundtrip', Docs.Verify(rt, 'document_medical_note') == 'valid')

-- Faelschungen (Forged-License-Bypass)
local f1 = RM.DeepCopy(meta)
f1.rm_doc.data.qty = 20
Check('Menge manipuliert -> forged', Docs.Verify(f1, 'document_medical_note') == 'forged')
local f2 = RM.DeepCopy(meta)
f2.rm_doc.holder_cid = 'C8'
Check('Inhaber manipuliert -> forged', Docs.Verify(f2, 'document_medical_note') == 'forged')
local f3 = RM.DeepCopy(meta)
f3.rm_doc.valid_until = f3.rm_doc.valid_until + 86400 * 365
Check('Gueltigkeit verlaengert -> forged', Docs.Verify(f3, 'document_medical_note') == 'forged')
Check('Anderes Item mit gleichem Siegel -> forged', Docs.Verify(meta, 'document_hunting_license') == 'forged')
local f4 = RM.DeepCopy(meta)
f4.rm_seal = nil
Check('Siegel entfernt -> no_seal', Docs.Verify(f4, 'document_medical_note') == 'no_seal')
Check('Kein Dokument', Docs.Verify({ label = 'x' }, 'document_medical_note') == 'not_document')
local f5 = RM.DeepCopy(meta)
f5.label = 'Rezept: 100x Morphium'
Check('Anzeigetext aendern bricht Siegel nicht (nur Anzeige)', Docs.Verify(f5, 'document_medical_note') == 'valid')
local f6 = RM.DeepCopy(meta)
f6.rm_seal = f6.rm_seal:upper()
Check('Siegel Gross/Klein -> forged', Docs.Verify(f6, 'document_medical_note') == 'forged')

-- Ablauf
now = now + 4 * 86400
Check('Abgelaufen', Docs.Verify(meta, 'document_medical_note') == 'expired')
now = now - 4 * 86400

-- Zwei-Phasen-Einloesung (Dupe-Schutz): zweite Kopie scheitert
Check('Reserve 1', Docs.Reserve(serial, 'shop') == true)
Check('Reserve 2 (Dupe) scheitert', select(2, Docs.Reserve(serial, 'shop')) == 'document_not_redeemable')
Check('Verify nach Einloesung', Docs.Verify(meta, 'document_medical_note') == 'redeemed')
Docs.Release(serial)
Check('Release macht wieder gueltig', Docs.Verify(meta, 'document_medical_note') == 'valid')

-- Redeem mit fehlschlagendem Entfernen -> Reservierung wird zurueckgenommen
local realRemove = Inv.RemoveItem
Inv.RemoveItem = function() return false, 'not_enough_items' end
local okR, whyR = Docs.Redeem(1, 'document_medical_note', 3, serial, 'shop')
Check('Redeem: Entfernen scheitert -> Fehler', okR == false and whyR == 'not_enough_items')
Check('Redeem: danach weiter gueltig', db.docs[serial].status == 'valid')
Inv.RemoveItem = function() return true end
Check('Redeem ok', Docs.Redeem(1, 'document_medical_note', 3, serial, 'shop') == true)
Check('Redeem: zweites Mal scheitert', Docs.Redeem(1, 'document_medical_note', 4, serial, 'shop') == false)
Inv.RemoveItem = realRemove

-- Widerruf
local _, meta2, serial2 = Docs.Sign('document_hunting_license', { type = 'hunting_license', holder_cid = 'C9', data = { region = 'new_hanover' } })
Check('Revoke', Docs.Revoke(serial2, 'eingezogen', 1) == true)
Check('Verify widerrufen', Docs.Verify(meta2, 'document_hunting_license') == 'revoked')
Check('Revoke doppelt -> not_found', select(2, Docs.Revoke(serial2, 'x', 1)) == 'not_found')

-- Eingaben
Check('Sign: ungueltiger Typ', select(2, Docs.Sign('document_x', { type = 'Bad Type!' })) == 'invalid_type')
Check('Sign: ungueltige Datenfelder', select(2, Docs.Sign('document_x', { type = 'x', data = { ['bad key'] = 1 } })) == 'invalid_data')
Check('Sign: Tabelle als Datenwert', select(2, Docs.Sign('document_x', { type = 'x', data = { a = { 1 } } })) == 'invalid_data')
local many = {}
for i = 1, 17 do many['k' .. i] = i end
Check('Sign: zu viele Felder', select(2, Docs.Sign('document_x', { type = 'x', data = many })) == 'invalid_data')
Check('Sign: Gueltigkeit unsinnig', select(2, Docs.Sign('document_x', { type = 'x', valid_days = 0 })) == 'invalid_validity')
Docs.secret = nil
Check('Sign ohne Geheimnis', select(2, Docs.Sign('document_x', { type = 'x' })) == 'documents_unavailable')
Check('Verify ohne Geheimnis', Docs.Verify(meta, 'document_medical_note') == 'unavailable')
Docs.secret = first
os.time = realTime
