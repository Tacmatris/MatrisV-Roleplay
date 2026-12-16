if not Config.EnableKarting then return end
-- GO-KART (Server): Miet-Karts, Zeitfahren (DB-Bestzeiten), Multiplayer-Rennen, Checkpoint-Validierung
local cfg = Config.Karting
local track = cfg.Track
local racers = {}            -- [src] = session
local lobby = { players = {}, startsAt = nil, running = false }
local raceFinishers = {}

local function spawnKart(src, gridIdx)
    local g = track.grid[gridIdx] or track.grid[1]
    local veh = CreateVehicleServerSetter(cfg.Model, 'automobile', g.x, g.y, g.z, g.w)
    local timeout = GetGameTimer() + 5000
    while not DoesEntityExist(veh) and GetGameTimer() < timeout do Wait(50) end
    if not DoesEntityExist(veh) then return nil end
    local plate = ('KART%04d'):format(math.random(0, 9999))
    SetVehicleNumberPlateText(veh, plate)
    pcall(Config.Hooks.GiveVehicleKeys, src, veh, plate)
    return veh, plate
end

local function endSession(src, reason)
    local s = racers[src]
    if not s then return end
    racers[src] = nil
    if DoesEntityExist(s.veh) then
        pcall(Config.Hooks.RemoveVehicleKeys, src, s.veh, s.plate)
        DeleteEntity(s.veh)
    end
    FZ.clearBusy(src, 'kart')
    if GetPlayerName(src) then FZ.emit(src, 'client:kartEnd', reason) end
end

local function newSession(src, mode, veh, plate, startTime)
    racers[src] = { mode = mode, veh = veh, plate = plate, next = 2, lap = 1, lapStart = startTime, lastCp = startTime, lastPos = track.checkpoints[1], bestLap = nil, laps = {} }
    return racers[src]
end

---------------------------------------------------------------------
-- Zeitfahren
---------------------------------------------------------------------
FZ.callback('kart:solo', 3000, function(src, method)
    if not FZ.isNear(src, track.ped, 5.0) or racers[src] then return false end
    if not FZ.setBusy(src, 'kart') then return false, _L('busy') end
    if not FZ.pay(src, cfg.RentPrice, method, 'Kart-Miete') then FZ.clearBusy(src, 'kart') return false end
    local veh, plate = spawnKart(src, 1)
    if not veh then Bridge.addMoney(src, method, cfg.RentPrice) FZ.clearBusy(src, 'kart') return false, _L('spawn_failed') end
    newSession(src, 'solo', veh, plate, GetGameTimer() + 3500)
    return true, NetworkGetNetworkIdFromEntity(veh)
end)

---------------------------------------------------------------------
-- Multiplayer-Lobby
---------------------------------------------------------------------
local function lobbyBroadcast()
    local names = {}
    for i, src in ipairs(lobby.players) do names[i] = Bridge.getName(src) end
    local remaining = lobby.startsAt and math.max(0, lobby.startsAt - os.time()) or nil
    for _, src in ipairs(lobby.players) do FZ.emit(src, 'client:kartLobby', names, remaining) end
end

