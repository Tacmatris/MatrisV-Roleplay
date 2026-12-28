local bag = Config.Evidence.bagItem

local function atLab(source)
    if not Police.officer(source) then return false end
    for _, lab in ipairs(Config.Lab.locations) do
        if Police.near(source, lab.coords, lab.radius + 3.0) then return true end
    end
    return false
end

-- [Identifier] = Name, nur erkennungsdienstlich erfasste Personen
local function knownPersons(ids)
    local known = {}
    if #ids == 0 then return known end
    local rows = MySQL.query.await('SELECT `identifier`, `name` FROM `ms_police_persons` WHERE `identifier` IN (?)', { ids }) or {}
    for _, row in ipairs(rows) do known[row.identifier] = row.name end
    return known
end

-- Andere, bereits ausgewertete Beweise mit demselben Code
local function matches(code, exceptId)
    local rows = MySQL.query.await(
        'SELECT `id` FROM `ms_police_evidence` WHERE `result` LIKE ? AND `id` <> ? ORDER BY `id` DESC LIMIT 5',
        { '%' .. code .. '%', exceptId or 0 }) or {}
    local list = {}
    for i, row in ipairs(rows) do list[i] = Evidence.number(row.id) end
    return #list > 0 and table.concat(list, ', ') or nil
end

local function personLine(prefix, id, known, exceptId)
    local code = Police.code(prefix, id)
    local line = ('%s: %s'):format(code, known[id] or 'nicht in der Kartei')
    local hits = matches(code, exceptId)
    return hits and ('%s (auch in %s)'):format(line, hits) or line
end

local function printLines(prints, exceptId)
    local ids, lines = {}, {}
    for i, entry in ipairs(prints or {}) do ids[i] = entry.id end
    local known = knownPersons(ids)
    for i, id in ipairs(ids) do lines[i] = personLine('FP', id, known, exceptId) end
    if #lines == 0 then lines[1] = 'Keine verwertbaren Fingerabdrücke' end
    return lines
end

local function ballisticLine(trace, exceptId)
    local code = Police.code('BAL', trace)
    local hits = matches(code, exceptId)
    return hits and ('Ballistik %s (auch in %s)'):format(code, hits) or ('Ballistik %s'):format(code)
end

