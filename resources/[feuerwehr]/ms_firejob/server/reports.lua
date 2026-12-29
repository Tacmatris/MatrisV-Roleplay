-- Einsatzberichte und Statistik. server/alarm.lua führt mit, wer an einem Einsatz beteiligt war, und meldet das Ende.
local cfg = Config.Reports
local ready = false
local KINDS = { ['F-BRAND'] = 'fire', ['F-MENSCH'] = 'fire', ['F-BMA'] = 'bma', ABC = 'hazmat', TH = 'tech' }
local PAGE = 20

local function usable() return cfg.enabled and ready end

CreateThread(function()
    if not cfg.enabled or not DB.available() then return end
    local ok = DB.run('query', [[
        CREATE TABLE IF NOT EXISTS `ms_firejob_reports` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `kind` VARCHAR(10) NOT NULL,
            `code` VARCHAR(12) NOT NULL,
            `title` VARCHAR(120) NOT NULL,
            `place` VARCHAR(60) NOT NULL DEFAULT '',
            `x` FLOAT NOT NULL,
            `y` FLOAT NOT NULL,
            `started` INT UNSIGNED NOT NULL,
            `ended` INT UNSIGNED NOT NULL,
            `arrival` INT UNSIGNED NOT NULL DEFAULT 0,
            `result` VARCHAR(160) NOT NULL DEFAULT '',
            `text` TEXT NOT NULL,
            `author` VARCHAR(80) NOT NULL DEFAULT '',
            PRIMARY KEY (`id`),
            KEY `ended` (`ended`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]]) and DB.run('query', [[
        CREATE TABLE IF NOT EXISTS `ms_firejob_report_crew` (
            `report` INT UNSIGNED NOT NULL,
            `identifier` VARCHAR(80) NOT NULL,
            `name` VARCHAR(80) NOT NULL,
            `minutes` INT UNSIGNED NOT NULL DEFAULT 0,
            `rescued` INT UNSIGNED NOT NULL DEFAULT 0,
            PRIMARY KEY (`report`, `identifier`),
            KEY `identifier` (`identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    if ok and cfg.keepDays > 0 then
        local limit = os.time() - cfg.keepDays * 86400
        DB.run('update', 'DELETE c FROM `ms_firejob_report_crew` c JOIN `ms_firejob_reports` r ON r.`id` = c.`report` WHERE r.`ended` < ?', { limit })
        DB.run('update', 'DELETE FROM `ms_firejob_reports` WHERE `ended` < ?', { limit })
    end
    ready = ok ~= nil
end)

AddEventHandler('ms_firejob:callEnded', function(call, result)
    if not usable() then return end
    local crew, now = {}, os.time()
    for identifier, c in pairs(call.crew) do
        if c.present then crew[#crew + 1] = { identifier = identifier, name = c.name, minutes = math.max(1, math.ceil((now - c.since) / 60)), rescued = c.rescued } end
    end
    if #crew == 0 then return end
    local id = DB.run('insert', 'INSERT INTO `ms_firejob_reports` (`kind`, `code`, `title`, `place`, `x`, `y`, `started`, `ended`, `arrival`, `result`, `text`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { KINDS[call.code] or 'other', call.code, call.title, call.place or '', call.coords.x, call.coords.y, call.time, now, call.arrived and math.max(1, call.arrived - call.time) or 0, result or '', '' })
    if not id then return end
    for _, c in ipairs(crew) do
        DB.run('insert', 'INSERT INTO `ms_firejob_report_crew` (`report`, `identifier`, `name`, `minutes`, `rescued`) VALUES (?, ?, ?, ?, ?)', { id, c.identifier, c.name, c.minutes, c.rescued })
    end
    TriggerEvent('ms_firejob:onReport', id, { title = call.title, code = call.code, place = call.place, started = call.time, ended = now, result = result, crew = crew })
end)

local function allowed(source)
    if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
    if not usable() then return false, 'Einsatzberichte brauchen oxmysql.' end
    return true
end

-- Darf den Text schreiben: wer dabei war und die Leitung
local function mayWrite(source, crew)
    if Bridge.isBoss(source) then return true end
    local player = Bridge.player(source)
    for _, c in ipairs(crew) do if player and c.identifier == player.identifier then return true end end
    return false
end

local function load(id)
    id = math.tointeger(tonumber(id) or 0)
    local rows = id and DB.run('query', 'SELECT * FROM `ms_firejob_reports` WHERE `id` = ?', { id })
    if not rows or not rows[1] then return nil end
    return rows[1], DB.run('query', 'SELECT `identifier`, `name`, `minutes`, `rescued` FROM `ms_firejob_report_crew` WHERE `report` = ? ORDER BY `minutes` DESC', { id }) or {}
end

-- Zeilenumbrüche bleiben, Steuerzeichen und Farbcodes nicht
local function longText(value)
    if type(value) ~= 'string' or #value > cfg.maxText then return nil end
    local lines = {}
    for line in (value:gsub('\r\n?', '\n') .. '\n'):gmatch('(.-)\n') do lines[#lines + 1] = Util.text(line, cfg.maxText) or '' end
    return Util.trim(table.concat(lines, '\n'))
end

FW.on('reports', {
    list = function(source, page)
        local ok, reason = allowed(source)
        if not ok then return false, reason end
        page = math.floor(Util.number(page, 0, 10000) or 0)
        local rows = DB.run('query', ('SELECT `id`, `kind`, `title`, `place`, `ended`, `author` FROM `ms_firejob_reports` ORDER BY `id` DESC LIMIT %d OFFSET %d'):format(PAGE + 1, page * PAGE)) or {}
        local more = rows[PAGE + 1] ~= nil
        rows[PAGE + 1] = nil
        for _, r in ipairs(rows) do r.date = os.date('%d.%m.%Y %H:%M', r.ended) end
        return true, { rows = rows, more = more }
    end,

    get = function(source, id)
        local ok, reason = allowed(source)
        if not ok then return false, reason end
        local r, crew = load(id)
        if not r then return false, 'Diesen Bericht gibt es nicht mehr.' end
        r.date, r.minutes, r.write = os.date('%d.%m.%Y %H:%M', r.started), math.max(1, math.ceil((r.ended - r.started) / 60)), mayWrite(source, crew)
        for _, c in ipairs(crew) do c.identifier = nil end
        r.crew, r.arrival = crew, r.arrival > 0 and r.arrival or nil
        return true, r
    end,

    save = function(source, id, text)
        local ok, reason = allowed(source)
        if not ok then return false, reason end
        local r, crew = load(id)
        if not r then return false, 'Diesen Bericht gibt es nicht mehr.' end
        if not mayWrite(source, crew) then return false, 'Schreiben darf nur, wer dabei war, und die Leitung.' end
        text = longText(text)
        if not text then return false, ('Der Text ist zu lang, höchstens %d Zeichen.'):format(cfg.maxText) end
        -- oxmysql meldet 0 Zeilen, wenn sich nichts geändert hat. Ein Fehler ist nur nil.
        if not DB.run('update', 'UPDATE `ms_firejob_reports` SET `text` = ?, `author` = ? WHERE `id` = ?', { text, Bridge.name(source), r.id }) then return false, 'Speichern hat nicht geklappt.' end
        return true, 'Bericht gespeichert.'
    end,

    -- days = Zeitraum, 0 = alles
    stats = function(source, days)
        local ok, reason = allowed(source)
        if not ok then return false, reason end
        days = Util.has({ 0, 7, 30 }, days) and days or 30
        local since = days > 0 and os.time() - days * 86400 or 0
        local total = DB.run('query', [[
            SELECT COUNT(*) AS `calls`, COALESCE(SUM(`kind` = 'fire'), 0) AS `fire`, COALESCE(SUM(`kind` = 'tech'), 0) AS `tech`, COALESCE(SUM(`kind` = 'hazmat'), 0) AS `hazmat`,
                COALESCE(SUM(`kind` = 'bma'), 0) AS `bma`, AVG(NULLIF(`arrival`, 0)) AS `arrival` FROM `ms_firejob_reports` WHERE `ended` >= ?
        ]], { since })
        local crew = DB.run('query', [[
            SELECT c.`identifier`, MAX(c.`name`) AS `name`, COUNT(*) AS `calls`, SUM(c.`minutes`) AS `minutes`, SUM(c.`rescued`) AS `rescued`
            FROM `ms_firejob_report_crew` c JOIN `ms_firejob_reports` r ON r.`id` = c.`report` WHERE r.`ended` >= ?
            GROUP BY c.`identifier` ORDER BY `calls` DESC, `minutes` DESC LIMIT 25
        ]], { since })
        if not total or not crew then return false, 'Die Statistik konnte nicht geladen werden.' end
        local player, t = Bridge.player(source), total[1]
        local data = { days = days, crew = {}, rescued = 0 }
        -- Summen kommen je nach Treiber als Text
        for _, key in ipairs({ 'calls', 'fire', 'tech', 'hazmat', 'bma', 'arrival' }) do data[key] = math.floor(tonumber(t[key]) or 0) end
        data.hasArrival = tonumber(t.arrival) ~= nil
        for i, c in ipairs(crew) do
            data.crew[i] = {
                name = c.name, calls = math.floor(tonumber(c.calls) or 0), minutes = math.floor(tonumber(c.minutes) or 0), rescued = math.floor(tonumber(c.rescued) or 0),
                me = player ~= nil and c.identifier == player.identifier,
            }
        end
        return true, data
    end,
})
