-- Atemschutzüberwachung: Tafel, Totmannwarner am eigenen Gerät und Alarme der anderen
local cfg, pass = Config.PA.monitor, Config.PA.pass
local rows             -- Zeilen der Tafel, nil = ausgeblendet
local stage            -- eigener Warner: nil | 'pre' | 'alarm'
local alarms = {}      -- [server id] = { blip, name }, für alle Feuerwehrleute im Dienst
local heard = {}       -- [server id] = true, heulende Geräte in der Nähe

-- ---------------------------------------------------------------------------
-- Tafel
-- ---------------------------------------------------------------------------
local function person(id)
    for _, r in ipairs(rows or {}) do if r.id == id then return r end end
end

RegisterNetEvent('ms_firejob:pa:board', function(new)
    -- Wer neu in den roten Bereich kommt, meldet sich mit einem Ton
    if rows and new then
        for _, r in ipairs(new) do
            local old = person(r.id)
            if old and old.state ~= r.state and (r.state == 'low' or r.state == 'empty' or r.state == 'lost') then Hud.sound('board') break end
        end
    end
    rows = new
    SendNUIMessage({ type = 'board', rows = new, full = Config.PA.fullBar })
end)

local STATE = { alarm = 'NOTFALL', pre = 'bewegt sich nicht', empty = 'Flasche leer', low = 'Rückzug nötig', lost = 'kein Funk', ok = 'in Ordnung' }
local openMenu
local lastTruck        -- Fahrzeug, an dem die Tafel zuletzt geöffnet wurde

local function personMenu(id)
    local r = person(id)
    if not r then return openMenu() end
    local options = {
        { title = 'Rückzug befehlen', icon = 'person-walking-arrow-loop-left', iconColor = '#e03131', onSelect = function() FW.request('monitor', 'withdraw', id) end },
    }
    for _, team in ipairs(cfg.teams) do
        options[#options + 1] = { title = team, icon = r.team == team and 'square-check' or 'square', description = r.team == team and 'Nochmal wählen zum Austragen' or nil, onSelect = function()
            local value = nil
            if r.team ~= team then value = team end
            FW.request('monitor', 'team', id, value)
            openMenu()
        end }
    end
    lib.registerContext({ id = 'ms_firejob_board_person', title = r.name, menu = 'ms_firejob_board', options = options })
    lib.showContext('ms_firejob_board_person')
end

