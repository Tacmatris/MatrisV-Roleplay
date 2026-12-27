--[[
    custom_einreise – Client (Kern)
    • Start/Fortsetzen der Einreise, Checkpoint-Steuerung, Fehler-Recovery
    • Tür-Cutscene, NPC Angel (ox_target), 70-m-Radius
    • Hook & Exports für um-multicharacter
]]

Einreise = {
    active = false,
    starting = false,
    busy = false,
    checkpoint = nil,
    path = nil,
    data = {},
    token = 0,
    errors = 0,
    allowDamage = false,
    forceFirstPerson = false,
    skipFlight = false,
    deathHandler = nil,
    handlingDeath = false,
    angel = nil,
    trevor = nil,
    cutscenePlaying = false,
    test = false, -- Testlauf (/testlegalentry, /testillegalentry)
    testPath = nil, -- 'legal' | 'illegal': bei Angel ist nur dieser Weg wählbar
    Handlers = {},
}

---------------------------------------------------------------------------
-- Framework (Client)
---------------------------------------------------------------------------

local Framework = Config.Framework
if Framework == 'auto' then
    if GetResourceState('qbx_core') ~= 'missing' then
        Framework = 'qbx'
    elseif GetResourceState('es_extended') ~= 'missing' then
        Framework = 'esx'
    elseif GetResourceState('qb-core') ~= 'missing' then
        Framework = 'qb'
    else
        Framework = 'standalone'
    end
end

local ESX
local function isPlayerLoaded()
    if Framework == 'esx' then
        if not ESX and GetResourceState('es_extended') == 'started' then
            ESX = exports.es_extended:getSharedObject()
        end
        return ESX ~= nil and ESX.IsPlayerLoaded() == true
    elseif Framework == 'qb' or Framework == 'qbx' then
        return LocalPlayer.state.isLoggedIn == true
    end
    return NetworkIsPlayerActive(PlayerId())
end

---------------------------------------------------------------------------
-- Token-System: jeder Checkpoint-Lauf bekommt ein Token. Wird es ungültig
-- (Phasenwechsel, Abbruch, Resource-Stop), beenden sich alle Schleifen selbst.
---------------------------------------------------------------------------

function Einreise.NewToken()
    Einreise.token = Einreise.token + 1
    return Einreise.token
end

function Einreise.IsValid(token)
    return Einreise.active and Einreise.token == token
end

-- Wartet ms Millisekunden; false, sobald das Token ungültig wird
function Einreise.Wait(ms, token)
    local endTime = GetGameTimer() + ms
    while true do
        if token and not Einreise.IsValid(token) then return false end
        local left = endTime - GetGameTimer()
        if left <= 0 then break end
        Wait(math.min(100, left))
    end
    return not token or Einreise.IsValid(token)
end

---------------------------------------------------------------------------
-- Weltzustand zurücksetzen (Cleanup aller Entities, Effekte, Kameras, UI)
---------------------------------------------------------------------------

local IslandCheckpoints = {
    start = true, legal_taxi = true, legal_airfield = true, legal_jet = true,
    illegal_chair = true, illegal_boat = true,
}

function Einreise.UpdateIsland(checkpoint)
    Utils.SetCayoLoaded(IslandCheckpoints[checkpoint] == true)
end

function Einreise.SetForceFirstPerson(state)
    if state == Einreise.forceFirstPerson then return end
    Einreise.forceFirstPerson = state
    if not state then
        Utils.UnblockControls('firstperson')
        return
    end
    Utils.BlockControls('firstperson', Utils.ControlSets.camera)
    CreateThread(function()
        while Einreise.forceFirstPerson do
            SetFollowPedCamViewMode(4)
            Wait(0)
        end
    end)
end

-- HUD: Szenen blenden HUD und Minimap aus (visible = false). Mit Config.Hud.HideDuringEntry bleibt das HUD
-- (z. B. ms_hud) während der ganzen Einreise aus, nur die Minimap kommt außerhalb der Szenen zurück.
function Einreise.SetHud(visible)
    local keepHidden = Einreise.active and type(Config.Hud) == 'table' and Config.Hud.HideDuringEntry == true
    local ok, err = pcall(Config.SetHudVisible, visible and not keepHidden, visible)
    if not ok then Utils.Debug('SetHudVisible', err) end
end

