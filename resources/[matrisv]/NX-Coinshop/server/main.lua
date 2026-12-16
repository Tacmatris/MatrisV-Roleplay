--[[
    NX-Coinshop – Server
    Alle Entscheidungen (Preise, Guthaben, Lieferungen, Slots, VIP, Tebex) werden ausschließlich hier getroffen.
    Der Client schickt nur Wünsche (Produkt-ID, Code) – nie Preise, Mengen oder Identifier.
]]

local RESOURCE = GetCurrentResourceName()
local THEME_KEY = 'NX_COINSHOP:theme'
local PACKAGES_KEY = 'NX_COINSHOP:packages'
local CATEGORIES_KEY = 'NX_COINSHOP:categories'
local LOG_KEY = 'NX_COINSHOP:logs'
local TEBEX_PACKAGES_KEY = 'NX_COINSHOP:tebex_packages'
local LEGACY_COIN_KEY = 'NX_COINSHOP:coins'

local function safeTableName(value, fallback)
    return type(value) == 'string' and value:match('^[%w_]+$') and value or fallback
end

local COIN_TABLE = safeTableName(Config.TableName, 'nx_coinshop')
local PURCHASE_TABLE = safeTableName(Config.PurchaseTableName, 'nx_coinshop_purchases')
local SLOT_TABLE = 'nx_coinshop_slots'
local VIP_TABLE = 'nx_coinshop_vip'
local TEBEX_TABLE = 'nx_coinshop_tebex'
local SUBSCRIPTION_TABLE = 'nx_coinshop_subscriptions'
local IMAGE_TABLE = 'nx_coinshop_images'
local USERS_TABLE = safeTableName(Config.CharacterSlots.UsersTable, 'users')
local USERS_ID_COLUMN = safeTableName(Config.CharacterSlots.IdentifierColumn, 'identifier')
local MAX_BALANCE = math.min(2147483647, math.floor(tonumber(Config.MaxBalance) or 2147483647))

local dbReady = false
local vehicleStorage
local accountLocks = {}
local ensuredAccounts = {}
local throttles = {}
local redeemFailures = {}
local ESX

---------------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------------

local function playerSource(value)
    local src = tonumber(value)
    if not src or src < 1 or src % 1 ~= 0 then return nil end
    if not GetPlayerName(src) then return nil end
    return src
end

