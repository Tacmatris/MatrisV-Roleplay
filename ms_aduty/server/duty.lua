-- Admin-Dienst: alle Rechte in diesem Script hängen daran. Der Stand liegt nur auf dem Server,
-- ein Client kann sich nicht selbst in den Dienst setzen.

ESX = exports['es_extended']:getSharedObject()
Duty = {}

local ELECTRON = 'ElectronAC'
local active = {}      -- [src] = true
local endHandlers = {}

function Notify(src, text)
    TriggerClientEvent('esx:showNotification', src, text)
end

function PlayerLabel(src)
    return ('%s (ID %s)'):format(GetPlayerName(src) or '?', src)
end

local function setElectron(src, exempt)
    if GetResourceState(ELECTRON) ~= 'started' then return end
    for _, module in ipairs(ServerConfig.ElectronModules) do
        local ok, err = pcall(function()
            if exempt then
                exports[ELECTRON]:tempWhitelistPlayer(src, module)
            else
                exports[ELECTRON]:tempUnWhitelistPlayer(src, module)
            end
        end)
        if not ok then print(('[ms_aduty] ElectronAC, Modul "%s": %s'):format(module, err)) end
    end
end

function Duty.IsAdmin(src)
    local xPlayer = ESX.GetPlayerFromId(src)
    return xPlayer ~= nil and ServerConfig.Groups[xPlayer.getGroup()] == true
end

function Duty.Has(src)
    return active[src] == true
end

function Duty.Players()
    return active
end

-- Wird bei jedem Dienstende aufgerufen, auch beim Verlassen des Servers
function Duty.OnEnd(handler)
    endHandlers[#endHandlers + 1] = handler
end

function Duty.Start(src)
    active[src] = true
    setElectron(src, true)
    TriggerClientEvent('ms_aduty:duty', src, true, Freeze.List())
end

function Duty.Stop(src, left)
    if not active[src] then return end
    active[src] = nil
    for _, handler in ipairs(endHandlers) do handler(src) end

    if left then return setElectron(src, false) end
    TriggerClientEvent('ms_aduty:duty', src, false)
    -- Erst wenn der Godmode beim Client sicher aus ist
    SetTimeout(5000, function()
        if not active[src] then setElectron(src, false) end
    end)
end

-- Jeder Client kann jedes Event mit beliebigen Werten auslösen, deshalb prüft jedes Event zuerst hier
function Duty.Allowed(src, event)
    if active[src] and Duty.IsAdmin(src) then return true end
    Duty.Stop(src)
    print(('[ms_aduty] Abgelehnt: %s hat "%s" ohne Admin-Dienst ausgelöst'):format(PlayerLabel(src), event))
    return false
end

RegisterNetEvent('ms_aduty:endDuty', function()
    Duty.Stop(source)
end)

AddEventHandler('playerDropped', function()
    Duty.Stop(source, true)
end)

-- Charakterwechsel und Entzug der Gruppe beenden den Dienst
AddEventHandler('esx:playerLogout', function(src)
    Duty.Stop(src)
end)
AddEventHandler('esx:setGroup', function(src, group)
    if not ServerConfig.Groups[group] then Duty.Stop(src) end
end)

-- Electron vergisst die Ausnahmen bei einem Neustart
AddEventHandler('onResourceStart', function(name)
    if name ~= ELECTRON then return end
    SetTimeout(2000, function()
        for src in pairs(active) do setElectron(src, true) end
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(active) do setElectron(src, false) end
end)