-- keepAudio = true: laufende Musik nicht abschneiden (Fade-out nach der Landung läuft weiter)
function Einreise.ResetWorld(keepAudio)
    Utils.CleanupAll()
    Einreise.angel = nil
    Einreise.trevor = nil
    Utils.ClearControlBlocks()
    if Einreise.active and Config.Player.DisableWeapons then
        Utils.BlockControls('base', Utils.ControlSets.combat)
    end
    lib.hideTextUI()
    RenderScriptCams(false, false, 0, true, false)
    ClearTimecycleModifier()
    ClearExtraTimecycleModifier()
    StopGameplayCamShaking(true)
    ClearFocus()

    local ped = PlayerPedId()
    ResetPedMovementClipset(ped, 0.0)
    SetPedIsDrunk(ped, false)
    SetPedConfigFlag(ped, 100, false)
    if IsEntityAttached(ped) then DetachEntity(ped, true, true) end
    -- Abbruch während der Folterstuhl-Szene → Spieler nicht sitzend zurücklassen
    local tied = Config.Illegal.Chair.TiedScene
    if tied and IsEntityPlayingAnim(ped, tied.dict, tied.victim, 3) then ClearPedTasksImmediately(ped) end
    SetPedCanRagdoll(ped, true)
    FreezeEntityPosition(ped, false)
    SetEntityVisible(ped, true, false)
    SetEntityCollision(ped, true, true) -- Rundtour: Ped war unsichtbar und ohne Kollision unter der Kamera

    if Einreise.cutscenePlaying then
        Einreise.cutscenePlaying = false
        if IsCutsceneActive() then StopCutsceneImmediately() end
        RemoveCutscene()
    end

    Utils.Loading.Hide()
    Utils.Caption.Hide()
    if not keepAudio then Utils.Audio.Stop() end
    Utils.Clock.Restore()
    Utils.Weather.Restore()
    Einreise.SetForceFirstPerson(false)
    Einreise.allowDamage = false
    Einreise.deathHandler = nil
    Einreise.skipFlight = false
    Einreise.busy = false
    Einreise.SetHud(true)
end

---------------------------------------------------------------------------
-- Checkpoints ausführen
---------------------------------------------------------------------------

function Einreise.RunCheckpoint(checkpoint, response, resumed)
    local handler = Einreise.Handlers[checkpoint]
    if not handler then
        Utils.Warn(('Kein Handler für Checkpoint "%s"'):format(tostring(checkpoint)))
        return
    end

    local token = Einreise.NewToken()
    Einreise.checkpoint = checkpoint
    Einreise.path = Utils.CheckpointPath[checkpoint]
    Einreise.data = response or {}
    Einreise.busy = false
    Einreise.UpdateIsland(checkpoint)
    Utils.Debug('Checkpoint', checkpoint, resumed and '(fortgesetzt)' or '')

    CreateThread(function()
        local ok, err = pcall(handler, token, Einreise.data, resumed == true)
        if not ok then
            Utils.Warn(('Fehler im Checkpoint "%s": %s'):format(checkpoint, tostring(err)))
            Einreise.Recover(token)
        end
    end)
end

-- Fragt beim Server den aktuellen Stand ab und startet den Checkpoint neu
function Einreise.Resync()
    if not Einreise.active then return end
    Einreise.NewToken()
    Utils.FadeOut()
    local response
    for _ = 1, 3 do
        response = lib.callback.await('custom_einreise:server:begin', false, 'resync')
        if response and response.ok then break end
        if not response or response.reason ~= 'rate' then break end
        Wait(2500)
    end
    if not response or not response.ok then
        Utils.Warn(('Resync fehlgeschlagen: %s'):format(response and response.reason or 'keine Antwort'))
        Einreise.Stop('resync_failed')
        return
    end
    Einreise.ResetWorld()
    Einreise.RunCheckpoint(response.checkpoint, response, true)
end

function Einreise.Recover(token)
    if not Einreise.active or Einreise.token ~= token then return end
    Einreise.errors = Einreise.errors + 1
    if Einreise.errors > Config.Player.MaxErrorRestarts then
        Utils.Notify('Bei deiner Einreise ist wiederholt ein Fehler aufgetreten. Bitte melde dich bei einem Admin (/einreise status).', 'error', 15000)
        Einreise.ResetWorld()
        Utils.FadeIn(800)
        return
    end
    Utils.Notify('Ein Fehler ist aufgetreten – die Einreise wird am letzten Checkpoint fortgesetzt.', 'error')
    Wait(2500)
    Einreise.Resync()
