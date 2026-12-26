--[[ Lebenszyklus, Schutz, Eingabe und NUI-Brücke.
     PM ist die gemeinsame Tabelle aller Client-Module dieser Resource. ]]

PM = {
    active = false,      -- Modus läuft
    confirmed = false,   -- vom Server bestätigt
    cursor = true,       -- Mauszeiger/Menü aktiv
    hidden = false,      -- Oberfläche mit H ausgeblendet
    capturing = false,   -- Aufnahme läuft
    ready = false,       -- Oberfläche hat sich gemeldet
    staff = false,
    tab = 'camera',
    s = {},              -- aktuelle Einstellungen
    settings = {},       -- Handler: settings[key](value)
    actions = {},        -- Handler: actions[name](args)
}

local session = 0
local saved = {}
local lastCombat = -1000000
local anchor = nil
local startedAt = 0

---------------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------------

--- Natives liefern BOOLs je nach Build als true/false oder 1/0.
function PM.truthy(v) return v == true or v == 1 end

--- Uhr in ms, die auch bei angehaltener Spielzeit weiterläuft.
function PM.now() return GetNetworkTimeAccurate() end

function PM.clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

function PM.lerp(a, b, t) return a + (b - a) * t end

--- Warten ohne Abhängigkeit von der Spielzeit.
function PM.sleep(ms)
    local target = PM.now() + ms
    while PM.now() < target do Wait(0) end
end

function PM.frames(n) for _ = 1, n do Wait(0) end end

function PM.nui(message) SendNUIMessage(message) end

function PM.notify(text, kind)
    if not text then return end
    if PM.active then
        PM.nui({ action = 'toast', text = text, kind = kind or 'info' })
    else
        ESX.ShowNotification(text)
    end
end

function PM.anchor() return anchor end

--- Läuft noch dieselbe Sitzung? Für Threads, die eine Pause überdauern.
function PM.session() return PM.active and session or nil end

--- Natives erwarten für Kommazahlen echte Floats, sonst wird der Wert falsch gelesen.
local function float(v) return type(v) == 'number' and v + 0.0 or v end

for key, value in pairs(Config.Camera) do
    if key ~= 'CollisionFlags' then Config.Camera[key] = float(value) end
end
Config.Freeze.TimeScale = float(Config.Freeze.TimeScale)

-- Tasten kommen aus der NUI (html/script.js), nicht aus dem Spiel.
local held, taps = {}, {}

-- Kommt eine Bewegungstaste doch beim Spiel an, zählt sie auch. Die Figur bewegt sie nicht,
-- weil alle Spieltasten gesperrt sind.
local GAME_KEYS = { forward = 32, back = 33, left = 34, right = 35 }

function PM.down(name)
    return held[name] == true or (GAME_KEYS[name] ~= nil and PM.truthy(IsDisabledControlPressed(0, GAME_KEYS[name])))
end
function PM.tapped(name) return taps[name] == true end

---------------------------------------------------------------------------
-- Kampferkennung (lokale Vorprüfung, maßgeblich ist der Server)
---------------------------------------------------------------------------

local function markCombat() lastCombat = PM.now() end

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' then return end
    local ped = PlayerPedId()
    if args[1] ~= ped and args[2] ~= ped then return end
    markCombat()
    if PM.active and args[1] == ped and Config.Protection.Mode == 'exitOnHit' then
        PM.exit(Config.Text.hit)
    end
end)

--- Ein Schuss ohne Treffer zählt nur als Kampf, wenn andere Spieler in der Nähe sind.
local function markShot()
    local radius = Config.Combat.ShotRadius or 100.0
    local me, origin = PlayerPedId(), GetEntityCoords(PlayerPedId())
    for _, player in ipairs(GetActivePlayers()) do
        local ped = GetPlayerPed(player)
        if ped ~= me and DoesEntityExist(ped) and #(GetEntityCoords(ped) - origin) <= radius then return markCombat() end
    end
end

