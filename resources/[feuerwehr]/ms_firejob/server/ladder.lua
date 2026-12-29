-- Drehleiter. Der Korb ist ein Objekt vom Server, der Spieler an der Steuerung bewegt ihn. Dadurch sehen alle dasselbe und
-- wer im Korb steht, wird von GTA selbst mitgeführt. Der Server prüft Besetzung und Reichweite.
Ladder = {}
local ladders = {}    -- [netId des Fahrzeugs] = { truck, cfg, basket, basketNet, operator, riders = { [source] = Platz } }

local function data(l) return { basket = l.basketNet, operator = l.operator, riders = Util.count(l.riders) } end

local function onScope(l)
    Scope.add('ladder', l.truck.net, function() return DoesEntityExist(l.truck.entity) and GetEntityCoords(l.truck.entity) or nil end, Config.LOD.mission,
        function() return data(l) end, GetEntityRoutingBucket(l.truck.entity))
end

local function leave(l, source)
    if not l.riders[source] then return end
    l.riders[source] = nil
    if l.operator == source then l.operator = nil end
    Water.dropLine(source)
    TriggerClientEvent('ms_firejob:ladder:out', source)
    Scope.push('ladder', l.truck.net, data(l))
end

local function retract(l)
    for source in pairs(l.riders) do leave(l, source) end
    ladders[l.truck.net] = nil
    Scope.remove('ladder', l.truck.net)
    if DoesEntityExist(l.basket) then DeleteEntity(l.basket) end
    if DoesEntityExist(l.truck.entity) then FreezeEntityPosition(l.truck.entity, false) end
end

function Ladder.of(source)
    for _, l in pairs(ladders) do if l.riders[source] then return l end end
end

-- Korb in der Nähe einer Position, zum Retten
function Ladder.basketNear(source, coords)
    local l = Ladder.of(source)
    if l and DoesEntityExist(l.basket) and #(GetEntityCoords(l.basket) - coords) <= Config.Ladder.reach + 1.5 then return l.basketNet end
end

local function freeSeat(l)
    for seat = 1, Config.Ladder.seats do
        local taken = false
        for _, s in pairs(l.riders) do taken = taken or s == seat end
        if not taken then return seat end
    end
end

FW.on('ladder', {
    -- Leiter klarmachen: Korb erscheint am Drehkranz
    deploy = function(source, netId, modelIndex)
        if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
        local t = Water.truck(netId)
        local cfg = t and t.cfg.ladder
        if not cfg then return false, 'Das Fahrzeug hat keine Drehleiter.' end
        if ladders[t.net] then return false, 'Die Leiter ist schon im Einsatz.' end
        if not FW.near(source, GetEntityCoords(t.entity), 12.0) then return false, 'Du bist zu weit weg.' end
        if #GetEntityVelocity(t.entity) > 0.5 then return false, 'Das Fahrzeug muss stehen.' end
        local model = Config.Ladder.basket[math.floor(Util.number(modelIndex, 1, #Config.Ladder.basket) or 1)]
        local at = FW.offset(t.entity, cfg.turret + vec3(0.0, -cfg.min - 1.5, 0.0))
        local basket = CreateObjectNoOffset(joaat(model), at.x, at.y, at.z, true, true, false)
        local tries = 0
        while not DoesEntityExist(basket) and tries < 40 do Wait(50) tries = tries + 1 end
        if not DoesEntityExist(basket) then return false, 'Der Korb konnte nicht bereitgestellt werden.' end
        FreezeEntityPosition(basket, true)
        FreezeEntityPosition(t.entity, true)
        SetEntityRoutingBucket(basket, GetEntityRoutingBucket(t.entity))
        local l = { truck = t, cfg = cfg, basket = basket, basketNet = NetworkGetNetworkIdFromEntity(basket), riders = {}, idle = os.time() }
        ladders[t.net] = l
        onScope(l)
        return true, 'Leiter klar. Steig in den Korb.'
    end,

    enter = function(source, netId)
        local l = ladders[math.tointeger(tonumber(netId) or 0)]
        if not l or not DoesEntityExist(l.basket) then return false end
        if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
        if Ladder.of(source) then return false end
        if not FW.near(source, GetEntityCoords(l.basket), 6.0) and not FW.near(source, GetEntityCoords(l.truck.entity), 10.0) then return false, 'Du bist zu weit weg.' end
        local seat = freeSeat(l)
        if not seat then return false, 'Der Korb ist voll.' end
        Water.dropLine(source, true)
        l.riders[source] = seat
        l.operator = l.operator or source
        Scope.push('ladder', l.truck.net, data(l))
        TriggerClientEvent('ms_firejob:ladder:in', source, { truck = l.truck.net, basket = l.basketNet, seat = seat, operator = l.operator == source, model = l.truck.cfg.model })
        return true
    end,

    leave = function(source)
        local l = Ladder.of(source)
        if not l then return false end
        leave(l, source)
        return true
    end,

    monitor = function(source, on)
        local l = Ladder.of(source)
        if not l then return false end
        if not on then Water.dropLine(source) return true end
        for rider in pairs(l.riders) do
            if rider ~= source and Water.holding(rider) then return false, 'Am Wenderohr steht schon jemand.' end
        end
        return Water.monitor(source, l.truck.net), l.truck.pump.on and 'Wenderohr besetzt.' or 'Wenderohr besetzt, aber die Pumpe läuft noch nicht.'
    end,

    retract = function(source, netId)
        local l = ladders[math.tointeger(tonumber(netId) or 0)]
        if not l or not FW.isFire(source) then return false end
        if not FW.near(source, GetEntityCoords(l.truck.entity), 12.0) then return false, 'Du bist zu weit weg.' end
        if next(l.riders) then return false, 'Es steht noch jemand im Korb.' end
        retract(l)
        return true, 'Leiter eingefahren.'
    end,
})

CreateThread(function()
    while true do
        Wait(2000)
        for _, l in pairs(ladders) do
            if not DoesEntityExist(l.truck.entity) or not DoesEntityExist(l.basket) then
                retract(l)
            else
                local turret = FW.offset(l.truck.entity, l.cfg.turret)
                local gap = #(GetEntityCoords(l.basket) - turret)
                if gap > l.cfg.max + 6.0 then
                    -- mehr kann die Leiter nicht, das hat ein Client falsch gemeldet
                    print(('[ms_firejob] Korb von %s war %.0f m weit weg und wurde eingezogen.'):format(l.operator or '?', gap))
                    retract(l)
                end
                for source in pairs(l.riders) do
                    if not GetPlayerName(source) then l.riders[source] = nil end
                end
                if next(l.riders) then l.idle = os.time() elseif os.time() - l.idle > 600 then retract(l) end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local source = source
    local l = Ladder.of(source)
    if l then
        l.riders[source] = nil
        if l.operator == source then
            l.operator = next(l.riders)
            if l.operator then TriggerClientEvent('ms_firejob:ladder:operator', l.operator) end
        end
        Scope.push('ladder', l.truck.net, data(l))
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    for _, l in pairs(ladders) do
        if DoesEntityExist(l.basket) then DeleteEntity(l.basket) end
        if DoesEntityExist(l.truck.entity) then FreezeEntityPosition(l.truck.entity, false) end
    end
end)
