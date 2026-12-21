--[[
    rm_government :: server/main.lua
    Kern: Zustand, Hilfen, Steuersaetze, Preisdeckel, Amtsblatt, Gegenzeichnung, Uebersicht, Lebenszyklus, Exports.

    Grundsaetze:
      * Rechte nur ueber Capabilities des Job-Creators (economy.*, gov.*), Zustaendigkeit ueber die Amtsstube (Config.Offices).
      * Steuersaetze und Preisdeckel liegen im Speicher (schnelle Exports fuer rm_shops & Co.) und in der DB (bei Aenderung).
      * Jede Aenderung erscheint im Amtsblatt (Transparenz) und im Audit-Log.
]]

Gov = {
    Ready = false,
    Rates = {},        -- [city][kind] = { bp, at, by }
    Caps = {},         -- [city][item] = { price, at, by }
    Signoffs = {},
    SignoffHandlers = {},
    OverviewParts = {},
    Hooks = { ready = {}, tick = {} },
}
local G = Gov
local C = Config
local GL = GovLogic

function G.On(event, fn) table.insert(G.Hooks[event], fn) end
local lastRun = {}
function G.Due(key, interval, now)
    now = now or os.time()
    if (lastRun[key] or 0) + interval <= now then lastRun[key] = now return true end
    return false
