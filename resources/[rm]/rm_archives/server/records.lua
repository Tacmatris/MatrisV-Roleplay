--[[
    rm_archives :: server/records.lua
    Amtliche Register: Chronik, Protokoll, Register (oeffentlich lesbar im Archiv) und versiegelte Akten
    (Lesen nur mit archive.read_sealed und Gegenzeichnung; danach zeitlich begrenzte Leseberechtigung).
    Export AddRecord fuer andere Module (Wahlen, Kirchenbuch ...), mit ref gegen Doppel-Eintraege.
]]

local A = Archive
local C = Config
local L = ArchiveLogic
local RES = GetCurrentResourceName()

A.Grants = {}      -- cid -> { [recordId] = bis }
A.Signoffs = {}    -- signoffId -> { cid, record }

function A.HasGrant(cid, recordId)
    local g = A.Grants[cid]
    return g ~= nil and (g[L.Int(recordId)] or 0) > A.Now()
end
local function grant(cid, recordId)
    A.Grants[cid] = A.Grants[cid] or {}
    A.Grants[cid][L.Int(recordId)] = A.Now() + C.Records.GrantMinutes * 60
end

--- Eintrag anlegen. data = { category, city, title, body, author, author_cid, ref, source }. Rueckgabe: true, id | false, Grund
function A.AddRecord(data, source)
    if type(data) ~= 'table' then return false, 'invalid_input' end
    if not L.Category(data.category, C.Records.Categories) then return false, 'invalid_category' end
    local title = L.Clean(data.title, C.Records.TitleMax)
    local body = L.CleanText(data.body, C.Records.BodyMax)
    if not title or not body then return false, 'invalid_input' end
    local city = RM.V.Key(data.city, 32) or 'state'
    local ref = type(data.ref) == 'string' and data.ref ~= '' and data.ref:sub(1, 96) or nil
    local cols = 'category, city, title, body, author, author_cid, source, created_at'
    local params = { data.category, city, title, body, (L.Clean(data.author, 64) or ''), tostring(data.author_cid or ''):sub(1, 64), tostring(source or ''):sub(1, 48), A.Now() }
    if ref then cols = cols .. ', ref' params[#params + 1] = ref end
    local n = MySQL.update.await(('INSERT IGNORE INTO rm_archive_records (%s) VALUES (%s)'):format(cols, ('?, '):rep(#params - 1) .. '?'), params)
    if (n or 0) ~= 1 then
        if ref then
            local id = MySQL.scalar.await('SELECT id FROM rm_archive_records WHERE ref = ?', { ref })
            if id then return true, L.Int(id) end
        end
        return false, 'db_error'
    end
    local id = ref and MySQL.scalar.await('SELECT id FROM rm_archive_records WHERE ref = ?', { ref })
        or MySQL.scalar.await('SELECT id FROM rm_archive_records WHERE title = ? AND created_at >= ? ORDER BY id DESC LIMIT 1', { title, A.Now() - 5 })
    return true, L.Int(id)
end

exports('AddRecord', function(data)
    if not A.Ready then return false, 'not_ready' end
    return A.AddRecord(data, GetInvokingResource() or 'export')
end)

--- WHERE-Klausel ohne nil-Loecher in der Parameterliste. Rueckgabe: sql, params
local function whereOf(cat, city, like, publicOnly)
    local parts, params = {}, {}
    if publicOnly then parts[#parts + 1] = "category <> 'sealed'" end
    if cat then parts[#parts + 1] = 'category = ?' params[#params + 1] = cat end
    if city then parts[#parts + 1] = 'city = ?' params[#params + 1] = city end
    if like then
        parts[#parts + 1] = "(title LIKE ? OR (category <> 'sealed' AND body LIKE ?))"
        params[#params + 1] = like
        params[#params + 1] = like
    end
    return #parts > 0 and (' WHERE ' .. table.concat(parts, ' AND ')) or '', params
end

exports('GetRecords', function(filter)
    if not A.Ready then return {} end
    filter = type(filter) == 'table' and filter or {}
    local cat = L.Category(filter.category, C.Records.Categories) and filter.category ~= 'sealed' and filter.category or nil
    local where, params = whereOf(cat, RM.V.Key(filter.city, 32), nil, true)
    params[#params + 1] = RM.V.Int(filter.limit, 1, 100) or 20
    return MySQL.query.await('SELECT id, category, city, title, author, created_at FROM rm_archive_records' .. where .. ' ORDER BY id DESC LIMIT ?', params) or {}
end)

---------------------------------------------------------------------------
-- Callbacks (im Archiv)
---------------------------------------------------------------------------
A.Callback('rList', function(src, id, q)
    local a, err = A.At(src, id)
    if not a then return false, err end
    q = type(q) == 'table' and q or {}
    local cat = L.Category(q.category, C.Records.Categories) and q.category or nil
    local city = RM.V.Key(q.city, 32)
    local like = L.LikePattern(q.text, 40)
    local off, page = L.Offset(q.page, C.Records.PageSize)
    local where, params = whereOf(cat, city, like, false)
    params[#params + 1] = C.Records.PageSize + 1
    params[#params + 1] = off
    local rows = MySQL.query.await('SELECT id, category, city, title, author, created_at FROM rm_archive_records' .. where .. ' ORDER BY id DESC LIMIT ? OFFSET ?', params) or {}
    local cid = A.Cid(src)
    local out = {}
    for i, r in ipairs(rows) do
        if i <= C.Records.PageSize then
            out[#out + 1] = { id = L.Int(r.id), category = r.category, categoryLabel = C.Records.Categories[r.category].label, city = r.city, title = r.title,
                author = r.author, createdAt = L.Int(r.created_at), sealed = r.category == 'sealed' or nil, granted = r.category == 'sealed' and A.HasGrant(cid, r.id) or nil }
        end
    end
    return true, { page = page, more = #rows > C.Records.PageSize, records = out }
end, { rate = 10, window = 10000 })

A.Callback('rRead', function(src, id, recId)
    local a, err = A.At(src, id)
    if not a then return false, err end
    local r = MySQL.single.await('SELECT * FROM rm_archive_records WHERE id = ?', { RM.V.Int(recId, 1) or 0 })
    if not r then return false, 'unknown_record' end
    local cid = A.Cid(src)
    if r.category == 'sealed' and not A.HasGrant(cid, r.id) then
        local ok, why = A.Has(src, C.Records.SealedCap)
        if not ok and why ~= 'signoff_required' then return false, why or 'no_capability' end
        if why == 'signoff_required' then
            local okS, sid = RM.Jobs.RequestSignoff(src, C.Records.SealedCap, { summary = ('Versiegelte Akte Nr. %d einsehen: %s'):format(L.Int(r.id), r.title), record = L.Int(r.id) },
                RES .. ':signoff', { coords = RM.GetCoords(src) })
            if not okS then return false, sid end
            A.Signoffs[sid] = { cid = cid, record = L.Int(r.id) }
            A.Audit(src, 'sealed_requested', { record = r.id, signoff = sid }, 1)
            return false, 'signoff_requested'
        end
        local okU, whyU = A.Use(src, C.Records.SealedCap)
        if not okU then return false, whyU or 'no_capability' end
        grant(cid, r.id)
        A.Audit(src, 'sealed_read', { record = r.id }, 1)
    end
    return true, { id = L.Int(r.id), category = r.category, categoryLabel = C.Records.Categories[r.category].label, city = r.city, title = r.title, body = r.body,
        author = r.author, source = r.source, createdAt = L.Int(r.created_at) }
end)

--- Nur serverseitig
AddEventHandler(RES .. ':signoff', function(sid, rsrc, _, token, status)
    local s = A.Signoffs[sid]
    if not s then return end
    A.Signoffs[sid] = nil
    if status ~= 'approved' or not token then
        if rsrc then RM.Notify(rsrc, 'Die Einsicht in die versiegelte Akte wurde abgelehnt.', 'warning') end
        return
    end
    if not rsrc or A.Cid(rsrc) ~= s.cid then return end
    CreateThread(function()
        local okU, whyU = A.Use(rsrc, C.Records.SealedCap, { signoffToken = token })
        if not okU then return RM.Notify(rsrc, ('Einsicht nicht moeglich (%s).'):format(tostring(whyU)), 'error') end
        grant(s.cid, s.record)
        A.Audit(rsrc, 'sealed_read', { record = s.record, signoff = sid }, 1)
        RM.Notify(rsrc, ('Einsicht in Akte Nr. %d fuer %d Minuten freigegeben.'):format(s.record, C.Records.GrantMinutes), 'success', 8000)
    end)
end)

A.Callback('rWrite', function(src, id, input)
    local a, err = A.At(src, id)
    if not a then return false, err end
    if type(input) ~= 'table' then return false, 'invalid_input' end
    local ok, why = A.Has(src, C.Records.WriteCap)
    if not ok then return false, why or 'no_capability' end
    if not L.Category(input.category, C.Records.Categories) then return false, 'invalid_category' end
    if not L.Clean(input.title, C.Records.TitleMax) or not L.CleanText(input.body, C.Records.BodyMax) then return false, 'invalid_input' end
    local okU, whyU = A.Use(src, C.Records.WriteCap)
    if not okU then return false, whyU or 'no_capability' end
    local okR, rid = A.AddRecord({ category = input.category, city = a.city, title = input.title, body = input.body, author = A.Name(src), author_cid = A.Cid(src) }, 'player')
    if not okR then return false, rid end
    A.Audit(src, 'record_written', { id = rid, category = input.category }, 1)
    return A.OkView(src, a, ('Eintrag Nr. %d angelegt.'):format(rid))
end, { rate = 3, window = 15000 })

function A.Maintain()
    local now = A.Now()
    for cid, g in pairs(A.Grants) do
        for rid, untilAt in pairs(g) do if untilAt <= now then g[rid] = nil end end
        if next(g) == nil then A.Grants[cid] = nil end
    end
end