end

-- Checkpoint beim Server melden. Bei Ablehnung wird automatisch neu synchronisiert.
function Einreise.Advance(checkpoint)
    local response = lib.callback.await('custom_einreise:server:checkpoint', false, checkpoint)
    if response and response.ok then
        Einreise.checkpoint = checkpoint
        Einreise.path = Utils.CheckpointPath[checkpoint]
        Einreise.data = response
        Einreise.UpdateIsland(checkpoint)
        return true, response
    end
    Utils.Warn(('Checkpoint "%s" vom Server abgelehnt: %s'):format(checkpoint, response and response.reason or 'keine Antwort'))
    CreateThread(Einreise.Resync)
    return false, response
end

-- Einreise abschließen (Server vergibt Items und setzt Bucket 0)
-- extra = { vehicle = netId }: Pablos Auto zieht mit in die normale Welt um (illegale Einreise)
function Einreise.Finish(extra)
    Utils.CleanupAll()
    local response = lib.callback.await('custom_einreise:server:finish', false, extra)
    if not response or not response.ok then
        Utils.Warn(('Abschluss abgelehnt: %s'):format(response and response.reason or 'keine Antwort'))
        CreateThread(Einreise.Resync)
        return false
    end
    local test = response.test == true
    Einreise.Stop('finished')
    TriggerEvent('custom_einreise:client:finished', response.path, test)
    if test then Utils.Notify('Testlauf abgeschlossen – es wurde nichts gespeichert.', 'success') end
    return true, response
end

function Einreise.Stop(reason)
    Utils.Debug('Stop', reason)
    Einreise.NewToken()
    local wasActive = Einreise.active
    Einreise.active = false
    Einreise.starting = false
    Einreise.test = false
    Einreise.testPath = nil
    Einreise.ResetWorld(reason == 'finished')
    Utils.ClearControlBlocks()

    Einreise.SetProtection(false)
    local ped = PlayerPedId()
    SetEntityInvincible(ped, false)
    SetPlayerInvincible(PlayerId(), false)
    SetEntityCollision(ped, true, true)
    if wasActive and Config.CayoPerico.UnloadOnFinish then Utils.SetCayoLoaded(false) end
    if wasActive and Config.ClearMedicalState then pcall(Config.ClearMedicalState) end
    if not IsScreenFadedIn() then DoScreenFadeIn(800) end
end

---------------------------------------------------------------------------
-- Schutz & Tod
---------------------------------------------------------------------------

-- Medic-Skript meldet „bewusstlos/tot“ (ms_ambulancejob), obwohl der Ped technisch lebt
local function isDowned()
    if not Config.IsPlayerDowned then return false end
    local ok, downed = pcall(Config.IsPlayerDowned)
    return ok and downed == true
end

function Einreise.HandleDeath()
    if Einreise.handlingDeath then return end
    Einreise.handlingDeath = true
    CreateThread(function()
        -- Medic-Skript mit eigenem Blackscreen: schnell zurückholen, damit kein Notruf an die Medics rausgeht
        Wait(isDowned() and 1000 or 2500)
        local handler = Einreise.deathHandler
        pcall(Config.RevivePlayer)
        if not Utils.WaitFor(function() return not IsEntityDead(PlayerPedId()) and not isDowned() end, 6000, 100) then
            local ped = PlayerPedId()
            if IsEntityDead(ped) then
                local coords = GetEntityCoords(ped)
                NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, GetEntityHeading(ped), true, false)
            end
        end
        Einreise.handlingDeath = false
        if not Einreise.active then return end
        Einreise.SetHud(true) -- das Medic-Skript blendet beim Revive evtl. das HUD ein
        if handler then handler() else Einreise.Resync() end
    end)
end

-- Schutz während der Einreise. Mit Electron Anticheat ohne Invincible-Flag, das Electron als Godmode wertet:
-- kein Schaden durch Spieler, verlorene Gesundheit wird aufgefüllt, ein Tod wird per Revive abgefangen.
local function godModeMethod()
    local method = Config.Player.GodModeMethod or 'auto'
    if method ~= 'auto' then return method end
    local electron = Config.AntiCheat and Config.AntiCheat.Electron
    if electron and electron.Enabled ~= false and GetResourceState(electron.Resource or 'ElectronAC') == 'started' then
        return 'friendlyfire'
    end
    return 'invincible'
