--[[
    rm_archives :: server/journals.lua
    Tagebuch (Item document_journal): beim ersten Benutzen an den Charakter gebunden (Metadaten journal = id).
    Lesen darf, wer das Buch im Inventar hat; schreiben nur der Verfasser, bis er es versiegelt.
    Memoiren: Druck eines Tagebuchs als Buch (document_memoir, Inhalt als Abzug zum Druckzeitpunkt), Exemplar im Lesesaal.
]]

local A = Archive
local C = Config
local L = ArchiveLogic

local function journalItem(src, slot)
    local it = A.SlotItem(src, slot, C.Journal.Item)
    if not it then return nil, 'no_journal' end
    return it
end

local function loadJournal(id)
    local j = MySQL.single.await('SELECT * FROM rm_archive_journals WHERE id = ?', { id })
    if not j then return nil end
    j.pageList = MySQL.query.await('SELECT page, text FROM rm_archive_pages WHERE journal_id = ? ORDER BY page ASC', { id }) or {}
    return j
end

local function journalView(src, j, slot)
    local pages = {}
    for _, p in ipairs(j.pageList or {}) do pages[#pages + 1] = { page = L.Int(p.page), text = p.text } end
    return { slot = slot, id = L.Int(j.id), title = j.title, owner = j.owner_name, isOwner = j.owner_cid == A.Cid(src), sealed = L.Int(j.sealed) == 1,
        pages = pages, limits = { maxPages = C.Journal.MaxPages, pageMax = C.Journal.PageMax, titleMax = C.Journal.TitleMax } }
end

local function setMeta(src, it, j)
    local meta = it.metadata or {}
    meta.journal = L.Int(j.id)
    meta.label = ('%s (%s)'):format(j.title, j.owner_name):sub(1, 64)
    meta.description = L.Int(j.sealed) == 1 and ('Versiegeltes Tagebuch von %s.'):format(j.owner_name) or ('Tagebuch von %s.'):format(j.owner_name)
    RM.SafeExport('rm_core_bridge', 'SetItemMetadata', false, src, it.slot, meta)
end

--- Oeffnen (Item benutzen). Unbeschriebenes Tagebuch wird dem Charakter zugeordnet.
A.Callback('jOpen', function(src, slot)
    local it, err = journalItem(src, slot)
    if not it then return false, err end
    local cid = A.Cid(src)
    return RM.WithLock('archive:journal:slot:' .. src .. ':' .. it.slot, function()
        local id = L.Int(it.metadata.journal)
        local j = id > 0 and loadJournal(id) or nil
        if not j then
            local now = A.Now()
            local name = A.Name(src):sub(1, 64)
            local nid = MySQL.insert.await('INSERT INTO rm_archive_journals (owner_cid, owner_name, title, sealed, pages, created_at, updated_at) VALUES (?, ?, ?, 0, 0, ?, ?)',
                { cid, name, 'Tagebuch', now, now })
            if not nid then return false, 'db_error' end
            j = loadJournal(nid)
            setMeta(src, it, j)
        end
        return true, journalView(src, j, it.slot)
    end)
end, { rate = 6, window = 10000 })

local function ownJournal(src, slot)
    local it, err = journalItem(src, slot)
    if not it then return nil, err end
    local id = L.Int(it.metadata.journal)
    local j = id > 0 and loadJournal(id) or nil
    if not j then return nil, 'no_journal' end
    if j.owner_cid ~= A.Cid(src) then return nil, 'not_author' end
    return j, it
end

A.Callback('jWrite', function(src, slot, page, text)
    if not RM.Cooldown(src, 'archive_journal_write', C.Journal.WriteCooldownMs) then return false, 'rate_limited' end
    local j, it = ownJournal(src, slot)
    if not j then return false, it end
    return RM.WithLock('archive:journal:' .. j.id, function()
        j = loadJournal(j.id)
        local okP, p = L.PageOk(page, L.Int(j.pages), C.Journal.MaxPages, L.Int(j.sealed) == 1)
        if not okP then return false, p end
        local body = L.CleanText(text, C.Journal.PageMax)
        local now = A.Now()
        if not body then
            if p ~= L.Int(j.pages) then return false, 'empty_page' end
            MySQL.query.await('DELETE FROM rm_archive_pages WHERE journal_id = ? AND page = ?', { j.id, p })
            MySQL.update.await('UPDATE rm_archive_journals SET pages = ?, updated_at = ? WHERE id = ?', { p - 1, now, j.id })
        else
            MySQL.insert.await('INSERT INTO rm_archive_pages (journal_id, page, text, updated_at) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE text = VALUES(text), updated_at = VALUES(updated_at)',
                { j.id, p, body, now })
            MySQL.update.await('UPDATE rm_archive_journals SET pages = GREATEST(pages, ?), updated_at = ? WHERE id = ?', { p, now, j.id })
        end
        return true, { view = journalView(src, loadJournal(j.id), it.slot), result = { label = body and ('Seite %d gespeichert.'):format(p) or 'Seite entfernt.' } }
    end)
end, { rate = 10, window = 10000 })

A.Callback('jTitle', function(src, slot, title)
    local j, it = ownJournal(src, slot)
    if not j then return false, it end
    if L.Int(j.sealed) == 1 then return false, 'journal_sealed' end
    title = L.Clean(title, C.Journal.TitleMax)
    if not title then return false, 'invalid_title' end
    MySQL.update.await('UPDATE rm_archive_journals SET title = ?, updated_at = ? WHERE id = ?', { title, A.Now(), j.id })
    j = loadJournal(j.id)
    setMeta(src, it, j)
    return true, { view = journalView(src, j, it.slot), result = { label = 'Titel geaendert.' } }
end)

A.Callback('jSeal', function(src, slot)
    local j, it = ownJournal(src, slot)
    if not j then return false, it end
    local n = MySQL.update.await('UPDATE rm_archive_journals SET sealed = 1, updated_at = ? WHERE id = ? AND sealed = 0', { A.Now(), j.id })
    if (n or 0) ~= 1 then return false, 'journal_sealed' end
    j = loadJournal(j.id)
    setMeta(src, it, j)
    A.Audit(src, 'journal_sealed', { id = j.id })
    return true, { view = journalView(src, j, it.slot), result = { label = 'Tagebuch versiegelt. Es kann nicht mehr beschrieben werden.' } }
end)

---------------------------------------------------------------------------
-- Memoiren
---------------------------------------------------------------------------
function A.MyBooks(cid)
    local out = {}
    for _, b in ipairs(MySQL.query.await('SELECT id, title, copies, library, created_at FROM rm_archive_books WHERE author_cid = ? ORDER BY id DESC LIMIT 10', { cid }) or {}) do
        out[#out + 1] = { id = L.Int(b.id), title = b.title, copies = L.Int(b.copies), library = L.Int(b.library) == 1, createdAt = L.Int(b.created_at) }
    end
    return out
end

local function bookView(b)
    return { id = L.Int(b.id), title = b.title, author = b.author, createdAt = L.Int(b.created_at), pages = RM.JsonDecode(b.pages, {}) or {} }
end

A.Callback('bPrint', function(src, id, slot, copies)
    local a, err = A.At(src, id)
    if not a then return false, err end
    local j, it = ownJournal(src, slot)
    if not j then return false, it end
    local cost, n = L.PrintCost(copies, C.Memoir)
    if not cost then return false, 'invalid_copies' end
    local cid = A.Cid(src)
    return RM.WithLock('archive:print:' .. cid, function()
        if L.Int(j.pages) < C.Memoir.MinPages then return false, 'too_few_pages' end
        local last = L.Int(MySQL.scalar.await('SELECT MAX(created_at) FROM rm_archive_books WHERE author_cid = ?', { cid }))
        if last > 0 and A.Now() - last < C.Memoir.PrintCooldownMin * 60 then return false, 'print_cooldown' end
        if not RM.Bridge.CanCarryItem(src, C.Memoir.Item, n) then return false, 'inventory_full' end
        if not A.Charge(src, cost, 'archive_print') then return false, 'not_enough_money' end
        local pages = {}
        for _, p in ipairs(j.pageList) do pages[#pages + 1] = p.text end
        local bid = MySQL.insert.await('INSERT INTO rm_archive_books (journal_id, author_cid, author, title, pages, copies, library, archive, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { j.id, cid, j.owner_name, j.title, RM.JsonEncode(pages), n, C.Memoir.LibraryCopy and 1 or 0, a.id, A.Now() })
        if not bid then
            A.Refund(src, cost, 'archive_print_refund')
            return false, 'db_error'
        end
        local meta = { book = bid, label = ('%s (%s)'):format(j.title, j.owner_name):sub(1, 64), description = ('Memoiren von %s, gedruckt im %s.'):format(j.owner_name, a.label) }
        if not RM.Bridge.AddItem(src, C.Memoir.Item, n, meta, nil, 'archive_print') then
            MySQL.query.await('DELETE FROM rm_archive_books WHERE id = ?', { bid })
            A.Refund(src, cost, 'archive_print_refund')
            return false, 'inventory_full'
        end
        A.Income(a.city, cost, 'archive_print')
        A.Audit(src, 'print', { book = bid, journal = j.id, copies = n, cost = cost })
        return A.OkView(src, a, ('%d Exemplar(e) von "%s" gedruckt.'):format(n, j.title))
    end)
end, { rate = 3, window = 15000 })

--- Buch lesen (Item benutzen)
A.Callback('bOpen', function(src, slot)
    local it = A.SlotItem(src, slot, C.Memoir.Item)
    if not it then return false, 'no_book' end
    local b = MySQL.single.await('SELECT * FROM rm_archive_books WHERE id = ?', { L.Int(it.metadata.book) })
    if not b then return false, 'unknown_book' end
    return true, bookView(b)
end)

--- Lesesaal: Liste und Lesen
A.Callback('lList', function(src, id, page)
    local a, err = A.At(src, id)
    if not a then return false, err end
    local off, p = L.Offset(page, C.Records.PageSize)
    local rows = MySQL.query.await('SELECT id, title, author, created_at FROM rm_archive_books WHERE library = 1 ORDER BY id DESC LIMIT ? OFFSET ?', { C.Records.PageSize + 1, off }) or {}
    local out = {}
    for i, b in ipairs(rows) do if i <= C.Records.PageSize then out[#out + 1] = { id = L.Int(b.id), title = b.title, author = b.author, createdAt = L.Int(b.created_at) } end end
    return true, { page = p, more = #rows > C.Records.PageSize, books = out }
end)

A.Callback('lRead', function(src, id, bookId)
    local a, err = A.At(src, id)
    if not a then return false, err end
    local b = MySQL.single.await('SELECT * FROM rm_archive_books WHERE id = ? AND library = 1', { RM.V.Int(bookId, 1) or 0 })
    if not b then return false, 'unknown_book' end
    return true, bookView(b)
end)
