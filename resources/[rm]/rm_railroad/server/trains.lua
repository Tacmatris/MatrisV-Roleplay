--[[
    rm_railroad :: server/trains.lua
    Zuege im Spielerdienst: anfordern am Depot (rail.conduct, im Dienst), Spawn ueber Einmal-Token (Client erzeugt den
    Missionszug, der Server prueft Netz-ID, Besitzer, Fahrzeugtyp, Lok-Modell und Ort), Halt-Erkennung an den Bahnsteigen,
    Abbau bei Rueckgabe, Dienstende oder Abwesenheit. Sendungen eines abgebauten Zuges gehen an ihren Ursprungsbahnhof zurueck.
]]

local R = Rail
local C = Config
local L = RailLogic
local T = C.Trains

local function now() return os.time() end

local engineHashes = {}
for _, m in ipairs(T.EngineModels) do engineHashes[GetHashKey(m)] = true end

local function trainEntity(netId)
    netId = math.tointeger(tonumber(netId))
    if not netId then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    return ent
end
R.TrainEntity = trainEntity

function R.TrainOf(src)
    local cid = R.Cid(src)
    for netId, t in pairs(R.Trains) do
        if t.cid == cid then return netId, t end
    end
    return nil
end

--- Zug steht am Bahnsteig von stationId? Rueckgabe: true | false, Grund
function R.TrainAt(netId, stationId)
    local ent = trainEntity(netId)
    if not ent then return false, 'no_train' end
    local st = R.Station(stationId)
    if not st then return false, 'invalid_station' end
    local p = st.platform
    if #(GetEntityCoords(ent) - vector3(p.x, p.y, p.z)) > T.PlatformRadius then return false, 'train_not_here' end
    if RM.EntitySpeed(ent) > T.StopSpeed then return false, 'train_moving' end
    return true
end

function R.TrainView(src)
    local netId, t = R.TrainOf(src)
    if not netId then return nil end
    local ln = R.Line(t.line)
    local ent = trainEntity(netId)
    local loaded = L.Int(MySQL.scalar.await("SELECT COUNT(*) FROM rm_rail_consignments WHERE train_net = ? AND status = 'loaded'", { netId }))
    return { netId = netId, line = t.line, lineLabel = ln and ln.label or t.line, station = t.lastStation, stationLabel = t.lastStation and R.StationLabel(t.lastStation) or nil,
        moving = ent ~= nil and RM.EntitySpeed(ent) > T.StopSpeed, loaded = loaded, since = t.spawnedAt }
end

--- Zug abbauen. why: Grund fuer Log/Hinweis
function R.RemoveTrain(netId, why)
    local t = R.Trains[netId]
    if not t then return end
    R.Trains[netId] = nil
    local n = MySQL.update.await([[UPDATE rm_rail_consignments SET status = 'pending', at_station = from_station, train_net = 0, eta = ?, updated_at = ?
        WHERE train_net = ? AND status = 'loaded']], { now() + C.Freight.WaitHours * 3600, now(), netId })
    if (n or 0) > 0 then RM.Log('INFO', 'rm_railroad: %d Sendung(en) aus Zug %d zurueck an den Ursprung (%s).', n, netId, tostring(why)) end
    local ent = trainEntity(netId)
    local owner = ent and NetworkGetEntityOwner(ent) or nil
    if owner and owner > 0 then TriggerClientEvent(GetCurrentResourceName() .. ':deleteTrain', owner, netId) end
    if t.src and GetPlayerName(t.src) and t.src ~= owner then TriggerClientEvent(GetCurrentResourceName() .. ':deleteTrain', t.src, netId) end
    SetTimeout(4000, function()
        local e = trainEntity(netId)
        if e then DeleteEntity(e) end
    end)
    R.Log('train_end', t.line, t.lastStation, t.cid, tostring(why), 0)
    R.PublishTrains()
end

R.Callback('requestTrain', function(src, lineId)
    if not T.Enabled then return false, 'disabled' end
    local line = type(lineId) == 'string' and R.Line(lineId) or nil
    if not line or not line.train then return false, 'unknown_line' end
    if not R.Has(src, C.Caps.Conduct) then return false, 'no_capability' end
    if not R.OnDuty(src) then return false, 'not_on_duty' end
    if R.IsClosed(line.id) then return false, 'line_closed' end
    local depot = R.Station(line.depot)
    local pos = RM.GetCoords(src)
    local p = depot.platform
    if not pos or #(pos - vector3(p.x, p.y, p.z)) > T.DepotRadius then return false, 'not_at_depot' end
    if R.TrainOf(src) then return false, 'already_driving' end
    local active = 0
    for _, t in pairs(R.Trains) do
        active = active + 1
        if t.line == line.id then return false, 'line_busy' end
    end
    for _, pnd in pairs(R.Pending) do
        if pnd.line == line.id and pnd.expires > now() then return false, 'line_busy' end
    end
    if active >= T.MaxActive then return false, 'too_many_trains' end
    if not RM.Cooldown(src, 'rail_train', T.RequestCooldownMinutes * 60000) then return false, 'cooldown' end
    local token = RM.Crypto.Token()
    R.Pending[token] = { src = src, cid = R.Cid(src), line = line.id, expires = now() + T.SpawnTimeoutSeconds }
    R.Audit(src, 'train_requested', { line = line.id })
    return true, { token = token, config = line.train.config, maxSpeed = line.train.maxSpeed or 18.0,
        coords = { x = p.x, y = p.y, z = p.z, h = p.w }, steps = T.SpeedSteps }
end, { rate = 3, window = 10000 })

