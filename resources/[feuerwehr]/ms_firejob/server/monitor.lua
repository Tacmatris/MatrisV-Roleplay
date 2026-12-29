-- Atemschutzüberwachung: Tafel für die Einsatzleitung und Totmannwarner am Atemschutzgerät
--
-- Tafel: Am Löschfahrzeug oder mit dem Item überall. Sie zeigt alle Geräte im Funkbereich mit Druck, Restzeit und Trupp.
-- Totmannwarner: Wer sich mit Gerät nicht bewegt, bekommt einen Voralarm, danach heult das Gerät für alle hörbar und jede
-- Feuerwehrkraft im Dienst sieht die Stelle auf der Karte. Bewegung und Druck kennt nur der Server, ein Client kann nichts vortäuschen.
Monitor = {}
local cfg, pass, items = Config.PA.monitor, Config.PA.pass, Config.Items
local wearers = {}     -- [source] = { coords, heading, still = letzte Bewegung, stage = nil | 'pre' | 'alarm', muted, team }
local viewers = {}     -- [source] = { truck = netId oder nil, seen = { [source] = Zeile }, mark }
local teams = {}       -- [source] = Trupp, bleibt beim Flaschenwechsel erhalten

local function down(source, ped)
    return GetEntityHealth(ped) <= 0 or Player(source).state.isDead == true
end

