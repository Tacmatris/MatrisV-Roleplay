if not Config.EnableDriveIn then return end
-- AUTOKINO (Server): Programm-Rotation, Snack-Verkauf, Snack-Verzehr
local cfg = Config.DriveIn
local program = { idx = 0, start = 0, pauseUntil = 0 }

local function nextMovie()
    program.idx = program.idx % #cfg.Movies + 1
    program.start = os.time()
    for _, src in ipairs(FZ.nearPlayers(cfg.AreaCenter, cfg.AreaRadius + 80.0)) do
        FZ.emit(src, 'client:driveInMovie', program.idx, 0)
    end
end

CreateThread(function()
    Wait(2000)
    nextMovie()
    while true do
        Wait(5000)
        local m = cfg.Movies[program.idx]
        local now = os.time()
        if program.pauseUntil == 0 and now - program.start >= m.duration then
            program.pauseUntil = now + cfg.PauseBetween
            for _, src in ipairs(FZ.nearPlayers(cfg.AreaCenter, cfg.AreaRadius + 80.0)) do FZ.emit(src, 'client:driveInMovie', 0, 0) end
        elseif program.pauseUntil > 0 and now >= program.pauseUntil then
            program.pauseUntil = 0
            nextMovie()
        end
    end
end)

FZ.callback('drivein:state', 1000, function()
    if program.pauseUntil > 0 then return 0, 0 end
    return program.idx, os.time() - program.start
end)

FZ.callback('drivein:buy', 1000, function(src, idx, amount, method)
    idx, amount = FZ.int(idx, 1, #cfg.Snacks), FZ.int(amount, 1, 10)
    if not idx or not amount or not FZ.isNear(src, cfg.SnackPed, 5.0) then return false end
    local s = cfg.Snacks[idx]
    if not Bridge.canCarry(src, s.item, amount) then return false, _L('cant_carry') end
    if not FZ.pay(src, s.price * amount, method, 'Autokino-Snacks') then return false end
    Bridge.addItem(src, s.item, amount)
    return true
end)

for idx, s in ipairs(cfg.Snacks) do
    Bridge.registerUsable(s.item, function(src)
        if not FZ.rateLimit(src, 'snack', 4000) then return end
        if not Bridge.removeItem(src, s.item, 1) then return end
        FZ.emit(src, 'client:eatSnack', idx)
        Bridge.addNeeds(src, s.hunger, s.thirst)
    end)
end
