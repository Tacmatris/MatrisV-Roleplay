-- https://dsc.gg/tiluja

local RESOURCE  = GetCurrentResourceName()
local SAVE_FILE = 'antilag_vehicles.json'

local chips = {}      -- [Kennzeichen] = { antilag, flames, antilagRpm, flamesRpm }
local dirty = false   -- ungespeicherte Einstellungen vorhanden
local cooldowns = {}  -- [src] = { [Aktion] = Zeitpunkt }

---------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------

local function cleanPlate(plate)
    if not plate then return '' end
    return (plate:gsub('%s+', ''):upper())
end

-- true, wenn die Aktion zu schnell hintereinander kommt
local function onCooldown(src, action, ms)
    local now = GetGameTimer()
    local list = cooldowns[src] or {}
    cooldowns[src] = list
    if list[action] and now < list[action] then return true end
    list[action] = now + ms
    return false
end

local function notify(src, text)
    TriggerClientEvent('antilag:notify', src, text)
end

local function clampRpm(value, default)
    value = tonumber(value)
    if not value or value ~= value then return default end
    return math.floor(math.max(Config.Rpm.min, math.min(Config.Rpm.max, value)))
end

local function newChip(data)
    data = data or {}
    local antilag, flames = data.antilag, data.flames
    if antilag == nil then antilag = Config.DefaultAntilag end
    if flames == nil then flames = Config.DefaultFlames end
    return {
        antilag    = antilag == true,
        flames     = flames == true,
        antilagRpm = clampRpm(data.antilagRpm, Config.Rpm.defaultAntilag),
        flamesRpm  = clampRpm(data.flamesRpm, Config.Rpm.defaultFlames)
    }
end

