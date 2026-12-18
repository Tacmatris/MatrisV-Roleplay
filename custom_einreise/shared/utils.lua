Utils = {}

local resourceName = GetCurrentResourceName()

---------------------------------------------------------------------------
-- Gemeinsame Helfer (Client & Server)
---------------------------------------------------------------------------

function Utils.Debug(...)
    if not Config.Debug then return end
    local args = { ... }
    for i = 1, #args do args[i] = tostring(args[i]) end
    print(('^5[%s]^7 %s'):format(resourceName, table.concat(args, ' ')))
end

function Utils.Warn(message)
    print(('^3[%s] WARNUNG:^7 %s'):format(resourceName, message))
end

-- Checkpoint-Graph: jeder Checkpoint ist ein sicherer Wiedereinstiegspunkt nach Disconnect/Crash
Utils.CheckpointPath = {
    legal_taxi = 'legal',
    legal_airfield = 'legal',
    legal_jet = 'legal',
    illegal_chair = 'illegal',
    illegal_boat = 'illegal',
    illegal_beach = 'illegal',
    illegal_plane = 'illegal',
    illegal_pablo = 'illegal',
}

Utils.Transitions = {
    start = { legal_taxi = true, illegal_chair = true },
    legal_taxi = { legal_airfield = true },
    legal_airfield = { legal_jet = true },
    illegal_chair = { illegal_boat = true },
    illegal_boat = { illegal_beach = true },
    illegal_beach = { illegal_plane = true },
    illegal_plane = { illegal_pablo = true },
}

-- Letzter Checkpoint je Pfad, von dem aus die Einreise abgeschlossen werden darf
Utils.FinalCheckpoint = { legal = 'legal_jet', illegal = 'illegal_pablo' }

function Utils.IsCheckpoint(checkpoint)
    return checkpoint == 'start' or Utils.CheckpointPath[checkpoint] ~= nil
end

function Utils.CanTransition(from, to)
    local allowed = Utils.Transitions[from]
    return allowed ~= nil and allowed[to] == true
end

function Utils.ToVec3(v)
    return vector3(v.x + 0.0, v.y + 0.0, v.z + 0.0)
end

function Utils.IsZeroVector(v)
    return v == nil or (math.abs(v.x) < 0.01 and math.abs(v.y) < 0.01 and math.abs(v.z) < 0.01)
end

