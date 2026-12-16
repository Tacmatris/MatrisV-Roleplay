--[[
    ================================================================
      matris_vip – Server
    ================================================================
    Sicherheit:
      * VIP wird NUR über die Befehle unten vergeben. Diese sind "restricted":
        erlaubt sind die Server-Konsole (Tebex) und Admins mit ACE-Recht
        (add_ace group.admin command.matris_vip_add allow).
      * Es gibt KEIN Netz-Event, mit dem ein Client VIP setzen kann.
      * Der VIP-Status wird bei jedem Login frisch aus der Datenbank berechnet.
        Der State-Bag "matris_vip" dient nur zur Anzeige im Client; der Server
        liest ihn nie, sondern nutzt ausschließlich seinen eigenen Cache.
      * Tebex-Transaktionen werden gespeichert, damit ein doppelt ausgeführter
        Befehl nicht doppelt Tage gutschreibt.

    Speicherung pro Konto (nicht pro Charakter):
      matris_vip     (owner, tier, expires_at)  – eine Zeile pro Stufe
      matris_vip_tx  (tx, ...)                  – verarbeitete Tebex-Transaktionen
    owner ist "license:<hash>" oder "fivem:<id>". Aktiv ist die höchste
    Stufe, deren expires_at in der Zukunft liegt. Jede Stufe hat ihre eigene
    Laufzeit, so kann man mit einem günstigen Kauf keine teure Stufe verlängern.
]]

local RESOURCE = GetCurrentResourceName()
local DAY = 86400

---@type table<number, { owners: string[], license: string?, tier: string?, expiresAt: number? }>
local Cache = {}

local function Debug(...)
    if Config.Debug then print('[matris_vip]', ...) end
end

local function Notify(src, msg, typ)
    TriggerClientEvent('ox_lib:notify', src, {
        title = Config.NotifyTitle,
        description = msg,
        type = typ or 'inform',
        duration = 7000,
    })
end

local function FormatDate(ts)
    return os.date('%d.%m.%Y %H:%M', ts)
end