lib.callback.register('ms_police:lab:list', function(source)
    if not atLab(source) then return false end
    local list = {}
    for _, slot in pairs(exports.ox_inventory:GetInventoryItems(source) or {}) do
        local metadata = slot.metadata or {}
        if slot.name == bag and metadata.evidence then
            list[#list + 1] = { slot = slot.slot, kind = 'bag', label = metadata.label, done = metadata.analysed == true }
        elseif tostring(slot.name):sub(1, 7) == 'WEAPON_' and metadata.trace then
            list[#list + 1] = { slot = slot.slot, kind = 'weapon', label = metadata.label or slot.label, serial = metadata.serial }
        end
    end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    return list
end)

lib.callback.register('ms_police:lab:analyse', function(source, slotId)
    if not atLab(source) then return false, 'Dafür musst du im Labor sein.' end
    if not Police.throttle(source, 'lab', 1000) then return false, 'Einen Moment bitte.' end
    local slot = exports.ox_inventory:GetSlot(source, slotId)
    local metadata = slot and slot.metadata or {}

    if slot and tostring(slot.name):sub(1, 7) == 'WEAPON_' and metadata.trace then
        local lines = printLines(Traces.weaponPrints(metadata.trace))
        local item = exports.ox_inventory:Items(slot.name)
        if item and item.ammoname then table.insert(lines, 1, ballisticLine(metadata.trace)) end
        return true, lines, metadata.label or slot.label
    end

    if not slot or slot.name ~= bag or not metadata.evidence then return false, 'Dieses Beweisstück ist nicht mehr da.' end
    local row = MySQL.single.await('SELECT `type`, `data`, `officer` FROM `ms_police_evidence` WHERE `id` = ?', { metadata.evidence })
    if not row then return false, 'Zu diesem Beutel gibt es keine Akte.' end

    local data, lines = json.decode(row.data), {}
    if row.type == 'blood' then
        lines[1] = personLine('DNA', data.person, knownPersons({ data.person }), metadata.evidence)
    elseif row.type == 'print' then
        lines = printLines(data.prints, metadata.evidence)
        if data.weapon then lines[#lines + 1] = ballisticLine(data.weapon, metadata.evidence) end
    else
        lines[1] = ballisticLine(data.weapon, metadata.evidence)
        if Config.Lab.showRegistration and data.serial then
            lines[2] = ('Registrierte Waffe: Nr. %s, %s'):format(data.serial, type(data.registered) == 'string' and data.registered or 'ohne Halter')
        else
            lines[2] = 'Waffe nicht registriert'
        end
    end
    lines[#lines + 1] = ('Spur entstanden: ca. %s Uhr'):format(os.date('%d.%m. %H:%M', data.time - data.time % 900))

    local result = table.concat(lines, '\n')
    MySQL.update.await('UPDATE `ms_police_evidence` SET `result` = ? WHERE `id` = ?', { result, metadata.evidence })

    -- Der Beutel kann während der Abfragen verschoben worden sein
    local current = exports.ox_inventory:GetSlot(source, slotId)
    if current and current.name == bag and current.metadata and current.metadata.evidence == metadata.evidence then
        local updated = current.metadata
        updated.analysed = true
        updated.description = ('%s  \n%s'):format(Evidence.describe(row.type, data, row.officer), table.concat(lines, '  \n'))
        exports.ox_inventory:SetMetadata(source, slotId, updated)
    end
    return true, lines, metadata.label
end)

-- ---------------------------------------------------------------------------
-- Erkennungsdienst: Scanner-Item an der nächsten Person
-- ---------------------------------------------------------------------------
local cfg = Config.Scanner
local pending = {}

local function nearest(source)
    local coords = Police.coords(source)
    local bucket, best, bestDistance = GetPlayerRoutingBucket(source), nil, cfg.distance
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local other = id ~= source and GetPlayerRoutingBucket(id) == bucket and Police.coords(id)
        local distance = coords and other and #(coords - other)
        if distance and distance <= bestDistance then best, bestDistance = id, distance end
    end
    return best
end

ESX.RegisterUsableItem(cfg.item, function(source)
    if not Police.officer(source) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
    local target = nearest(source)
    if not target then return Police.notify(source, 'error', 'Es steht niemand nah genug bei dir.') end
    pending[source] = { target = target, time = GetGameTimer() }
    Police.notify(target, 'inform', 'Ein Beamter nimmt deine Fingerabdrücke und eine Speichelprobe.')
    TriggerClientEvent('ms_police:scanner:start', source)
end)

lib.callback.register('ms_police:scanner:finish', function(source)
    local job = pending[source]
    pending[source] = nil
    local officer = Police.officer(source)
    if not job or not officer or GetGameTimer() - job.time < cfg.time - 500 then return false, 'Abgebrochen.' end

    local target = ESX.GetPlayerFromId(job.target)
    local coords = target and Police.coords(job.target)
    if not coords or not Police.near(source, coords, cfg.distance + 1.0) then return false, 'Die Person ist nicht mehr bei dir.' end

    local id, name = target.identifier, target.getName()
    MySQL.prepare.await(
        'INSERT INTO `ms_police_persons` (`identifier`, `name`, `officer`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `name` = VALUES(`name`), `officer` = VALUES(`officer`)',
        { id, name, officer.getName() })

    local lines = {}
    for i, prefix in ipairs({ 'FP', 'DNA' }) do
        local code = Police.code(prefix, id)
        local hits = matches(code)
        lines[i] = hits and ('%s: Treffer in %s'):format(code, hits) or ('%s: keine offenen Spuren'):format(code)
    end
    return true, lines, name
end)

AddEventHandler('playerDropped', function()
    pending[source] = nil
end)