end
local function runHooks(event, ...)
    for _, fn in ipairs(G.Hooks[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then RM.Log('ERROR', 'rm_government Hook %s: %s', event, tostring(err)) end
    end
end

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------
function G.Audit(src, action, data, sev) RM.Audit(src, 'government', action, data, sev or 0) end
function G.Cid(src) return src and RM.GetCid(src) or nil end
function G.Name(src) return RM.SafeExport('rm_core_bridge', 'GetCharName', nil, src) or ('#' .. tostring(src)) end
function G.SrcOf(cid) return type(cid) == 'string' and RM.SafeExport('rm_core_bridge', 'GetPlayerByCid', nil, cid) or nil end
function G.License(src) return RM.SafeExport('rm_core_bridge', 'GetLicense', nil, src) end
function G.ValidCid(cid) return RM.V.Str(cid, 64, '^[%w_%-:%.]+$') end
function G.Money(c) return RM.FormatMoney(c) end
function G.Int(v) return math.tointeger(tonumber(v)) or 0 end
function G.Has(src, cap, ctx) return RM.SafeExport('rm_job_creator', 'HasJobCapability', false, src, cap, ctx or {}) end
function G.CanOrSignoff(src, cap, ctx)
    local ok, why = G.Has(src, cap, ctx)
    return ok == true or why == 'signoff_required'
end
function G.Use(src, cap, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    return RM.Jobs.UseCapability(src, cap, ctx or {})
end

function G.CityLabel(city)
    local cities = RM.SafeExport('rm_core_bridge', 'GetCities', {}) or {}
    return (cities[city] and cities[city].label) or city
end
function G.ValidCity(city)
    if type(city) ~= 'string' then return nil end
    local cities = RM.SafeExport('rm_core_bridge', 'GetCities', {}) or {}
    return cities[city] and city or nil
end

--- Amtsstube, an der der Spieler steht
function G.OfficeAt(src)
    local pc = RM.GetCoords(src)
    if not pc then return nil end
    for id, o in pairs(C.Offices) do
        if #(pc - o.coords) <= C.OfficeRadius + 0.5 then return id, o end
    end
    return nil
end
function G.RequireOffice(src)
    local id, o = G.OfficeAt(src)
    if not id then return nil, nil, 'not_at_office' end
    return id, o
end
--- Verwaltet die Amtsstube diese Kasse?
function G.Manages(office, city)
    for _, c in ipairs(office.cities) do if c == city then return true end end
    return false
end

--- Ziel pruefen: geladen, nicht man selbst, in Reichweite
function G.Target(src, target, maxDist)
    target = RM.V.ServerId(target)
    if not target then return nil, 'invalid_target' end
    if target == src then return nil, 'self' end
    if not RM.IsPlayerLoaded(target) then return nil, 'target_not_loaded' end
    if not RM.ArePlayersNear(src, target, maxDist or 3.0) then return nil, 'too_far' end
    return target
end

--- Bezahlen: Girokonto (rm_banking), sonst Bargeld. Rueckgabe: true, 'bank'|'cash' | false, Grund
function G.Pay(src, amount, reason)
    if RM.IsStarted('rm_banking') then
        return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason)
    end
    local ok, why = RM.Bridge.RemoveMoney(src, amount, 'cash', reason)
    if ok then return true, 'cash' end
    return false, why or 'insufficient_funds'
end

---------------------------------------------------------------------------
-- Steuersaetze
---------------------------------------------------------------------------
function G.RateBp(city, kind)
    local cfg = C.Taxes[kind]
    if not cfg then return nil end
    local tc = GL.TaxCity(cfg, city) or 'state'
    local r = G.Rates[tc] and G.Rates[tc][kind]
    return r and r.bp or cfg.default, tc
end

local function loadRates()
    G.Rates = {}
    for _, r in ipairs(MySQL.query.await('SELECT city, kind, rate_bp, changed_by, changed_at FROM rm_gov_taxes') or {}) do
        if C.Taxes[r.kind] then
            G.Rates[r.city] = G.Rates[r.city] or {}
            G.Rates[r.city][r.kind] = { bp = G.Int(r.rate_bp), at = G.Int(r.changed_at), by = r.changed_by }
        end
    end
end

local function loadCaps()
    G.Caps = {}
    for _, r in ipairs(MySQL.query.await('SELECT city, item, max_price, set_by, set_at FROM rm_gov_price_caps') or {}) do
        if C.PriceCaps.Items[r.item] then
            G.Caps[r.city] = G.Caps[r.city] or {}
            G.Caps[r.city][r.item] = { price = G.Int(r.max_price), at = G.Int(r.set_at), by = r.set_by }
        end
    end
end

--- Oeffentlicher Zustand fuer Clients (nur bei Aenderung)
local function publish()
    local st = {}
    for city, kinds in pairs(G.Rates) do
        st[city] = {}
        for k, r in pairs(kinds) do st[city][k] = r.bp end
    end
    GlobalState.rm_gov_rates = st
end

---------------------------------------------------------------------------
-- Amtsblatt
---------------------------------------------------------------------------
function G.Gazette(city, kind, title, body, author)
    MySQL.insert('INSERT INTO rm_gov_gazette (city, kind, title, body, author, created_at) VALUES (?, ?, ?, ?, ?, ?)', {
        tostring(city or 'state'):sub(1, 32), tostring(kind or 'notice'):sub(1, 24),
        (RM.V.Text(title, C.Gazette.TitleMax) or 'Bekanntmachung'), (RM.V.Text(body, C.Gazette.BodyMax) or ''),
        tostring(author or 'Verwaltung'):sub(1, 64), os.time(),
    })
end

function G.GazetteList(cities, limit)
    local list = {}
    if #cities == 0 then return list end
    local marks = {}
    for i = 1, #cities do marks[i] = '?' end
    local params = {}
    for _, c in ipairs(cities) do params[#params + 1] = c end
    params[#params + 1] = limit or C.Gazette.Rows
    local rows = MySQL.query.await(('SELECT id, city, kind, title, body, author, created_at FROM rm_gov_gazette WHERE city IN (%s) ORDER BY id DESC LIMIT ?')
        :format(table.concat(marks, ',')), params) or {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { id = G.Int(r.id), city = r.city, cityLabel = G.CityLabel(r.city), kind = r.kind, title = r.title, body = r.body,
            author = r.author, at = G.Int(r.created_at) }
    end
    return list
end

---------------------------------------------------------------------------
-- Gegenzeichnung
---------------------------------------------------------------------------
function G.RequestSignoff(src, cap, kind, data, summary, ctx)
    if not RM.IsStarted('rm_job_creator') then return false, 'jobs_unavailable' end
    local ok, idOrReason = RM.Jobs.RequestSignoff(src, cap, { summary = summary, kind = kind }, 'rm_government:signoff', ctx or {})
    if not ok then return false, idOrReason end
    G.Signoffs[idOrReason] = { kind = kind, cap = cap, requesterCid = G.Cid(src), data = data or {}, created = os.time() }
    G.Audit(src, 'signoff_requested', { kind = kind, cap = cap, id = idOrReason }, 1)
    return true, idOrReason
end

AddEventHandler('rm_government:signoff', function(id, rsrc, _, token, status)
    local s = G.Signoffs[id]
    if not s then return end
    G.Signoffs[id] = nil
    if status ~= 'approved' or not token then
        if rsrc then RM.Notify(rsrc, 'Die Gegenzeichnung wurde abgelehnt.', 'warning') end
        return
    end
    if not rsrc or G.Cid(rsrc) ~= s.requesterCid then return end
    local handler = G.SignoffHandlers[s.kind]
    if not handler then return end
    CreateThread(function()
        local ok, res, why = pcall(handler, s, rsrc, token)
        if not ok then
            RM.Log('ERROR', 'rm_government Freigabe %s: %s', s.kind, tostring(res))
        elseif res ~= true then
            RM.Notify(rsrc, 'Freigabe nicht ausgefuehrt: ' .. tostring(why or 'Fehler'), 'error')
        else
            RM.Notify(rsrc, 'Freigegeben und ausgefuehrt.', 'success')
        end
    end)
end)

--- Capability nutzen oder Gegenzeichnung anfragen. Rueckgabe: true | false, Grund ('signoff_requested' = angefragt)
function G.UseOrSignoff(src, cap, ctx, kind, data, summary)
    local ok, why = G.Use(src, cap, ctx)
    if ok then return true end
    if why ~= 'signoff_required' then return false, why end
    local okS, res = G.RequestSignoff(src, cap, kind, data, summary, ctx)
    if not okS then return false, res end
    return false, 'signoff_requested'
end

---------------------------------------------------------------------------
-- Callback-Wrapper
---------------------------------------------------------------------------
function G.Callback(name, handler, opts)
    RM.RegisterCallback('rm_government:' .. name, function(src, ...)
        if not G.Ready then return false, 'not_ready' end
        return handler(src, ...)
    end, opts)
end

---------------------------------------------------------------------------
-- Steuern aendern (economy.set_tax, ctx.percent = Aenderung in Prozentpunkten)
---------------------------------------------------------------------------
local function applyRate(src, city, kind, newBp)
    local cfg = C.Taxes[kind]
    local old = G.RateBp(city, kind)
    local okC, why = GL.CheckRateChange(cfg, old, newBp)
    if not okC then return false, why end
    local cur = G.Rates[city] and G.Rates[city][kind]
    if cur and GL.CooldownLeft(cur.at, os.time(), cfg.cooldownHours) > 0 then return false, 'cooldown' end
    local cid = G.Cid(src) or ''
    local now = os.time()
    MySQL.insert.await([[INSERT INTO rm_gov_taxes (city, kind, rate_bp, changed_by, changed_at) VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE rate_bp = VALUES(rate_bp), changed_by = VALUES(changed_by), changed_at = VALUES(changed_at)]],
        { city, kind, newBp, cid, now })
    G.Rates[city] = G.Rates[city] or {}
    G.Rates[city][kind] = { bp = newBp, at = now, by = cid }
    publish()
    G.Audit(src, 'tax_changed', { city = city, kind = kind, old = old, new = newBp }, 2)
    G.Gazette(city, 'tax', ('%s: %s %%'):format(cfg.label, ('%.2f'):format(newBp / 100)),
        ('%s aendert die %s von %.2f %% auf %.2f %%. Gilt ab sofort.'):format(G.CityLabel(city), cfg.label, old / 100, newBp / 100), G.Name(src))
    TriggerEvent('rm_government:taxChanged', city, kind, newBp)
    return true
end

G.SignoffHandlers.tax = function(s, rsrc, token)
    local d = s.data
    local office = C.Offices[d.office]
    if not office or G.OfficeAt(rsrc) ~= d.office then return false, 'not_at_office' end
    local ok, why = G.Use(rsrc, 'economy.set_tax', { percent = d.points, coords = office.coords, signoffToken = token })
    if not ok then return false, why end
    return applyRate(rsrc, d.city, d.kind, d.bp)
end

G.Callback('setTax', function(src, city, kind, bp)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    city = G.ValidCity(city)
    if not city or not C.Taxes[kind] then return false, 'invalid_input' end
    if GL.TaxCity(C.Taxes[kind], city) ~= city then return false, 'state_tax' end
    if not G.Manages(office, city) then return false, 'not_responsible' end
    bp = RM.V.Int(bp, 0, 10000)
    local okC, points = GL.CheckRateChange(C.Taxes[kind], G.RateBp(city, kind), bp)
    if not okC then return false, points end
    local cur = G.Rates[city] and G.Rates[city][kind]
    if cur and GL.CooldownLeft(cur.at, os.time(), C.Taxes[kind].cooldownHours) > 0 then return false, 'cooldown' end
    local ok, err = G.UseOrSignoff(src, 'economy.set_tax', { percent = points, coords = office.coords }, 'tax',
        { office = officeId, city = city, kind = kind, bp = bp, points = points },
        ('%s %s: %.2f %% -> %.2f %%'):format(G.CityLabel(city), C.Taxes[kind].label, G.RateBp(city, kind) / 100, bp / 100))
    if not ok then return false, err end
    local okA, whyA = applyRate(src, city, kind, bp)
    if not okA then return false, whyA end
    return true, G.Overview(src, officeId)
end, { rate = 3, window = 10000 })

---------------------------------------------------------------------------
-- Preisdeckel (economy.price_cap, ctx.percent = Prozent unter Referenz)
---------------------------------------------------------------------------
local function applyCap(src, city, item, price)
    local cid = G.Cid(src) or ''
    local now = os.time()
    local ref = C.PriceCaps.Items[item]
    if price then
        MySQL.insert.await([[INSERT INTO rm_gov_price_caps (city, item, max_price, set_by, set_at) VALUES (?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE max_price = VALUES(max_price), set_by = VALUES(set_by), set_at = VALUES(set_at)]], { city, item, price, cid, now })
        G.Caps[city] = G.Caps[city] or {}
        G.Caps[city][item] = { price = price, at = now, by = cid }
    else
        MySQL.update.await('DELETE FROM rm_gov_price_caps WHERE city = ? AND item = ?', { city, item })
        if G.Caps[city] then G.Caps[city][item] = nil end
    end
    local label = (RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item) or {}).label or item
    G.Audit(src, price and 'price_cap_set' or 'price_cap_removed', { city = city, item = item, price = price, ref = ref }, 1)
    G.Gazette(city, 'price_cap', price and ('Preisdeckel: %s'):format(label) or ('Preisdeckel aufgehoben: %s'):format(label),
        price and ('%s: %s darf hoechstens %s kosten (Richtpreis %s).'):format(G.CityLabel(city), label, G.Money(price), G.Money(ref))
            or ('%s: Der Preisdeckel fuer %s entfaellt.'):format(G.CityLabel(city), label), G.Name(src))
    TriggerEvent('rm_government:priceCapChanged', city, item, price)
    return true
end

G.Callback('setCap', function(src, city, item, price)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    city = G.ValidCity(city)
    if not city or city == 'state' or type(item) ~= 'string' or not C.PriceCaps.Items[item] then return false, 'item_not_cappable' end
    if not G.Manages(office, city) then return false, 'not_responsible' end
    local cur = G.Caps[city] and G.Caps[city][item]
    if cur and GL.CooldownLeft(cur.at, os.time(), C.PriceCaps.CooldownHours) > 0 then return false, 'cooldown' end
    local percent = 0
    if price ~= false then
        local ok, p = GL.CheckCap(C.PriceCaps.Items[item], price, C.PriceCaps)
        if not ok then return false, p end
        percent = p
        price = math.tointeger(price)
    else
        if not cur then return false, 'no_cap' end
        price = nil
    end
    local ok, err = G.Use(src, 'economy.price_cap', { percent = percent, coords = office.coords })
    if not ok then return false, err end
    applyCap(src, city, item, price)
    return true, G.Overview(src, officeId)
end, { rate = 5, window = 10000 })

---------------------------------------------------------------------------
-- Uebersicht
---------------------------------------------------------------------------
function G.Overview(src, officeId)
    local office = C.Offices[officeId]
    local cid = G.Cid(src)
    local cities = {}
    for _, c in ipairs(office.cities) do cities[#cities + 1] = { key = c, label = G.CityLabel(c) } end
    local taxes = {}
    local kinds = {}
    for k in pairs(C.Taxes) do kinds[#kinds + 1] = k end
    table.sort(kinds)
    for _, k in ipairs(kinds) do
        local cfg = C.Taxes[k]
        for _, c in ipairs(office.cities) do
            if GL.TaxCity(cfg, c) == c then
                local r = G.Rates[c] and G.Rates[c][k]
                taxes[#taxes + 1] = { city = c, cityLabel = G.CityLabel(c), kind = k, label = cfg.label, bp = G.RateBp(c, k), min = cfg.min, max = cfg.max,
                    maxStep = cfg.maxStep, cooldown = r and GL.CooldownLeft(r.at, os.time(), cfg.cooldownHours) or 0, scope = cfg.scope }
            end
        end
    end
    local caps = {}
    for item, ref in pairs(C.PriceCaps.Items) do
        local entry = { item = item, label = (RM.SafeExport('rm_core_bridge', 'GetItemData', nil, item) or {}).label or item, ref = ref, cities = {} }
        for _, c in ipairs(office.cities) do
            if c ~= 'state' then
                local cur = G.Caps[c] and G.Caps[c][item]
                entry.cities[#entry.cities + 1] = { city = c, price = cur and cur.price or nil,
                    cooldown = cur and GL.CooldownLeft(cur.at, os.time(), C.PriceCaps.CooldownHours) or 0 }
            end
        end
        caps[#caps + 1] = entry
    end
    table.sort(caps, function(a, b) return a.label < b.label end)
    local coords = office.coords
    local data = {
        office = { id = officeId, label = office.label }, cities = cities, me = { cid = cid, name = G.Name(src) },
        cash = RM.SafeExport('rm_core_bridge', 'GetMoney', 0, src, 'cash'), banking = RM.IsStarted('rm_banking'),
        taxes = taxes, caps = caps, capRules = { below = C.PriceCaps.MaxBelowPercent, above = C.PriceCaps.MaxAbovePercent },
        gazette = G.GazetteList(office.cities, 15),
        flags = {
            setTax = G.CanOrSignoff(src, 'economy.set_tax', { coords = coords }),
            priceCap = G.CanOrSignoff(src, 'economy.price_cap', { coords = coords }),
            issueLicense = G.Has(src, 'gov.issue_license', { coords = coords }) == true,
            revokeLicense = G.Has(src, 'gov.revoke_license', { coords = coords }) == true,
            collectTax = G.Has(src, 'economy.collect_tax', {}) == true,
            taxDebt = G.CanOrSignoff(src, 'gov.tax_debt', {}),
            treasuryView = G.Has(src, 'gov.treasury_view', {}) == true,
            treasuryWithdraw = G.CanOrSignoff(src, 'gov.treasury_withdraw', { coords = coords }),
            subsidy = G.CanOrSignoff(src, 'economy.subsidy', { coords = coords }),
            mayor = G.Has(src, 'gov.mayor', { coords = coords }) == true,
        },
    }
    for key, fn in pairs(G.OverviewParts) do
        local ok, part = pcall(fn, src, cid, officeId, office)
        if ok then data[key] = part else RM.Log('ERROR', 'rm_government Uebersicht %s: %s', key, tostring(part)) end
    end
    return data
end

G.Callback('open', function(src)
    local officeId, _, why = G.RequireOffice(src)
    if not officeId then return false, why end
    return true, G.Overview(src, officeId)
end, { rate = 6, window = 10000 })

--- Amtsblatt ohne Amtsstube (oeffentlich lesbar, z. B. per Befehl)
G.Callback('gazette', function(src, city)
    local list = {}
    if city and G.ValidCity(city) then
        list = G.GazetteList({ city, 'state' }, C.Gazette.Rows)
    else
        local all = {}
        for c in pairs(RM.SafeExport('rm_core_bridge', 'GetCities', {}) or {}) do all[#all + 1] = c end
        list = G.GazetteList(all, C.Gazette.Rows)
    end
    return true, { list = list }
end, { rate = 4, window = 10000 })

G.Callback('gazettePost', function(src, title, body)
    local officeId, office, why = G.RequireOffice(src)
    if not officeId then return false, why end
    title = RM.V.Text(title, C.Gazette.TitleMax)
    body = RM.V.Text(body, C.Gazette.BodyMax)
    if not title or #title < 4 or not body or #body < 4 then return false, 'text_required' end
    local ok, err = G.Use(src, 'gov.mayor', { coords = office.coords })
    if not ok then return false, err end
    if not RM.Cooldown(src, 'gov_gazette', 120000) then return false, 'cooldown' end
    for _, c in ipairs(office.cities) do
        if c ~= 'state' then G.Gazette(c, 'notice', title, body, G.Name(src)) break end
    end
    G.Audit(src, 'gazette_post', { title = title })
    return true, G.Overview(src, officeId)
end, { rate = 2, window = 10000 })

---------------------------------------------------------------------------
-- Lebenszyklus
---------------------------------------------------------------------------
CreateThread(function()
    if not RM.WaitForBridge(120000) then
        RM.Log('ERROR', 'rm_core_bridge nicht bereit - rm_government startet nicht.')
        return
    end
    if not RM.WaitForResource('rm_job_creator', 60000, 'IsReady') then
        RM.Log('ERROR', 'rm_job_creator nicht bereit - rm_government startet nicht.')
        return
    end
    if not RM.RunMigrations({ 'sql/001_government.sql' }) then
        RM.Log('ERROR', 'Migrationen fehlgeschlagen.')
        return
    end
    loadRates()
    loadCaps()
    publish()
    G.Ready = true
    runHooks('ready')
    RM.Log('INFO', 'rm_government bereit (%d Amtsstuben).', RM.TableSize(C.Offices))
end)

CreateThread(function()
    while true do
        Wait(60000)
        if G.Ready then runHooks('tick', os.time()) end
    end
end)

CreateThread(function()
    while true do
        Wait(120000)
        local now = os.time()
        for id, s in pairs(G.Signoffs) do if now - s.created > 300 then G.Signoffs[id] = nil end end
    end
end)

-- Amtsblatt aufraeumen (taeglich)
G.On('tick', function(now)
    if not G.Due('gazette_cleanup', 86400, now) then return end
    MySQL.update('DELETE FROM rm_gov_gazette WHERE created_at < ?', { now - C.Gazette.KeepDays * 86400 })
end)

---------------------------------------------------------------------------
-- Exports (rm_shops, rm_job_creator, rm_player_markets, rm_auctions, rm_housing, rm_economy_jobs ...)
---------------------------------------------------------------------------
local function invoker() return GetInvokingResource() or RM.Resource end

--- Steuersatz in PROZENT (z. B. 5.0). city = Stadt-Schluessel; Landessteuern ignorieren die Stadt.
exports('GetTaxRate', function(city, kind)
    local bp = G.RateBp(city, kind)
    return bp and bp / 100 or nil
end)
exports('GetTaxRateBp', function(city, kind) return G.RateBp(city, kind) end)

--- Steuerbetrag berechnen (ohne Buchung)
exports('CalcTax', function(city, kind, gross)
    local bp = G.RateBp(city, kind)
    if not bp then return 0 end
    return GL.TaxOf(gross, bp)
end)

--- Bereits einbehaltene Steuer der richtigen Kasse gutschreiben. Rueckgabe: true | false, Grund
exports('BookTax', function(city, kind, taxAmount, reason)
    local bp, tc = G.RateBp(city, kind)
    if not bp then return false, 'unknown_tax' end
    taxAmount = RM.V.Int(taxAmount, 0)
    if not taxAmount then return false, 'invalid_amount' end
    if taxAmount == 0 then return true end
    return RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, tc, taxAmount, ('tax:%s:%s'):format(kind, tostring(reason or invoker())):sub(1, 128))
end)

--- Berechnen + buchen in einem Schritt (Aufrufer hat den Betrag bereits einbehalten). Rueckgabe: Steuerbetrag
exports('ApplyTax', function(city, kind, gross, reason)
    local bp, tc = G.RateBp(city, kind)
    if not bp then return 0 end
    local tax = GL.TaxOf(gross, bp)
    if tax > 0 and not RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, tc, tax, ('tax:%s:%s'):format(kind, tostring(reason or invoker())):sub(1, 128)) then
        return 0
    end
    return tax
end)

--- Lohnsteuer fuer den Job-Creator (nur Berechnung; Buchung danach mit BookTax('state', 'income', tax, ...))
exports('WithholdIncomeTax', function(src, jobKey, gross)
    local bp = G.RateBp(nil, 'income')
    if not bp or not G.Ready then return 0 end
    return GL.TaxOf(gross, bp)
end)

--- Preisdeckel einer Stadt: { [item] = maxCent }
exports('GetPriceCaps', function(city)
    local out = {}
    for item, c in pairs(G.Caps[city] or {}) do out[item] = c.price end
    return out
end)

exports('PostGazette', function(city, kind, title, body)
    if not G.Ready then return false end
    G.Gazette(G.ValidCity(city) or 'state', RM.V.Key(kind, 24) or 'notice', title, body, invoker())
    return true
end)
