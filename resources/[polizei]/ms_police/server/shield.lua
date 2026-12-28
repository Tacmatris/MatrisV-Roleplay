-- Der Server setzt nur den Zustand. Jeder Client hängt den Schild selbst an die Figur,
-- dafür braucht es kein Netzwerk-Objekt.
local cfg = Config.Shield

local function set(source, item)
    Player(source).state:set('ms_police_shield', item or false, true)
end

for item in pairs(cfg.items) do
    ESX.RegisterUsableItem(item, function(source)
        if Player(source).state.ms_police_shield then return set(source, false) end
        if cfg.policeOnly and not Police.officer(source) then
            return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.')
        end
        local _, ped = Police.coords(source)
        if not ped or GetEntityHealth(ped) <= 0 then return end
        if GetVehiclePedIsIn(ped, false) ~= 0 then
            return Police.notify(source, 'error', 'Im Fahrzeug ist dafür kein Platz.')
        end
        set(source, item)
    end)
end

RegisterNetEvent('ms_police:shield:lower', function()
    if Player(source).state.ms_police_shield then set(source, false) end
end)

-- Charakterwechsel
AddEventHandler('esx:playerLogout', function(source)
    if Player(source).state.ms_police_shield then set(source, false) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, id in ipairs(GetPlayers()) do
        if Player(id).state.ms_police_shield then set(tonumber(id), false) end
    end
end)
