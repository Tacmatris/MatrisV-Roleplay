--[[
    rm_photography :: shared/logic.lua
    Reine Logik ohne Natives (Unit-Tests): Blickkegel, Motivauswahl, naechster Ort, Sperrbereiche, Textbereinigung (UTF-8),
    Bildbeschreibung, Pruefung einer Zeitungsausgabe. Getestet in tests/test_teil8.lua.
]]

PhotoLogic = {}
local L = PhotoLogic

function L.Int(v) v = tonumber(v) or 0 if v ~= v then return 0 end return math.floor(v) end

--- Steuerzeichen entfernen, Leerraum zusammenfassen, auf max Zeichen (UTF-8) kuerzen. Ungueltiges UTF-8 -> nil
function L.Clean(s, max, keepNewlines)
    if type(s) ~= 'string' then return nil end
    max = math.max(1, math.floor(tonumber(max) or 256))
    if keepNewlines then
        s = s:gsub('\r\n?', '\n'):gsub('[%z\1-\9\11-\31\127]', ''):gsub('\n\n\n+', '\n\n')
        s = s:gsub('[ \t]+', ' ')
    else
        s = s:gsub('[%z\1-\31\127]', ' '):gsub('%s+', ' ')
    end
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    if not utf8.len(s) then return nil end
    if utf8.len(s) > max then s = s:sub(1, utf8.offset(s, max + 1) - 1) end
    return s
end

--- Blickrichtung aus Heading (Grad, 0 = Norden/+Y, gegen den Uhrzeigersinn)
function L.Forward(heading)
    local r = math.rad(tonumber(heading) or 0)
    return -math.sin(r), math.cos(r)
end

--- Liegt target im Kegel? Rueckgabe: bool, Entfernung
function L.InCone(origin, heading, target, maxDist, coneDeg)
    local dx, dy, dz = target.x - origin.x, target.y - origin.y, (target.z or 0) - (origin.z or 0)
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d > maxDist then return false, d end
    if d < 1.0 then return true, d end
    local fx, fy = L.Forward(heading)
    local flat = math.sqrt(dx * dx + dy * dy)
    if flat < 0.001 then return true, d end
    local cos = (dx * fx + dy * fy) / flat
    return cos >= math.cos(math.rad(coneDeg)), d
end

--- Motive: list = { { id, x, y, z } } -> nach Entfernung sortiert, hoechstens max
function L.Subjects(origin, heading, list, maxDist, coneDeg, max)
    local out = {}
    for _, p in ipairs(list or {}) do
        local ok, d = L.InCone(origin, heading, p, maxDist, coneDeg)
        if ok then out[#out + 1] = { id = p.id, dist = d } end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    while #out > max do table.remove(out) end
    return out
end

function L.NearestPlace(places, pos, radius)
    local best, bd = nil, radius
    for _, p in ipairs(places or {}) do
        local dx, dy = p.coords.x - pos.x, p.coords.y - pos.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d <= bd then best, bd = p, d end
    end
    return best
end

function L.Restricted(zones, pos)
    for _, z in ipairs(zones or {}) do
        local dx, dy, dz = z.coords.x - pos.x, z.coords.y - pos.y, z.coords.z - pos.z
        if math.sqrt(dx * dx + dy * dy + dz * dz) <= z.radius then return z end
    end
    return nil
end

--- Bildbeschreibung (<= 256 Zeichen, passt in ein Dokumentfeld)
function L.Describe(subjects, place, weather, dateText)
    local who
    if #subjects == 0 then who = 'Ohne Personen'
    elseif #subjects == 1 then who = subjects[1]
    else who = table.concat(subjects, ', ', 1, #subjects - 1) .. ' und ' .. subjects[#subjects] end
    local s = ('%s - %s, %s, %s'):format(who, place or 'unbekannter Ort', dateText or '', weather or '')
    return L.Clean(s, 256) or s:sub(1, 256)
end

--- Pruefung einer Ausgabe. input = { headline, subline, articles = { { title, body } }, photos = { serial }, price }
function L.ValidEdition(input, cfg)
    if type(input) ~= 'table' then return nil, 'invalid_input' end
    local headline = L.Clean(input.headline, cfg.HeadlineMax)
    if not headline or utf8.len(headline) < 4 then return nil, 'invalid_headline' end
    local subline = L.Clean(input.subline or '', cfg.SublineMax) or ''
    local articles = {}
    if type(input.articles) ~= 'table' then return nil, 'invalid_articles' end
    for i, a in ipairs(input.articles) do
        if i > cfg.Articles then return nil, 'too_many_articles' end
        if type(a) ~= 'table' then return nil, 'invalid_articles' end
        local title = L.Clean(a.title, cfg.ArticleTitleMax)
        local body = L.Clean(a.body, cfg.ArticleBodyMax, true)
        if not title or not body or utf8.len(title) < 2 or utf8.len(body) < 20 then return nil, 'invalid_article' end
        articles[#articles + 1] = { title = title, body = body }
    end
    if #articles == 0 then return nil, 'no_articles' end
    local photos, seen = {}, {}
    if input.photos ~= nil and type(input.photos) ~= 'table' then return nil, 'invalid_photos' end
    for _, s in ipairs(input.photos or {}) do
        if type(s) ~= 'string' or not s:match('^[%w%-]+$') or #s > 64 then return nil, 'invalid_photos' end
        if not seen[s] then
            seen[s] = true
            photos[#photos + 1] = s
        end
    end
    if #photos > cfg.Photos then return nil, 'too_many_photos' end
    local price = tonumber(input.price)
    if not price or price ~= math.floor(price) or price < cfg.PriceMin or price > cfg.PriceMax then return nil, 'invalid_price' end
    return { headline = headline, subline = subline, articles = articles, photos = photos, price = price }
end