-- Schüsse ohne Treffer: Munitionsabnahme alle 200 ms statt IsPedShooting pro Frame.
CreateThread(function()
    local unarmed = GetHashKey('WEAPON_UNARMED')
    local weapon, ammo, clip
    while true do
        local wait = 1000
        if not PM.active then
            local ped = PlayerPedId()
            local current = GetSelectedPedWeapon(ped)
            if current ~= unarmed then
                wait = 200
                local total = GetAmmoInPedWeapon(ped, current)
                local _, inClip = GetAmmoInClip(ped, current)
                inClip = inClip or 0
                if current == weapon and (total < ammo or inClip < clip) then markShot() end
                weapon, ammo, clip = current, total, inClip
            else
                weapon = nil
            end
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------------------
-- Schutz des eigenen Charakters
---------------------------------------------------------------------------

local function setProofs(entity, on)
    SetEntityProofs(entity, on, on, on, on, on, on, on, on)
end

local function protect()
    local ped = PlayerPedId()
    saved.ped = ped
    saved.wasInvincible = PM.truthy(GetPlayerInvincible(PlayerId()))
    saved.vehicle = PM.truthy(IsPedInAnyVehicle(ped, false)) and GetVehiclePedIsIn(ped, false) or nil
    saved.protected = Config.Protection.Mode == 'passive'
    if not saved.protected then return end

    SetEntityInvincible(ped, true)
    SetPlayerInvincible(PlayerId(), true)
    setProofs(ped, true)
    SetPedCanBeDraggedOut(ped, false)
    if saved.vehicle then
        SetEntityInvincible(saved.vehicle, true)
        setProofs(saved.vehicle, true)
    end
    -- Die Kollision schalten die anderen Clients ab (remote.lua). Lokal bliebe die Figur
    -- sonst nicht in ihrer Haltung, weil ihr der Bodenkontakt fehlt.
end

local function unprotect()
    if saved.protected then
        local keep = saved.wasInvincible
        SetPlayerInvincible(PlayerId(), keep)
        for _, ped in ipairs({ saved.ped, PlayerPedId() }) do
            if DoesEntityExist(ped) then
                SetEntityInvincible(ped, keep)
                setProofs(ped, false)
                SetPedCanBeDraggedOut(ped, true)
            end
        end
        if saved.vehicle and DoesEntityExist(saved.vehicle) then
            SetEntityInvincible(saved.vehicle, false)
            setProofs(saved.vehicle, false)
        end
    end
    saved = {}
end

local function setIntegrations(on)
    LocalPlayer.state:set('invBusy', on, false) -- ox_inventory: Inventar sperren
    if GetResourceState('ox_target') == 'started' then
        pcall(function() exports.ox_target:disableTargeting(on) end)
    end
    local hook = on and Config.Hooks.onEnter or Config.Hooks.onExit
    if hook then
        local ok, err = pcall(hook)
        if not ok then print(('[photomode] Fehler im Hook: %s'):format(err)) end
    end
end

---------------------------------------------------------------------------
-- Start und Ende
---------------------------------------------------------------------------

local function checkEnter()
    local ped = PlayerPedId()
    if not ESX.PlayerLoaded or PM.truthy(IsEntityDead(ped)) or PM.truthy(IsPauseMenuActive()) then
        return false, Config.Text.dead
    end

    if not (PM.staff and Config.Combat.StaffBypass) then
        local left = Config.Combat.Cooldown - (PM.now() - lastCombat) / 1000
        if left > 0 then return false, Config.Text.combat:format(math.ceil(left)) end
    end

    if PM.truthy(IsPedInAnyVehicle(ped, false)) then
        if not Config.Protection.AllowInVehicle then return false, Config.Text.vehicle end
        local vehicle = GetVehiclePedIsIn(ped, false)
        local driver = GetPedInVehicleSeat(vehicle, -1) == ped
        if not driver and not Config.Protection.AllowAsPassenger then return false, Config.Text.passenger end
        if driver and not Config.Protection.AllowPassengers and GetVehicleNumberOfPassengers(vehicle) > 0 then
            return false, Config.Text.passengers
        end
    end

    if Config.Hooks.canEnter then
        local ok, reason = Config.Hooks.canEnter()
        if not ok then return false, reason or Config.Text.dead end
    end
    return true
end

function PM.setCursor(on)
    PM.cursor = on
    -- Der Fokus bleibt immer beim Fotomodus. So kommt keine Taste beim Spiel oder bei
    -- anderen Scripts an (Emotes, Inventar, Handy). Die Kamera bekommt ihre Tasten von der NUI.
    SetNuiFocus(true, on)
    SetNuiFocusKeepInput(false)
    PM.nui({ action = 'cursor', on = on })
end

function PM.setHidden(on)
    PM.hidden = on
    PM.setCursor(not on)
    PM.nui({ action = 'hidden', on = on })
end

local function handleInput()
    if PM.capturing or PM.Keys.busy then
        if PM.tapped('exit') and PM.Keys.busy then PM.Keys.stop() end
        return
    end
    if PM.tapped('exit') then
        if PM.hidden then PM.setHidden(false) else PM.exit() end
        return
    end
    if PM.tapped('hide') then PM.setHidden(not PM.hidden) end
    if PM.tapped('cursor') and not PM.hidden then PM.setCursor(not PM.cursor) end
    if PM.tapped('focus') then PM.Cam.pickTarget(true) end
    if PM.tapped('select') then PM.Freeze.toggleSelection() end
    if PM.tapped('keyframe') then PM.Keys.add() end
    if PM.tapped('clip') then PM.Keys.play(true) end

    if PM.tapped('shutter') or (Config.SpaceAction == 'shutter' and PM.tapped('space')) then
        PM.Capture.shoot()
    end
end

local function loop(id)
    local last = PM.now()
    while PM.active and session == id do
        local t = PM.now()
        local dt = PM.clamp((t - last) / 1000, 0.0, 0.1)
        last = t

        DisableAllControlActions(0)
        DisableAllControlActions(1)
        DisableAllControlActions(2)
        HideHudAndRadarThisFrame()
        HideHudComponentThisFrame(14) -- Fadenkreuz, falls die Figur zielt

        handleInput()
        if not PM.active then break end

        PM.Freeze.update()
        PM.Keys.update(dt)
        PM.Cam.update(dt)
        PM.World.update(dt)
        PM.Lights.draw()
        if PM.Muzzle then PM.Muzzle.draw() end -- fehlt nach einem Update ohne refresh
        PM.Capture.update()
        PM.Freeze.holdPose()
        taps = {}

        local ped = PlayerPedId()
        if PM.truthy(IsEntityDead(ped)) then
            PM.exit(Config.Text.dead)
        elseif #(GetEntityCoords(ped) - anchor) > 10.0 then
            PM.exit(Config.Text.moved)
        elseif not PM.confirmed and t - startedAt > 5000 then
            PM.exit(Config.Text.noServer)
        elseif not PM.ready and t - startedAt > 5000 then
            PM.exit(Config.Text.noUi) -- ohne Oberfläche gäbe es keine Taste zum Beenden
        elseif Config.Protection.MaxDuration > 0 and t - startedAt > Config.Protection.MaxDuration * 1000 then
            PM.exit(Config.Text.timeout)
        end
        Wait(0)
    end
end

--- Aktuell belegte Taste zum Öffnen, damit dieselbe Taste auch wieder schließt.
local function toggleKey()
    local label = GetControlInstructionalButton(0, GetHashKey(Config.Command) | 0x80000000, true)
    return type(label) == 'string' and label:match('^t_(%w+)$') or Config.DefaultKey
end

function PM.enter()
    if PM.active then return end
    local ok, reason = checkEnter()
    if not ok then return PM.notify(reason) end

    -- Sofort einfrieren, der Server bestätigt oder widerruft kurz darauf.
    session = session + 1
    PM.active, PM.confirmed, PM.capturing, PM.ready, PM.hidden = true, false, false, false, false
    held, taps = {}, {}
    PM.s = {}
    for k, v in pairs(Config.Defaults) do PM.s[k] = float(v) end
    if Config.Privacy.Mode ~= 'player' then PM.s.privacy = Config.Privacy.Mode else PM.s.privacy = Config.Privacy.Default end

    anchor = GetEntityCoords(PlayerPedId())
    startedAt = PM.now()

    local smart = PM.Freeze.start()
    protect()
    TriggerServerEvent('photomode:server:setState', true)

    PM.World.start()
    PM.Lights.start()
    PM.Keys.start()
    PM.Cam.start(smart)
    setIntegrations(true)

    PM.s.hour = GetClockHours() + GetClockMinutes() / 60
    PM.nui({
        action = 'open',
        settings = PM.s,
        smart = smart and { speed = smart.speed, amount = smart.amount } or nil,
        lights = PM.Lights.list,
        lists = {
            weather = Config.World.Weather, timecycles = PM.World.timecycles(),
            expressions = Config.Expressions, recorders = Config.Clip.Recorders,
        },
        config = {
            minFov = Config.Camera.MinFov, maxFov = Config.Camera.MaxFov,
            serverName = Config.ServerName, privacyMode = Config.Privacy.Mode,
            quality = Config.Capture.Quality, maxWidth = Config.Capture.MaxWidth,
            spaceUp = Config.SpaceAction == 'up', countdown = Config.Clip.Countdown,
            uploadWidth = Config.Upload.MaxWidth or 1920, uploadBytes = Config.Upload.TargetBytes or 700 * 1024,
            controls = Config.Controls, toggleKey = toggleKey(),
            live = PM.liveAllowed(), defaultTag = Config.Contest.DefaultTag,
        },
        staff = PM.staff,
        contest = GlobalState.photoContest,
        inVehicle = saved.vehicle ~= nil,
    })
    PM.setCursor(true)

    local id = session
    CreateThread(function() loop(id) end)
end

function PM.liveAllowed()
    local v = Config.Freeze.AllowLive
    return v == true or (v == 'staff' and PM.staff)
end

--- Beendet den Modus und setzt alles zurück. Ohne Wait(), damit es auch in onResourceStop läuft.
function PM.exit(reason)
    if not PM.active then return end
    PM.active = false
    session = session + 1

    PM.nui({ action = 'close' })
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)

    -- Jeder Schritt einzeln abgesichert: ein Fehler darf den Rest nicht verhindern.
    for _, step in ipairs({
        PM.Keys.reset, PM.Lights.reset, PM.Cam.reset, PM.World.reset,
        PM.Freeze.resetTime, unprotect, PM.Freeze.releaseAll,
        function() setIntegrations(false) end,
    }) do
        local ok, err = pcall(step)
        if not ok then print(('[photomode] Fehler beim Aufräumen: %s'):format(err)) end
    end

    PM.capturing, PM.confirmed, PM.hidden, PM.cursor = false, false, false, true
    TriggerServerEvent('photomode:server:setState', false)
    if reason then PM.notify(reason) end

    -- Verhindert, dass derselbe Tastendruck direkt das Pausemenü öffnet.
    CreateThread(function()
        local untilTime = PM.now() + 300
        while PM.now() < untilTime do
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            Wait(0)
        end
    end)
