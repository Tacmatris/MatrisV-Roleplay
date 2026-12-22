--[[
    rm_railroad :: config.lua
    Eisenbahn & Gueterverkehr. Alle Geldbetraege in Cent. Koordinaten, Zug-Konfigurationen und Lok-Modelle sind Richtwerte
    und muessen auf der eigenen Karte geprueft werden.
]]

Config = {}

Config.UseTarget = 'auto'          -- 'auto' = ox_target wenn gestartet | true | false (Prompt-Punkte)
Config.Radius = 2.0
Config.Debug = false
Config.Job = 'railroad'            -- Job-Creator-Schluessel der Bahn. Ohne diesen Job gehen die Einnahmen an die Stadtkasse.
Config.ConsentTimeoutMs = 20000
Config.BlipSprite = 'blip_ambient_train'

Config.Caps = {
    Conduct = 'rail.conduct',       -- Fahrkarten pruefen, lochen, Schwarzfahrer belangen, Zug anfordern
    Freight = 'rail.freight_manage',-- Sendungen in den eigenen Zug laden und entladen
    Dispatch = 'rail.dispatch',     -- Strecken sperren, Ansagen
}

Config.Items = {
    Ticket = 'document_train_ticket',
    Waybill = 'document_waybill',
    RobTools = { 'crime_dynamite_charge', 'kit_crowbar' },   -- eines davon braucht ein Raeuber; Dynamit wird verbraucht
    ConsumeOnRob = { crime_dynamite_charge = true },
}

---------------------------------------------------------------------------
-- Bahnhoefe: Schalter (Fahrkarten), Bahnsteig (Einsteigen, Zug-Halt), Frachtschalter. city = Stadtkasse (Bridge)
---------------------------------------------------------------------------
Config.Stations = {
    { id = 'valentine',   label = 'Bahnhof Valentine',    city = 'valentine',
      counter = vector3(-174.6, 633.4, 114.1), platform = vector4(-166.9, 640.6, 114.0, 150.0), freight = vector3(-180.4, 627.8, 114.1), blip = true },
    { id = 'flatneck',    label = 'Flatneck Station',     city = 'rhodes',
      counter = vector3(-337.1, -360.5, 88.1),  platform = vector4(-342.5, -354.7, 87.9, 40.0),  freight = vector3(-333.4, -366.1, 88.1), blip = true },
    { id = 'rhodes',      label = 'Bahnhof Rhodes',       city = 'rhodes',
      counter = vector3(1225.7, -1296.4, 76.9), platform = vector4(1213.1, -1300.7, 76.4, 330.0), freight = vector3(1231.8, -1291.9, 76.9), blip = true },
    { id = 'saint_denis', label = 'Hauptbahnhof Saint Denis', city = 'saint_denis',
      counter = vector3(2747.3, -1398.5, 46.2), platform = vector4(2756.9, -1409.6, 45.6, 30.0),  freight = vector3(2738.2, -1404.7, 46.2), blip = true },
    { id = 'emerald',     label = 'Emerald Station',      city = 'valentine',
      counter = vector3(1525.3, 442.6, 90.7),   platform = vector4(1531.6, 451.0, 90.2, 280.0),  freight = vector3(1519.8, 437.3, 90.7), blip = true },
    { id = 'annesburg',   label = 'Bahnhof Annesburg',    city = 'annesburg',
      counter = vector3(2938.8, 1279.3, 44.6),  platform = vector4(2946.1, 1271.0, 44.1, 160.0), freight = vector3(2931.4, 1286.0, 44.6), blip = true },
    { id = 'wallace',     label = 'Wallace Station',      city = 'valentine',
      counter = vector3(-1299.7, 401.9, 95.4),  platform = vector4(-1306.4, 394.7, 95.0, 300.0), freight = vector3(-1293.1, 409.0, 95.4), blip = true },
    { id = 'riggs',       label = 'Riggs Station',        city = 'blackwater',
      counter = vector3(-1094.6, -575.4, 82.4), platform = vector4(-1101.8, -582.0, 82.0, 100.0), freight = vector3(-1088.0, -569.2, 82.4), blip = true },
    { id = 'blackwater',  label = 'Bahnhof Blackwater',   city = 'blackwater',
      counter = vector3(-875.5, -1328.2, 43.9), platform = vector4(-868.1, -1335.9, 43.4, 90.0),  freight = vector3(-882.9, -1320.6, 43.9), blip = true },
    { id = 'benedict',    label = 'Benedict Point',       city = 'armadillo',
      counter = vector3(-5230.3, -3471.4, -20.6), platform = vector4(-5223.0, -3478.6, -21.0, 0.0), freight = vector3(-5237.4, -3464.4, -20.6), blip = true },
    { id = 'armadillo',   label = 'Bahnhof Armadillo',    city = 'armadillo',
      counter = vector3(-3730.0, -2603.0, -12.9), platform = vector4(-3739.4, -2599.6, -13.4, 270.0), freight = vector3(-3722.6, -2607.4, -12.9), blip = true },
}

