Config = {}

--[[
    ╔══════════════════════════════════════════════════════════════════════╗
    ║                       custom_einreise – Konfiguration                ║
    ╚══════════════════════════════════════════════════════════════════════╝
    Alle Koordinaten sind vector4(x, y, z, heading) bzw. vector3(x, y, z).
    Koordinaten von Peds/Spielern sind "Ped-Koordinaten" (wie GetEntityCoords
    sie liefert, also ca. 1 m über dem Boden).
]]

Config.Debug = false -- true = Debug-Ausgaben in F8/Server-Konsole + sichtbare Zonen/Sichtkegel

-- 'auto' erkennt automatisch: qbx_core → es_extended → qb-core → standalone
-- Mögliche Werte: 'auto' | 'esx' | 'qb' | 'qbx' | 'standalone'
Config.Framework = 'auto'

-- Ace-Berechtigung für die Admin-Befehle (/einreise start|reset|skip|abort|status)
Config.AdminAce = 'group.admin'

-- Test-Befehle: /testlegalentry [abschnitt] [id]  und  /testillegalentry [abschnitt] [id]
-- Ein Testlauf nutzt einen eigenen Bucket und den echten Ablauf, wird aber NICHT in der Datenbank gespeichert
-- (der echte Einreise-Status des Charakters bleibt unverändert, nach einem Disconnect ist der Test beendet).
--   Legal:   tuer (Standard) | taxi | flugfeld | jet | ankunft
--   Illegal: tuer (Standard) | entfuehrung | stuhl | boot | strand | flug
Config.TestCommands = {
    Enabled = true,
    Ace = 'group.admin', -- Berechtigung (Standard wie Config.AdminAce)
    GiveRewards = false, -- true = Testläufe vergeben auch die Belohnungs-Items
}

---------------------------------------------------------------------------
-- Routing Buckets (Dimensionen)
---------------------------------------------------------------------------
Config.Buckets = {
    Min = 10,
    Max = 100,
    DisablePopulation = true, -- keine NPC-/Verkehrs-Population in der Einreise-Dimension
    -- Entity-Lockdown der Einreise-Dimension (FiveM: SetRoutingBucketEntityLockdownMode):
    --   'inactive' = Clients dürfen Entities erstellen  → NÖTIG (Taxi, Fahrer, Tug, Velum, Ersatz-Jet usw.
    --                werden vom Client des Spielers erstellt und als Netzwerk-Entities synchronisiert)
    --   'relaxed'  = vom Client erstellte SCRIPT-Entities werden blockiert → Taxi & Co. verschwinden sofort!
    --   'strict'   = Clients dürfen gar keine Entities erstellen
    -- NPC-/Verkehrs-Population bleibt über DisablePopulation trotzdem aus, die Dimension gehört nur dem Spieler.
    LockdownMode = 'inactive',
}

---------------------------------------------------------------------------
-- Start der Einreise
---------------------------------------------------------------------------
Config.Start = {
    -- Ort der Charaktererstellung (Referenz). Diesen Wert in um-multicharacter als
    -- Config.DefaultSpawn eintragen. Wird von custom_einreise selbst NICHT zum Teleport genutzt.
    CharacterCreationCoords = vector4(4156.4341, -5669.2729, 17.7745, 267.0088),

    -- Tür-Szene: Startpunkt im Laden direkt vor der Tür (Teleport-Ziel nach der Charaktererstellung) …
    DoorCoords = vector4(4244.6675, -5264.6265, 19.4291, 84.0478),
    -- … und Endpunkt draußen vor dem Laden. Hierhin wird auch zurückgesetzt (Taxi-Bereich verlassen, Reconnect).
    DoorExitCoords = vector4(4238.8071, -5266.4404, 19.4478, 173.2939),

    -- ESX: Einreise automatisch starten, wenn esx:playerLoaded einen NEUEN Charakter meldet.
    -- (Zusätzlich funktioniert immer der Hook/Export, siehe README.)
    AutoStartOnNewCharacter = true,

    -- Vor dem Start warten, bis keine NUI (Kleidungsmenü, Spawn-Auswahl …) mehr offen ist
    WaitForMenusClosed = true,
    MaxMenuWait = 600000, -- ms, danach wird trotzdem gestartet
    StartDelay = 1500, -- ms zusätzliche Wartezeit nach dem Schließen der Menüs

    FadeTime = 750, -- ms für kurze Blackscreens
}

---------------------------------------------------------------------------
-- Allgemeines Spielerverhalten während der Einreise
---------------------------------------------------------------------------
Config.Player = {
    GodMode = true, -- Spieler ist während der Einreise geschützt (Ausnahme: Stealth im 'combat'-Modus)
    -- Wie der Schutz umgesetzt wird:
    -- 'invincible'   = SetEntityInvincible: voller Schutz, Anticheats können das als Godmode werten
    -- 'friendlyfire' = kein Invincible-Flag (Empfehlung von Electron Anticheat): kein Schaden durch Spieler,
    --                  verlorene Gesundheit wird sofort aufgefüllt, ein Tod wird per automatischem Revive abgefangen
    -- 'auto'         = 'friendlyfire', wenn Electron Anticheat läuft, sonst 'invincible'
    GodModeMethod = 'auto',
    FriendlyFireAfter = true, -- Friendly Fire nach der Einreise wieder einschalten (GTA-Standard)
    DisableWeapons = true, -- Schießen/Waffenrad deaktiviert
    MaxErrorRestarts = 3, -- so oft wird ein Checkpoint nach einem Script-Fehler automatisch neu gestartet
}

---------------------------------------------------------------------------
-- HUD (ms_hud wird automatisch erkannt)
---------------------------------------------------------------------------
Config.Hud = {
    -- true  = HUD (Status, Geld, Tacho …) bleibt während der GESAMTEN Einreise aus. Die Minimap kommt
    --         außerhalb von Szenen wieder, damit Blips (Taxi, Bootssteg …) sichtbar bleiben.
    -- false = HUD nur in Szenen ausblenden (Cutscene, Taxi-Fahrt, Rundtour, Flug, Entführung …)
    HideDuringEntry = true,
}

---------------------------------------------------------------------------
-- Map-Laden: Vor jedem Teleport und jeder Kamera-Einstellung wartet das Script, bis die Map beim Spieler
-- wirklich geladen ist (Gebäude, Kollision, Interiors/MLOs, Streaming). Schnelle PCs merken davon nichts,
-- langsame bekommen mehr Zeit. In Interiors (z. B. Spawn im Flugzeug) schützt das Script zusätzlich davor,
-- durch einen noch nicht geladenen Boden zu fallen.
---------------------------------------------------------------------------
Config.MapLoad = {
    Timeout = 15000, -- ms höchstens pro Teleport (danach geht es trotzdem weiter)
    ShotTimeout = 6000, -- ms höchstens pro Kamera-Einstellung der Rundtour
    Radius = 80.0, -- m Umkreis, der vollständig geladen wird
    InteriorProbe = 1000, -- ms: so lange wird nach dem Laden noch geprüft, ob an der Stelle ein Interior/MLO liegt
    StreamWait = 4000, -- ms: so lange werden noch offene Streaming-Anfragen (Props, Texturen) abgewartet
    SettleTime = 400, -- ms: so lange muss alles ruhig geladen sein
}

-- HUD ein-/ausblenden. visible = HUD-Elemente, radar = Minimap (nil = wie visible).
-- In Szenen ist beides aus. Ein anderes HUD bindest du hier an.
Config.SetHudVisible = function(visible, radar)
    if radar == nil then radar = visible end
    DisplayRadar(radar)
    if GetResourceState('ms_hud') == 'started' then
        exports.ms_hud:setHidden(not visible) -- blendet alle ms_hud-Elemente inkl. Fahrzeug-HUD aus
    end
    -- Beispiel für ein anderes HUD: exports['mein_hud']:SetDisplay(visible)
end

---------------------------------------------------------------------------
-- Ambulance-/Medic-Skript
---------------------------------------------------------------------------
-- ms_ambulancejob (Manifest-Name hyper_medic) wird automatisch erkannt
Config.MedicResources = { 'ms_ambulancejob', 'hyper_medic' }

local function medicResource()
    for _, name in ipairs(Config.MedicResources or {}) do
        if GetResourceState(name) == 'started' then return name end
    end
    return nil
end