end

local arming = false

--- Wer beim Öffnen gerade schießt, wird genau beim nächsten Schuss eingefroren,
--- damit Mündungsfeuer und Rückstoß im Bild sind.
local function enterOnShot()
    if arming then return end
    arming = true
    CreateThread(function()
        local ped, deadline = PlayerPedId(), PM.now() + 250
        while PM.now() < deadline do
            if PM.truthy(IsPedShooting(ped)) then
                markShot()
                Wait(0) -- das Mündungsfeuer erscheint einen Frame nach dem Schuss
                break
            end
            Wait(0)
        end
        arming = false
        PM.enter()
    end)
end

function PM.toggle()
    if PM.active then return PM.exit() end
    local ped = PlayerPedId()
    local firing = GetSelectedPedWeapon(ped) ~= GetHashKey('WEAPON_UNARMED')
        and (PM.truthy(IsControlPressed(0, 24)) or PM.truthy(IsPedShooting(ped)))
    if firing then enterOnShot() else PM.enter() end
end

---------------------------------------------------------------------------
-- NUI-Callbacks
---------------------------------------------------------------------------

local function applySetting(key, value)
    if Config.Defaults[key] == nil and key ~= 'fov' and key ~= 'roll' then return end
    value = float(value)
    local handler = PM.settings[key]
    if handler then
        handler(value)
    else
        PM.s[key] = value
    end