end

local protection = { on = false, method = nil }
function Einreise.SetProtection(enabled)
    enabled = enabled == true
    local ped, playerId = PlayerPedId(), PlayerId()
    local method = enabled and godModeMethod() or protection.method or 'invincible'
    if protection.on and protection.method and protection.method ~= method then
        Einreise.SetProtection(false) -- Methode gewechselt: alten Schutz sauber aufheben
        ped = PlayerPedId()
    end

    if method == 'friendlyfire' then
        if enabled ~= protection.on or protection.method ~= method then
            local friendlyFire = Config.Player.FriendlyFireAfter ~= false
            if enabled then friendlyFire = false end
            NetworkSetFriendlyFireOption(friendlyFire)
        end
        if enabled and not IsEntityDead(ped) then
            local maxHealth = GetEntityMaxHealth(ped)
            if GetEntityHealth(ped) < maxHealth then SetEntityHealth(ped, maxHealth) end
        end
    else
        SetEntityInvincible(ped, enabled)
        SetPlayerInvincible(playerId, enabled)
    end
    protection.on = enabled
    protection.method = enabled and method or nil
end

local protectionRunning = false
local function startProtectionLoop()
    if protectionRunning then return end
    protectionRunning = true
    CreateThread(function()
        local playerId = PlayerId()
        while Einreise.active do
            local ped = PlayerPedId()
            Einreise.SetProtection(Config.Player.GodMode and not Einreise.allowDamage)
            if GetPlayerWantedLevel(playerId) > 0 then ClearPlayerWantedLevel(playerId) end
            if IsEntityDead(ped) or IsPedFatallyInjured(ped) or isDowned() then Einreise.HandleDeath() end
            Wait(250)
        end
        protectionRunning = false
    end)
end

-- Einreise aktiv schalten (normaler Start und Testlauf)
local function activate(response)
    Einreise.active = true
    Einreise.starting = false
    Einreise.errors = 0
    Einreise.test = response.test == true
    Einreise.testPath = response.testPath
    startProtectionLoop()
    Utils.FadeOut()
    Einreise.ResetWorld()
    TriggerEvent('custom_einreise:client:started', response.checkpoint, response.resumed, Einreise.test)
end

---------------------------------------------------------------------------
-- Start / Fortsetzen
---------------------------------------------------------------------------

-- Wartet, bis Kleidungsmenü, Spawn-Auswahl o. Ä. geschlossen sind
local function waitForMenusClosed(token)
    if not Config.Start.WaitForMenusClosed then return true end
    local start = GetGameTimer()
    local deadline = start + Config.Start.MaxMenuWait
    local calmSince
    while GetGameTimer() < deadline do
        if Einreise.token ~= token then return false end
        local fading = not IsScreenFadedIn() and GetGameTimer() - start < 30000
        local busy = IsNuiFocused() or IsPauseMenuActive() or IsPlayerSwitchInProgress() or IsCutsceneActive() or fading
        if busy then
            calmSince = nil
        else
            calmSince = calmSince or GetGameTimer()
            if GetGameTimer() - calmSince >= 1500 then return true end
        end
        Wait(250)
    end
    return Einreise.token == token
end

function Einreise.Start(reason, attempt)
    if Einreise.active or Einreise.starting then return false end
    attempt = attempt or 1
    Einreise.starting = true
    local token = Einreise.NewToken()

    CreateThread(function()
        Einreise.SetProtection(Config.Player.GodMode ~= false)
        if not waitForMenusClosed(token) then
            Einreise.starting = false
            if not Einreise.active then Einreise.SetProtection(false) end
            return
        end
        Wait(Config.Start.StartDelay)
        if Einreise.token ~= token then
            Einreise.starting = false
            if not Einreise.active then Einreise.SetProtection(false) end
            return
        end

        local response = lib.callback.await('custom_einreise:server:begin', false, reason)
        if Einreise.token ~= token then
            Einreise.starting = false
            if not Einreise.active then Einreise.SetProtection(false) end
            return
        end
        if not response or not response.ok then
            Einreise.starting = false
            Einreise.SetProtection(false)
            Utils.Debug('Start abgelehnt:', response and response.reason or 'keine Antwort')
            local retry = response and (response.reason == 'rate' or response.reason == 'not_loaded')
            if retry and attempt < 10 then
                SetTimeout(2500, function() Einreise.Start(reason, attempt + 1) end)
            elseif Config.CayoPerico.UnloadOnFinish then
                Utils.SetCayoLoaded(false)
            end
            return
        end

        activate(response)
        Einreise.RunCheckpoint(response.checkpoint, response, response.resumed)
    end)
    return true
