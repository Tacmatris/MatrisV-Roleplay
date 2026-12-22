--[[
    rm_photography :: server/paper.lua
    Zeitung: Ausgabe veroeffentlichen (press.publish, Quote ueber den Job-Creator), Zeitungsstand (Kauf -> signiertes
    document_newspaper mit Ausgabe-Nummer), Lesen der eigenen Zeitungen aus der Datenbank.
    Fotos einer Ausgabe muessen gueltige Fotografien im Inventar der Redakteurin bzw. des Redakteurs sein (Seriennummer).
]]

Paper = {}
local N = Paper
local P = Photo
local C = Config
local CP = Config.Paper
local I = Config.Items
local L = PhotoLogic
local RES = GetCurrentResourceName()

local StandById = {}
for _, s in ipairs(CP.Stands) do StandById[s.id] = s end

local cache = {}   -- id -> Ausgabe

local function fromRow(r)
    return { id = tonumber(r.id), number = tonumber(r.number), headline = r.headline, subline = r.subline, articles = RM.JsonDecode(r.articles, {}) or {},
        photos = RM.JsonDecode(r.photos, {}) or {}, price = tonumber(r.price), by = r.published_name, createdAt = tonumber(r.created_at), sold = tonumber(r.sold) or 0 }
end

function N.Get(id)
    id = tonumber(id)
    if not id then return nil end
    if cache[id] then return cache[id] end
    local r = MySQL.single.await('SELECT * FROM rm_news_editions WHERE id = ?', { id })
    if not r then return nil end
    cache[id] = fromRow(r)
    return cache[id]
end

function N.Latest()
    local id = MySQL.scalar.await('SELECT id FROM rm_news_editions ORDER BY number DESC LIMIT 1')
    return id and N.Get(id) or nil
end

function N.Recent(n)
    local out = {}
    for i, r in ipairs(MySQL.query.await('SELECT id, number, headline, price, published_name, created_at, sold FROM rm_news_editions ORDER BY number DESC LIMIT ?', { n }) or {}) do
        out[i] = { id = tonumber(r.id), number = tonumber(r.number), headline = r.headline, price = tonumber(r.price), by = r.published_name,
            createdAt = tonumber(r.created_at), sold = tonumber(r.sold) or 0 }
    end
    return out
end

local function front(e)
    if not e then return nil end
    local photos = {}
    for i, p in ipairs(e.photos) do photos[i] = { place = p.place, subjects = p.subjects, caption = p.caption, by = p.by, taken = p.taken } end
    return { id = e.id, number = e.number, headline = e.headline, subline = e.subline, price = e.price, createdAt = e.createdAt, photos = photos,
        teaser = e.articles[1] and e.articles[1].title or nil }
end

