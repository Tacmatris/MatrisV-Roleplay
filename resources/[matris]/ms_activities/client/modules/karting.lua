if not Config.EnableKarting then return end
-- GO-KART (Client): Startampel, Checkpoints, Rundenzeiten-HUD, Reset bei Streckenverlassen
local cfg = Config.Karting
local track = cfg.Track
local racing = false
local nextCp, lap, bestLap, lapStart = 2, 1, nil, 0
local cones = {}

local function cpHeading(from, to)
    return (math.deg(math.atan(-(to.x - from.x), to.y - from.y)) + 360.0) % 360.0
end

local function offTrack(pos)
    local cps = track.checkpoints
    local best = math.huge
    for i = 1, #cps do
        local d = Shared.distToSegment2D(pos, cps[i], cps[i % #cps + 1])
        if d < best then best = d end
    end
    return best > cfg.TrackWidth
end

local function resetToCheckpoint(veh)
    local cps = track.checkpoints
    local last = cps[(nextCp - 2) % #cps + 1]
    DoScreenFadeOut(200)
    Wait(250)
    SetEntityCoords(veh, last.x, last.y, last.z, false, false, false, false)
    SetEntityHeading(veh, cpHeading(last, cps[nextCp]))
    SetVehicleOnGroundProperly(veh)
    SetVehicleForwardSpeed(veh, 0.0)
    DoScreenFadeIn(250)
    Utils.notify(_L('kart_reset'), 'error')
end

local function race(netId, startMs)
    if racing then return end
    racing = true
    nextCp, lap, bestLap = 2, 1, nil
    local veh = Utils.waitForNet(netId)
    if not veh then racing = false return Utils.emit('kart:stop') end
    TaskWarpPedIntoVehicle(cache.ped, veh, -1)
    Config.Hooks.SetFuel(veh, 100.0)
    FreezeEntityPosition(veh, true)
    Utils.countdown(3, true)
    FreezeEntityPosition(veh, false)
    lapStart = GetGameTimer()
    local blip
    local lastCheck, lastHud, outSince = 0, 0, nil

    while racing do
        Wait(0)
        local cp = track.checkpoints[nextCp]
        DrawMarker(4, cp.x, cp.y, cp.z + 2.0, 0, 0, 0, 0, 0, 0, 3.0, 3.0, 3.0, 255, 200, 0, 180, false, true, 2, false, nil, nil, false)
        DrawMarker(1, cp.x, cp.y, cp.z - 1.0, 0, 0, 0, 0, 0, 0, 12.0, 12.0, 1.5, 255, 200, 0, 60, false, false, 2, false, nil, nil, false)
        if not blip then
            blip = AddBlipForCoord(cp.x, cp.y, cp.z)
            SetBlipRoute(blip, true)
        end
        local pos = GetEntityCoords(cache.ped)
        if #(pos - cp) < 10.0 then
            Utils.emit('kart:checkpoint', nextCp)
            PlaySoundFrontend(-1, 'CHECKPOINT_NORMAL', 'HUD_MINI_GAME_SOUNDSET', true)
            nextCp = nextCp % #track.checkpoints + 1
            RemoveBlip(blip) blip = nil
        end
        if GetGameTimer() - lastCheck > 500 then
            lastCheck = GetGameTimer()
            if cache.vehicle ~= veh then
                outSince = outSince or GetGameTimer()
                if GetGameTimer() - outSince > 10000 then Utils.emit('kart:stop') break end
            else
                outSince = nil
                if offTrack(pos) then resetToCheckpoint(veh) end
            end
        end
        if IsControlJustPressed(0, 47) then resetToCheckpoint(veh) end -- G = manueller Reset
        if GetGameTimer() - lastHud > 100 then
            lastHud = GetGameTimer()
            Utils.hud({ title = track.label, lines = {
                { label = _L('kart_lap'), value = ('%d / %s'):format(lap, startMs and tostring(cfg.Laps) or '∞') },
                { label = _L('kart_time'), value = Shared.formatTime(GetGameTimer() - lapStart) },
                { label = _L('kart_best'), value = bestLap and Shared.formatTime(bestLap) or '-' },
                { label = _L('kart_speed'), value = ('%d km/h'):format(math.floor(GetEntitySpeed(veh) * 3.6)) },
            } })
        end
    end
    if blip then RemoveBlip(blip) end
    Utils.hudHide()
    racing = false
end

Utils.on('client:kartLap', function(l, lapTime, best)
    lap, bestLap, lapStart = l + 1, best, GetGameTimer()
    Utils.notify(_L('kart_lap_time', l, Shared.formatTime(lapTime)), 'success')
end)
Utils.on('client:kartNext', function(n) nextCp = n end)
Utils.on('client:kartEnd', function(reason)
    racing = false
    if reason == 'cheat' then Utils.notify(_L('kart_cheat'), 'error') end
end)
Utils.on('client:kartLobby', function(names, remaining)
    Utils.board({ title = _L('kart_lobby') .. (remaining and (' – ' .. _L('starts_in', remaining)) or ''), columns = { '#', _L('player') },
        rows = (function() local r = {} for i, n in ipairs(names) do r[i] = { i, n } end return r end)() })
end)
Utils.on('client:kartRace', function(netId)
    Utils.boardHide()
    CreateThread(function() race(netId, true) end)
end)

local function menu()
    lib.registerContext({ id = 'fz_kart', title = track.label, options = {
        { title = _L('kart_solo'), description = Shared.formatMoney(cfg.RentPrice), icon = 'stopwatch', disabled = racing, onSelect = function()
            local method = Utils.choosePayment(cfg.RentPrice)
            if not method then return end
            local ok, netId = Utils.call('kart:solo', method)
            if not ok then return netId and Utils.notify(netId, 'error') end
            CreateThread(function() race(netId, false) end)
        end },
        { title = _L('kart_race'), description = _L('kart_race_desc', cfg.Laps, Shared.formatMoney(cfg.RentPrice)), icon = 'flag-checkered', disabled = racing, onSelect = function()
            local method = Utils.choosePayment(cfg.RentPrice)
            if not method then return end
            local ok, err = Utils.call('kart:join', method)
            if ok then Utils.notify(_L('kart_joined'), 'success') elseif err then Utils.notify(err, 'error') end
        end },
        { title = _L('kart_leave_lobby'), icon = 'right-from-bracket', onSelect = function() Utils.emit('kart:leaveLobby') Utils.boardHide() end },
        { title = _L('kart_stop'), icon = 'xmark', disabled = not racing, onSelect = function() Utils.emit('kart:stop') end },
        { title = _L('kart_hs_lap'), icon = 'trophy', onSelect = function() Utils.showHighscores('kart:lap', _L('kart_hs_lap'), true, Shared.formatTime) end },
        { title = _L('kart_hs_race'), icon = 'trophy', onSelect = function() Utils.showHighscores('kart:race', _L('kart_hs_race'), true, Shared.formatTime) end },
    } })
    lib.showContext('fz_kart')
end

Utils.pedPoint(track.ped, cfg.PedModel, {
    { name = 'fz_kart', label = _L('kart_title'), icon = 'flag-checkered', onSelect = menu },
}, 'WORLD_HUMAN_CLIPBOARD', { sprite = 315, color = 5, label = _L('kart_title') })

-- Absperrung (Pylonen) nur in Reichweite
if track.cones then
    lib.points.new({
        coords = track.checkpoints[1], distance = 250.0,
        onEnter = function()
            local cps = track.checkpoints
            for i, cp in ipairs(cps) do
                local h = cpHeading(cp, cps[i % #cps + 1])
                for _, side in ipairs({ -1, 1 }) do
                    local p = Shared.offset(cp, h, side * cfg.TrackWidth * 0.5, 0.0, 0.0)
                    cones[#cones + 1] = Utils.spawnObject(`prop_roadcone02a`, p, h, { ground = true })
                end
            end
        end,
        onExit = function()
            for _, c in ipairs(cones) do Utils.deleteEntity(c) end
            cones = {}
        end,
    })
end
