-- Server-Kern: Sicherheit, Treuhand, Highscores, Hilfsfunktionen
FZ = {
    busy = {},      -- [src] = Aktivität
    rate = {},      -- [src][key] = letzter Zeitpunkt
    dropHandlers = {},
}

---------------------------------------------------------------------
-- Basis
---------------------------------------------------------------------
function FZ.notify(src, msg, ntype, title)
    TriggerClientEvent('ox_lib:notify', src, { title = title or _L('title'), description = msg, type = ntype or 'inform' })
end

function FZ.coords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

function FZ.isNear(src, pos, maxDist)
    local c = FZ.coords(src)
    if not c or not pos then return false end
    return #(c - vector3(pos.x, pos.y, pos.z)) <= (maxDist or Config.Security.InteractDistance)
end

--- Alle Spieler im Radius um einen Punkt
function FZ.nearPlayers(pos, radius)
    local out = {}
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        local c = FZ.coords(src)
        if c and #(c - vector3(pos.x, pos.y, pos.z)) <= radius then out[#out + 1] = src end
    end
    return out
end

function FZ.distance(a, b)
    local ca, cb = FZ.coords(a), FZ.coords(b)
    if not ca or not cb then return math.huge end
    return #(ca - cb)
end

--- Typensichere Ganzzahl (NUI/JSON liefert Floats)
function FZ.int(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    v = math.floor(v + 0.0)
    if (lo and v < lo) or (hi and v > hi) then return nil end
    return v
end

function FZ.num(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
    if (lo and v < lo) or (hi and v > hi) then return nil end
    return v
end

function FZ.rateLimit(src, key, ms)
    local now = GetGameTimer()
    local t = FZ.rate[src]
    if not t then t = {}; FZ.rate[src] = t end
    if t[key] and now - t[key] < ms then return false end
    t[key] = now
    return true
end

function FZ.flag(src, module, reason)
    local msg = ('[%s] Exploit-Verdacht: %s (ID %s, %s) – %s: %s'):format(RES, GetPlayerName(src) or '?', src,
        Bridge.getIdentifier(src) or '?', module, reason)
    print('^1' .. msg .. '^7')
    if Config.Security.DiscordWebhook ~= '' then
        PerformHttpRequest(Config.Security.DiscordWebhook, function() end, 'POST',
            json.encode({ username = 'Freizeit Anti-Cheat', content = msg }), { ['Content-Type'] = 'application/json' })
    end
    if Config.Security.KickOnExploit then DropPlayer(src, _L('kick_exploit')) end
end

---------------------------------------------------------------------
-- Aktivitäts-Sperre (ein Spieler = eine Aktivität)
---------------------------------------------------------------------
function FZ.setBusy(src, act)
    local cur = FZ.busy[src]
    if cur and cur ~= act then return false end
    FZ.busy[src] = act
    Player(src).state:set('freizeitActivity', act, true)
    return true
end

function FZ.clearBusy(src, act)
    if not act or FZ.busy[src] == act then
        FZ.busy[src] = nil
        if GetPlayerName(src) then Player(src).state:set('freizeitActivity', nil, true) end
    end
end

function FZ.getBusy(src) return FZ.busy[src] end

function FZ.onDrop(fn) FZ.dropHandlers[#FZ.dropHandlers + 1] = fn end

AddEventHandler('playerDropped', function()
    local src = source
    for _, fn in ipairs(FZ.dropHandlers) do
        local ok, err = pcall(fn, src)
        if not ok then print(('^1[%s] drop handler error: %s^7'):format(RES, err)) end
    end
    FZ.busy[src], FZ.rate[src] = nil, nil
end)

---------------------------------------------------------------------
-- Gesicherte Events & Callbacks
---------------------------------------------------------------------
--- Netzwerk-Event mit Rate-Limit + Modul-Schalter
function FZ.on(name, rate, handler)
    RegisterNetEvent(Shared.ev(name), function(...)
        local src = source
        if type(src) ~= 'number' or src <= 0 then return end
        if not FZ.rateLimit(src, name, rate or Config.Security.DefaultRate) then return end
        local ok, err = pcall(handler, src, ...)
        if not ok then print(('^1[%s] Fehler in %s: %s^7'):format(RES, name, err)) end
    end)
end

function FZ.callback(name, rate, handler)
    lib.callback.register(Shared.ev(name), function(src, ...)
        if not FZ.rateLimit(src, name, rate or Config.Security.DefaultRate) then return false, 'rate' end
        local ok, a, b, c = pcall(handler, src, ...)
        if not ok then
            print(('^1[%s] Fehler in Callback %s: %s^7'):format(RES, name, a))
            return false
        end
        return a, b, c
    end)
end

function FZ.emit(target, name, ...) TriggerClientEvent(Shared.ev(name), target, ...) end

function FZ.emitMany(list, name, ...)
    for _, src in pairs(list) do TriggerClientEvent(Shared.ev(name), src, ...) end
end

---------------------------------------------------------------------
-- Bezahlen
---------------------------------------------------------------------
function FZ.pay(src, amount, method, reason)
    if method ~= 'cash' and method ~= 'bank' then method = Config.DefaultPayment end
    if amount <= 0 then return true end
    if not Bridge.removeMoney(src, method, amount, reason) then
        FZ.notify(src, _L('not_enough_money', Shared.formatMoney(amount)), 'error')
        return false
    end
    return true
end

---------------------------------------------------------------------
-- Treuhand (Wetten / Einsätze)
-- Geld wird VOR dem Spiel serverseitig eingezogen und bei Abbruch,
-- Disconnect oder Ressourcen-Stopp automatisch erstattet.
---------------------------------------------------------------------
local holds = {} -- [tag][src] = { [account] = amount }

FZ.Escrow = {}

function FZ.Escrow.hold(tag, src, account, amount, reason)
    amount = math.floor(amount)
    if amount <= 0 or not Shared.isAccount(account) then return false end
    if not Bridge.removeMoney(src, account, amount, reason or tag) then return false end
    holds[tag] = holds[tag] or {}
    holds[tag][src] = holds[tag][src] or {}
    holds[tag][src][account] = (holds[tag][src][account] or 0) + amount
    return true
end

function FZ.Escrow.amount(tag, src, account)
    local h = holds[tag] and holds[tag][src]
    return h and (h[account] or 0) or 0
end

--- Betrag aus der Treuhand entnehmen (geht in den Pot / an die Bank)
function FZ.Escrow.take(tag, src, account, amount)
    local h = holds[tag] and holds[tag][src]
    if not h or (h[account] or 0) < amount then return false end
    h[account] = h[account] - amount
    return true
end

--- Treuhand-Betrag eines Spielers setzen (z. B. Poker-Stack nach jeder Hand)
function FZ.Escrow.set(tag, src, account, amount)
    holds[tag] = holds[tag] or {}
    holds[tag][src] = holds[tag][src] or {}
    holds[tag][src][account] = math.max(0, math.floor(amount))
end

--- Einzelnen Spieler (oder alle) erstatten
function FZ.Escrow.refund(tag, src)
    local t = holds[tag]
    if not t then return end
    local list = src and { [src] = t[src] } or t
    for s, accs in pairs(list) do
        for acc, amt in pairs(accs or {}) do
            if amt > 0 then
                if GetPlayerName(s) then Bridge.addMoney(s, acc, amt, 'freizeit-refund')
                else print(('^3[%s] Erstattung nicht möglich (offline): %s %s %s^7'):format(RES, s, acc, amt)) end
            end
        end
        t[s] = nil
    end
    if not next(t) then holds[tag] = nil end
end

--- Treuhand ohne Rückzahlung schließen (Geld ist im Pot verteilt)
function FZ.Escrow.clear(tag, src)
    if not holds[tag] then return end
    if src then holds[tag][src] = nil else holds[tag] = nil end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for tag in pairs(holds) do FZ.Escrow.refund(tag) end
end)

---------------------------------------------------------------------
-- Datenbank & Highscores
---------------------------------------------------------------------
FZ.Highscore = {}
local hsCache = {}

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `freizeit_highscores` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `game` VARCHAR(64) NOT NULL,
            `identifier` VARCHAR(80) NOT NULL,
            `name` VARCHAR(100) NOT NULL,
            `score` INT NOT NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `game_ident` (`game`, `identifier`),
            KEY `game_score` (`game`, `score`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `freizeit_placeables` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `kind` VARCHAR(32) NOT NULL,
            `item` VARCHAR(64) NOT NULL,
            `owner` VARCHAR(80) NOT NULL,
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,
            `heading` FLOAT NOT NULL,
            `data` LONGTEXT NULL,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
    TriggerEvent(Shared.ev('server:dbReady'))
    FZ.dbReady = true
end)

--- @param lowerIsBetter boolean (Zeiten)
function FZ.Highscore.submit(game, src, score, lowerIsBetter)
    local ident, name = Bridge.getIdentifier(src), Bridge.getName(src)
    if not ident then return end
    local cmp = lowerIsBetter and '<' or '>'
    MySQL.insert.await(([[
        INSERT INTO freizeit_highscores (game, identifier, name, score) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE name = VALUES(name), score = IF(VALUES(score) %s score, VALUES(score), score)
    ]]):format(cmp), { game, ident, name, math.floor(score) })
    hsCache[game .. ':asc'], hsCache[game .. ':desc'] = nil, nil
end

function FZ.Highscore.top(game, lowerIsBetter, limit)
    local key = game .. (lowerIsBetter and ':asc' or ':desc')
    if hsCache[key] then return hsCache[key] end
    local rows = MySQL.query.await(('SELECT name, score FROM freizeit_highscores WHERE game = ? ORDER BY score %s LIMIT ?')
        :format(lowerIsBetter and 'ASC' or 'DESC'), { game, limit or 10 }) or {}
    hsCache[key] = rows
    SetTimeout(60000, function() hsCache[key] = nil end)
    return rows
end

FZ.callback('highscores', 750, function(_, game, lowerIsBetter)
    if type(game) ~= 'string' or #game > 64 then return {} end
    return FZ.Highscore.top(game, lowerIsBetter == true)
end)

---------------------------------------------------------------------
-- Aufräumen beim Einloggen (übrig gebliebene Leihwaffen nach Crash)
---------------------------------------------------------------------
FZ.on('server:playerReady', 5000, function(src)
    local weapons = {}
    if Config.EnableShootingRange then for _, w in ipairs(Config.ShootingRange.Weapons) do weapons[w.name] = true end end
    if Config.EnablePaintball then weapons[Config.Paintball.Weapon] = true end
    if Bridge.inventory == 'ox_inventory' then
        for w in pairs(weapons) do
            for _, s in pairs(exports.ox_inventory:Search(src, 'slots', w) or {}) do
                if s.metadata and s.metadata.freizeit then exports.ox_inventory:RemoveItem(src, w, 1, nil, s.slot) end
            end
        end
    end
    FZ.clearBusy(src)
end)

---------------------------------------------------------------------
-- Entwickler-Befehle
---------------------------------------------------------------------
if Config.DevCommands then
    lib.addCommand('fz_coords', { help = 'Freizeit: aktuelle Koordinaten kopieren', restricted = 'group.admin' }, function(src)
        FZ.emit(src, 'client:copyCoords')
    end)
end
