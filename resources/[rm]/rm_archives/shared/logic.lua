--[[
    rm_archives :: shared/logic.lua
    Reine Logik (ohne Natives/Datenbank): Texte saeubern, Seiten, Kategorien, Suche, Druckkosten. Getestet in tests/test_teil9.lua.
]]

ArchiveLogic = {}
local L = ArchiveLogic

function L.Int(v)
    local n = math.tointeger(tonumber(v) or 0)
    if not n then n = math.floor(tonumber(v) or 0) end
    return n
end

function L.Clean(v, max)
    if type(v) ~= 'string' or not utf8.len(v) then return nil end
    local s = v:gsub('[%c<>]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(s)
    if not n or n == 0 then return nil end
    if n > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

--- Mehrzeiliger Text: Steuerzeichen (ausser Zeilenumbruch) und spitze Klammern raus, hoechstens zwei Leerzeilen am Stueck
function L.CleanText(v, max)
    if type(v) ~= 'string' or not utf8.len(v) then return nil end
    local s = v:gsub('\r', ''):gsub('[\0-\9\11-\31<>]', ' '):gsub('\n\n\n+', '\n\n'):gsub('^%s+', ''):gsub('%s+$', '')
    local n = utf8.len(s)
    if not n or n == 0 then return nil end
    if n > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

--- Seite schreiben erlaubt? page: 1..max; Neue Seite nur direkt nach der letzten.
function L.PageOk(page, count, max, sealed)
    page = math.tointeger(tonumber(page))
    if sealed then return false, 'journal_sealed' end
    if not page or page < 1 or page > max then return false, 'invalid_page' end
    if page > count + 1 then return false, 'skip_page' end
    return true, page
end

function L.Category(key, cats)
    if type(key) ~= 'string' then return nil end
    return cats[key]
end

--- Suchbegriff fuer LIKE (Wildcards entschaerft). Rueckgabe: Muster | nil
function L.LikePattern(q, max)
    q = L.Clean(q, max or 40)
    if not q or utf8.len(q) < 2 then return nil end
    return '%' .. q:gsub('[%%_\\]', '\\%0') .. '%'
end

function L.PrintCost(copies, cfg)
    copies = math.tointeger(tonumber(copies))
    if not copies or copies < 1 or copies > cfg.MaxCopies then return nil end
    return copies * cfg.PricePerCopy, copies
end

--- Darf das Item hinterlegt werden? meta = metadata
function L.Depositable(name, meta, extra)
    if type(name) ~= 'string' then return false end
    if extra[name] then return true end
    return type(meta) == 'table' and type(meta.rm_doc) == 'table' and type(meta.rm_seal) == 'string'
end

function L.Offset(page, size)
    page = math.max(1, math.min(1000, L.Int(page)))
    return (page - 1) * size, page
end
