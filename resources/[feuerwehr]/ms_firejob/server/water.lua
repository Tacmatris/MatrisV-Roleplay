-- Fahrzeugtanks, Pumpen, Hydranten, Schläuche und Strahlrohre
--
-- Eine Leitung (line) hat zwei Enden (from, to):
--   { t = 'truck', id = netId } | { t = 'dist', id = Gerät } | { t = 'hydrant', x, y, z, flow } | { t = 'player', id = source }
-- Hydrant -> Fahrzeug ist die Wasserversorgung, Fahrzeug -> Verteiler die B-Leitung, Verteiler -> Spieler eine C-Leitung.
Water = {}

local cfg, items = Config.Water, Config.Items
local trucks = {}       -- [netId] = { entity, cfg, water, foam, pump = { on, bar, foam }, eff, supply, inflow }
local lines = {}        -- [id] = Leitung
local held = {}         -- [source] = Leitung in der Hand
local lineId = 0

-- ---------------------------------------------------------------------------
-- Fahrzeuge
-- ---------------------------------------------------------------------------
local function truckData(t)
    return {
        net = t.net, label = t.cfg.label, water = math.floor(t.water), maxWater = t.cfg.water, foam = math.floor(t.foam), maxFoam = t.cfg.foam,
        on = t.pump.on, bar = t.pump.bar, mix = t.pump.foam, eff = Util.round(t.eff, 1), supply = t.supply or (t.suction and 'open') or nil,
    }
end

function Water.truck(netId)
    local entity, id = FW.vehicle(netId)
    if not entity then return nil end
    local t = trucks[id]
    if t and t.entity == entity then return t end
    local model = FW.truckConfig(entity)
    if not model then return nil end
    t = { net = id, entity = entity, cfg = model, water = model.water, foam = model.foam, pump = { on = false, bar = 5, foam = 0 }, eff = 0.0, inflow = 0 }
    -- Füllstand überlebt das Einparken nicht, wohl aber einen Neustart dieses Scripts
    local saved = Entity(entity).state.ms_firejob_tank
    if type(saved) == 'table' then
        t.water, t.foam = Util.clamp(tonumber(saved.water) or t.water, 0, model.water), Util.clamp(tonumber(saved.foam) or t.foam, 0, model.foam)
    end
    trucks[id] = t
    Scope.add('truck', id, function() return DoesEntityExist(entity) and GetEntityCoords(entity) or nil end, Config.LOD.truck,
        function() return truckData(t) end, GetEntityRoutingBucket(entity))
    return t
end

local function atTruck(source, netId, offsetName)
    local t = Water.truck(netId)
    if not t then return nil, 'Das ist kein Löschfahrzeug.' end
    if not FW.near(source, FW.offset(t.entity, t.cfg[offsetName or 'outlet']), 4.5) then return nil, 'Du bist zu weit weg.' end
    return t
end

-- ---------------------------------------------------------------------------
-- Leitungen
-- ---------------------------------------------------------------------------
local function endCoords(e)
    if e.t == 'truck' then
        local t = trucks[e.id]
        return t and DoesEntityExist(t.entity) and FW.offset(t.entity, t.cfg.outlet) or nil
    elseif e.t == 'dist' then
        local o = Place.get(e.id)
        return o and o.coords or nil
    elseif e.t == 'player' then
        return (FW.coords(e.id))
    end
    return vec3(e.x, e.y, e.z)
end

local function sameEnd(a, t, id) return a.t == t and a.id == id end

