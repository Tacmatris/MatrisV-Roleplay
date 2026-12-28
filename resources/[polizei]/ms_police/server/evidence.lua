Evidence = {}

local bag = Config.Evidence.bagItem
local names = { casing = 'Patronenhülsen', blood = 'Blutprobe', print = 'Fingerabdrücke' }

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

    if not exports.ox_inventory:RemoveItem(source, bag, 1, nil, empty.slot) then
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
    elseif kind == 'print' then
        lines[#lines + 1] = ('Von: %s'):format(data.label)
    end
    lines[#lines + 1] = ('Fundort: %s'):format(data.place)
    lines[#lines + 1] = ('Gesichert: %s von %s'):format(os.date('%d.%m.%Y %H:%M', data.collected), officer)
    return table.concat(lines, '  \n')
end