-- Liegt der Spieler laut Medic-Skript am Boden? ms_ambulancejob belebt den Ped sofort selbst wieder
-- (Bewusstlos-Zustand), deshalb reicht IsEntityDead dort nicht aus.
Config.IsPlayerDowned = function()
    if medicResource() then
        local state = LocalPlayer.state.medicState
        return state == 'dead' or state == 'laststand'
    end
    return false
end

-- Nach der Einreise: Verletzungen/Bewusstlos-Zustand, die während der Einreise entstanden sind, entfernen
-- (z. B. Knochenbruch durch eine Landung). Ein neuer Charakter startet gesund.
Config.ClearMedicalState = function()
    if not medicResource() then return end
    local st = LocalPlayer.state
    local injuries = st.injuries
    local injured = type(injuries) == 'table' and next(injuries) ~= nil
    if injured or st.medicState then
        if st.medicState then TriggerServerEvent('medic:sv:finished') end
        TriggerEvent('medic:cl:healed')
    end
end

-- Wiederbeleben, falls der Spieler während der Einreise stirbt (nur Stealth-'combat'-Modus relevant)
Config.RevivePlayer = function()
    if medicResource() then
        TriggerServerEvent('medic:sv:finished') -- Todesmeldung/Einsatz beim Medic-Skript schließen
        TriggerEvent('medic:cl:revive', 100, true) -- vollständig: Blackscreen, Stimme, Verletzungen, Status
        return
    end
    if GetResourceState('esx_ambulancejob') == 'started' then
        TriggerEvent('esx_ambulancejob:revive')
        return
    end
    if GetResourceState('qb-ambulancejob') == 'started' then
        TriggerEvent('hospital:client:Revive')
        return
    end
    if GetResourceState('wasabi_ambulance') == 'started' then
        TriggerEvent('wasabi_ambulance:revive')
        return
    end
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, GetEntityHeading(ped), true, false)
    ClearPedBloodDamage(ped)
    SetEntityHealth(PlayerPedId(), GetEntityMaxHealth(PlayerPedId()))
end

-- Wettersync pausieren/fortsetzen (Sturm & Strand). Unterstützt gängige Ressourcen automatisch.
-- hour: Stunde, die das Sync-Script während der Pause halten soll (cd_easytime; nil = aktuelle Stunde).
-- Rückgabe true = ein Sync-Script setzt danach selbst wieder die für alle Spieler gleiche Zeit und das Wetter.
Config.WeatherSync = function(enabled, hour)
    local handled = false
    if GetResourceState('qb-weathersync') == 'started' then
        TriggerEvent(enabled and 'qb-weathersync:client:EnableSync' or 'qb-weathersync:client:DisableSync')
        handled = true
    end
    if GetResourceState('Renewed-Weathersync') == 'started' then
        LocalPlayer.state:set('syncWeather', enabled, false)
        handled = true
    end
    if GetResourceState('cd_easytime') == 'started' then
        if enabled then
            TriggerEvent('cd_easytime:PauseSync', false)
            -- sofort die Serverzeit und das Serverwetter holen, ohne Zeitraffer-Übergang
            TriggerServerEvent('cd_easytime:SyncMe', true)
        else
            -- cd_easytime hält während der Pause selbst eine Stunde fest (ohne Angabe wäre das immer 20 Uhr)
            TriggerEvent('cd_easytime:PauseSync', true, hour or GetClockHours())
        end
        handled = true
    end
    if GetResourceState('vSync') == 'started' then
        TriggerEvent('vSync:toggle', enabled)
        handled = true
    end
    return handled
end

-- Welches Carkeys-Script läuft? (ms_carkeys heißt intern nx_carkeys – beide Ordnernamen werden erkannt)
local function carkeysResource()
    if GetResourceState('ms_carkeys') == 'started' then return 'ms_carkeys' end
    if GetResourceState('nx_carkeys') == 'started' then return 'nx_carkeys' end
    return nil
end

-- Fahrzeugschlüssel (clientseitig). kind: 'tug' = Boot in der Einreise, 'pablo' = Pablos Auto,
-- 'owned' = Pablos Auto nach dem Anmelden bei Benno (neues Kennzeichen)
Config.GiveVehicleKeys = function(vehicle, plate, kind)
    local carkeys = carkeysResource()
    if carkeys then
        -- Tug: ohne Schlüssel fahrbar. Pablos Auto bekommt einen echten Schlüssel vom Server (siehe unten).
        if kind == 'tug' then exports[carkeys]:SetNoKeyVehicle(vehicle) end
    elseif GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerEvent('vehiclekeys:client:SetOwner', plate)
    elseif GetResourceState('wasabi_carlock') == 'started' then
        exports.wasabi_carlock:GiveKey(plate)
    elseif GetResourceState('MrNewbVehicleKeys') == 'started' then
        exports.MrNewbVehicleKeys:GiveKeys(vehicle)
    end
end

-- Serverseitiger Teil der Schlüsselvergabe (ms_carkeys: Leih-Schlüssel aufs Kennzeichen, qbx_vehiclekeys)
Config.GiveVehicleKeysServer = function(source, vehicle, plate, kind)
    local carkeys = carkeysResource()
    if carkeys then
        if kind == 'pablo' or kind == 'owned' then exports[carkeys]:GiveTempKey(source, plate) end
        -- angemeldetes Auto: Besitzliste neu laden, damit auch der Schlüsselbund vom Schlüsseldienst passt
        if kind == 'owned' then exports[carkeys]:RefreshOwnedVehicles(source) end
    elseif GetResourceState('qbx_vehiclekeys') == 'started' then
        exports.qbx_vehiclekeys:GiveKeys(source, vehicle)
    end
end

-- Cayo Perico Insel laden, solange die Einreise läuft (falls du keinen eigenen Cayo-Loader hast)
Config.CayoPerico = {
    Enabled = true,
    UnloadOnFinish = true, -- beim Abschluss wieder entladen (Los Santos wird normal geladen)
}

---------------------------------------------------------------------------
-- Tür-Cutscene (im Stil von Michaels Haustür-Szene)
---------------------------------------------------------------------------
Config.DoorScene = {
    Enabled = true,
    -- Ablauf: Spieler steht am Startpunkt (Config.Start.DoorCoords), drückt die Tür auf und läuft zum
    -- Endpunkt (Config.Start.DoorExitCoords). Die Kamera steht dabei fest draußen und schaut ihm nur hinterher.
    Anim = { dict = 'anim@apt_trans@hinge_l', clip = 'ext_player' }, -- Tür aufdrücken
    AnimMaxTime = 4000, -- ms, maximal so lange läuft die Tür-Animation, bevor er zum Endpunkt geht
    MaxDuration = 15000, -- ms Sicherheitslimit bis zum Endpunkt (hängt er fest, wird er kurz abgeblendet hingesetzt)
    HoldAtEnd = 800, -- ms, die die Kamera am Endpunkt noch stehen bleibt
    Camera = {
        -- Feste Position draußen mit Blick auf den Laden (w = Blickrichtung beim Start)
        Coords = vector4(4230.2656, -5264.3247, 24.8641, 268.0423),
        LookAtOffset = vector3(0.0, 0.0, 0.35), -- Kamera folgt dem Spieler (+ diese Höhe), Position bleibt fest
        Fov = 50.0,
    },
    Subtitle = 'Sprich mit ~y~Angel~s~, er hilft dir in die Stadt',
    SubtitleDuration = 8000,
}

---------------------------------------------------------------------------
-- NPC Angel
---------------------------------------------------------------------------
Config.Angel = {
    Model = 'a_m_y_latino_01',
    Coords = vector4(4241.5356, -5270.9927, 19.4297, 80.4315),
    Scenario = 'WORLD_HUMAN_STAND_IMPATIENT',
    Radius = 70.0, -- Spieler darf sich max. so weit von Angel entfernen
    RadiusMessage = 'Du hast den Radius verlassen, rede mit Angel damit du deine Einreise beenden kannst',
    RadiusMessageDuration = 7000,
    Blip = { Enabled = true, Sprite = 280, Color = 5, Scale = 0.85, Label = 'Angel' },
    Target = {
        Distance = 2.5,
        LegalLabel = 'Legale Einreise',
        LegalIcon = 'fa-solid fa-plane-arrival',
        IllegalLabel = 'Illegale Einreise',
        IllegalIcon = 'fa-solid fa-skull-crossbones',
    },
    ConfirmChoice = true, -- Sicherheitsabfrage, bevor der Weg endgültig gewählt wird
    Confirm = {
        legal = {
            header = 'Legale Einreise',
            content = 'Du reist mit Taxi und Privatjet offiziell nach Los Santos ein und erhältst einen **Ausweis**.  \nDiese Entscheidung kann nicht rückgängig gemacht werden.',
        },
        illegal = {
            header = 'Illegale Einreise',
            content = 'Du lässt dich vom Kartell rüberschmuggeln. **Kein Ausweis**, dafür wartet nach der Landung Pablo mit deiner Startausrüstung.  \nDiese Entscheidung kann nicht rückgängig gemacht werden.',
        },
    },
    Lines = {
        legal = 'Angel: Gute Wahl, Amigo. Pfeif dir unten an der Straße ein Taxi, es bringt dich zum Flugfeld.',
        illegal = 'Angel: Illegal, hm? Ich kenne da ein paar Leute... bleib einfach ganz ruhig stehen.',
    },
}

