local KEY_CONFIRM = 191 -- Enter
local KEY_CANCEL = 194  -- Backspace
local KEY_SHIFT = 21
local KEY_UP, KEY_DOWN = 172, 173
local SCROLL_DOWN, SCROLL_UP = 14, 15

local TYPE_LABELS = { zone = 'Zone', mark = 'Markiertes Prop', prop = 'Platziertes Prop' }
local TYPE_ICONS = { zone = 'location-dot', mark = 'crosshairs', prop = 'cube' }

local busy = false
local ghost, outlined

local openMenu, openPoints

local function message(kind, text)
    lib.notify({ title = 'Kassen-Creator', description = text, type = kind })
end

---------------------------------------------------------------------
-- Zielen
---------------------------------------------------------------------

-- Strahl von der Kamera nach vorne. Gibt Treffer, Position und Entity zurück.
local function raycast()
    local from = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)
    local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
    local to = from + vector3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch)) * 15.0

    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 511, PlayerPedId(), 4)
    local _, hit, coords, _, entity = GetShapeTestResult(ray)
    return hit == true or hit == 1, coords, entity or 0
end

local function setOutline(entity)
    if outlined == entity then return end
    if outlined and DoesEntityExist(outlined) then SetEntityDrawOutline(outlined, false) end
    outlined = entity
    if entity then
        SetEntityDrawOutlineColor(46, 204, 113, 255)
        SetEntityDrawOutline(entity, true)
    end
end

local function cleanup()
    setOutline(nil)
    if ghost and DoesEntityExist(ghost) then DeleteEntity(ghost) end
    ghost = nil
    lib.hideTextUI()
end

-- Ruft onFrame jeden Frame auf, bis bestätigt (Rückgabe true) oder abgebrochen wird.
-- onFrame gibt zurück, ob gerade bestätigt werden darf.
local function aim(help, onFrame)
    lib.showTextUI(help, { position = 'left-center' })
    Wait(300) -- Enter aus dem Dialog davor nicht mitzählen

    while true do
        Wait(0)
        for _, control in ipairs({ 14, 15, 16, 17, 24, 25, 27, 37, 140, 141, 142, 257, KEY_UP, KEY_DOWN, KEY_CONFIRM, KEY_CANCEL }) do
            DisableControlAction(0, control, true)
        end

        local valid = onFrame()

        if IsDisabledControlJustPressed(0, KEY_CANCEL) then return false end
        if IsDisabledControlJustPressed(0, KEY_CONFIRM) then
            if valid then return true end
            message('error', 'Hier geht das nicht.')
        end
    end
end

local function aimAtProp()
    local target
    local ok = aim('**Prop markieren**  \n[Enter] Markiertes Prop nehmen  \n[Backspace] Abbrechen', function()
        local hit, coords, entity = raycast()
        target = hit and entity ~= 0 and GetEntityType(entity) == 3 and not SpawnedProps[entity] and entity or nil
        setOutline(target)
        if hit then
            local r, g = target and 46 or 231, target and 204 or 76
            DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, 0.05, 0.05, r, g, 60, 200, false, false, 2, false, nil, nil, false)
        end
        return target ~= nil
    end)
    if not ok then return nil end

    local coords = GetEntityCoords(target)
    local model = GetEntityArchetypeName(target)
    if not model or model == '' then model = tostring(GetEntityModel(target)) end
    return { type = 'mark', model = model, x = coords.x, y = coords.y, z = coords.z, heading = 0.0 }
end

local function aimAtZone()
    local position
    local ok = aim('**Zone setzen**  \n[Enter] Setzen  \n[Backspace] Abbrechen', function()
        local hit, coords = raycast()
        position = hit and coords or nil
        if position then
            local size = Config.ZoneRadius
            DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, size, size, size, 46, 204, 113, 90, false, false, 2, false, nil, nil, false)
        end
        return position ~= nil
    end)
    if not ok then return nil end

    return { type = 'zone', x = position.x, y = position.y, z = position.z, heading = 0.0 }
end

