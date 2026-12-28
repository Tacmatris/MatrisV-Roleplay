-- Einzige Stelle, die mit ESX / QBCore / QBox spricht.

local framework, core

local function detect()
    if framework then return framework end

    local wanted = Config.Framework
    local function usable(name, resource)
        return (wanted == 'auto' or wanted == name) and GetResourceState(resource) == 'started'
    end

    -- QBox zuerst: es meldet sich zusaetzlich als qb-core
    if usable('qbx', 'qbx_core') then
        framework = 'qbx'
    elseif usable('qb', 'qb-core') then
        core = exports['qb-core']:GetCoreObject()
        framework = 'qb'
    elseif usable('esx', 'es_extended') then
        core = exports['es_extended']:getSharedObject()
        framework = 'esx'
    end

    return framework
end

--- Liefert die Fraktion und den Charakternamen eines Spielers.
--- @return string|nil faction  Schluessel aus Config.Factions, sonst nil
--- @return string|nil name
function GetOfficer(src)
    local fw = detect()
    if not fw then return nil end

    local job, name, onDuty

    if fw == 'esx' then
        local player = core.GetPlayerFromId(src)
        if not player or not player.job then return nil end
        job = player.job
        name = player.getName()
        onDuty = job.onDuty ~= false -- aeltere ESX-Versionen kennen onDuty nicht
    else
        local player
        if fw == 'qbx' then
            player = exports.qbx_core:GetPlayer(src)
        else
            player = core.Functions.GetPlayer(src)
        end
        if not player or not player.PlayerData.job then return nil end
        job = player.PlayerData.job
        local info = player.PlayerData.charinfo or {}
        name = ('%s %s'):format(info.firstname or '', info.lastname or '')
        onDuty = job.onduty ~= false
    end

    if not Config.Factions[job.name] then return nil end
    if Config.RequireDuty and not onDuty then return nil end

    if not name or not name:find('%S') then name = GetPlayerName(src) or ('ID ' .. src) end
    return job.name, name
end

--- Ruft cb(src) auf, sobald sich Job oder Dienststatus geaendert haben koennte.
function OnOfficerChanged(cb)
    local function refresh(src)
        src = tonumber(src)
        -- kurz warten, bis das Framework seine Daten fertig gesetzt hat
        if src then SetTimeout(250, function() cb(src) end) end
    end

    AddEventHandler('esx:playerLoaded', refresh)
    AddEventHandler('esx:setJob', refresh)
    AddEventHandler('esx:playerLogout', refresh)

    AddEventHandler('QBCore:Server:OnJobUpdate', refresh)
    AddEventHandler('QBCore:Server:SetDuty', refresh)
    AddEventHandler('QBCore:Server:OnPlayerUnload', refresh)
    AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
        if type(player) == 'table' and player.PlayerData then refresh(player.PlayerData.source) end
    end)
end

CreateThread(function()
    Wait(5000)
    if not detect() then
        print('^1[matris_bodycam] Kein Framework gefunden. ESX, QBCore oder QBox muss VOR dieser Resource gestartet werden.^0')
    end
    if GetConvar('onesync', 'off') == 'off' then
        print('^1[matris_bodycam] OneSync ist aus. Terminal, Panik und Standort brauchen OneSync (set onesync on).^0')
    end
end)