end

local function checkStatus(isNew)
    CreateThread(function()
        Wait(2500)
        if Einreise.active or Einreise.starting then return end
        local status = lib.callback.await('custom_einreise:server:getStatus', false)
        if status and status.status == 'in_progress' then
            Einreise.Start((isNew or status.isNew) and 'new_character' or 'resume')
        end
    end)
end

RegisterNetEvent('esx:playerLoaded', function(_, isNew) checkStatus(isNew == true) end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() checkStatus(false) end)

local function onLogout()
    if Einreise.active or Einreise.starting then Einreise.Stop('logout') end
end
RegisterNetEvent('esx:onPlayerLogout', onLogout)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', onLogout)

-- Resource-(Neu)start während der Spieler bereits eingeloggt ist → laufende Einreise fortsetzen
CreateThread(function()
    Wait(3000)
    if isPlayerLoaded() then checkStatus(false) end
end)

--[[
    ════════════════════════════════════════════════════════════════════════
    HOOK: Charaktererstellung abgeschlossen
    ════════════════════════════════════════════════════════════════════════
    Diese Funktion wird aufgerufen, sobald ein neuer Charakter fertig erstellt
    wurde. Auslöser (eines davon reicht, doppelte Aufrufe sind unschädlich):

      1) um-multicharacter  → bridge/spawn.lua (siehe install/um-multicharacter):
             TriggerEvent('custom_einreise:client:characterCreated')
      2) Export aus jedem anderen Client-Script:
             exports.custom_einreise:StartEinreise()
      3) Serverseitig:
             exports.custom_einreise:StartEinreise(source)
      4) ESX automatisch über esx:playerLoaded (isNew), siehe Config.Start.AutoStartOnNewCharacter

    Die Einreise wartet selbstständig, bis das Kleidungsmenü geschlossen ist.
    ════════════════════════════════════════════════════════════════════════
]]
function OnCharacterCreated()
    -- Cayo Perico sofort laden: der Charakter-Editor läuft bereits an Config.Start.CharacterCreationCoords
    -- (um-multicharacter Config.DefaultSpawn) – ohne Insel würde der Spieler ins Meer fallen.
    Utils.SetCayoLoaded(true)
    Einreise.Start('character_created')
end

AddEventHandler('custom_einreise:client:characterCreated', OnCharacterCreated)

exports('StartEinreise', function() return Einreise.Start('export') end)
exports('IsInEinreise', function() return Einreise.active end)
exports('GetCheckpoint', function() return Einreise.checkpoint end)

RegisterNetEvent('custom_einreise:client:start', function()
    Einreise.Start('server')
end)

RegisterNetEvent('custom_einreise:client:skipFlight', function()
    Einreise.skipFlight = true
end)

-- Testlauf vom Server (/testlegalentry, /testillegalentry): laufende Einreise wird ersetzt
RegisterNetEvent('custom_einreise:client:startTest', function(response)
    if type(response) ~= 'table' or not response.ok or not response.test then return end
    CreateThread(function()
        Einreise.NewToken() -- beendet alle Schleifen eines laufenden Checkpoints
        Utils.FadeOut()
        activate(response)

        -- Abschnitt "entfuehrung": Spieler steht direkt vor Angel, als hätte er gerade gewählt
        if response.testPrepare == 'angel' then
            local angel = Config.Angel.Coords
            local pos = Utils.Offset(angel, angel.w, vector3(0.0, 1.6, 0.0))
            Utils.SetCayoLoaded(true)
            Utils.Teleport(vector4(pos.x, pos.y, angel.z, (angel.w + 180.0) % 360.0))
            Einreise.EnsureAngel()
            Utils.FadeIn(Config.Start.FadeTime, true)
            Utils.Subtitle(Config.Angel.Lines[response.testPath], 6500)
        end

        Utils.Notify(('Testlauf %s – Abschnitt "%s". Es wird nichts gespeichert.'):format(
            response.testPath == 'legal' and 'legal' or 'illegal', tostring(response.testStage)), 'inform', 8000)
        Einreise.RunCheckpoint(response.checkpoint, response, response.resumed)
    end)
end)