---------------------------------------------------------------------------
-- PFAD 1: LEGALE EINREISE
---------------------------------------------------------------------------
Config.Legal = {}

Config.Legal.Taxi = {
    VehicleModel = 'taxi',
    DriverModel = 'a_m_y_stlat_01',
    Plate = 'CAYOTAXI',
    Spawn = vector4(4227.5391, -5163.8838, 15.1767, 174.1396),

    -- Route 1 und Route 2 waren in der Vorgabe identisch (4228.9546, -5205.8979). Ein doppelter Wegpunkt
    -- bringt nichts (das Taxi stünde sofort "am Ziel"), daher wurde Route 2 dedupliziert/entfernt.
    Route = {
        vector4(4228.9546, -5205.8979, 19.2448, 179.9015), -- Route 1 (= Route 2)
        vector4(4227.5195, -5254.2832, 19.1607, 177.6617), -- Route 3
        vector4(4230.0864, -5311.5825, 18.8862, 180.8790), -- Route 4
        vector4(4230.8359, -5432.8853, 19.7491, 175.7991), -- Route 5
    },
    Despawn = vector4(4216.8701, -5501.1484, 18.5098, 169.6003),

    Speed = 9.0, -- m/s (≈ 32 km/h)
    DrivingStyle = 786603,
    IgnoreRoads = true, -- lokale Navmesh-Wegfindung (wichtig auf Cayo, dort gibt es kaum Straßenknoten)
    WaypointRadius = 7.0, -- m: Radius für den letzten Punkt (Despawn)
    -- Autopilot: Das Taxi fährt Spawn → Route → Despawn als EINE durchgehende Linie mit gleichmäßigem Tempo und
    -- bleibt an keinem Wegpunkt stehen (die GTA-KI bremst sonst vor jedem Ziel ab). Angehalten wird nur, wenn der
    -- Spieler vor dem Taxi auf der Fahrbahn steht oder es herangepfiffen wurde.
    Autopilot = {
        Enabled = true, -- false = GTA-KI fährt Punkt für Punkt (alte Variante)
        TurnRate = 45.0, -- °/s maximale Drehung (weiche Kurven)
        Acceleration = 2.5, -- m/s² Anfahren
        Braking = 7.0, -- m/s² Bremsen
        BrakeDistance = 12.0, -- m: steht der Spieler so weit vor dem Taxi auf der Spur, hält es an
        LookAhead = 9.0, -- m: Lenkpunkt voraus auf der Strecke
    },
    -- Nur ohne Autopilot: Zwischenpunkte gelten in diesem Radius schon als erreicht
    PassRadius = 22.0,
    -- Das Taxi startet am Spawn-Punkt und fährt die Route bis zum Despawn-Punkt ab. Erst wenn es dort ankommt
    -- (= der Spieler hat es verpasst), erscheint der Countdown und nach RespawnDelay startet ein neues Taxi.
    RespawnDelay = 60000, -- ms (60000 = 1 Minute)
    MissedMessage = 'Du hast das Taxi verpasst. In %s kommt ein neues Taxi.', -- %s = z. B. "1 Minute"
    CountdownText = 'Nächstes Taxi in %s', -- %s = mm:ss
    -- Gelöscht wird ein Taxi NUR am Despawn-Punkt. Hängt es fest (StuckTimeout ms ohne Bewegung), setzt es
    -- kurz zurück und fährt neu an; ist es gerade nicht zu sehen, wird es zum nächsten Wegpunkt versetzt.
    StuckTimeout = 20000,

    WhistleKey = 74, WhistleKeyLabel = 'H', -- 74 = INPUT_VEH_HEADLIGHT (H)
    EnterKey = 23, EnterKeyLabel = 'F', -- 23 = INPUT_ENTER (F)
    WhistleDistance = 45.0,
    EnterDistance = 6.0,
    WhistleAnim = { dict = 'rcmnigel1c', clip = 'hailing_whistle_waive_a' },
    HailTimeout = 20000, -- ms, nach denen das Taxi auf jeden Fall anhält
    WaitTimeout = 60000, -- ms wartet das angehaltene Taxi, danach fährt es weiter

    -- Bewegungsradius während auf das Taxi gewartet wird (deckt die gesamte Taxistrecke ab)
    Boundary = { Center = vector3(4229.0, -5332.0, 19.0), Radius = 235.0 },
    BoundaryMessage = 'Bleib in der Nähe der Straße und warte auf das Taxi',

    Blip = { Enabled = true, Sprite = 198, Color = 5, Scale = 0.8, Label = 'Taxi' },

    RideDuration = 5500, -- ms Fahr-Cutscene vor dem Blackscreen
    RideCamOffset = vector3(-4.5, 5.5, 1.6), -- Kamera relativ zum Taxi
    Arrival = vector4(4510.3110, -4518.7144, 4.1431, 204.3039), -- Cayo Perico Airfield
    AutoExitAfter = 10000, -- ms, danach wird der Spieler automatisch ausgestiegen
    -- Nach dem Aussteigen am Airfield fährt das Taxi an und ist nach dieser Zeit verschwunden (blendet aus)
    DespawnAfterExit = 4000, -- ms (0 = fährt stattdessen zurück zu seiner Strecke und verschwindet am Despawn-Punkt)
    ReturnSpeed = 14.0, -- m/s auf dem Rückweg (nur bei DespawnAfterExit = 0)

    Subtitles = {
        Waiting = 'Pfeif dir an der Straße ein ~y~Taxi~s~ heran',
        Ride = 'Taxifahrer: Zum Flugfeld? Kein Problem, lehn dich zurück.',
        Exit = 'Steig aus dem ~y~Taxi~s~ aus',
    },
}

Config.Legal.Airfield = {
    Luxor = {
        Model = 'luxor',
        Coords = vector4(4456.5142, -4508.1250, 4.1842, 108.4996),
        OpenDoor = true,
        DoorIndex = 0,
    },
    EnterKey = 23, EnterKeyLabel = 'F',
    EnterDistance = 8.0, -- Abstand zur Flugzeugtür
    EnterDelay = 1000, -- ms nach dem Einsteigen bis zum Blackscreen
    Blip = { Enabled = true, Sprite = 423, Color = 3, Scale = 0.9, Label = 'Luxor' },
    Subtitle = 'Geh zum ~b~Luxor~s~ und steig ein',
    TargetLabel = 'In den Luxor einsteigen',
}

-- Koordinaten des Fiv3Devs Private-Jet/Cockpit-MLO (Spawnpunkt im Jet).
-- vector4(0.0, 0.0, 0.0, 0.0) = kein MLO, dann nutzt das Script den Fallback-Flug (echter, fliegender Luxor).
Config.JetInteriorCoords = vector4(-717.5898, 1437.6641, -81.4979, 194.5480)

Config.Legal.Jet = {
    MaxRadius = 14.0, -- m um Config.JetInteriorCoords, die der Spieler sich bewegen darf
    MaxHeightDiff = 3.5, -- m Höhenunterschied, bevor zurückgesetzt wird
    InteriorLoadTimeout = 8000, -- ms, bis das MLO geladen sein muss, sonst Fallback-Flug
    FallbackToFlight = true, -- MLO nicht gefunden → automatischer Fallback-Flug
    LeaveMessage = 'Du kannst den Jet während des Fluges nicht verlassen',
    CamShake = { Name = 'ROAD_VIBRATION_SHAKE', Amplitude = 0.12 },

    FallbackFlight = {
        Model = 'luxor',
        PilotModel = 's_m_m_pilot_02',
        Start = vector4(3600.0, -3900.0, 650.0, 75.0), -- Startpunkt in der Luft
        Destination = vector3(-1336.0, -3044.0, 600.0), -- fliegt Richtung LSIA und kreist dort
        Speed = 60.0,
        Seat = 2, -- Kabinenplatz
        MinHeightAboveGround = 150.0,
    },
}

