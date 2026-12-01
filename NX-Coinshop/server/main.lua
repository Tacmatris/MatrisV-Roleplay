local RESOURCE = GetCurrentResourceName()

local KEY_ITEMS    = 'nxcs:items'
local KEY_PACKAGES = 'nxcs:packages'
local KEY_THEME    = 'nxcs:theme'
local KEY_BRANDING = 'nxcs:branding'
local KEY_LOGS     = 'nxcs:logs'
local MAX_LOGS     = 300

local ready = false
local players = {}       -- [src] = { identifier, license, discord, fivem, steam, name }
local lastAction = {}    -- [src] = { [name] = time }
local rate = {}          -- [src] = { window, count, warned }
local RATE_WINDOW, RATE_MAX = 5, 20  -- max. 20 Anfragen pro 5 Sekunden

--------------------------------------------------------------------------------
-- Hilfsfunktionen
--------------------------------------------------------------------------------
local function kvGet(key, fallback)
    local raw = GetResourceKvpString(key)
    if not raw then return fallback end
    local ok, value = pcall(json.decode, raw)
    if ok and value ~= nil then return value end
    return fallback
end

local function kvSet(key, value)
    SetResourceKvp(key, json.encode(value))
end

local function deepCopy(t)
    if type(t) ~= 'table' then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = deepCopy(v) end
    return c
end

-- Text säubern: Steuerzeichen und spitze Klammern raus, UTF-8-sicher kürzen
local function cleanText(value, max)
    if type(value) ~= 'string' then return nil end
    value = value:gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if utf8.len(value) == nil then return nil end
    if utf8.len(value) > max then
        value = value:sub(1, utf8.offset(value, max + 1) - 1)
    end
    return value
end

local function cleanSlug(value, max)
    if type(value) ~= 'string' then return nil end
    value = value:lower():gsub('[^%w%-_]', ''):sub(1, max or 40)
    if value == '' then return nil end
    return value
end

local function cleanUrl(value)
    if type(value) ~= 'string' or value == '' then return '' end
    if not value:match('^https://[%w%-%._~:/%?#%[%]@!%$&\'%(%)%*%+,;=%%]+$') then return '' end
    return value:sub(1, 500)
end

local function int(value, min, max)
    value = tonumber(value) or 0
    if value ~= value or value == math.huge or value == -math.huge then value = 0 end -- NaN/Inf (Modmenü-Schutz)
    if min and value < min then value = min end
    if max and value > max then value = max end
    return math.floor(value)
end

local function fmt(n)
    local s = tostring(math.floor(n or 0))
    local out = s:reverse():gsub('(%d%d%d)', '%1.'):reverse()
    return (out:gsub('^%.', ''):gsub('^%-%.', '-'))
end

local function playerName(src)
    return GetPlayerName(src) or ('ID %s'):format(src)
end

--------------------------------------------------------------------------------
-- Identifiers
--------------------------------------------------------------------------------
local function getIds(src)
    local ids = {}
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        local prefix = id:match('^(%w+):')
        if prefix == 'license' or prefix == 'discord' or prefix == 'fivem' or prefix == 'steam' then
            ids[prefix] = id
        elseif prefix == 'license2' and not ids.license then
            ids.license = 'license:' .. id:sub(10)
        end
    end
    return ids
end

local function primaryOf(ids)
    return ids[Config.PrimaryIdentifier] or ids.license or ids.fivem or ids.discord or ids.steam
end

-- Normalisiert Eingaben wie "123456789012345678", "<@123..>", "discord:123", "fivem:12"
local function normalizeId(field, value)
    value = tostring(value or ''):gsub('%s', '')
    if field == 'discord' then
        local num = value:match('^<@!?(%d+)>$') or value:match('^discord:(%d+)$') or value:match('^(%d+)$')
        return num and ('discord:' .. num) or nil
    elseif field == 'fivem' then
        local num = value:match('^fivem:(%d+)$') or value:match('^(%d+)$')
        return num and ('fivem:' .. num) or nil
    elseif field == 'license' then
        local hex = value:match('^license2?:(%x+)$') or value:match('^(%x+)$')
        return hex and ('license:' .. hex:lower()) or nil
    elseif field == 'steam' then
        local hex = value:match('^steam:(%x+)$') or value:match('^(%x+)$')
        return hex and ('steam:' .. hex:lower()) or nil
    end
    return nil
end

local function isAdmin(src)
    if src == 0 then return true end
    if IsPlayerAceAllowed(src, Config.AdminAce) then return true end
    if #Config.Admins > 0 then
        local lookup = {}
        for _, id in ipairs(GetPlayerIdentifiers(src)) do lookup[id] = true end
        for _, id in ipairs(Config.Admins) do
            if lookup[id] then return true end
        end
    end
    return false
end