RegisterNetEvent('custom_einreise:client:forceStop', function(coords)
    if not Einreise.active and not Einreise.starting then return end
    CreateThread(function()
        Utils.FadeOut()
        Einreise.NewToken()
        Utils.CleanupAll()
        if coords then Utils.Teleport(coords) end
        Einreise.Stop('admin')
        Utils.Notify('Deine Einreise wurde von einem Admin beendet.', 'inform')
    end)
end)

RegisterNUICallback('audioState', function(data, cb)
    Utils.Debug('Audio:', json.encode(data))
    if type(data) == 'table' and data.state == 'error' then
        Utils.Warn(('Musik "%s" konnte nicht abgespielt werden (%s). Liegt die MP3 unter custom_einreise/html/%s?')
            :format(tostring(data.file), tostring(data.message or 'Datei nicht gefunden'), tostring(data.file)))
    end
    cb('ok')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if Einreise.active or Einreise.starting then
        Einreise.Stop('resource_stop')
    end
end)

---------------------------------------------------------------------------
-- Tür-Cutscene
---------------------------------------------------------------------------

function Einreise.PlayDoorScene(token)
    local cfg = Config.DoorScene
    local door = Config.Start.DoorCoords
    local exit = Config.Start.DoorExitCoords
    local ped = PlayerPedId()

    Utils.FadeOut()
    if not cfg.Enabled then
        Utils.Teleport(exit)
        ClearPedTasksImmediately(ped)
        SetEntityHeading(ped, exit.w)
        FreezeEntityPosition(ped, false)
        Utils.FadeIn(Config.Start.FadeTime, true)
        return Einreise.IsValid(token)
    end

    -- Startpunkt im Laden vor der Tür
    Utils.Teleport(door, { keepFrozen = true })
    ClearPedTasksImmediately(ped)
    SetEntityHeading(ped, door.w)

    -- Feste Kamera draußen, schaut auf den Laden und folgt nur dem Spieler
    Einreise.SetHud(false)
    local camCfg = cfg.Camera
    local look = camCfg.LookAtOffset
    local camPos = camCfg.Coords
    local cam = Utils.CreateCam('door', camPos, camCfg.Fov)
    SetCamRot(cam, -12.0, 0.0, (camPos.w or 0.0) + 0.0, 2)
    PointCamAtEntity(cam, ped, look.x, look.y, look.z, true)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)

    FreezeEntityPosition(ped, false)
    Utils.BlockControls('door', Utils.ControlSets.movement)
    Utils.FadeIn(900)

    local deadline = GetGameTimer() + cfg.MaxDuration
    local played, length = Utils.PlayAnim(ped, cfg.Anim, 0, -1, 4.0, -4.0)
    if played then
        Einreise.Wait(math.max(0, math.min(length, cfg.AnimMaxTime)), token)
    end

    -- Zum Endpunkt draußen laufen
    if Einreise.IsValid(token) then
        TaskGoStraightToCoord(ped, exit.x, exit.y, exit.z, 1.0, cfg.MaxDuration, exit.w, 0.25)
        Utils.WaitFor(function()
            return not Einreise.IsValid(token) or GetGameTimer() > deadline
                or Utils.Dist2D(GetEntityCoords(ped), exit) < 0.6
        end, cfg.MaxDuration, 100)
    end
    if Einreise.IsValid(token) then
        if Utils.Dist2D(GetEntityCoords(ped), exit) > 1.5 then
            -- hängt fest (z. B. Tür abgeschlossen) → kurz abblenden und am Endpunkt absetzen
            Utils.FadeOut(400)
            ClearPedTasksImmediately(ped)
            SetEntityCoords(ped, exit.x, exit.y, exit.z, false, false, false, false)
            DoScreenFadeIn(600)
        end
        SetEntityHeading(ped, exit.w)
        Einreise.Wait(cfg.HoldAtEnd, token)
    end

    Utils.UnblockControls('door')
    SetGameplayCamRelativeHeading(0.0)
    SetGameplayCamRelativePitch(0.0, 1.0)
    RenderScriptCams(false, true, 1200, true, false)
    Einreise.Wait(1200)
    Utils.CleanupPhase('door')
    Einreise.SetHud(true)
    return Einreise.IsValid(token)
end

---------------------------------------------------------------------------
-- NPC Angel
---------------------------------------------------------------------------

