-- https://dsc.gg/tiluja

local RESOURCE  = GetCurrentResourceName()
local SAVE_FILE = 'antilag_vehicles.json'

local chips = {}      -- ['Kennzeichen|Modell'] = { antilag, flames, antilagRpm, flamesRpm, flameColor }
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

local flameColors = {}
for _, color in ipairs(Config.FlameColors) do flameColors[color.key] = color.label end

local function validColor(key, default)
    if type(key) == 'string' and flameColors[key] then return key end
    return default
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
        flamesRpm  = clampRpm(data.flamesRpm, Config.Rpm.defaultFlames),
        flameColor = validColor(data.flameColor, Config.DefaultFlameColor)
    }
end

-- Der Chip gehoert zu genau einem Fahrzeug: Kennzeichen UND Modell. Ein anderes Auto mit demselben
-- Kennzeichen hat keinen Chip. Alte Eintraege nur mit Kennzeichen gehen auf das erste passende Auto ueber.
local function chipKey(veh, plate)
    local key = ('%s|%d'):format(plate, GetEntityModel(veh))
    if chips[plate] then
        chips[key] = chips[key] or chips[plate]
        chips[plate] = nil
        dirty = true
    end
    return key
end

-- Fahrzeug und Chip-Schluessel, wenn der Spieler wirklich der Fahrer ist
local function getDrivenVehicle(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local veh = GetVehiclePedIsIn(ped, false)
    if not veh or veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    local plate = cleanPlate(GetVehicleNumberPlateText(veh))
    if plate == '' then return end
    return veh, chipKey(veh, plate)
end

local function sendState(src, veh, key)
    TriggerClientEvent('antilag:state', src, NetworkGetNetworkIdFromEntity(veh), chips[key] or false)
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

-- Brennende Fahrzeuge: [src] = { veh, color, expires }
local flames = {}

local function clearFlame(src)
    local flame = flames[src]
    if not flame then return end
    flames[src] = nil
    if DoesEntityExist(flame.veh) then Entity(flame.veh).state:set('antilagFlame', false, true) end
end

-- Uebrig gebliebene Flammen vom letzten Script-Start entfernen
for _, veh in ipairs(GetAllVehicles()) do
    if Entity(veh).state.antilagFlame then Entity(veh).state:set('antilagFlame', false, true) end
end

-- Meldet sich ein Fahrer nicht mehr, geht die Flamme aus
CreateThread(function()
    while true do
        Wait(1000)
        local now = GetGameTimer()
        for src, flame in pairs(flames) do
            if now > flame.expires then clearFlame(src) end
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= RESOURCE then return end
    if dirty then save() end
    for src in pairs(flames) do clearFlame(src) end
end)

AddEventHandler('playerDropped', function()
    cooldowns[source] = nil
    clearFlame(source)
end)

---------------------------------------------------------------------
-- Einbau / Ausbau
---------------------------------------------------------------------

RegisterNetEvent('antilag:install', function()
    local src = source
    if onCooldown(src, 'item', 1000) then return end

    local veh, key = getDrivenVehicle(src)
    if not veh then return notify(src, '~r~Du musst als Fahrer im Fahrzeug sitzen!') end

    local vehType = GetVehicleType(veh)
    if vehType ~= 'automobile' and vehType ~= 'bike' then
        return notify(src, '~r~In dieses Fahrzeug passt kein Anti-Lag Chip!')
    end
    if chips[key] then return notify(src, '~r~In diesem Fahrzeug ist schon ein Anti-Lag Chip verbaut!') end

    if not exports.ox_inventory:RemoveItem(src, Config.InstallItem, 1) then
        return notify(src, '~r~Du hast keinen Anti-Lag Chip!')
    end

    chips[key] = newChip()
    save()
    sendState(src, veh, key)
    notify(src, '~b~Anti-Lag eingebaut!~s~ Befehle: /antilag, /flames, /antilagconfig')
    print(('[AntiLag] Eingebaut bei %s von %s'):format(key, src))
end)

RegisterNetEvent('antilag:remove', function()
    local src = source
    if onCooldown(src, 'item', 1000) then return end

    local veh, key = getDrivenVehicle(src)
    if not veh then return notify(src, '~r~Du musst als Fahrer im Fahrzeug sitzen!') end
    if not chips[key] then return notify(src, '~r~In diesem Fahrzeug ist kein Anti-Lag Chip verbaut!') end

    if (exports.ox_inventory:GetItemCount(src, Config.RemoveItem) or 0) < 1 then
        return notify(src, '~r~Dir fehlt das Werkzeug zum Ausbauen!')
    end
    if not exports.ox_inventory:AddItem(src, Config.InstallItem, 1) then
        return notify(src, '~r~Du hast keinen Platz im Inventar!')
    end

    chips[key] = nil
    save()
    sendState(src, veh, key)
    notify(src, '~r~Anti-Lag ausgebaut!')
    print(('[AntiLag] Ausgebaut bei %s von %s'):format(key, src))
end)

---------------------------------------------------------------------
-- Status und Einstellungen
---------------------------------------------------------------------

RegisterNetEvent('antilag:requestState', function()
    local src = source
    if onCooldown(src, 'state', 250) then return end
    local veh, key = getDrivenVehicle(src)
    if veh then sendState(src, veh, key) end
end)

-- Fahrzeug, Kennzeichen und Chip des Fahrers, sonst Hinweis an den Spieler
local function requireChip(src)
    local veh, key = getDrivenVehicle(src)
    if not veh then
        notify(src, '~r~Du musst als Fahrer im Fahrzeug sitzen!')
        return
    end
    if not chips[key] then
        notify(src, '~r~Kein Anti-Lag Chip verbaut!~s~ Du brauchst das Item und musst es in dieses Fahrzeug einbauen.')
        return
    end
    return veh, key, chips[key]
end

local labels = { antilag = 'Anti-Lag', flames = 'Flames' }

RegisterNetEvent('antilag:toggle', function(setting)
    local src = source
    if not labels[setting] or onCooldown(src, 'settings', 300) then return end

    local veh, key, chip = requireChip(src)
    if not veh then return end

    chip[setting] = not chip[setting]
    dirty = true
    sendState(src, veh, key)
    notify(src, ('%s: %s'):format(labels[setting], chip[setting] and '~g~AN' or '~r~AUS'))
end)

RegisterNetEvent('antilag:configure', function(netId, data)
    local src = source
    if type(data) ~= 'table' or onCooldown(src, 'settings', 300) then return end

    local veh, key, chip = requireChip(src)
    if not veh then return end
    -- Menue war noch offen, waehrend der Spieler das Fahrzeug gewechselt hat
    if NetworkGetNetworkIdFromEntity(veh) ~= netId then return end

    chip.antilag    = data.antilag == true
    -- Flames selbst laesst sich nur mit /flames ein- und ausschalten
    chip.flameColor = validColor(data.flameColor, chip.flameColor)
    chip.antilagRpm = clampRpm(data.antilagRpm, chip.antilagRpm)
    chip.flamesRpm  = clampRpm(data.flamesRpm, chip.flamesRpm)
    dirty = true
    sendState(src, veh, key)
    notify(src, ('~g~Gespeichert:~s~ Anti-Lag ab %d, Flames ab %d U/min, Farbe %s'):format(chip.antilagRpm, chip.flamesRpm, flameColors[chip.flameColor]))
end)

---------------------------------------------------------------------
-- Flammen und Knaller an andere Spieler verteilen
---------------------------------------------------------------------

RegisterNetEvent('antilag:flame', function(on)
    local src = source
    if on ~= true then return clearFlame(src) end
    -- ein hier verworfener Wechsel wird durch die sekuendliche Bestaetigung nachgeholt
    if onCooldown(src, 'flame', 50) then return end

    local veh, key = getDrivenVehicle(src)
    local chip = veh and chips[key]
    if not chip or not chip.flames then return clearFlame(src) end

    local flame = flames[src]
    if flame and flame.veh ~= veh then
        clearFlame(src)
        flame = nil
    end
    local changed = not flame or flame.color ~= chip.flameColor
    flames[src] = { veh = veh, color = chip.flameColor, expires = GetGameTimer() + 3000 }
    if changed then Entity(veh).state:set('antilagFlame', chip.flameColor, true) end
end)

-- Setzt ein Client die Markierung selbst (Cheat), ohne dass ein Chip dahinter steckt, wird sie sofort entfernt
AddStateBagChangeHandler('antilagFlame', nil, function(bagName, _, value)
    if not value then return end
    local veh = GetEntityFromStateBagName(bagName)
    if veh == 0 then return end
    for _, flame in pairs(flames) do
        if flame.veh == veh and flame.color == value then return end
    end
    SetTimeout(0, function()
        if DoesEntityExist(veh) then Entity(veh).state:set('antilagFlame', false, true) end
    end)
end)

RegisterNetEvent('antilag:pop', function()
    local src = source
    if onCooldown(src, 'pop', 60) then return end

    local veh, key = getDrivenVehicle(src)
    local chip = veh and chips[key]
    if not chip or not chip.antilag then return end

    local netId  = NetworkGetNetworkIdFromEntity(veh)
    local coords = GetEntityCoords(veh)
    local bucket = GetPlayerRoutingBucket(src)

    for _, id in ipairs(GetPlayers()) do
        local target = tonumber(id)
        if target ~= src and GetPlayerRoutingBucket(target) == bucket then
            local ped = GetPlayerPed(target)
            if ped and ped ~= 0 and #(GetEntityCoords(ped) - coords) <= Config.SyncRange then
                TriggerClientEvent('antilag:popEffect', target, netId)
            end
        end
    end
end)

-- https://dsc.gg/tiluja
