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
    GodMode = true, -- Spieler ist während der Einreise unverwundbar (Ausnahme: Stealth im 'combat'-Modus)
    DisableWeapons = true, -- Schießen/Waffenrad deaktiviert
    MaxErrorRestarts = 3, -- so oft wird ein Checkpoint nach einem Script-Fehler automatisch neu gestartet
}

-- HUD ein-/ausblenden (Cutscenes). Hier kannst du dein eigenes HUD anbinden.
Config.SetHudVisible = function(visible)
    DisplayRadar(visible)
    -- Beispiel: exports['mein_hud']:SetDisplay(visible)
end

-- Wiederbeleben, falls der Spieler während der Einreise stirbt (nur Stealth-'combat'-Modus relevant)
Config.RevivePlayer = function()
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
Config.WeatherSync = function(enabled)
    if GetResourceState('qb-weathersync') == 'started' then
        TriggerEvent(enabled and 'qb-weathersync:client:EnableSync' or 'qb-weathersync:client:DisableSync')
    end
    if GetResourceState('Renewed-Weathersync') == 'started' then
        LocalPlayer.state:set('syncWeather', enabled, false)
    end
    if GetResourceState('cd_easytime') == 'started' then
        TriggerEvent('cd_easytime:PauseSync', not enabled)
    end
    if GetResourceState('vSync') == 'started' then
        TriggerEvent('vSync:toggle', enabled)
    end
end

-- Fahrzeugschlüssel für den Tug (clientseitig, Fahrzeug wurde vom Spieler-Client gespawnt)
Config.GiveVehicleKeys = function(vehicle, plate)
    if GetResourceState('ms_carkeys') == 'started' then
        exports.ms_carkeys:SetNoKeyVehicle(vehicle)
    elseif GetResourceState('nx_carkeys') == 'started' then
        exports.nx_carkeys:SetNoKeyVehicle(vehicle)
    elseif GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerEvent('vehiclekeys:client:SetOwner', plate)
    elseif GetResourceState('wasabi_carlock') == 'started' then
        exports.wasabi_carlock:GiveKey(plate)
    elseif GetResourceState('MrNewbVehicleKeys') == 'started' then
        exports.MrNewbVehicleKeys:GiveKeys(vehicle)
    end
end

-- Serverseitiger Teil der Schlüsselvergabe (z. B. qbx_vehiclekeys arbeitet nur serverseitig)
Config.GiveVehicleKeysServer = function(source, vehicle, plate)
    if GetResourceState('qbx_vehiclekeys') == 'started' then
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
            content = 'Du lässt dich vom Kartell rüberschmuggeln. **Kein Ausweis**, dafür ein Willkommenspaket.  \nDiese Entscheidung kann nicht rückgängig gemacht werden.',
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
    WaypointRadius = 7.0,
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
    -- Nach dem Aussteigen fährt das Taxi zurück zu seiner Strecke (Spawn → Route) und verschwindet erst am Despawn-Punkt
    ReturnSpeed = 14.0, -- m/s auf dem Rückweg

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
-- PLATZHALTER: Solange hier vector4(0.0, 0.0, 0.0, 0.0) steht, nutzt das Script automatisch
-- den Fallback-Flug (Spieler sitzt in einem echten, fliegenden Luxor).
Config.JetInteriorCoords = vector4(0.0, 0.0, 0.0, 0.0)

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
    -- 'cutscene' = originale GTA-Online-Intro-Cutscene (MP_INTRO_CONCAT), automatischer Fallback auf 'tour'
    -- 'tour'     = gescriptete Kamera-Rundflug über Los Santos
    Mode = 'cutscene',
    Cutscene = 'MP_INTRO_CONCAT',
    -- Abschnitte von MP_INTRO_CONCAT (Bitmaske): 0 = Tennis-Montage, 1 = Flug im Flugzeug, 2 = Landeanflug/Landung,
    -- danach (Mann 3+4 / Frau 5+6) = Ankunft am Flughafen mit Lamar. Original-GTA: 31 (Mann) / 103 (Frau).
    -- 7 = nur Abschnitte 0–2 → Tennis-Szene, dann im Flugzeug, KEIN Lamar.
    PlaybackListMale = 7,
    PlaybackListFemale = 7,
    HideLamar = true, -- Lamar + Auto ausblenden und die Cutscene spätestens nach LastSection beenden
    LastSection = 2, -- 2 = inkl. Landung, 1 = endet schon im Flugzeug vor der Landung
    LoadTimeout = 10000,
    MaxDuration = 180000, -- ms Sicherheitslimit
    HidePassengers = false,
    PassengerModels = {
        'a_m_y_business_02', 'a_f_y_business_02', 'a_m_m_business_01', 'a_f_y_tourist_01',
        'a_m_y_hipster_01', 'a_f_y_hipster_02', 'a_m_m_tourist_01',
    },
    Tour = {
        { from = vector3(-2100.0, -3800.0, 240.0), to = vector3(-1600.0, -3300.0, 170.0), lookAt = vector3(-1100.0, -2800.0, 30.0), duration = 7000, text = 'Los Santos International Airport' },
        { from = vector3(-700.0, -2300.0, 280.0), to = vector3(-350.0, -1500.0, 270.0), lookAt = vector3(-120.0, -820.0, 220.0), duration = 8000, text = 'Downtown Los Santos' },
        { from = vector3(350.0, 550.0, 520.0), to = vector3(560.0, 900.0, 470.0), lookAt = vector3(716.0, 1200.0, 345.0), duration = 7000, text = 'Vinewood Hills' },
        { from = vector3(-2000.0, -1450.0, 95.0), to = vector3(-1820.0, -1260.0, 70.0), lookAt = vector3(-1650.0, -1100.0, 15.0), duration = 7000, text = 'Del Perro Pier' },
    },
    SpawnCoords = vector4(-1094.5128, -2881.0078, 18.4464, 329.9240),
    Shard = { Enabled = true, Title = '~g~Willkommen in Los Santos', Subtitle = 'Deine legale Einreise ist abgeschlossen', Duration = 6000 },
}