function Utils.Dist2D(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

function Utils.FormatTime(ms)
    local seconds = math.max(0, math.ceil(ms / 1000))
    return ('%02d:%02d'):format(seconds // 60, seconds % 60)
end

-- Punkt relativ zu einer Position + Blickrichtung (offset.x = rechts, offset.y = vorne, offset.z = hoch)
function Utils.Offset(coords, heading, offset)
    local rad = math.rad(heading or 0.0)
    local fx, fy = -math.sin(rad), math.cos(rad)
    local rx, ry = math.cos(rad), math.sin(rad)
    return vector3(
        coords.x + rx * offset.x + fx * offset.y,
        coords.y + ry * offset.x + fy * offset.y,
        coords.z + offset.z
    )
end

function Utils.HeadingTo(from, to)
    return (math.deg(math.atan(to.y - from.y, to.x - from.x)) - 90.0) % 360.0
end

if IsDuplicityVersion() then return end

---------------------------------------------------------------------------
-- Ab hier: nur Client
---------------------------------------------------------------------------

function Utils.WaitFor(predicate, timeout, interval)
    local deadline = GetGameTimer() + (timeout or 5000)
    while not predicate() do
        if GetGameTimer() > deadline then return false end
        Wait(interval or 0)
    end
    return true
end

---------------------------------------------------------------------------
-- Ressourcen laden (Modelle, Animationen, Partikel)
---------------------------------------------------------------------------

local function modelHash(model)
    return type(model) == 'number' and model or GetHashKey(model)
end

function Utils.IsModelAvailable(model)
    local hash = modelHash(model)
    return IsModelInCdimage(hash) and IsModelValid(hash)
end

-- Erstes verfügbares Model aus einer Liste (oder einem einzelnen Namen)
function Utils.ResolveModel(models, fallback)
    if type(models) ~= 'table' then models = { models } end
    for i = 1, #models do
        if models[i] and Utils.IsModelAvailable(models[i]) then return models[i] end
    end
    if fallback then return Utils.ResolveModel(fallback) end
    return nil
end

function Utils.LoadModel(model, timeout)
    if not model then return nil end
    local hash = modelHash(model)
    if not IsModelInCdimage(hash) or not IsModelValid(hash) then
        Utils.Warn(('Model "%s" existiert nicht (Gamebuild/Addon prüfen)'):format(tostring(model)))
        return nil
    end
    RequestModel(hash)
    local deadline = GetGameTimer() + (timeout or 10000)
    while not HasModelLoaded(hash) do
        if GetGameTimer() > deadline then
            Utils.Warn(('Model "%s" konnte nicht geladen werden'):format(tostring(model)))
            return nil
        end
        Wait(0)
    end
    return hash
end

function Utils.LoadAnimDict(dict, timeout)
    if not dict or not DoesAnimDictExist(dict) then
        Utils.Warn(('Anim-Dict "%s" existiert nicht'):format(tostring(dict)))
        return false
    end
    RequestAnimDict(dict)
    local deadline = GetGameTimer() + (timeout or 5000)
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > deadline then return false end
        Wait(0)
    end
    return true
end

function Utils.LoadAnimSet(set, timeout)
    RequestAnimSet(set)
    local deadline = GetGameTimer() + (timeout or 5000)
    while not HasAnimSetLoaded(set) do
        if GetGameTimer() > deadline then return false end
        Wait(0)
    end
    return true
end

function Utils.LoadPtfx(asset, timeout)
    RequestNamedPtfxAsset(asset)
    local deadline = GetGameTimer() + (timeout or 5000)
    while not HasNamedPtfxAssetLoaded(asset) do
        if GetGameTimer() > deadline then return false end
        Wait(0)
    end
    return true
end

-- Spielt eine Animation ab und prüft, ob Dict & Clip existieren. Rückgabe: erfolgreich, Dauer in ms
function Utils.PlayAnim(ped, anim, flag, duration, blendIn, blendOut)
    if not anim or not Utils.LoadAnimDict(anim.dict) then return false, 0 end
    local length = GetAnimDuration(anim.dict, anim.clip) * 1000
    if length <= 0 then
        Utils.Warn(('Anim-Clip "%s" in "%s" existiert nicht'):format(tostring(anim.clip), tostring(anim.dict)))
        return false, 0
    end
    TaskPlayAnim(ped, anim.dict, anim.clip, blendIn or 8.0, blendOut or -8.0, duration or -1, flag or 0, 0.0, false, false, false)
    return true, math.floor(length)
end

---------------------------------------------------------------------------
-- Entity-/Objekt-Registry pro Phase (sauberes Cleanup, keine Geister-Entities)
---------------------------------------------------------------------------

local Registry = {}

function Utils.Track(phase, kind, handle, extra)
    if not handle or handle == 0 then return handle end
    local list = Registry[phase]
    if not list then
        list = {}
        Registry[phase] = list
    end
    list[#list + 1] = { kind = kind, handle = handle, extra = extra }
    return handle
end

local function deleteEntitySafe(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end
    local ped = PlayerPedId()
    if entity == ped then return end
    if IsEntityAttachedToEntity(ped, entity) then DetachEntity(ped, true, true) end
    if IsEntityAVehicle(entity) and IsPedInVehicle(ped, entity, false) then
        ClearPedTasksImmediately(ped)
    end
    if IsEntityAttached(entity) then DetachEntity(entity, true, false) end
    SetEntityAsMissionEntity(entity, true, true)
    DeleteEntity(entity)
end

Utils.DeleteEntity = deleteEntitySafe

local function releaseItem(item)
    local kind, handle = item.kind, item.handle
    if kind == 'entity' then
        deleteEntitySafe(handle)
    elseif kind == 'blip' then
        if DoesBlipExist(handle) then RemoveBlip(handle) end
    elseif kind == 'zone' then
        handle:remove()
    elseif kind == 'target' then
        exports.ox_target:removeLocalEntity(handle, item.extra)
    elseif kind == 'cam' then
        if DoesCamExist(handle) then
            if IsCamRendering(handle) then RenderScriptCams(false, false, 0, true, false) end
            DestroyCam(handle, false)
        end
    elseif kind == 'ptfx' then
        StopParticleFxLooped(handle, false)
    elseif kind == 'fn' then
        handle()
    end
end

function Utils.CleanupPhase(phase)
    local list = Registry[phase]
    if not list then return end
    Registry[phase] = nil
    for i = #list, 1, -1 do
        local ok, err = pcall(releaseItem, list[i])
        if not ok then Utils.Debug('Cleanup-Fehler', phase, err) end
    end
end

function Utils.CleanupAll()
    local phases = {}
    for phase in pairs(Registry) do phases[#phases + 1] = phase end
    for i = 1, #phases do Utils.CleanupPhase(phases[i]) end
end

-- Einzelnes getracktes Objekt sofort freigeben (z. B. Taxi am Despawn-Punkt)
function Utils.Release(phase, handle)
    local list = Registry[phase]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i].handle == handle then
            local item = table.remove(list, i)
            pcall(releaseItem, item)
        end
    end
end

-- Ist das Objekt (noch) in dieser Phase registriert? (false nach Cleanup, auch wenn der Handle neu vergeben wurde)
function Utils.IsTracked(phase, handle)
    local list = Registry[phase]
    if not list then return false end
    for i = 1, #list do
        if list[i].handle == handle then return true end
    end
    return false
end

-- Entity aus der Registry nehmen, OHNE sie zu löschen (z. B. Fahrzeug, das der Spieler behalten darf)
function Utils.Forget(phase, handle)
    local list = Registry[phase]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i].handle == handle then table.remove(list, i) end
    end
end

-- Objekt in eine andere Phase verschieben (z. B. Trevor läuft vom Stuhl zum Steg mit)
function Utils.Transfer(fromPhase, toPhase, handle)
    local list = Registry[fromPhase]
    if not list then return handle end
    for i = #list, 1, -1 do
        if list[i].handle == handle then
            local item = table.remove(list, i)
            Utils.Track(toPhase, item.kind, item.handle, item.extra)
        end
    end
    return handle
end

---------------------------------------------------------------------------
-- Spawning
---------------------------------------------------------------------------

function Utils.RegisterNetworked(entity)
    if not Utils.WaitFor(function() return NetworkGetEntityIsNetworked(entity) end, 2000) then return end
    local netId = NetworkGetNetworkIdFromEntity(entity)
    SetNetworkIdCanMigrate(netId, false)
    TriggerServerEvent('custom_einreise:server:trackEntity', netId)
end

local function setupPed(ped, opts)
    SetEntityAsMissionEntity(ped, true, true)
    if opts.defaultComponents then SetPedDefaultComponentVariation(ped) end
    if opts.blockEvents ~= false then SetBlockingOfNonTemporaryEvents(ped, true) end
    SetPedFleeAttributes(ped, 0, false)
    SetPedDiesWhenInjured(ped, false)
    SetPedKeepTask(ped, true)
    SetPedCanBeTargetted(ped, opts.targetable == true)
    if opts.invincible ~= false then
        SetEntityInvincible(ped, true)
        SetPedCanRagdollFromPlayerImpact(ped, false)
    end
    if opts.weapon then
        GiveWeaponToPed(ped, GetHashKey(opts.weapon), 250, false, opts.weaponInHand == true)
        if opts.weaponInHand then SetCurrentPedWeapon(ped, GetHashKey(opts.weapon), true) end
    end
    if opts.frozen then FreezeEntityPosition(ped, true) end
    if opts.scenario then TaskStartScenarioInPlace(ped, opts.scenario, 0, true) end
end

-- coords = Ped-Koordinaten (wie GetEntityCoords) → Spawn 1 m tiefer, damit der Ped auf dem Boden steht
function Utils.SpawnPed(phase, model, coords, opts)
    opts = opts or {}
    local hash = Utils.LoadModel(model)
    if not hash then return nil end
    local z = coords.z - (opts.exactZ and 0.0 or 1.0)
    local ped = CreatePed(4, hash, coords.x, coords.y, z, (coords.w or 0.0) + 0.0, opts.networked == true, true)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped == 0 then return nil end
    setupPed(ped, opts)
    Utils.Track(phase, 'entity', ped)
    if opts.networked then Utils.RegisterNetworked(ped) end
    return ped
end

function Utils.SpawnPedInVehicle(phase, model, vehicle, seat, opts)
    opts = opts or {}
    local hash = Utils.LoadModel(model)
    if not hash or not DoesEntityExist(vehicle) then return nil end
    local ped = CreatePedInsideVehicle(vehicle, 4, hash, seat or -1, opts.networked == true, true)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped == 0 then return nil end
    setupPed(ped, opts)
    Utils.Track(phase, 'entity', ped)
    if opts.networked then Utils.RegisterNetworked(ped) end
    return ped
end

function Utils.SpawnVehicle(phase, model, coords, opts)
    opts = opts or {}
    local hash = Utils.LoadModel(model)
    if not hash then return nil end
    local vehicle = CreateVehicle(hash, coords.x, coords.y, coords.z, (coords.w or 0.0) + 0.0, opts.networked == true, false)
    SetModelAsNoLongerNeeded(hash)
    if not vehicle or vehicle == 0 then return nil end
    SetEntityAsMissionEntity(vehicle, true, true)
    SetVehicleHasBeenOwnedByPlayer(vehicle, true)
    SetVehicleNeedsToBeHotwired(vehicle, false)
    SetVehRadioStation(vehicle, 'OFF')
    SetVehicleDirtLevel(vehicle, 0.0)
    if opts.plate then SetVehicleNumberPlateText(vehicle, opts.plate) end
    if opts.onGround then SetVehicleOnGroundProperly(vehicle) end
    if opts.invincible then
        SetEntityInvincible(vehicle, true)
        SetVehicleCanBeVisiblyDamaged(vehicle, false)
        SetVehicleEngineCanDegrade(vehicle, false)
    end
    if opts.locked then SetVehicleDoorsLocked(vehicle, opts.locked) end
    if opts.frozen then FreezeEntityPosition(vehicle, true) end
    Utils.Track(phase, 'entity', vehicle)
    if opts.networked then Utils.RegisterNetworked(vehicle) end
    return vehicle
end

function Utils.SpawnObject(phase, model, coords, heading, opts)
    opts = opts or {}
    local hash = Utils.LoadModel(model)
    if not hash then return nil end
    local object = CreateObject(hash, coords.x, coords.y, coords.z, opts.networked == true, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not object or object == 0 then return nil end
    SetEntityAsMissionEntity(object, true, true)
    SetEntityHeading(object, (heading or 0.0) + 0.0)
    if opts.onGround then PlaceObjectOnGroundProperly(object) end
    if opts.frozen ~= false then FreezeEntityPosition(object, true) end
    if opts.noCollision then SetEntityCollision(object, false, false) end
    return Utils.Track(phase, 'entity', object)
end

function Utils.AddBlip(phase, target, cfg)
    if not cfg or cfg.Enabled == false then return nil end
    local blip
    if type(target) == 'number' then
        blip = AddBlipForEntity(target)
    else
        blip = AddBlipForCoord(target.x, target.y, target.z)
    end
    SetBlipSprite(blip, cfg.Sprite or 1)
    SetBlipColour(blip, cfg.Color or 0)
    SetBlipScale(blip, cfg.Scale or 0.8)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(cfg.Label or 'Einreise')
    EndTextCommandSetBlipName(blip)
    if cfg.Route then
        SetBlipRoute(blip, true)
        SetBlipRouteColour(blip, cfg.Color or 0)
    end
    return Utils.Track(phase, 'blip', blip)
end

function Utils.AddTarget(phase, entity, options)
    local names = {}
    for i = 1, #options do names[i] = options[i].name end
    exports.ox_target:addLocalEntity(entity, options)
    return Utils.Track(phase, 'target', entity, names)
end

function Utils.CreateCam(phase, pos, fov)
    local cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, (fov or 50.0) + 0.0, false, 0)
    return Utils.Track(phase, 'cam', cam)
end

function Utils.StopCams(phase, easeTime)
    RenderScriptCams(false, (easeTime or 0) > 0, easeTime or 0, true, false)
    if phase then Utils.CleanupPhase(phase) end
end

-- probe = wie weit über z die Suche beginnt (Standard 2 m). In Innenräumen klein halten (z. B. 0.3),
-- sonst trifft die Suche die Decke bzw. das Dach statt des Fußbodens.
function Utils.GetGroundZ(x, y, z, probe)
    local found, groundZ = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, z + (probe or 2.0), false)
    if found then return groundZ end
    return z - 1.0
end

-- Fußbodenhöhe unter einer Ped-Koordinate (Ped-Z liegt ca. 1 m über dem Boden). Wartet auf die Kollision
-- und nimmt nur Treffer knapp unter den Füßen an – so landet nichts auf dem Dach oder unter der Map.
-- Treffer deutlich tiefer als erwartet (z. B. die Map unter einem MLO, dessen Boden noch nicht geladen ist)
-- werden erst nach der halben Wartezeit akzeptiert.
function Utils.GetFloorZ(coords, timeout)
    local x, y, z = coords.x + 0.0, coords.y + 0.0, coords.z + 0.0
    local expected = z - 1.0
    local limit = timeout or 2500
    local start = GetGameTimer()
    local floor, lower
    Utils.WaitFor(function()
        RequestCollisionAtCoord(x, y, z)
        local found, groundZ = GetGroundZFor_3dCoord(x, y, z + 0.3, false)
        if found and groundZ <= z + 0.3 and groundZ >= z - 2.5 then
            if math.abs(groundZ - expected) <= 0.35 then
                floor = groundZ
                return true
            end
            lower = groundZ
        end
        return lower ~= nil and GetGameTimer() - start >= limit / 2
    end, limit, 50)
    return floor or lower or expected
end

---------------------------------------------------------------------------
-- Bildschirm, Teleport, Texte
---------------------------------------------------------------------------

function Utils.FadeOut(time)
    if IsScreenFadedOut() then return end
    time = time or Config.Start.FadeTime
    DoScreenFadeOut(time)
    Utils.WaitFor(IsScreenFadedOut, time + 3000)
end

function Utils.FadeIn(time, wait)
    if IsScreenFadedIn() then return end
    time = time or Config.Start.FadeTime
    DoScreenFadeIn(time)
    if wait then Utils.WaitFor(IsScreenFadedIn, time + 3000) end
end

-- Teleportiert den Spieler (oder opts.entity, z. B. ein Fahrzeug mit Spieler) und wartet auf Kollision
function Utils.Teleport(coords, opts)
    opts = opts or {}
    local ped = PlayerPedId()
    if opts.fade then Utils.FadeOut(opts.fadeTime) end
    local target = (opts.entity and DoesEntityExist(opts.entity)) and opts.entity or ped
    if target == ped and IsPedInAnyVehicle(ped, false) and not opts.keepVehicle then
        ClearPedTasksImmediately(ped)
    end
    FreezeEntityPosition(target, true)
    RequestCollisionAtCoord(coords.x, coords.y, coords.z)
    SetEntityCoords(target, coords.x, coords.y, coords.z, false, false, false, false)
    if coords.w then SetEntityHeading(target, coords.w + 0.0) end
    NewLoadSceneStartSphere(coords.x, coords.y, coords.z, opts.loadRadius or 60.0, 0)
    local start = GetGameTimer()
    local deadline = start + (opts.timeout or 8000)
    while GetGameTimer() < deadline do
        RequestCollisionAtCoord(coords.x, coords.y, coords.z)
        local collision = HasCollisionLoadedAroundEntity(target)
        local scene = IsNewLoadSceneLoaded() or GetGameTimer() - start > 3000
        if collision and scene then break end
        Wait(0)
    end
    NewLoadSceneStop()
    if not opts.keepFrozen then FreezeEntityPosition(target, false) end
    if opts.fade and not opts.stayFaded then Utils.FadeIn(opts.fadeTime) end
end

-- Texte > 99 Zeichen müssen in mehrere Komponenten aufgeteilt werden (UTF-8-sicher)
function Utils.AddLongString(text)
    text = tostring(text or '')
    local length = #text
    if length <= 99 then
        AddTextComponentSubstringPlayerName(text)
        return
    end
    local i = 1
    while i <= length do
        local j = math.min(i + 98, length)
        while j < length do
            local nextByte = text:byte(j + 1)
            if nextByte and nextByte >= 0x80 and nextByte < 0xC0 then j = j - 1 else break end
        end
        AddTextComponentSubstringPlayerName(text:sub(i, j))
        i = j + 1
    end
end

-- Klassischer GTA-Missions-Untertitel (unten mittig)
function Utils.Subtitle(text, duration)
    BeginTextCommandPrint('STRING')
    Utils.AddLongString(text)
    EndTextCommandPrint(duration or 5000, true)
end

-- Native Hilfe-Box oben links
local helpToken = 0
function Utils.Help(text, duration)
    helpToken = helpToken + 1
    local token = helpToken
    CreateThread(function()
        local endTime = GetGameTimer() + (duration or 5000)
        local first = true
        while token == helpToken and GetGameTimer() < endTime do
            BeginTextCommandDisplayHelp('STRING')
            Utils.AddLongString(text)
            EndTextCommandDisplayHelp(0, false, first, -1)
            first = false
            Wait(0)
        end
    end)
end

-- Native Benachrichtigung (Feed über der Minimap)
function Utils.Feed(text)
    BeginTextCommandThefeedPost('STRING')
    Utils.AddLongString(text)
    EndTextCommandThefeedPostTicker(false, true)
end

function Utils.Notify(description, notifyType, duration)
    lib.notify({ title = 'Einreise', description = description, type = notifyType or 'inform', duration = duration or 6000 })
end

-- Großer "Shard"-Schriftzug (wie bei GTA-Online-Missionen)
function Utils.ShowShard(title, subtitle, duration)
    CreateThread(function()
        local scaleform = RequestScaleformMovie('MP_BIG_MESSAGE_FREEMODE')
        if not Utils.WaitFor(function() return HasScaleformMovieLoaded(scaleform) end, 3000) then return end
        BeginScaleformMovieMethod(scaleform, 'SHOW_SHARD_WASTED_MP_MESSAGE')
        ScaleformMovieMethodAddParamTextureNameString(title)
        ScaleformMovieMethodAddParamTextureNameString(subtitle or '')
        ScaleformMovieMethodAddParamInt(5)
        EndScaleformMovieMethod()
        PlaySoundFrontend(-1, 'CHECKPOINT_PERFECT', 'HUD_MINI_GAME_SOUNDSET', true)
        local endTime = GetGameTimer() + (duration or 5000)
        while GetGameTimer() < endTime do
            DrawScaleformMovieFullscreen(scaleform, 255, 255, 255, 255, 0)
            Wait(0)
        end
        SetScaleformMovieAsNoLongerNeeded(scaleform)
    end)
end

---------------------------------------------------------------------------
-- Steuerung sperren (mehrere Sperr-Sets gleichzeitig möglich)
---------------------------------------------------------------------------

Utils.ControlSets = {
    combat = { 24, 25, 37, 44, 45, 47, 58, 140, 141, 142, 143, 257, 263, 264 },
    enter = { 23 },
    exit = { 75 },
    camera = { 0 },
    jump = { 22 },
    movement = { 30, 31, 32, 33, 34, 35, 21, 22, 36 },
}

-- Bleiben frei, wenn mit 'all' gesperrt wird: Kamera umsehen, Pause/ESC, Chat, Push-to-Talk
Utils.AlwaysAllowedControls = { 1, 2, 199, 200, 245, 249, 322 }

local controlBlocks = {}
local controlThread = false

-- controls = Liste von Control-IDs oder 'all' (sperrt alles außer Utils.AlwaysAllowedControls)
function Utils.BlockControls(name, controls)
    controlBlocks[name] = controls
    if controlThread then return end
    controlThread = true
    CreateThread(function()
        while next(controlBlocks) do
            local all = false
            for _, list in pairs(controlBlocks) do
                if list == 'all' then
                    all = true
                else
                    for i = 1, #list do DisableControlAction(0, list[i], true) end
                end
            end
            if all then
                DisableAllControlActions(0)
                local allowed = Utils.AlwaysAllowedControls
                for i = 1, #allowed do EnableControlAction(0, allowed[i], true) end
            end
            Wait(0)
        end
        controlThread = false
    end)
end

function Utils.UnblockControls(name)
    controlBlocks[name] = nil
end

function Utils.ClearControlBlocks()
    for name in pairs(controlBlocks) do controlBlocks[name] = nil end
end

---------------------------------------------------------------------------
-- Wetter-Override (Sturm/Strand) – pausiert den Wettersync und stellt ihn wieder her
---------------------------------------------------------------------------

Utils.Weather = { overridden = false, current = nil }

local function setRain(level)
    Citizen.InvokeNative(0x643E26EA6E024D92, level + 0.0) -- SET_RAIN
end

function Utils.Weather.Set(weather, transition, opts)
    opts = opts or {}
    if not Utils.Weather.overridden then
        pcall(Config.WeatherSync, false, opts.hour)
        Utils.Weather.overridden = true
    end
    Utils.Weather.current = weather
    ClearOverrideWeather()
    ClearWeatherTypePersist()
    if transition and transition > 0 then
        SetWeatherTypeOvertimePersist(weather, transition + 0.0)
        CreateThread(function()
            Wait(math.floor(transition * 1000))
            if Utils.Weather.overridden and Utils.Weather.current == weather then
                SetOverrideWeather(weather)
            end
        end)
    else
        SetWeatherTypeNowPersist(weather)
        SetWeatherTypeNow(weather)
        SetOverrideWeather(weather)
    end
    if opts.rain then setRain(opts.rain) end
    if opts.windSpeed then SetWindSpeed(opts.windSpeed + 0.0) end
    if opts.waves then Citizen.InvokeNative(0xB96B00E976BE977F, opts.waves + 0.0) end -- SET_DEEP_OCEAN_SCALER
end

-- Rückgabe true = ein Zeit-/Wetter-Script (z. B. cd_easytime) übernimmt wieder
function Utils.Weather.Restore()
    if not Utils.Weather.overridden then return false end
    Utils.Weather.overridden = false
    Utils.Weather.current = nil
    ClearOverrideWeather()
    ClearWeatherTypePersist()
    setRain(-1.0)
    SetWindSpeed(1.0)
    Citizen.InvokeNative(0x5E5E99285AE812DB) -- RESET_DEEP_OCEAN_SCALER
    local ok, handled = pcall(Config.WeatherSync, true)
    return ok and handled == true
end

---------------------------------------------------------------------------
-- Uhrzeit + Wetter nur für diesen Client festhalten (Ankunft/Rundtour) und danach zurückgeben
---------------------------------------------------------------------------

Utils.Clock = { active = false, generation = 0 }

-- Hält Uhrzeit (hour:minute) und Wetter fest, bis Utils.Clock.Restore() aufgerufen wird. Der Wettersync des
-- Servers wird solange pausiert (Config.WeatherSync); andere Spieler sind davon nicht betroffen.
function Utils.Clock.Override(hour, minute, weather)
    local state = Utils.Clock
    if not state.active then
        state.previous = { GetClockHours(), GetClockMinutes(), GetClockSeconds() }
        state.wasOverridden = NetworkIsClockTimeOverridden()
        state.startedAt = GetGameTimer()
        state.msPerMinute = GetMillisecondsPerGameMinute()
    end
    state.hour, state.minute = math.floor(hour or 20), math.floor(minute or 0)
    state.weather = weather or 'EXTRASUNNY'
    Utils.Weather.Set(state.weather, 0, { hour = state.hour }) -- pausiert auch den Zeit-/Wettersync
    setRain(0.0)
    NetworkOverrideClockTime(state.hour, state.minute, 0)
    if state.active then return end

    state.active = true
    state.generation = state.generation + 1
    local generation = state.generation
    CreateThread(function()
        local nextWeather = 0
        -- jeden Frame setzen: Wetter-Scripts (z. B. qb-weathersync im pausierten Zustand) überschreiben sonst
        while state.active and state.generation == generation do
            NetworkOverrideClockTime(state.hour, state.minute, 0)
            SetOverrideWeather(state.weather)
            local now = GetGameTimer()
            if now > nextWeather then
                nextWeather = now + 1000
                SetWeatherTypeNowPersist(state.weather)
                setRain(0.0)
            end
            Wait(0)
        end
    end)
end

-- Gibt die echte Uhrzeit zurück. Mit Zeit-Script (cd_easytime …) holt dieses sofort die für alle Spieler gleiche
-- Serverzeit (Rückgabe true). Ohne läuft die Uhr dort weiter, wo sie ohne die Rundtour jetzt wäre.
function Utils.Clock.Restore()
    local state = Utils.Clock
    if not state.active then return false end
    state.active = false
    state.generation = state.generation + 1
    if Utils.Weather.Restore() then return true end
    local previous = state.previous
    if state.wasOverridden and previous then
        local perMinute = (state.msPerMinute and state.msPerMinute > 0) and state.msPerMinute or 2000
        local elapsed = (GetGameTimer() - state.startedAt) / perMinute
        local total = (previous[1] * 60 + previous[2] + math.floor(elapsed)) % 1440
        NetworkOverrideClockTime(total // 60, total % 60, previous[3] or 0)
    else
        NetworkClearClockTimeOverride()
    end
    return false
end

---------------------------------------------------------------------------
-- Cayo Perico laden/entladen
---------------------------------------------------------------------------

Utils.Cayo = { loaded = false }

function Utils.SetCayoLoaded(state)
    if not Config.CayoPerico.Enabled or Utils.Cayo.loaded == state then return end
    Citizen.InvokeNative(0x9A9D1BA639675CF1, 'HeistIsland', state) -- SET_ISLAND_ENABLED
    Citizen.InvokeNative(0x5E1460624D194A38, state) -- SET_USE_ISLAND_MAP (Minimap)
    Citizen.InvokeNative(0xF74B1FFA4A15FBEA, state and 1 or 0) -- SET_AI_GLOBAL_PATH_NODES_TYPE (Straßenknoten der Insel)
    Utils.Cayo.loaded = state
end

---------------------------------------------------------------------------
-- NUI-Audio
---------------------------------------------------------------------------

Utils.Audio = {}

function Utils.Audio.Play(cfg)
    SendNUIMessage({
        action = 'play',
        file = cfg.File,
        volume = cfg.Volume,
        fadeIn = cfg.FadeIn,
        loop = cfg.Loop == true,
    })
end

function Utils.Audio.FadeOut(duration)
    SendNUIMessage({ action = 'fadeOut', duration = duration or 3000 })
end

function Utils.Audio.Stop()
    SendNUIMessage({ action = 'stop' })
end

---------------------------------------------------------------------------
-- NUI-Ladebildschirm (liegt über allem, auch über Blackscreens)
---------------------------------------------------------------------------

Utils.Loading = { visible = false, untilTime = 0 }

-- cfg = { Duration, Title, Text }
function Utils.Loading.Show(cfg)
    Utils.Loading.visible = true
    Utils.Loading.untilTime = GetGameTimer() + (cfg.Duration or 10000)
    SendNUIMessage({
        action = 'loading',
        show = true,
        title = cfg.Title or '',
        text = cfg.Text or '',
        duration = cfg.Duration or 10000,
    })
end

-- Wartet, bis die Mindestanzeigedauer vorbei ist (z. B. während im Hintergrund geladen wird)
function Utils.Loading.WaitUntilDone(token)
    while Utils.Loading.visible and GetGameTimer() < Utils.Loading.untilTime do
        if token and not Einreise.IsValid(token) then return false end
        Wait(100)
    end
    return true
end

function Utils.Loading.Hide()
    if not Utils.Loading.visible then return end
    Utils.Loading.visible = false
    SendNUIMessage({ action = 'loading', show = false })
end

-- Namens-Einblendung unten in der Bildmitte (Rundtour: Name unter jedem gezeigten Gebäude)
Utils.Caption = { visible = false }

function Utils.Caption.Show(title, sub)
    Utils.Caption.visible = true
    SendNUIMessage({ action = 'caption', show = true, title = title or '', sub = sub or '' })
end

function Utils.Caption.Hide()
    if not Utils.Caption.visible then return end
    Utils.Caption.visible = false
    SendNUIMessage({ action = 'caption', show = false })
end
