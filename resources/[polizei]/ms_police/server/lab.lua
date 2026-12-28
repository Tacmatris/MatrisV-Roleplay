local bag = Config.Evidence.bagItem

local function atLab(source)
    if not Police.officer(source) then return false end
    for _, lab in ipairs(Config.Lab.locations) do
        if Police.near(source, lab.coords, lab.radius + 3.0) then return true end
    end
    return false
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
        local lines = Evidence.printLines(Traces.weaponPrints(metadata.trace))
        local item = exports.ox_inventory:Items(slot.name)
        if item and item.ammoname then table.insert(lines, 1, Evidence.ballisticLine(metadata.trace)) end
        return true, lines, metadata.label or slot.label
    end

    if not slot or slot.name ~= bag or not metadata.evidence then return false, 'Dieses Beweisstück ist nicht mehr da.' end
    local row = MySQL.single.await('SELECT `type`, `data`, `officer` FROM `ms_police_evidence` WHERE `id` = ?', { metadata.evidence })
    if not row then return false, 'Zu diesem Beutel gibt es keine Akte.' end

    local data = json.decode(row.data)
    local lines = Evidence.report(metadata.evidence, row.type, data)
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

ESX.RegisterUsableItem(cfg.item, function(source)
    if not Police.officer(source) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
    local id = Police.nearest(source, cfg.distance)
    if not id then return Police.notify(source, 'error', 'Es steht niemand nah genug bei dir.') end
    Police.notify(id, 'inform', 'Ein Beamter nimmt deine Fingerabdrücke und eine Speichelprobe.')
    Police.action(source, { label = 'Fingerabdruck und DNA aufnehmen', time = cfg.time, anim = 'hand', finish = function()
        local officer, target = Police.officer(source), ESX.GetPlayerFromId(id)
        local coords = target and Police.coords(id)
        if not officer or not coords or not Police.near(source, coords, cfg.distance + 1.0) then
            return false, 'Die Person ist nicht mehr bei dir.'
        end

        local identifier, name = target.identifier, target.getName()
        MySQL.prepare.await(
            'INSERT INTO `ms_police_persons` (`identifier`, `name`, `officer`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `name` = VALUES(`name`), `officer` = VALUES(`officer`)',
            { identifier, name, officer.getName() })

        local lines = {}
        for i, prefix in ipairs({ 'FP', 'DNA' }) do
            local code = Police.code(prefix, identifier)
            local hits = Evidence.matches(code)
            lines[i] = hits and ('%s: Treffer in %s'):format(code, hits) or ('%s: keine offenen Spuren'):format(code)
        end
        local shoes = Traces.shoes(id)
        if shoes then
            local code = Police.code('SP', shoes)
            local hits = Evidence.matches(code)
            lines[#lines + 1] = hits and ('Schuhe %s: gleiche Sohle in %s'):format(code, hits) or ('Schuhe %s: keine offenen Spuren'):format(code)
        end
        return true, lines, ('Erfasst: %s'):format(name)
    end })
end)
