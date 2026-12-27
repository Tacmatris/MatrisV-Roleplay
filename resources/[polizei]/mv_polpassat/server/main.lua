local signs = { aus = true, stop = true, folgen = true }

local validators = {
    mvLights = function(v) return type(v) == 'boolean' end,
    mvHorn   = function(v) return v == 0 or v == 1 or v == 2 or v == 3 end,
    mvSign   = function(v) return type(v) == 'string' and signs[v] == true end,
}

RegisterNetEvent('mv_polpassat:set', function(netId, key, value)
    local src = source
    if type(netId) ~= 'number' or type(key) ~= 'string' then return end
    local valid = validators[key]
    if not valid or not valid(value) then return end

    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    if GetEntityModel(veh) ~= Config.Model then return end
    if GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then return end -- nur der Fahrer

    local state = Entity(veh).state
    if (value == 1 or value == 2) and not state.mvLights then return end
    state:set(key, value, true)
    if key == 'mvLights' and not value then state:set('mvHorn', 0, true) end
end)

if Config.SpawnCommand then
    RegisterCommand('polpassat', function(src)
        if src == 0 then return print('Nur im Spiel nutzbar.') end
        if not IsPlayerAceAllowed(src, 'mv.polpassat') then
            return TriggerClientEvent('chat:addMessage', src, { args = { '^1Polizei', 'Keine Berechtigung.' } })
        end
        TriggerClientEvent('mv_polpassat:spawn', src)
    end, false)
end
