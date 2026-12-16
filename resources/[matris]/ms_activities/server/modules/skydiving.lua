if not Config.EnableSkydiving then return end
-- BUNGEE & FALLSCHIRM (Server)
local cfg = Config.Skydiving
local PARA = Config.Items.parachute
local flights, bungees = {}, {}

-- Fallschirm-Item ausrüsten (Item wird beim Anlegen verbraucht)
Bridge.registerUsable(PARA, function(src)
    if not Bridge.removeItem(src, PARA, 1) then return end
    FZ.emit(src, 'client:equipParachute')
end)

FZ.callback('sky:buy', 1500, function(src, idx, method)
    idx = FZ.int(idx, 1, #cfg.Shops)
    if not idx or not FZ.isNear(src, cfg.Shops[idx].ped, 5.0) then return false end
    if not Bridge.canCarry(src, PARA, 1) then return false, _L('cant_carry') end
    if not FZ.pay(src, cfg.ParachutePrice, method, 'Fallschirm') then return false end
    Bridge.addItem(src, PARA, 1)
    return true
end)

FZ.callback('sky:flight', 5000, function(src, idx, method)
    local f = cfg.Flight
    idx = FZ.int(idx, 1, #cfg.Shops)
    if not f.enabled or not idx or not FZ.isNear(src, cfg.Shops[idx].ped, 5.0) then return false end
    if not Bridge.hasItem(src, PARA) then return false, _L('sky_need_parachute') end
    if not FZ.setBusy(src, 'skydive') then return false, _L('busy') end
    if not FZ.pay(src, f.price, method, 'Sprungflug') then FZ.clearBusy(src, 'skydive') return false end
    Bridge.removeItem(src, PARA, 1)
    flights[src] = os.time()
    return true
end)

FZ.on('sky:flightEnd', 2000, function(src)
    if flights[src] then flights[src] = nil FZ.clearBusy(src, 'skydive') end
end)

FZ.callback('bungee:start', 3000, function(src, idx, method)
    local b = cfg.Bungee
    idx = FZ.int(idx, 1, #b.Platforms)
    if not idx or not FZ.isNear(src, b.Platforms[idx].coords, 4.0) then return false end
    if not FZ.setBusy(src, 'bungee') then return false, _L('busy') end
    if not FZ.pay(src, b.price, method, 'Bungee') then FZ.clearBusy(src, 'bungee') return false end
    bungees[src] = { idx = idx, start = os.time() }
    return true
end)

FZ.on('bungee:end', 2000, function(src)
    local b = bungees[src]
    if not b then return end
    bungees[src] = nil
    FZ.clearBusy(src, 'bungee')
end)

-- Sicherheitsnetz: hängende Sitzungen nach 5 Minuten lösen
CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        for src, t in pairs(flights) do if now - t > 600 then flights[src] = nil FZ.clearBusy(src, 'skydive') end end
        for src, b in pairs(bungees) do if now - b.start > 300 then bungees[src] = nil FZ.clearBusy(src, 'bungee') end end
    end
end)

FZ.onDrop(function(src) flights[src], bungees[src] = nil, nil end)