local function placeProp(modelName)
    local model = joaat(modelName)
    lib.requestModel(model, 10000)

    local start = GetEntityCoords(PlayerPedId())
    ghost = CreateObjectNoOffset(model, start.x, start.y, start.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityAlpha(ghost, 180, false)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)

    local minimum = GetModelDimensions(model)
    local heading = (GetEntityHeading(PlayerPedId()) + 180.0) % 360.0
    local height = 0.0

    local help = '**Prop platzieren**  \n[Mausrad] Drehen  \n[Pfeil hoch/runter] Höhe  \n[Shift] Feiner  \n[Enter] Platzieren  \n[Backspace] Abbrechen'
    local ok = aim(help, function()
        local fine = IsControlPressed(0, KEY_SHIFT)
        if IsDisabledControlJustPressed(0, SCROLL_UP) then heading = (heading + (fine and 1.0 or 7.5)) % 360.0 end
        if IsDisabledControlJustPressed(0, SCROLL_DOWN) then heading = (heading - (fine and 1.0 or 7.5)) % 360.0 end
        if IsDisabledControlPressed(0, KEY_UP) then height = height + (fine and 0.002 or 0.01) end
        if IsDisabledControlPressed(0, KEY_DOWN) then height = height - (fine and 0.002 or 0.01) end

        local hit, coords = raycast()
        if hit then
            SetEntityCoordsNoOffset(ghost, coords.x, coords.y, coords.z - minimum.z + height, false, false, false)
        end
        SetEntityHeading(ghost, heading)
        return hit
    end)
    if not ok then return nil end

    local coords = GetEntityCoords(ghost)
    return { type = 'prop', model = modelName, x = coords.x, y = coords.y, z = coords.z, heading = heading }
end

---------------------------------------------------------------------
-- Dialoge
---------------------------------------------------------------------

