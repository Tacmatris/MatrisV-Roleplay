local DOORS, open, last = {}, {}, {}
for _, d in ipairs(EH.doors) do DOORS[d.id] = d end

local function started(r) return GetResourceState(r) == 'started' end
local ESX, QB
local function job(src)
    if started('es_extended') then
        ESX = ESX or exports['es_extended']:getSharedObject()
        local p = ESX.GetPlayerFromId(src)
        return p and p.job and p.job.name or '', true
    elseif started('qbx_core') then
        local p = exports.qbx_core:GetPlayer(src)
        return p and p.PlayerData.job.name or '', true
    elseif started('qb-core') then
        QB = QB or exports['qb-core']:GetCoreObject()
        local p = QB.Functions.GetPlayer(src)
        return p and p.PlayerData.job.name or '', true
    end
    return nil, false
end
local function allowed(src, group)
    if not group or IsPlayerAceAllowed(src, 'easthaven.doors') then return true end
    local j, fw = job(src)
    if not fw then return true end
    for _, n in ipairs(Config.DoorJobs[group] or {}) do if n == j then return true end end
    return false
end

RegisterNetEvent('easthaven:requestDoors', function() TriggerClientEvent('easthaven:doors', source, open) end)
RegisterNetEvent('easthaven:toggleDoor', function(id)
    local src = source
    local d = type(id) == 'string' and DOORS[id]
    if not d or d.auto then return end
    local t = GetGameTimer()
    if t - (last[src] or -1000) < 250 then return end
    last[src] = t
    local ped = GetPlayerPed(src)
    if ped ~= 0 and #(GetEntityCoords(ped) - vector3(d.x, d.y, d.z + 1.0)) > 5.0 then return end
    if not allowed(src, d.job) then return TriggerClientEvent('easthaven:denied', src) end
    open[id] = (not open[id]) or nil
    TriggerClientEvent('easthaven:door', -1, id, open[id] or false)
    if open[id] and not d.cell and Config.DoorAutoClose > 0 then
        local mark = {}
        d.mark = mark
        SetTimeout(Config.DoorAutoClose * 1000, function()
            if d.mark == mark and open[id] then open[id] = nil TriggerClientEvent('easthaven:door', -1, id, false) end
        end)
    end
end)
AddEventHandler('playerDropped', function() last[source] = nil end)

-- Hier kann das eigene Framework den Flugpreis abbuchen
RegisterNetEvent('easthaven:travel', function() end)

-- /easthaven [ort]   (Ace-Recht: command.easthaven)
RegisterCommand('easthaven', function(src, args)
    local id = args[1] or 'airport'
    for _, p in ipairs(EH.places) do
        if p.id == id then
            if src > 0 then TriggerClientEvent('easthaven:teleport', src, id) end
            return
        end
    end
    local L = {}
    for _, p in ipairs(EH.places) do L[#L + 1] = p.id end
    local msg = 'Orte: ' .. table.concat(L, ', ')
    if src > 0 then TriggerClientEvent('chat:addMessage', src, { args = { 'Easthaven', msg } }) else print(msg) end
end, true)
