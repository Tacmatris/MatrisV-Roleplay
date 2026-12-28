-- Beweise und Fälle für das MDT im Tablet (matrisv_tablet, server/modules/evidence.lua).
-- Nur Server-Exports. Wer sie aufruft, prüft vorher, ob der Spieler Polizist ist.
local COLUMNS = [[
    SELECT e.`id`, e.`type`, e.`data`, e.`officer`, e.`result`, l.`case_id`, c.`title` AS `case_title`
    FROM `ms_police_evidence` e
    LEFT JOIN `ms_police_case_evidence` l ON l.`evidence_id` = e.`id`
    LEFT JOIN `ms_police_cases` c ON c.`id` = l.`case_id`
]]

local function caseNumber(id)
    return ('F-%04d'):format(id)
end

local function like(text)
    return '%' .. text:gsub('[%%_\\]', '\\%0') .. '%'
end

-- Kurzfassung für Listen, ohne Identifier
local function summary(row, data)
    data = data or json.decode(row.data)
    local label = data.label
    if row.type == 'casing' or row.type == 'bullet' then
        label = ('%d × %s%s'):format(data.count, data.ammo, data.label and ', ' .. data.label or '')
    elseif data.text then
        label = data.text
    end
    return {
        id = row.id, no = Evidence.number(row.id), kind = row.type, title = Evidence.names[row.type] or 'Beweis', label = label,
        place = data.place, officer = row.officer, date = data.collected * 1000, done = row.result ~= nil,
        case = row.case_id and { id = row.case_id, no = caseNumber(row.case_id), title = row.case_title } or nil,
    }
end

local function list(where, params)
    Police.waitReady()
    local out = {}
    for i, row in ipairs(MySQL.query.await(('%s WHERE %s ORDER BY e.`id` DESC LIMIT 100'):format(COLUMNS, where), params) or {}) do
        out[i] = summary(row)
    end
    return out
end

-- Suche nach Nummer, Ort, Kennzeichen, Beamtem oder Code
exports('EvidenceList', function(query)
    query = Util.trim(query)
    if query == '' then return list('1 = 1', {}) end
    local number = tonumber(query:match('^[bB]?%-?0*(%d+)$'))
    local text = like(query:lower())
    return list([[(e.`id` = ? OR LOWER(e.`officer`) LIKE ? OR LOWER(e.`result`) LIKE ?
        OR LOWER(JSON_UNQUOTE(JSON_EXTRACT(e.`data`, '$.place'))) LIKE ? OR LOWER(JSON_UNQUOTE(JSON_EXTRACT(e.`data`, '$.label'))) LIKE ?)]],
        { number or 0, text, text, text, text })
end)

-- Ein Beweis mit Laborbericht und Treffern. persons enthält Identifier und bleibt auf dem Server.
exports('EvidenceGet', function(id)
    Police.waitReady()
    local row = MySQL.single.await(COLUMNS .. ' WHERE e.`id` = ?', { id })
    if not row then return nil end
    local data = json.decode(row.data)
    local out = summary(row, data)
    out.lines, out.hits, out.persons = {}, {}, {}
    if not out.done then return out end

    local seen, ids = {}, {}
    for i, line in ipairs(Evidence.report(row.id, row.type, data)) do
        out.lines[i] = line:gsub(' %(auch in [^)]*%)', '')
        for hit in line:gmatch('B%-0*(%d+)') do
            if not seen[hit] then
                seen[hit] = true
                ids[#ids + 1] = tonumber(hit)
            end
        end
    end
    if #ids > 0 then out.hits = list('e.`id` IN (?)', { ids }) end

    local people = data.person and { data.person } or {}
    for _, entry in ipairs(data.prints or {}) do people[#people + 1] = entry.id end
    for identifier, name in pairs(Evidence.known(people)) do
        out.persons[#out.persons + 1] = { identifier = identifier, name = name }
    end
    return out
end)

-- Alle Beweise zu einer Person. nil, solange sie nicht mit dem Scanner erfasst wurde.
exports('PersonEvidence', function(identifier)
    Police.waitReady()
    if not Evidence.known({ identifier })[identifier] then return nil end
    return list([[(e.`result` LIKE ? OR e.`result` LIKE ? OR (e.`type` IN ('gsr', 'alcohol') AND e.`data` LIKE ?))]],
        { like(Police.code('FP', identifier)), like(Police.code('DNA', identifier)), like(('"person":"%s"'):format(identifier)) })
end)

-- ---------------------------------------------------------------------------
-- Fälle
-- ---------------------------------------------------------------------------
local function case(row)
    return {
        id = row.id, no = caseNumber(row.id), title = row.title, note = row.note, officer = row.officer,
        closed = row.closed == 1 or row.closed == true, date = row.created_at, count = row.count,
    }
end

exports('CaseList', function()
    Police.waitReady()
    local out = {}
    for i, row in ipairs(MySQL.query.await([[
        SELECT c.*, (SELECT COUNT(*) FROM `ms_police_case_evidence` l WHERE l.`case_id` = c.`id`) AS `count`
        FROM `ms_police_cases` c ORDER BY c.`closed`, c.`id` DESC LIMIT 100
    ]]) or {}) do out[i] = case(row) end
    return out
end)

local function getCase(id)
    Police.waitReady()
    local row = MySQL.single.await('SELECT * FROM `ms_police_cases` WHERE `id` = ?', { id })
    if not row then return nil end
    local out = case(row)
    out.evidence = list('l.`case_id` = ?', { id })
    return out
end
exports('CaseGet', getCase)

-- Ohne id entsteht ein neuer Fall. Gibt die Nummer des Falls zurück.
exports('CaseSave', function(id, title, note, closed, officer)
    Police.waitReady()
    if not id then
        return MySQL.insert.await('INSERT INTO `ms_police_cases` (`title`, `note`, `officer`) VALUES (?, ?, ?)', { title, note, officer })
    end
    MySQL.update.await('UPDATE `ms_police_cases` SET `title` = ?, `note` = ?, `closed` = ? WHERE `id` = ?', { title, note, closed and 1 or 0, id })
    return id
end)

-- Beweis einem Fall zuordnen, ohne caseId wieder herausnehmen
exports('CaseAssign', function(evidenceId, caseId)
    Police.waitReady()
    if not caseId then
        MySQL.update.await('DELETE FROM `ms_police_case_evidence` WHERE `evidence_id` = ?', { evidenceId })
        return true
    end
    if not MySQL.scalar.await('SELECT 1 FROM `ms_police_cases` WHERE `id` = ?', { caseId })
        or not MySQL.scalar.await('SELECT 1 FROM `ms_police_evidence` WHERE `id` = ?', { evidenceId }) then return false end
    MySQL.prepare.await('INSERT INTO `ms_police_case_evidence` (`evidence_id`, `case_id`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `case_id` = VALUES(`case_id`)',
        { evidenceId, caseId })
    return true
end)
