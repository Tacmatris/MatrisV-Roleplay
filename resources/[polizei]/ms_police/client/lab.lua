local cfg = Config.Lab

local function showResult(title, lines)
    lib.alertDialog({
        header = title,
        content = table.concat(lines, '  \n'),
        centered = true,
        size = 'md',
        labels = { confirm = 'Schließen' },
    })
end

local function analyse(entry)
    if not Police.progress('Probe wird ausgewertet', cfg.analyseTime, { dict = 'anim@gangops@facility@servers@bodysearch@', clip = 'player_search', flag = 1 }) then
        return
    end
    local ok, result, title = lib.callback.await('ms_police:lab:analyse', false, entry.slot)
    if not ok then return Police.notify('error', result or 'Das hat nicht geklappt.', 'Labor') end
    showResult(title, result)
end

local function openLab()
    local list = lib.callback.await('ms_police:lab:list', false)
    if not list then return Police.notify('error', 'Dafür musst du im Labor sein.', 'Labor') end
    if #list == 0 then
        return Police.notify('inform', 'Du hast weder Beweisbeutel noch Waffen dabei.', 'Labor')
    end

    local options = {}
    for i, entry in ipairs(list) do
        options[i] = {
            title = entry.label,
            description = entry.kind == 'weapon' and ('Auf Abdrücke und Ballistik prüfen%s'):format(entry.serial and (' · Nr. ' .. entry.serial) or '')
                or entry.done and 'Ausgewertet, erneut mit der Kartei abgleichen' or 'Noch nicht ausgewertet',
            icon = entry.kind == 'weapon' and 'gun' or entry.done and 'circle-check' or 'flask',
            onSelect = function() analyse(entry) end,
        }
    end
    lib.registerContext({ id = 'ms_police_lab', title = 'Kriminaltechnik', options = options })
    lib.showContext('ms_police_lab')
end

CreateThread(function()
    for i, lab in ipairs(cfg.locations) do
        exports.ox_target:addSphereZone({
            coords = lab.coords,
            radius = lab.radius,
            options = {
                {
                    name = 'ms_police_lab_' .. i,
                    icon = 'fa-solid fa-microscope',
                    label = 'Spuren auswerten',
                    distance = 2.5,
                    canInteract = function() return Police.isOfficer() end,
                    onSelect = openLab,
                },
            },
        })
    end
end)

RegisterNetEvent('ms_police:scanner:start', function()
    if not Police.progress('Fingerabdruck und DNA aufnehmen', Config.Scanner.time, { dict = 'mp_common', clip = 'givetake1_a', flag = 49 }) then
        return
    end
    local ok, result, name = lib.callback.await('ms_police:scanner:finish', false)
    if not ok then return Police.notify('error', result, 'Erkennungsdienst') end
    showResult(('Erfasst: %s'):format(name), result)
end)