Config.Legal.Flight = {
    Duration = 240000, -- ms (4 Minuten)
    MinResumeTime = 30000, -- ms Restflug nach einem Reconnect mindestens
    ShowTimer = true, -- Restzeit als TextUI anzeigen
    AllowAdminSkip = true, -- /einreise skip [id] beendet den Flug sofort
    Subtitle = 'Lehn dich zurück, der Flug nach ~g~Los Santos~s~ dauert ein paar Minuten',
}

Config.Legal.Arrival = {
    -- 'both'     = erst die originale GTA-Online-Intro-Cutscene (Tennis, Flug, Landung), danach die Rundtour
    -- 'cutscene' = nur die Cutscene (lädt sie nicht, wird automatisch die Rundtour gezeigt)
    -- 'tour'     = nur die Rundtour
    Mode = 'both',
    Cutscene = 'MP_INTRO_CONCAT',
    -- Abschnitte von MP_INTRO_CONCAT (Bitmaske): 0 = Tennis-Montage, 1 = Flug im Flugzeug, 2 = Landeanflug/Landung,
    -- danach (Mann 3+4 / Frau 5+6) = Ankunft am Flughafen mit Lamar. Original-GTA: 31 (Mann) / 103 (Frau).
    -- 7 = nur Abschnitte 0–2 → komplettes Tennisspiel, Flug und Landung bis zum Aufsetzen, KEIN Lamar.
    PlaybackListMale = 7,
    PlaybackListFemale = 7,
    -- Wie im Original-Script steht der (unsichtbare) Spieler während der Cutscene am Vespucci Beach bei den
    -- Tennisplätzen. Nur dann lädt GTA die Umgebung dort – sonst fehlt der Tennis-Abschnitt am Anfang komplett.
    CutsceneStartCoords = vector3(-1148.286, -1639.737, 5.1067),
    CutsceneLoadRadius = 150.0, -- m, die dort vor dem Start geladen werden
    -- Den Jet der Cutscene stellt wie im Original das Script (ohne ihn fehlt das Flugzeug beim Überflug und bei der
    -- Landung), inkl. Triebwerks-Abgasen und Reifenqualm beim Aufsetzen. nil = nicht erzeugen.
    PlaneModel = 'p_cs_mp_jet_01_s',
    PlanePtfxAsset = 'scr_mp_creator',
    HideLamar = true, -- Lamar + sein Auto zusätzlich ausblenden
    -- Die Cutscene läuft vollständig bis zu ihrem Ende. Notbremse: nach diesem Abschnitt abbrechen (nil = nie)
    CutAfterSection = nil,
    LoadTimeout = 15000,
    MaxDuration = 240000, -- ms Sicherheitslimit
    HidePassengers = false,
    PassengerModels = {
        'a_m_y_business_02', 'a_f_y_business_02', 'a_m_m_business_01', 'a_f_y_tourist_01',
        'a_m_y_hipster_01', 'a_f_y_hipster_02', 'a_m_m_tourist_01',
    },

    -- Name unter jedem gezeigten Gebäude: 'nui' = große Einblendung unten mittig (+ Stadtteil darunter),
    -- 'subtitle' = GTA-Untertitel, 'none' = aus
    Captions = 'nui',
    CaptionZone = true, -- Stadtteil automatisch unter den Namen schreiben (sub = '…' im Eintrag überschreibt das)

    -- Uhrzeit und Wetter NUR für den einreisenden Spieler (clientseitig). Der Wettersync wird solange pausiert,
    -- danach bekommt der Spieler wieder die echte Uhrzeit und das echte Wetter.
    Environment = {
        Enabled = true,
        Hour = 20, Minute = 0,
        Weather = 'EXTRASUNNY',
        DuringCutscene = true, -- auch schon während der Tennis-Cutscene (false = erst ab der Rundtour)
        -- Danach (noch im Schwarzbild vor dem Spawn) gilt sofort wieder die für alle Spieler gleiche Serverzeit
        -- deines Zeit-Scripts (cd_easytime, qb-weathersync, Renewed, vSync). So lange bleibt das Bild schwarz:
        SyncDelay = 1500, -- ms
    },

    -- Musik während der Rundtour (Datei in html/sounds/ ablegen, z. B. html/sounds/tour_song.mp3)
    Music = {
        Enabled = true,
        File = 'sounds/tour_song.mp3', -- relativ zu html/
        Volume = 0.15, -- 0.0 – 1.0
        FadeIn = 2000, -- ms
        FadeOut = 3000, -- ms am Ende der Rundtour
        Loop = true, -- Song wiederholen, falls die Tour länger ist als der Song
    },

    -- Einstellungen mit publicDimension = true laufen in Dimension 0 (echte Welt, andere Spieler sind zu sehen).
    -- Der einreisende Spieler bleibt dabei unsichtbar, ohne Kollision und steht HiddenDepth m unter der Kamera
    -- im Boden – andere Spieler sehen ihn nicht. Danach geht es sofort zurück in die eigene Dimension.
    HiddenDepth = 15.0,
    PublicDimensionDelay = 1500, -- ms Schwarzbild, damit Spieler und Fahrzeuge in der Nähe geladen sind
    PublicDimensionMaxTime = 30000, -- ms: Server holt den Spieler spätestens dann zurück (Sicherheitsnetz)

    -- Rundtour nach der Cutscene (Reihenfolge = Reihenfolge der Einträge)
    -- text = Name, der unter dem Gebäude eingeblendet wird
    -- type 'flight': Kameraflug von from nach to mit Blick auf lookAt
    -- type 'drive' : Vorbeifahrt wie aus einem Auto heraus, from/to = vector4 (Position + Blickrichtung)
    -- type 'static': feste Kamera an coords (Position + Blickrichtung), leichter Schwenk (pan °) und Zufahrt (push m)
    -- type 'ped'   : Kamera auf eine Person (z. B. Schlüsseldienst), optional Hilfe-Text oben links (help)
    -- publicDimension = true: diese Einstellung zeigt Dimension 0 (siehe oben), nur dort, wo es gesetzt ist
    -- pitch = Neigung der Kamera in Grad (negativ = nach unten), duration in ms
    Tour = {
        -- 1. RevHub zuerst (Dimension 0: echte Spieler sind zu sehen)
        { type = 'drive', from = vector4(-833.2903, -2030.7203, 9.1579, 263.7081), to = vector4(-761.2784, -1960.9106, 8.8144, 219.2711), height = 0.5, pitch = 4.0, shake = 0.5, duration = 8000, text = 'RevHub', publicDimension = true },
        -- 2. danach das Staatsgefängnis
        { type = 'flight', from = vector3(1450.0, 2380.0, 170.0), to = vector3(1530.0, 2460.0, 135.0), lookAt = vector3(1690.0, 2600.0, 45.0), duration = 7000, text = 'San Andreas Strafanstalt', sub = 'Staatsgefängnis' },
        { type = 'flight', from = vector3(95.0, -1075.0, 120.0), to = vector3(270.0, -1055.0, 100.0), lookAt = vector3(195.0, -935.0, 30.0), duration = 7000, text = 'Legion Square' },
        { type = 'drive', from = vector4(-49.0884, -1185.1077, 44.0580, 28.7326), to = vector4(-153.2332, -1186.8737, 40.5794, 357.9061), height = 0.5, pitch = 8.0, shake = 0.6, duration = 8000, text = 'Mile High Club' },
        { type = 'flight', from = vector3(-2000.0, -1450.0, 95.0), to = vector3(-1820.0, -1260.0, 70.0), lookAt = vector3(-1650.0, -1100.0, 15.0), duration = 7000, text = 'Del Perro Pier' },
        { type = 'static', coords = vector4(-627.9956, 209.8751, 116.5808, 24.8350), pitch = -15.0, pan = 6.0, push = 8.0, duration = 6500, text = 'San Andreas Medical Department' },
        { type = 'static', coords = vector4(-457.9359, -284.0736, 88.6428, 42.6303), pitch = -15.0, pan = 6.0, push = 8.0, duration = 6500, text = 'Department of Justice (DOJ)' },
        { type = 'static', coords = vector4(-484.9241, -679.9279, 65.3997, 45.0319), pitch = -12.0, pan = 6.0, push = 8.0, duration = 6500, text = 'San Andreas Mega Mall' },
        -- Vorletzte Einstellung: Vorbeifahrt einer Tuning-Gruppe (direkt vor dem Schlüsseldienst).
        -- Die Kamera fährt wie aus dem Auto, der Konvoi überholt auf der linken Spur.
        {
            type = 'drive', from = vector4(171.6649, -528.1617, 34.0853, 271.4162), to = vector4(327.5585, -526.4977, 34.0598, 270.7326),
            height = 0.5, pitch = 1.0, shake = 0.5, duration = 10000, text = 'Tuning-Szene von Los Santos',
            convoy = {
                -- Genau diese Autos in dieser Reihenfolge, jedes mit festem Tuning (keine Ersatz- oder Zufallsautos).
                -- paint: GTA-Farbindex (primary/secondary = Lack, pearl = Perllack, wheels = Felgenfarbe)
                -- mods : Teil = Index wie in den ESX/QB-Fahrzeugdaten (modSpoilers = 4 → spoiler = 4).
                --        Teile: spoiler, frontBumper, rearBumper, sideSkirt, exhaust, frame, grille, hood, fender,
                --        rightFender, roof, livery … – zählt dein Tuning-Menü ab 1, jeweils 1 abziehen.
                -- neon : Unterbodenbeleuchtung (R, G, B), optional xenon (0–12), windowTint (0–6), livery
                -- alternatives: weitere Spawnnamen, falls das Addon auf deinem Server anders heißt
                cars = {
                    {
                        model = 'm3g80', plate = 'M3 G80',
                        paint = { primary = 0, secondary = 0 }, -- Lackierung 0 (Metallic Black)
                        mods = { spoiler = 4 },
                        neon = { 255, 5, 190 }, -- Pink
                    },
                    {
                        model = 'elegy2', plate = 'ELEGY',
                        paint = { primary = 84, secondary = 84, pearl = 92 }, -- Primär/Sekundär 84, Perllack 92
                        neon = { 94, 255, 1 }, -- Grün
                    },
                    {
                        model = 'gstrz1', alternatives = { 'gstjrz1' }, plate = 'GSTR Z1',
                        -- Schneeweiß: 111 = Metallic White (Eisweiß), andere Weißtöne: 112 Frost White, 134 Pure White
                        paint = { primary = 111, secondary = 111 },
                        mods = { spoiler = 4, frontBumper = 12, rearBumper = 5, sideSkirt = 6, exhaust = 4, hood = 2 },
                        neon = { 0, 255, 255 }, -- Cyan
                    },
                },
                drivers = { 'a_m_y_carclub_01', 'a_m_y_stbla_02' },
                mode = 'overtake', -- 'overtake' = überholt von hinten | 'oncoming' = kommt entgegen
                lane = -3.6, -- m seitlich der Kamera (negativ = links)
                behind = 16.0, -- m: so weit hinter der Kamera startet das erste Auto
                gap = 14.0, -- m Abstand zwischen den Autos
                extraSpeed = 9.0, -- m/s schneller als die Kamera
            },
        },
        -- Schlüsseldienst aus ms_carkeys (Config.Locksmith.Coords). Hinweis oben links + Wegpunkt nach der Ankunft.
        {
            type = 'ped', coords = vector4(158.7240, 6653.3477, 31.6672, 143.3575),
            model = 's_m_m_autoshop_01', scenario = 'WORLD_HUMAN_CLIPBOARD',
            distance = 4.5, side = 1.4, height = 0.5, duration = 8000,
            text = 'Schlüsseldienst für dein Fahrzeug',
            help = 'Geh hier zuerst hin bevor du dir ein Auto Kaufst', helpDuration = 10000,
            waypoint = true, -- nach der Ankunft GPS-Wegpunkt hierhin setzen
        },
    },
    HelpAfterSpawn = 8000, -- ms: Hinweis des Wegpunkt-Ziels nach der Ankunft noch einmal oben links (0 = aus)
    SpawnCoords = vector4(-1094.5128, -2881.0078, 18.4464, 329.9240),
    Shard = { Enabled = true, Title = '~g~Willkommen in Los Santos', Subtitle = 'Deine legale Einreise ist abgeschlossen', Duration = 6000 },
}

