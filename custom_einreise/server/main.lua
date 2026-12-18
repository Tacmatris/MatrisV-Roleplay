--[[
    custom_einreise – Server
    • Routing-Bucket-Verwaltung (eindeutige Dimension 10–100 pro Spieler)
    • Einreise-Status & Checkpoints in der Datenbank (Disconnect-/Crash-Schutz)
    • Serverseitige Validierung aller Phasenwechsel (Reihenfolge, Zeit, Position)
    • Item-Vergabe über ox_inventory, Willkommenspaket, Admin-Befehle
    • Illegale Einreise: Pablo (Startausrüstung, Autoschlüssel), Abschluss beim Einsteigen in Pablos Auto
    • Easter Egg: Benno meldet Pablos Auto gegen 1000$ (Bank) auf den Spieler an
]]

local Sessions = {} -- [src] = Session der laufenden Einreise
local UsedBuckets = {} -- [bucket] = src
local LastBucket = {} -- [src] = zuletzt von uns vergebener Bucket
local NewCharacters = {} -- [src] = charId (Framework hat einen neuen Charakter gemeldet)
local AdminGranted = {} -- [src] = charId (Admin hat den Start freigegeben)
local RateLimits = {} -- [src] = { [key] = GetGameTimer() }
local EasterEggs = {} -- [src] = { netId, charId, model, registered, test } Pablos Auto nach der Einreise

local DefaultLockdown = GetConvar('sv_entityLockdown', 'inactive')

---------------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------------

local function log(src, message)
    Utils.Debug(('[%s] %s'):format(tostring(src), message))
    if Config.Logging.Enabled then
        lib.logger(src, 'custom_einreise', message)
    end
end

local function violation(src, message)
    Utils.Warn(('Spieler %s (%s): %s'):format(tostring(src), GetPlayerName(src) or '?', message))
    if Config.Logging.Enabled then
        lib.logger(src, 'custom_einreise_violation', message)
    end
end

local function isConnected(src)
    return src and GetPlayerName(src) ~= nil
end

local function rateLimited(src, key, ms)
    local now = GetGameTimer()
    local limits = RateLimits[src]
    if not limits then
        limits = {}
        RateLimits[src] = limits
    end
    local last = limits[key]
    if last and now - last < ms then return true end
    limits[key] = now
    return false
end

local function decodeData(raw)
    if type(raw) ~= 'string' or raw == '' then return {} end
    local ok, data = pcall(json.decode, raw)
    return (ok and type(data) == 'table') and data or {}
end

---------------------------------------------------------------------------
-- Datenbank
---------------------------------------------------------------------------