---------------------------------------------------------------------------
-- Linien: Reihenfolge der Bahnhoefe und Fahrzeit zwischen zwei Nachbarn (Spielminuten = Grundlage fuer Preis und Reisezeit).
-- Umsteigen ist moeglich: die Route wird ueber alle Linien gesucht (kuerzeste Fahrzeit).
-- train = Zug fuer den Spielerdienst: config = Zug-Konfiguration (Hash, Richtwert), engine = Lok-Modell(e) zur Server-Pruefung
---------------------------------------------------------------------------
Config.Lines = {
    { id = 'heartlands', label = 'Heartlands-Linie', stations = { 'valentine', 'flatneck', 'rhodes', 'saint_denis' }, minutes = { 6, 8, 10 },
      depot = 'valentine', train = { config = 0x3D72571D, maxSpeed = 18.0 } },
    { id = 'northern',   label = 'Nordlinie',        stations = { 'saint_denis', 'emerald', 'annesburg' }, minutes = { 9, 8 },
      depot = 'annesburg', train = { config = 0x3D72571D, maxSpeed = 18.0 } },
    { id = 'western',    label = 'Westlinie',        stations = { 'valentine', 'wallace', 'riggs', 'blackwater' }, minutes = { 7, 6, 8 },
      depot = 'blackwater', train = { config = 0x3D72571D, maxSpeed = 18.0 } },
    { id = 'frontier',   label = 'Grenzlinie',       stations = { 'blackwater', 'benedict', 'armadillo' }, minutes = { 14, 10 },
      depot = 'armadillo', train = { config = 0x3D72571D, maxSpeed = 20.0 } },
}

---------------------------------------------------------------------------
-- Fahrkarten
---------------------------------------------------------------------------
Config.Fares = {
    PerMinute = 35,                 -- Cent je Fahrminute (Holzklasse)
    Minimum = 150,
    Classes = {
        { key = 'third',  label = 'Holzklasse',     factor = 1.0 },
        { key = 'second', label = 'Zweite Klasse',  factor = 1.6 },
        { key = 'first',  label = 'Erste Klasse',   factor = 2.5 },
    },
}
Config.Tickets = { ValidHours = 24, MaxUnusedPerCharacter = 6 }

-- Mitfahren im Linienzug (NPC): Abblende, Ankunft am Zielbahnsteig. Sekunden je Fahrminute
Config.Travel = { SecondsPerMinute = 2.5, MinSeconds = 15, MaxSeconds = 120, BoardRadius = 12.0 }

-- Einnahmen: Anteil der Stadtkasse am Abfahrtsbahnhof, Rest an die Kasse der Bahn (Config.Job)
Config.Revenue = { CityShare = 0.10 }

-- Schwarzfahren: Strafe nur mit Zustimmung des Fahrgasts (sonst Meldung ans Gesetz moeglich)
Config.Fines = { Max = 2500, Default = 500, Radius = 4.0, CooldownSeconds = 60 }

---------------------------------------------------------------------------
-- Gueterverkehr
--   'train'  : guenstig, wartet auf einen Spielerzug; nach WaitHours faehrt sie automatisch mit dem Linienzug
--   'express': sofort mit dem Linienzug, teurer; Ankunft nach Fahrminuten * NpcEtaFactor (Echtzeit-Minuten)
---------------------------------------------------------------------------
Config.Freight = {
    MaxStacks = 8, MaxWeight = 400000,    -- Gramm
    BaseFee = 300, PerKg = 6, PerMinute = 20,
    ExpressFactor = 1.6, NpcEtaFactor = 1.5, WaitHours = 2,
    MaxOpenPerCharacter = 6, TickSeconds = 60,
    DriverShare = 0.15,                   -- Anteil der Frachtgebuehr fuer den Lokfuehrer, der entlaedt (aus der Bahnkasse)
    Deny = { document_waybill = true },   -- zusaetzlich zu Geld und Behaeltern
}

---------------------------------------------------------------------------
-- Zuege im Spielerdienst
---------------------------------------------------------------------------
Config.Trains = {
    Enabled = true,
    EngineModels = { 'northsteamer01x', 'appleseed_locomotive' },  -- Richtwerte: Lok-Modell(e) der Zug-Konfigurationen
    MaxActive = 3, RequestCooldownMinutes = 5, SpawnTimeoutSeconds = 30,
    DepotRadius = 25.0,               -- Lokfuehrer am Depot-Bahnsteig
    PlatformRadius = 80.0,            -- Zug gilt als "am Bahnsteig"
    StopSpeed = 0.8,                  -- m/s: darunter steht der Zug
    CrewRadius = 40.0,                -- Lokfuehrer muss beim Laden/Entladen in der Naehe sein
    AbandonMinutes = 10,              -- Lokfuehrer weg/ausser Dienst -> Zug wird abgebaut
    PollSeconds = 5,
    SpeedSteps = { 0.0, 4.0, 8.0, 12.0, 16.0, 20.0 },  -- Fahrstufen (m/s)
}

---------------------------------------------------------------------------
-- Ueberfall auf Fracht in einem stehenden Spielerzug (Rivalitaets-Quote 'train_robbery' im Job-Creator)
---------------------------------------------------------------------------
Config.Robbery = {
    Enabled = true, Rule = 'train_robbery', Seconds = 45, Radius = 8.0, CooldownMinutes = 30, MaxConsignments = 2,
    Notoriety = 30, AlertLaw = 'law',
}

Config.Closure = { MaxMinutes = 180, ReasonMax = 120 }
Config.Announce = { MaxLength = 160, CooldownSeconds = 60, Keep = 8 }

Config.Commands = { Board = 'fahrplan', Train = 'zug' }
Config.Scenarios = { rob = 'WORLD_HUMAN_CROUCH_INSPECT', punch = 'WORLD_HUMAN_WRITE_NOTEBOOK', load = 'WORLD_HUMAN_BOX_CARRY' }
