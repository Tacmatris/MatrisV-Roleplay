DB = { ready = false }

local SCHEMA = {
    [[CREATE TABLE IF NOT EXISTS `matris_slots_players` (
        `identifier`    VARCHAR(64)  NOT NULL,
        `purchased`     TINYINT UNSIGNED NOT NULL DEFAULT 0,
        `grandfathered` TINYINT UNSIGNED NOT NULL DEFAULT 0,
        `vip_tier`      VARCHAR(16)  NULL DEFAULT NULL,
        `vip_expires`   INT UNSIGNED NULL DEFAULT NULL,
        `updated_at`    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `matris_slots_codes` (
        `transaction_id` VARCHAR(64) NOT NULL,
        `slots`          TINYINT UNSIGNED NOT NULL DEFAULT 1,
        `created_at`     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `redeemed_by`    VARCHAR(64) NULL DEFAULT NULL,
        `redeemed_slots` TINYINT UNSIGNED NOT NULL DEFAULT 0,
        `redeemed_at`    TIMESTAMP NULL DEFAULT NULL,
        `revoked`        TINYINT(1) NOT NULL DEFAULT 0,
        PRIMARY KEY (`transaction_id`),
        KEY `idx_redeemed_by` (`redeemed_by`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `matris_slots_meta` (
        `k` VARCHAR(32) NOT NULL,
        `v` VARCHAR(64) NOT NULL,
        PRIMARY KEY (`k`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
}

--- Liest aus "char3:abcdef" den Slot (3) und den license-Hash (abcdef).
function DB.parseCharIdentifier(charIdentifier)
    if type(charIdentifier) ~= 'string' then return nil end
    local slot, base = charIdentifier:match('^' .. Config.CharPrefix .. '(%d+):(.+)$')
    if not slot then return nil end
    return tonumber(slot), base
end

--- Bestandsschutz: einmalig beim ersten Start. Wer vor Einfuehrung schon Chars
--- in Slots ueber den freien Slots hatte, behaelt diese Slots dauerhaft.
local function migrateGrandfathered()
    local done = MySQL.scalar.await('SELECT `v` FROM `matris_slots_meta` WHERE `k` = ?', { 'grandfather_v1' })
    if done then return end

    local rows = MySQL.query.await('SELECT `identifier` FROM `users` WHERE `identifier` LIKE ?', { Config.CharPrefix .. '%:%' }) or {}
    local highest = {}
    for i = 1, #rows do
        local slot, base = DB.parseCharIdentifier(rows[i].identifier)
        if slot and base and slot > (highest[base] or 0) then
            highest[base] = slot
        end
    end

    local count = 0
    for base, slot in pairs(highest) do
        if slot > Config.FreeSlots then
            local keep = math.min(slot, Config.MaxSlots)
            MySQL.insert.await([[INSERT INTO `matris_slots_players` (`identifier`, `grandfathered`) VALUES (?, ?)
                ON DUPLICATE KEY UPDATE `grandfathered` = GREATEST(`grandfathered`, VALUES(`grandfathered`))]], { base, keep })
            count = count + 1
        end
    end

    MySQL.insert.await('INSERT INTO `matris_slots_meta` (`k`, `v`) VALUES (?, ?)', { 'grandfather_v1', tostring(os.time()) })
    print(('[matris_slots] Bestandsschutz eingetragen fuer %d Spieler.'):format(count))
end

MySQL.ready(function()
    for i = 1, #SCHEMA do
        MySQL.query.await(SCHEMA[i])
    end
    local ok, err = pcall(migrateGrandfathered)
    if not ok then
        print('^1[matris_slots] Bestandsschutz-Migration fehlgeschlagen: ' .. tostring(err) .. '^0')
    end
    DB.ready = true
    print('[matris_slots] bereit.')
end)

function DB.awaitReady()
    while not DB.ready do Wait(100) end
end