local function attached(t, id, kind)
    local list = {}
    for _, line in pairs(lines) do
        if (sameEnd(line.from, t, id) or sameEnd(line.to, t, id)) and (not kind or line.kind == kind) then list[#list + 1] = line end
    end
    return list
end

local function lineData(line)
    return {
        kind = line.kind, from = line.from, to = line.to, bar = Util.round(line.bar or 0, 1), on = line.spraying or false, mode = line.mode, pitch = line.pitch or 0,
        heading = line.heading or 0, medium = line.medium or 'water',
    }
end

local function pushLine(line) Scope.push('line', line.id, lineData(line)) end

-- Fahrzeug, aus dem eine Leitung gespeist wird
local function sourceTruck(line)
    local from = line.from
    for _ = 1, 4 do
        if from.t == 'truck' then return trucks[from.id] end
        if from.t ~= 'dist' then return nil end
        local feed
        for _, other in pairs(lines) do
            if sameEnd(other.to, 'dist', from.id) then feed = other break end
        end
        if not feed then return nil end
        from = feed.from
    end
end

local function addLine(source, kind, item, from)
    lineId = lineId + 1
    local line = { id = lineId, kind = kind, item = item, from = from, to = { t = 'player', id = source }, mode = 'jet', bar = 0.0 }
    lines[lineId], held[source] = line, line
    Scope.add('line', lineId, function() return endCoords(line.to) or endCoords(line.from) end, Config.LOD.line, function() return lineData(line) end,
        GetPlayerRoutingBucket(source))
    TriggerClientEvent('ms_firejob:water:held', source, { id = lineId, kind = kind, length = cfg.hoses[kind].length, slow = cfg.hoses[kind].slow, from = from })
    if kind ~= 'M' then Attach.set(source, 'nozzle', true) end
    return line
end

local function letGo(source)
    if not held[source] then return end
    held[source] = nil
    Attach.set(source, 'nozzle', false)
    TriggerClientEvent('ms_firejob:water:held', source, nil)
end

-- Leitung abbauen. receiver bekommt den Schlauch zurück.
local function removeLine(line, receiver)
    if not lines[line.id] then return false end
    lines[line.id] = nil
    if line.to.t == 'player' then letGo(line.to.id) end
    if line.to.t == 'truck' then
        local t = trucks[line.to.id]
        if t and t.supplyLine == line then t.supplyLine, t.supply = nil, nil end
    end
    Scope.remove('line', line.id)
    if receiver and line.item and GetPlayerName(receiver) and not Inv.add(receiver, line.item, 1) then
        FW.notify(receiver, 'error', 'Kein Platz im Inventar, der Schlauch bleibt liegen und ist weg.')
    end
    return true
end

function Water.spraying(source) return held[source] ~= nil and held[source].spraying == true end
function Water.holding(source) return held[source] ~= nil end
function Water.distributorUsed(id) return #attached('dist', id) > 0 end

local function hoseItem(source, kind)
    local hose = cfg.hoses[kind]
    local item = items[hose.item]
    if not Inv.remove(source, item, 1) then return nil, ('Dir fehlt ein %s.'):format(hose.label) end
    return item
end

local function canTake(source)
    if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
    if held[source] then return false, 'Du hast schon eine Leitung in der Hand.' end
    if FW.inVehicle(source) then return false, 'Steig erst aus.' end
    return true
end

FW.on('water', {
    -- Leitung am Fahrzeug abnehmen
    takeTruck = function(source, netId, kind)
        local ok, err = canTake(source)
        if not ok then return false, err end
        if kind ~= 'B' and not (kind == 'C' and cfg.directC) then return false end
        local t, reason = atTruck(source, netId)
        if not t then return false, reason end
        if #attached('truck', t.net) - (t.supplyLine and 1 or 0) >= t.cfg.outlets then return false, 'Alle Abgänge sind belegt.' end
        local item, missing = hoseItem(source, kind)
        if not item then return false, missing end
        addLine(source, kind, item, { t = 'truck', id = t.net })
        return true, ('%s angeschlossen. Zieh ihn zum Einsatzort.'):format(cfg.hoses[kind].label)
    end,

    -- C-Leitung am Verteiler
    takeDist = function(source, id)
        local ok, err = canTake(source)
        if not ok then return false, err end
        local o = Place.get(id)
        if not o or o.kind ~= 'distributor' or not FW.near(source, o.coords, 3.5) then return false, 'Du bist zu weit weg.' end
        local count = 0
        for _, line in ipairs(attached('dist', id)) do if sameEnd(line.from, 'dist', id) then count = count + 1 end end
        if count >= cfg.branches then return false, 'Beide C-Abgänge sind belegt.' end
        local item, missing = hoseItem(source, 'C')
        if not item then return false, missing end
        addLine(source, 'C', item, { t = 'dist', id = id })
        return true, 'C-Leitung angeschlossen.'
    end,

    -- Standrohr am Hydranten
    takeHydrant = function(source, model, coords)
        local ok, err = canTake(source)
        if not ok then return false, err end
        coords = Util.vec3(coords)
        local flow = type(model) == 'string' and cfg.hydrants[model]
        if not flow or not coords or not FW.near(source, coords, 3.5) then return false, 'Du bist zu weit weg.' end
        for _, line in pairs(lines) do
            if line.from.t == 'hydrant' and #(vec3(line.from.x, line.from.y, line.from.z) - coords) < 1.0 then return false, 'Der Hydrant ist schon belegt.' end
        end
        local item, missing = hoseItem(source, 'B')
        if not item then return false, missing end
        addLine(source, 'B', item, { t = 'hydrant', x = coords.x, y = coords.y, z = coords.z + 0.5, flow = flow })
        return true, 'Standrohr gesetzt. Schließ die Leitung jetzt am Fahrzeug an.'
    end,

    -- Leitung in der Hand am Fahrzeug anschließen: Versorgung vom Hydranten oder von einem anderen Fahrzeug
    connectTruck = function(source, netId)
        local line = held[source]
        if not line or line.kind ~= 'B' then return false, 'Dafür brauchst du eine B-Leitung in der Hand.' end
        local t, reason = atTruck(source, netId)
        if not t then return false, reason end
        if line.from.t == 'dist' or sameEnd(line.from, 'truck', t.net) then return false, 'Das ergibt keinen Sinn.' end
        if t.supplyLine or t.suction then return false, 'Das Fahrzeug hat schon eine Wasserversorgung.' end
        if line.from.t == 'truck' and trucks[line.from.id] and trucks[line.from.id].supplyLine and sameEnd(trucks[line.from.id].supplyLine.from, 'truck', t.net) then
            return false, 'Die beiden Fahrzeuge speisen sich sonst gegenseitig.'
        end
        line.to, line.spraying = { t = 'truck', id = t.net }, false
        t.supplyLine, t.supply = line, line.from.t
        letGo(source)
        pushLine(line)
        return true, line.from.t == 'hydrant' and 'Wasserversorgung vom Hydranten steht.' or 'Wasserversorgung vom anderen Fahrzeug steht.'
    end,

    -- B-Leitung am Verteiler anschließen
    connectDist = function(source, id)
        local line = held[source]
        if not line or line.kind ~= 'B' then return false, 'Dafür brauchst du eine B-Leitung in der Hand.' end
        if line.from.t ~= 'truck' then return false, 'Die Leitung muss vom Fahrzeug kommen, sonst fehlt der Druck.' end
        local o = Place.get(id)
        if not o or o.kind ~= 'distributor' or not FW.near(source, o.coords, 3.5) then return false, 'Du bist zu weit weg.' end
        for _, other in ipairs(attached('dist', id)) do
            if sameEnd(other.to, 'dist', id) then return false, 'Am Verteiler hängt schon eine B-Leitung.' end
        end
        line.to, line.spraying = { t = 'dist', id = id }, false
        letGo(source)
        pushLine(line)
        return true, 'B-Leitung am Verteiler angeschlossen. Zwei C-Abgänge sind frei.'
    end,

    -- Schlauch in der Hand aufrollen
    release = function(source)
        local line = held[source]
        if not line then return false end
        removeLine(line, source)
        return true, line.kind ~= 'M' and 'Schlauch aufgerollt.' or nil
    end,

    -- Angeschlossene, unbenutzte Leitungen an Fahrzeug oder Verteiler abbauen
    detach = function(source, t, id)
        if not FW.isFire(source) then return false end
        local at
        if t == 'truck' then
            local truck = atTruck(source, id)
            at = truck and truck.net
            if truck and truck.suction then
                truck.suction, truck.supply = nil, nil
                Inv.add(source, items.suction, 1)
                Scope.push('truck', truck.net, truckData(truck))
                return true, 'Saugschlauch eingeholt.'
            end
        elseif t == 'dist' then
            local o = Place.get(id)
            at = o and FW.near(source, o.coords, 3.5) and id
        end
        if not at then return false, 'Du bist zu weit weg.' end
        local n = 0
        for _, line in ipairs(attached(t, at)) do
            if line.to.t ~= 'player' and removeLine(line, source) then n = n + 1 end
        end
        if n == 0 then return false, 'Hier hängt keine freie Leitung.' end
        return true, ('%d Leitung(en) abgebaut.'):format(n)
    end,

    -- Saugschlauch ins offene Gewässer. Ob dort Wasser ist, weiß nur der Client.
    suction = function(source, netId, coords)
        if not FW.isFire(source) then return false end
        local t, reason = atTruck(source, netId)
        if not t then return false, reason end
        coords = Util.vec3(coords)
        if not coords or #(coords - GetEntityCoords(t.entity)) > cfg.openWaterDistance + 2.0 then return false, 'Kein Gewässer in Reichweite.' end
        if t.supplyLine or t.suction then return false, 'Das Fahrzeug hat schon eine Wasserversorgung.' end
        if not Inv.remove(source, items.suction, 1) then return false, 'Dir fehlt ein Saugschlauch.' end
        t.suction, t.supply = coords, 'open'
        Scope.push('truck', t.net, truckData(t))
        return true, 'Saugleitung liegt im Wasser.'
    end,

    pump = function(source, netId, data)
        if not FW.isFire(source) or type(data) ~= 'table' then return false end
        local t, reason = atTruck(source, netId, 'panel')
        if not t then return false, reason end
        if data.on ~= nil then t.pump.on = data.on == true end
        if Util.has(cfg.pumpStages, data.bar) then t.pump.bar = data.bar end
        if Util.has(cfg.foamStages, data.mix) then t.pump.foam = data.mix end
        Scope.push('truck', t.net, truckData(t))
        return true
    end,

    status = function(_, netId)
        local t = Water.truck(netId)
        return t and truckData(t) or false
    end,
})

-- Wasserwerfer am Korb der Drehleiter (server/ladder.lua)
function Water.monitor(source, netId)
    local t = Water.truck(netId)
    if not t then return false end
    if held[source] then return false end
    addLine(source, 'M', nil, { t = 'truck', id = t.net })
    return true
end

function Water.dropLine(source, giveBack)
    if held[source] then removeLine(held[source], giveBack and source or nil) end
end

function Water.dropDistributor(id)
    for _, line in ipairs(attached('dist', id)) do removeLine(line) end
end

-- ---------------------------------------------------------------------------
-- Strahlrohr
-- ---------------------------------------------------------------------------
RegisterNetEvent('ms_firejob:spray:state', function(on, mode)
    local line = held[source]
    if not line then return end
    on = on == true
    if on and line.kind ~= 'M' and not Inv.has(source, items.nozzle) then
        if FW.throttle(source, 'nozzle', 3000) then FW.notify(source, 'error', 'Ohne Strahlrohr geht das nicht.') end
        on = false
    end
    line.spraying, line.mode = on, mode == 'spray' and 'spray' or 'jet'
    pushLine(line)
end)

RegisterNetEvent('ms_firejob:spray:hit', function(coords, pitch, heading)
    local source = source
    local line = held[source]
    if not line or not line.spraying or not FW.throttle(source, 'spray', 350) then return end
    pitch, heading = Util.number(pitch, -90, 90) or 0.0, Util.number(heading, -360, 360) or 0.0
    if math.abs(pitch - (line.pitch or 0)) > 3 or math.abs(heading - (line.heading or 0)) > 5 then
        line.pitch, line.heading = pitch, heading
        pushLine(line)
    end
    if (line.bar or 0) < cfg.minBar then return end
    coords = Util.vec3(coords)
    if not coords or not FW.near(source, coords, Util.sprayRange(line.bar, line.mode, line.kind) + 3.0) then return end

    local power = cfg.baseCooling * 0.4 * cfg.hoses[line.kind].power * Util.clamp(line.bar / 5, 0.3, 1.6) * (line.mode == 'spray' and 0.8 or 1.0)
    local radius = cfg.sprayRadius[line.mode] * (line.kind == 'M' and 1.8 or 1.0)
    local hit, flared, shock = Fires.cool(coords, radius, power, line.medium or 'water', source)
    if flared and FW.throttle(source, 'flare', 5000) then
        FW.notify(source, 'error', 'Wasser facht den Brand an! Schaum zumischen.')
    elseif shock and line.mode == 'jet' and FW.near(source, coords, 5.0) and FW.throttle(source, 'shock', 4000) then
        TriggerClientEvent('ms_firejob:shock', source)
    end
    if hit > 0 then TriggerEvent('ms_firejob:sprayed', source, coords) end
end)

-- Eingebauter Wasserwerfer (Config.Vehicles[..].cannon)
RegisterNetEvent('ms_firejob:cannon', function(netId, coords)
    local source = source
    if not FW.throttle(source, 'cannon', 350) then return end
    local t = Water.truck(netId)
    coords = Util.vec3(coords)
    if not t or not t.cfg.cannon or not coords or t.water <= 0 or not FW.isFire(source) then return end
    if GetPedInVehicleSeat(t.entity, -1) ~= GetPlayerPed(source) or #(GetEntityCoords(t.entity) - coords) > 45.0 then return end
    t.water = math.max(0, t.water - 1200 / 60 * 0.4 * cfg.speed)
    Fires.cool(coords, 3.0, cfg.baseCooling * 0.4 * 2.0, 'water', source)
end)

-- ---------------------------------------------------------------------------
-- Rechnen: zweimal je Sekunde Zufluss, Verbrauch und Druck
-- ---------------------------------------------------------------------------
local STEP = 0.5

local function truckGone(t)
    for _, line in ipairs(attached('truck', t.net)) do removeLine(line, line.to.t == 'player' and line.to.id or nil) end
    trucks[t.net] = nil
    Scope.remove('truck', t.net)
end

local function flowOf(line, bar) return cfg.hoses[line.kind].flow * math.sqrt(math.max(0.0, bar) / 5) end

local function tickTruck(t)
    if not DoesEntityExist(t.entity) then return truckGone(t) end
    local minutes = STEP / 60 * cfg.speed

    -- Zufluss
    local inflow = 0
    if t.suction then
        inflow = t.pump.on and cfg.openWater or 0          -- Saugen geht nur mit laufender Pumpe
        if #(GetEntityCoords(t.entity) - t.suction) > cfg.openWaterDistance + 6.0 then t.suction, t.supply = nil, nil end
    elseif t.supplyLine then
        local line = t.supplyLine
        if line.from.t == 'hydrant' then
            inflow = line.from.flow
        else
            local donor = trucks[line.from.id]
            if donor and donor.pump.on and donor.water > 0 and t.water < t.cfg.water then
                inflow = math.min(donor.water / minutes, 800)
                donor.water = math.max(0, donor.water - inflow * minutes)
            end
        end
    end

    -- Verbrauch aller offenen Rohre
    local open, demand = {}, 0
    for _, line in pairs(lines) do
        if line.to.t == 'player' and sourceTruck(line) == t then
            open[#open + 1] = line
            if line.spraying and (line.bar or 0) >= cfg.minBar then demand = demand + flowOf(line, line.bar) end
        end
    end

    -- Druck: mit Wasser im Tank wie eingestellt. Ist er leer, bleibt nur, was der Hydrant nachliefert, sonst bricht er zusammen.
    local target = t.pump.on and t.pump.bar or 0
    if t.water <= 1 then
        if inflow <= 0 then target = 0
        elseif demand > inflow then target = target * inflow / demand end
    elseif t.water < t.cfg.water * cfg.lowTank and inflow <= 0 and target > 0 then
        target = target * Util.random(0.45, 0.85)          -- die Pumpe zieht Luft
    end
    t.eff = math.abs(target - t.eff) < 0.05 and target or t.eff + (target - t.eff) * 0.35

    t.water = Util.clamp(t.water + (inflow - demand) * minutes, 0, t.cfg.water)
    local foaming = t.pump.foam > 0 and t.foam > 0
    if foaming then t.foam = math.max(0, t.foam - demand * minutes * t.pump.foam / 100) end

    -- Druck an jedem Strahlrohr
    local base = GetEntityCoords(t.entity)
    for _, line in ipairs(open) do
        local at = endCoords(line.to)
        local bar = at and Util.nozzleBar(t.eff, line.kind == 'M' and 5.0 or #(at - base), at.z - base.z) or 0
        local medium = foaming and 'foam' or 'water'
        local changed = math.abs(bar - (line.sentBar or -1)) > 0.4 or line.medium ~= medium
        line.bar, line.medium = bar, medium
        if changed then
            line.sentBar = bar
            pushLine(line)
        end
        local source = line.to.id
        if FW.throttle(source, 'hud', 900) then
            TriggerClientEvent('ms_firejob:water:hud', source, {
                bar = Util.round(bar, 1), water = t.water / t.cfg.water, foam = t.cfg.foam > 0 and t.foam / t.cfg.foam or 0, medium = medium, mode = line.mode, on = t.pump.on,
            })
        end
    end

    local mark = ('%d|%d|%.1f|%s|%s'):format(t.water // 10, t.foam // 2, t.eff, t.pump.on, t.supply)
    if mark ~= t.mark then
        t.mark = mark
        Scope.push('truck', t.net, truckData(t))
        if GetGameTimer() - (t.saved or 0) > 15000 then
            t.saved = GetGameTimer()
            Entity(t.entity).state:set('ms_firejob_tank', { water = math.floor(t.water), foam = math.floor(t.foam) }, false)
        end
    end
end

local function tickLines()
    for _, line in pairs(lines) do
        local from, to = endCoords(line.from), endCoords(line.to)
        if not from or not to then
            removeLine(line, line.to.t == 'player' and line.to.id or nil)
        elseif line.kind ~= 'M' and #(from - to) > cfg.hoses[line.kind].length + 6.0 then
            local source = line.to.t == 'player' and line.to.id or nil
            removeLine(line, source)
            if source then FW.notify(source, 'error', 'Der Schlauch war zu kurz und ist abgerissen.') end
        elseif line.to.t == 'player' and not sourceTruck(line) then
            line.bar = 0.0      -- hängt noch am Hydranten oder an einem Verteiler ohne Zulauf
            if line.sentBar ~= 0 then line.sentBar = 0 pushLine(line) end
        end
    end
end

CreateThread(function()
    while true do
        Wait(STEP * 1000)
        for _, t in pairs(trucks) do
            local ok, err = pcall(tickTruck, t)
            if not ok then print(('^1[ms_firejob] Pumpe %s: %s^0'):format(t.net, err)) end
        end
        local ok, err = pcall(tickLines)
        if not ok then print(('^1[ms_firejob] Leitungen: %s^0'):format(err)) end
    end
end)

AddEventHandler('ms_firejob:offDuty', function(source) Water.dropLine(source, true) end)
AddEventHandler('playerDropped', function()
    local source = source
    local line = held[source]
    if line then
        held[source] = nil
        lines[line.id] = nil
        Scope.remove('line', line.id)
    end
end)

exports('GetTruckTank', function(netId)
    local t = Water.truck(netId)
    return t and truckData(t) or nil
end)