function Einreise.EnsureAngel()
    if Einreise.angel and DoesEntityExist(Einreise.angel) then return Einreise.angel end
    local cfg = Config.Angel
    Einreise.angel = Utils.SpawnPed('angel', cfg.Model, cfg.Coords, { frozen = true, scenario = cfg.Scenario })
    return Einreise.angel
end

local function pathAllowed(path)
    return not Einreise.testPath or Einreise.testPath == path
end

function Einreise.ChoosePath(path)
    if Einreise.busy or Einreise.checkpoint ~= 'start' or not pathAllowed(path) then return end
    Einreise.busy = true
    local token = Einreise.token

    CreateThread(function()
        local cfg = Config.Angel
        if cfg.ConfirmChoice then
            local text = cfg.Confirm[path]
            local result = lib.alertDialog({
                header = text.header,
                content = text.content,
                centered = true,
                cancel = true,
                labels = { confirm = 'Bestätigen', cancel = 'Abbrechen' },
            })
            if result ~= 'confirm' or not Einreise.IsValid(token) then
                Einreise.busy = false
                return
            end
        end

        local target = path == 'legal' and 'legal_taxi' or 'illegal_chair'
        local ok, response = Einreise.Advance(target)
        if not ok then return end

        Utils.CleanupPhase('start')
        Utils.Subtitle(cfg.Lines[path], 6500)
        Einreise.RunCheckpoint(target, response, false)
    end)
end

local function setupAngelInteraction()
    local cfg = Config.Angel
    local angel = Einreise.EnsureAngel()
    if not angel then return end

    Utils.AddBlip('start', angel, cfg.Blip)
    Utils.AddTarget('start', angel, {
        {
            name = 'custom_einreise_legal',
            label = cfg.Target.LegalLabel,
            icon = cfg.Target.LegalIcon,
            distance = cfg.Target.Distance,
            canInteract = function() return Einreise.checkpoint == 'start' and not Einreise.busy and pathAllowed('legal') end,
            onSelect = function() Einreise.ChoosePath('legal') end,
        },
        {
            name = 'custom_einreise_illegal',
            label = cfg.Target.IllegalLabel,
            icon = cfg.Target.IllegalIcon,
            distance = cfg.Target.Distance,
            canInteract = function() return Einreise.checkpoint == 'start' and not Einreise.busy and pathAllowed('illegal') end,
            onSelect = function() Einreise.ChoosePath('illegal') end,
        },
    })
end

local function onRadiusExit(token)
    if Einreise.busy or not Einreise.IsValid(token) then return end
    Einreise.busy = true
    PlaySoundFrontend(-1, 'ERROR', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    Utils.Help(Config.Angel.RadiusMessage, Config.Angel.RadiusMessageDuration)
    Einreise.Wait(800, token)
    if Einreise.PlayDoorScene(token) then
        Utils.Subtitle(Config.DoorScene.Subtitle, Config.DoorScene.SubtitleDuration)
    end
    Einreise.busy = false
end

local function startAngelRadius(token)
    local cfg = Config.Angel
    local zone = lib.zones.sphere({
        coords = Utils.ToVec3(cfg.Coords),
        radius = cfg.Radius,
        debug = Config.Debug,
        onExit = function()
            if Einreise.checkpoint ~= 'start' then return end
            CreateThread(function() onRadiusExit(token) end)
        end,
    })
    Utils.Track('start', 'zone', zone)

    -- Begrüßung, wenn der Spieler Angel zum ersten Mal nahe kommt
    CreateThread(function()
        while Einreise.IsValid(token) do
            local angel = Einreise.angel
            if angel and DoesEntityExist(angel) and #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(angel)) < 5.0 then
                PlayPedAmbientSpeechNative(angel, 'GENERIC_HI', 'SPEECH_PARAMS_FORCE')
                return
            end
            Wait(500)
        end
    end)
end

---------------------------------------------------------------------------
-- Checkpoint: start (gemeinsamer Anfang)
---------------------------------------------------------------------------

Einreise.Handlers.start = function(token)
    Utils.FadeOut()
    Einreise.EnsureAngel()
    if not Einreise.PlayDoorScene(token) then return end
    Utils.Subtitle(Config.DoorScene.Subtitle, Config.DoorScene.SubtitleDuration)
    setupAngelInteraction()
    startAngelRadius(token)
end