---------------------------------------------------------------------------
-- PFAD 2: ILLEGALE EINREISE
---------------------------------------------------------------------------
Config.Illegal = {}

Config.Illegal.Kidnap = {
    Enabled = true,
    -- Ablauf wie im GTA-V-Zufallsereignis "Snatched": Die Entführung findet genau dort statt, wo der Spieler gerade
    -- steht. Er kann sich umsehen, aber nicht bewegen. Der Van fährt geradeaus heran und hält so, dass der Spieler
    -- exakt neben der Schiebetür steht; zwei Entführer springen hinten heraus und ziehen ihn hinein.
    -- Die Fahrtrichtung sucht sich das Script selbst: Der Van braucht Platz, und dahinter eine freie Gerade.
    VanModel = 'burrito3', -- muss ein Burrito sein (die Tür-Animation gehört zum Burrito-Modell)
    PreferredHeading = nil, -- nil = so, dass sich der Spieler nicht drehen muss | Zahl = Wunsch-Fahrtrichtung in Grad
    ApproachDistance = 35.0, -- m Anlauf (freie Gerade), von hier fährt der Van los
    MinApproach = 12.0, -- m: Richtungen mit weniger freier Strecke werden nur genommen, wenn es keine bessere gibt
    VanSpeed = 11.0, -- m/s beim Heranfahren
    ApproachTimeout = 12000, -- ms, spätestens dann hält der Van
    DriverModel = 'g_m_y_mexgoon_02',
    KidnapperModels = { 'g_m_y_mexgoon_01', 'g_m_y_mexgoon_03' },
    -- Synchronisierte Szene aus dem Original (Opfer + 2 Entführer + Van-Türen)
    DragScene = {
        dict = 'random@kidnap_girl',
        victim = 'ig_1_girl_drag_into_van',
        guy1 = 'ig_1_guy1_drag_into_van',
        guy2 = 'ig_1_guy2_drag_into_van',
        van = 'drag_into_van_burr',
        rate = 1.25, -- wie im Original
        fadeAtPhase = 0.82, -- ab diesem Fortschritt (0–1) wird abgeblendet (Spieler ist dann im Van)
    },
    MaxDuration = 16000, -- ms Sicherheitslimit für die Zieh-Szene
    BlackscreenTime = 2500, -- ms Schwarzbild nach der Entführung ("Stunden später")
    Lines = {
        'Entführer: ¡No te muevas! Keine Bewegung!',
        'Entführer: Rein in den Van, los!',
    },
}

