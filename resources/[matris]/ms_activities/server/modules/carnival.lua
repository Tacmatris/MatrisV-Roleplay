if not Config.EnableCarnival then return end
-- KIRMES (Server): Fahrgeschäfte, Buden mit Ticket-Gewinnen, Preis-Tausch
local cfg = Config.Carnival
local plays, rides, cooldown = {}, {}, {}
local TICKET = Config.Items.ticket

local function boothById(id)
    for _, b in ipairs(cfg.Booths) do if b.id == id then return b end end
end

---------------------------------------------------------------------
-- Riesenrad-Takt (serverseitig, per GlobalState an alle Clients)
-- phase 'stop' = steht (Ein-/Ausstieg möglich), 'move' = fährt
---------------------------------------------------------------------
local W = cfg.FerrisWheel
local wheel = { phase = 'stop', total = 0, stopEnds = 0 }
local wheelRiders = {} -- [src] = { cabin, startTotal }

local function publishWheel()
    GlobalState.fzWheel = { phase = wheel.phase, total = wheel.total, t = os.time() }
end

if W.enabled then
    CreateThread(function()
        while true do
            wheel.phase, wheel.stopEnds = 'stop', GetGameTimer() + W.stopTime * 1000
            publishWheel()
            Wait(W.stopTime * 1000)
            wheel.phase = 'move'
            publishWheel()
            Wait(W.moveTime * 1000)
            wheel.total = wheel.total + W.stepsPerMove
        end
    end)
end

local function cabinLoad(cabin)
    local n = 0
    for _, r in pairs(wheelRiders) do if r.cabin == cabin then n = n + 1 end end
    return n
end

FZ.callback('carn:ride', 3000, function(src, kind, method)
    local ride = kind == 'wheel' and W or kind == 'coaster' and cfg.Coaster or nil
    if not ride or not ride.enabled or not FZ.isNear(src, ride.boarding, 6.0) then return false end
    local cabin
    if kind == 'wheel' then
        -- Einsteigen nur, solange das Rad hält (mit kurzem Puffer vor dem Anfahren)
        if wheel.phase ~= 'stop' or GetGameTimer() > wheel.stopEnds - 1500 then return false, _L('carn_wheel_moving') end
        cabin = Shared.wheelBottomCabin(wheel.total)
        if cabinLoad(cabin) >= W.seatsPerCabin then return false, _L('carn_wheel_full') end
    end
    if not FZ.setBusy(src, 'ride') then return false, _L('busy') end
    if not FZ.pay(src, ride.price, method, 'Kirmes-Fahrt') then FZ.clearBusy(src, 'ride') return false end
    rides[src] = os.time()
    if kind == 'wheel' then
        wheelRiders[src] = { cabin = cabin, startTotal = wheel.total }
        return true, cabin, wheel.total
    end
    return true
end)

FZ.on('carn:rideEnd', 2000, function(src)
    local r = wheelRiders[src]
    if r then
        -- Aussteigen nur im Stillstand mit der eigenen Gondel unten; sonst wird es protokolliert
        if wheel.phase ~= 'stop' or Shared.wheelBottomCabin(wheel.total) ~= r.cabin then
            FZ.flag(src, 'carnival', 'Riesenrad: Ausstieg während der Fahrt')
        end
        wheelRiders[src] = nil
    end
    if rides[src] then rides[src] = nil FZ.clearBusy(src, 'ride') end
end)

FZ.callback('carn:play', 1000, function(src, id, method)
    local b = boothById(id)
    if not b or not FZ.isNear(src, b.coords, 4.0) then return false end
    local now = os.time()
    if cooldown[src] and now < cooldown[src] then return false, _L('wait_moment') end
    if plays[src] then return false end
    if not FZ.pay(src, b.price, method or cfg.PayMethod, 'Kirmes-Bude') then return false end
    cooldown[src] = now + cfg.Cooldown
    local token = math.random(100000, 999999)
    plays[src] = { id = id, token = token, start = GetGameTimer() }
    return true, token
end)

local MIN_TIME = { hammer = 1500, cans = 2500, ducks = 2500 }