R.Callback('trainSpawned', function(src, token, netId)
    local p = type(token) == 'string' and R.Pending[token] or nil
    if not p or p.src ~= src then return false, 'invalid_token' end
    R.Pending[token] = nil
    if p.expires < now() then return false, 'timeout' end
    local ent = trainEntity(netId)
    if not ent then return false, 'invalid_entity' end
    netId = math.tointeger(tonumber(netId))
    if GetEntityType(ent) ~= 2 then return false, 'invalid_entity' end
    if NetworkGetEntityOwner(ent) ~= src then return false, 'not_owner' end
    if not engineHashes[GetEntityModel(ent)] then
        R.Audit(src, 'train_model_rejected', { model = GetEntityModel(ent) }, 2)
        return false, 'invalid_model'
    end
    local line = R.Line(p.line)
    local depot = R.Station(line.depot)
    if #(GetEntityCoords(ent) - vector3(depot.platform.x, depot.platform.y, depot.platform.z)) > T.PlatformRadius then return false, 'invalid_position' end
    if R.Trains[netId] then return false, 'already_registered' end
    for _, t in pairs(R.Trains) do if t.line == line.id or t.cid == p.cid then return false, 'line_busy' end end
    R.Trains[netId] = { line = line.id, src = src, cid = p.cid, name = R.Name(src), spawnedAt = now(), lastStation = line.depot, lastSeen = now() }
    Entity(ent).state:set('rm_train', { line = line.id, cid = p.cid }, true)
    R.Log('train_start', line.id, line.depot, p.cid, 'Zug eingesetzt', 0)
    R.Audit(src, 'train_spawned', { line = line.id, net = netId })
    R.PublishTrains()
    return true, { netId = netId }
end, { rate = 4, window = 10000 })

R.Callback('returnTrain', function(src)
    local netId = R.TrainOf(src)
    if not netId then return false, 'no_train' end
    R.RemoveTrain(netId, 'returned')
    R.Audit(src, 'train_returned', { net = netId })
    return true, { view = R.View(src) }
end, { rate = 3, window = 10000 })

-- Ueberwachung der Zuege (nur wenn welche fahren): Halt am Bahnsteig, Lokfuehrer anwesend
CreateThread(function()
    while true do
        Wait(T.PollSeconds * 1000)
        if R.Ready and next(R.Trains) then
            local changed = false
            for netId, t in pairs(R.Trains) do
                local ent = trainEntity(netId)
                if not ent then
                    R.RemoveTrain(netId, 'entity_gone')
                else
                    local here = GetEntityCoords(ent)
                    local speed = RM.EntitySpeed(ent)
                    local line = R.Line(t.line)
                    if speed <= T.StopSpeed then
                        for _, sid in ipairs(line.stations) do
                            local p = R.Station(sid).platform
                            if #(here - vector3(p.x, p.y, p.z)) <= T.PlatformRadius and t.lastStation ~= sid then
                                t.lastStation = sid
                                changed = true
                                R.Log('stop', t.line, sid, t.cid, 'Halt', 0)
                            end
                        end
                    end
                    local present = t.src and GetPlayerName(t.src) and R.Cid(t.src) == t.cid and R.OnDuty(t.src)
                    if present then
                        local pp = RM.GetCoords(t.src)
                        present = pp ~= nil and #(pp - here) <= 300.0
                    end
                    if present then
                        t.lastSeen = now()
                    elseif now() - t.lastSeen > T.AbandonMinutes * 60 then
                        R.RemoveTrain(netId, 'abandoned')
                    end
                end
            end
            if changed then R.PublishTrains() end
        end
        for token, p in pairs(R.Pending) do
            if p.expires < now() then R.Pending[token] = nil end
        end
    end
end)

-- Lokfuehrer kommt nach Verbindungsabbruch zurueck: Zug weiter zuordnen
AddEventHandler('rm:playerLoaded', function(src, pub)
    local cid = type(pub) == 'table' and pub.cid or nil
    if not cid then return end
    for _, t in pairs(R.Trains) do
        if t.cid == cid then t.src = src end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for netId in pairs(R.Trains) do
        local ent = trainEntity(netId)
        if ent then DeleteEntity(ent) end
    end
    MySQL.update.await([[UPDATE rm_rail_consignments SET status = 'pending', at_station = from_station, train_net = 0, eta = ?, updated_at = ?
        WHERE status = 'loaded']], { now() + C.Freight.WaitHours * 3600, now() })
end)
