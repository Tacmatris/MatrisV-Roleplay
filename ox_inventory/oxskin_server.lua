--[[
    OX-SKIN · Serverseitige Speicherung der Inventar-Einstellungen
    ---------------------------------------------------------------------------
    Datei:   ox_inventory/oxskin_server.lua
    Laden:   in ox_inventory/fxmanifest.lua ganz unten eintragen:
                 server_script 'oxskin_server.lua'

    Was passiert:
      • Beim Start wird (falls nicht vorhanden) die Tabelle `ox_inventory_skin`
        angelegt. Du musst kein SQL von Hand ausführen.
      • Jede Änderung im Bearbeitungsmenü wird gebündelt in der Datenbank
        gespeichert. Die Einstellungen folgen dem Spieler auf jeden PC und
        überstehen Cache-Löschen und Neuinstallationen.
---------------------------------------------------------------------------]]

-- 'license'   = eine Einstellung pro Spieler-Account (Rockstar-Lizenz)
-- 'character' = eigene Einstellung pro Charakter (ESX/QB/Qbox/ox_core/ND)
local IDENTIFIER_MODE = 'license'

local TABLE      = 'ox_inventory_skin'
local MAX_BYTES  = 16000   -- Schutz vor manipulierten Riesen-Daten
local SAVE_DELAY = 1500    -- ms – mehrere schnelle Änderungen = ein DB-Schreibvorgang

CreateThread(function()
    MySQL.query.await(([[
        CREATE TABLE IF NOT EXISTS `%s` (
            `identifier` VARCHAR(100) NOT NULL,
            `settings`   LONGTEXT     NOT NULL,
            `updated_at` TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`)
        )
    ]]):format(TABLE))
end)

--- Eindeutiger Schlüssel für den Spieler (bzw. Charakter)
local function getKey(src)
    if IDENTIFIER_MODE == 'character' then
        local inv = exports.ox_inventory:GetInventory(src, false)
        -- Charakter noch nicht geladen → nichts laden/speichern
        return inv and inv.owner and ('char:' .. tostring(inv.owner)) or nil
    end
    return GetPlayerIdentifierByType(src, 'license') or GetPlayerIdentifierByType(src, 'license2')
end

lib.callback.register('oxskin:load', function(src)
    local key = getKey(src)
    if not key then return nil end
    return MySQL.scalar.await(('SELECT `settings` FROM `%s` WHERE `identifier` = ?'):format(TABLE), { key })
end)

local pending = {}   -- [src] = { key = …, data = … }

local function flush(src)
    local p = pending[src]
    pending[src] = nil
    if not p then return end
    MySQL.prepare(('INSERT INTO `%s` (`identifier`, `settings`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `settings` = VALUES(`settings`)'):format(TABLE),
        { p.key, p.data })
end

RegisterNetEvent('oxskin:save', function(data)
    local src = source
    if type(data) ~= 'string' or #data == 0 or #data > MAX_BYTES then return end

    local ok, decoded = pcall(json.decode, data)
    if not ok or type(decoded) ~= 'table' then return end

    local key = getKey(src)
    if not key then return end

    local first = pending[src] == nil
    pending[src] = { key = key, data = data }
    if first then
        SetTimeout(SAVE_DELAY, function() flush(src) end)
    end
end)

-- Spieler verlässt den Server → noch offene Änderung sofort speichern
AddEventHandler('playerDropped', function()
    flush(source)
end)
