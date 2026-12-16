-- Alle Befehle hier sind NUR ueber die Server-Konsole (source 0) erlaubt.
-- Tebex fuehrt Game-Server-Commands ueber die Konsole aus, Spieler koennen sie nicht ausloesen.

local function consoleOnly(source)
    return source == 0
end

local function normalizeCode(code)
    if type(code) ~= 'string' then return nil end
    code = code:gsub('^%s+', ''):gsub('%s+$', ''):lower()
    if #code == 0 or #code > Config.CodeMaxLength then return nil end
    if not code:match(Config.CodePattern) then return nil end
    return code
end
Tebex = { normalizeCode = normalizeCode }

-- matris_slots_addcode {transaction} {purchaseQuantity}
RegisterCommand(Config.Commands.addCode, function(source, args)
    if not consoleOnly(source) then return end
    DB.awaitReady()

    local code = normalizeCode(args[1])
    if not code then
        print(('^1[matris_slots] addcode: ungueltige Transaktions-ID "%s"^0'):format(tostring(args[1])))
        return
    end

    local qty = math.floor(tonumber(args[2]) or 1)
    if qty < 1 then qty = 1 end
    if qty > Config.PurchasableMax then qty = Config.PurchasableMax end

    -- INSERT IGNORE: wird ein Befehl doppelt ausgefuehrt, entsteht kein zweiter Code.
    local affected = MySQL.update.await('INSERT IGNORE INTO `matris_slots_codes` (`transaction_id`, `slots`) VALUES (?, ?)', { code, qty })
    if affected and affected > 0 then
        print(('[matris_slots] Code %s angelegt (%d Slot(s)).'):format(code, qty))
    else
        print(('[matris_slots] Code %s existiert bereits, ignoriert.'):format(code))
    end
end, true)

-- matris_slots_revoke {transaction}  (Tebex: Rueckerstattung / Chargeback)
RegisterCommand(Config.Commands.revoke, function(source, args)
    if not consoleOnly(source) then return end
    DB.awaitReady()

    local code = normalizeCode(args[1])
    if not code then return end

    local row = MySQL.single.await('SELECT `redeemed_by`, `redeemed_slots`, `revoked` FROM `matris_slots_codes` WHERE `transaction_id` = ?', { code })
    if not row then
        -- Code noch nicht angekommen: gesperrt anlegen, damit er nie eingeloest werden kann.
        MySQL.insert.await('INSERT IGNORE INTO `matris_slots_codes` (`transaction_id`, `slots`, `revoked`) VALUES (?, 0, 1)', { code })
        print(('[matris_slots] Code %s vorsorglich gesperrt.'):format(code))
        return
    end
    if row.revoked == 1 or row.revoked == true then return end

    local queries = {
        { query = 'UPDATE `matris_slots_codes` SET `revoked` = 1 WHERE `transaction_id` = ?', values = { code } },
    }
    if row.redeemed_by and (tonumber(row.redeemed_slots) or 0) > 0 then
        queries[#queries + 1] = {
            query = 'UPDATE `matris_slots_players` SET `purchased` = GREATEST(CAST(`purchased` AS SIGNED) - ?, 0) WHERE `identifier` = ?',
            values = { tonumber(row.redeemed_slots), row.redeemed_by },
        }
    end
    MySQL.transaction.await(queries)
    print(('[matris_slots] Code %s widerrufen (%s, %d Slot(s) entzogen).'):format(code, tostring(row.redeemed_by), tonumber(row.redeemed_slots) or 0))
end, true)

-- matris_slots_info <license-hash>
RegisterCommand(Config.Commands.info, function(source, args)
    if not consoleOnly(source) then return end
    local info = Slots.getInfo(args[1])
    print(info and json.encode(info) or '[matris_slots] unbekannter Identifier')
end, true)

-- matris_slots_setpurchased <license-hash> <0-3>  (Support / manuelle Korrektur)
RegisterCommand('matris_slots_setpurchased', function(source, args)
    if not consoleOnly(source) then return end
    DB.awaitReady()
    local base = Slots.normalize(args[1])
    local n = math.floor(tonumber(args[2]) or -1)
    if not base or n < 0 or n > Config.PurchasableMax then
        print('[matris_slots] Nutzung: matris_slots_setpurchased <license-hash> <0-' .. Config.PurchasableMax .. '>')
        return
    end
    MySQL.insert.await([[INSERT INTO `matris_slots_players` (`identifier`, `purchased`) VALUES (?, ?)
        ON DUPLICATE KEY UPDATE `purchased` = VALUES(`purchased`)]], { base, n })
    print(('[matris_slots] %s hat jetzt %d gekaufte Slots.'):format(base, n))
end, true)
