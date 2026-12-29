-- Gemeinsamer Kontext aller Client-Module: In welchem Avaron sitze ich, welche stehen in der Naehe?
Avaron = {
    hash     = joaat(Config.Model),
    veh      = nil,     -- Avaron, in dem der Spieler sitzt
    isDriver = false,
    tracked  = {},      -- [vehicle] = Laufzeitdaten der Avarons in der Naehe
}

local listeners = {}

function Avaron.on(event, fn)
    listeners[event] = listeners[event] or {}
    listeners[event][#listeners[event] + 1] = fn
end

local function emit(event, ...)
    for _, fn in ipairs(listeners[event] or {}) do fn(...) end
end

function Avaron.notify(msg, kind)
    local ok, esx = pcall(function() return exports['es_extended']:getSharedObject() end)
    if ok and esx and esx.ShowNotification then esx.ShowNotification(msg, kind or 'info') end
end

-- Schreibt einen Zustand ueber den Server in die State Bag (der Server prueft Fahrer + Werte).
function Avaron.setState(kind, value)
    if Avaron.isDriver and NetworkGetEntityIsNetworked(Avaron.veh) then
        TriggerServerEvent('avarongt:server:setState', NetworkGetNetworkIdFromEntity(Avaron.veh), kind, value)
    end
end

local function track(veh)
    if not Avaron.tracked[veh] then
        Avaron.tracked[veh] = {}
        emit('track', veh, Avaron.tracked[veh])
    end
end

local function untrack(veh)
    local data = Avaron.tracked[veh]
    Avaron.tracked[veh] = nil
    emit('untrack', veh, data)
end

-- Eigener Sitzplatz
CreateThread(function()
    for key, text in pairs(Config.Labels) do AddTextEntry(key, text) end
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh == 0 or GetEntityModel(veh) ~= Avaron.hash then veh = nil end
        local driver = veh ~= nil and GetPedInVehicleSeat(veh, -1) == ped

        if veh ~= Avaron.veh or driver ~= Avaron.isDriver then
            local oldVeh, oldDriver = Avaron.veh, Avaron.isDriver
            if oldDriver then emit('driverStop', oldVeh) end
            if oldVeh and oldVeh ~= veh then emit('exit', oldVeh) end
            Avaron.veh, Avaron.isDriver = veh, driver
            if veh then track(veh) end
            if veh and veh ~= oldVeh then emit('enter', veh) end
            if driver then emit('driverStart', veh) end
        end
        Wait(300)
    end
end)

-- Avarons in der Naehe
CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if GetEntityModel(veh) == Avaron.hash then
                if #(GetEntityCoords(veh) - pos) < Config.TrackDistance then
                    track(veh)
                elseif Avaron.tracked[veh] and veh ~= Avaron.veh then
                    untrack(veh)
                end
            end
        end
        for veh, data in pairs(Avaron.tracked) do
            if DoesEntityExist(veh) then emit('slowTick', veh, data) else untrack(veh) end
        end
        Wait(1000)
    end
end)

-- State-Bag-Aenderungen an die Module verteilen
for _, key in ipairs({ 'mode', 'wing', 'wingBroken' }) do
    AddStateBagChangeHandler('avarongt_' .. key, nil, function(bagName, _, value)
        local veh = GetEntityFromStateBagName(bagName)
        if veh ~= 0 and Avaron.tracked[veh] then
            emit('state', veh, Avaron.tracked[veh], key, value)
        end
    end)
end

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    if Avaron.isDriver then emit('driverStop', Avaron.veh) end
    if Avaron.veh then emit('exit', Avaron.veh) end
    for veh in pairs(Avaron.tracked) do untrack(veh) end
end)
