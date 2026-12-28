Evidence = {}

local bag = Config.Evidence.bagItem
local names = {
    casing = 'Patronenhülsen', bullet = 'Projektile', blood = 'Blutprobe', print = 'Fingerabdrücke',
    shoe = 'Schuhabdruck', tyre = 'Reifenspur',
}

function Evidence.number(id)
    return ('B-%05d'):format(id)
end

-- Erst Beutel ohne Inhalt suchen: Volle Beutel sind dasselbe Item und dürfen nicht verbraucht werden
local function emptyBag(source)
    local slots = exports.ox_inventory:Search(source, 'slots', bag)
    for _, slot in pairs(type(slots) == 'table' and slots or {}) do
        if not (slot.metadata and slot.metadata.evidence) then return slot end
    end
end

lib.callback.register('ms_police:evidence:scan', function(source)
    if not Traces.canSee(source) then return false end
    return Traces.visible(source)
end)

lib.callback.register('ms_police:evidence:canCollect', function(source)
    if not Traces.canSee(source) then return false, 'Dafür brauchst du die Taschenlampe in der Hand.' end
    if not emptyBag(source) then return false, 'Du hast keinen leeren Beweismittelbeutel dabei.' end
    return true
end)

lib.callback.register('ms_police:evidence:collect', function(source, id, street)
    local officer = Police.officer(source)
    if not officer or not Traces.canSee(source) or not Police.throttle(source, 'collect', 1000) then
        return false, 'Das geht gerade nicht.'
    end
    local empty = emptyBag(source)
    if not empty then return false, 'Du hast keinen leeren Beweismittelbeutel dabei.' end

    local found, putBack = Traces.take(source, id)
    if not found then return false, 'Diese Spur ist nicht mehr da.' end
    if not Police.near(source, found.coords, found.reach or Config.Evidence.collectDistance + 2.0) then
        putBack()
        return false, 'Du bist zu weit weg.'
    end

    empty = emptyBag(source) -- noch einmal, das Inventar kann sich inzwischen geändert haben
    if not empty or not exports.ox_inventory:RemoveItem(source, bag, 1, nil, empty.slot) then
        putBack()
        return false, 'Du hast keinen leeren Beweismittelbeutel dabei.'
    end

    local name = officer.getName()
    found.data.place = type(street) == 'string' and street:sub(1, 80) or 'Unbekannt'
    found.data.collected = os.time()

    local ok, rowId = pcall(MySQL.insert.await,
        'INSERT INTO `ms_police_evidence` (`type`, `data`, `officer`) VALUES (?, ?, ?)',
        { found.type, json.encode(found.data), name })
    local added = ok and rowId and exports.ox_inventory:AddItem(source, bag, 1, {
        evidence = rowId,
        label = ('%s %s'):format(Evidence.number(rowId), names[found.type]),
        description = Evidence.describe(found.type, found.data, name),
    })

    if not added then
        putBack()
        exports.ox_inventory:AddItem(source, bag, 1)
        if ok and rowId then MySQL.update('DELETE FROM `ms_police_evidence` WHERE `id` = ?', { rowId }) end
        return false, ok and 'Du hast keinen Platz für den Beutel.' or 'Die Spur konnte nicht erfasst werden.'
    end

    return true, ('%s: %s gesichert.'):format(Evidence.number(rowId), names[found.type])
end)