Config.Illegal.Chair = {
    -- Position des Stuhls (Spieler-Koordinate wie von /coords). Der Fußboden darunter wird automatisch gesucht,
    -- der Stuhl steht fest (eingefroren) genau dort – nichts kann mehr unter die Map fallen.
    Coords = vector4(3730.9319, -5516.2349, 18.5893, 106.5980),
    SpawnChairProp = true, -- false, falls an der Stelle bereits ein Stuhl im MLO steht
    ChairProp = 'prop_torture_ch_01', -- Folterstuhl aus der GTA-V-Mission "By the Book"
    -- Der Stuhl wird automatisch mit seiner Unterkante auf den Fußboden gestellt (Modellmaße), der Spieler sitzt
    -- mit. Steht er trotzdem zu tief/hoch: hier in Metern nachjustieren (z. B. 0.1 = 10 cm höher).
    HeightOffset = 0.0,
    -- Gefesselt auf dem Stuhl: synchronisierte Szene aus derselben Mission. Stuhl- und Opfer-Animation gehören
    -- zusammen, dadurch sitzt der Charakter wirklich auf dem Stuhl (Blickrichtung = Coords.w).
    TiedScene = { dict = 'missfbi3_wrench', victim = 'wrench_idle_victim', chair = 'wrench_idle_chair' },
    -- Nur Fallback, falls die Szene nicht startet:
    ChairOffset = vector3(0.0, -0.25, 0.0), -- relativ zur Sitzposition (rechts, vorne, hoch)
    ChairHeadingOffset = 180.0, -- Drehung des Stuhl-Props relativ zur Blickrichtung des Spielers
    SitAnim = { dict = 'timetable@ron@ig_5_p3', clip = 'ig_5_p3_base' },
    WakeUpFadeTime = 4000,
    WakeUpBlur = 'hud_def_blur',

    CartelModels = { 'g_m_m_mexboss_01', 'g_m_y_mexgoon_01', 'g_m_y_mexgoon_02', 'g_m_y_mexgoon_03' },
    CartelWeapon = 'WEAPON_PISTOL',
    -- Positionen relativ zum Stuhl: x = rechts, y = vorne, z = hoch | aim = true → zielt auf den Spieler, scenario = Scenario-Name
    Cartel = {
        { offset = vector3(-2.2, 2.6, 0.0), aim = true },
        { offset = vector3(2.4, 2.2, 0.0), aim = true },
        { offset = vector3(-3.2, -1.5, 0.0), scenario = 'WORLD_HUMAN_SMOKING' },
        { offset = vector3(3.0, -2.2, 0.0), scenario = 'WORLD_HUMAN_GUARD_STAND' },
    },

    -- HINWEIS: 'ig_trevor' existiert in GTA V nicht. Das Trevor-Model heißt 'player_two'.
    TrevorModel = 'player_two',
    TrevorStartOffset = vector3(0.0, 4.0, 0.0),
    -- Trevor läuft seitlich um den Stuhl herum (nicht durch ihn hindurch) und stellt sich direkt dahinter
    TrevorSideOffset = 1.1, -- m seitlich vom Stuhl
    TrevorBehindDistance = 0.8, -- m hinter dem Spieler
    UntieAnim = { dict = 'mp_arresting', clip = 'a_uncuff' },
    Dialog = {
        { text = 'Trevor: Na sieh mal einer an, Dornröschen ist wach.', duration = 4500 },
        { text = 'Trevor: Angel schuldet mir noch einen Gefallen. Und du bist dieser Gefallen.', duration = 5000 },
        { text = 'Trevor: Halt still, ich mach dich los. Nicht, dass ich es mir anders überlege.', duration = 4500 },
    },
    AfterUntie = { text = 'Trevor: Mein Boot liegt unten am Steg. Komm mit, ich hab die Schlüssel.', duration = 5000 },
    TeleportToDock = false, -- true = Spieler wird nach der Szene direkt zum Steg teleportiert
}

Config.Illegal.Dock = {
    TrevorCoords = vector4(3602.0222, -5485.5103, 5.5658, 222.1915),
    TrevorScenario = 'WORLD_HUMAN_SMOKING',
    Boat = {
        Model = 'tug',
        Coords = vector4(3601.8438, -5493.6392, 0.9181, 93.6441),
        Plate = 'EINREISE',
    },
    GiveAnimGiver = { dict = 'mp_common', clip = 'givetake1_a' },
    GiveAnimReceiver = { dict = 'mp_common', clip = 'givetake1_b' },
    KeyProp = 'p_car_keys_01',
    TargetLabel = 'Schlüssel von Trevor nehmen',
    Blip = { Enabled = true, Sprite = 280, Color = 1, Scale = 0.85, Label = 'Trevor' },
    -- Wegpunkt zum Bootssteg (mit GPS-Route), verschwindet bei der Schlüsselübergabe
    DockBlip = { Enabled = true, Sprite = 356, Color = 5, Scale = 0.9, Label = 'Bootssteg', Route = true },
    BoatBlip = { Enabled = true, Sprite = 410, Color = 3, Scale = 0.85, Label = 'Tug' },
    Subtitles = {
        GoToDock = 'Folge ~y~Trevor~s~ zum ~y~Bootssteg~s~ (Markierung auf der Karte)',
        Handover = 'Trevor: Hier, die Schlüssel für den Tug. Bring ihn heil rüber... oder auch nicht.',
        Drive = 'Steig in den ~b~Tug~s~ und fahr aufs Meer hinaus',
    },
}

Config.Illegal.Storm = {
    -- Rein zeitbasiert (keine Strecke): Gezählt wird nur die Zeit, in der der Spieler im Tug sitzt.
    -- TriggerAfter + Duration = 30 Sekunden Fahrt, dann sinkt der Tug.
    TriggerAfter = 10000, -- ms im Tug, danach zieht der Sturm auf
    Weather = 'THUNDER',
    Transition = 8.0, -- Sekunden Wetterübergang (kurz, damit der Sturm in 20 s voll da ist)
    RainLevel = 1.0,
    WindSpeed = 12.0,
    WaveIntensity = 3.5,
    Lightning = true,
    Duration = 20000, -- ms Sturm, danach Knall und der Tug sinkt (10 s + 20 s = nach 30 Sekunden Fahrt)
    Subtitle = '~c~Ein Sturm zieht auf...',
    Explosion = {
        Type = 15, -- EXP_TAG_BOAT
        Offset = vector3(0.0, -6.0, 0.5),
        Shake = 'LARGE_EXPLOSION_SHAKE',
        ShakeAmplitude = 0.55,
    },
    Fire = { asset = 'core', name = 'fire_wrecked_plane_cockpit', offset = vector3(0.0, -5.0, 1.0), scale = 1.4 },
    Sink = {
        Duration = 8000, -- ms Sinkanimation
        Depth = 7.0, -- m nach unten
        Pitch = 22.0, -- ° Bug hebt sich
        Roll = 9.0,
        FadeOutAfter = 4000, -- ms nach Beginn des Sinkens → Blackscreen
    },
    SinkSubtitle = '~r~Der Tug sinkt!',
    -- Ladebildschirm nach dem Untergang (liegt über allem, im Hintergrund wird der Strand geladen)
    LoadingScreen = {
        Enabled = true,
        Duration = 10000, -- ms (10 Sekunden)
        Title = 'Stunden später …',
        Text = 'Du treibst bewusstlos im Meer',
    },
}

Config.Illegal.Beach = {
    Coords = vector4(-12483.0479, 2778.0962, 2.8442, 215.1400),
    Weather = 'CLEARING',
    FadeInTime = 6000,
    SitAnim = { dict = 'timetable@amanda@drunk@base', clip = 'base' }, -- "sitdrunk"
    SitDuration = 6000,
    -- Aufsteh-Animationen (erste gültige wird genutzt) – Trevor-Charakterwechsel-Stil
    GetUpAnims = {
        { dict = 'switch@trevor@slouched_get_up', clip = 'trev_slouched_get_up_exit' },
        { dict = 'get_up@directional@movement@from_seated@drunk', clip = 'getup_l_0' },
    },
    Drunk = {
        Duration = 20000,
        Timecycle = 'Drunk',
        TimecycleStrength = 1.0,
        Shake = 'DRUNK_SHAKE',
        ShakeAmplitude = 2.0,
        Clipset = 'move_m@drunk@verydrunk',
        PukeTimes = { 4000, 12500 }, -- ms nach Beginn des Drunk-Effekts (2x Kotzen)
        -- Kotz-Emote: auf allen Vieren am Boden (wie das rpemotes-Emote "puke3"). Die erste Animation, die dein
        -- Gamebuild kennt, wird genutzt (injured_agent braucht Gamebuild 2699+, sonst Trevors Kotz-Animation).
        PukeAnims = {
            { dict = 'anim@scripted@ulp_missions@injured_agent@', clip = 'idle', flag = 1 },
            { dict = 'missheistpaletoscore1leadinout', clip = 'trv_puking_leadout', flag = 0 },
        },
        PukeDuration = 6000, -- ms auf allen Vieren
        PukeThirdPerson = true, -- während des Kotzens kurz Third Person, damit man das Emote sieht
        PukePtfx = { asset = 'scr_paletoscore', name = 'scr_trev_puke', bone = 31086, offset = vector3(0.0, 0.0, 0.0), rot = vector3(0.0, 0.0, 0.0), scale = 1.0, delay = 1000, duration = 3500 },
    },
    Subtitle = 'Geh zum Flughafen und frag ~y~José~s~ ob er dich mitnimmt',
}

