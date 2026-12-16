local L = Config.Locale
local busy = {}       -- [base] = true waehrend einer Einloesung
local failures = {}   -- [base] = { count, firstAt }

local function rateLimited(base)
    local f = failures[base]
    if not f then return false end
    if os.time() - f.firstAt > Config.Redeem.windowSeconds then
        failures[base] = nil
        return false
    end
    return f.count >= Config.Redeem.maxFailures
end

local function addFailure(base)
    local f = failures[base]
    if not f or os.time() - f.firstAt > Config.Redeem.windowSeconds then
        failures[base] = { count = 1, firstAt = os.time() }
    else
        f.count = f.count + 1
    end
end

-- Laedt die Charakterauswahl neu, wenn der Spieler gerade darin steht (kein Char geladen).
local function hasLoadedCharacter(src)
    if GetResourceState('es_extended') ~= 'started' then return true end
    local ok, loaded = pcall(function()
        local ESX = exports.es_extended:getSharedObject()
        return ESX.GetPlayerFromId(src) ~= nil
    end)
    return not ok or loaded
end

local function refreshMultichar(src)
    local cfg = Config.RefreshMultichar
    if not cfg or not cfg.enabled or GetResourceState('um-multicharacter') ~= 'started' then return false end
    if hasLoadedCharacter(src) then return false end
    SetTimeout(cfg.delayMs or 1500, function()
        if GetPlayerName(src) and not hasLoadedCharacter(src) then
            TriggerClientEvent(cfg.event, src)
        end
    end)
    return true
end

local function redeem(src, rawCode)
    local base = Slots.baseFromSource(src)
    if not base then return { ok = false, message = L.unknown_code } end

    if rateLimited(base) then return { ok = false, message = L.too_many_attempts } end

    local code = Tebex.normalizeCode(rawCode)
    if not code then
        addFailure(base)
        return { ok = false, message = L.invalid_format }
    end

    if busy[base] then return { ok = false, message = L.busy } end
    busy[base] = true

    local ok, result = pcall(function()
        local row = MySQL.single.await(
            'SELECT `slots` FROM `matris_slots_codes` WHERE `transaction_id` = ? AND `redeemed_by` IS NULL AND `revoked` = 0',
            { code })
        if not row then
            addFailure(base)
            print(('[matris_slots] Fehlversuch von %s (%s): %s'):format(GetPlayerName(src) or '?', base, code))
            return { ok = false, message = L.unknown_code }
        end

        local info = Slots.getInfo(base)
        if info.purchasableLeft <= 0 then
            return { ok = false, message = L.max_reached }
        end

        local grant = math.min(tonumber(row.slots) or 1, info.purchasableLeft)

        -- Atomar: nur der erste, der den Code einloest, bekommt ihn.
        local claimed = MySQL.update.await(
            'UPDATE `matris_slots_codes` SET `redeemed_by` = ?, `redeemed_slots` = ?, `redeemed_at` = NOW() WHERE `transaction_id` = ? AND `redeemed_by` IS NULL AND `revoked` = 0',
            { base, grant, code })
        if not claimed or claimed < 1 then
            addFailure(base)
            return { ok = false, message = L.unknown_code }
        end

        MySQL.insert.await([[INSERT INTO `matris_slots_players` (`identifier`, `purchased`) VALUES (?, ?)
            ON DUPLICATE KEY UPDATE `purchased` = LEAST(`purchased` + VALUES(`purchased`), ?)]],
            { base, grant, Config.PurchasableMax })

        if grant < (tonumber(row.slots) or 1) then
            print(('^3[matris_slots] %s: Code %s hatte %d Slots, nur %d gutgeschrieben (Maximum erreicht).^0'):format(base, code, row.slots, grant))
        end
        print(('[matris_slots] %s (%s) hat Code %s eingeloest: +%d Slot(s).'):format(GetPlayerName(src) or '?', base, code, grant))

        failures[base] = nil
        local now = Slots.getInfo(base)
        if refreshMultichar(src) then
            return { ok = true, refresh = true, message = L.success_refresh:format(now.unlocked, now.max), info = now }
        end
        return { ok = true, message = L.success:format(now.unlocked, now.max), info = now }
    end)

    busy[base] = nil
    if not ok then
        print('^1[matris_slots] Fehler beim Einloesen: ' .. tostring(result) .. '^0')
        return { ok = false, message = L.busy }
    end
    return result
end

lib.callback.register('matris_slots:redeem', function(source, code)
    return redeem(source, code)
end)

lib.callback.register('matris_slots:getInfo', function(source)
    local base = Slots.baseFromSource(source)
    return base and Slots.getInfo(base) or nil
end)

AddEventHandler('playerDropped', function()
    local base = Slots.baseFromSource(source)
    if base then busy[base] = nil end
end)
