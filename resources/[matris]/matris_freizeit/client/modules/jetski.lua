if not Config.EnableJetski then return end
-- JETSKI-VERLEIH (Client)
local cfg = Config.Jetski
local myRental -- { netId, idx }
local zones = {}

local function rent(idx)
    if myRental then return Utils.notify(_L('jetski_already'), 'error') end
    local ok = Utils.confirm(_L('jetski_title'), _L('jetski_confirm', Shared.formatMoney(cfg.Price), Shared.formatMoney(cfg.Deposit), cfg.MaxMinutes))
    if not ok then return end
    local method = Utils.choosePayment(cfg.Price + cfg.Deposit)
    if not method then return end
    local success, netId = Utils.call('jetski:rent', idx, method)
    if not success then return netId and Utils.notify(netId, 'error') end
    myRental = { netId = netId, idx = idx }
    local veh = Utils.waitForNet(netId)
    if veh then
        Config.Hooks.SetFuel(veh, 100.0)
        SetVehicleEngineOn(veh, true, true, false)
        TaskWarpPedIntoVehicle(cache.ped, veh, -1)
    end
    Utils.notify(_L('jetski_rented', cfg.MaxMinutes), 'success')
end

-- Rückgabe-Zonen: Hinweis nur innerhalb der Zone (kein Dauer-Loop)
for idx, r in ipairs(cfg.Rentals) do
    Utils.pedPoint(r.ped, cfg.PedModel, {
        { name = 'fz_jetski_rent', label = _L('jetski_rent', Shared.formatMoney(cfg.Price)), icon = 'water', onSelect = function() rent(idx) end },
    }, 'WORLD_HUMAN_CLIPBOARD', { sprite = 471, color = 3, label = _L('jetski_title') })

    zones[idx] = lib.zones.sphere({
        coords = r.ret.coords, radius = r.ret.radius, debug = Config.Debug,
        onEnter = function()
            if myRental and cache.vehicle and VehToNet(cache.vehicle) == myRental.netId then
                lib.showTextUI(_L('jetski_return_help'), { icon = 'anchor' })
            end
        end,
        onExit = function() lib.hideTextUI() end,
        inside = function()
            if myRental and cache.vehicle and IsControlJustReleased(0, 38) then
                local ok, err = Utils.call('jetski:return')
                if ok then lib.hideTextUI() myRental = nil
                elseif err then Utils.notify(err, 'error') end
            end
        end,
    })
end

Utils.on('client:jetskiEnded', function() myRental = nil lib.hideTextUI() end)