local function onlineByIdentifier(identifier)
    for src, p in pairs(players) do
        if p.identifier == identifier then return src end
    end
    return nil
end

--------------------------------------------------------------------------------
-- Logs
--------------------------------------------------------------------------------
local logs = {}

local function sendWebhook(entry)
    if Config.Webhook == '' then return end
    local colors = { purchase = 5763719, coins = 16766720, admin = 5793266, blocked = 15548997 }
    PerformHttpRequest(Config.Webhook, function() end, 'POST', json.encode({
        username = 'Coinshop',
        embeds = { {
            title = entry.action,
            description = ('**%s** → %s\n%s'):format(entry.actor, entry.target, entry.details),
            color = colors[entry.kind] or 9807270,
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ', entry.time)
        } }
    }), { ['Content-Type'] = 'application/json' })
end

local function addLog(kind, action, actor, target, details)
    local entry = {
        time = os.time(),
        kind = kind,
        action = tostring(action),
        actor = tostring(actor or '-'),
        target = tostring(target or '-'),
        details = tostring(details or '-')
    }
    logs[#logs + 1] = entry
    while #logs > MAX_LOGS do table.remove(logs, 1) end
    kvSet(KEY_LOGS, logs)
    sendWebhook(entry)
    print(('[NX-Coinshop] [%s] %s | %s -> %s | %s'):format(kind, entry.action, entry.actor, entry.target, entry.details))
end

--------------------------------------------------------------------------------
-- Katalog / Design
--------------------------------------------------------------------------------
local items, packages, theme, branding

local categoryIds = {}
for _, c in ipairs(Config.Categories) do categoryIds[c.id] = true end

local function sanitizeTheme(t)
    if type(t) ~= 'table' then return deepCopy(Config.DefaultTheme) end
    local clean = {}
    for _, key in ipairs({ 'primary', 'secondary', 'accent', 'background', 'surface', 'text', 'muted' }) do
        local v = t[key]
        clean[key] = (type(v) == 'string' and v:match('^#%x%x%x%x%x%x$')) and v:lower() or Config.DefaultTheme[key]
    end
    clean.name = cleanText(t.name, 32) or Config.DefaultTheme.name
    return clean
end

local function loadCatalog()
    items    = kvGet(KEY_ITEMS, nil) or deepCopy(Config.DefaultItems)
    packages = kvGet(KEY_PACKAGES, nil) or deepCopy(Config.CoinPackages)
    theme    = sanitizeTheme(kvGet(KEY_THEME, Config.DefaultTheme))
    branding = kvGet(KEY_BRANDING, nil) or deepCopy(Config.Branding)
    logs     = kvGet(KEY_LOGS, {})
end

local function findIndex(list, id)
    for i, entry in ipairs(list) do
        if entry.id == id then return i end
    end
    return nil
end

local function publicItems()
    local out = {}
    for _, it in ipairs(items) do
        out[#out + 1] = {
            id = it.id, name = it.name, description = it.description, category = it.category,
            price = it.price, image = it.image, featured = it.featured == true, badge = it.badge,
            disabled = it.disabled == true
        }
    end
    return out
end

--------------------------------------------------------------------------------
-- Konten
--------------------------------------------------------------------------------

-- Legt das Konto des Spielers an bzw. aktualisiert Name/IDs und führt
-- vorab per Discord-/FiveM-ID angelegte Konten mit dem Hauptkonto zusammen.
local function ensureAccount(src)
    local ids = getIds(src)
    local primary = primaryOf(ids)
    if not primary then return nil end

    local name = playerName(src)
    local matches = Storage.findByIds(ids)
    local account, merged = nil, 0

    for _, m in ipairs(matches) do
        if m.identifier == primary then
            account = m
        else
            merged = merged + (m.coins or 0)
            Storage.delete(m.identifier)
            addLog('coins', 'Konto zusammengeführt', 'System', name, ('%s (%s Coins) → %s'):format(m.identifier, fmt(m.coins), primary))
        end
    end

    local identity = {
        identifier = primary, license = ids.license, discord = ids.discord, fivem = ids.fivem,
        steam = ids.steam, name = name, last_seen = os.time()
    }

    if not account then
        identity.coins = merged
        account = Storage.create(identity)
    else
        Storage.updateIdentity(identity)
        if merged > 0 then Storage.addCoins(primary, merged) end
    end

    players[src] = identity
    return identity
end

local function getPlayer(src)
    return players[src] or ensureAccount(src)
end

local function balanceOf(identifier)
    local acc = Storage.get(identifier)
    return acc and acc.coins or 0
end

local function pushBalance(identifier, balance)
    local src = onlineByIdentifier(identifier)
    if src then
        TriggerClientEvent('nx_coinshop:balance', src, balance)
    end
end

local function accountView(acc)
    local online = onlineByIdentifier(acc.identifier)
    return {
        identifier = acc.identifier,
        name = acc.name or 'Unbekannt',
        license = acc.license,
        discord = acc.discord,
        fivem = acc.fivem,
        steam = acc.steam,
        coins = acc.coins or 0,
        lastSeen = acc.last_seen,
        online = online ~= nil,
        serverId = online,
        pending = acc.last_seen == nil
    }
end

-- Ändert Coins (mode = set | add | remove). Gibt neuen Kontostand oder nil, Fehler zurück.
local function changeCoins(identifier, mode, amount)
    amount = int(amount, 0, Config.MaxCoins)
    local newBalance
    if mode == 'set' then
        newBalance = Storage.setCoins(identifier, amount)
    elseif mode == 'add' then
        newBalance = Storage.addCoins(identifier, amount)
    elseif mode == 'remove' then
        newBalance = Storage.addCoins(identifier, -amount)
    else
        return nil, 'Ungültige Aktion.'
    end
    if not newBalance then return nil, 'Konto nicht gefunden.' end
    pushBalance(identifier, newBalance)
    return newBalance
end

-- Findet ein Konto anhand einer freien Eingabe (Server-ID, discord:, fivem:, license:, identifier)
-- createIfMissing: legt für discord/fivem/license ein vorläufiges Konto an
local function resolveTarget(input, createIfMissing)
    input = tostring(input or ''):gsub('%s', '')
    local serverId = tonumber(input)
    if serverId and GetPlayerName(serverId) and not input:find(':') and #input <= 6 then
        local p = getPlayer(serverId)
        return p and p.identifier
    end
    for _, field in ipairs({ 'discord', 'fivem', 'license', 'steam' }) do
        if input:find('^' .. field) then
            local id = normalizeId(field, input)
            if not id then return nil end
            local rows = Storage.search(field, id, 1)
            if rows[1] then return rows[1].identifier end
            if createIfMissing then
                local acc = { identifier = id, coins = 0, name = 'Noch nicht beigetreten' }
                acc[field] = id
                Storage.create(acc)
                return id
            end
            return nil
        end
    end
    local acc = Storage.get(input)
    return acc and acc.identifier
end

--------------------------------------------------------------------------------
-- Daten für die UI
--------------------------------------------------------------------------------
local function shopData(src)
    local p = getPlayer(src)
    return {
        admin = isAdmin(src),
        name = playerName(src),
        balance = p and balanceOf(p.identifier) or 0,
        currency = Config.CurrencyName,
        theme = theme,
        branding = branding,
        categories = Config.Categories,
        items = publicItems(),
        packages = packages,
        storeUrl = Config.Tebex.StoreUrl
    }
end

local function adminItems()
    return deepCopy(items)
end

--------------------------------------------------------------------------------
-- Request-Handler (Client -> Server mit Antwort)
--------------------------------------------------------------------------------
local handlers = {}
local adminHandlers = {}

handlers.getData = function(src)
    return { ok = true, data = shopData(src) }
end

handlers.purchase = function(src, data)
    local now = os.time()
    lastAction[src] = lastAction[src] or {}
    if (lastAction[src].purchase or 0) + Config.PurchaseCooldown > now then
        return { ok = false, error = 'Bitte warte kurz vor dem nächsten Kauf.' }
    end
    lastAction[src].purchase = now

    local idx = type(data.itemId) == 'string' and findIndex(items, data.itemId)
    local item = idx and items[idx]
    if not item or item.disabled then
        return { ok = false, error = 'Dieser Artikel ist nicht mehr verfügbar.' }
    end

    local p = getPlayer(src)
    if not p then return { ok = false, error = 'Dein Konto konnte nicht geladen werden.' } end

    local price = int(item.price, 0, Config.MaxCoins)
    local paid, balance = Storage.trySpend(p.identifier, price)
    if not paid then
        return { ok = false, error = ('Nicht genug %s. Dir fehlen %s.'):format(Config.CurrencyName, fmt(price - balance)), balance = balance }
    end

    local success, err = Rewards.give(src, p, item)
    if not success then
        balance = Storage.addCoins(p.identifier, price)
        addLog('purchase', 'Kauf fehlgeschlagen', playerName(src), item.name, ('%s – erstattet'):format(err or 'Fehler'))
        return { ok = false, error = (err or 'Ausgabe fehlgeschlagen.') .. ' Deine Coins wurden erstattet.', balance = balance }
    end

    addLog('purchase', 'Kauf', playerName(src), item.name, ('-%s Coins (Rest: %s) | %s'):format(fmt(price), fmt(balance), p.identifier))
    TriggerEvent('nx_coinshop:purchased', src, item.id, price)
    return { ok = true, balance = balance, message = ('%s gekauft!'):format(item.name) }
end

-- Admin --------------------------------------------------------------------

adminHandlers.overview = function()
    local online = {}
    for _, sid in ipairs(GetPlayers()) do
        local src = tonumber(sid)
        local p = getPlayer(src)
        if p then
            local acc = Storage.get(p.identifier) or p
            online[#online + 1] = accountView(acc)
        end
    end
    table.sort(online, function(a, b) return (a.serverId or 0) < (b.serverId or 0) end)
    local top = {}
    for _, acc in ipairs(Storage.top(5)) do top[#top + 1] = accountView(acc) end
    return {
        ok = true,
        online = online,
        top = top,
        items = adminItems(),
        packages = packages,
        logs = logs,
        info = {
            storage = Storage.mode == 'mysql' and 'MySQL' or 'KVP',
            framework = Rewards.frameworkName(),
            allowCommands = Config.AllowPanelCommands,
            tebex = Config.Tebex.Enabled and Config.Tebex.Secret ~= '',
            maxCoins = Config.MaxCoins
        }
    }
end

adminHandlers.search = function(_, data)
    local field = data.field
    local query = tostring(data.query or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if query == '' then return { ok = false, error = 'Bitte eine ID oder einen Namen eingeben.' } end

    -- Automatisch erkennen
    if field == 'auto' then
        local q = query:gsub('%s', '')
        if q:match('^<@!?%d+>$') or q:match('^discord:') then field = 'discord'
        elseif q:match('^fivem:') then field = 'fivem'
        elseif q:match('^license2?:') then field = 'license'
        elseif q:match('^steam:') then field = 'steam'
        elseif q:match('^%d+$') then
            if #q >= 15 then field = 'discord'
            elseif #q <= 4 and GetPlayerName(tonumber(q)) then field = 'server'
            else field = 'fivem' end
        elseif q:match('^%x+$') and #q == 40 then field = 'license'
        else field = 'name' end
    end

    local results = {}
    if field == 'server' then
        local sid = tonumber(query)
        if not sid or not GetPlayerName(sid) then
            return { ok = true, field = field, results = {}, normalized = nil }
        end
        local p = getPlayer(sid)
        local acc = p and Storage.get(p.identifier)
        if acc then results[1] = accountView(acc) end
        return { ok = true, field = field, results = results }
    elseif field == 'name' then
        if #query < 2 then return { ok = false, error = 'Mindestens 2 Zeichen eingeben.' } end
        for _, acc in ipairs(Storage.search('name', query, 25)) do results[#results + 1] = accountView(acc) end
        return { ok = true, field = field, results = results }
    elseif field == 'discord' or field == 'fivem' or field == 'license' or field == 'steam' then
        local id = normalizeId(field, query)
        if not id then return { ok = false, error = 'Diese ID ist ungültig.' } end
        for _, acc in ipairs(Storage.search(field, id, 25)) do results[#results + 1] = accountView(acc) end
        return { ok = true, field = field, results = results, normalized = id }
    end
    return { ok = false, error = 'Unbekannter Suchtyp.' }
end

adminHandlers.account = function(_, data)
    local acc = type(data.identifier) == 'string' and Storage.get(data.identifier)
    if not acc then return { ok = false, error = 'Konto nicht gefunden.' } end
    return { ok = true, account = accountView(acc) }
end

adminHandlers.setCoins = function(src, data)
    if type(data.identifier) ~= 'string' then return { ok = false, error = 'Kein Spieler ausgewählt.' } end
    local acc = Storage.get(data.identifier)
    if not acc then return { ok = false, error = 'Konto nicht gefunden.' } end
    local amount = int(data.amount, 0, Config.MaxCoins)
    if data.mode ~= 'set' and amount <= 0 then return { ok = false, error = 'Bitte einen Betrag größer 0 eingeben.' } end

    local before = acc.coins
    local balance, err = changeCoins(acc.identifier, data.mode, amount)
    if not balance then return { ok = false, error = err } end

    local reason = cleanText(data.reason, 80) or ''
    local labels = { set = 'Coins gesetzt', add = 'Coins hinzugefügt', remove = 'Coins abgezogen' }
    addLog('coins', labels[data.mode], playerName(src), acc.name or acc.identifier,
        ('%s → %s | %s%s'):format(fmt(before), fmt(balance), acc.identifier, reason ~= '' and (' | ' .. reason) or ''))

    local target = onlineByIdentifier(acc.identifier)
    if target and target ~= src then
        local diff = balance - before
        TriggerClientEvent('nx_coinshop:notify', target, {
            type = diff >= 0 and 'success' or 'info',
            text = diff >= 0 and ('Du hast %s %s erhalten.'):format(fmt(diff), Config.CurrencyName)
                or ('Dein Kontostand wurde auf %s %s geändert.'):format(fmt(balance), Config.CurrencyName)
        })
    end

    acc.coins = balance
    return { ok = true, account = accountView(acc), message = ('Neuer Kontostand: %s %s'):format(fmt(balance), Config.CurrencyName) }
end

adminHandlers.createAccount = function(src, data)
    local field = data.field
    if field ~= 'discord' and field ~= 'fivem' and field ~= 'license' then
        return { ok = false, error = 'Konten können nur per Discord-, FiveM- oder License-ID angelegt werden.' }
    end
    local id = normalizeId(field, data.value)
    if not id then return { ok = false, error = 'Diese ID ist ungültig.' } end
    if Storage.search(field, id, 1)[1] then return { ok = false, error = 'Für diese ID existiert bereits ein Konto.' } end

    local amount = int(data.amount, 0, Config.MaxCoins)
    local acc = { identifier = id, coins = amount, name = 'Noch nicht beigetreten' }
    acc[field] = id
    acc = Storage.create(acc)
    addLog('coins', 'Konto angelegt', playerName(src), id, ('Startguthaben %s Coins'):format(fmt(amount)))
    return { ok = true, account = accountView(acc), message = 'Konto angelegt – die Coins werden beim ersten Join gutgeschrieben.' }
end

adminHandlers.deleteAccount = function(src, data)
    local acc = type(data.identifier) == 'string' and Storage.get(data.identifier)
    if not acc then return { ok = false, error = 'Konto nicht gefunden.' } end
    if onlineByIdentifier(acc.identifier) then return { ok = false, error = 'Spieler ist online – Konto kann nicht gelöscht werden.' } end
    Storage.delete(acc.identifier)
    addLog('admin', 'Konto gelöscht', playerName(src), acc.name or acc.identifier, ('%s (%s Coins)'):format(acc.identifier, fmt(acc.coins)))
    return { ok = true, message = 'Konto gelöscht.' }
end

local function sanitizeReward(input, old)
    input = type(input) == 'table' and input or {}
    local t = input.type
    if t == 'item' then
        local name = type(input.name) == 'string' and input.name:gsub('[^%w_%-]', ''):sub(1, 60) or ''
        if name == '' then return nil, 'Bitte einen Item-Namen angeben.' end
        return { type = 'item', name = name, amount = int(input.amount, 1, 100000) }
    elseif t == 'money' then
        local amount = int(input.amount, 1, 1000000000)
        return { type = 'money', amount = amount }
    elseif t == 'command' or t == 'event' then
        if not Config.AllowPanelCommands then
            if old and old.type == t then return deepCopy(old) end
            return nil, 'Befehle/Events dürfen nur in der config.lua angelegt werden (Config.AllowPanelCommands).'
        end
        if t == 'command' then
            local cmd = cleanText(input.command, 200)
            if not cmd or cmd == '' then return nil, 'Bitte einen Befehl angeben.' end
            return { type = 'command', command = cmd }
        end
        local ev = type(input.event) == 'string' and input.event:gsub('[^%w_%-:%.]', ''):sub(1, 80) or ''
        if ev == '' then return nil, 'Bitte einen Event-Namen angeben.' end
        return { type = 'event', event = ev }
    end
    return { type = 'none' }
end

adminHandlers.saveItem = function(src, data)
    local input = type(data.item) == 'table' and data.item or {}
    local idx = type(input.originalId) == 'string' and findIndex(items, input.originalId)
    local old = idx and items[idx]

    local name = cleanText(input.name, 48)
    if not name or name == '' then return { ok = false, error = 'Bitte einen Namen angeben.' } end
    local category = categoryIds[input.category] and input.category or Config.Categories[1].id

    local reward, err = sanitizeReward(input.reward, old and old.reward)
    if not reward then return { ok = false, error = err } end

    local id = old and old.id or cleanSlug(input.id or name, 40)
    if not id then id = 'item-' .. os.time() end
    if not old and findIndex(items, id) then id = id .. '-' .. math.random(100, 999) end

    local item = {
        id = id,
        name = name,
        description = cleanText(input.description, 160) or '',
        category = category,
        price = int(input.price, 0, Config.MaxCoins),
        image = cleanUrl(input.image),
        featured = input.featured == true,
        badge = cleanText(input.badge, 16) or '',
        disabled = input.disabled == true,
        reward = reward
    }

    if old then items[idx] = item else items[#items + 1] = item end
    kvSet(KEY_ITEMS, items)
    addLog('admin', old and 'Artikel bearbeitet' or 'Artikel erstellt', playerName(src), item.name, ('%s Coins | %s'):format(fmt(item.price), reward.type))
    TriggerClientEvent('nx_coinshop:refresh', -1)
    return { ok = true, items = adminItems(), id = item.id, message = 'Artikel gespeichert.' }
end

adminHandlers.deleteItem = function(src, data)
    local idx = type(data.id) == 'string' and findIndex(items, data.id)
    if not idx then return { ok = false, error = 'Artikel nicht gefunden.' } end
    local removed = table.remove(items, idx)
    kvSet(KEY_ITEMS, items)
    addLog('admin', 'Artikel gelöscht', playerName(src), removed.name, removed.id)
    TriggerClientEvent('nx_coinshop:refresh', -1)
    return { ok = true, items = adminItems(), message = 'Artikel gelöscht.' }
end

adminHandlers.moveItem = function(_, data)
    local idx = type(data.id) == 'string' and findIndex(items, data.id)
    local dir = data.dir == 'up' and -1 or 1
    if not idx or not items[idx + dir] then return { ok = true, items = adminItems() } end
    items[idx], items[idx + dir] = items[idx + dir], items[idx]
    kvSet(KEY_ITEMS, items)
    TriggerClientEvent('nx_coinshop:refresh', -1)
    return { ok = true, items = adminItems() }
end

adminHandlers.savePackage = function(src, data)
    local input = type(data.package) == 'table' and data.package or {}
    local idx = type(input.originalId) == 'string' and findIndex(packages, input.originalId)
    local name = cleanText(input.name, 32)
    if not name or name == '' then return { ok = false, error = 'Bitte einen Namen angeben.' } end

    local id = idx and packages[idx].id or cleanSlug(input.id or ('coins-' .. tostring(input.coins)), 40) or ('pkg-' .. os.time())
    if not idx and findIndex(packages, id) then id = id .. '-' .. math.random(100, 999) end

    local pkg = {
        id = id,
        name = name,
        coins = int(input.coins, 1, Config.MaxCoins),
        price = cleanText(input.price, 20) or '',
        bonus = cleanText(input.bonus, 16) or '',
        featured = input.featured == true,
        url = cleanUrl(input.url)
    }
    if idx then packages[idx] = pkg else packages[#packages + 1] = pkg end
    kvSet(KEY_PACKAGES, packages)
    addLog('admin', idx and 'Coin-Paket bearbeitet' or 'Coin-Paket erstellt', playerName(src), pkg.name, ('%s Coins | %s'):format(fmt(pkg.coins), pkg.price))
    TriggerClientEvent('nx_coinshop:refresh', -1)
    return { ok = true, packages = packages, id = pkg.id, message = 'Paket gespeichert.' }
end

adminHandlers.deletePackage = function(src, data)
    local idx = type(data.id) == 'string' and findIndex(packages, data.id)
    if not idx then return { ok = false, error = 'Paket nicht gefunden.' } end
    local removed = table.remove(packages, idx)
    kvSet(KEY_PACKAGES, packages)
    addLog('admin', 'Coin-Paket gelöscht', playerName(src), removed.name, removed.id)
    TriggerClientEvent('nx_coinshop:refresh', -1)
    return { ok = true, packages = packages, message = 'Paket gelöscht.' }
end

adminHandlers.saveDesign = function(src, data)
    theme = sanitizeTheme(data.theme)
    local b = type(data.branding) == 'table' and data.branding or {}
    branding = {
        logo        = (cleanText(b.logo, 2) or Config.Branding.logo):upper(),
        serverName  = cleanText(b.serverName, 24) or Config.Branding.serverName,
        tagline     = cleanText(b.tagline, 24) or Config.Branding.tagline,
        bannerTitle = cleanText(b.bannerTitle, 48) or Config.Branding.bannerTitle,
        bannerText  = cleanText(b.bannerText, 180) or Config.Branding.bannerText,
        bannerImage = cleanUrl(b.bannerImage)
    }
    if branding.logo == '' then branding.logo = Config.Branding.logo end
    kvSet(KEY_THEME, theme)
    kvSet(KEY_BRANDING, branding)
    addLog('admin', 'Design geändert', playerName(src), '-', theme.name)
    TriggerClientEvent('nx_coinshop:refresh', -1)
    return { ok = true, theme = theme, branding = branding, message = 'Design gespeichert.' }
end

adminHandlers.resetDesign = function(src)
    theme = deepCopy(Config.DefaultTheme)
    branding = deepCopy(Config.Branding)
    kvSet(KEY_THEME, theme)
    kvSet(KEY_BRANDING, branding)
    addLog('admin', 'Design zurückgesetzt', playerName(src), '-', '-')
    TriggerClientEvent('nx_coinshop:refresh', -1)
    return { ok = true, theme = theme, branding = branding, message = 'Standard-Design wiederhergestellt.' }
end

adminHandlers.clearLogs = function(src)
    logs = {}
    kvSet(KEY_LOGS, logs)
    addLog('admin', 'Logs geleert', playerName(src), '-', '-')
    return { ok = true, logs = logs }
end

adminHandlers.syncTebex = function(src)
    if not Config.Tebex.Enabled or Config.Tebex.Secret == '' then
        return { ok = false, error = 'Tebex ist in der config.lua nicht aktiviert (Enabled/Secret).' }
    end
    local p = promise.new()
    PerformHttpRequest(Config.Tebex.BaseUrl .. '/packages', function(status, body)
        p:resolve({ status = status, body = body })
    end, 'GET', '', { ['X-Tebex-Secret'] = Config.Tebex.Secret, ['Accept'] = 'application/json' })
    local res = Citizen.Await(p)
    if res.status ~= 200 then
        return { ok = false, error = ('Tebex antwortet mit HTTP %s. Secret prüfen.'):format(tostring(res.status)) }
    end
    local ok, payload = pcall(json.decode, res.body or '')
    if not ok or type(payload) ~= 'table' then return { ok = false, error = 'Tebex-Antwort konnte nicht gelesen werden.' } end
    local list = payload.data or payload

    local synced = {}
    for _, pk in ipairs(list) do
        local id = tostring(pk.id or '')
        if id ~= '' then
            local name = tostring(pk.name or ('Paket ' .. id))
            local coins = tonumber((name:gsub('[%.%s]', '')):match('(%d+)')) or 0
            local price = pk.price
            if type(price) == 'number' then price = (('%.2f'):format(price)):gsub('%.', ',') .. ' €' end
            synced[#synced + 1] = {
                id = 'tebex-' .. id,
                name = cleanText(name, 32) or name:sub(1, 32),
                coins = coins,
                price = tostring(price or ''),
                bonus = '',
                featured = false,
                url = Config.Tebex.StoreUrl:gsub('/$', '') .. '/package/' .. id
            }
        end
    end
    if #synced == 0 then return { ok = false, error = 'Keine Pakete bei Tebex gefunden.' } end
    packages = synced
    kvSet(KEY_PACKAGES, packages)
    addLog('admin', 'Tebex synchronisiert', playerName(src), '-', ('%d Pakete'):format(#synced))
    TriggerClientEvent('nx_coinshop:refresh', -1)
    return { ok = true, packages = packages, message = ('%d Pakete von Tebex übernommen.'):format(#synced) }
end

RegisterNetEvent('nx_coinshop:request', function(reqId, name, data)
    local src = source
    if type(reqId) ~= 'number' or type(name) ~= 'string' or #name > 40 then return end
    data = type(data) == 'table' and data or {}

    -- Spam-Schutz gegen Modmenüs/Executor
    local now = os.time()
    local r = rate[src]
    if not r or now - r.window >= RATE_WINDOW then
        r = { window = now, count = 0 }
        rate[src] = r
    end
    r.count = r.count + 1
    if r.count > RATE_MAX then
        if not r.warned then
            r.warned = true
            addLog('blocked', 'Anfrage-Spam blockiert', playerName(src), name, table.concat(GetPlayerIdentifiers(src), ', '))
        end
        return
    end

    local function reply(result)
        TriggerClientEvent('nx_coinshop:response', src, reqId, result)
    end

    while not ready do Wait(100) end

    local handler = handlers[name]
    local adminName = name:match('^admin:(.+)$')
    if adminName then
        handler = adminHandlers[adminName]
        if handler and not isAdmin(src) then
            addLog('blocked', 'Unerlaubte Admin-Aktion', playerName(src), adminName, table.concat(GetPlayerIdentifiers(src), ', '))
            return reply({ ok = false, error = 'Keine Berechtigung.' })
        end
    end
    if not handler then return reply({ ok = false, error = 'Unbekannte Aktion.' }) end

    local ok, result = pcall(handler, src, data)
    if not ok then
        print(('^1[NX-Coinshop] Fehler in "%s": %s^0'):format(name, result))
        return reply({ ok = false, error = 'Serverfehler – siehe Konsole.' })
    end
    reply(result)
end)

--------------------------------------------------------------------------------
-- Spieler-Lifecycle
--------------------------------------------------------------------------------
AddEventHandler('playerJoining', function()
    local src = source
    CreateThread(function()
        while not ready do Wait(250) end
        ensureAccount(src)
    end)
end)

AddEventHandler('playerDropped', function()
    players[source] = nil
    lastAction[source] = nil
    rate[source] = nil
end)

--------------------------------------------------------------------------------
-- Konsolen-/Tebex-Befehle
--   coinshop_add    <ziel> <betrag>
--   coinshop_remove <ziel> <betrag>
--   coinshop_set    <ziel> <betrag>
--   coinshop_check  <ziel>
-- ziel = Server-ID | discord:ID | fivem:ID | license:HASH
--------------------------------------------------------------------------------
local function consoleReply(src, text)
    if src == 0 then print('[NX-Coinshop] ' .. text)
    else TriggerClientEvent('nx_coinshop:notify', src, { type = 'info', text = text }) end
end

local function registerCoinCommand(cmd, mode)
    RegisterCommand(cmd, function(src, args)
        if src ~= 0 and not isAdmin(src) then return end
        while not ready do Wait(100) end
        local target, amount = args[1], tonumber(args[2])
        if not target or (mode ~= 'check' and not amount) then
            return consoleReply(src, ('Benutzung: %s <Server-ID|discord:ID|fivem:ID|license:HASH>%s'):format(cmd, mode ~= 'check' and ' <Betrag>' or ''))
        end
        local identifier = resolveTarget(target, mode == 'add' or mode == 'set')
        if not identifier then return consoleReply(src, 'Spieler/Konto nicht gefunden: ' .. target) end
        if mode == 'check' then
            return consoleReply(src, ('%s hat %s Coins.'):format(identifier, fmt(balanceOf(identifier))))
        end
        local before = balanceOf(identifier)
        local balance, err = changeCoins(identifier, mode, amount)
        if not balance then return consoleReply(src, err) end
        local acc = Storage.get(identifier)
        addLog('coins', ('Konsole: %s'):format(cmd), src == 0 and 'Konsole/Tebex' or playerName(src), acc and acc.name or identifier,
            ('%s → %s | %s'):format(fmt(before), fmt(balance), identifier))
        local online = onlineByIdentifier(identifier)
        if online and mode == 'add' then
            TriggerClientEvent('nx_coinshop:notify', online, { type = 'success', text = ('Du hast %s %s erhalten. Danke für deinen Support!'):format(fmt(amount), Config.CurrencyName) })
        end
        consoleReply(src, ('%s: %s → %s Coins'):format(identifier, fmt(before), fmt(balance)))
    end, true)
end

registerCoinCommand('coinshop_add', 'add')
registerCoinCommand('coinshop_remove', 'remove')
registerCoinCommand('coinshop_set', 'set')
registerCoinCommand('coinshop_check', 'check')

--------------------------------------------------------------------------------
-- Exports für andere Resources
--   exports['NX-Coinshop']:GetCoins(src)
--   exports['NX-Coinshop']:AddCoins(src, amount)
--   exports['NX-Coinshop']:RemoveCoins(src, amount)  -> bool
--   exports['NX-Coinshop']:SetCoins(src, amount)
--------------------------------------------------------------------------------
exports('GetCoins', function(src)
    local p = getPlayer(src)
    return p and balanceOf(p.identifier) or 0
end)

exports('AddCoins', function(src, amount)
    local p = getPlayer(src)
    if not p then return false end
    return changeCoins(p.identifier, 'add', amount) ~= nil
end)

exports('RemoveCoins', function(src, amount)
    local p = getPlayer(src)
    if not p then return false end
    local ok, balance = Storage.trySpend(p.identifier, int(amount, 0, Config.MaxCoins))
    if ok then pushBalance(p.identifier, balance) end
    return ok
end)

exports('SetCoins', function(src, amount)
    local p = getPlayer(src)
    if not p then return false end
    return changeCoins(p.identifier, 'set', amount) ~= nil
end)

--------------------------------------------------------------------------------
-- Start
--------------------------------------------------------------------------------
local function migrateLegacyBalances()
    if GetResourceKvpInt('nxcs:migrated_v2') == 1 then return end
    local prefix = 'NX_COINSHOP:coins:'
    local handle = StartFindKvp(prefix)
    local count = 0
    if handle ~= -1 then
        repeat
            local key = FindKvp(handle)
            if key then
                local identifier = key:sub(#prefix + 1)
                local coins = GetResourceKvpInt(key)
                if coins > 0 and identifier:find('^license:') then
                    if Storage.get(identifier) then
                        Storage.addCoins(identifier, coins)
                    else
                        Storage.create({ identifier = identifier, license = identifier, coins = coins, name = 'Migriert' })
                    end
                    count = count + 1
                end
            end
        until not key
        EndFindKvp(handle)
    end
    SetResourceKvpInt('nxcs:migrated_v2', 1)
    if count > 0 then print(('^2[NX-Coinshop] %d Kontostände aus Version 1 übernommen.^0'):format(count)) end
end

CreateThread(function()
    loadCatalog()
    Storage.init()
    migrateLegacyBalances()
    ready = true
    for _, sid in ipairs(GetPlayers()) do
        ensureAccount(tonumber(sid))
    end
    print(('^2[NX-Coinshop] bereit – %d Artikel, %d Coin-Pakete, Framework: %s^0'):format(#items, #packages, Rewards.frameworkName()))
end)

AddEventHandler('onResourceStop', function(res)
    if res == RESOURCE then players = {} end
end)