-- Fahrzeug und Kennzeichen, wenn der Spieler wirklich der Fahrer ist
local function getDrivenVehicle(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local veh = GetVehiclePedIsIn(ped, false)
    if not veh or veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    local plate = cleanPlate(GetVehicleNumberPlateText(veh))
    if plate == '' then return end
    return veh, plate
end

local function sendState(src, veh, plate)
    TriggerClientEvent('antilag:state', src, NetworkGetNetworkIdFromEntity(veh), chips[plate] or false)
end

---------------------------------------------------------------------
-- Speichern / Laden
---------------------------------------------------------------------

local function save()
    dirty = false
    SaveResourceFile(RESOURCE, SAVE_FILE, json.encode(chips, { indent = true }), -1)
end

do
    local file = LoadResourceFile(RESOURCE, SAVE_FILE)
    if file and file ~= '' then
        local ok, data = pcall(json.decode, file)
        if ok and type(data) == 'table' then
            local count = 0
            for plate, entry in pairs(data) do
                -- Altes Format: true = eingebaut, false = ausgebaut
                if entry == true then
                    chips[plate] = newChip()
                elseif type(entry) == 'table' then
                    chips[plate] = newChip(entry)
                end
                if chips[plate] then count = count + 1 end
            end
            print(('[AntiLag] %d Fahrzeuge mit Chip geladen.'):format(count))
        else
            SaveResourceFile(RESOURCE, 'antilag_vehicles.broken.json', file, -1)
            print('[AntiLag] ' .. SAVE_FILE .. ' ist beschaedigt! Kopie liegt in antilag_vehicles.broken.json')
        end
    else
        print('[AntiLag] Keine gespeicherten Daten gefunden.')
    end
end

-- Einstellungen gesammelt speichern statt bei jedem Umschalten
CreateThread(function()
    while true do
        Wait(10000)
        if dirty then save() end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == RESOURCE and dirty then save() end
end)

AddEventHandler('playerDropped', function()
    cooldowns[source] = nil
end)

---------------------------------------------------------------------
-- Einbau / Ausbau
---------------------------------------------------------------------

RegisterNetEvent('antilag:install', function()
    local src = source
    if onCooldown(src, 'item', 1000) then return end

    local veh, plate = getDrivenVehicle(src)
    if not veh then return notify(src, '~r~Du musst als Fahrer im Fahrzeug sitzen!') end

    local vehType = GetVehicleType(veh)
    if vehType ~= 'automobile' and vehType ~= 'bike' then
        return notify(src, '~r~In dieses Fahrzeug passt kein Anti-Lag Chip!')
    end
    if chips[plate] then return notify(src, '~r~In diesem Fahrzeug ist schon ein Anti-Lag Chip verbaut!') end

    if not exports.ox_inventory:RemoveItem(src, Config.InstallItem, 1) then
        return notify(src, '~r~Du hast keinen Anti-Lag Chip!')
    end

    chips[plate] = newChip()
    save()
    sendState(src, veh, plate)
    notify(src, '~b~Anti-Lag eingebaut!~s~ Befehle: /antilag, /flames, /antilagconfig')
    print(('[AntiLag] Eingebaut bei Plate %s von %s'):format(plate, src))
end)

RegisterNetEvent('antilag:remove', function()
    local src = source
    if onCooldown(src, 'item', 1000) then return end

    local veh, plate = getDrivenVehicle(src)
    if not veh then return notify(src, '~r~Du musst als Fahrer im Fahrzeug sitzen!') end
    if not chips[plate] then return notify(src, '~r~In diesem Fahrzeug ist kein Anti-Lag Chip verbaut!') end

    if (exports.ox_inventory:GetItemCount(src, Config.RemoveItem) or 0) < 1 then
        return notify(src, '~r~Dir fehlt das Werkzeug zum Ausbauen!')
    end
    if not exports.ox_inventory:AddItem(src, Config.InstallItem, 1) then
        return notify(src, '~r~Du hast keinen Platz im Inventar!')
    end

    chips[plate] = nil
    save()
    sendState(src, veh, plate)
    notify(src, '~r~Anti-Lag ausgebaut!')
    print(('[AntiLag] Ausgebaut bei Plate %s von %s'):format(plate, src))
end)

---------------------------------------------------------------------
-- Status und Einstellungen
---------------------------------------------------------------------

RegisterNetEvent('antilag:requestState', function()
    local src = source
    if onCooldown(src, 'state', 250) then return end
    local veh, plate = getDrivenVehicle(src)
    if veh then sendState(src, veh, plate) end
end)

-- Fahrzeug, Kennzeichen und Chip des Fahrers, sonst Hinweis an den Spieler
local function requireChip(src)
    local veh, plate = getDrivenVehicle(src)
    if not veh then
        notify(src, '~r~Du musst als Fahrer im Fahrzeug sitzen!')
        return
    end
    if not chips[plate] then
        notify(src, '~r~In diesem Fahrzeug ist kein Anti-Lag Chip verbaut!')
        return
    end
    return veh, plate, chips[plate]
end

local labels = { antilag = 'Anti-Lag', flames = 'Flames' }

RegisterNetEvent('antilag:toggle', function(key)
    local src = source
    if not labels[key] or onCooldown(src, 'settings', 300) then return end

    local veh, plate, chip = requireChip(src)
    if not veh then return end

    chip[key] = not chip[key]
    dirty = true
    sendState(src, veh, plate)
    notify(src, ('%s: %s'):format(labels[key], chip[key] and '~g~AN' or '~r~AUS'))
end)

RegisterNetEvent('antilag:configure', function(netId, data)
    local src = source
    if type(data) ~= 'table' or onCooldown(src, 'settings', 300) then return end

    local veh, plate, chip = requireChip(src)
    if not veh then return end
    -- Menue war noch offen, waehrend der Spieler das Fahrzeug gewechselt hat
    if NetworkGetNetworkIdFromEntity(veh) ~= netId then return end

    chip.antilag    = data.antilag == true
    chip.flames     = data.flames == true
    chip.antilagRpm = clampRpm(data.antilagRpm, chip.antilagRpm)
    chip.flamesRpm  = clampRpm(data.flamesRpm, chip.flamesRpm)
    dirty = true
    sendState(src, veh, plate)
    notify(src, ('~g~Gespeichert:~s~ Anti-Lag ab %d, Flames ab %d U/min'):format(chip.antilagRpm, chip.flamesRpm))
end)

---------------------------------------------------------------------
-- Effekte an Spieler in der Naehe verteilen
---------------------------------------------------------------------

RegisterNetEvent('antilag:fire', function(kind, big)
    local src = source
    if not labels[kind] or onCooldown(src, kind, 60) then return end

    local veh, plate = getDrivenVehicle(src)
    local chip = veh and chips[plate]
    if not chip or not chip[kind] then return end

    big = chip.flames and big == true
    local netId  = NetworkGetNetworkIdFromEntity(veh)
    local coords = GetEntityCoords(veh)
    local bucket = GetPlayerRoutingBucket(src)

    for _, id in ipairs(GetPlayers()) do
        local target = tonumber(id)
        if target ~= src and GetPlayerRoutingBucket(target) == bucket then
            local ped = GetPlayerPed(target)
            if ped and ped ~= 0 and #(GetEntityCoords(ped) - coords) <= Config.SyncRange then
                TriggerClientEvent('antilag:effect', target, netId, kind, big)
            end
        end
    end
end)

-- https://dsc.gg/tiluja