-- Beschriftung des Beutels. Keine Namen, die liefert erst das Labor.
function Evidence.describe(kind, data, officer)
    local lines = {}
    if kind == 'casing' then
        lines[#lines + 1] = ('Hülsen: %d × %s'):format(data.count, data.ammo)
    elseif kind == 'bullet' then
        lines[#lines + 1] = ('Projektile: %d × %s'):format(data.count, data.ammo)
        if data.label then lines[#lines + 1] = ('Aus: %s'):format(data.label) end
    elseif kind == 'print' then
        lines[#lines + 1] = ('Von: %s'):format(data.label)
    end
    lines[#lines + 1] = ('Fundort: %s'):format(data.place)
    lines[#lines + 1] = ('Gesichert: %s von %s'):format(os.date('%d.%m.%Y %H:%M', data.collected), officer)
    return table.concat(lines, '  \n')
end

-- [Identifier] = Name, nur erkennungsdienstlich erfasste Personen
function Evidence.known(ids)
    local known = {}
    if #ids == 0 then return known end
    local rows = MySQL.query.await('SELECT `identifier`, `name` FROM `ms_police_persons` WHERE `identifier` IN (?)', { ids }) or {}
    for _, row in ipairs(rows) do known[row.identifier] = row.name end
    return known
end

-- Andere, bereits ausgewertete Beweise mit demselben Code
function Evidence.matches(code, exceptId)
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
    local hits = Evidence.matches(code, exceptId)
    return hits and ('%s (auch in %s)'):format(line, hits) or line
end

function Evidence.printLines(prints, exceptId)
    local ids, lines = {}, {}
    for i, entry in ipairs(prints or {}) do ids[i] = entry.id end
    local known = Evidence.known(ids)
    for i, id in ipairs(ids) do lines[i] = personLine('FP', id, known, exceptId) end
    if #lines == 0 then lines[1] = 'Keine verwertbaren Fingerabdrücke' end
    return lines
end

function Evidence.ballisticLine(trace, exceptId)
    local code = Police.code('BAL', trace)
    local hits = Evidence.matches(code, exceptId)
    return hits and ('Ballistik %s (auch in %s)'):format(code, hits) or ('Ballistik %s'):format(code)
end

local WHEELS = {
    [0] = 'Sportreifen', 'Muscle-Car-Reifen', 'Lowrider-Reifen', 'SUV-Reifen', 'Geländereifen', 'Tuning-Reifen', 'Motorradreifen',
    'Luxusreifen', 'Sonderanfertigung', 'Sonderanfertigung', 'Rennreifen', 'Straßenreifen', 'Rennstreckenreifen',
}
local CLASSES = {
    [0] = 'Kleinwagen', 'Limousine', 'SUV', 'Coupé', 'Muscle Car', 'Sportklassiker', 'Sportwagen', 'Supersportwagen', 'Motorrad',
    'Geländewagen', 'Industriefahrzeug', 'Nutzfahrzeug', 'Van', 'Fahrrad', [17] = 'Dienstfahrzeug', [18] = 'Einsatzfahrzeug',
    [19] = 'Militärfahrzeug', [20] = 'Lkw', [22] = 'Rennwagen',
}

local function withMatches(prefix, value, exceptId)
    local code = Police.code(prefix, value)
    local hits = Evidence.matches(code, exceptId)
    return hits and ('%s (auch in %s)'):format(code, hits) or code
end

-- shoe = 'male:24:3'
function Evidence.shoeLines(shoe, exceptId)
    local sex, drawable, texture = shoe:match('^(.-):(%-?%d+):(%-?%d+)$')
    local names = Config.Tracks.shoeNames[sex]
    local name = names and names[tonumber(drawable)]
    return {
        ('Sohle %s'):format(withMatches('SP', shoe, exceptId)),
        ('Schuh: %s, %s'):format(name or ('Modell %s, Farbe %s'):format(drawable, texture),
            sex == 'male' and 'Herren' or sex == 'female' and 'Damen' or 'Sondergröße'),
    }
end

-- tyre = 'Felgenart:Felge:Fahrzeugklasse:Modell'
function Evidence.tyreLines(tyre, exceptId)
    local wheel, profile, class = tyre:match('^(%-?%d+):(%-?%d+):(%-?%d+)')
    return {
        ('Profil %s'):format(withMatches('RP', tyre, exceptId)),
        ('Reifentyp: %s, %s'):format(WHEELS[tonumber(wheel)] or 'unbekannt', profile == '-1' and 'Serienfelge' or ('Zubehörfelge Nr. %s'):format(profile)),
        ('Fahrzeugklasse: %s'):format(CLASSES[tonumber(class)] or 'unbekannt'),
    }
end

-- Laborbericht zu einem Eintrag aus ms_police_evidence. Immer frisch, damit neue Treffer und Namen erscheinen.
function Evidence.report(id, kind, data)
    local lines = {}
    if kind == 'blood' then
        lines[1] = personLine('DNA', data.person, Evidence.known({ data.person }), id)
    elseif kind == 'print' then
        lines = Evidence.printLines(data.prints, id)
        if data.weapon then lines[#lines + 1] = Evidence.ballisticLine(data.weapon, id) end
    elseif kind == 'shoe' then
        lines = Evidence.shoeLines(data.shoe, id)
    elseif kind == 'tyre' then
        lines = Evidence.tyreLines(data.tyre, id)
    else
        lines[1] = Evidence.ballisticLine(data.weapon, id)
        if kind == 'bullet' then
            lines[2] = ('Kaliber: %s'):format(data.ammo)
        elseif Config.Lab.showRegistration and data.serial then
            lines[2] = ('Registrierte Waffe: Nr. %s, %s'):format(data.serial, type(data.registered) == 'string' and data.registered or 'ohne Halter')
        else
            lines[2] = 'Waffe nicht registriert'
        end
    end
    lines[#lines + 1] = ('Spur entstanden: ca. %s Uhr'):format(os.date('%d.%m. %H:%M', data.time - data.time % 900))
    return lines
end