-- ---------------------------------------------------------------------------
-- Totmannwarner
-- ---------------------------------------------------------------------------
local function colleagues(bucket)
    local list = {}
    for _, source in ipairs(Bridge.firefighters()) do
        if GetPlayerRoutingBucket(source) == bucket then list[#list + 1] = source end
    end
    return list
end

local function setStage(source, w, stage, text)
    if w.stage == stage then return end
    local before = w.stage
    w.stage = stage
    if GetPlayerName(source) then TriggerClientEvent('ms_firejob:pa:stage', source, stage) end
    if stage == 'alarm' then
        w.bucket = GetPlayerRoutingBucket(source)
        local coords, name = FW.coords(source), Bridge.name(source)
        Scope.add('pass', source, function() return (FW.coords(source)) end, pass.radius, function() return { name = name } end, w.bucket)
        for _, other in ipairs(colleagues(w.bucket)) do
            if other ~= source then TriggerClientEvent('ms_firejob:pa:alarm', other, source, { name = name, team = teams[source], text = text, x = coords.x, y = coords.y, z = coords.z }) end
        end
        TriggerEvent('ms_firejob:onMayday', source, coords, text)
    elseif before == 'alarm' then
        Scope.remove('pass', source)
        for _, other in ipairs(Bridge.firefighters()) do TriggerClientEvent('ms_firejob:pa:alarm:end', other, source, text) end
    end
end

local function forget(source, text)
    local w = wearers[source]
    if not w then return end
    setStage(source, w, nil, text)
    wearers[source] = nil
end

local function watch(source, w)
    local coords, ped = FW.coords(source)
    if not coords then return end
    local now, heading = os.time(), GetEntityHeading(ped)
    local turned = math.abs((heading - (w.heading or heading) + 180.0) % 360.0 - 180.0)
    local helpless = down(source, ped)
    -- Löschen, eine laufende Handlung, der Korb und Fahrzeuge gelten als Bewegung
    local active = not w.coords or #(coords - w.coords) > 0.6 or turned > 12.0
        or FW.busy(source) or Water.spraying(source) or Ladder.of(source) ~= nil or FW.inVehicle(source)
    if active and not helpless then
        w.coords, w.heading, w.still, w.muted = coords, heading, now, nil
        if w.stage == 'pre' then setStage(source, w, nil) end      -- der Hauptalarm bleibt, bis ihn jemand quittiert
    end
    if w.stage == 'alarm' then
        if now % 3 == 0 then
            for _, other in ipairs(colleagues(w.bucket)) do
                if other ~= source then TriggerClientEvent('ms_firejob:pa:alarm:at', other, source, coords.x, coords.y, coords.z) end
            end
        end
    elseif pass.enabled and not w.muted then
        local idle = now - (w.still or now)
        if idle >= pass.idle + pass.preAlarm then
            setStage(source, w, 'alarm', 'Keine Bewegung')
        elseif idle >= pass.idle then
            setStage(source, w, 'pre')
        end
    end
end

-- ---------------------------------------------------------------------------
-- Tafel
-- ---------------------------------------------------------------------------
local ORDER = { alarm = 1, pre = 2, empty = 3, low = 4, lost = 5, ok = 6 }

local function row(source, pa, w, distance)
    return {
        id = source, name = Bridge.name(source), team = teams[source], bar = math.floor(pa.bar), distance = math.floor(distance),
        left = pa.bar > 0 and math.floor(pa.bar / pa.rate / 60) or 0, used = math.floor((os.time() - pa.since) / 60),
        state = w.stage or (pa.bar <= 0 and 'empty') or (pa.bar <= Config.PA.warnBar and 'low') or 'ok',
    }
end

local function rowsFor(source, v)
    local rows, base, bucket = {}, FW.coords(source), GetPlayerRoutingBucket(source)
    local seen = {}
    for other, pa in pairs(Gear.worn()) do
        local w, at = wearers[other], FW.coords(other)
        if w and at and base then
            local distance = #(at - base)
            local r = GetPlayerRoutingBucket(other) == bucket and distance <= cfg.range and row(other, pa, w, distance)
            if not r and v.seen[other] then
                r = v.seen[other]       -- letzter bekannter Stand, kein Funk mehr
                r.state = 'lost'
            end
            if r then
                seen[other] = r
                rows[#rows + 1] = r
            end
        end
    end
    v.seen = seen
    table.sort(rows, function(a, b)
        if a.state ~= b.state then return ORDER[a.state] < ORDER[b.state] end
        if a.bar ~= b.bar then return a.bar < b.bar end
        return a.id < b.id
    end)
    return rows
end

local function mayView(source, truckNet)
    if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
    if Inv.has(source, items.board) then return true end
    local entity = truckNet and FW.vehicle(truckNet)
    if entity and FW.truckConfig(entity) and FW.near(source, GetEntityCoords(entity), cfg.truckRange) then return true end
    return false, 'Dafür brauchst du die Überwachungstafel oder ein Löschfahrzeug in der Nähe.'
end

local function close(source, text)
    if not viewers[source] then return end
    viewers[source] = nil
    if GetPlayerName(source) then
        TriggerClientEvent('ms_firejob:pa:board', source, nil)
        FW.notify(source, 'inform', text)
    end
end

-- Darf der Spieler gerade über die Tafel auf dieses Gerät zugreifen?
local function reachable(source, target)
    local v = viewers[source]
    target = math.tointeger(tonumber(target) or 0)
    if not v or not mayView(source, v.truck) then return nil, 'Öffne erst die Überwachungstafel.' end
    if not wearers[target] or not v.seen[target] or v.seen[target].state == 'lost' then return nil, 'Zu diesem Gerät besteht kein Funk.' end
    return target
end

local function withdraw(source, target)
    FW.notify(target, 'error', ('%s: Sofort zurückziehen!'):format(Bridge.name(source)), 'Rückzug')
    TriggerClientEvent('ms_firejob:sound', target, 'withdraw', 1.0)
end

FW.on('monitor', {
    open = function(source, truckNet)
        local ok, reason = mayView(source, truckNet)
        if not ok then return false, reason end
        local v = viewers[source] or { seen = {} }
        v.truck, v.mark = truckNet, nil
        viewers[source] = v
        local rows = rowsFor(source, v)
        TriggerClientEvent('ms_firejob:pa:board', source, rows)
        return true, rows
    end,

    close = function(source)
        close(source, 'Überwachungstafel ausgeblendet.')
        return true
    end,

    team = function(source, target, team)
        local id, reason = reachable(source, target)
        if not id then return false, reason end
        if team ~= nil and not Util.has(cfg.teams, team) then return false end
        teams[id] = team
        FW.notify(id, 'inform', team and ('Du bist jetzt im %s.'):format(team) or 'Du bist keinem Trupp mehr zugeteilt.', 'Atemschutz')
        return true, 'Trupp eingetragen.'
    end,

    withdraw = function(source, target)
        if target ~= 'all' then
            local id, reason = reachable(source, target)
            if not id then return false, reason end
            withdraw(source, id)
            return true, 'Rückzug befohlen.'
        end
        local v, n = viewers[source], 0
        for id in pairs(v and v.seen or {}) do
            if id ~= source and reachable(source, id) then
                withdraw(source, id)
                n = n + 1
            end
        end
        return n > 0, n > 0 and ('Rückzug an %d Personen befohlen.'):format(n) or 'Es ist niemand im Funkbereich.'
    end,

    -- Taste am eigenen Gerät
    ack = function(source)
        local w = wearers[source]
        if not w or not w.stage then return false end
        if down(source, GetPlayerPed(source)) then return false end
        w.still = os.time()
        setStage(source, w, nil, ('%s ist wohlauf.'):format(Bridge.name(source)))
        return true
    end,

    -- Notfallknopf
    mayday = function(source)
        local w = wearers[source]
        if not w then return false, 'Du trägst kein Atemschutzgerät.' end
        if w.stage == 'alarm' then return false, 'Der Alarm läuft schon.' end
        setStage(source, w, 'alarm', 'Notfallknopf gedrückt')
        return true, 'Mayday abgesetzt. Hilfe ist alarmiert.'
    end,

    -- Kollege vor Ort stellt den Alarm ab. Er kommt erst wieder, wenn sich die Person danach bewegt hat.
    reset = function(source, target)
        target = math.tointeger(tonumber(target) or 0)
        local w = wearers[target]
        if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
        if not w or w.stage ~= 'alarm' then return false, 'Dort läuft kein Alarm.' end
        if target == source or not FW.near(source, FW.coords(target), 4.0) then return false, 'Du bist zu weit weg.' end
        w.muted, w.still = true, os.time()
        setStage(target, w, nil, ('%s wurde von %s gefunden.'):format(Bridge.name(target), Bridge.name(source)))
        return true
    end,
})

FW.item(items.board, function(source)
    if not FW.isFire(source) then return FW.notify(source, 'error', 'Damit kannst du nichts anfangen.') end
    TriggerClientEvent('ms_firejob:pa:menu', source)
end)

local function tick()
    local worn = Gear.worn()
    for source in pairs(wearers) do
        if not worn[source] then forget(source, 'Atemschutzgerät abgelegt.') end
    end
    for source in pairs(worn) do
        wearers[source] = wearers[source] or {}
        watch(source, wearers[source])
    end
    for source, v in pairs(viewers) do
        if not mayView(source, v.truck) then
            close(source, 'Die Verbindung zur Überwachungstafel ist weg.')
        else
            local rows, mark = rowsFor(source, v), {}
            for i, r in ipairs(rows) do mark[i] = ('%d|%s|%d|%d|%d|%s|%d'):format(r.id, r.team or '', r.bar, r.left, r.used, r.state, r.distance // 5) end
            mark = table.concat(mark, ';')
            if mark ~= v.mark then
                v.mark = mark
                TriggerClientEvent('ms_firejob:pa:board', source, rows)
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(1000)
        local ok, err = pcall(tick)
        if not ok then print(('^1[ms_firejob] Atemschutzüberwachung: %s^0'):format(err)) end
    end
end)

AddEventHandler('playerDropped', function()
    local source = source
    forget(source, 'Funkkontakt verloren.')
    viewers[source], teams[source] = nil, nil
end)