Config.Illegal.Stealth = {
    Enabled = true,
    -- 'reset'  = bei Entdeckung kurzer Reset zum Strand-Checkpoint (empfohlen)
    -- 'combat' = Wachen greifen an (Spieler ist dann verwundbar, Tod → Revive + Reset)
    OnDetect = 'reset',
    ResetCoords = vector4(-12483.0479, 2778.0962, 2.8442, 215.1400),
    ResetDelay = 3000,

    Models = { 'g_m_m_cartelguards_01', 'g_m_m_cartelguards_02' }, -- Cayo-Perico-Wachen (Gamebuild 2944+)
    FallbackModels = { 'g_m_y_mexgoon_01', 'g_m_y_mexgoon_02' }, -- falls dein Gamebuild die Wachen nicht kennt
    Weapon = 'WEAPON_CARBINERIFLE',

    Guards = {
        { coords = vector4(-12432.6572, 2928.5164, 3.1632, 132.2211), scenario = 'WORLD_HUMAN_GUARD_STAND' },
        { coords = vector4(-12410.3340, 2911.1057, 3.2457, 304.5031), scenario = 'WORLD_HUMAN_SMOKING' },
        { coords = vector4(-12390.0928, 2930.6436, 3.2409, 181.2477), scenario = 'WORLD_HUMAN_GUARD_STAND' },
    },

    Sniper = {
        Enabled = true,
        Weapon = 'WEAPON_SNIPERRIFLE',
        From = vector4(-12413.7773, 2906.5828, 19.8994, 263.1366),
        To = vector4(-12419.1943, 2911.5872, 19.8994, 80.7499),
        Interval = 180000, -- ms, alle 3 Minuten Positionswechsel
        ViewDistance = 70.0,
        Fov = 60.0,
    },

    Vision = {
        Distance = 25.0, -- m Sichtweite der Wachen
        Fov = 110.0, -- ° gesamter Sichtkegel
        CrouchMultiplier = 0.55, -- Schleichmodus reduziert die Sichtweite
        DetectTime = 1.6, -- s bis zur vollen Entdeckung bei direktem Sichtkontakt
        DecayRate = 0.35, -- Verdacht-Abbau pro Sekunde
    },
    Hearing = {
        Shooting = 60.0,
        Sprint = 14.0,
        Run = 8.0,
        Walk = 3.0,
        Stealth = 1.5,
    },
    ShowMeter = true, -- Verdachtsanzeige (TextUI + Marker über der Wache)
    Messages = {
        Detected = '~r~Du wurdest entdeckt!',
        Reset = 'Die Wachen haben dich erwischt. Versuch es noch einmal – bleib unentdeckt!',
        Combat = 'Die Wachen eröffnen das Feuer! Lauf weg und versteck dich!',
        Escaped = 'Du hast die Wachen abgehängt.',
    },
    EscapeDistance = 120.0, -- 'combat'-Modus: so weit weg von allen Wachen gilt man als entkommen
    EscapeTime = 10000, -- ms, die man dafür außer Reichweite bleiben muss
}

Config.Illegal.Jose = {
    Model = 's_m_m_pilot_02',
    Offset = vector3(-3.5, 2.0, 0.0), -- relativ zur Velum (links neben dem Cockpit)
    Scenario = 'WORLD_HUMAN_CLIPBOARD',
    TargetLabel = 'José fragen, ob er dich mitnimmt',
    Blip = { Enabled = true, Sprite = 307, Color = 46, Scale = 0.9, Label = 'José' },
    Dialog = {
        { text = 'José: ¿Qué pasa, amigo? Du willst aufs Festland?', duration = 4000 },
        { text = 'José: Steig ein, wir fliegen sofort los. Fallschirm liegt hinten!', duration = 4500 },
    },
    BoardSubtitle = 'Steig in die ~b~Velum~s~ ein',
    EnterKey = 23, EnterKeyLabel = 'F',
    EnterDistance = 7.0,
    PlayerSeat = 0,
}

Config.Illegal.Plane = {
    Model = 'velum2',
    Coords = vector4(-12313.6689, 2919.3647, 3.2510, 267.9504),
    EngineWarmup = 2500, -- ms Motor läuft, bevor die Velum losrollt

    -- Start am Airfield: Die Velum rollt sichtbar los (Kamerafahrt), danach Blackscreen → Punkt in der Luft
    Takeoff = {
        Enabled = true,
        Duration = 9000, -- ms, so lange sieht man die Velum losrollen
        Speed = 40.0, -- m/s Zielgeschwindigkeit beim Start
        Distance = 1500.0, -- m geradeaus in Blickrichtung der Velum (Coords.w) liegt das Startziel
        Climb = 150.0, -- m Höhe des Startziels über der Piste
        Target = nil, -- optional vector3 als eigenes Startziel (z. B. Pistenende), sonst geradeaus
        -- Kamera relativ zur Startposition der Velum: x = rechts (minus = links), y = vorne, z = hoch
        Camera = { Enabled = true, Offset = vector3(-16.0, 35.0, 2.5), Fov = 45.0 },
        Subtitle = 'José: Festhalten, Amigo! Es geht los.',
    },

    AirCoords = vector4(-3429.5059, 6521.1025, 2576.5649, 283.5209), -- Punkt in der Luft nach dem Blackscreen
    -- Von dort fliegt die Velum direkt zum Absprungpunkt. Spätestens dort wird der Spieler rausgeworfen.
    Destination = vector4(695.4043, 7177.2788, 2100.6816, 271.0190),
    DestinationRadius = 150.0, -- m um den Absprungpunkt (wird er überflogen, zählt das auch)
    DestinationBlip = { Enabled = true, Sprite = 94, Color = 1, Scale = 0.9, Label = 'Absprungpunkt' },
    Speed = 55.0, -- m/s (Strecke ≈ 4,2 km → ca. 75 Sekunden Flug)

    -- Freiwillig abspringen geht jederzeit (OnlyJumpOverLand = false). Mit true: erst über Land, in den letzten
    -- JumpAllowedDistance m vor dem Ziel oder nach JumpAllowedAfter
    OnlyJumpOverLand = false, -- false = Absprung ab dem ersten Moment in der Luft erlaubt, true = erst über Land
    JumpAllowedDistance = 1500.0,
    JumpAllowedAfter = 60000, -- ms
    ForceJumpAfter = 150000, -- ms, Sicherheitsnetz, falls der Absprungpunkt nicht erreicht wird
    DeleteAfterJump = 45000,
    JumpKeyLabel = 'F',
    Subtitle = 'José: Spring ab, wann du willst ~c~[F]~s~. Spätestens am ~r~Absprungpunkt~s~ musst du raus!',
    JumpAllowedLine = 'José: Jetzt kannst du springen! ¡Buena suerte!',
    ForceJumpLine = 'José: Raus jetzt, Amigo! ¡Vamos!',
}

Config.Illegal.Parachute = {
    Item = 'Fallschirmrot',
    GiveGadget = true, -- zusätzlich GADGET_PARACHUTE direkt anlegen
    Tint = 1, -- 1 = Rot
    PackTint = 1,
    AutoDeployHeight = 120.0, -- m über Grund: Fallschirm öffnet automatisch (0 = aus)
}

-- Song startet genau in dem Moment, in dem der Spieler aus der Velum springt (oder rausgeworfen wird)
Config.Illegal.Music = {
    Enabled = true,
    File = 'sounds/jump_song.mp3', -- relativ zu html/
    Volume = 0.15, -- 0.0 – 1.0 (leise im Hintergrund)
    FadeIn = 1500,
    FadeOut = 4000,
    Loop = false,
}

Config.Illegal.Landing = {
    GroundTime = 1500, -- ms, die der Spieler sicher am Boden sein muss
    -- Wird angezeigt, sobald die Einreise abgeschlossen ist (Einsteigen in Pablos Auto)
    Shard = { Enabled = true, Title = '~r~Willkommen in Los Santos', Subtitle = 'Du bist illegal eingereist. Lass dich nicht erwischen.', Duration = 6000 },
}

