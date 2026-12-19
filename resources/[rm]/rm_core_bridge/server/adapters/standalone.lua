--[[
    rm_core_bridge :: Adapter "standalone"
    Eigene Charakter- & Geldverwaltung (rm_users / rm_characters).
    Geld ist im Speicher autoritativ (synchron, race-frei innerhalb der Lua-VM) und wird
    sofort mit Sequenznummer persistiert (spaete/ueberholte Writes koennen nichts ueberschreiben).
]]

local S = {
    Chars = {}, -- [src] = { charId, cash, gold, seq }
}

local function persistMoney(c)
    c.seq = c.seq + 1
    MySQL.update('UPDATE rm_characters SET cash = ?, gold = ?, money_seq = ? WHERE char_id = ? AND money_seq < ?',
        { c.cash, c.gold, c.seq, c.charId, c.seq })
end

local function loadOrCreate(src)
    local license = Bridge.GetLicense(src)
    if not license then
        DropPlayer(src, 'Keine gueltige Lizenz-Kennung gefunden.')
        return
    end
    MySQL.insert.await([[INSERT INTO rm_users (identifier, name, last_seen) VALUES (?, ?, NOW())
        ON DUPLICATE KEY UPDATE name = VALUES(name), last_seen = NOW()]], { license, (GetPlayerName(src) or ''):sub(1, 64) })

    local banned = MySQL.single.await('SELECT banned, ban_reason FROM rm_users WHERE identifier = ?', { license })
    if banned and tonumber(banned.banned) == 1 then
        DropPlayer(src, 'Gesperrt: ' .. tostring(banned.ban_reason or 'kein Grund angegeben'))
        return
    end

    local row = MySQL.single.await('SELECT * FROM rm_characters WHERE identifier = ? AND slot = 1', { license })
    if not row then
        local id = MySQL.insert.await([[INSERT INTO rm_characters (identifier, slot, firstname, lastname, cash, gold)
            VALUES (?, 1, ?, ?, ?, ?)]], { license, Config.Standalone.DefaultFirstname, Config.Standalone.DefaultLastname,
            Config.Standalone.StartCash, Config.Standalone.StartGold })
        row = MySQL.single.await('SELECT * FROM rm_characters WHERE char_id = ?', { id })
        Bridge.Audit(src, 'character', 'created', { charId = id })
    end
    if not row then return end

    S.Chars[src] = {
        charId = row.char_id,
        cash = math.tointeger(row.cash) or 0,
        gold = math.tointeger(row.gold) or 0,
        seq = math.tointeger(row.money_seq) or 0,
        renamed = tonumber(row.renamed) == 1,
        lastPos = row.last_pos,
    }
    MySQL.update('UPDATE rm_characters SET last_played = NOW() WHERE char_id = ?', { row.char_id })

    Bridge.OnCharacterLoaded(src, {
        cid = tostring(row.char_id),
        identifier = license,
        firstname = row.firstname,
        lastname = row.lastname,
    })
end

Adapters.standalone = {
    name = 'standalone',
    detect = function() return true end,

    init = function()
        RegisterNetEvent('rm_core_bridge:clientReady', function()
            local src = source
            if not RM.RateLimit(src, 'clientReady', 1, 30000) then return end
            if Bridge.Players[src] then return end
            loadOrCreate(src)
        end)

        -- Position speichern (Server liest Ped-Koordinaten selbst, kein Client-Vertrauen)
        CreateThread(function()
            while true do
                Wait(Config.Standalone.SavePositionIntervalSec * 1000)
                for src, c in pairs(S.Chars) do
                    local coords = RM.GetCoords(src)
                    if coords and #(coords) > 1.0 then
                        local pos = ('%.2f,%.2f,%.2f,%.1f'):format(coords.x, coords.y, coords.z, GetEntityHeading(GetPlayerPed(src)))
                        c.lastPos = pos
                        MySQL.update('UPDATE rm_characters SET last_pos = ? WHERE char_id = ?', { pos, c.charId })
                    end
                end
            end
        end)

        RM.RegisterCallback('rm_core_bridge:getSpawn', function(src)
            local c = S.Chars[src]
            if not c or not c.lastPos then return true, nil end
            local x, y, z, h = c.lastPos:match('([%-%d%.]+),([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)')
            if not x then return true, nil end
            return true, { x = tonumber(x), y = tonumber(y), z = tonumber(z), h = tonumber(h) }
        end, { rate = 2, window = 10000 })

        RegisterCommand('ausweisname', function(src, args)
            if src == 0 then return end
            local c = S.Chars[src]
            if not c then return end
            if not Config.Standalone.AllowRenameOnce or c.renamed then
                return RM.Notify(src, 'Dein Name wurde bereits eingetragen.', 'error')
            end
            local first = RM.V.Str(args[1], 20, '^[%a\128-\255%-]+$')
            local last = RM.V.Str(args[2], 20, '^[%a\128-\255%-]+$')
            if not first or not last or #first < 2 or #last < 2 then
                return RM.Notify(src, 'Nutzung: /ausweisname Vorname Nachname (2-20 Buchstaben)', 'error')
            end
            c.renamed = true
            MySQL.update.await('UPDATE rm_characters SET firstname = ?, lastname = ?, renamed = 1 WHERE char_id = ?', { first, last, c.charId })
            Bridge.UpdateName(src, first, last)
            Bridge.Audit(src, 'character', 'renamed', { firstname = first, lastname = last })
            RM.Notify(src, ('Eingetragen als %s %s.'):format(first, last), 'success')
        end, false)
    end,

    getMoney = function(src, currency)
        local c = S.Chars[src]
        if not c then return 0 end
        return c[currency] or 0
    end,

    addMoney = function(src, cents, currency)
        local c = S.Chars[src]
        if not c or c[currency] == nil then return false end
        c[currency] = c[currency] + cents
        persistMoney(c)
        return true, c[currency]
    end,

    removeMoney = function(src, cents, currency)
        local c = S.Chars[src]
        if not c or c[currency] == nil then return false end
        if c[currency] < cents then return false, c[currency] end
        c[currency] = c[currency] - cents
        persistMoney(c)
        return true, c[currency]
    end,

    addMoneyOffline = function(cid, cents, currency)
        local col = currency == 'gold' and 'gold' or 'cash'
        local affected = MySQL.update.await(('UPDATE rm_characters SET %s = %s + ?, money_seq = money_seq + 1 WHERE char_id = ?'):format(col, col),
            { cents, tonumber(cid) })
        return (affected or 0) > 0
    end,

    onDrop = function(src)
        local c = S.Chars[src]
        if c then
            local coords = RM.GetCoords(src)
            if coords and #(coords) > 1.0 then
                MySQL.update('UPDATE rm_characters SET last_pos = ? WHERE char_id = ?',
                    { ('%.2f,%.2f,%.2f,0.0'):format(coords.x, coords.y, coords.z), c.charId })
            end
        end
        S.Chars[src] = nil
    end,

    loadAll = function()
        -- Beim Ressourcen-Neustart: alle bereits verbundenen Spieler neu laden
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            if not Bridge.Players[src] then
                CreateThread(function() loadOrCreate(src) end)
            end
        end
    end,
}