local function vaultFields(vault, action)
    local vaults = {}
    for key, v in pairs(Vaults) do
        vaults[#vaults + 1] = { value = key, label = ('%s (%s)'):format(v.label, v.job) }
    end
    table.sort(vaults, function(a, b) return a.label < b.label end)

    return {
        { type = 'select', label = 'Kasse', options = vaults, default = vault, required = true, searchable = true },
        {
            type = 'select',
            label = 'Funktion',
            default = action or 'both',
            required = true,
            options = {
                { value = 'both', label = ActionLabels.both },
                { value = 'deposit', label = ActionLabels.deposit },
                { value = 'withdraw', label = ActionLabels.withdraw }
            }
        }
    }
end

local function askProp()
    local options = {}
    for _, prop in ipairs(Config.CreatorProps) do
        if IsModelInCdimage(joaat(prop.model)) then
            options[#options + 1] = { value = prop.model, label = prop.label }
        end
    end

    local input = lib.inputDialog('Prop auswählen', {
        { type = 'select', label = 'Vorschläge', options = options, searchable = true, clearable = true },
        { type = 'input', label = 'Oder eigener Prop-Name', description = 'Wird statt der Auswahl benutzt', placeholder = 'prop_...' }
    })
    if not input then return nil end

    local custom = (input[2] or ''):gsub('%s', ''):lower()
    local model = custom ~= '' and custom or input[1]
    if not model then return nil end

    if not IsModelInCdimage(joaat(model)) then
        message('error', ('Das Prop "%s" gibt es nicht.'):format(model))
        return nil
    end
    return model
end

-- Führt eine Platzierung aus und speichert das Ergebnis
local function create(getPoint)
    if busy then return end
    busy = true

    -- pcall, damit nach einem Fehler nichts hängen bleibt und der Creator nicht gesperrt ist
    local ok, err = pcall(function()
        local point = getPoint()
        cleanup()
        if not point then return end

        local input = lib.inputDialog('Kasse zuweisen', vaultFields())
        if not input then return end

        point.vault, point.action = input[1], input[2]
        local saved = lib.callback.await('ms_frakkonto:createPoint', false, point)
        message(saved and 'success' or 'error', saved and 'Punkt gespeichert.' or 'Punkt konnte nicht gespeichert werden.')
    end)

    busy = false
    if not ok then
        cleanup()
        print(('^1[ms_frakkonto] %s^0'):format(err))
        message('error', 'Das hat nicht funktioniert, siehe F8.')
    end
end

---------------------------------------------------------------------
-- Menüs
---------------------------------------------------------------------

local function openPoint(id)
    local point = Points[id]
    if not point then return openPoints() end
    local vault = Vaults[point.vault]

    lib.registerContext({
        id = 'ms_frakkonto_point',
        title = ('#%s %s'):format(id, vault.label),
        menu = 'ms_frakkonto_points',
        options = {
            {
                title = 'Hin teleportieren',
                icon = 'person-walking-arrow-right',
                onSelect = function()
                    SetEntityCoords(PlayerPedId(), point.x, point.y, point.z, false, false, false, false)
                end
            },
            {
                title = 'Kasse / Funktion ändern',
                description = ActionLabels[point.action],
                icon = 'pen',
                onSelect = function()
                    local input = lib.inputDialog('Punkt ändern', vaultFields(point.vault, point.action))
                    if not input then return end
                    local ok = lib.callback.await('ms_frakkonto:editPoint', false, id, input[1], input[2])
                    message(ok and 'success' or 'error', ok and 'Punkt geändert.' or 'Punkt konnte nicht geändert werden.')
                end
            },
            {
                title = 'Löschen',
                icon = 'trash',
                iconColor = '#e74c3c',
                onSelect = function()
                    local answer = lib.alertDialog({
                        header = 'Punkt löschen?',
                        content = ('%s – %s. Das Geld in der Kasse bleibt erhalten.'):format(vault.label, ActionLabels[point.action]),
                        centered = true,
                        cancel = true
                    })
                    if answer ~= 'confirm' then return end
                    local ok = lib.callback.await('ms_frakkonto:deletePoint', false, id)
                    message(ok and 'success' or 'error', ok and 'Punkt gelöscht.' or 'Punkt konnte nicht gelöscht werden.')
                end
            }
        }
    })
    lib.showContext('ms_frakkonto_point')
end

function openPoints()
    local position = GetEntityCoords(PlayerPedId())
    local list = {}
    for id, point in pairs(Points) do
        list[#list + 1] = { id = id, point = point, distance = #(position - vector3(point.x, point.y, point.z)) }
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)

    local options = {}
    for i, entry in ipairs(list) do
        local point = entry.point
        options[i] = {
            title = ('#%s %s'):format(entry.id, Vaults[point.vault].label),
            description = ('%s · %s%s · %d m'):format(ActionLabels[point.action], TYPE_LABELS[point.type],
                point.type ~= 'zone' and (' ' .. point.model) or '', math.floor(entry.distance)),
            icon = TYPE_ICONS[point.type],
            onSelect = function() openPoint(entry.id) end
        }
    end
    if #options == 0 then options[1] = { title = 'Noch keine Punkte vorhanden', disabled = true } end

    lib.registerContext({ id = 'ms_frakkonto_points', title = 'Punkte verwalten', menu = 'ms_frakkonto_menu', options = options })
    lib.showContext('ms_frakkonto_points')
end

function openMenu()
    lib.registerContext({
        id = 'ms_frakkonto_menu',
        title = 'Kassen-Creator',
        options = {
            {
                title = 'Prop markieren',
                description = 'Ein Prop, das schon auf der Map steht, zur Kasse machen',
                icon = TYPE_ICONS.mark,
                onSelect = function() create(aimAtProp) end
            },
            {
                title = 'Prop platzieren',
                description = 'Ein neues Prop hinstellen und zur Kasse machen',
                icon = TYPE_ICONS.prop,
                onSelect = function()
                    create(function()
                        local model = askProp()
                        return model and placeProp(model)
                    end)
                end
            },
            {
                title = 'Zone setzen',
                description = 'Punkt ohne Prop, z.B. an einer Wand oder Theke',
                icon = TYPE_ICONS.zone,
                onSelect = function() create(aimAtZone) end
            },
            {
                title = 'Punkte verwalten',
                description = 'Ändern, löschen, hinteleportieren',
                icon = 'list',
                arrow = true,
                onSelect = openPoints
            }
        }
    })
    lib.showContext('ms_frakkonto_menu')
end

RegisterNetEvent('ms_frakkonto:openCreator', function()
    if busy then return message('error', 'Beende zuerst die laufende Platzierung (Enter oder Backspace).') end

    local ok, err = pcall(openMenu)
    if not ok then
        print(('^1[ms_frakkonto] %s^0'):format(err))
        TriggerEvent('chat:addMessage', { color = { 231, 76, 60 }, args = { 'Kassen-Creator', 'Fehler beim Öffnen: ' .. tostring(err) } })
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then cleanup() end
end)