---------------------------------------------------------------------------
-- Nach der Landung: Pablo (Startausrüstung + Autoschlüssel)
-- Die illegale Einreise ist abgeschlossen, sobald der Spieler in Pablos Auto einsteigt.
---------------------------------------------------------------------------
Config.Illegal.Pablo = {
    Model = 'g_m_m_mexboss_02', -- mexikanischer Ped
    Coords = vector4(-1573.9032, 5172.0957, 19.5977, 160.5176),
    Scenario = 'WORLD_HUMAN_SMOKING',
    -- Blip erscheint schon beim Absprung, damit man in Pablos Richtung gleiten kann
    Blip = { Enabled = true, Sprite = 280, Color = 1, Scale = 0.9, Label = 'Pablo', Route = true },
    -- Startausrüstung der illegalen Einreise, gibt es nur einmal
    Items = {
        { item = 'money', count = 1000 },
        { item = 'sandwich', count = 5 },
        { item = 'water', count = 5 },
    },
    GiveAnim = { dict = 'mp_common', clip = 'givetake1_a' },
    ReceiveAnim = { dict = 'mp_common', clip = 'givetake1_b' },
    Target = {
        Distance = 2.5,
        ItemsLabel = 'Anfangsitems abholen',
        ItemsIcon = 'fa-solid fa-box-open',
        KeyLabel = 'Autoschlüssel anfordern',
        KeyIcon = 'fa-solid fa-key',
    },
    Vehicle = {
        Model = 'gbhades', -- Addon-Fahrzeug
        FallbackModel = 'manana', -- falls 'gbhades' auf dem Server nicht gestreamt ist
        Coords = vector4(-1576.9437, 5167.3931, 19.5720, 188.1028),
        PlatePrefix = 'PABLO', -- + 3 Ziffern (vorläufiges Kennzeichen)
        Blip = { Enabled = true, Sprite = 225, Color = 5, Scale = 0.8, Label = 'Pablos Auto' },
    },
    Lines = {
        Arrive = 'Geh zu ~y~Pablo~s~ (Markierung auf der Karte), er hat deine Startausrüstung',
        Greeting = 'Pablo: ¡Hola, amigo! Du bist also der Neue. Hier, das hilft dir am Anfang.',
        AfterItems = 'Pablo: Willst du fahren? Für die Karre da drüben hab ich noch den Schlüssel.',
        Key = 'Pablo: Hier, der Schlüssel. Bau keinen Unfall, sí?',
        Drive = 'Steig in ~b~Pablos Auto~s~ ein',
    },
}

---------------------------------------------------------------------------
-- Easter Egg: Mechaniker Benno meldet Pablos Auto auf den Spieler an (eigene Garage)
-- Nur für Spieler, die die illegale Einreise mit Pablos Auto beendet haben und damit hier vorfahren.
---------------------------------------------------------------------------
Config.Benno = {
    Enabled = true,
    Model = 's_m_y_xmech_02', -- Mechaniker
    Coords = vector4(105.4374, 6630.7378, 31.7872, 48.5493),
    Scenario = 'WORLD_HUMAN_CLIPBOARD',
    -- Benno wartet höchstens so lange nach dem Ende der Einreise (10 Minuten), dann geht er und kommt nie wieder.
    -- Nicht angemeldet bleibt Pablos Auto nur bis zum nächsten Server-Restart und ist danach für immer weg.
    AvailableFor = 600000,
    Price = 1000, -- $ vom Bankkonto
    SpawnDistance = 80.0, -- m: ab hier steht Benno da
    InteractDistance = 8.0, -- m: mit dem Auto so nah heranfahren, dann [E]
    Key = 38, KeyLabel = 'E', -- 38 = INPUT_PICKUP (E)
    PlatePrefix = 'PB', -- neues Kennzeichen: Präfix + Ziffern (insgesamt 8 Zeichen)
    Blip = { Enabled = false, Sprite = 446, Color = 5, Scale = 0.8, Label = 'Benno' },
    Lines = {
        Prompt = 'Benno: Auto in deine Garage eintragen (%s$ vom Bankkonto)',
        Confirm = 'Benno meldet Pablos Auto auf dich an und stellt es in deine Garage.  \n**%s$** werden von deinem Bankkonto abgebucht.',
        Done = 'Benno: Erledigt! Die Karre läuft jetzt auf dich (Kennzeichen %s). Gute Fahrt!',
        NoMoney = 'Benno: Ohne %s$ auf dem Konto läuft hier gar nichts, Kumpel.',
        Failed = 'Benno: Da ist was schiefgelaufen. Versuch es gleich nochmal.',
        Expired = 'Benno: Zu spät, Kumpel. Ich hab Feierabend.',
    },
    -- Eigene Garage/Datenbank? Funktion zurückgeben lassen, ob es geklappt hat (true/false). nil = Standard
    -- (ESX: owned_vehicles | QBCore: player_vehicles | Qbox: qbx_vehicles-Export)
    CustomRegister = nil, -- function(source, charId, plate, props, modelName) return true end
}

---------------------------------------------------------------------------
-- Belohnungen (ox_inventory)
---------------------------------------------------------------------------
Config.Rewards = {
    Legal = {
        { item = 'identitycard', count = 1, idcard = true }, -- Ausweis (Item-Name an dein Inventar anpassen, z. B. 'id_card')
        { item = 'water', count = 1 },
        { item = 'sandwich', count = 1 },
    },
    -- Die Startausrüstung der illegalen Einreise gibt es bei Pablo (Config.Illegal.Pablo.Items)
    Illegal = {
        { item = 'Fallschirmrot', count = 1, ensure = true }, -- ensure = bei Reconnect erneut geben, falls keiner mehr da ist
    },
}

-- Ausweis: 'ox' = Item mit Metadaten (Name, Geburtsdatum …), 'um-idcard', 'bl_idcard' oder 'none' (Item ohne Metadaten)
Config.IdCard = { Mode = 'ox' }

---------------------------------------------------------------------------
-- Sicherheit (Anti-Exploit)
---------------------------------------------------------------------------
Config.Security = {
    -- Darf ein Client die Einreise für einen Charakter starten, den das Framework NICHT als neu gemeldet hat?
    -- 'auto' = ESX: nein (isNew-Flag aus esx:playerLoaded) | QBCore/Qbox/Standalone: ja (dort gibt es kein zuverlässiges Neu-Flag)
    AllowUnflaggedStart = 'auto',
    ValidatePositions = true, -- Serverseitige Positionsprüfung bei Checkpoint-Wechseln
    PositionTimeout = 3000, -- ms Wartezeit auf die synchronisierte Position
    MinSecondsBetween = { -- Mindestzeit (s) seit dem letzten Checkpoint
        legal_airfield = 4,
        legal_jet = 2,
        illegal_boat = 8,
        illegal_beach = 8,
        illegal_plane = 15,
        illegal_pablo = 10, -- Absprung bis Landung
    },
    FlightTimeTolerance = 5, -- s Toleranz für den 4-Minuten-Flug
    BoatSinkMaxDistance = 2500.0, -- m, wie weit der Tug vom Steg entfernt sinken darf
    RateLimit = 750, -- ms zwischen zwei Checkpoint-Anfragen
}

---------------------------------------------------------------------------
-- Anticheat (Electron Anticheat wird automatisch erkannt)
---------------------------------------------------------------------------
-- Teleports, unsichtbarer Ped, Kameras weit weg vom Spieler, gespawnte Fahrzeuge/NPCs und der Fallschirm
-- sehen für ein Anticheat wie Cheats aus. Der Server setzt deshalb für jeden Spieler in der Einreise diese
-- Electron-Module per tempWhitelistPlayer aus, bis GraceSeconds nach dem Ende. Nur der Server entscheidet
-- das, ein Client kann sich nicht selbst freischalten.
Config.AntiCheat = {
    Electron = {
        Enabled = true,
        Resource = 'ElectronAC', -- laut Electron-Doku immer 'ElectronAC', auch wenn der Ordner umbenannt wurde
        -- Modulnamen exakt so, wie sie im Electron-Panel bzw. im Ban-Grund stehen. Unbekannte Namen schaden nicht.
        Modules = {
            'antiNoclip',         -- Ped ohne Kollision unter der Tour-Kamera, Fallschirmsprung
            'antiTeleport',       -- Szenenwechsel per Teleport
            'antiGodmode',        -- nur relevant mit Config.Player.GodModeMethod = 'invincible'
            'antiInvisible',      -- unsichtbarer Ped während Rundtour und Cutscenes
            'antiFreecam',        -- Skript-Kameras weit weg vom Ped (Rundtour)
            'antiSpectate',
            'antiIllegalEntity',  -- Taxi, Konvoi, Boot, Velum und NPCs werden vom Client gespawnt
            'antiIllegalWeapon',  -- GADGET_PARACHUTE beim Absprung
            'antiEntityTakeover',
        },
        GraceSeconds = 120, -- so lange nach dem Ende der Einreise (Ankunft, Spawn, Fahrzeug) bleiben die Module aus
        -- Fallschirm-Item außerhalb der Einreise: beim Benutzen über ox_inventory diese Module kurz aussetzen
        Items = {
            Fallschirmrot = { 'antiIllegalWeapon' },
        },
        ItemSeconds = 20,
    },
}

Config.Logging = {
    Enabled = false, -- ox_lib Logger (lib.logger) für Start/Abschluss/Verstöße
}