local function cleanText(value, maxLength)
    if type(value) ~= 'string' then return '' end
    local text = value:gsub('[%c]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    -- UTF-8 sicher kürzen (keine halben Umlaute)
    if #text > maxLength then
        text = text:sub(1, maxLength)
        while #text > 0 and not utf8.len(text) do text = text:sub(1, -2) end
    end
    return text
end

local function notify(src, kind, text)
    if src then TriggerClientEvent('nx_coinshop:notice', src, { type = kind, text = text }) end
end

-- true = Anfrage wird verworfen (zu schnell hintereinander)
local function throttled(src, key, ms)
    local now = GetGameTimer()
    throttles[src] = throttles[src] or {}
    local last = throttles[src][key]
    if last and now - last < ms then return true end
    throttles[src][key] = now
    return false
end

local function normalizeFiveMId(value)
    if type(value) ~= 'string' and type(value) ~= 'number' then return nil end
    local normalized = tostring(value):lower():gsub('^%s+', ''):gsub('%s+$', '')
    return normalized:match('^fivem:(%d+)$') or normalized:match('^(%d+)$')
end

local function playerLicense(src)
    src = playerSource(src)
    if not src then return nil end
    local license = GetPlayerIdentifierByType(src, 'license')
    if type(license) == 'string' and license:match('^license:%x+$') then return license end
    return nil -- kein Fallback auf IP o. Ä.: ohne Rockstar-Lizenz kein Shopzugriff
end

local function playerFiveMId(src)
    return normalizeFiveMId(GetPlayerIdentifierByType(src, 'fivem'))
end

local function playerName(src)
    local name = src and GetPlayerName(src)
    return name and cleanText(name, 80) or ('ID %s'):format(tostring(src))
end

local function isAdmin(src)
    src = playerSource(src)
    if not src then return false end
    if Config.AdminAce and IsPlayerAceAllowed(src, Config.AdminAce) then return true end
    local fiveMId = playerFiveMId(src)
    if not fiveMId then return false end
    for _, allowed in ipairs(Config.AdminFiveMIds or {}) do
        if normalizeFiveMId(allowed) == fiveMId then return true end
    end
    return false
end

local function cacheFiveMIdentifier(src)
    local license = playerLicense(src)
    local fiveMId = license and playerFiveMId(src)
    if fiveMId then
        local key = 'NX_COINSHOP:fivem:' .. fiveMId
        if GetResourceKvpString(key) ~= license then SetResourceKvp(key, license) end
    end
    return license
end

local function licenseFromFiveMId(fiveMId)
    fiveMId = normalizeFiveMId(fiveMId)
    if not fiveMId then return nil end
    local mapped = GetResourceKvpString('NX_COINSHOP:fivem:' .. fiveMId)
    if mapped and mapped:match('^license:%x+$') then return mapped end
    return nil
end

local function findOnlinePlayer(license)
    for _, playerId in ipairs(GetPlayers()) do
        local src = tonumber(playerId)
        if src and playerLicense(src) == license then return src end
    end
end

-- Führt fn exklusiv pro Account aus (verhindert parallele Käufe / Doppel-Einlösungen)
local function withAccountLock(account, fn)
    if accountLocks[account] then return false, 'busy' end
    accountLocks[account] = true
    local ok, a, b, c = xpcall(fn, debug.traceback)
    accountLocks[account] = nil
    if not ok then
        print(('[NX-Coinshop] ^1Fehler (%s): %s^7'):format(account, tostring(a)))
        return false, 'error'
    end
    return true, a, b, c
end

local function kvGet(key, fallback)
    local value = GetResourceKvpString(key)
    if not value then return fallback end
    local ok, decoded = pcall(json.decode, value)
    if ok and decoded ~= nil then return decoded end
    return fallback
end

local function kvSet(key, value)
    SetResourceKvp(key, json.encode(value))
end

local function addLog(action, actor, target, details)
    local logs = kvGet(LOG_KEY, {})
    while #logs >= 150 do table.remove(logs, 1) end
    logs[#logs + 1] = {
        time = os.time(),
        action = tostring(action),
        actor = tostring(actor),
        target = tostring(target or '-'),
        details = tostring(details or '-')
    }
    kvSet(LOG_KEY, logs)
end

local function discordLog(title, description, color)
    if type(Config.DiscordWebhook) ~= 'string' or not Config.DiscordWebhook:match('^https://') then return end
    PerformHttpRequest(Config.DiscordWebhook, function() end, 'POST', json.encode({
        username = 'NX-Coinshop',
        embeds = { {
            title = title,
            description = description,
            color = color or 5505204,
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ')
        } }
    }), { ['Content-Type'] = 'application/json' })
end

local function httpAwait(url, method, body, headers)
    local p = promise.new()
    PerformHttpRequest(url, function(status, responseBody)
        p:resolve({ status = status, body = responseBody })
    end, method or 'GET', body or '', headers or {})
    SetTimeout(15000, function()
        if p.state == 0 then p:resolve({ status = 0, body = nil }) end
    end)
    local result = Citizen.Await(p)
    return result.status, result.body
end

---------------------------------------------------------------------------
-- Framework (ESX / QBCore optional)
---------------------------------------------------------------------------

local function getESX()
    if ESX then return ESX end
    if GetResourceState('es_extended') == 'started' then
        local ok, shared = pcall(function() return exports.es_extended:getSharedObject() end)
        if ok then ESX = shared end
    end
    return ESX
end

-- Kennung des aktuell gespielten Charakters (z. B. char1:xxxx) – nil, wenn noch kein Charakter geladen ist
local function characterId(src)
    local esx = getESX()
    if esx then
        local xPlayer = esx.GetPlayerFromId(src)
        return xPlayer and xPlayer.identifier or nil
    end
    if GetResourceState('qb-core') == 'started' then
        local ok, player = pcall(function() return exports['qb-core']:GetCoreObject().Functions.GetPlayer(src) end)
        if ok and player then return player.PlayerData.citizenid end
        return nil
    end
    return playerLicense(src)
end

---------------------------------------------------------------------------
-- Coins (MySQL, atomar)
---------------------------------------------------------------------------

local function ensureAccount(account)
    if ensuredAccounts[account] then return true end
    local exists = MySQL.scalar.await(('SELECT 1 FROM `%s` WHERE `identifier` = ? LIMIT 1'):format(COIN_TABLE), { account })
    if not exists then
        -- Übernahme des alten KVP-Guthabens (vorherige Version speicherte Coins in der KVP-Datenbank)
        local legacyKey = LEGACY_COIN_KEY .. ':' .. account
        local legacy = math.max(0, GetResourceKvpInt(legacyKey))
        MySQL.update.await(('INSERT IGNORE INTO `%s` (`identifier`, `coins`) VALUES (?, ?)'):format(COIN_TABLE), { account, legacy })
        if legacy > 0 then
            DeleteResourceKvp(legacyKey)
            addLog('migration', 'System', account, ('%d Coins aus KVP übernommen'):format(legacy))
        end
    end
    ensuredAccounts[account] = true
    return true
end

local function getBalance(account)
    if not dbReady or type(account) ~= 'string' then return 0 end
    ensureAccount(account)
    return tonumber(MySQL.scalar.await(('SELECT `coins` FROM `%s` WHERE `identifier` = ?'):format(COIN_TABLE), { account })) or 0
end

local function addCoins(account, amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return true end
    ensureAccount(account)
    local changed = MySQL.update.await(
        ('UPDATE `%s` SET `coins` = LEAST(?, CAST(`coins` AS SIGNED) + ?) WHERE `identifier` = ?'):format(COIN_TABLE),
        { MAX_BALANCE, amount, account }
    )
    return (tonumber(changed) or 0) >= 0
end

-- Zieht nur ab, wenn genug Guthaben vorhanden ist (eine SQL-Anweisung = keine Race-Condition)
local function spendCoins(account, amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false end
    ensureAccount(account)
    local changed = MySQL.update.await(
        ('UPDATE `%s` SET `coins` = `coins` - ? WHERE `identifier` = ? AND `coins` >= ?'):format(COIN_TABLE),
        { amount, account, amount }
    )
    return tonumber(changed) == 1
end

local function deductCoins(account, amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return end
    ensureAccount(account)
    MySQL.update.await(
        ('UPDATE `%s` SET `coins` = GREATEST(0, `coins` - ?) WHERE `identifier` = ?'):format(COIN_TABLE),
        { amount, account }
    )
end

---------------------------------------------------------------------------
-- VIP
---------------------------------------------------------------------------

local vipById = {}
for rank, tier in ipairs(Config.Vip.Tiers or {}) do
    if type(tier.id) == 'string' and tier.id:match('^[%w_]+$') then
        local function pct(value) return math.max(0, math.min(100, math.floor(tonumber(value) or 0))) end
        vipById[tier.id] = {
            id = tier.id,
            label = tier.label or tier.id,
            rank = rank,
            ace = tier.ace,
            slots = math.max(0, math.floor(tonumber(tier.slots) or 0)),
            discount = pct(tier.discount),
            paycheckBonus = pct(tier.paycheckBonus),
            dailyCoins = math.max(0, math.floor(tonumber(tier.dailyCoins) or 0)),
            inventoryWeight = math.max(0, math.floor(tonumber(tier.inventoryWeight) or 0)),
            discordRole = type(tier.discordRole) == 'string' and tier.discordRole:match('^%d+$') and tier.discordRole or nil
        }
    end
end

local function publicTier(tier, expires)
    return {
        id = tier.id, label = tier.label, slots = tier.slots, discount = tier.discount,
        paycheckBonus = tier.paycheckBonus, dailyCoins = tier.dailyCoins,
        inventoryWeight = tier.inventoryWeight, expires = expires
    }
end

local function vipTierList()
    local list = {}
    for _, tier in ipairs(Config.Vip.Tiers or {}) do
        if vipById[tier.id] then list[#list + 1] = publicTier(vipById[tier.id]) end
    end
    return list
end

-- Liefert die aktive VIP-Stufe (Datenbank oder ACE – die höhere gewinnt)
local function getVip(account, src)
    local best, expires
    if dbReady and account then
        local row = MySQL.single.await(
            ('SELECT `tier`, UNIX_TIMESTAMP(`expires_at`) AS `expires` FROM `%s` WHERE `identifier` = ? AND (`expires_at` IS NULL OR `expires_at` > NOW())'):format(VIP_TABLE),
            { account }
        )
        if row and vipById[row.tier] then
            best = vipById[row.tier]
            expires = tonumber(row.expires)
        end
    end
    if src then
        for _, tier in pairs(vipById) do
            if tier.ace and IsPlayerAceAllowed(src, tier.ace) and (not best or tier.rank > best.rank) then
                best, expires = tier, nil
            end
        end
    end
    if not best then return nil end
    return publicTier(best, expires)
end

local function vipDiscountedPrice(coins, vip)
    local discount = vip and vip.discount or 0
    if discount <= 0 then return coins end
    return math.max(1, math.ceil(coins * (100 - discount) / 100))
end

-- Discord-Rollen (optional): Bot-Token und Server-ID kommen aus der server.cfg
local function discordConfigured()
    return Config.Vip.Discord and Config.Vip.Discord.BotToken ~= '' and Config.Vip.Discord.GuildId:match('^%d+$') ~= nil
end

local function playerDiscordId(src)
    local id = src and GetPlayerIdentifierByType(src, 'discord')
    return type(id) == 'string' and id:match('^discord:(%d+)$') or nil
end

local function syncDiscordRoles(discordId, tierId)
    if not discordConfigured() or type(discordId) ~= 'string' or not discordId:match('^%d+$') then return end
    for _, tier in pairs(vipById) do
        if tier.discordRole then
            local method = tier.id == tierId and 'PUT' or 'DELETE'
            PerformHttpRequest(
                ('https://discord.com/api/v10/guilds/%s/members/%s/roles/%s'):format(Config.Vip.Discord.GuildId, discordId, tier.discordRole),
                function(status)
                    if status ~= 204 and status ~= 200 then
                        print(('[NX-Coinshop] ^3Discord-Rolle %s (%s) für %s: HTTP %s^7'):format(tier.id, method, discordId, tostring(status)))
                    end
                end,
                method, '', {
                    ['Authorization'] = 'Bot ' .. Config.Vip.Discord.BotToken,
                    ['Content-Type'] = 'application/json',
                    ['X-Audit-Log-Reason'] = 'NX-Coinshop VIP'
                })
        end
    end
end

-- Setzt alle VIP-Vorteile eines Spielers, der gerade online ist (Statebag, Inventargewicht)
local function applyVipToPlayer(src, vip)
    if not src then return end
    local state = Player(src).state
    state:set('nxVip', vip and vip.id or false, true)
    state:set('nxVipLevel', vip and vipById[vip.id] and vipById[vip.id].rank or 0, true)
    if GetResourceState('ox_inventory') == 'started' and characterId(src) then
        local baseWeight = math.floor(tonumber(Config.Vip.BaseInventoryWeight) or GetConvarInt('inventory:weight', 30000))
        pcall(function()
            exports.ox_inventory:SetMaxWeight(src, baseWeight + (vip and vip.inventoryWeight or 0))
        end)
    end
end

-- Nach jeder VIP-Änderung aufrufen (online-Effekte + Discord)
local function vipChanged(account, discordId)
    local src = findOnlinePlayer(account)
    local vip = getVip(account, src)
    applyVipToPlayer(src, vip)
    discordId = discordId or playerDiscordId(src)
    if not discordId and dbReady then
        discordId = MySQL.scalar.await(('SELECT `discord_id` FROM `%s` WHERE `identifier` = ?'):format(VIP_TABLE), { account })
    end
    syncDiscordRoles(discordId, vip and vip.id or nil)
    return vip
end

--[[
    days <= 0 = dauerhaft.
    - Gleiche Stufe: Laufzeit wird verlängert.
    - Höhere Stufe: ersetzt die alte (Laufzeit ab jetzt).
    - Niedrigere Stufe, während eine höhere aktiv ist: die höhere bleibt und wird um die Tage verlängert.
]]
local function setVip(account, tierId, days, source)
    local discordBefore
    if dbReady then
        discordBefore = MySQL.scalar.await(('SELECT `discord_id` FROM `%s` WHERE `identifier` = ?'):format(VIP_TABLE), { account })
    end
    if tierId == nil or tierId == '' or tierId == 'none' then
        MySQL.update.await(('DELETE FROM `%s` WHERE `identifier` = ?'):format(VIP_TABLE), { account })
        vipChanged(account, discordBefore)
        return true
    end
    local newTier = vipById[tierId]
    if not newTier then return false end
    days = math.max(0, math.floor(tonumber(days) or 0))
    source = cleanText(tostring(source or 'admin'), 100)

    local current = MySQL.single.await(([[
        SELECT `tier`, (`expires_at` IS NULL) AS `permanent`, (`expires_at` > NOW()) AS `active`
        FROM `%s` WHERE `identifier` = ?
    ]]):format(VIP_TABLE), { account })
    local currentTier = current and (tonumber(current.permanent) == 1 or tonumber(current.active) == 1) and vipById[current.tier] or nil
    local finalTier = (currentTier and currentTier.rank > newTier.rank) and currentTier.id or newTier.id
    local keepsCurrent = currentTier and currentTier.id == finalTier

    local online = findOnlinePlayer(account)
    local discordId = playerDiscordId(online) or discordBefore or ''

    local expiresSql
    local params
    if days == 0 or (keepsCurrent and tonumber(current.permanent) == 1) then
        expiresSql, params = 'NULL', {}
    elseif keepsCurrent then
        expiresSql, params = 'DATE_ADD(`expires_at`, INTERVAL ? DAY)', { days }
    else
        expiresSql, params = 'DATE_ADD(NOW(), INTERVAL ? DAY)', { days }
    end

    if current then
        local values = { finalTier, source, discordId }
        for _, value in ipairs(params) do values[#values + 1] = value end
        values[#values + 1] = account
        MySQL.update.await(('UPDATE `%s` SET `tier` = ?, `source` = ?, `discord_id` = NULLIF(?, \'\'), `expires_at` = %s WHERE `identifier` = ?'):format(VIP_TABLE, expiresSql), values)
    else
        local values = { account, finalTier, source, discordId }
        for _, value in ipairs(params) do values[#values + 1] = value end
        MySQL.update.await(('INSERT INTO `%s` (`identifier`, `tier`, `source`, `discord_id`, `expires_at`) VALUES (?, ?, ?, NULLIF(?, \'\'), %s)'):format(
            VIP_TABLE, expiresSql), values)
    end
    vipChanged(account, discordId ~= '' and discordId or nil)
    return true
end

-- Tägliche VIP-Coins (einmal pro 24 Stunden, atomar)
local function claimDailyVipCoins(src, account)
    local vip = getVip(account, src)
    if not vip or (vip.dailyCoins or 0) <= 0 then return end
    local claimed = MySQL.update.await(([[
        UPDATE `%s` SET `last_daily_at` = NOW()
        WHERE `identifier` = ? AND (`expires_at` IS NULL OR `expires_at` > NOW())
            AND (`last_daily_at` IS NULL OR `last_daily_at` <= DATE_SUB(NOW(), INTERVAL 1 DAY))
    ]]):format(VIP_TABLE), { account })
    if tonumber(claimed) == 1 then
        addCoins(account, vip.dailyCoins)
        addLog('vip_daily', playerName(src), account, ('%d Coins'):format(vip.dailyCoins))
        TriggerClientEvent('esx:showNotification', src, ('%s: %d Coins tägliche Belohnung erhalten!'):format(vip.label, vip.dailyCoins))
        notify(src, 'success', ('%s: %d Coins tägliche Belohnung erhalten!'):format(vip.label, vip.dailyCoins))
    end
end

-- Wird beim Laden eines Charakters ausgeführt
local function onVipPlayerLoaded(src)
    local account = playerLicense(src)
    if not account or not dbReady then return end
    local discordId = playerDiscordId(src)
    if discordId then
        MySQL.update.await(('UPDATE `%s` SET `discord_id` = ? WHERE `identifier` = ?'):format(VIP_TABLE), { discordId, account })
    end
    local vip = getVip(account, src)
    applyVipToPlayer(src, vip)
    if vip then
        syncDiscordRoles(discordId, vip.id)
        claimDailyVipCoins(src, account)
        if vip.expires and vip.expires - os.time() < 3 * 86400 then
            TriggerClientEvent('esx:showNotification', src, ('Dein %s läuft am %s ab.'):format(vip.label, os.date('%d.%m.%Y %H:%M', vip.expires)))
        end
    end
end

-- Abgelaufene VIPs aufräumen (Rollen entfernen, Vorteile zurücksetzen)
local function sweepExpiredVip()
    if not dbReady then return end
    local rows = MySQL.query.await(('SELECT `identifier`, `tier`, `discord_id` FROM `%s` WHERE `expires_at` IS NOT NULL AND `expires_at` <= NOW() LIMIT 100'):format(VIP_TABLE)) or {}
    for _, row in ipairs(rows) do
        local deleted = MySQL.update.await(('DELETE FROM `%s` WHERE `identifier` = ? AND `expires_at` IS NOT NULL AND `expires_at` <= NOW()'):format(VIP_TABLE), { row.identifier })
        if tonumber(deleted) == 1 then
            addLog('vip_expired', 'System', row.identifier, tostring(row.tier))
            local vip = vipChanged(row.identifier, row.discord_id)
            local online = findOnlinePlayer(row.identifier)
            if online and not vip then
                TriggerClientEvent('esx:showNotification', online, 'Dein VIP-Status ist abgelaufen. Verlängern kannst du ihn im Coinshop (F11).')
            end
        end
    end
end

-- Gehaltsbonus (ESX): zahlt im Intervall zusätzlich X % des Job-Gehalts auf das Bankkonto
local function payVipPaycheckBonus()
    local esx = getESX()
    if not esx or not dbReady then return end
    for _, playerId in ipairs(GetPlayers()) do
        local src = tonumber(playerId)
        local xPlayer = src and esx.GetPlayerFromId(src)
        local account = xPlayer and playerLicense(src)
        local salary = xPlayer and xPlayer.job and tonumber(xPlayer.job.grade_salary) or 0
        if account and salary > 0 then
            local vip = getVip(account, src)
            local bonus = vip and math.floor(salary * (vip.paycheckBonus or 0) / 100) or 0
            if bonus > 0 then
                xPlayer.addAccountMoney('bank', bonus, 'VIP-Gehaltsbonus')
                TriggerClientEvent('esx:showNotification', src, ('%s Gehaltsbonus: $%d'):format(vip.label, bonus))
            end
        end
    end
end

---------------------------------------------------------------------------
-- Charakter-Slots
---------------------------------------------------------------------------

local BASE_SLOTS = math.max(1, math.floor(tonumber(Config.CharacterSlots.BaseSlots) or 2))
local MAX_EXTRA = math.max(0, math.floor(tonumber(Config.CharacterSlots.MaxExtraSlots) or 3))

local function countCharacters(license)
    local hash = license:match('^license:(%x+)$')
    if not hash then return 0 end
    local prefix = tostring(Config.CharacterSlots.Prefix or 'char'):gsub('[%%_]', '')
    local ok, count = pcall(MySQL.scalar.await,
        ('SELECT COUNT(*) FROM `%s` WHERE `%s` LIKE ?'):format(USERS_TABLE, USERS_ID_COLUMN),
        { prefix .. '%:' .. hash })
    return ok and tonumber(count) or 0
end

-- Legt beim ersten Kontakt den Slot-Eintrag an. Bestehende Charaktere werden als Bestandsschutz übernommen.
local function ensureSlotRow(license)
    local row = MySQL.single.await(('SELECT `purchased_slots`, `legacy_slots` FROM `%s` WHERE `identifier` = ?'):format(SLOT_TABLE), { license })
    if row then return row end
    local existing = countCharacters(license)
    local purchased = math.max(0, math.min(MAX_EXTRA, existing - BASE_SLOTS))
    MySQL.update.await(
        ('INSERT IGNORE INTO `%s` (`identifier`, `purchased_slots`, `legacy_slots`) VALUES (?, ?, ?)'):format(SLOT_TABLE),
        { license, purchased, existing }
    )
    if existing > BASE_SLOTS then
        addLog('slot_legacy', 'System', license, ('%d bestehende Charaktere übernommen'):format(existing))
    end
    return { purchased_slots = purchased, legacy_slots = existing }
end

local function getSlotInfo(license, src)
    if not dbReady or not license then
        return { base = BASE_SLOTS, purchased = 0, vip = 0, legacy = 0, total = BASE_SLOTS, maxExtra = MAX_EXTRA, free = MAX_EXTRA, max = BASE_SLOTS + MAX_EXTRA }
    end
    local row = ensureSlotRow(license)
    local vip = getVip(license, src)
    local vipSlots = vip and vip.slots or 0
    local purchased = tonumber(row.purchased_slots) or 0
    local legacy = tonumber(row.legacy_slots) or 0
    local extra = math.min(MAX_EXTRA, purchased + vipSlots)
    return {
        base = BASE_SLOTS,
        purchased = purchased,
        vip = vipSlots,
        legacy = legacy,
        total = math.max(BASE_SLOTS + extra, legacy),
        maxExtra = MAX_EXTRA,
        free = math.max(0, MAX_EXTRA - purchased - vipSlots), -- so viele Slots können noch gekauft werden
        max = BASE_SLOTS + MAX_EXTRA
    }
end

-- Bucht Slots nur, wenn das Maximum nicht überschritten wird (in SQL geprüft)
local function addPurchasedSlots(license, amount, vipSlots)
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then return false end
    ensureSlotRow(license)
    local limit = MAX_EXTRA - (vipSlots or 0)
    local changed = MySQL.update.await(
        ('UPDATE `%s` SET `purchased_slots` = `purchased_slots` + ? WHERE `identifier` = ? AND `purchased_slots` + ? <= ?'):format(SLOT_TABLE),
        { amount, license, amount, limit }
    )
    return tonumber(changed) == 1
end

---------------------------------------------------------------------------
-- Katalog
---------------------------------------------------------------------------

local function currentPackages()
    local packages = kvGet(PACKAGES_KEY, {})
    return type(packages) == 'table' and packages or {}
end

local function currentCategories()
    local categories = kvGet(CATEGORIES_KEY, {})
    return type(categories) == 'table' and categories or {}
end

local function findPackage(id)
    if type(id) ~= 'string' or #id > 100 then return nil end
    for index, item in ipairs(currentPackages()) do
        if item.id == id then return item, index end
    end
end

local function findPackageByTebexId(tebexId)
    tebexId = tostring(tebexId or '')
    if tebexId == '' then return nil end
    for _, item in ipairs(currentPackages()) do
        if item.tebexPackageId and tostring(item.tebexPackageId) == tebexId then return item end
    end
end

local function categoryExists(categories, id)
    for _, category in ipairs(categories) do
        if category.id == id then return true end
    end
    return false
end

local function uniqueId(prefix, rows)
    local id
    repeat
        id = ('%s-%d-%06d'):format(prefix, os.time(), math.random(0, 999999))
    until not categoryExists(rows, id)
    return id
end

---------------------------------------------------------------------------
-- Bilder: hochgeladene Bilder und Fahrzeugfotos liegen in der Datenbank
-- (Produkt speichert nur "db:<id>"), damit nicht jedes Datenpaket alle Bilder enthält.
---------------------------------------------------------------------------

local MAX_IMAGE_LENGTH = 400000
local OX_IMAGE_PATH = GetConvar('inventory:imagepath', 'nui://ox_inventory/web/images')
local imageCache = {}
local IMAGE_EXTENSIONS = { png = true, webp = true, jpg = true, jpeg = true }

local function isDataImage(value)
    if type(value) ~= 'string' or #value > MAX_IMAGE_LENGTH then return false end
    local mime, payload = value:match('^data:image/(%w+);base64,([A-Za-z0-9+/=]+)$')
    return payload ~= nil and (mime == 'png' or mime == 'jpeg' or mime == 'webp')
end

local function imageExists(id)
    if imageCache[id] then return true end
    if not dbReady then return false end
    return MySQL.scalar.await(('SELECT 1 FROM `%s` WHERE `id` = ?'):format(IMAGE_TABLE), { id }) ~= nil
end

local function storeImage(dataUri)
    local id
    repeat
        id = ('%08x%06x'):format(os.time(), math.random(0, 0xffffff))
    until not imageCache[id]
    MySQL.insert.await(('INSERT INTO `%s` (`id`, `data`) VALUES (?, ?)'):format(IMAGE_TABLE), { id, dataUri })
    imageCache[id] = dataUri
    return 'db:' .. id
end

local function isLocalImagePath(value)
    if #value > 300 or value:find('..', 1, true) then return false end
    local path = value:match('^nui://ox_inventory/([%w_%-%./]+)$')
    local ext = path and path:match('%.(%a+)$')
    return ext ~= nil and IMAGE_EXTENSIONS[ext:lower()] == true
end

-- Gibt einen gültigen Bildwert zurück (https-URL, ox_inventory-Bild oder db:<id>).
-- Data-URIs werden dabei in der Datenbank abgelegt.
local function cleanImage(value)
    if type(value) ~= 'string' or value == '' then return nil end
    if #value <= 500 and value:match('^https://[%w%-%._~:/%?#%[%]@!%$&%*%+,;=%%]+$') then return value end
    if isLocalImagePath(value) then return value end
    local id = value:match('^db:(%x+)$')
    if id then return (#id <= 32 and imageExists(id)) and value or nil end
    if dbReady and isDataImage(value) then return storeImage(value) end
    return nil
end

local function referencedImages()
    local used = {}
    local function mark(value)
        local id = type(value) == 'string' and value:match('^db:(%x+)$')
        if id then used[id] = true end
    end
    for _, item in ipairs(currentPackages()) do mark(item.image) end
    mark(kvGet('NX_COINSHOP:banner_image', ''))
    return used
end

-- Entfernt nicht mehr verwendete Bilder (erst nach 10 Minuten, damit laufende Speichervorgänge sicher sind)
local function collectUnusedImages()
    if not dbReady then return end
    local used = referencedImages()
    local rows = MySQL.query.await(('SELECT `id` FROM `%s` WHERE `created_at` < (NOW() - INTERVAL 10 MINUTE)'):format(IMAGE_TABLE)) or {}
    for _, row in ipairs(rows) do
        if not used[row.id] then
            MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ?'):format(IMAGE_TABLE), { row.id })
            imageCache[row.id] = nil
        end
    end
end

-- Ältere Versionen speicherten Bilder direkt im Katalog
local function migrateInlineImages()
    local packages, changed = currentPackages(), false
    for _, item in ipairs(packages) do
        if type(item.image) == 'string' and item.image:sub(1, 5) == 'data:' then
            item.image = isDataImage(item.image) and storeImage(item.image) or nil
            changed = true
        end
    end
    if changed then kvSet(PACKAGES_KEY, packages) end
    local banner = kvGet('NX_COINSHOP:banner_image', '')
    if type(banner) == 'string' and banner:sub(1, 5) == 'data:' then
        kvSet('NX_COINSHOP:banner_image', isDataImage(banner) and storeImage(banner) or '')
    end
end

local function loadImages(ids)
    local result, count = {}, 0
    for _, id in ipairs(ids) do
        if count >= 40 then break end
        if type(id) == 'string' and #id <= 32 and id:match('^%x+$') and not result[id] then
            count = count + 1
            local data = imageCache[id]
            if not data and dbReady then
                data = MySQL.scalar.await(('SELECT `data` FROM `%s` WHERE `id` = ?'):format(IMAGE_TABLE), { id })
                if data then imageCache[id] = data end
            end
            result[id] = data or false
        end
    end
    return result
end

---------------------------------------------------------------------------
-- ox_inventory
---------------------------------------------------------------------------

local oxItemsCache, oxItemsCachedAt = nil, 0

local function oxItems()
    if GetResourceState('ox_inventory') ~= 'started' then return nil end
    if not oxItemsCache or GetGameTimer() - oxItemsCachedAt > 60000 then
        local ok, items = pcall(function() return exports.ox_inventory:Items() end)
        oxItemsCache = ok and type(items) == 'table' and items or nil
        oxItemsCachedAt = GetGameTimer()
    end
    return oxItemsCache
end

local function oxItemLabel(name)
    local items = oxItems()
    local item = items and items[name]
    return cleanText(tostring(type(item) == 'table' and item.label or name), 64)
end

-- Bild eines ox_inventory-Items (berücksichtigt client.image und inventory:imagepath)
local function oxItemImage(name, item)
    local image = type(item) == 'table' and type(item.client) == 'table' and item.client.image or nil
    if type(image) == 'string' and image ~= '' then
        if image:match('^https://') or image:match('^nui://') then return image end
        if image:match('^[%w_%-%.]+$') and not image:find('..', 1, true) then return ('%s/%s'):format(OX_IMAGE_PATH, image) end
    end
    return ('%s/%s.png'):format(OX_IMAGE_PATH, name)
end

local function oxItemExists(name)
    if type(name) ~= 'string' or not name:match('^[%w_%-]+$') then return false end
    local items = oxItems()
    return items ~= nil and items[name] ~= nil
end

local function oxInventoryItems()
    local items = oxItems()
    if not items then return {} end
    local result = {}
    for name, item in pairs(items) do
        if type(name) == 'string' and name:match('^[%w_%-]+$') and type(item) == 'table' then
            result[#result + 1] = {
                name = name,
                label = cleanText(tostring(item.label or name), 80),
                image = oxItemImage(name, item)
            }
        end
    end
    table.sort(result, function(a, b) return a.label:lower() < b.label:lower() end)
    return result
end

local function validVehicleModel(model)
    return type(model) == 'string' and #model > 0 and #model <= 64 and model:match('^[%w_]+$') ~= nil
end

local function productRewardType(item)
    return item.rewardType or (item.itemName and 'item') or (item.vehicleModel and 'vehicle') or nil
end

-- Katalog für die NUI: Items ohne eigenes Bild bekommen automatisch das ox_inventory-Bild
local function publicPackages()
    local items = oxItems()
    local list = {}
    for _, item in ipairs(currentPackages()) do
        local copy = {}
        for key, value in pairs(item) do copy[key] = value end
        if (type(copy.image) ~= 'string' or copy.image == '') and productRewardType(copy) == 'item' and type(copy.itemName) == 'string' then
            copy.image = oxItemImage(copy.itemName, items and items[copy.itemName])
            copy.autoImage = true
        end
        list[#list + 1] = copy
    end
    return list
end

---------------------------------------------------------------------------
-- Fahrzeuge
---------------------------------------------------------------------------

local function discoverVehicleStorage()
    if vehicleStorage then return true end
    if not dbReady then return false end
    local tables = MySQL.query.await([[
        SELECT TABLE_NAME AS tableName FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = DATABASE() AND LOWER(TABLE_NAME) IN ('owned_vehicles', 'owned_vehicle', 'player_vehicles')
        ORDER BY CASE LOWER(TABLE_NAME) WHEN 'owned_vehicles' THEN 0 WHEN 'owned_vehicle' THEN 1 ELSE 2 END
    ]])
    for _, row in ipairs(tables or {}) do
        local tableName = tostring(row.tableName or '')
        if tableName:match('^[%w_]+$') then
            local columns = MySQL.query.await(('SHOW COLUMNS FROM `%s`'):format(tableName))
            local byName = {}
            for _, column in ipairs(columns or {}) do
                local name = tostring(column.Field or '')
                if name:match('^[%w_]+$') then byName[name:lower()] = name end
            end
            local owner = byName.owner or byName.citizenid or byName.identifier
            local plate = byName.plate
            -- QBCore: `mods` = Eigenschaften, `vehicle` = Modellname | ESX: `vehicle` = Eigenschaften
            local props = (byName.mods and byName.vehicle) and byName.mods
                or byName.vehicle or byName.mods or byName.vehicle_props or byName.props
            if owner and plate and props then
                vehicleStorage = {
                    table = tableName, owner = owner, plate = plate, props = props,
                    type = byName.type, stored = byName.stored, inGarage = byName.in_garage,
                    state = byName.state, parking = byName.parking, garage = byName.garage,
                    model = (byName.vehicle ~= props) and byName.vehicle or nil, hash = byName.hash,
                    license = byName.license
                }
                return true
            end
        end
    end
    return false
end

local function insertOwnedVehicle(ownerId, model, license)
    if not validVehicleModel(model) then return false, 'Ungültiges Fahrzeugmodell' end
    if not discoverVehicleStorage() then return false, 'Keine owned_vehicles-Tabelle gefunden' end
    local plate
    for _ = 1, 15 do
        local candidate = ('NX%06d'):format(math.random(0, 999999))
        local exists = MySQL.scalar.await(
            ('SELECT 1 FROM `%s` WHERE `%s` = ? LIMIT 1'):format(vehicleStorage.table, vehicleStorage.plate), { candidate })
        if not exists then plate = candidate break end
    end
    if not plate then return false, 'Kein freies Kennzeichen gefunden' end

    local hash = GetHashKey(model)
    local fields = { vehicleStorage.owner, vehicleStorage.plate, vehicleStorage.props }
    local values = { ownerId, plate, json.encode({ model = hash, plate = plate }) }
    local function add(column, value)
        if column then fields[#fields + 1] = column; values[#values + 1] = value end
    end
    add(vehicleStorage.type, 'car')
    add(vehicleStorage.stored, 1)
    add(vehicleStorage.inGarage, 1)
    add(vehicleStorage.state, 1)
    add(vehicleStorage.parking, Config.Garage.DefaultParking)
    add(vehicleStorage.garage, Config.Garage.DefaultGarage)
    add(vehicleStorage.model, model)
    add(vehicleStorage.hash, tostring(hash))
    if vehicleStorage.license and vehicleStorage.license ~= vehicleStorage.owner then add(vehicleStorage.license, license) end

    local columns, placeholders = {}, {}
    for i, field in ipairs(fields) do
        columns[i] = ('`%s`'):format(field)
        placeholders[i] = '?'
    end
    local ok, inserted = pcall(MySQL.insert.await,
        ('INSERT INTO `%s` (%s) VALUES (%s)'):format(vehicleStorage.table, table.concat(columns, ', '), table.concat(placeholders, ', ')),
        values)
    if not ok then
        print(('[NX-Coinshop] Fahrzeug-Insert fehlgeschlagen: %s'):format(tostring(inserted)))
        return false, 'Datenbank hat das Fahrzeug abgelehnt'
    end
    return true, plate
end

---------------------------------------------------------------------------
-- Kaufhistorie
---------------------------------------------------------------------------

local function recordPurchase(data)
    if not dbReady then return nil end
    return MySQL.insert.await(([[
        INSERT INTO `%s` (`identifier`, `player_name`, `product_id`, `product_name`, `reward_type`, `reward_details`,
            `reward_count`, `coins_spent`, `coins_credited`, `payment_method`, `status`, `transaction_id`, `line_number`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULLIF(?, ''), ?)
    ]]):format(PURCHASE_TABLE), {
        data.account,
        cleanText(data.name or 'Unbekannt', 80),
        cleanText(tostring(data.productId or '-'), 100),
        cleanText(tostring(data.productName or 'Produkt'), 80),
        cleanText(tostring(data.rewardType or 'coins'), 16),
        cleanText(tostring(data.rewardDetails or '-'), 128),
        math.max(1, math.floor(tonumber(data.rewardCount) or 1)),
        math.max(0, math.floor(tonumber(data.coinsSpent) or 0)),
        math.max(0, math.floor(tonumber(data.coinsCredited) or 0)),
        cleanText(tostring(data.method or 'coins'), 16),
        cleanText(tostring(data.status or 'delivered'), 16),
        data.transactionId or '', -- keine nil-Werte in Parameterlisten (oxmysql)
        math.max(0, math.floor(tonumber(data.lineNumber) or 0))
    })
end

local function setPurchaseStatus(id, status, details)
    if not dbReady or not tonumber(id) then return end
    if details then
        MySQL.update.await(('UPDATE `%s` SET `status` = ?, `reward_details` = ? WHERE `id` = ?'):format(PURCHASE_TABLE),
            { status, cleanText(details, 128), tonumber(id) })
    else
        MySQL.update.await(('UPDATE `%s` SET `status` = ? WHERE `id` = ?'):format(PURCHASE_TABLE), { status, tonumber(id) })
    end
end

-- Liefert ausstehende Items/Fahrzeuge (Tebex-Käufe, die offline oder in der Charakterauswahl eingelöst wurden)
local function deliverPending(src)
    src = playerSource(src)
    if not src or not dbReady then return end
    local account = playerLicense(src)
    local charId = account and characterId(src)
    if not charId then return end
    withAccountLock(account, function()
        local pending = MySQL.query.await(
            ('SELECT `id`, `reward_type`, `reward_details`, `reward_count` FROM `%s` WHERE `identifier` = ? AND `status` = ? AND `reward_type` IN (?, ?) ORDER BY `id` ASC LIMIT 50'):format(PURCHASE_TABLE),
            { account, 'pending', 'item', 'vehicle' })
        for _, row in ipairs(pending or {}) do
            local count = math.floor(tonumber(row.reward_count) or 0)
            local details = tostring(row.reward_details or '')
            if row.reward_type == 'item' and count > 0 and oxItemExists(details) then
                if exports.ox_inventory:CanCarryItem(src, details, count) and exports.ox_inventory:AddItem(src, details, count) then
                    setPurchaseStatus(row.id, 'delivered')
                    notify(src, 'success', ('Nachgeliefert: %dx %s.'):format(count, details))
                else
                    notify(src, 'info', ('%dx %s wartet auf Lieferung – mach Platz im Inventar und öffne den Shop erneut.'):format(count, details))
                end
            elseif row.reward_type == 'vehicle' and validVehicleModel(details) then
                local ok, plate = insertOwnedVehicle(charId, details, account)
                if ok then
                    setPurchaseStatus(row.id, 'delivered', ('%s (%s)'):format(details, plate))
                    notify(src, 'success', ('Fahrzeug %s (%s) wurde deiner Garage hinzugefügt.'):format(details, plate))
                end
            end
        end
    end)
end

---------------------------------------------------------------------------
-- Daten an den Client
---------------------------------------------------------------------------

local function sendData(src)
    src = playerSource(src)
    if not src then return end
    local account = cacheFiveMIdentifier(src)
    if not account then
        notify(src, 'error', 'Keine Rockstar-Lizenz gefunden – der Shop ist nicht verfügbar.')
        return
    end
    local admin = isAdmin(src)
    local vip = dbReady and getVip(account, src) or nil
    TriggerClientEvent('nx_coinshop:data', src, {
        admin = admin,
        balance = getBalance(account),
        name = playerName(src),
        theme = kvGet(THEME_KEY, Config.DefaultTheme),
        categories = currentCategories(),
        branding = {
            title = kvGet('NX_COINSHOP:banner_title', 'Beliebt'),
            description = kvGet('NX_COINSHOP:banner_description', 'Entdecke exklusive Fahrzeuge, Gegenstände und Vorteile für deinen nächsten Einsatz.'),
            image = kvGet('NX_COINSHOP:banner_image', ''),
            copyVisible = kvGet('NX_COINSHOP:banner_copy_visible', true),
            serverName = kvGet('NX_COINSHOP:server_name', Config.ServerName),
            tagline = kvGet('NX_COINSHOP:server_tagline', Config.ServerTagline),
            priceDisplay = kvGet('NX_COINSHOP:price_display', 'coins')
        },
        packages = publicPackages(),
        slots = getSlotInfo(account, src),
        vip = vip,
        vipTiers = vipTierList(),
        characterLoaded = characterId(src) ~= nil,
        logs = admin and kvGet(LOG_KEY, {}) or nil,
        oxItems = admin and oxInventoryItems() or nil,
        tebexPackages = admin and kvGet(TEBEX_PACKAGES_KEY, {}) or nil,
        vehicleStorage = admin and vehicleStorage and vehicleStorage.table or nil,
        tebex = {
            enabled = Config.Tebex.Enabled == true,
            storeUrl = Config.Tebex.Enabled and Config.Tebex.StoreUrl or nil,
            secretConfigured = admin and Config.Tebex.Secret ~= '' or nil,
            webhookConfigured = admin and Config.Tebex.WebhookSecret ~= '' or nil,
            synced = admin and kvGet('NX_COINSHOP:tebex_synced', false) or nil,
            webhookUrlPath = admin and ('/%s%s'):format(RESOURCE, Config.Tebex.WebhookPath) or nil
        }
    })
end

local function sendDataToAll()
    for _, playerId in ipairs(GetPlayers()) do sendData(tonumber(playerId)) end
end

---------------------------------------------------------------------------
-- Coin-Kauf
---------------------------------------------------------------------------

RegisterNetEvent('nx_coinshop:requestData', function()
    local src = source
    if throttled(src, 'data', 750) then return end
    sendData(src)
    deliverPending(src)
end)

RegisterNetEvent('nx_coinshop:purchase', function(packageId)
    local src = source
    if throttled(src, 'purchase', 1500) then
        notify(src, 'error', 'Bitte warte einen Moment.')
        return
    end
    local account = playerLicense(src)
    if not account or not dbReady then
        notify(src, 'error', 'Der Shop ist gerade nicht verfügbar.')
        return
    end
    local package = findPackage(packageId)
    if not package then
        notify(src, 'error', 'Dieses Produkt existiert nicht mehr.')
        return
    end

    local locked, ok, message = withAccountLock(account, function()
        local rewardType = productRewardType(package)
        local coins = tonumber(package.coins)
        if not rewardType or not coins or coins % 1 ~= 0 or coins < 1 or coins > 100000000 then
            return false, 'Dieses Produkt kann nicht mit Coins gekauft werden.'
        end
        local buyerVip = getVip(account, src)
        local listPrice = coins
        if package.vipDiscount ~= false then coins = vipDiscountedPrice(coins, buyerVip) end

        -- Lieferbarkeit VOR dem Abbuchen prüfen
        local charId = characterId(src)
        local count = math.max(1, math.floor(tonumber(package.itemCount) or 1))
        local slotInfo, details
        if rewardType == 'item' then
            if not charId then return false, 'Lade zuerst einen Charakter.' end
            if not oxItemExists(package.itemName) or count > 1000 then return false, 'Das Item ist nicht verfügbar.' end
            if not exports.ox_inventory:CanCarryItem(src, package.itemName, count) then return false, 'Du hast nicht genug Platz im Inventar.' end
            details = package.itemName
        elseif rewardType == 'vehicle' then
            if not charId then return false, 'Lade zuerst einen Charakter.' end
            if not validVehicleModel(package.vehicleModel) or not discoverVehicleStorage() then return false, 'Fahrzeugkäufe sind gerade nicht möglich.' end
            details = package.vehicleModel
        elseif rewardType == 'charslot' then
            slotInfo = getSlotInfo(account, src)
            if slotInfo.free < count then
                return false, slotInfo.free == 0
                    and ('Du hast bereits die maximale Anzahl an Charakter-Slots (%d).'):format(slotInfo.total)
                    or ('Du kannst nur noch %d Slot(s) freischalten.'):format(slotInfo.free)
            end
            details = ('%d Charakter-Slot(s)'):format(count)
        elseif rewardType == 'vip' then
            if not vipById[package.vipTier] then return false, 'Diese VIP-Stufe existiert nicht.' end
            details = ('%s (%s)'):format(vipById[package.vipTier].label, (tonumber(package.vipDays) or 0) > 0 and (package.vipDays .. ' Tage') or 'dauerhaft')
        else
            return false, 'Unbekannte Lieferart.'
        end

        if not spendCoins(account, coins) then return false, 'Du hast nicht genug Coins.' end

        local purchaseId = recordPurchase({
            account = account, name = playerName(src), productId = package.id, productName = package.name,
            rewardType = rewardType, rewardDetails = details, rewardCount = count, coinsSpent = coins,
            method = 'coins', status = 'pending'
        })

        local delivered, info = false, nil
        if rewardType == 'item' then
            delivered = exports.ox_inventory:AddItem(src, package.itemName, count) and true or false
            info = 'Inventar konnte das Item nicht aufnehmen.'
        elseif rewardType == 'vehicle' then
            delivered, info = insertOwnedVehicle(charId, package.vehicleModel, account)
            if delivered then details = ('%s (%s)'):format(package.vehicleModel, info) end
        elseif rewardType == 'charslot' then
            delivered = addPurchasedSlots(account, count, slotInfo.vip)
            info = 'Slot-Limit erreicht.'
        elseif rewardType == 'vip' then
            delivered = setVip(account, package.vipTier, package.vipDays, 'coins:' .. tostring(purchaseId))
            info = 'VIP konnte nicht gesetzt werden.'
        end

        if not delivered then
            addCoins(account, coins) -- Rückerstattung
            setPurchaseStatus(purchaseId, 'failed')
            return false, ('Kauf fehlgeschlagen, Coins wurden erstattet: %s'):format(tostring(info or 'unbekannter Fehler'))
        end
        setPurchaseStatus(purchaseId, 'delivered', details)
        addLog('purchase', playerName(src), package.id, ('%s für %d Coins%s'):format(details, coins,
            coins < listPrice and (' (VIP-Rabatt, statt %d)'):format(listPrice) or ''))
        discordLog('Coin-Kauf', ('**%s** (%s)\n%s für %d Coins'):format(playerName(src), account, details, coins))

        if rewardType == 'item' then return true, ('Gekauft: %dx %s.'):format(count, oxItemLabel(package.itemName)) end
        if rewardType == 'vehicle' then return true, ('Fahrzeug %s wurde deiner Garage hinzugefügt.'):format(details) end
        if rewardType == 'charslot' then return true, ('%d Charakter-Slot(s) freigeschaltet! Sichtbar bei der nächsten Charakterauswahl.'):format(count) end
        return true, ('%s aktiviert.'):format(vipById[package.vipTier].label)
    end)

    if not locked then
        notify(src, 'error', ok == 'busy' and 'Dein Kauf wird bereits verarbeitet.' or 'Beim Kauf ist ein Serverfehler aufgetreten.')
        return
    end
    notify(src, ok and 'success' or 'error', message)
    sendData(src)
end)

---------------------------------------------------------------------------
-- Tebex
---------------------------------------------------------------------------

local function tebexHeaders()
    return { ['X-Tebex-Secret'] = Config.Tebex.Secret, ['Accept'] = 'application/json', ['Content-Type'] = 'application/json' }
end

local function normalizeTransactionId(value)
    if type(value) ~= 'string' then return nil end
    value = value:lower():gsub('%s', '')
    if #value < 8 or #value > 64 or not value:match('^tbx%-[%w]+%-[%w]+$') then return nil end
    return value
end

-- Belohnung einer Tebex-Paketzeile (Momentaufnahme zum Kaufzeitpunkt)
local function buildReward(product, quantity)
    if not product then return nil end
    quantity = math.max(1, math.min(100, math.floor(tonumber(quantity) or 1)))
    local reward = {
        productId = product.id,
        name = cleanText(product.name or 'Paket', 80),
        coins = math.max(0, math.floor(tonumber(product.tebexCoins) or 0)) * quantity
    }
    local rewardType = productRewardType(product)
    local count = math.max(1, math.floor(tonumber(product.itemCount) or 1))
    if rewardType == 'item' then
        reward.rewardType, reward.itemName, reward.count = 'item', product.itemName, count * quantity
    elseif rewardType == 'vehicle' then
        reward.rewardType, reward.vehicleModel, reward.count = 'vehicle', product.vehicleModel, quantity
    elseif rewardType == 'charslot' then
        reward.rewardType, reward.count = 'charslot', count * quantity
    elseif rewardType == 'vip' then
        reward.rewardType, reward.vipTier = 'vip', product.vipTier
        reward.vipDays = (tonumber(product.vipDays) or 0) > 0 and math.floor(product.vipDays) * quantity or 0
    end
    if reward.coins == 0 and not reward.rewardType then return nil end
    return reward
end

-- Speichert die Zeilen einer bezahlten Transaktion (idempotent)
local function storeTebexLines(transactionId, packages, buyerFiveMId)
    for index, entry in ipairs(packages) do
        local product = findPackageByTebexId(entry.id)
        local reward = buildReward(product, entry.quantity)
        MySQL.update.await(([[
            INSERT IGNORE INTO `%s` (`transaction_id`, `line_number`, `tebex_package_id`, `product_name`, `reward`, `status`, `buyer_fivem`)
            VALUES (?, ?, ?, ?, NULLIF(?, ''), ?, NULLIF(?, ''))
        ]]):format(TEBEX_TABLE), {
            transactionId, index, cleanText(tostring(entry.id or ''), 32),
            cleanText(tostring(entry.name or (product and product.name) or 'Paket'), 80),
            reward and json.encode(reward) or '', reward and 'available' or 'unknown', buyerFiveMId or ''
        })
    end
end

local function loadTebexLines(transactionId)
    local rows = MySQL.query.await(
        ('SELECT `id`, `line_number`, `tebex_package_id`, `product_name`, `reward`, `status`, `buyer_fivem`, `claimed_by` FROM `%s` WHERE `transaction_id` = ? ORDER BY `line_number`'):format(TEBEX_TABLE),
        { transactionId }) or {}
    for _, row in ipairs(rows) do
        -- Pakete, die beim Kauf noch keinem Shop-Produkt zugeordnet waren, nachträglich zuordnen
        if row.status == 'unknown' then
            local product = findPackageByTebexId(row.tebex_package_id)
            local reward = buildReward(product, 1)
            if reward then
                MySQL.update.await(('UPDATE `%s` SET `reward` = ?, `status` = ? WHERE `id` = ? AND `status` = ?'):format(TEBEX_TABLE),
                    { json.encode(reward), 'available', row.id, 'unknown' })
                row.reward, row.status = json.encode(reward), 'available'
            end
        end
        local ok, decoded = pcall(json.decode, row.reward or 'null')
        row.rewardData = ok and type(decoded) == 'table' and decoded or nil
    end
    return rows
end

-- Fragt eine Transaktion direkt bei Tebex ab (funktioniert auch ohne Webhook)
local function fetchTebexPayment(transactionId)
    if not Config.Tebex.Enabled or Config.Tebex.Secret == '' then return false, 'Tebex ist auf dem Server nicht konfiguriert.' end
    local status, body = httpAwait(('%s/payments/%s'):format(Config.Tebex.BaseUrl, transactionId), 'GET', '', tebexHeaders())
    if status == 404 or status == 400 then return false, 'Diese Transaktions-ID wurde bei Tebex nicht gefunden.' end
    if status == 403 or status == 401 then
        print('[NX-Coinshop] ^1Tebex lehnt das Secret ab (set nx_tebex_secret prüfen).^7')
        return false, 'Tebex-Verbindung fehlgeschlagen. Bitte melde dich beim Support.'
    end
    if status ~= 200 or type(body) ~= 'string' then return false, 'Tebex ist gerade nicht erreichbar. Versuche es später erneut.' end
    local ok, payment = pcall(json.decode, body)
    if not ok or type(payment) ~= 'table' then return false, 'Tebex-Antwort ungültig.' end
    if tostring(payment.status or ''):lower() ~= 'complete' then
        return false, ('Diese Zahlung ist nicht abgeschlossen (Status: %s).'):format(cleanText(tostring(payment.status or '?'), 24))
    end
    local packages = {}
    for _, entry in ipairs(type(payment.packages) == 'table' and payment.packages or {}) do
        if type(entry) == 'table' and entry.id then
            packages[#packages + 1] = { id = entry.id, name = entry.name, quantity = entry.quantity }
        end
    end
    if #packages == 0 then return false, 'Die Zahlung enthält keine Pakete.' end
    local player = type(payment.player) == 'table' and payment.player or {}
    local buyer = normalizeFiveMId(player.uuid) or normalizeFiveMId(player.id)
    storeTebexLines(transactionId, packages, buyer)
    return true
end

-- Löst eine einzelne Zeile für einen Account ein. Gibt (ok, text) zurück.
local function claimLine(line, account, src, context)
    local reward = line.rewardData
    if line.status ~= 'available' or not reward then return false end

    local vip = getVip(account, src)
    if reward.rewardType == 'charslot' then
        local info = getSlotInfo(account, src)
        if info.free < (reward.count or 1) then
            return false, ('Slot-Limit erreicht: Du hast bereits %d von maximal %d Slots.'):format(info.total, info.max)
        end
    end
    if (reward.rewardType == 'item' or reward.rewardType == 'vehicle') and context == 'charselect' then
        return false -- Items/Fahrzeuge werden im Shop eingelöst (benötigen einen geladenen Charakter)
    end

    -- Atomar beanspruchen: nur EIN Spieler kann eine Zeile bekommen
    local claimed = MySQL.update.await(
        ('UPDATE `%s` SET `status` = ?, `claimed_by` = ?, `claimed_at` = NOW() WHERE `id` = ? AND `status` = ?'):format(TEBEX_TABLE),
        { 'claimed', account, line.id, 'available' })
    if tonumber(claimed) ~= 1 then return false, 'Diese Transaktion wurde bereits eingelöst.' end

    local okApply, applyError = pcall(function()
        local parts = {}
        if (reward.coins or 0) > 0 then
            addCoins(account, reward.coins)
            parts[#parts + 1] = ('%d Coins'):format(reward.coins)
        end
        if reward.rewardType == 'charslot' then
            if not addPurchasedSlots(account, reward.count or 1, vip and vip.slots or 0) then error('slot limit') end
            parts[#parts + 1] = ('%d Charakter-Slot(s)'):format(reward.count or 1)
        elseif reward.rewardType == 'vip' then
            if not setVip(account, reward.vipTier, reward.vipDays, 'tebex:' .. line.transactionId) then error('vip tier') end
            parts[#parts + 1] = vipById[reward.vipTier] and vipById[reward.vipTier].label or 'VIP'
        elseif reward.rewardType == 'item' or reward.rewardType == 'vehicle' then
            local amount = reward.rewardType == 'item' and (reward.count or 1) or 1
            local repeats = reward.rewardType == 'vehicle' and (reward.count or 1) or 1
            for _ = 1, repeats do
                recordPurchase({
                    account = account, name = src and playerName(src) or 'Tebex', productId = reward.productId,
                    productName = reward.name, rewardType = reward.rewardType,
                    rewardDetails = reward.rewardType == 'item' and reward.itemName or reward.vehicleModel,
                    rewardCount = amount, method = 'tebex', status = 'pending',
                    transactionId = line.transactionId, lineNumber = line.line_number
                })
            end
            parts[#parts + 1] = reward.rewardType == 'item'
                and ('%dx %s'):format(amount, reward.itemName) or ('Fahrzeug %s'):format(reward.vehicleModel)
        end
        if reward.rewardType ~= 'item' and reward.rewardType ~= 'vehicle' then
            recordPurchase({
                account = account, name = src and playerName(src) or 'Tebex', productId = reward.productId,
                productName = reward.name, rewardType = reward.rewardType or 'coins',
                rewardDetails = table.concat(parts, ', '), rewardCount = reward.count or 1,
                coinsCredited = reward.coins or 0, method = 'tebex', status = 'delivered',
                transactionId = line.transactionId, lineNumber = line.line_number
            })
        end
        return table.concat(parts, ', ')
    end)

    if not okApply then
        -- Zurückrollen, damit die Zeile nicht verloren geht
        MySQL.update.await(('UPDATE `%s` SET `status` = ?, `claimed_by` = NULL, `claimed_at` = NULL WHERE `id` = ?'):format(TEBEX_TABLE),
            { 'available', line.id })
        print(('[NX-Coinshop] ^1Einlösung zurückgerollt (%s): %s^7'):format(line.transactionId, tostring(applyError)))
        return false, 'Die Einlösung ist fehlgeschlagen. Bitte versuche es erneut.'
    end
    return true, applyError
end

local function redeemFailureBlocked(account)
    local entry = redeemFailures[account]
    if not entry then return false end
    if os.time() - entry.since > (Config.Tebex.RedeemWindowSeconds or 600) then
        redeemFailures[account] = nil
        return false
    end
    return entry.count >= (Config.Tebex.RedeemMaxFailures or 5)
end

local function registerRedeemFailure(account, src, code)
    local entry = redeemFailures[account]
    if not entry or os.time() - entry.since > (Config.Tebex.RedeemWindowSeconds or 600) then
        entry = { count = 0, since = os.time() }
        redeemFailures[account] = entry
    end
    entry.count = entry.count + 1
    if entry.count == (Config.Tebex.RedeemMaxFailures or 5) then
        addLog('redeem_blocked', playerName(src), account, 'Zu viele ungültige Codes (letzter: ' .. tostring(code) .. ')')
        discordLog('Code-Sperre', ('**%s** (%s) hat zu viele ungültige Tebex-Codes eingegeben.'):format(playerName(src), account), 15158332)
    end
end

-- context: 'shop' (alles) oder 'charselect' (nur Charakter-Slots, Coins und VIP)
local function redeemCode(src, rawCode, context)
    local account = playerLicense(src)
    if not account or not dbReady then return { ok = false, message = 'Einlösen ist gerade nicht möglich.' } end
    if redeemFailureBlocked(account) then
        return { ok = false, message = 'Zu viele Fehlversuche. Bitte warte einige Minuten.' }
    end
    local transactionId = normalizeTransactionId(rawCode)
    if not transactionId then
        registerRedeemFailure(account, src, rawCode)
        return { ok = false, message = 'Ungültiges Format. Beispiel: tbx-1a2b3c4d5e6f7-a1b2c3' }
    end

    local locked, result = withAccountLock(account, function()
        local lines = loadTebexLines(transactionId)
        if #lines == 0 then
            local fetched, fetchError = fetchTebexPayment(transactionId)
            if not fetched then
                if fetchError and fetchError:find('nicht gefunden') then registerRedeemFailure(account, src, transactionId) end
                return { ok = false, message = fetchError }
            end
            lines = loadTebexLines(transactionId)
        end

        if Config.Tebex.RequireBuyerMatch and not transactionId:match('^tbx%-test') then
            local buyer = lines[1] and lines[1].buyer_fivem
            if not buyer or buyer ~= playerFiveMId(src) then
                return { ok = false, message = 'Diese Transaktion gehört zu einem anderen FiveM-Account.' }
            end
        end

        local granted, errors, leftForShop, alreadyClaimed, unknown = {}, {}, 0, 0, 0
        for _, line in ipairs(lines) do
            line.transactionId = transactionId
            if line.status == 'claimed' then
                alreadyClaimed = alreadyClaimed + 1
            elseif line.status == 'revoked' then
                errors[#errors + 1] = 'Diese Zahlung wurde erstattet oder angefochten.'
            elseif line.status == 'unknown' then
                unknown = unknown + 1
            elseif line.status == 'available' then
                local reward = line.rewardData or {}
                if context == 'charselect' and (reward.rewardType == 'item' or reward.rewardType == 'vehicle') then
                    leftForShop = leftForShop + 1
                else
                    local ok, text = claimLine(line, account, src, context)
                    if ok then granted[#granted + 1] = text elseif text then errors[#errors + 1] = text end
                end
            end
        end

        if #granted > 0 then
            addLog('tebex_redeem', playerName(src), transactionId, table.concat(granted, ' | '))
            discordLog('Tebex eingelöst', ('**%s** (%s)\n`%s`\n%s'):format(playerName(src), account, transactionId, table.concat(granted, '\n')), 3066993)
            local message = 'Eingelöst: ' .. table.concat(granted, ', ') .. '.'
            if leftForShop > 0 then message = message .. ' Items/Fahrzeuge kannst du im Coinshop mit derselben ID abholen.' end
            return { ok = true, message = message }
        end
        if #errors > 0 then return { ok = false, message = errors[1] } end
        if leftForShop > 0 then return { ok = false, message = 'Diese Transaktion enthält Items/Fahrzeuge – bitte im Coinshop (F11) einlösen.' } end
        if alreadyClaimed > 0 then
            registerRedeemFailure(account, src, transactionId)
            return { ok = false, message = 'Diese Transaktion wurde bereits eingelöst.' }
        end
        if unknown > 0 then return { ok = false, message = 'Das gekaufte Paket ist im Shop noch nicht eingerichtet. Bitte melde dich beim Support.' } end
        return { ok = false, message = 'In dieser Transaktion gibt es nichts einzulösen.' }
    end)

    if not locked then
        return { ok = false, message = result == 'busy' and 'Wird bereits verarbeitet …' or 'Serverfehler beim Einlösen.' }
    end
    if result.ok then deliverPending(src) end
    result.slots = getSlotInfo(account, src)
    return result
end

-- Wird vom Coinshop UND von um-multicharacter (Charakterauswahl) aufgerufen
RegisterNetEvent('nx_coinshop:redeemCode', function(requestId, code, context)
    local src = source
    requestId = tonumber(requestId) or 0
    context = context == 'charselect' and 'charselect' or 'shop'
    if throttled(src, 'redeem', 3000) then
        TriggerClientEvent('nx_coinshop:redeemResult', src, requestId, { ok = false, message = 'Bitte warte kurz vor dem nächsten Versuch.' }, context)
        return
    end
    local result = redeemCode(src, code, context)
    TriggerClientEvent('nx_coinshop:redeemResult', src, requestId, result, context)
    if context == 'shop' then
        notify(src, result.ok and 'success' or 'error', result.message)
        sendData(src)
    end
end)

RegisterNetEvent('nx_coinshop:purchaseTebex', function(packageId)
    local src = source
    if throttled(src, 'checkout', 2000) then return end
    local package = findPackage(packageId)
    local storeUrl = type(Config.Tebex.StoreUrl) == 'string' and Config.Tebex.StoreUrl:gsub('/+$', '') or ''
    if Config.Tebex.Enabled and package and package.tebexPackageId and storeUrl:match('^https://[%w%-%.]+$') then
        cacheFiveMIdentifier(src)
        TriggerClientEvent('nx_coinshop:openCheckout', src, ('%s/package/%s'):format(storeUrl, package.tebexPackageId))
        addLog('checkout', playerName(src), package.id, 'Tebex-Checkout geöffnet')
        return
    end
    notify(src, 'info', 'Tebex ist für dieses Produkt nicht verfügbar.')
end)

-- Tebex-Paketliste laden (nur zur Zuordnung im Adminpanel – der Shop-Katalog wird NICHT überschrieben)
local function syncTebexPackages()
    if not Config.Tebex.Enabled or Config.Tebex.Secret == '' then return false, 'Tebex-Secret fehlt (set nx_tebex_secret).' end
    local status, body = httpAwait(Config.Tebex.BaseUrl .. '/packages', 'GET', '', tebexHeaders())
    if status ~= 200 then return false, ('Tebex-Antwort: HTTP %s'):format(tostring(status)) end
    local ok, payload = pcall(json.decode, body or '')
    if not ok or type(payload) ~= 'table' then return false, 'Tebex-Paketliste konnte nicht gelesen werden.' end
    local list = payload.data or payload
    local packages = {}
    for _, item in ipairs(list) do
        if type(item) == 'table' and item.id then
            packages[#packages + 1] = {
                id = tostring(item.id),
                name = cleanText(tostring(item.name or ('Paket ' .. item.id)), 60),
                price = cleanText(tostring(item.price or ''), 16)
            }
        end
    end
    kvSet(TEBEX_PACKAGES_KEY, packages)
    kvSet('NX_COINSHOP:tebex_synced', os.time())

    -- Preise verknüpfter Produkte aktualisieren
    local catalog = currentPackages()
    local changed = false
    for _, product in ipairs(catalog) do
        for _, tebexPackage in ipairs(packages) do
            if product.tebexPackageId == tebexPackage.id and tebexPackage.price ~= '' then
                local price = ('%s %s'):format(tebexPackage.price, Config.Tebex.Currency or '')
                if product.price ~= price then product.price = price changed = true end
            end
        end
    end
    if changed then kvSet(PACKAGES_KEY, catalog) end
    return true, #packages
end

RegisterNetEvent('nx_coinshop:syncTebex', function()
    local src = source
    if not isAdmin(src) then
        addLog('blocked', playerName(src), '-', 'Unberechtigter Tebex-Sync')
        return
    end
    if throttled(src, 'sync', 5000) then return end
    local ok, result = syncTebexPackages()
    if not ok then
        notify(src, 'error', result)
        return
    end
    addLog('tebex_sync', playerName(src), '-', ('%d Pakete'):format(result))
    notify(src, 'success', ('%d Tebex-Pakete geladen. Ordne sie jetzt im Katalog deinen Produkten zu.'):format(result))
    sendDataToAll()
end)

---------------------------------------------------------------------------
-- Tebex Webhook (optional, benötigt öffentliche URL / Reverse-Proxy)
---------------------------------------------------------------------------

local function constantTimeEqual(left, right)
    if type(left) ~= 'string' or type(right) ~= 'string' or #left ~= #right then return false end
    local difference = 0
    for index = 1, #left do difference = difference | (left:byte(index) ~ right:byte(index)) end
    return difference == 0
end

local function revokeTransaction(transactionId, reason)
    local lines = loadTebexLines(transactionId)
    for _, line in ipairs(lines) do
        local reward = line.rewardData or {}
        if line.status == 'claimed' and line.claimed_by then
            local account = line.claimed_by
            if (reward.coins or 0) > 0 then deductCoins(account, reward.coins) end
            if reward.rewardType == 'charslot' then
                MySQL.update.await(('UPDATE `%s` SET `purchased_slots` = GREATEST(0, CAST(`purchased_slots` AS SIGNED) - ?) WHERE `identifier` = ?'):format(SLOT_TABLE),
                    { reward.count or 1, account })
            elseif reward.rewardType == 'vip' then
                local discordId = MySQL.scalar.await(('SELECT `discord_id` FROM `%s` WHERE `identifier` = ?'):format(VIP_TABLE), { account })
                MySQL.update.await(('DELETE FROM `%s` WHERE `identifier` = ? AND `source` = ?'):format(VIP_TABLE), { account, 'tebex:' .. transactionId })
                vipChanged(account, discordId)
            end
            MySQL.update.await(('UPDATE `%s` SET `status` = ? WHERE `transaction_id` = ? AND `status` = ?'):format(PURCHASE_TABLE),
                { 'revoked', transactionId, 'pending' })
            local online = findOnlinePlayer(account)
            if online then sendData(online) end
        end
    end
    MySQL.update.await(('UPDATE `%s` SET `status` = ? WHERE `transaction_id` = ?'):format(TEBEX_TABLE), { 'revoked', transactionId })
    addLog('tebex_revoke', 'Tebex', transactionId, reason)
    discordLog('Tebex-Rückbuchung', ('`%s` – %s. Belohnungen wurden entzogen.'):format(transactionId, reason), 15158332)
end

local function handlePaymentCompleted(subject, forcedAccount)
    local transactionId = normalizeTransactionId(subject.transaction_id)
    if not transactionId then return 400, 'Invalid transaction ID' end
    if type(subject.status) == 'table' and tonumber(subject.status.id) ~= 1 then return 200, 'Payment not complete' end

    local packages, buyer = {}, nil
    for _, product in ipairs(type(subject.products) == 'table' and subject.products or {}) do
        if type(product) == 'table' and product.id then
            packages[#packages + 1] = { id = product.id, name = product.name, quantity = product.quantity }
            if type(product.username) == 'table' then buyer = buyer or normalizeFiveMId(product.username.id) end
        end
    end
    if type(subject.customer) == 'table' and type(subject.customer.username) == 'table' then
        buyer = buyer or normalizeFiveMId(subject.customer.username.id)
    end
    if #packages == 0 then return 200, 'No products' end
    storeTebexLines(transactionId, packages, buyer)

    -- Automatische Gutschrift, wenn der Käufer einem Spieler zugeordnet werden kann.
    -- Charakter-Slots bleiben bewusst offen: Sie werden in der Charakterauswahl mit der tbx-ID eingelöst.
    local account = forcedAccount or (buyer and licenseFromFiveMId(buyer))
    if account then
        local online = findOnlinePlayer(account)
        withAccountLock(account, function()
            local granted = {}
            for _, line in ipairs(loadTebexLines(transactionId)) do
                line.transactionId = transactionId
                if line.status == 'available' and line.rewardData and line.rewardData.rewardType ~= 'charslot' then
                    local ok, text = claimLine(line, account, online, 'webhook')
                    if ok then granted[#granted + 1] = text end
                end
            end
            if #granted > 0 then
                addLog('tebex_payment', 'Tebex', account, transactionId .. ': ' .. table.concat(granted, ' | '))
                if online then notify(online, 'success', 'Tebex-Kauf gutgeschrieben: ' .. table.concat(granted, ', ') .. '.') end
            end
        end)
        if online then
            deliverPending(online)
            sendData(online)
        end
    end
    return 200, 'Payment stored'
end

-- Tebex-Abos (wiederkehrende Zahlungen): Verlängerungen werden automatisch dem Spieler gutgeschrieben,
-- der die erste Zahlung eingelöst hat. Endet das Abo, läuft das VIP einfach zum bezahlten Datum aus.
local function handleRecurring(eventType, subject)
    local reference = cleanText(tostring(subject.reference or ''), 64)
    if reference == '' then return 400, 'Missing reference' end
    local initial = type(subject.initial_payment) == 'table' and normalizeTransactionId(subject.initial_payment.transaction_id) or nil
    local row = MySQL.single.await(('SELECT `identifier`, `initial_transaction` FROM `%s` WHERE `reference` = ?'):format(SUBSCRIPTION_TABLE), { reference })
    initial = initial or (row and row.initial_transaction)
    local account = row and row.identifier
    if not account and initial then
        account = MySQL.scalar.await(('SELECT `claimed_by` FROM `%s` WHERE `transaction_id` = ? AND `claimed_by` IS NOT NULL LIMIT 1'):format(TEBEX_TABLE), { initial })
    end

    local status = 'active'
    if eventType == 'recurring-payment.ended' then status = 'ended'
    elseif eventType == 'recurring-payment.cancellation.requested' then status = 'cancelled' end
    MySQL.update.await(([[
        INSERT INTO `%s` (`reference`, `identifier`, `initial_transaction`, `status`) VALUES (?, NULLIF(?, ''), ?, ?)
        ON DUPLICATE KEY UPDATE `identifier` = COALESCE(VALUES(`identifier`), `identifier`), `status` = VALUES(`status`)
    ]]):format(SUBSCRIPTION_TABLE), { reference, account or '', initial or '', status })

    if eventType == 'recurring-payment.renewed' and type(subject.last_payment) == 'table' then
        local code, message = handlePaymentCompleted(subject.last_payment, account)
        addLog('tebex_renewal', 'Tebex', account or '?', ('%s: %s'):format(reference, tostring(message)))
        return code, message
    end
    if status ~= 'active' then
        addLog('tebex_subscription', 'Tebex', account or '?', ('%s: %s'):format(reference, status))
        local online = account and findOnlinePlayer(account)
        if online then
            local vip = getVip(account, online)
            notify(online, 'info', vip and vip.expires
                and ('Dein Abo wurde beendet. %s bleibt bis %s aktiv.'):format(vip.label, os.date('%d.%m.%Y', vip.expires))
                or 'Dein Tebex-Abo wurde beendet.')
        end
    end
    return 200, 'Subscription ' .. status
end

SetHttpHandler(function(request, response)
    local function respond(status, body)
        response.writeHead(status, { ['Content-Type'] = 'application/json' })
        response.send(json.encode(body))
    end

    if request.path ~= Config.Tebex.WebhookPath then return respond(404, { message = 'Not found' }) end
    if request.method ~= 'POST' then return respond(405, { message = 'POST required' }) end
    if not Config.Tebex.Enabled or Config.Tebex.WebhookSecret == '' or not dbReady then
        return respond(503, { message = 'Webhook not configured' })
    end

    request.setDataHandler(function(body)
        if type(body) ~= 'string' or #body == 0 or #body > 262144 then return respond(413, { message = 'Invalid body' }) end
        local signature
        for key, value in pairs(request.headers or {}) do
            if tostring(key):lower() == 'x-signature' and type(value) == 'string' then signature = value:lower() break end
        end
        if not signature or not signature:match('^%x+$') or #signature ~= 64 then return respond(401, { message = 'Missing signature' }) end
        local expected = TebexCrypto.hmacSha256(TebexCrypto.sha256(body), Config.Tebex.WebhookSecret)
        if not constantTimeEqual(signature, expected) then return respond(401, { message = 'Invalid signature' }) end

        local ok, payload = pcall(json.decode, body)
        if not ok or type(payload) ~= 'table' or type(payload.id) ~= 'string' then return respond(400, { message = 'Invalid JSON' }) end
        if payload.type == 'validation.webhook' then return respond(200, { id = payload.id }) end

        Citizen.CreateThread(function()
            local subject = type(payload.subject) == 'table' and payload.subject or {}
            local callOk, status, message = xpcall(function()
                if payload.type == 'payment.completed' then return handlePaymentCompleted(subject) end
                if type(payload.type) == 'string' and payload.type:match('^recurring%-payment%.') then
                    return handleRecurring(payload.type, subject)
                end
                if payload.type == 'payment.refunded' or payload.type == 'payment.dispute.opened' or payload.type == 'payment.dispute.lost' then
                    local transactionId = normalizeTransactionId(subject.transaction_id)
                    if transactionId then revokeTransaction(transactionId, payload.type) end
                    return 200, 'Revoked'
                end
                return 200, 'Event ignored'
            end, debug.traceback)
            if not callOk then
                print(('[NX-Coinshop] ^1Webhook-Fehler: %s^7'):format(tostring(status)))
                return respond(500, { message = 'Processing failed' })
            end
            respond(status, { message = message })
        end)
    end)
end)

---------------------------------------------------------------------------
-- Admin
---------------------------------------------------------------------------

local function validateProduct(data, categories)
    local name = cleanText(data.name, 40)
    local category = type(data.category) == 'string' and data.category or ''
    local coins = math.floor(tonumber(data.coins) or 0)
    local tebexCoins = math.floor(tonumber(data.tebexCoins) or 0)
    local rewardType = type(data.rewardType) == 'string' and data.rewardType or ''
    local count = math.floor(tonumber(data.itemCount) or 1)
    local product = {
        name = name,
        description = cleanText(data.description, 140),
        price = cleanText(data.price, 40),
        coins = coins,
        tebexCoins = tebexCoins,
        featured = data.featured == true,
        category = category ~= '' and category or nil,
        itemCount = 1
    }
    if name == '' then return nil, 'Bitte einen Produktnamen eingeben.' end
    if category ~= '' and not categoryExists(categories, category) then return nil, 'Kategorie existiert nicht.' end
    if coins < 0 or coins > 100000000 or tebexCoins < 0 or tebexCoins > 100000000 then return nil, 'Coin-Betrag ist ungültig.' end

    if rewardType == 'item' then
        if not oxItemExists(cleanText(data.itemName, 64)) or count < 1 or count > 1000 then return nil, 'Inventar-Item oder Anzahl ist ungültig.' end
        product.rewardType, product.itemName, product.itemCount = 'item', cleanText(data.itemName, 64), count
    elseif rewardType == 'vehicle' then
        local model = cleanText(data.vehicleModel, 64)
        if not validVehicleModel(model) or not discoverVehicleStorage() then return nil, 'Fahrzeugmodell ungültig oder keine Fahrzeugtabelle gefunden.' end
        product.rewardType, product.vehicleModel = 'vehicle', model
    elseif rewardType == 'charslot' then
        if count < 1 or count > MAX_EXTRA then return nil, ('Slot-Anzahl muss zwischen 1 und %d liegen.'):format(MAX_EXTRA) end
        product.rewardType, product.itemCount = 'charslot', count
    elseif rewardType == 'vip' then
        local days = math.floor(tonumber(data.vipDays) or 0)
        if not vipById[data.vipTier] or days < 0 or days > 3650 then return nil, 'VIP-Stufe oder Laufzeit ist ungültig.' end
        product.rewardType, product.vipTier, product.vipDays = 'vip', data.vipTier, days
    elseif rewardType ~= '' then
        return nil, 'Unbekannte Lieferart.'
    end
    if not product.rewardType and coins > 0 then return nil, 'Ohne Lieferart kann das Produkt nicht mit Coins verkauft werden (Coin-Preis auf 0 setzen).' end
    if not product.rewardType and tebexCoins == 0 then return nil, 'Das Produkt liefert nichts (Lieferart oder Coins bei Tebex-Kauf angeben).' end

    local tebexId = cleanText(tostring(data.tebexPackageId or ''), 20)
    if tebexId ~= '' then
        if not tebexId:match('^%d+$') then return nil, 'Tebex-Paket-ID muss eine Zahl sein.' end
        product.tebexPackageId = tebexId
    end

    product.image = cleanImage(data.image)
    if type(data.image) == 'string' and data.image ~= '' and not product.image then return nil, 'Das Bild ist ungültig oder zu groß.' end
    return product
end

RegisterNetEvent('nx_coinshop:requestImages', function(ids)
    local src = source
    if type(ids) ~= 'table' or throttled(src, 'images', 200) then return end
    TriggerLatentClientEvent('nx_coinshop:images', src, 1000000, loadImages(ids))
end)

local function adminTarget(src, target)
    target = playerSource(target)
    local license = target and playerLicense(target)
    if not license then
        notify(src, 'error', 'Spieler nicht gefunden.')
        return nil
    end
    return target, license
end

RegisterNetEvent('nx_coinshop:adminUpdate', function(data)
    local src = source
    if not isAdmin(src) then
        addLog('blocked', playerName(src), '-', 'Unberechtigte Admin-Aktion')
        return
    end
    if type(data) ~= 'table' or throttled(src, 'admin', 300) then return end

    if data.type == 'categoryCreate' or data.type == 'categoryRename' then
        local name = cleanText(data.name, 32)
        if name == '' then return notify(src, 'error', 'Bitte einen Kategorienamen eingeben.') end
        local categories = currentCategories()
        for _, category in ipairs(categories) do
            if category.id ~= data.categoryId and category.name:lower() == name:lower() then
                return notify(src, 'error', 'Diese Kategorie existiert bereits.')
            end
        end
        if data.type == 'categoryCreate' then
            if #categories >= 30 then return notify(src, 'error', 'Maximal 30 Kategorien.') end
            categories[#categories + 1] = { id = uniqueId('category', categories), name = name }
        else
            local found = false
            for _, category in ipairs(categories) do
                if category.id == data.categoryId then category.name, found = name, true end
            end
            if not found then return end
        end
        kvSet(CATEGORIES_KEY, categories)
        addLog(data.type, playerName(src), '-', name)
    elseif data.type == 'categoryDelete' then
        for _, item in ipairs(currentPackages()) do
            if item.category == data.categoryId then
                return notify(src, 'error', 'Kategorie enthält noch Produkte.')
            end
        end
        local categories = currentCategories()
        for index, category in ipairs(categories) do
            if category.id == data.categoryId then
                table.remove(categories, index)
                kvSet(CATEGORIES_KEY, categories)
                addLog('category_delete', playerName(src), '-', category.name)
                break
            end
        end
    elseif data.type == 'packageDelete' then
        local item, index = findPackage(data.packageId)
        if not item then return end
        local packages = currentPackages()
        table.remove(packages, index)
        kvSet(PACKAGES_KEY, packages)
        addLog('package_delete', playerName(src), item.id, item.name)
    elseif data.type == 'packageCreate' or data.type == 'package' then
        local product, err = validateProduct(data, currentCategories())
        if not product then return notify(src, 'error', err) end
        local packages = currentPackages()
        if data.type == 'packageCreate' then
            if #packages >= 100 then return notify(src, 'error', 'Der Katalog ist voll.') end
            product.id = uniqueId('product', packages)
            packages[#packages + 1] = product
        else
            local _, index = findPackage(data.packageId)
            if not index then return notify(src, 'error', 'Produkt nicht gefunden.') end
            product.id = packages[index].id
            packages[index] = product
        end
        if product.tebexPackageId then
            for _, other in ipairs(packages) do
                if other.id ~= product.id and other.tebexPackageId == product.tebexPackageId then
                    return notify(src, 'error', 'Dieses Tebex-Paket ist bereits mit einem anderen Produkt verknüpft.')
                end
            end
        end
        kvSet(PACKAGES_KEY, packages)
        addLog(data.type, playerName(src), product.id, product.name)
    elseif data.type == 'theme' then
        local theme = type(data.theme) == 'table' and data.theme or {}
        local clean = {}
        for key, default in pairs(Config.DefaultTheme) do
            if type(default) == 'string' and default:match('^#') then
                clean[key] = type(theme[key]) == 'string' and theme[key]:match('^#%x%x%x%x%x%x$') and theme[key]:lower() or default
            end
        end
        clean.name = cleanText(theme.name, 32)
        local fonts = { Pricedown = true, ['Arial Black'] = true, ['Segoe UI'] = true }
        clean.font = fonts[theme.font] and theme.font or Config.DefaultTheme.font
        clean.scale = math.max(80, math.min(120, math.floor(tonumber(theme.scale) or Config.DefaultTheme.scale)))
        local bannerImage = cleanImage(data.bannerImage)
        if type(data.bannerImage) == 'string' and data.bannerImage ~= '' and not bannerImage then
            return notify(src, 'error', 'Das Bannerbild ist ungültig oder zu groß.')
        end
        kvSet(THEME_KEY, clean)
        kvSet('NX_COINSHOP:banner_title', cleanText(data.bannerTitle, 40))
        kvSet('NX_COINSHOP:banner_description', cleanText(data.bannerDescription, 140))
        kvSet('NX_COINSHOP:banner_image', bannerImage or '')
        kvSet('NX_COINSHOP:banner_copy_visible', data.bannerCopyVisible ~= false)
        kvSet('NX_COINSHOP:server_name', cleanText(data.serverName, 24))
        kvSet('NX_COINSHOP:server_tagline', cleanText(data.serverTagline, 24))
        if data.priceDisplay == 'coins' or data.priceDisplay == 'cash' or data.priceDisplay == 'both' then
            kvSet('NX_COINSHOP:price_display', data.priceDisplay)
        end
        addLog('theme', playerName(src), '-', clean.name)
    elseif data.type == 'setVip' then
        local target, license = adminTarget(src, data.target)
        if not target then return end
        local tier = data.tier == '' and 'none' or data.tier
        if tier ~= 'none' and not vipById[tier] then return notify(src, 'error', 'Unbekannte VIP-Stufe.') end
        setVip(license, tier, data.days, 'admin:' .. playerName(src))
        addLog('vip', playerName(src), playerName(target), ('%s (%s Tage)'):format(tier, tostring(data.days or 0)))
        notify(src, 'success', ('VIP von %s aktualisiert.'):format(playerName(target)))
        notify(target, 'info', tier == 'none' and 'Dein VIP-Status wurde entfernt.' or ('Du hast jetzt %s.'):format(vipById[tier].label))
        sendData(target)
    elseif data.type == 'adjustSlots' then
        local target, license = adminTarget(src, data.target)
        if not target then return end
        local delta = math.floor(tonumber(data.amount) or 0)
        if delta == 0 or math.abs(delta) > MAX_EXTRA then return notify(src, 'error', 'Ungültige Slot-Anzahl.') end
        ensureSlotRow(license)
        MySQL.update.await(('UPDATE `%s` SET `purchased_slots` = LEAST(?, GREATEST(0, CAST(`purchased_slots` AS SIGNED) + ?)) WHERE `identifier` = ?'):format(SLOT_TABLE),
            { MAX_EXTRA, delta, license })
        addLog('slots', playerName(src), playerName(target), tostring(delta))
        notify(src, 'success', ('Slots von %s: jetzt %d.'):format(playerName(target), getSlotInfo(license, target).total))
        sendData(target)
    else
        return
    end
    if data.type ~= 'setVip' and data.type ~= 'adjustSlots' then
        notify(src, 'success', 'Änderung gespeichert.')
    end
    if data.type == 'package' or data.type == 'packageDelete' or data.type == 'theme' then
        CreateThread(function() pcall(collectUnusedImages) end)
    end
    sendDataToAll()
end)

RegisterNetEvent('nx_coinshop:grantCoins', function(data)
    local src = source
    if not isAdmin(src) then
        addLog('blocked', playerName(src), '-', 'Unberechtigte Coin-Vergabe')
        return
    end
    if type(data) ~= 'table' or throttled(src, 'grant', 500) then return end
    local target, license = adminTarget(src, data.target)
    if not target then return end
    local amount = math.floor(tonumber(data.amount) or 0)
    if amount == 0 or amount < -100000000 or amount > 100000000 then return notify(src, 'error', 'Betrag ungültig.') end
    if amount > 0 then addCoins(license, amount) else deductCoins(license, -amount) end
    addLog(amount > 0 and 'grant' or 'deduct', playerName(src), playerName(target), tostring(amount))
    discordLog('Admin-Coins', ('**%s** → **%s**: %+d Coins'):format(playerName(src), playerName(target), amount), 15844367)
    notify(src, 'success', ('Saldo aktualisiert: %s (%d Coins).'):format(playerName(target), getBalance(license)))
    sendData(src)
    if target ~= src then sendData(target) end
end)

RegisterNetEvent('nx_coinshop:testPurchase', function(packageId)
    local src = source
    if not isAdmin(src) then
        addLog('blocked', playerName(src), '-', 'Unberechtigter Testkauf')
        return
    end
    if throttled(src, 'test', 1000) then return end
    local package = findPackage(packageId)
    local reward = buildReward(package, 1)
    local account = playerLicense(src)
    if not reward or not account then return notify(src, 'error', 'Das Produkt liefert bei einem Tebex-Kauf nichts.') end
    -- Simuliert eine Tebex-Zeile, die sofort eingelöst wird
    local transactionId = ('tbx-test%d-%06d'):format(os.time(), math.random(0, 999999))
    MySQL.update.await(('INSERT INTO `%s` (`transaction_id`, `line_number`, `tebex_package_id`, `product_name`, `reward`, `status`) VALUES (?, 1, ?, ?, ?, ?)'):format(TEBEX_TABLE),
        { transactionId, tostring(package.tebexPackageId or 'test'), reward.name, json.encode(reward), 'available' })
    local result = redeemCode(src, transactionId, 'shop')
    addLog('test_purchase', playerName(src), package.id, result.message)
    notify(src, result.ok and 'success' or 'error', ('Testkauf (%s): %s'):format(transactionId, result.message))
    sendData(src)
end)

RegisterNetEvent('nx_coinshop:purchaseHistory', function(data)
    local src = source
    if not isAdmin(src) or not dbReady or throttled(src, 'history', 500) then return end
    data = type(data) == 'table' and data or {}
    local search = cleanText(data.search, 80)
    local page = math.max(1, math.floor(tonumber(data.page) or 1))
    local pattern = '%' .. search:gsub('[%%_\\]', '\\%0') .. '%'
    local filter = "WHERE (? = '' OR `identifier` = ? OR `transaction_id` = ? OR `player_name` LIKE ?)"
    local params = { search, search, search:lower(), pattern }
    local count = tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s` %s'):format(PURCHASE_TABLE, filter), params)) or 0
    local totalPages = math.max(1, math.ceil(count / 50))
    page = math.min(page, totalPages)
    params[#params + 1] = (page - 1) * 50
    local rows = MySQL.query.await(
        ('SELECT `identifier`, `player_name` AS `playerName`, `product_name` AS `productName`, `reward_type` AS `rewardType`, `reward_details` AS `rewardDetails`, `reward_count` AS `rewardCount`, `coins_spent` AS `coinsSpent`, `coins_credited` AS `coinsCredited`, `payment_method` AS `paymentMethod`, `status`, `transaction_id` AS `transactionId`, DATE_FORMAT(`created_at`, "%%Y-%%m-%%d %%H:%%i:%%s") AS `createdAt` FROM `%s` %s ORDER BY `id` DESC LIMIT 50 OFFSET ?'):format(PURCHASE_TABLE, filter),
        params)
    TriggerClientEvent('nx_coinshop:purchaseHistory', src, { rows = rows or {}, page = page, totalPages = totalPages, total = count })
end)

-- /setvip <server-id> <bronze|silver|gold|none> [tage]  (Konsole oder ACE nx_coinshop.admin)
RegisterCommand('setvip', function(source, args)
    if source ~= 0 and not isAdmin(source) then return end
    local target, tier, days = playerSource(args[1]), args[2], tonumber(args[3]) or 0
    local license = target and playerLicense(target)
    local function reply(text)
        if source == 0 then print('[NX-Coinshop] ' .. text) else notify(source, 'info', text) end
    end
    if not license or not tier or (tier ~= 'none' and not vipById[tier]) then
        local ids = {}
        for _, tierInfo in ipairs(vipTierList()) do ids[#ids + 1] = tierInfo.id end
        return reply(('Benutzung: /setvip <id> <%s|none> [tage]'):format(table.concat(ids, '|')))
    end
    setVip(license, tier, days, source == 0 and 'console' or ('admin:' .. playerName(source)))
    addLog('vip', source == 0 and 'Konsole' or playerName(source), playerName(target), ('%s (%d Tage)'):format(tier, days))
    reply(('VIP von %s gesetzt: %s'):format(playerName(target), tier))
    sendData(target)
end, false)

-- Für Tebex-"Game Server Commands" oder andere Ressourcen: nx_addcoins <license:xxx|server-id> <betrag>
RegisterCommand('nx_addcoins', function(source, args)
    if source ~= 0 then return end
    local license = args[1] and args[1]:match('^license:%x+$') and args[1] or playerLicense(args[1])
    local amount = math.floor(tonumber(args[2]) or 0)
    if not license or amount <= 0 or amount > 100000000 then return print('[NX-Coinshop] Benutzung: nx_addcoins <license:xxx|id> <betrag>') end
    addCoins(license, amount)
    addLog('grant', 'Konsole', license, tostring(amount))
    local online = findOnlinePlayer(license)
    if online then sendData(online) end
    print(('[NX-Coinshop] %d Coins an %s gutgeschrieben.'):format(amount, license))
end, true)

---------------------------------------------------------------------------
-- Exports (u. a. für um-multicharacter)
---------------------------------------------------------------------------

local function resolveAccount(value)
    if type(value) == 'string' and value:match('^license:%x+$') then return value, nil end
    if type(value) == 'string' and value:match('^%x+$') and #value >= 32 then return 'license:' .. value, nil end
    local src = playerSource(value)
    return src and playerLicense(src), src
end

exports('GetCharacterSlots', function(target)
    local account, src = resolveAccount(target)
    if not account then return BASE_SLOTS end
    if src then cacheFiveMIdentifier(src) end
    return getSlotInfo(account, src).total
end)
exports('GetSlotInfo', function(target)
    local account, src = resolveAccount(target)
    return account and getSlotInfo(account, src) or nil
end)
exports('GetVip', function(target)
    local account, src = resolveAccount(target)
    return account and getVip(account, src) or nil
end)
exports('SetVip', function(target, tier, days, source)
    local account = resolveAccount(target)
    return account and setVip(account, tier, days, source or ('export:' .. tostring(GetInvokingResource()))) or false
end)
exports('GetCoins', function(target)
    local account = resolveAccount(target)
    return account and getBalance(account) or 0
end)
exports('AddCoins', function(target, amount)
    local account = resolveAccount(target)
    if not account then return false end
    addLog('grant', 'Export: ' .. tostring(GetInvokingResource()), account, tostring(amount))
    return addCoins(account, amount)
end)
exports('RemoveCoins', function(target, amount)
    local account = resolveAccount(target)
    return account and spendCoins(account, amount) or false
end)

---------------------------------------------------------------------------
-- Start / Events
---------------------------------------------------------------------------

AddEventHandler('playerJoining', function()
    cacheFiveMIdentifier(source)
end)

AddEventHandler('playerDropped', function()
    throttles[source] = nil
end)

-- ESX: Ausstehende Lieferungen, sobald ein Charakter geladen wurde
AddEventHandler('esx:playerLoaded', function(playerId)
    SetTimeout(4000, function()
        deliverPending(playerId)
        onVipPlayerLoaded(playerId)
    end)
end)
RegisterNetEvent('QBCore:Server:OnPlayerLoaded', function()
    local src = source
    SetTimeout(4000, function()
        deliverPending(src)
        onVipPlayerLoaded(src)
    end)
end)

local function createTables()
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `identifier` varchar(64) NOT NULL,
            `coins` int NOT NULL DEFAULT 0,
            `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`)
        )
    ]]):format(COIN_TABLE))
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `id` bigint unsigned NOT NULL AUTO_INCREMENT,
            `identifier` varchar(96) NOT NULL,
            `player_name` varchar(80) NOT NULL,
            `product_id` varchar(100) NOT NULL,
            `product_name` varchar(80) NOT NULL,
            `reward_type` varchar(16) NOT NULL,
            `reward_details` varchar(128) NOT NULL,
            `reward_count` int unsigned NOT NULL DEFAULT 1,
            `coins_spent` int unsigned NOT NULL DEFAULT 0,
            `coins_credited` int unsigned NOT NULL DEFAULT 0,
            `payment_method` varchar(16) NOT NULL,
            `status` varchar(16) NOT NULL DEFAULT 'delivered',
            `transaction_id` varchar(100) DEFAULT NULL,
            `line_number` int unsigned NOT NULL DEFAULT 0,
            `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `identifier_status` (`identifier`, `status`),
            KEY `transaction` (`transaction_id`)
        )
    ]]):format(PURCHASE_TABLE))
    -- Alte Version hatte einen UNIQUE-Index auf (transaction_id, line_number) – Fahrzeugmengen brauchen mehrere Zeilen
    pcall(MySQL.query.await, ('ALTER TABLE `%s` DROP INDEX `tebex_line`'):format(PURCHASE_TABLE))
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `identifier` varchar(64) NOT NULL,
            `purchased_slots` int unsigned NOT NULL DEFAULT 0,
            `legacy_slots` int unsigned NOT NULL DEFAULT 0,
            `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
            `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`)
        )
    ]]):format(SLOT_TABLE))
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `identifier` varchar(64) NOT NULL,
            `tier` varchar(32) NOT NULL,
            `expires_at` datetime DEFAULT NULL,
            `source` varchar(100) NOT NULL DEFAULT '',
            `discord_id` varchar(32) DEFAULT NULL,
            `last_daily_at` datetime DEFAULT NULL,
            `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`)
        )
    ]]):format(VIP_TABLE))
    -- Spalten für Installationen der ersten Version nachrüsten (Fehler = Spalte existiert bereits)
    pcall(MySQL.query.await, ('ALTER TABLE `%s` ADD COLUMN `discord_id` varchar(32) DEFAULT NULL'):format(VIP_TABLE))
    pcall(MySQL.query.await, ('ALTER TABLE `%s` ADD COLUMN `last_daily_at` datetime DEFAULT NULL'):format(VIP_TABLE))
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `reference` varchar(64) NOT NULL,
            `identifier` varchar(64) DEFAULT NULL,
            `initial_transaction` varchar(64) NOT NULL,
            `status` varchar(24) NOT NULL DEFAULT 'active',
            `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`reference`)
        )
    ]]):format(SUBSCRIPTION_TABLE))
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `id` bigint unsigned NOT NULL AUTO_INCREMENT,
            `transaction_id` varchar(64) NOT NULL,
            `line_number` int unsigned NOT NULL,
            `tebex_package_id` varchar(32) NOT NULL DEFAULT '',
            `product_name` varchar(80) NOT NULL DEFAULT '',
            `reward` text DEFAULT NULL,
            `status` varchar(16) NOT NULL DEFAULT 'available',
            `buyer_fivem` varchar(32) DEFAULT NULL,
            `claimed_by` varchar(64) DEFAULT NULL,
            `claimed_at` timestamp NULL DEFAULT NULL,
            `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `transaction_line` (`transaction_id`, `line_number`),
            KEY `claimed_by` (`claimed_by`)
        )
    ]]):format(TEBEX_TABLE))
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `id` varchar(32) NOT NULL,
            `data` mediumtext NOT NULL,
            `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        )
    ]]):format(IMAGE_TABLE))
end

MySQL.ready(function()
    local ok, err = pcall(createTables)
    if not ok then
        print(('[NX-Coinshop] ^1Datenbank konnte nicht vorbereitet werden: %s^7'):format(tostring(err)))
        return
    end
    dbReady = true
    discoverVehicleStorage()
    local migrated, migrateErr = pcall(migrateInlineImages)
    if not migrated then print('[NX-Coinshop] Bild-Migration fehlgeschlagen: ' .. tostring(migrateErr)) end
    pcall(collectUnusedImages)
    for _, playerId in ipairs(GetPlayers()) do cacheFiveMIdentifier(tonumber(playerId)) end
    print('[NX-Coinshop] ^2Bereit.^7 Tebex: ' .. ((Config.Tebex.Enabled and Config.Tebex.Secret ~= '') and 'verbunden' or 'nicht konfiguriert (set nx_tebex_secret)'))

    for _, playerId in ipairs(GetPlayers()) do
        local src = tonumber(playerId)
        if src and characterId(src) then onVipPlayerLoaded(src) end
    end
    CreateThread(function()
        while true do
            Wait(5 * 60000)
            local ok, err = pcall(sweepExpiredVip)
            if not ok then print('[NX-Coinshop] VIP-Aufräumen fehlgeschlagen: ' .. tostring(err)) end
        end
    end)
    local paycheckMinutes = math.floor(tonumber(Config.Vip.PaycheckIntervalMinutes) or 0)
    if paycheckMinutes > 0 then
        CreateThread(function()
            while true do
                Wait(paycheckMinutes * 60000)
                local ok, err = pcall(payVipPaycheckBonus)
                if not ok then print('[NX-Coinshop] VIP-Gehaltsbonus fehlgeschlagen: ' .. tostring(err)) end
            end
        end)
    end

    local interval = math.floor(tonumber(Config.Tebex.SyncIntervalMinutes) or 0)
    if Config.Tebex.Enabled and Config.Tebex.Secret ~= '' then
        syncTebexPackages()
        if interval > 0 then
            CreateThread(function()
                while true do
                    Wait(interval * 60000)
                    syncTebexPackages()
                end
            end)
        end
    end
end)
