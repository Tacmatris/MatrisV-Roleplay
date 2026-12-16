if not Config.EnableJetski then return end
-- JETSKI-VERLEIH (Server): Miete + Kaution, Server-Spawn, Schaden-Prüfung bei Rückgabe
local cfg = Config.Jetski
local rentals = {} -- [src] = { netId, vehicle, plate, method, rental, expires }

local function cleanup(src, refund)
    local r = rentals[src]
    if not r then return end
    rentals[src] = nil
    if DoesEntityExist(r.vehicle) then
        pcall(Config.Hooks.RemoveVehicleKeys, src, r.vehicle, r.plate)
        DeleteEntity(r.vehicle)
    end
    if refund and GetPlayerName(src) then
        Bridge.addMoney(src, r.method, cfg.Deposit, 'Jetski-Kaution')
        FZ.notify(src, _L('jetski_deposit_back', Shared.formatMoney(cfg.Deposit)), 'success')
    end
    if GetPlayerName(src) then FZ.emit(src, 'client:jetskiEnded') end
end

FZ.callback('jetski:rent', 3000, function(src, idx, method)
    idx = FZ.int(idx, 1, #cfg.Rentals)
    if not idx or (method ~= 'cash' and method ~= 'bank') then return false end
    local rental = cfg.Rentals[idx]
    if not FZ.isNear(src, rental.ped) then return false end
    if rentals[src] then return false, _L('jetski_already') end
    if not FZ.pay(src, cfg.Price + cfg.Deposit, method, 'Jetski-Verleih') then return false end

    local s = rental.spawn
    local veh = CreateVehicleServerSetter(cfg.Model, 'boat', s.x, s.y, s.z, s.w)
    local timeout = GetGameTimer() + 5000
    while not DoesEntityExist(veh) and GetGameTimer() < timeout do Wait(50) end
    if not DoesEntityExist(veh) then
        Bridge.addMoney(src, method, cfg.Price + cfg.Deposit, 'Jetski-Erstattung')
        return false, _L('spawn_failed')
    end
    local plate = ('%s%04d'):format(cfg.PlatePrefix, math.random(0, 9999))
    SetVehicleNumberPlateText(veh, plate)
    Entity(veh).state:set('freizeitRental', src, true)
    rentals[src] = { vehicle = veh, netId = NetworkGetNetworkIdFromEntity(veh), plate = plate, method = method, rental = idx, expires = os.time() + cfg.MaxMinutes * 60 }
    pcall(Config.Hooks.GiveVehicleKeys, src, veh, plate)
    return true, rentals[src].netId, plate
end)

FZ.callback('jetski:return', 2000, function(src)
    local r = rentals[src]
    if not r then return false end
    if not DoesEntityExist(r.vehicle) then cleanup(src, false) return false, _L('jetski_lost') end
    local ret = cfg.Rentals[r.rental].ret
    local vc = GetEntityCoords(r.vehicle)
    if #(vc - ret.coords) > ret.radius + 5.0 then return false, _L('jetski_not_in_zone') end
    if not FZ.isNear(src, vc, 6.0) then return false end
    local undamaged = GetVehicleBodyHealth(r.vehicle) >= cfg.MinHealth and GetVehicleEngineHealth(r.vehicle) >= cfg.MinHealth
    if not undamaged then FZ.notify(src, _L('jetski_damaged'), 'error') end
    cleanup(src, undamaged)
    return true
end)

-- Ablauf der Mietzeit
CreateThread(function()
    while true do
        Wait(30000)
        local now = os.time()
        for src, r in pairs(rentals) do
            if now >= r.expires or not DoesEntityExist(r.vehicle) then
                FZ.notify(src, _L('jetski_expired'), 'error')
                cleanup(src, false)
            end
        end
    end
end)

FZ.onDrop(function(src) cleanup(src, false) end)
AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for src in pairs(rentals) do cleanup(src, true) end
end)
