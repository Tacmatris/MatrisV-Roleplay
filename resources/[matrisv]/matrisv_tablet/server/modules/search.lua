--[[ Matrose: Suche im echten Internet. Die Treffer kommen von Google, geliefert von serper.dev.
     Google selbst verkauft keinen Zugang zur ganzen Websuche mehr.
     Der Zugangsschlüssel steht nur in der server.cfg und bleibt auf dem Server:
         set matrisv_search_key "..."
     40 Zeichen aus 0-9 und a-f = Serper (Google), "tvly-..." = Tavily, alles andere = Brave Search.
     Ohne Schlüssel oder bei aufgebrauchtem Kontingent sucht Matrose in Wikipedia. ]]
local cfg = { perMinute = 8, cacheHours = 24 }
for k, v in pairs(Config.Search or {}) do cfg[k] = v end

local AGENT = 'matrisv_tablet (FiveM resource)'
local cache, cached = {}, 0

local function http(url, method, body, headers)
    local p, done = promise.new(), false
    local function finish(status, text)
        if done then return end
        done = true
        p:resolve({ status = tonumber(status) or 0, data = Util.decode(text) })
    end
    PerformHttpRequest(url, finish, method, body or '', headers)
    SetTimeout(10000, function() finish(0) end)
    return Citizen.Await(p)
end

local function enc(s) return (s:gsub('[^%w%-_%.~]', function(c) return ('%%%02X'):format(c:byte()) end)) end

local ENTITY = { amp = '&', lt = '<', gt = '>', quot = '"', ['#x27'] = "'", ['#39'] = "'", nbsp = ' ' }
local function clean(v, max)
    if type(v) ~= 'string' then return '' end
    v = v:gsub('<[^>]*>', ''):gsub('&(#?%w+);', ENTITY):gsub('%s+', ' ')
    return Util.trim(Util.text(v, max))
end

local function collect(list, textKey)
    local out = {}
    for _, r in ipairs(type(list) == 'table' and list or {}) do
        if type(r.url) == 'string' and r.url:find('^https?://') and #r.url <= 1000 then
            out[#out + 1] = { title = clean(r.title, 120), url = r.url, text = clean(r[textKey], 260) }
        end
    end
    return out
end

-- Google: Treffer, dazu die direkte Antwort oder der Infokasten und ähnliche Suchen
local function google(q, key, page)
    local r = http('https://google.serper.dev/search', 'POST', json.encode({ q = q, gl = 'de', hl = 'de', page = page }),
        { ['Content-Type'] = 'application/json', ['X-API-KEY'] = key })
    local d = r.data
    if r.status ~= 200 or type(d) ~= 'table' or type(d.organic) ~= 'table' then return r.status end
    for _, o in ipairs(d.organic) do o.url = o.link end

    local info, a, k = nil, d.answerBox, d.knowledgeGraph
    if type(a) == 'table' and (a.answer or a.snippet) then
        info = { title = clean(a.answer and tostring(a.answer) or a.title, 200), text = clean(a.answer and a.title or a.snippet, 500), url = a.link }
    elseif type(k) == 'table' and k.title then
        info = { title = clean(k.title, 120), kind = clean(k.type, 80), text = clean(k.description, 500), url = k.website or k.descriptionLink }
    end
    if info and not (type(info.url) == 'string' and info.url:find('^https?://') and #info.url <= 1000) then info.url = nil end

    local related = {}
    for i, x in ipairs(type(d.relatedSearches) == 'table' and d.relatedSearches or {}) do
        if i <= 8 and type(x.query) == 'string' then related[#related + 1] = clean(x.query, 100) end
    end
    local results = collect(d.organic, 'snippet')
    return 200, results, { info = info, related = related, more = #results > 0 and page < 5 }
end

local function tavily(q, key)
    local r = http('https://api.tavily.com/search', 'POST',
        json.encode({ query = q, max_results = 12, search_depth = 'basic', topic = 'general', country = 'germany' }),
        { ['Content-Type'] = 'application/json', ['Authorization'] = 'Bearer ' .. key })
    return r.status, r.data and collect(r.data.results, 'content')
end

local function brave(q, key)
    local r = http(('https://api.search.brave.com/res/v1/web/search?q=%s&count=15&country=DE&search_lang=de&safesearch=strict&text_decorations=false'):format(enc(q)),
        'GET', nil, { ['Accept'] = 'application/json', ['X-Subscription-Token'] = key })
    return r.status, r.data and collect(r.data.web and r.data.web.results, 'description')
end

local function wikipedia(q)
    local r = http('https://de.wikipedia.org/w/api.php?action=query&format=json&formatversion=2&generator=search&gsrlimit=12&prop=extracts%7Cinfo&inprop=url&exintro=1&explaintext=1&exsentences=2&exlimit=12&gsrsearch=' .. enc(q),
        'GET', nil, { ['User-Agent'] = AGENT })
    local pages = {}
    for _, p in ipairs(r.data and r.data.query and r.data.query.pages or {}) do
        p.url = p.fullurl
        pages[#pages + 1] = p
    end
    table.sort(pages, function(a, b) return (a.index or 99) < (b.index or 99) end)
    return r.status, r.data and collect(pages, 'extract')
end

Router.register('web:search', {}, function(ctx, p)
    local q = Util.trim(Util.text(p.q, 200)):gsub('%s+', ' ')
    if (utf8.len(q) or 0) < 2 then return Util.fail('Gib mindestens zwei Zeichen ein.') end

    local page = Lib.int(p.page, 1, 5) or 1
    local id = page .. ' ' .. q:lower()
    local hit = cache[id]
    if hit and hit.till > os.time() then return hit.answer end
    if Util.limited(ctx.source, 'websearch', cfg.perMinute, 60) then return Util.fail('Das waren viele Suchen auf einmal. Warte eine Minute.') end

    local key = Util.trim(GetConvar('matrisv_search_key', ''))
    local engine = #key == 40 and key:find('^%x+$') and google or key:find('^tvly%-') and tavily or brave
    local source, status, results, extra = 'web', nil, nil, nil
    if page > 1 and engine ~= google then return Util.fail('Mehr Treffer gibt es nicht.') end
    if key ~= '' then
        status, results, extra = engine(q, key, page)
        if status ~= 200 or not results then
            print(('^3[matrisv_tablet] Websuche fehlgeschlagen (Status %s). Schlüssel und Kontingent prüfen.^0'):format(status))
            results = nil
        end
    end
    local fallback = not results
    if fallback then
        if page > 1 then return Util.fail('Gerade kommen keine weiteren Treffer. Versuch es gleich noch einmal.') end
        source, extra = 'wiki', nil
        status, results = wikipedia(q)
        if status ~= 200 or not results then return Util.fail('Matrose erreicht das Internet gerade nicht. Versuch es gleich noch einmal.') end
    end

    local answer = extra or {}
    answer.ok, answer.source, answer.results = true, source, results
    -- Nach einem Ausfall der Websuche nur kurz merken
    if cached >= 500 then cache, cached, hit = {}, 0, nil end
    if not hit then cached = cached + 1 end
    cache[id] = { answer = answer, till = os.time() + (fallback and key ~= '' and 300 or cfg.cacheHours * 3600) }
    return answer
end)