---------------------------------------------------------------------------
-- Veroeffentlichen (press.publish)
---------------------------------------------------------------------------
P.Callback('pPublish', function(src, studioId, input)
    local s, err = P.AtStudio(src, studioId)
    if not s then return false, err end
    if not P.Has(src, 'press.publish') then return false, 'no_capability' end
    local v, why = L.ValidEdition(input, CP)
    if not v then return false, why end
    local mine = {}
    for _, ph in ipairs(P.MyPhotos(src)) do if ph.status == 'valid' then mine[ph.serial] = ph end end
    local photos = {}
    for _, serial in ipairs(v.photos) do
        local ph = mine[serial]
        if not ph then return false, 'photo_not_valid' end
        photos[#photos + 1] = { serial = serial, place = ph.place, subjects = ph.subjects, caption = ph.caption, by = ph.by, taken = ph.taken, kind = ph.kind }
    end
    local okU, whyU = P.Use(src, 'press.publish')
    if not okU then return false, whyU end
    return RM.WithLock('photo:publish', function()
        local number = (tonumber(MySQL.scalar.await('SELECT MAX(number) FROM rm_news_editions')) or 0) + 1
        local id = MySQL.insert.await([[INSERT INTO rm_news_editions (number, headline, subline, articles, photos, price, published_by, published_name, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)]], { number, v.headline, v.subline, RM.JsonEncode(v.articles), RM.JsonEncode(photos), v.price, P.Cid(src), P.Name(src), P.Now() })
        if not id then return false, 'db_error' end
        cache[id] = nil
        local msg = ('%s Nr. %d: %s'):format(C.Outlet, number, v.headline)
        for _, p in ipairs(GetPlayers()) do RM.Notify(tonumber(p), msg .. ' - jetzt am Zeitungsstand.', 'info', 9000) end
        P.Audit(src, 'publish', { edition = id, number = number, photos = #photos, price = v.price }, 1)
        GlobalState.rm_paper = { id = id, number = number, headline = v.headline }
        return true, { view = P.StudioView(src, s), result = { label = ('Ausgabe Nr. %d ist erschienen.'):format(number) } }
    end)
end, { rate = 2, window = 20000 })

---------------------------------------------------------------------------
-- Zeitungsstand
---------------------------------------------------------------------------
local lastBuy = {}

local function atStand(src, id)
    local s = StandById[RM.V.Key(id, 32) or '']
    if not s then return nil, 'invalid_stand' end
    if not RM.IsNear(src, s.coords, C.Radius + 1.5) then return nil, 'not_at_stand' end
    return s
end

local function standView(src, s)
    local list = N.Recent(CP.ArchiveEditions)
    return { stand = s.id, label = s.label, outlet = C.Outlet, front = front(N.Latest()), archive = list,
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash') or 0, now = P.Now() }
end

P.Callback('pStand', function(src, id)
    local s, err = atStand(src, id)
    if not s then return false, err end
    return true, standView(src, s)
end)

P.Callback('pBuy', function(src, id, editionId)
    local s, err = atStand(src, id)
    if not s then return false, err end
    local cid = P.Cid(src)
    if not cid then return false, 'not_loaded' end
    local now = GetGameTimer()
    if (lastBuy[src] or 0) > now then return false, 'rate_limited' end
    lastBuy[src] = now + CP.BuyCooldownSeconds * 1000
    local e
    if editionId ~= nil and editionId ~= false then
        e = N.Get(RM.V.Int(editionId, 1, 2 ^ 31))
        local inArchive = false
        for _, r in ipairs(N.Recent(CP.ArchiveEditions)) do if e and r.id == e.id then inArchive = true end end
        if not inArchive then return false, 'invalid_edition' end
    else
        e = N.Latest()
    end
    if not e then return false, 'no_edition' end
    if not RM.Bridge.RemoveMoney(src, e.price, 'cash', 'newspaper_buy') then return false, 'not_enough_money' end
    local okD, serial = RM.SafeExport('rm_core_bridge', 'IssueDocument', false, src, I.Paper, {
        type = 'newspaper', holder_cid = cid, holder = P.Name(src), issuer_job = C.Job,
        data = { edition = e.id, number = e.number, headline = e.headline:sub(1, 200), outlet = C.Outlet },
    }, { label = ('%s Nr. %d'):format(C.Outlet, e.number), description = e.headline })
    if not okD then
        RM.Bridge.AddMoney(src, e.price, 'cash', 'newspaper_refund')
        return false, serial
    end
    local tax = P.Income(s.city, e.price, CP.TaxKind, 'newspaper_sale')
    MySQL.update.await('UPDATE rm_news_editions SET sold = sold + 1 WHERE id = ?', { e.id })
    MySQL.insert.await('INSERT INTO rm_news_sales (edition_id, cid, stand, price, tax, serial, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)', { e.id, cid, s.id, e.price, tax, serial, P.Now() })
    e.sold = e.sold + 1
    return true, { view = standView(src, s), result = { label = ('Nr. %d gekauft.'):format(e.number) } }
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Lesen (/zeitung): nur Ausgaben, die man als gueltige Zeitung bei sich traegt
---------------------------------------------------------------------------
local function myPapers(src)
    local out, seen = {}, {}
    for _, d in ipairs(RM.SafeExport('rm_core_bridge', 'FindDocuments', {}, src, I.Paper, { type = 'newspaper' }) or {}) do
        local data = d.doc and d.doc.data or {}
        local eid = tonumber(data.edition)
        if eid and not seen[eid] then
            seen[eid] = true
            out[#out + 1] = { edition = eid, number = tonumber(data.number), headline = data.headline, status = d.status, statusLabel = d.statusLabel }
        end
    end
    table.sort(out, function(a, b) return (a.number or 0) > (b.number or 0) end)
    return out
end

P.Callback('pPapers', function(src)
    return true, { papers = myPapers(src), outlet = C.Outlet, now = P.Now() }
end)

P.Callback('pRead', function(src, editionId)
    editionId = RM.V.Int(editionId, 1, 2 ^ 31)
    local held = false
    for _, p in ipairs(myPapers(src)) do if p.edition == editionId and p.status == 'valid' then held = true end end
    if not held then return false, 'no_paper' end
    local e = N.Get(editionId)
    if not e then return false, 'invalid_edition' end
    return true, { id = e.id, number = e.number, outlet = C.Outlet, headline = e.headline, subline = e.subline, articles = e.articles, photos = front(e).photos,
        by = e.by, createdAt = e.createdAt, price = e.price }
end)

AddEventHandler('playerDropped', function() lastBuy[source] = nil end)

exports('GetEdition', function(id)
    local e = N.Get(id)
    return e and RM.DeepCopy(e) or nil
end)
exports('GetLatestEdition', function()
    local e = N.Latest()
    return e and RM.DeepCopy(e) or nil
end)
