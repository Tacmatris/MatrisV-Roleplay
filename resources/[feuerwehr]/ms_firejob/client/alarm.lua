-- Alarm auf dem Handgelenk: Meldung, Blip, Einsatzliste (/einsatz)
Alarm = {}
local cfg = Config.Alarm
local blips = {}       -- [Einsatz] = Blip

local function groupLabel(group) return group == 'all' and 'Vollalarm' or cfg.groups[group] or group end

local function setBlip(call)
    if blips[call.id] then RemoveBlip(blips[call.id]) end
    local blip = AddBlipForCoord(call.x, call.y, call.z)
    SetBlipSprite(blip, cfg.blip.sprite)
    SetBlipColour(blip, cfg.blip.colour)
    SetBlipScale(blip, cfg.blip.scale)
    SetBlipFlashes(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(call.title)
    EndTextCommandSetBlipName(blip)
    blips[call.id] = blip
    SetTimeout(20000, function() if blips[call.id] == blip then SetBlipFlashes(blip, false) end end)
end

local function dropBlip(id)
    if blips[id] then RemoveBlip(blips[id]) end
    blips[id] = nil
end

RegisterNetEvent('ms_firejob:alarm', function(call, pager, clips)
    if pager then Hud.announce('pager', clips, true) end
    setBlip(call)
    local street = GetStreetNameFromHashKey((GetStreetNameAtCoord(call.x, call.y, call.z)))
    lib.notify({
        id = 'ms_firejob_call_' .. call.id, type = 'warning', icon = 'fire', duration = 12000, title = ('%s: %s'):format(groupLabel(call.group), call.title),
        description = ('%s%s  \n/einsatz für Route und Status'):format(call.text and call.text .. '  \n' or '', call.place or street),
    })
end)

RegisterNetEvent('ms_firejob:alarm:closed', function(id, text)
    dropBlip(id)
    if text then FW.notify('inform', text) end
end)

local function details(call)
    local units = {}
    for i, u in ipairs(call.units) do units[i] = { label = u.name, value = u.status } end
    local function status(value) return function() FW.request('alarm', 'status', call.id, value) end end
    local function nearestHydrants()
        local ok, list = lib.callback.await('ms_firejob:hydrants', false, 'near', vec3(call.x, call.y, call.z))
        local options = {}
        for i, h in ipairs(ok and list or {}) do
            options[i] = { title = ('%d m entfernt'):format(h.distance), description = ('%d l/min, Route setzen'):format(h.flow), icon = 'fire-hydrant', onSelect = function() SetNewWaypoint(h.x, h.y) end }
        end
        if #options == 0 then options[1] = { title = 'Kein Hydrant im Umkreis von 500 m bekannt', icon = 'droplet-slash', readOnly = true } end
        lib.registerContext({ id = 'ms_firejob_call_hydrants', title = 'Hydranten am Einsatzort', menu = 'ms_firejob_call', options = options })
        lib.showContext('ms_firejob_call_hydrants')
    end
    lib.registerContext({
        id = 'ms_firejob_call', title = call.title, menu = 'ms_firejob_calls',
        options = {
            { title = call.text or 'Keine weitere Meldung', description = ('%s, %s, Priorität %d'):format(call.code, groupLabel(call.group), call.prio), icon = 'circle-info', readOnly = true, metadata = units },
            { title = 'Route setzen', icon = 'route', onSelect = function() SetNewWaypoint(call.x, call.y) end },
            { title = 'Ich rücke aus', icon = 'truck-fast', onSelect = function() SetNewWaypoint(call.x, call.y) status('coming')() end },
            { title = 'Am Einsatzort', icon = 'location-dot', onSelect = status('there') },
            { title = 'Für mich beendet', icon = 'check', onSelect = status('done') },
            { title = 'Hydranten in der Nähe', icon = 'fire-hydrant', arrow = true, onSelect = nearestHydrants },
            { title = 'Einsatz schließen', description = 'Für alle', icon = 'xmark', onSelect = function() FW.request('alarm', 'close', call.id) end },
        },
    })
    lib.showContext('ms_firejob_call')
end

function Alarm.menu()
    if not Bridge.isFire() then return FW.notify('error', 'Das ist nur für die Feuerwehr im Dienst.') end
    local ok, calls = lib.callback.await('ms_firejob:alarm', false, 'list')
    if not ok then return end
    local me, options = GetEntityCoords(cache.ped), {}
    for i, call in ipairs(calls) do
        options[i] = {
            title = call.title, icon = 'fire', iconColor = call.prio == 1 and '#e03131' or '#f08c00', arrow = true,
            description = ('%s, %.1f km, %d unterwegs'):format(groupLabel(call.group), #(vec3(call.x, call.y, call.z) - me) / 1000, #call.units),
            onSelect = function() details(call) end,
        }
    end
    if #options == 0 then options[1] = { title = 'Keine offenen Einsätze', icon = 'mug-hot', readOnly = true } end
    local role = Bridge.role()
    for key, label in pairs(cfg.groups) do
        options[#options + 1] = {
            title = ('Zu %s wechseln'):format(label), icon = 'people-group', disabled = role.group == key,
            onSelect = function() FW.request('alarm', 'group', key) end,
        }
    end
    options[#options + 1] = { title = Hydrants.shown() and 'Hydranten ausblenden' or 'Hydranten auf der Karte', icon = 'fire-hydrant', onSelect = Hydrants.toggle }
    options[#options + 1] = { title = 'Einsatzberichte', icon = 'file-lines', arrow = true, onSelect = function() Reports.open() end }
    options[#options + 1] = { title = 'Statistik', icon = 'chart-column', arrow = true, onSelect = function() Reports.stats() end }
    lib.registerContext({ id = 'ms_firejob_calls', title = ('Einsätze, %s'):format(groupLabel(role.group)), options = options })
    lib.showContext('ms_firejob_calls')
end

RegisterNetEvent('ms_firejob:alarm:menu', Alarm.menu)
RegisterCommand('einsatz', Alarm.menu, false)
TriggerEvent('chat:addSuggestion', '/einsatz', 'Feuerwehr: offene Einsätze, Route, Status und Löschzug')

-- Dienstende: keine Einsätze mehr auf der Karte
CreateThread(function()
    while true do
        Wait(5000)
        if next(blips) and not Bridge.isFire() then
            for id in pairs(blips) do dropBlip(id) end
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    for id in pairs(blips) do dropBlip(id) end
end)
