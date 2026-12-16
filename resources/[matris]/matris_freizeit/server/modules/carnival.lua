if not Config.EnableCarnival then return end
-- KIRMES (Server): Fahrgeschäfte, Buden mit Ticket-Gewinnen, Preis-Tausch
local cfg = Config.Carnival
local plays, rides, cooldown = {}, {}, {}
local TICKET = Config.Items.ticket

local function boothById(id)
    for _, b in ipairs(cfg.Booths) do if b.id == id then return b end end
end

FZ.callback('carn:ride', 3000, function(src, kind, method)
    local ride = kind == 'wheel' and cfg.FerrisWheel or kind == 'coaster' and cfg.Coaster or nil
    if not ride or not ride.enabled or not FZ.isNear(src, ride.boarding, 6.0) then return false end
    if not FZ.setBusy(src, 'ride') then return false, _L('busy') end
    if not FZ.pay(src, ride.price, method, 'Kirmes-Fahrt') then FZ.clearBusy(src, 'ride') return false end
    rides[src] = os.time()
    return true
end)

FZ.on('carn:rideEnd', 2000, function(src)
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

FZ.onDrop(function(src) plays[src], rides[src], cooldown[src] = nil, nil, nil end)