FZ.callback('carn:result', 1000, function(src, token, successes)
    local p = plays[src]
    plays[src] = nil
    if not p or p.token ~= FZ.int(token) then return false end
    if GetGameTimer() - p.start < MIN_TIME[p.id] then return FZ.flag(src, 'carnival', 'Ergebnis zu schnell') end
    local tickets, info = 0, nil
    if p.id == 'hammer' then
        successes = FZ.int(successes, 0, 4) or 0
        local score = math.min(100, successes * 25 + (successes > 0 and math.random(-5, 0) or math.random(0, 15)))
        for _, step in ipairs(cfg.Tickets.hammer) do if score >= step.score then tickets = step.tickets end end
        info = score
    elseif p.id == 'cans' then
        successes = FZ.int(successes, 0, 3) or 0
        tickets = cfg.Tickets.cans[successes + 1] or 0
        info = successes
    elseif p.id == 'ducks' then
        tickets = Shared.weighted(cfg.Tickets.ducks).tickets
        info = tickets
    end
    if tickets > 0 then Bridge.addItem(src, TICKET, tickets) end
    return true, tickets, info
end)

FZ.callback('carn:prize', 1500, function(src, idx)
    idx = FZ.int(idx, 1, #cfg.Prizes)
    if not idx or not FZ.isNear(src, cfg.PrizeBooth, 4.0) then return false end
    local prize = cfg.Prizes[idx]
    if Bridge.getItemCount(src, TICKET) < prize.tickets then return false, _L('carn_not_enough_tickets') end
    if not Bridge.canCarry(src, prize.item, 1) then return false, _L('cant_carry') end
    if not Bridge.removeItem(src, TICKET, prize.tickets) then return false end
    Bridge.addItem(src, prize.item, 1)
    return true, prize.label
end)

---------------------------------------------------------------------
-- Achterbahn-Strecke aufnehmen (Admin): Noclip die Schiene entlangfliegen
---------------------------------------------------------------------
local TRACK_FILE = 'data/coaster_track.json'

local function publishTrack(points)
    GlobalState.fzCoasterTrack = points
end

CreateThread(function()
    local raw = LoadResourceFile(RES, TRACK_FILE)
    if raw and #raw > 2 then
        local ok, pts = pcall(json.decode, raw)
        if ok and type(pts) == 'table' and #pts >= 4 then
            publishTrack(pts)
            print(('^2[%s]^7 Achterbahn: %d aufgenommene Streckenpunkte geladen'):format(RES, #pts))
        end
    end
end)

local function isTrackAdmin(src) return IsPlayerAceAllowed(src, 'command.fz_achterbahn') end

lib.addCommand('fz_achterbahn', {
    help = 'Achterbahn-Strecke aufnehmen (start / stopp / abbrechen / reset)',
    params = { { name = 'aktion', type = 'string', help = 'start | stopp | abbrechen | reset' } },
    restricted = 'group.admin',
}, function(src, args)
    local a = args.aktion
    if a == 'reset' then
        SaveResourceFile(RES, TRACK_FILE, '[]', -1)
        publishTrack(nil)
        return FZ.notify(src, _L('coaster_track_reset'), 'inform')
    end
    if a ~= 'start' and a ~= 'stopp' and a ~= 'abbrechen' then return end
    FZ.emit(src, 'client:coasterRecord', a)
end)

FZ.on('coaster:saveTrack', 5000, function(src, points)
    if not isTrackAdmin(src) then return FZ.flag(src, 'carnival', 'Streckenaufnahme ohne Berechtigung') end
    if type(points) ~= 'table' or #points < 4 or #points > 2000 then return end
    local clean = {}
    for i, p in ipairs(points) do
        local x, y, z = FZ.num(p[1], -10000, 10000), FZ.num(p[2], -10000, 10000), FZ.num(p[3], -500, 3000)
        if not (x and y and z) then return end
        clean[i] = { Shared.round(x, 2), Shared.round(y, 2), Shared.round(z, 2) }
    end
    SaveResourceFile(RES, TRACK_FILE, json.encode(clean), -1)
    publishTrack(clean)
    FZ.notify(src, _L('coaster_track_saved', #clean), 'success')
end)

FZ.onDrop(function(src) plays[src], rides[src], cooldown[src], wheelRiders[src] = nil, nil, nil, nil end)