local DB = {}

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `custom_einreise` (
            `identifier` VARCHAR(80) NOT NULL,
            `status` VARCHAR(16) NOT NULL DEFAULT 'in_progress',
            `path` VARCHAR(16) DEFAULT NULL,
            `checkpoint` VARCHAR(32) NOT NULL DEFAULT 'start',
            `data` LONGTEXT DEFAULT NULL,
            `started_at` TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
            `updated_at` TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            `completed_at` TIMESTAMP NULL DEFAULT NULL,
            PRIMARY KEY (`identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
end)

function DB.Get(charId)
    return MySQL.single.await('SELECT `status`, `path`, `checkpoint`, `data` FROM `custom_einreise` WHERE `identifier` = ? LIMIT 1', { charId })
end

function DB.Create(charId)
    MySQL.insert.await('INSERT IGNORE INTO `custom_einreise` (`identifier`, `status`, `checkpoint`, `data`) VALUES (?, ?, ?, ?)', {
        charId, 'in_progress', 'start', '{}',
    })
end

function DB.Save(session)
    if session.test then return end -- Testläufe werden nicht gespeichert
    MySQL.update('UPDATE `custom_einreise` SET `path` = ?, `checkpoint` = ?, `data` = ? WHERE `identifier` = ?', {
        session.path, session.checkpoint, json.encode(session.data), session.charId,
    })
end

function DB.Complete(charId, path, data)
    MySQL.update.await('UPDATE `custom_einreise` SET `status` = ?, `path` = ?, `data` = ?, `completed_at` = CURRENT_TIMESTAMP WHERE `identifier` = ?', {
        'completed', path, json.encode(data or {}), charId,
    })
end

function DB.Delete(charId)
    MySQL.update.await('DELETE FROM `custom_einreise` WHERE `identifier` = ?', { charId })
end

---------------------------------------------------------------------------
-- Routing Buckets
---------------------------------------------------------------------------

local function allocateBucket(src)
    local occupied, playerIds = {}, {}
    for _, playerId in ipairs(GetPlayers()) do
        occupied[GetPlayerRoutingBucket(playerId)] = true
        playerIds[tonumber(playerId)] = true
    end

    local min, max = Config.Buckets.Min, Config.Buckets.Max
    local range = max - min + 1
    local offset = math.random(0, range - 1)
    -- 1. Durchgang meidet Buckets, die einer Spieler-ID entsprechen (viele Multichar-/Instanz-Scripts nutzen
    --    "Bucket = Spieler-ID"), 2. Durchgang nimmt notfalls jeden freien Bucket im Bereich
    for pass = 1, 2 do
        for i = 0, range - 1 do
            local bucket = min + (offset + i) % range
            if not UsedBuckets[bucket] and not occupied[bucket] and (pass == 2 or not playerIds[bucket]) then
                UsedBuckets[bucket] = src
                SetRoutingBucketPopulationEnabled(bucket, not Config.Buckets.DisablePopulation)
                SetRoutingBucketEntityLockdownMode(bucket, Config.Buckets.LockdownMode)
                return bucket
            end
        end
    end
    return nil
end

-- Löscht alle Entities in einer (exklusiv von uns genutzten) Dimension, außer Spieler-Peds
local function sweepBucket(bucket)
    local lists = { GetAllVehicles(), GetAllPeds(), GetAllObjects() }
    for _, list in ipairs(lists) do
        for _, entity in ipairs(list) do
            if DoesEntityExist(entity) and GetEntityRoutingBucket(entity) == bucket then
                if not (GetEntityType(entity) == 1 and IsPedAPlayer(entity)) then
                    DeleteEntity(entity)
                end
            end
        end
    end
end

local function releaseBucket(bucket)
    if not bucket then return end
    sweepBucket(bucket)
    UsedBuckets[bucket] = nil
    SetRoutingBucketPopulationEnabled(bucket, true)
    SetRoutingBucketEntityLockdownMode(bucket, DefaultLockdown)
end

---------------------------------------------------------------------------
-- Sessions
---------------------------------------------------------------------------

local function deleteSessionEntities(session)
    for _, netId in ipairs(session.entities) do
        local entity = NetworkGetEntityFromNetworkId(netId)
        if entity and entity ~= 0 and DoesEntityExist(entity) and GetEntityRoutingBucket(entity) == session.bucket then
            DeleteEntity(entity)
        end
    end
    session.entities = {}
end

-- opts.resetBucket = Spieler zurück in Bucket 0 setzen
local function endSession(src, opts)
    local session = Sessions[src]
    if not session then return end
    Sessions[src] = nil
    deleteSessionEntities(session)
    if opts and opts.resetBucket and isConnected(src) then
        SetPlayerRoutingBucket(src, 0)
    end
    releaseBucket(session.bucket)
    log(src, ('Session beendet (%s)'):format(opts and opts.reason or 'unbekannt'))
end

local function buildResponse(session, resumed)
    local response = {
        ok = true,
        checkpoint = session.checkpoint,
        path = session.path,
        bucket = session.bucket,
        resumed = resumed == true,
        test = session.test == true,
        testPath = session.testPath,
    }
    if session.checkpoint == 'legal_jet' then
        local duration = Config.Legal.Flight.Duration / 1000
        local started = session.data.flightStartedAt or os.time()
        response.flightRemaining = session.skipFlight and 0 or math.max(0, duration - (os.time() - started)) * 1000
    elseif session.checkpoint == 'illegal_pablo' then
        local rewards = session.data.rewards or {}
        response.pabloItems = rewards.pablo_items == true
        response.pabloKey = session.data.pabloKey == true
    end
    return response
end

local function canStartFresh(src, charId)
    if NewCharacters[src] == charId or AdminGranted[src] == charId then return true end
    return Bridge.AllowUnflaggedStart()
end

---------------------------------------------------------------------------
-- Positionsprüfung (Anker je Checkpoint)
---------------------------------------------------------------------------

local Anchors = {
    legal_taxi = { coords = Config.Angel.Coords, radius = 120.0 },
    illegal_chair = { coords = Config.Angel.Coords, radius = 120.0 },
    legal_airfield = { coords = Config.Legal.Taxi.Arrival, radius = 150.0 },
    legal_jet = { coords = Config.Legal.Airfield.Luxor.Coords, radius = 120.0 },
    illegal_boat = { coords = Config.Illegal.Chair.Coords, radius = 250.0 },
    illegal_beach = { coords = Config.Illegal.Dock.Boat.Coords, radius = Config.Security.BoatSinkMaxDistance },
    -- größerer Radius, weil die Velum beim Start schon ein Stück die Piste entlangrollt
    illegal_plane = { coords = Config.Illegal.Plane.Coords, radius = Config.Illegal.Plane.Takeoff.Enabled and 800.0 or 150.0 },
}

local function validatePosition(src, anchor)
    if not Config.Security.ValidatePositions or not anchor then return true end
    local target = vector3(anchor.coords.x, anchor.coords.y, anchor.coords.z)
    local deadline = GetGameTimer() + Config.Security.PositionTimeout
    repeat
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 and DoesEntityExist(ped) and #(GetEntityCoords(ped) - target) <= anchor.radius then
            return true
        end
        Wait(250)
    until GetGameTimer() > deadline
    return false
end

---------------------------------------------------------------------------
-- Belohnungen
---------------------------------------------------------------------------

local function addItem(src, item, count, metadata)
    if not exports.ox_inventory:CanCarryItem(src, item, count, metadata) then
        Bridge.Notify(src, ('Dein Inventar ist zu voll für %sx %s'):format(count, item), 'error')
    end
    local success, response = exports.ox_inventory:AddItem(src, item, count, metadata)
    if not success then
        Utils.Warn(('Item "%s" konnte nicht an %s vergeben werden: %s'):format(item, src, tostring(response)))
    end
    return success
end

local function giveIdCard(src, item, count)
    local mode = Config.IdCard.Mode
    if mode == 'um-idcard' and GetResourceState('um-idcard') == 'started' then
        exports['um-idcard']:CreateMetaLicense(src, item)
        return true
    elseif mode == 'bl_idcard' and GetResourceState('bl_idcard') == 'started' then
        exports.bl_idcard:createLicense(src, item)
        return true
    end

    local metadata
    if mode == 'ox' then
        local info = Bridge.GetCharInfo(src)
        if info then
            local name = (('%s %s'):format(info.firstname or '', info.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
            local sex = (info.sex == 'f' or info.sex == 'F' or info.sex == 1) and 'Weiblich' or 'Männlich'
            metadata = {
                firstname = info.firstname,
                lastname = info.lastname,
                dateofbirth = info.dateofbirth,
                sex = info.sex,
                height = info.height,
                description = ('Name: %s  \nGeburtsdatum: %s  \nGeschlecht: %s'):format(name, tostring(info.dateofbirth or '-'), sex),
            }
        end
    end
    return addItem(src, item, count, metadata)
end

local function rewardsEnabled(session)
    return not session.test or Config.TestCommands.GiveRewards == true
end

local function giveRewardList(src, session, list, prefix)
    session.data.rewards = session.data.rewards or {}
    for _, entry in ipairs(list) do
        local key = prefix .. entry.item
        local count = entry.count or 1
        if not session.data.rewards[key] then
            local given
            if entry.idcard then
                given = giveIdCard(src, entry.item, count)
            else
                given = addItem(src, entry.item, count)
            end
            if given then session.data.rewards[key] = true end
        elseif entry.ensure then
            session.data.ensureCount = (session.data.ensureCount or 0) + 1
            if session.data.ensureCount <= 3 and exports.ox_inventory:GetItemCount(src, entry.item) < 1 then
                addItem(src, entry.item, count)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Pablos Auto
---------------------------------------------------------------------------

local function unsignedHash(hash)
    return hash and (hash % 0x100000000) or nil
end

-- Modellname von Pablos Auto (Model oder FallbackModel), nil = kein Pablo-Auto
local function pabloModelName(vehicle)
    local cfg = Config.Illegal.Pablo.Vehicle
    local model = unsignedHash(GetEntityModel(vehicle))
    for _, name in ipairs({ cfg.Model, cfg.FallbackModel }) do
        if name and unsignedHash(GetHashKey(name)) == model then return name end
    end
    return nil
end

-- Fahrzeug der Session (vom Client gespawnt und bei uns registriert)
local function sessionVehicle(session, netId)
    if type(netId) ~= 'number' then return nil end
    for i, id in ipairs(session.entities) do
        if id == netId then
            local vehicle = NetworkGetEntityFromNetworkId(netId)
            if vehicle ~= 0 and DoesEntityExist(vehicle) and GetEntityType(vehicle) == 2 then return vehicle, i end
            return nil
        end
    end
    return nil
end

-- Beim Abschluss: Pablos Auto mit dem Spieler in Bucket 0 umziehen (wird dadurch nicht gelöscht)
local function takePabloVehicle(src, session, netId)
    local vehicle, index = sessionVehicle(session, netId)
    if not vehicle then return nil end
    local modelName = pabloModelName(vehicle)
    if not modelName then return nil end
    -- Der Sitzplatz wird mit kurzer Verzögerung synchronisiert → bis zu 2 s darauf warten
    local deadline = GetGameTimer() + 2000
    while GetVehiclePedIsIn(GetPlayerPed(src), false) ~= vehicle do
        if GetGameTimer() > deadline or Sessions[src] ~= session or not DoesEntityExist(vehicle) then return nil end
        Wait(100)
    end
    table.remove(session.entities, index)
    SetEntityRoutingBucket(vehicle, 0)
    Entity(vehicle).state:set('einreiseEgg', src, true)
    EasterEggs[src] = { netId = netId, charId = session.charId, model = modelName, registered = false, test = session.test == true }
    return netId
end

local function generatePlate(prefix)
    prefix = tostring(prefix or ''):upper():gsub('[^%w]', ''):sub(1, 6)
    local digits = 8 - #prefix
    for _ = 1, 50 do
        local plate = prefix
        for _ = 1, digits do plate = plate .. tostring(math.random(0, 9)) end
        if not Bridge.IsPlateTaken(plate) then return plate end
    end
    return nil
end

---------------------------------------------------------------------------
-- Framework-Events
---------------------------------------------------------------------------

-- ESX meldet neue Charaktere über isNew → Einreise wird sofort in der DB angelegt (Crash-Schutz)
AddEventHandler('esx:playerLoaded', function(playerId, xPlayer, isNew)
    if not isNew or not xPlayer or not xPlayer.identifier then return end
    local charId = xPlayer.identifier
    NewCharacters[playerId] = charId
    log(playerId, ('Neuer Charakter %s'):format(charId))
    if Config.Start.AutoStartOnNewCharacter then
        CreateThread(function()
            if not DB.Get(charId) then DB.Create(charId) end
        end)
    end
end)

local function onLogout(src)
    endSession(src, { reason = 'logout' })
    NewCharacters[src] = nil
    AdminGranted[src] = nil
    EasterEggs[src] = nil
end

AddEventHandler('esx:playerLogout', function(playerId) onLogout(playerId) end)
AddEventHandler('QBCore:Server:OnPlayerUnload', function(src) onLogout(src) end)

AddEventHandler('playerDropped', function()
    local src = source
    endSession(src, { reason = 'disconnect' })
    NewCharacters[src] = nil
    AdminGranted[src] = nil
    LastBucket[src] = nil
    RateLimits[src] = nil
    EasterEggs[src] = nil
end)

---------------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------------

lib.callback.register('custom_einreise:server:getStatus', function(src)
    local charId = Bridge.GetCharId(src)
    if not charId then return { status = 'none' } end

    local session = Sessions[src]
    if session and session.charId ~= charId then
        endSession(src, { reason = 'charakterwechsel' })
        session = nil
    end

    -- Spieler hängt noch in einem alten Einreise-Bucket (z. B. nach /relog) → zurück in Bucket 0
    if not session and LastBucket[src] and GetPlayerRoutingBucket(src) == LastBucket[src] then
        SetPlayerRoutingBucket(src, 0)
        LastBucket[src] = nil
    end

    if session then
        return { status = 'in_progress', checkpoint = session.checkpoint, active = true }
    end

    local row = DB.Get(charId)
    if row then
        return { status = row.status, checkpoint = row.checkpoint }
    end
    if NewCharacters[src] == charId and Config.Start.AutoStartOnNewCharacter then
        return { status = 'in_progress', checkpoint = 'start', isNew = true }
    end
    return { status = 'none' }
end)

lib.callback.register('custom_einreise:server:begin', function(src, reason)
    if rateLimited(src, 'begin', 2000) then return { ok = false, reason = 'rate' } end

    local charId = Bridge.GetCharId(src)
    if not charId then return { ok = false, reason = 'not_loaded' } end

    local session = Sessions[src]
    if session then
        if session.charId == charId then
            return buildResponse(session, true)
        end
        endSession(src, { reason = 'charakterwechsel' })
    end

    local row = DB.Get(charId)
    if row and row.status == 'completed' then
        return { ok = false, reason = 'completed' }
    end

    local resumed = row ~= nil and row.checkpoint ~= 'start'
    if not row then
        if not canStartFresh(src, charId) then
            violation(src, ('Einreise-Start ohne Freigabe (Grund: %s)'):format(tostring(reason)))
            return { ok = false, reason = 'not_allowed' }
        end
        DB.Create(charId)
        row = { status = 'in_progress', checkpoint = 'start', data = '{}' }
    end

    local checkpoint = Utils.IsCheckpoint(row.checkpoint) and row.checkpoint or 'start'
    local bucket = allocateBucket(src)
    if not bucket then
        Utils.Warn('Kein freier Routing Bucket verfügbar!')
        return { ok = false, reason = 'no_bucket' }
    end

    session = {
        src = src,
        charId = charId,
        bucket = bucket,
        checkpoint = checkpoint,
        path = Utils.CheckpointPath[checkpoint],
        data = decodeData(row.data),
        checkpointAt = os.time(),
        startedAt = os.time(),
        entities = {},
    }

    -- Flug fortsetzen: Restzeit, aber mindestens MinResumeTime
    if checkpoint == 'legal_jet' then
        local duration = Config.Legal.Flight.Duration / 1000
        local minRemaining = Config.Legal.Flight.MinResumeTime / 1000
        local started = session.data.flightStartedAt or os.time()
        if duration - (os.time() - started) < minRemaining then
            session.data.flightStartedAt = os.time() - (duration - minRemaining)
        end
    end

    Sessions[src] = session
    LastBucket[src] = bucket
    NewCharacters[src] = nil
    AdminGranted[src] = nil
    SetPlayerRoutingBucket(src, bucket)
    DB.Save(session)

    log(src, ('Einreise %s bei Checkpoint "%s" in Bucket %d'):format(resumed and 'fortgesetzt' or 'gestartet', checkpoint, bucket))
    return buildResponse(session, resumed)
end)

lib.callback.register('custom_einreise:server:checkpoint', function(src, checkpoint)
    local session = Sessions[src]
    if not session then return { ok = false, reason = 'no_session' } end
    if rateLimited(src, 'checkpoint', Config.Security.RateLimit) then return { ok = false, reason = 'rate' } end

    if type(checkpoint) ~= 'string' or not Utils.CanTransition(session.checkpoint, checkpoint) then
        violation(src, ('Ungültiger Checkpoint-Wechsel %s → %s'):format(tostring(session.checkpoint), tostring(checkpoint)))
        return { ok = false, reason = 'invalid_transition', checkpoint = session.checkpoint }
    end

    -- Testlauf: nur der getestete Weg ist erlaubt
    if session.testPath and Utils.CheckpointPath[checkpoint] ~= session.testPath then
        return { ok = false, reason = 'test_path', checkpoint = session.checkpoint }
    end

    local minSeconds = Config.Security.MinSecondsBetween[checkpoint]
    if minSeconds and os.time() - session.checkpointAt < minSeconds then
        violation(src, ('Checkpoint "%s" zu schnell erreicht'):format(checkpoint))
        return { ok = false, reason = 'too_fast', checkpoint = session.checkpoint }
    end

    if not validatePosition(src, Anchors[checkpoint]) then
        violation(src, ('Position passt nicht zum Checkpoint "%s"'):format(checkpoint))
        return { ok = false, reason = 'position', checkpoint = session.checkpoint }
    end

    -- Session könnte während der Positionsprüfung beendet worden sein
    if Sessions[src] ~= session then return { ok = false, reason = 'no_session' } end

    session.checkpoint = checkpoint
    session.path = Utils.CheckpointPath[checkpoint]
    session.checkpointAt = os.time()

    if checkpoint == 'legal_jet' then
        session.data.flightStartedAt = os.time()
    elseif checkpoint == 'illegal_plane' and rewardsEnabled(session) then
        giveRewardList(src, session, Config.Rewards.Illegal, 'illegal_')
    end

    DB.Save(session)
    log(src, ('Checkpoint "%s"'):format(checkpoint))
    return buildResponse(session, false)
end)

-- extra = { vehicle = netId } → illegale Einreise: der Spieler sitzt in Pablos Auto
lib.callback.register('custom_einreise:server:finish', function(src, extra)
    local session = Sessions[src]
    if not session then return { ok = false, reason = 'no_session' } end
    if rateLimited(src, 'finish', 2000) then return { ok = false, reason = 'rate' } end

    local path = Utils.CheckpointPath[session.checkpoint]
    if not path or Utils.FinalCheckpoint[path] ~= session.checkpoint then
        violation(src, ('Abschluss bei falschem Checkpoint "%s"'):format(tostring(session.checkpoint)))
        return { ok = false, reason = 'invalid_state', checkpoint = session.checkpoint }
    end

    local now = os.time()
    if path == 'legal' then
        local required = Config.Legal.Flight.Duration / 1000 - Config.Security.FlightTimeTolerance
        local elapsed = now - (session.data.flightStartedAt or now)
        if not session.skipFlight and elapsed < required then
            violation(src, ('Flug zu früh beendet (%ds von %ds)'):format(elapsed, required))
            return { ok = false, reason = 'too_fast', checkpoint = session.checkpoint }
        end
        if rewardsEnabled(session) then
            giveRewardList(src, session, Config.Rewards.Legal, 'legal_')
        end
    else
        -- Illegal: abgeschlossen wird bei Pablo (Startausrüstung abgeholt, Spieler steigt ins Auto)
        local rewards = session.data.rewards or {}
        if not rewards.pablo_items then
            violation(src, 'Abschluss ohne Startausrüstung von Pablo')
            return { ok = false, reason = 'invalid_state', checkpoint = session.checkpoint }
        end
    end

    -- Pablos Auto (Easter Egg) zieht mit in Bucket 0 um, bevor die Einreise-Dimension geleert wird
    local eggNetId
    if path == 'illegal' and type(extra) == 'table' and extra.vehicle then
        eggNetId = takePabloVehicle(src, session, extra.vehicle)
        if not eggNetId then Utils.Warn(('Spieler %s: Pablos Auto konnte nicht übernommen werden'):format(src)) end
    end

    local test = session.test == true
    if not test then DB.Complete(session.charId, path, session.data) end
    endSession(src, { resetBucket = true, reason = ('abgeschlossen (%s%s)'):format(path, test and ', Test' or '') })
    LastBucket[src] = nil
    log(src, ('Einreise abgeschlossen (%s%s)'):format(path, test and ', Test' or ''))
    return { ok = true, path = path, test = test, vehicle = eggNetId }
end)

---------------------------------------------------------------------------
-- Pablo: Startausrüstung & Autoschlüssel
---------------------------------------------------------------------------

local function nearPablo(src, radius)
    return validatePosition(src, { coords = Config.Illegal.Pablo.Coords, radius = radius or 10.0 })
end

lib.callback.register('custom_einreise:server:pabloItems', function(src)
    local session = Sessions[src]
    if not session or session.checkpoint ~= 'illegal_pablo' then return { ok = false, reason = 'invalid_state' } end
    if rateLimited(src, 'pablo', 1500) then return { ok = false, reason = 'rate' } end
    session.data.rewards = session.data.rewards or {}
    if session.data.rewards.pablo_items then return { ok = false, reason = 'already' } end
    if not nearPablo(src) then
        violation(src, 'Startausrüstung von Pablo aus der Ferne angefordert')
        return { ok = false, reason = 'position' }
    end

    local items = Config.Illegal.Pablo.Items
    local given = rewardsEnabled(session)
    if given then
        for _, entry in ipairs(items) do
            if not exports.ox_inventory:CanCarryItem(src, entry.item, entry.count) then
                return { ok = false, reason = 'full' }
            end
        end
        giveRewardList(src, session, items, 'pablo_')
    end
    session.data.rewards.pablo_items = true
    DB.Save(session)
    log(src, 'Startausrüstung von Pablo erhalten')
    return { ok = true, test = not given }
end)

lib.callback.register('custom_einreise:server:pabloKey', function(src, netId)
    local session = Sessions[src]
    if not session or session.checkpoint ~= 'illegal_pablo' then return { ok = false, reason = 'invalid_state' } end
    if rateLimited(src, 'pablo_key', 1500) then return { ok = false, reason = 'rate' } end
    local rewards = session.data.rewards or {}
    if not rewards.pablo_items then return { ok = false, reason = 'items_first' } end
    if not nearPablo(src) then
        violation(src, 'Autoschlüssel von Pablo aus der Ferne angefordert')
        return { ok = false, reason = 'position' }
    end
    local vehicle = sessionVehicle(session, netId)
    if not vehicle or not pabloModelName(vehicle) then return { ok = false, reason = 'vehicle' } end

    session.data.pabloKey = true
    DB.Save(session)
    local ok, err = pcall(Config.GiveVehicleKeysServer, src, vehicle, GetVehicleNumberPlateText(vehicle), 'pablo')
    if not ok then Utils.Warn(('GiveVehicleKeysServer (Pablo): %s'):format(err)) end
    return { ok = true }
end)

---------------------------------------------------------------------------
-- Easter Egg: Benno meldet Pablos Auto auf den Spieler an
---------------------------------------------------------------------------

lib.callback.register('custom_einreise:server:bennoRegister', function(src, netId, props)
    local cfg = Config.Benno
    if not cfg.Enabled then return { ok = false, reason = 'disabled' } end
    if rateLimited(src, 'benno', 3000) then return { ok = false, reason = 'rate' } end

    local egg = EasterEggs[src]
    if not egg or egg.netId ~= netId then return { ok = false, reason = 'not_egg' } end
    if egg.registered then return { ok = false, reason = 'already' } end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) or pabloModelName(vehicle) ~= egg.model then
        return { ok = false, reason = 'vehicle' }
    end
    local charId = Bridge.GetCharId(src)
    if not charId or charId ~= egg.charId then return { ok = false, reason = 'character' } end

    local benno = vector3(cfg.Coords.x, cfg.Coords.y, cfg.Coords.z)
    if #(GetEntityCoords(GetPlayerPed(src)) - benno) > cfg.InteractDistance + 7.0
        or #(GetEntityCoords(vehicle) - benno) > cfg.InteractDistance + 12.0 then
        return { ok = false, reason = 'distance' }
    end

    -- Testlauf: nichts abbuchen, nichts speichern
    if egg.test then
        egg.registered = true
        Entity(vehicle).state:set('einreiseEggRegistered', true, true)
        return { ok = true, test = true, plate = GetVehicleNumberPlateText(vehicle) }
    end

    if Bridge.GetBankMoney(src) < cfg.Price then return { ok = false, reason = 'money' } end
    local plate = generatePlate(cfg.PlatePrefix)
    if not plate then return { ok = false, reason = 'plate' } end
    if not Bridge.RemoveBankMoney(src, cfg.Price, 'Benno: Fahrzeug angemeldet') then return { ok = false, reason = 'money' } end

    props = type(props) == 'table' and props or {}
    props.plate = plate
    props.model = props.model or GetEntityModel(vehicle)
    local registered, err = Bridge.RegisterOwnedVehicle(src, charId, plate, props, egg.model)
    if not registered then
        Bridge.AddBankMoney(src, cfg.Price, 'Benno: Rückerstattung')
        Utils.Warn(('Benno: Fahrzeug von Spieler %s konnte nicht eingetragen werden: %s'):format(src, tostring(err)))
        return { ok = false, reason = 'database' }
    end

    egg.registered = true
    SetVehicleNumberPlateText(vehicle, plate)
    Entity(vehicle).state:set('einreiseEggRegistered', true, true)
    local ok, keyErr = pcall(Config.GiveVehicleKeysServer, src, vehicle, plate, 'owned')
    if not ok then Utils.Warn(('GiveVehicleKeysServer (Benno): %s'):format(keyErr)) end
    log(src, ('Easter Egg: Pablos Auto (%s) bei Benno angemeldet, Kennzeichen %s'):format(egg.model, plate))
    return { ok = true, plate = plate }
end)

---------------------------------------------------------------------------
-- Netzwerk-Entities registrieren (für sauberes Cleanup bei Disconnect)
---------------------------------------------------------------------------

RegisterNetEvent('custom_einreise:server:trackEntity', function(netId)
    local src = source
    local session = Sessions[src]
    if not session or type(netId) ~= 'number' or #session.entities >= 40 then return end

    local entity = 0
    local deadline = GetGameTimer() + 3000
    while GetGameTimer() < deadline do
        entity = NetworkGetEntityFromNetworkId(netId)
        if entity ~= 0 and DoesEntityExist(entity) then break end
        Wait(100)
    end

    if entity ~= 0 and DoesEntityExist(entity) and Sessions[src] == session and GetEntityRoutingBucket(entity) == session.bucket then
        session.entities[#session.entities + 1] = netId
    end
end)

RegisterNetEvent('custom_einreise:server:vehicleKeys', function(netId)
    local src = source
    local session = Sessions[src]
    if not session or session.checkpoint ~= 'illegal_boat' or type(netId) ~= 'number' then return end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if vehicle == 0 or not DoesEntityExist(vehicle) or GetEntityRoutingBucket(vehicle) ~= session.bucket then return end
    local ok, err = pcall(Config.GiveVehicleKeysServer, src, vehicle, GetVehicleNumberPlateText(vehicle), 'tug')
    if not ok then Utils.Warn(('GiveVehicleKeysServer: %s'):format(err)) end
end)

---------------------------------------------------------------------------
-- Willkommenspaket (ox_inventory Usable-Item)
-- items.lua: server = { export = 'custom_einreise.willkommenspaket' }
---------------------------------------------------------------------------

local function contentsLabel()
    local parts = {}
    for _, entry in ipairs(Config.WelcomePackage.Contents) do
        if entry.item == 'money' then
            parts[#parts + 1] = ('%d$'):format(entry.count)
        else
            local data = exports.ox_inventory:Items(entry.item)
            parts[#parts + 1] = ('%dx %s'):format(entry.count, data and data.label or entry.item)
        end
    end
    return table.concat(parts, ', ')
end

-- Passt der Inhalt ins Inventar? (Gewicht des Pakets selbst wird abgezogen)
local function canOpenPackage(src)
    local totalWeight = 0
    for _, entry in ipairs(Config.WelcomePackage.Contents) do
        if not exports.ox_inventory:CanCarryItem(src, entry.item, entry.count) then
            Bridge.Notify(src, 'Du hast nicht genug Platz im Inventar, um das Paket zu öffnen.', 'error')
            return false
        end
        local itemData = exports.ox_inventory:Items(entry.item)
        totalWeight = totalWeight + ((itemData and itemData.weight or 0) * entry.count)
    end
    local packageData = exports.ox_inventory:Items(Config.WelcomePackage.Item)
    totalWeight = totalWeight - (packageData and packageData.weight or 0)
    if totalWeight > 0 then
        local ok, canCarry = pcall(function()
            return exports.ox_inventory:CanCarryWeight(src, totalWeight)
        end)
        if ok and canCarry == false then
            Bridge.Notify(src, 'Du hast nicht genug Platz im Inventar, um das Paket zu öffnen.', 'error')
            return false
        end
    end
    return true
end

local function givePackageContents(src)
    for _, entry in ipairs(Config.WelcomePackage.Contents) do
        addItem(src, entry.item, entry.count)
    end
    Bridge.Notify(src, ('Willkommenspaket geöffnet: %s'):format(contentsLabel()), 'success')
    log(src, 'Willkommenspaket geöffnet')
end

-- Weg 1 (empfohlen): ox_inventory ruft diesen Export auf (items.lua: server.export), entfernt das Paket selbst
exports('willkommenspaket', function(event, item, inventory, slot, data)
    local src = inventory and inventory.id
    if type(src) ~= 'number' then return false end

    if event == 'usingItem' then
        return canOpenPackage(src)
    end

    if event == 'usedItem' then
        givePackageContents(src)
    end
end)

-- Weg 2 (Fallback): Das Item ist in items.lua ohne server.export/consume eingetragen → ox_inventory reicht die
-- Benutzung an das Framework weiter (ESX.RegisterUsableItem / QBCore CreateUseableItem). Dann hier öffnen.
local opening = {}
local function openPackageFallback(src, slot)
    src = tonumber(src)
    if not src or opening[src] then return end
    opening[src] = true
    local itemName = Config.WelcomePackage.Item
    if exports.ox_inventory:GetItemCount(src, itemName) > 0 and canOpenPackage(src) then
        if exports.ox_inventory:RemoveItem(src, itemName, 1, nil, slot) then
            givePackageContents(src)
        end
    end
    opening[src] = nil
end

CreateThread(function()
    -- Framework ist evtl. noch nicht gestartet → kurz warten
    for _ = 1, 30 do
        if Bridge.RegisterUsableItem(Config.WelcomePackage.Item, openPackageFallback) then return end
        Wait(1000)
    end
end)

---------------------------------------------------------------------------
-- Server-Exports
---------------------------------------------------------------------------

exports('IsInEinreise', function(src) return Sessions[tonumber(src)] ~= nil end)

exports('GetEinreiseCheckpoint', function(src)
    local session = Sessions[tonumber(src)]
    return session and session.checkpoint or nil
end)

-- Startet die Einreise für einen Spieler (z. B. aus einem eigenen Multicharacter heraus)
exports('StartEinreise', function(src)
    src = tonumber(src)
    local charId = src and Bridge.GetCharId(src)
    if not charId then return false end
    AdminGranted[src] = charId
    TriggerClientEvent('custom_einreise:client:start', src)
    return true
end)

---------------------------------------------------------------------------
-- Admin-Befehle
---------------------------------------------------------------------------

local function reply(source, message, notifyType)
    if source == 0 then
        print(('[custom_einreise] %s'):format(message))
    else
        Bridge.Notify(source, message, notifyType)
    end
end

lib.addCommand('einreise', {
    help = 'Einreise verwalten: start | reset | skip | abort | status',
    params = {
        { name = 'aktion', type = 'string', help = 'start | reset | skip | abort | status' },
        { name = 'id', type = 'playerId', help = 'Spieler-ID (leer = du selbst)', optional = true },
    },
    restricted = Config.AdminAce,
}, function(source, args)
    local action = tostring(args.aktion or ''):lower()
    local target = args.id or source
    if not target or target == 0 then
        reply(source, 'Bitte eine Spieler-ID angeben.')
        return
    end

    local charId = Bridge.GetCharId(target)
    if not charId then
        reply(source, ('Spieler %d hat keinen Charakter geladen.'):format(target), 'error')
        return
    end

    if action == 'start' then
        local row = DB.Get(charId)
        if row and row.status == 'completed' then
            reply(source, 'Einreise bereits abgeschlossen. Nutze zuerst /einreise reset.', 'error')
            return
        end
        AdminGranted[target] = charId
        TriggerClientEvent('custom_einreise:client:start', target)
        reply(source, ('Einreise für Spieler %d gestartet.'):format(target), 'success')
    elseif action == 'reset' or action == 'abort' then
        local session = Sessions[target]
        local wasTest = session ~= nil and session.test == true
        endSession(target, { resetBucket = true, reason = 'admin ' .. action })
        LastBucket[target] = nil
        if session then
            TriggerClientEvent('custom_einreise:client:forceStop', target, Config.Legal.Arrival.SpawnCoords)
        end
        if action == 'abort' and wasTest then
            reply(source, ('Testlauf von Spieler %d abgebrochen.'):format(target), 'success')
        elseif action == 'reset' then
            DB.Delete(charId)
            reply(source, ('Einreise-Status von Spieler %d zurückgesetzt.'):format(target), 'success')
        else
            if not DB.Get(charId) then DB.Create(charId) end
            DB.Complete(charId, 'skipped', {})
            reply(source, ('Einreise von Spieler %d abgebrochen und als erledigt markiert.'):format(target), 'success')
        end
    elseif action == 'skip' then
        local session = Sessions[target]
        if not Config.Legal.Flight.AllowAdminSkip or not session or session.checkpoint ~= 'legal_jet' then
            reply(source, 'Skip ist nur während des Fluges (legale Einreise) möglich.', 'error')
            return
        end
        session.skipFlight = true
        TriggerClientEvent('custom_einreise:client:skipFlight', target)
        reply(source, ('Flug von Spieler %d übersprungen.'):format(target), 'success')
    elseif action == 'status' then
        local session = Sessions[target]
        local row = DB.Get(charId)
        reply(source, ('Spieler %d | Status: %s%s | Checkpoint: %s | Pfad: %s | Bucket: %s'):format(
            target,
            row and row.status or 'keine Einreise',
            (session and session.test) and ' (Testlauf aktiv)' or '',
            session and session.checkpoint or (row and row.checkpoint) or '-',
            session and tostring(session.path) or (row and tostring(row.path)) or '-',
            session and tostring(session.bucket) or tostring(GetPlayerRoutingBucket(target))
        ))
    else
        reply(source, 'Unbekannte Aktion. Erlaubt: start | reset | skip | abort | status', 'error')
    end
end)

---------------------------------------------------------------------------
-- Test-Befehle: /testlegalentry & /testillegalentry
-- Eigener Bucket, echter Ablauf, aber keine Datenbank-Einträge (echter Status bleibt unverändert)
---------------------------------------------------------------------------

-- resumed = Checkpoint-Handler positioniert den Spieler selbst | prepare = 'angel': vorher zu Angel teleportieren
local TestStages = {
    legal = {
        order = { 'tuer', 'taxi', 'flugfeld', 'jet', 'ankunft' },
        tuer = { checkpoint = 'start' },
        taxi = { checkpoint = 'legal_taxi', resumed = true },
        flugfeld = { checkpoint = 'legal_airfield', resumed = true },
        jet = { checkpoint = 'legal_jet' },
        ankunft = { checkpoint = 'legal_jet', skipFlight = true },
    },
    illegal = {
        order = { 'tuer', 'entfuehrung', 'stuhl', 'boot', 'strand', 'flug', 'pablo' },
        tuer = { checkpoint = 'start' },
        entfuehrung = { checkpoint = 'illegal_chair', prepare = 'angel' },
        stuhl = { checkpoint = 'illegal_chair', resumed = true },
        boot = { checkpoint = 'illegal_boat', resumed = true },
        strand = { checkpoint = 'illegal_beach' },
        flug = { checkpoint = 'illegal_plane' },
        pablo = { checkpoint = 'illegal_pablo', resumed = true },
    },
}

local function startTestSession(src, path, stageName)
    local stage = TestStages[path][stageName]
    local charId = Bridge.GetCharId(src)
    if not charId then return false, ('Spieler %d hat keinen Charakter geladen'):format(src) end

    -- Laufende Einreise/Testlauf beenden (echte Einreise bleibt in der DB erhalten,
    -- der Client räumt beim Empfang von startTest selbst auf)
    endSession(src, { reason = 'testlauf' })

    local bucket = allocateBucket(src)
    if not bucket then return false, 'kein freier Routing Bucket verfügbar' end

    local session = {
        src = src,
        charId = charId,
        bucket = bucket,
        checkpoint = stage.checkpoint,
        path = Utils.CheckpointPath[stage.checkpoint],
        data = {},
        checkpointAt = os.time(),
        startedAt = os.time(),
        entities = {},
        test = true,
        testPath = path,
        skipFlight = stage.skipFlight == true,
    }
    if stage.checkpoint == 'legal_jet' then session.data.flightStartedAt = os.time() end

    Sessions[src] = session
    LastBucket[src] = bucket
    SetPlayerRoutingBucket(src, bucket)

    local response = buildResponse(session, stage.resumed)
    response.testStage = stageName
    response.testPrepare = stage.prepare
    TriggerClientEvent('custom_einreise:client:startTest', src, response)
    log(src, ('Testlauf %s/%s in Bucket %d'):format(path, stageName, bucket))
    return true
end

local function registerTestCommand(name, path)
    local stages = TestStages[path]
    local list = table.concat(stages.order, ' | ')
    lib.addCommand(name, {
        help = ('Testlauf %s Einreise (ohne DB-Eintrag). Abschnitte: %s'):format(path == 'legal' and 'legale' or 'illegale', list),
        params = {
            { name = 'arg1', type = 'string', help = 'Abschnitt (' .. list .. ') oder Spieler-ID', optional = true },
            { name = 'arg2', type = 'string', help = 'Spieler-ID oder Abschnitt', optional = true },
        },
        restricted = Config.TestCommands.Ace or Config.AdminAce,
    }, function(source, args)
        local target, stageName = nil, nil
        for _, value in ipairs({ args.arg1, args.arg2 }) do
            if value then
                local id = tonumber(value)
                if id then
                    target = id
                else
                    stageName = tostring(value):lower()
                end
            end
        end

        target = target or source
        stageName = stageName or 'tuer'
        if not stages[stageName] or stageName == 'order' then
            reply(source, ('Unbekannter Abschnitt "%s". Erlaubt: %s'):format(stageName, list), 'error')
            return
        end
        if not target or target == 0 then
            reply(source, 'Von der Konsole bitte eine Spieler-ID angeben.', 'error')
            return
        end
        if not isConnected(target) then
            reply(source, ('Spieler %d ist nicht online.'):format(target), 'error')
            return
        end

        local ok, err = startTestSession(target, path, stageName)
        if ok then
            reply(source, ('Testlauf %s (%s) für Spieler %d gestartet.'):format(path, stageName, target), 'success')
        else
            reply(source, ('Testlauf nicht möglich: %s.'):format(err), 'error')
        end
    end)
end

if Config.TestCommands.Enabled then
    registerTestCommand('testlegalentry', 'legal')
    registerTestCommand('testillegalentry', 'illegal')
end

---------------------------------------------------------------------------
-- Start-Checks & Resource-Stop
---------------------------------------------------------------------------

CreateThread(function()
    if Utils.IsZeroVector(Config.JetInteriorCoords) then
        print('^3[custom_einreise]^7 Config.JetInteriorCoords ist noch ein Platzhalter → legaler Flug nutzt den Fallback (fliegender Luxor).')
    end
    if Config.Buckets.LockdownMode ~= 'inactive' then
        Utils.Warn(('Config.Buckets.LockdownMode = "%s": Clients dürfen in der Einreise-Dimension keine Script-Entities '
            .. 'erstellen → Taxi, Boot, Velum und Ersatz-Jet verschwinden sofort. Empfohlen: \'inactive\'.')
            :format(tostring(Config.Buckets.LockdownMode)))
    end

    Wait(3000)
    if GetResourceState('ox_inventory') ~= 'started' then
        Utils.Warn('ox_inventory ist nicht gestartet – Belohnungen können nicht vergeben werden!')
        return
    end

    local items = { [Config.WelcomePackage.Item] = true }
    for _, entry in ipairs(Config.Rewards.Legal) do items[entry.item] = true end
    for _, entry in ipairs(Config.Rewards.Illegal) do items[entry.item] = true end
    for _, entry in ipairs(Config.WelcomePackage.Contents) do items[entry.item] = true end
    for _, entry in ipairs(Config.Illegal.Pablo.Items) do items[entry.item] = true end
    for name in pairs(items) do
        if not exports.ox_inventory:Items(name) then
            Utils.Warn(('Item "%s" ist in ox_inventory/data/items.lua nicht definiert (siehe install/ox_inventory_items.lua)'):format(name))
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for src in pairs(Sessions) do
        endSession(src, { resetBucket = true, reason = 'resource stop' })
    end
end)