---------------------------------------------------------------------------
-- PFAD 2: ILLEGALE EINREISE
---------------------------------------------------------------------------
Config.Illegal = {}

Config.Illegal.Kidnap = {
    Enabled = true,
    VanModel = 'burrito3',
    VanCoords = vector4(4228.3, -5271.0, 19.1, 180.0), -- Van parkt auf der Straße neben Angel
    KidnapperModels = { 'g_m_y_mexgoon_01', 'g_m_y_mexgoon_03' },
    Weapon = 'WEAPON_PISTOL',
    HandsUpAnim = { dict = 'missminuteman_1ig_2', clip = 'handsup_base' },
    GrabAnimAggressor = { dict = 'anim@gangops@hostage@', clip = 'perp_idle' },
    GrabAnimVictim = { dict = 'anim@gangops@hostage@', clip = 'victim_idle' },
    MaxDuration = 16000,
    BlackscreenTime = 2500, -- ms Schwarzbild nach der Entführung ("Stunden später")
    Lines = {
        'Entführer: ¡No te muevas! Keine Bewegung!',
        'Entführer: Rein in den Van, los!',
    },
}

Config.Illegal.Chair = {
    Coords = vector4(3731.7944, -5515.9775, 18.5954, 106.5980),
    SpawnChairProp = true, -- false, falls an der Stelle bereits ein Stuhl im MLO steht
    ChairProp = 'prop_torture_ch_01', -- Folterstuhl aus der GTA-V-Mission "By the Book"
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
    TriggerAfter = 120000, -- ms im Tug (2 Minuten), danach kommt der Sturm
    TriggerDistance = 0.0, -- m Fahrstrecke ab dem Steg, die den Sturm schon früher auslöst (0 = aus)
    Weather = 'THUNDER',
    Transition = 15.0, -- Sekunden Wetterübergang
    RainLevel = 1.0,
    WindSpeed = 12.0,
    WaveIntensity = 3.5,
    Lightning = true,
    Duration = 14000, -- ms Sturm bis zum Knall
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
        PukeAnim = { dict = 'oddjobs@taxi@tie', clip = 'vomit_outside' },
        PukePtfx = { asset = 'scr_familyscenem', name = 'scr_trev_puke', bone = 31086, offset = vector3(0.0, 0.05, 0.0), rot = vector3(0.0, 0.0, 0.0), scale = 1.0, delay = 1300, duration = 3200 },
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
    Shard = { Enabled = true, Title = '~r~Willkommen in Los Santos', Subtitle = 'Du bist illegal eingereist. Lass dich nicht erwischen.', Duration = 6000 },
}

---------------------------------------------------------------------------
-- Belohnungen (ox_inventory)
---------------------------------------------------------------------------
Config.Rewards = {
    Legal = {
        { item = 'identitycard', count = 1, idcard = true }, -- Ausweis (Item-Name an dein Inventar anpassen, z. B. 'id_card')
        { item = 'water', count = 1 },
        { item = 'sandwich', count = 1 },
        { item = 'willkommenspaket', count = 1 }, -- beide Wege bekommen das Willkommenspaket
    },
    Illegal = {
        { item = 'Fallschirmrot', count = 1, ensure = true }, -- ensure = bei Reconnect erneut geben, falls keiner mehr da ist
        { item = 'willkommenspaket', count = 1 },
    },
}

-- Ausweis: 'ox' = Item mit Metadaten (Name, Geburtsdatum …), 'um-idcard', 'bl_idcard' oder 'none' (Item ohne Metadaten)
Config.IdCard = { Mode = 'ox' }

Config.WelcomePackage = {
    Item = 'willkommenspaket',
    Contents = {
        { item = 'money', count = 1000 },
        { item = 'sandwich', count = 5 },
        { item = 'water', count = 5 },
    },
}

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
    },
    FlightTimeTolerance = 5, -- s Toleranz für den 4-Minuten-Flug
    MinSkydiveSeconds = 10, -- s, die zwischen Absprung-Checkpoint und Landung mindestens vergehen
    BoatSinkMaxDistance = 2500.0, -- m, wie weit der Tug vom Steg entfernt sinken darf
    RateLimit = 750, -- ms zwischen zwei Checkpoint-Anfragen
}

Config.Logging = {
    Enabled = false, -- ox_lib Logger (lib.logger) für Start/Abschluss/Verstöße
}