end

RegisterNUICallback('set', function(data, cb)
    cb('ok')
    if not PM.active or type(data.values) ~= 'table' then return end
    for key, value in pairs(data.values) do applySetting(key, value) end
end)

RegisterNUICallback('action', function(data, cb)
    cb('ok')
    if not PM.active then return end
    local fn = PM.actions[data.name]
    if fn then fn(data.args or {}) end
end)

PM.actions.exit   = function() PM.exit() end
PM.actions.hide   = function() PM.setHidden(true) end
PM.actions.tab    = function(a) PM.tab, PM.ready = a.id, true end
PM.actions.key    = function(a)
    if a.name ~= 'click' and not Config.Controls[a.name] then return end
    if a.on then taps[a.name] = true end
    held[a.name] = a.on == true or nil
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------

RegisterNetEvent('photomode:client:stateResult', function(ok, reason, staff)
    PM.staff = staff == true
    if not PM.active then return end
    if ok then
        PM.confirmed = true
        PM.nui({ action = 'staff', on = PM.staff, live = PM.liveAllowed() })
    else
        PM.exit(reason)
    end
end)

RegisterNetEvent('photomode:client:forceExit', function(reason) PM.exit(reason) end)
RegisterNetEvent('photomode:client:perms', function(staff) PM.staff = staff == true end)

AddEventHandler('esx:onPlayerDeath', function() PM.exit() end)
AddEventHandler('esx:onPlayerSpawn', function() PM.exit() end)
AddEventHandler('playerSpawned', function() PM.exit() end)
RegisterNetEvent('esx:onPlayerLogout', function() PM.exit() end)
RegisterNetEvent('esx:playerLoaded', function() TriggerServerEvent('photomode:server:perms') end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    PM.exit()
    PM.Remote.reset()
end)

RegisterCommand(Config.Command, function()
    -- Alt+F9 startet und stoppt ShadowPlay und darf den Modus weder öffnen noch schließen.
    local alt = PM.truthy(IsControlPressed(0, 19)) or PM.truthy(IsDisabledControlPressed(0, 19))
    if not alt then PM.toggle() end
end, false)
RegisterKeyMapping(Config.Command, 'Fotomodus öffnen/schließen', 'keyboard', Config.DefaultKey)

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/' .. Config.Command, 'Fotomodus öffnen oder schließen')
    TriggerServerEvent('photomode:server:perms')
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------

exports('IsInPhotoMode', function() return PM.active end)
exports('IsPlayerInPhotoMode', function(serverId) return PM.Remote.isActive(tonumber(serverId)) end)
exports('ExitPhotoMode', function() PM.exit() end)