-- truckNet nur, wenn die Tafel am Fahrzeug geöffnet wird
function openMenu(truckNet)
    local ok, result = lib.callback.await('ms_firejob:monitor', false, 'open', truckNet or lastTruck)
    if not ok then
        if type(result) == 'string' then FW.notify('error', result) end
        return
    end
    lastTruck = truckNet or lastTruck
    local options = {}
    for _, r in ipairs(result) do
        options[#options + 1] = {
            title = r.name, icon = 'lungs', iconColor = r.state == 'ok' and '#58c27d' or '#e03131', arrow = true,
            description = ('%s%d bar, noch etwa %d min, %s'):format(r.team and r.team .. ', ' or '', r.bar, r.left, STATE[r.state]), onSelect = function() personMenu(r.id) end,
        }
    end
    if #options == 0 then options[1] = { title = 'Niemand unter Atemschutz', icon = 'mug-hot', readOnly = true } end
    options[#options + 1] = { title = 'Alle zurückziehen', icon = 'bullhorn', disabled = #result == 0, onSelect = function() FW.request('monitor', 'withdraw', 'all') end }
    options[#options + 1] = { title = 'Tafel ausblenden', icon = 'eye-slash', onSelect = function() FW.request('monitor', 'close') end }
    lib.registerContext({ id = 'ms_firejob_board', title = 'Atemschutzüberwachung', options = options })
    lib.showContext('ms_firejob_board')
end

RegisterNetEvent('ms_firejob:pa:menu', function()
    Inv.close()
    openMenu()
end)

Monitor = {}
function Monitor.addModels(models)
    exports.ox_target:addModel(models, {
        {
            name = 'ms_firejob:board', label = 'Atemschutzüberwachung', icon = 'fa-solid fa-lungs', distance = 3.0,
            canInteract = function(entity) return Bridge.isFire() and not cache.vehicle and Water.config(entity) ~= nil end,
            onSelect = function(data) openMenu(NetworkGetNetworkIdFromEntity(data.entity)) end,
        },
    })
end
local models = {}
for model in pairs(Config.Vehicles) do models[#models + 1] = model end
Monitor.addModels(models)

-- ---------------------------------------------------------------------------
-- Eigener Totmannwarner
-- ---------------------------------------------------------------------------
local key = lib.addKeybind({
    name = 'ms_firejob_pass', description = 'Feuerwehr: Totmannwarner quittieren', defaultKey = pass.key,
    onPressed = function()
        if stage then FW.request('monitor', 'ack') end
    end,
})

RegisterNetEvent('ms_firejob:pa:stage', function(new)
    stage = new
    Hud.loop('prealarm', new == 'pre' and 0.4 or 0.0)
    if new == 'pre' then
        FW.hint('pass', ('**Totmannwarner**  \nBewegen oder [%s] drücken, sonst geht der Alarm los'):format(key:getCurrentKey()))
    elseif new == 'alarm' then
        FW.hint('pass', ('**Mayday läuft**  \n[%s] Alarm abstellen'):format(key:getCurrentKey()))
    else
        FW.hint('pass', nil)
    end
end)

RegisterCommand('mayday', function() FW.request('monitor', 'mayday') end, false)
TriggerEvent('chat:addSuggestion', '/mayday', 'Feuerwehr: Notfallknopf am Atemschutzgerät')

-- ---------------------------------------------------------------------------
-- Alarme der anderen
-- ---------------------------------------------------------------------------
local function drop(id)
    if alarms[id] then RemoveBlip(alarms[id].blip) end
    alarms[id] = nil
end

RegisterNetEvent('ms_firejob:pa:alarm', function(id, d)
    drop(id)
    local blip = AddBlipForCoord(d.x, d.y, d.z)
    SetBlipSprite(blip, 153)
    SetBlipColour(blip, 1)
    SetBlipScale(blip, 1.3)
    SetBlipFlashes(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(('Mayday: %s'):format(d.name))
    EndTextCommandSetBlipName(blip)
    alarms[id] = { blip = blip, name = d.name }
    Hud.sound('mayday')
    lib.notify({
        id = 'ms_firejob_mayday_' .. id, type = 'error', icon = 'triangle-exclamation', duration = 15000, title = 'MAYDAY MAYDAY MAYDAY',
        description = ('%s%s  \n%s, %d m entfernt'):format(d.name, d.team and ', ' .. d.team or '', d.text, math.floor(#(vec3(d.x, d.y, d.z) - GetEntityCoords(cache.ped)))),
    })
end)

RegisterNetEvent('ms_firejob:pa:alarm:at', function(id, x, y, z)
    if alarms[id] then SetBlipCoords(alarms[id].blip, x, y, z) end
end)

RegisterNetEvent('ms_firejob:pa:alarm:end', function(id, text)
    if alarms[id] and text then FW.notify('success', text, 'Mayday beendet') end
    drop(id)
end)

-- Heulendes Gerät: hört und sieht jeder in der Nähe, auch wer nicht zur Feuerwehr gehört
Stream.on('pass', {
    enter = function(id) heard[id] = true end,
    leave = function(id) heard[id] = nil end,
})

exports.ox_target:addGlobalPlayer({
    {
        name = 'ms_firejob:pass:reset', label = 'Totmannwarner abstellen', icon = 'fa-solid fa-bell-slash', distance = 2.5,
        canInteract = function(entity) return Bridge.isFire() and heard[GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))] == true end,
        onSelect = function(data) FW.request('monitor', 'reset', GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))) end,
    },
})

CreateThread(function()
    while true do
        local volume, flash = 0.0, {}
        local me = GetEntityCoords(cache.ped)
        for id in pairs(heard) do
            local player = GetPlayerFromServerId(id)
            local ped = player ~= -1 and GetPlayerPed(player) or 0
            if ped ~= 0 then
                local d = #(GetEntityCoords(ped) - me)
                volume = math.max(volume, Util.round(Util.clamp(1.0 - d / pass.radius, 0.0, 1.0) * 0.7, 2))
                if d < 60.0 then flash[#flash + 1] = ped end
            end
        end
        Hud.loop('pass', volume)
        local stop = GetGameTimer() + 400
        while #flash > 0 and GetGameTimer() < stop do
            if GetGameTimer() % 600 < 150 then
                for _, ped in ipairs(flash) do
                    local c = GetEntityCoords(ped)
                    DrawLightWithRange(c.x, c.y, c.z + 0.5, 255, 40, 30, 6.0, 5.0)
                end
            end
            Wait(0)
        end
        if #flash == 0 then Wait(next(heard) and 400 or 1000) end
    end
end)

-- Dienstende: keine fremden Alarme mehr auf der Karte
CreateThread(function()
    while true do
        Wait(5000)
        if next(alarms) and not Bridge.isFire() then for id in pairs(alarms) do drop(id) end end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    for id in pairs(alarms) do drop(id) end
end)