-- ================================================================
--  Datenbank
-- ================================================================
local function SetupDatabase()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `matris_vip` (
            `owner`      VARCHAR(80) NOT NULL,
            `tier`       VARCHAR(20) NOT NULL,
            `expires_at` INT UNSIGNED NOT NULL,
            PRIMARY KEY (`owner`, `tier`),
            KEY `idx_expires` (`expires_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `matris_vip_tx` (
            `tx`         VARCHAR(100) NOT NULL,
            `action`     VARCHAR(10)  NOT NULL,
            `owner`      VARCHAR(80)  NOT NULL,
            `tier`       VARCHAR(20)  NOT NULL,
            `days`       INT          NOT NULL,
            `created_at` INT UNSIGNED NOT NULL,
            PRIMARY KEY (`tx`, `action`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
end

--- Berechnet die aktive Stufe aus DB-Zeilen.
local function ComputeTier(rows)
    local now = os.time()
    local bestKey, bestOrder, bestExpires = nil, 0, nil
    for _, row in ipairs(rows or {}) do
        local tier = Config.Tiers[row.tier]
        local expires = tonumber(row.expires_at) or 0
        if tier and expires > now then
            if tier.order > bestOrder or (tier.order == bestOrder and expires > (bestExpires or 0)) then
                bestKey, bestOrder, bestExpires = row.tier, tier.order, expires
            end
        end
    end
    return bestKey, bestExpires
end

local function FetchRows(owners)
    if #owners == 0 then return {} end
    return MySQL.query.await(
        'SELECT tier, expires_at FROM matris_vip WHERE owner IN (?) AND expires_at > ?',
        { owners, os.time() }
    ) or {}
end

-- ================================================================
--  Identifier
-- ================================================================
local function GetOwners(src)
    local owners = {}
    local license = GetPlayerIdentifierByType(src, 'license')
    local fivem = GetPlayerIdentifierByType(src, 'fivem')
    if license then owners[#owners + 1] = license end
    if fivem then owners[#owners + 1] = fivem end
    return owners, license
end

--- ESX speichert die License ohne Präfix. Diese Form bekommt matris_slots.
local function StripLicense(license)
    return license and license:gsub('^license:', '') or nil
end

--- Wandelt ein Tebex-Argument in einen owner-Schlüssel um.
--- Erlaubt: fivem:<id>, license:<hash>, sid:<serverId>
local function ResolveTarget(arg)
    if type(arg) ~= 'string' or arg == '' then return nil, 'kein Ziel angegeben' end

    local prefix, value = arg:match('^(%a+):(.+)$')
    if not prefix then return nil, 'Ziel braucht ein Präfix (fivem:, license: oder sid:)' end
    prefix = prefix:lower()

    if prefix == 'fivem' then
        if not value:match('^%d+$') then return nil, 'ungültige FiveM-ID' end
        return 'fivem:' .. value
    elseif prefix == 'license' then
        if not value:match('^%x+$') then return nil, 'ungültige License' end
        return 'license:' .. value:lower()
    elseif prefix == 'sid' then
        local sid = tonumber(value)
        if not sid or not GetPlayerName(sid) then return nil, 'Spieler mit dieser Server-ID ist nicht online' end
        local license = GetPlayerIdentifierByType(sid, 'license')
        if not license then return nil, 'Spieler hat keine License' end
        return license
    end
    return nil, 'unbekanntes Präfix ' .. prefix
end

-- ================================================================
--  Vorteile anwenden
-- ================================================================
local function ApplyInventoryWeight(src)
    if GetResourceState('ox_inventory') ~= 'started' then return end
    local base = Config.BaseInventoryWeight or GetConvarInt('inventory:weight', 30000)
    local entry = Cache[src]
    local tier = entry and entry.tier and Config.Tiers[entry.tier]
    local weight = base + (tier and tier.inventoryBonus or 0)
    local ok, err = pcall(function() exports.ox_inventory:SetMaxWeight(src, weight) end)
    if not ok then Debug('SetMaxWeight fehlgeschlagen:', err) end
end

-- Optional: matris_vip läuft auch ohne matris_slots fehlerfrei. Dann gibt es
-- einfach keine VIP-Slots, alle anderen Vorteile funktionieren weiter.
local function SyncSlots(entry)
    if not Config.SyncSlots or GetResourceState('matris_slots') ~= 'started' or not entry.license then return end
    local ok, err = pcall(function()
        exports.matris_slots:SetVipTier(StripLicense(entry.license), entry.tier, entry.expiresAt)
    end)
    if not ok then print('[matris_vip] matris_slots:SetVipTier fehlgeschlagen: ' .. tostring(err)) end
end

local function PublishState(src)
    local entry = Cache[src]
    local tier = entry and entry.tier and Config.Tiers[entry.tier]
    Player(src).state:set('matris_vip', tier and {
        tier = entry.tier,
        label = tier.label,
        color = tier.color,
        expiresAt = entry.expiresAt,
    } or false, true)
end

--- Liest den Status eines Online-Spielers neu und wendet Änderungen an.
---@param src number
---@param reason? 'join'|'change'|'expire'
local function Refresh(src, reason)
    if not GetPlayerName(src) then Cache[src] = nil return end

    local owners, license = GetOwners(src)
    local tier, expiresAt = ComputeTier(FetchRows(owners))
    local old = Cache[src]
    local changed = not old or old.tier ~= tier or old.expiresAt ~= expiresAt

    Cache[src] = { owners = owners, license = license, tier = tier, expiresAt = expiresAt }
    if not changed and reason ~= 'join' then return end

    PublishState(src)
    SyncSlots(Cache[src])
    if reason ~= 'join' then ApplyInventoryWeight(src) end

    if reason == 'change' and tier then
        Notify(src, ('%s ist aktiv bis %s.'):format(Config.Tiers[tier].label, FormatDate(expiresAt)), 'success')
    elseif old and old.tier and not tier then
        Notify(src, 'Dein VIP ist abgelaufen. Charaktere über dem freien Limit sind gesperrt, nicht gelöscht.', 'warning')
        Logs.Send('warning', 'VIP abgelaufen', ('%s (%s) – %s'):format(GetPlayerName(src), license or '?', old.tier))
    end
end

local function RefreshOwner(owner)
    for src, entry in pairs(Cache) do
        for _, o in ipairs(entry.owners) do
            if o == owner then Refresh(src, 'change') break end
        end
    end
end

-- ================================================================
--  Spieler-Lebenszyklus
-- ================================================================
AddEventHandler('playerJoining', function()
    local src = source
    Refresh(src, 'join')
end)

-- Wird matris_slots nach matris_vip (neu) gestartet, alle Online-Spieler nachmelden
AddEventHandler('onResourceStart', function(res)
    if res ~= 'matris_slots' then return end
    SetTimeout(1000, function()
        for _, entry in pairs(Cache) do SyncSlots(entry) end
    end)
end)

AddEventHandler('playerDropped', function()
    Cache[source] = nil
end)

-- Nach der Charakterauswahl: Traglast setzen und Ablaufhinweis zeigen
AddEventHandler('esx:playerLoaded', function(src)
    if not Cache[src] then Refresh(src, 'join') end
    ApplyInventoryWeight(src)

    local entry = Cache[src]
    if entry and entry.tier and Config.WarnDaysBeforeExpiry > 0 then
        local left = entry.expiresAt - os.time()
        if left < Config.WarnDaysBeforeExpiry * DAY then
            Notify(src, ('Dein %s läuft am %s ab.'):format(Config.Tiers[entry.tier].label, FormatDate(entry.expiresAt)), 'warning')
        end
    end
end)

CreateThread(function()
    SetupDatabase()
    -- Nach Resource-Neustart alle Online-Spieler laden
    for _, id in ipairs(GetPlayers()) do Refresh(tonumber(id), 'join') end

    while true do
        Wait(Config.ExpiryCheckInterval * 1000)
        local now = os.time()
        for src, entry in pairs(Cache) do
            if entry.tier and entry.expiresAt and entry.expiresAt <= now then
                Refresh(src, 'expire')
            end
        end
    end
end)

-- ================================================================
--  Tebex- und Admin-Befehle (restricted: Konsole oder ACE)
-- ================================================================
local function Reply(src, msg)
    if src == 0 then print('[matris_vip] ' .. msg) else Notify(src, msg) end
end

--- Merkt sich eine Transaktion. Gibt false zurück, wenn sie schon verarbeitet wurde.
local function ClaimTransaction(tx, action, owner, tier, days)
    if not tx or tx == '' or tx == '-' then return true end
    local affected = MySQL.update.await(
        'INSERT IGNORE INTO matris_vip_tx (tx, action, owner, tier, days, created_at) VALUES (?, ?, ?, ?, ?, ?)',
        { tx:sub(1, 100), action, owner, tier, days, os.time() }
    )
    return (affected or 0) > 0
end

local function ParseTierAndTarget(src, args, usage)
    local tierKey = args[1] and args[1]:lower()
    if not tierKey or not Config.Tiers[tierKey] then
        Reply(src, 'Unbekannte Stufe. ' .. usage)
        return
    end
    local owner, err = ResolveTarget(args[2])
    if not owner then
        Reply(src, 'Fehler: ' .. err .. '. ' .. usage)
        return
    end
    return tierKey, owner
end

-- matris_vip_add <tier> <ziel> [transaktion] [tage]
RegisterCommand('matris_vip_add', function(src, args)
    local usage = 'Nutzung: matris_vip_add <silver|gold|diamond> <fivem:ID|license:HASH|sid:ID> [transaktion] [tage]'
    local tierKey, owner = ParseTierAndTarget(src, args, usage)
    if not tierKey then return end

    local days = tonumber(args[4]) or Config.Tiers[tierKey].days
    if days <= 0 or days > 3650 then return Reply(src, 'Ungültige Tage. ' .. usage) end
    local tx = args[3]

    if not ClaimTransaction(tx, 'add', owner, tierKey, days) then
        return Reply(src, ('Transaktion %s wurde bereits verarbeitet, nichts geändert.'):format(tx))
    end

    local now = os.time()
    MySQL.update.await([[
        INSERT INTO matris_vip (owner, tier, expires_at) VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE expires_at = GREATEST(expires_at, ?) + ?
    ]], { owner, tierKey, now + days * DAY, now, days * DAY })

    local row = MySQL.single.await('SELECT expires_at FROM matris_vip WHERE owner = ? AND tier = ?', { owner, tierKey })
    local msg = ('%s +%d Tage für %s (bis %s, Transaktion %s)'):format(
        Config.Tiers[tierKey].label, days, owner, FormatDate(row and row.expires_at or now), tx or '-')
    Reply(src, msg)
    Logs.Send('success', 'VIP vergeben', msg .. (src ~= 0 and ('\nAdmin: ' .. GetPlayerName(src)) or '\nQuelle: Konsole/Tebex'))

    RefreshOwner(owner)
end, true)

-- matris_vip_remove <tier> <ziel> [transaktion] [tage]
-- Ohne Tage wird die Stufe komplett entfernt (z. B. Rückbuchung/Chargeback).
RegisterCommand('matris_vip_remove', function(src, args)
    local usage = 'Nutzung: matris_vip_remove <silver|gold|diamond> <fivem:ID|license:HASH|sid:ID> [transaktion] [tage]'
    local tierKey, owner = ParseTierAndTarget(src, args, usage)
    if not tierKey then return end

    local tx = args[3]
    local days = tonumber(args[4])
    if not ClaimTransaction(tx, 'remove', owner, tierKey, days or 0) then
        return Reply(src, ('Transaktion %s wurde bereits verarbeitet, nichts geändert.'):format(tx))
    end

    if days and days > 0 then
        MySQL.update.await('UPDATE matris_vip SET expires_at = GREATEST(expires_at - ?, 0) WHERE owner = ? AND tier = ?',
            { days * DAY, owner, tierKey })
    else
        MySQL.update.await('DELETE FROM matris_vip WHERE owner = ? AND tier = ?', { owner, tierKey })
    end

    local msg = ('%s %s für %s (Transaktion %s)'):format(
        Config.Tiers[tierKey].label, days and ('-' .. days .. ' Tage') or 'entfernt', owner, tx or '-')
    Reply(src, msg)
    Logs.Send('danger', 'VIP entzogen', msg .. (src ~= 0 and ('\nAdmin: ' .. GetPlayerName(src)) or '\nQuelle: Konsole/Tebex'))

    RefreshOwner(owner)
end, true)

-- matris_vip_check <ziel>
RegisterCommand('matris_vip_check', function(src, args)
    local owner, err = ResolveTarget(args[1])
    if not owner then return Reply(src, 'Fehler: ' .. err .. '. Nutzung: matris_vip_check <fivem:ID|license:HASH|sid:ID>') end

    local rows = MySQL.query.await('SELECT tier, expires_at FROM matris_vip WHERE owner = ?', { owner }) or {}
    if #rows == 0 then return Reply(src, owner .. ': kein VIP-Eintrag') end
    local parts = {}
    for _, row in ipairs(rows) do
        local active = row.expires_at > os.time() and 'aktiv' or 'abgelaufen'
        parts[#parts + 1] = ('%s bis %s (%s)'):format(row.tier, FormatDate(row.expires_at), active)
    end
    Reply(src, owner .. ': ' .. table.concat(parts, ', '))
end, true)

-- Spielerbefehl: eigenen Status anzeigen
if Config.StatusCommand and Config.StatusCommand ~= '' then
    RegisterCommand(Config.StatusCommand, function(src)
        if src == 0 then return end
        local entry = Cache[src]
        if not entry or not entry.tier then
            return Notify(src, 'Du hast aktuell kein VIP.')
        end
        local tier = Config.Tiers[entry.tier]
        Notify(src, ('%s aktiv bis %s. Vorteile: +%d Charakterslot(s), +%d kg Traglast.'):format(
            tier.label, FormatDate(entry.expiresAt), tier.slots, math.floor(tier.inventoryBonus / 1000)), 'success')
    end, false)
end

-- ================================================================
--  Exports für andere Resources (nur serverseitig)
-- ================================================================

--- Liefert den VIP-Status.
---@param target number|string Server-ID eines Online-Spielers oder License (mit oder ohne "license:")
---@return { tier: string, label: string, color: string, slots: number, expiresAt: number }|nil
exports('GetVip', function(target)
    local tier, expiresAt
    if type(target) == 'number' then
        local entry = Cache[target]
        if not entry then Refresh(target, 'join') entry = Cache[target] end
        tier, expiresAt = entry and entry.tier, entry and entry.expiresAt
    elseif type(target) == 'string' and target ~= '' then
        local owner = target:find(':') and target or ('license:' .. target)
        -- Ist der Spieler online, auch seine FiveM-ID berücksichtigen
        for src, entry in pairs(Cache) do
            if entry.license == owner then return exports[RESOURCE]:GetVip(src) end
        end
        tier, expiresAt = ComputeTier(FetchRows({ owner }))
    end
    if not tier then return nil end
    local t = Config.Tiers[tier]
    return { tier = tier, label = t.label, color = t.color, slots = t.slots, expiresAt = expiresAt }
end)

--- true, wenn der Spieler mindestens die angegebene Stufe hat.
---@param src number
---@param minTier? string Standard: 'silver'
exports('HasVip', function(src, minTier)
    local entry = Cache[src]
    if not entry or not entry.tier then return false end
    local need = Config.Tiers[minTier or 'silver']
    return Config.Tiers[entry.tier].order >= (need and need.order or 1)
end)