local function startRace()
    lobby.running = true
    raceFinishers = {}
    local start = GetGameTimer() + 5500
    for i, src in ipairs(lobby.players) do
        local veh, plate = spawnKart(src, i)
        if veh then
            newSession(src, 'race', veh, plate, start)
            FZ.emit(src, 'client:kartRace', NetworkGetNetworkIdFromEntity(veh), #lobby.players)
        else
            FZ.clearBusy(src, 'kart')
        end
    end
    lobby.players, lobby.startsAt = {}, nil
end

FZ.callback('kart:join', 2000, function(src, method)
    if not FZ.isNear(src, track.ped, 5.0) or racers[src] then return false end
    if lobby.running then return false, _L('kart_race_running') end
    if #lobby.players >= cfg.MaxPlayers then return false, _L('lobby_full') end
    for _, s in ipairs(lobby.players) do if s == src then return false end end
    if not FZ.setBusy(src, 'kart') then return false, _L('busy') end
    if not FZ.pay(src, cfg.RentPrice, method, 'Kart-Rennen') then FZ.clearBusy(src, 'kart') return false end
    lobby.players[#lobby.players + 1] = src
    lobby.methods = lobby.methods or {}
    lobby.methods[src] = method
    if #lobby.players >= 2 and not lobby.startsAt then lobby.startsAt = os.time() + cfg.LobbyTime end
    lobbyBroadcast()
    return true
end)

local function leaveLobby(src)
    for i, s in ipairs(lobby.players) do
        if s == src then
            table.remove(lobby.players, i)
            if GetPlayerName(src) then Bridge.addMoney(src, lobby.methods[src] or 'cash', cfg.RentPrice, 'Kart-Erstattung') end
            FZ.clearBusy(src, 'kart')
            if #lobby.players < 2 then lobby.startsAt = nil end
            lobbyBroadcast()
            return true
        end
    end
end

FZ.on('kart:leaveLobby', 1000, leaveLobby)

CreateThread(function()
    while true do
        Wait(1000)
        if lobby.startsAt and os.time() >= lobby.startsAt and #lobby.players >= 2 then startRace() end
        if lobby.running then
            local any = false
            for _, s in pairs(racers) do if s.mode == 'race' then any = true break end end
            if not any then lobby.running = false end
        end
    end
end)

---------------------------------------------------------------------
-- Checkpoints (manipulationssicher)
---------------------------------------------------------------------
FZ.on('kart:checkpoint', 300, function(src, idx)
    local s = racers[src]
    if not s then return end
    idx = FZ.int(idx, 1, #track.checkpoints)
    if not idx or idx ~= s.next then return end
    local now = GetGameTimer()
    if now < s.lapStart then return end
    local cp = track.checkpoints[idx]
    local vc = DoesEntityExist(s.veh) and GetEntityCoords(s.veh)
    if not vc or #(vc - cp) > cfg.TrackWidth + 6.0 then return end
    local dt = (now - s.lastCp) / 1000.0
    local dist = #(cp - s.lastPos)
    if dt < cfg.MinCheckpointTime or dist / math.max(dt, 0.01) > cfg.MaxSpeed * 1.3 then
        FZ.flag(src, 'karting', ('Checkpoint zu schnell (%.1f m in %.2f s)'):format(dist, dt))
        return endSession(src, 'cheat')
    end
    s.lastCp, s.lastPos = now, cp
    if idx == 1 then
        local lapTime = now - s.lapStart
        s.laps[#s.laps + 1] = lapTime
        if not s.bestLap or lapTime < s.bestLap then s.bestLap = lapTime end
        FZ.emit(src, 'client:kartLap', s.lap, lapTime, s.bestLap)
        if s.mode == 'solo' then
            FZ.Highscore.submit('kart:lap', src, lapTime, true)
        end
        s.lap, s.lapStart = s.lap + 1, now
        if s.mode == 'race' and s.lap > cfg.Laps then
            raceFinishers[#raceFinishers + 1] = src
            local total = 0
            for _, l in ipairs(s.laps) do total = total + l end
            FZ.Highscore.submit('kart:race', src, total, true)
            FZ.notify(src, _L('kart_finished', #raceFinishers, Shared.formatTime(total)), 'success')
            return endSession(src, 'finished')
        end
    end
    s.next = idx % #track.checkpoints + 1
    FZ.emit(src, 'client:kartNext', s.next)
end)

FZ.on('kart:stop', 1000, function(src) endSession(src, 'stopped') end)

FZ.onDrop(function(src)
    leaveLobby(src)
    endSession(src, 'dropped')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for src in pairs(racers) do endSession(src, 'stopped') end
end)
