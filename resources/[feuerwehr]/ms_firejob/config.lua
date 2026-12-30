Config = {}

-- ---------------------------------------------------------------------------
-- Framework und Jobs
-- ---------------------------------------------------------------------------
Config.Framework = 'auto'      -- 'auto' | 'esx' | 'qbx' | 'qb' | 'standalone'
Config.RequireDuty = true      -- nur im Dienst. ESX vor 1.11 kennt keinen Dienst und gilt immer als im Dienst

-- [Jobname] = niedrigster Rang
Config.FireJobs = { fire = 0 }

-- Nur diese Jobs dürfen Trage, Rollstuhl und Krücken bedienen
Config.MedicalJobs = { fire = 0, ambulance = 0 }

-- Dürfen einen Brandort untersuchen (Forensik-Koffer)
Config.ForensicJobs = { fire = 0, police = 0 }

-- Standalone: Jobs kommen aus ACE-Rechten, zum Beispiel in der server.cfg:
--   add_ace group.feuerwehr ms_firejob.fire allow
--   add_principal identifier.license:abc group.feuerwehr

-- ---------------------------------------------------------------------------
-- Reichweiten (Meter). Der Server schickt Einzelheiten nur an Spieler in diesem Umkreis, alle anderen bekommen höchstens
-- Alarm und Blip.
-- ---------------------------------------------------------------------------
Config.LOD = {
    fire = 220.0,              -- Brand mit allen Flammen
    flames = 110.0,            -- Flammen-Partikel, weiter weg nur die Rauchsäule
    lights = 45.0,             -- flackerndes Licht
    maxFlames = 45,            -- so viele Flammen zeichnet ein Client höchstens, die nächsten zuerst
    maxLights = 6,
    line = 90.0,               -- Schläuche und Wasserstrahl
    truck = 35.0,              -- Tank und Pumpe
    prop = 100.0,              -- aufgestellte Geräte
    mission = 180.0,           -- Einsatzstellen
    scene = 30.0,              -- Brandort zur Ermittlung
}

-- ---------------------------------------------------------------------------
-- Items. Rechts stehen die Namen in ox_inventory, alles in install/items.lua.
-- ---------------------------------------------------------------------------
Config.Items = {
    hoseB = 'hose_b', hoseC = 'hose_c', suction = 'suction_hose', nozzle = 'fire_nozzle', distributor = 'hose_distributor',
    scba = 'scba', bottle = 'scba_bottle', board = 'scba_board', abcSuit = 'abc_suit',
    spreader = 'hydraulic_spreader',   -- Spreizer: Türen aufdrücken
    cutter = 'jaws_of_life',           -- Rettungsschere: Karosserie schneiden
    stabilisers = 'vehicle_stabilisers', chainsaw = 'fire_chainsaw', binder = 'oil_binder', rope = 'rescue_rope', carrier = 'animal_carrier',
    detector = 'gas_detector', leakKit = 'leak_kit', chemBinder = 'chem_binder', aid = 'fire_medkit',
    forensics = 'forensics_kit', bag = 'evidence_bag', pager = 'fire_pager',
    stretcher = 'stretcher', wheelchair = 'wheelchair', crutch = 'crutch',
}

-- ---------------------------------------------------------------------------
-- Brände
-- ---------------------------------------------------------------------------
Config.Fire = {
    max = 25,                  -- gleichzeitige Brände auf der Karte
    maxNodes = 45,             -- Flammen je Brand
    maxMinutes = 45,           -- danach brennt es von selbst aus
    spreadRadius = 14.0,       -- so weit breitet es sich vom Ursprung aus
    spreadStep = { 1.4, 2.6 }, -- Abstand zwischen zwei Flammen
    growthPerSecond = 1.2,     -- so schnell erholt sich eine Flamme (0 bis 100)
    damagePerSecond = 35,      -- Schadenssumme je voller Flamme und Sekunde, für Versicherungen
    lingerSmoke = 60,          -- Sekunden Rauch nach dem Löschen
    heatRadius = 2.6,          -- ab hier verbrennt man sich
    heatDamage = 7,            -- je Sekunde ohne Schutz
    smokeRadius = 7.0,         -- Rauch um jede Flamme
    smokeDamage = 3,           -- je Sekunde ohne Atemschutz
    smokeInteriorFactor = 2.0, -- in Gebäuden ist der Rauch dichter
}

-- factors: Wirkung von Wasser, Schaum und Feuerlöscher. Unter 0 facht es den Brand an.
Config.FireTypes = {
    normal = {
        label = 'Feststoffbrand', flame = { 'core', 'fire_wrecked_truck_vent', 2.6, 0.3 }, smoke = { 'scr_agencyheistb', 'scr_env_agency3b_smoke', 1.0, 1.0 },
        spread = 0.10, factors = { water = 1.0, foam = 1.3, extinguisher = 1.0 },
    },
    oil = {
        label = 'Fett- oder Kraftstoffbrand', flame = { 'core', 'fire_petroltank_truck', 2.6, 0.0 }, smoke = { 'core', 'ent_amb_smoke_foundry', 1.4, 1.0 },
        spread = 0.16, factors = { water = -0.5, foam = 1.5, extinguisher = 1.2 },
    },
    chemical = {
        label = 'Chemikalienbrand', flame = { 'core', 'fire_petroltank_truck', 3.2, 0.0 }, smoke = { 'core', 'ent_amb_smoke_general', 1.8, 1.0 },
        spread = 0.12, factors = { water = 0.25, foam = 1.6, extinguisher = 0.4 }, toxic = true,
    },
    electrical = {
        label = 'Elektrobrand', flame = { 'core', 'ent_ray_meth_fires', 1.0, 0.0 }, smoke = { 'core', 'ent_amb_smoke_foundry', 1.0, 1.0 },
        spread = 0.06, factors = { water = 0.5, foam = 0.4, extinguisher = 1.8 }, shock = true, -- Wasser aus der Nähe: Stromschlag
    },
}

-- ---------------------------------------------------------------------------
-- Wasser, Pumpe, Schläuche
-- ---------------------------------------------------------------------------
Config.Water = {
    hydrants = { prop_fire_hydrant_1 = 1200, prop_fire_hydrant_2 = 1200, prop_fire_hydrant_4 = 900 }, -- Liter je Minute
    openWater = 800,           -- offenes Gewässer mit Saugschlauch, Liter je Minute
    openWaterDistance = 14.0,  -- so nah muss das Fahrzeug am Wasser stehen
    speed = 1.5,               -- Zeitraffer für Verbrauch und Füllen
    pumpStages = { 0, 2, 4, 5, 6, 8, 10, 12 },  -- Bar
    foamStages = { 0, 1, 3, 6 },                -- Prozent Zumischung
    minBar = 1.5,              -- darunter kommt kein brauchbarer Strahl
    lossPerMeter = 0.02,       -- Druckverlust im Schlauch, Bar je Meter
    lossPerHeight = 0.1,       -- Bar je Höhenmeter
    lowTank = 0.08,            -- unter 8 % ohne Hydrant fängt der Druck an zu schwanken
    -- length = Meter, flow = Liter je Minute bei 5 Bar, power = Löschwirkung, slow = Lauftempo mit Schlauch
    hoses = {
        B = { label = 'B-Schlauch', item = 'hoseB', length = 60.0, flow = 500, power = 1.7, slow = 0.75 },
        C = { label = 'C-Schlauch', item = 'hoseC', length = 40.0, flow = 220, power = 1.0, slow = 0.9 },
        M = { label = 'Wenderohr', length = 60.0, flow = 900, power = 2.6, slow = 1.0 },   -- Wasserwerfer am Korb
    },
    directC = true,            -- C-Leitung direkt vom Fahrzeug (Schnellangriff)
    branches = 2,              -- C-Abgänge am Verteiler
    sprayRadius = { jet = 1.6, spray = 2.8 },
    baseCooling = 26,          -- Lebenspunkte einer Flamme je Sekunde bei 5 Bar
    extinguisherCooling = 22,
    jet = { 'core', 'water_cannon_jet', 0.55 }, spray = { 'core', 'water_cannon_spray', 0.7 }, foam = { 'core', 'water_cannon_spray', 1.0 },
    jetOffset = vec3(0.25, 0.7, 0.35),
    jetRotation = vec3(0.0, 0.0, 0.0),   -- falls der Strahl bei euch in die falsche Richtung zeigt
}

-- Löschfahrzeuge: water und foam in Liter, outlets = Abgänge für Schläuche.
-- outlet = Schlauchanschluss, panel = Pumpenbedienstand (Abstand von der Fahrzeugmitte: rechts, vorne, oben).
-- cannon = eingebauter Wasserwerfer (Fahrer, Feuertaste). ladder = Drehleiter:
--   turret = Drehkranz, max/min = Leiterlänge, boom = false, wenn das Modell eine eigene Leiter zeigt.
Config.Vehicles = {
    firetruk = {
        label = 'LF 20', water = 2400, foam = 200, outlets = 4, outlet = vec3(0.0, -4.3, 0.0), panel = vec3(0.0, -4.6, 0.0), cannon = true,
        ladder = { turret = vec3(0.0, -1.5, 1.9), min = 4.0, max = 30.0, minPitch = -25.0, maxPitch = 75.0, boom = true },
    },
    -- Aus eurer alten trucks.ini übernommen. Modelle, die es auf dem Server nicht gibt, stören nicht.
    mmladder = { label = 'DLK 23', water = 1000, foam = 100, outlets = 3, outlet = vec3(0.45, -4.7, 0.4), panel = vec3(0.4, -4.9, 0.2), ladder = { turret = vec3(0.0, -2.0, 2.2), min = 4.0, max = 32.0, minPitch = -25.0, maxPitch = 75.0, boom = true } },
    pladder = { label = 'DLK Pierce', water = 1000, foam = 100, outlets = 3, outlet = vec3(-1.0, 0.43, 0.27), panel = vec3(-1.2, 0.5, 0.2), ladder = { turret = vec3(0.0, -2.0, 2.2), min = 4.0, max = 32.0, minPitch = -25.0, maxPitch = 75.0, boom = true } },
    enladder = { label = 'DLK Enforcer', water = 1000, foam = 100, outlets = 3, outlet = vec3(-1.0, 0.65, 0.2), panel = vec3(-1.2, 0.7, 0.2), ladder = { turret = vec3(0.0, -2.0, 2.2), min = 4.0, max = 32.0, minPitch = -25.0, maxPitch = 75.0, boom = true } },
    tcfiretruck = { label = 'LF 20', water = 2400, foam = 200, outlets = 4, outlet = vec3(-0.3, -4.0, 1.3), panel = vec3(0.0, -4.34, 0.2) },
    slrr = { label = 'HLF 20', water = 2000, foam = 200, outlets = 4, outlet = vec3(-0.22, -4.04, 0.9), panel = vec3(0.0, -4.34, 0.2) },
    tatrafire = { label = 'TLF 4000', water = 5000, foam = 500, outlets = 4, outlet = vec3(-0.97, 0.45, -0.45), panel = vec3(-1.2, 0.5, 0.0) },
    mctanker = { label = 'TLF 4000', water = 5000, foam = 500, outlets = 4, outlet = vec3(-0.87, 0.32, 0.05), panel = vec3(-1.2, 0.5, 0.0) },
    seawalkin = { label = 'LF 10', water = 1600, foam = 120, outlets = 4, outlet = vec3(-0.9, 0.6, 0.2), panel = vec3(-1.2, 0.5, 0.0) },
    fcpierceenforcer = { label = 'LF 10', water = 1600, foam = 120, outlets = 4, outlet = vec3(-1.0, 0.65, 0.2), panel = vec3(-1.2, 0.7, 0.0) },
    enforcerta = { label = 'LF 10', water = 1600, foam = 120, outlets = 4, outlet = vec3(-0.97, 0.45, -0.3), panel = vec3(-1.2, 0.5, 0.0) },
    bulldog = { label = 'TSF-W', water = 1000, foam = 80, outlets = 3, outlet = vec3(-0.22, -4.04, 0.9), panel = vec3(0.0, -4.34, 0.0) },
    fwild = { label = 'TLF-W', water = 1200, foam = 60, outlets = 2, outlet = vec3(-1.0, -0.52, 0.1), panel = vec3(-1.2, -0.7, 0.0) },
}

-- An diesen Fahrzeugen (dazu alle aus Config.Vehicles) kann man gerettete Personen übergeben
Config.RescueVehicles = { 'ambulance', 'loreambo1', 'ambo1', 'c3aw139', 'polmav', 'lguard' }

Config.Ladder = {
    basket = { 'prop_rub_cage01a', 'prop_conslift_cage' },  -- erstes Modell, das es gibt
    turnSpeed = 14.0,          -- Grad je Sekunde
    pitchSpeed = 9.0,
    extendSpeed = 2.6,         -- Meter je Sekunde
    seats = 3,                 -- Personen im Korb
    reach = 4.0,               -- so nah muss der Korb an einer Person sein
}

-- ---------------------------------------------------------------------------
-- Schutzkleidung und Atemschutz
-- ---------------------------------------------------------------------------
Config.PA = {
    fullBar = 300,
    minutes = 15,              -- so lange reicht eine volle Flasche in Ruhe
    runFactor = 2.0,           -- Verbrauch beim Rennen
    workFactor = 1.4,          -- Verbrauch beim Löschen
    warnBar = 55,              -- ab hier pfeift die Warneinrichtung
    emptyDamage = 6,           -- je Sekunde mit leerer Flasche und Maske auf
    putOnTime = 6000,          -- ms
    swapTime = 5000,
    -- Überwachungstafel für die Einsatzleitung (Item oder am Löschfahrzeug)
    monitor = {
        range = 400.0,         -- Funkreichweite in Metern
        truckRange = 15.0,     -- so nah muss man ohne Item am Löschfahrzeug bleiben
        teams = { 'Angriffstrupp', 'Wassertrupp', 'Schlauchtrupp', 'Sicherheitstrupp' },
    },
    -- Totmannwarner an jedem Atemschutzgerät
    pass = {
        enabled = true,        -- false = nur noch der Notfallknopf /mayday
        idle = 30,             -- Sekunden ohne Bewegung bis zum Voralarm
        preAlarm = 12,         -- danach heult das Gerät
        radius = 60.0,         -- so weit hört man es
        key = 'J',             -- Quittieren (K ist der Kofferraum in ox_inventory), jeder kann die Taste in den GTA-Einstellungen ändern
    },
}

Config.Protection = {          -- so viel vom Schaden kommt noch durch
    turnout = { heat = 0.25 },
    abc = { heat = 1.0 },      -- der ABC-Anzug schützt nicht vor Hitze
}

-- Kleidung: [Komponente] = { drawable, texture }, props genauso. Bitte an eure Kleidung anpassen, die Werte sind GTA-Standard.
Config.Outfits = {
    turnout = {
        label = 'Einsatzkleidung', bottle = true,      -- bottle = diese Kleidung hat schon eine Atemschutzflasche auf dem Rücken
        male = { components = { [3] = { 4, 0 }, [4] = { 120, 0 }, [6] = { 24, 0 }, [8] = { 151, 0 }, [11] = { 314, 0 } }, props = { [0] = { 137, 0 } } },
        female = { components = { [3] = { 3, 0 }, [4] = { 126, 0 }, [6] = { 24, 0 }, [8] = { 187, 0 }, [11] = { 325, 0 } }, props = { [0] = { 136, 0 } } },
    },
    abc = {
        label = 'ABC-Schutzanzug',
        male = { components = { [1] = { 46, 0 }, [3] = { 86, 0 }, [4] = { 40, 0 }, [6] = { 25, 0 }, [8] = { 62, 0 }, [11] = { 67, 0 } } },
        female = { components = { [1] = { 46, 0 }, [3] = { 101, 0 }, [4] = { 40, 0 }, [6] = { 25, 0 }, [8] = { 43, 0 }, [11] = { 61, 0 } } },
    },
}
Config.ScbaMask = { male = { 38, 0 }, female = { 38, 0 } }   -- Atemmaske (Komponente 1), nil = keine
-- true, wenn ein Kleidungsscript die Kleidung selbst wechselt: Dann Config.OnOutfit anpassen
Config.OnOutfit = function(name, wearing)   -- läuft auf dem Client. return true = das Script hier fasst die Kleidung nicht an
    return false
end

-- ---------------------------------------------------------------------------
-- Geräte zum Aufstellen: Item benutzen, mit Vorschau platzieren, abbauen mit ox_target
-- kind: 'distributor' Verteiler, 'fan' Lüfter, 'tent' Dekon-Zelt, 'tape' Sperrzone, sonst Deko
-- ---------------------------------------------------------------------------
Config.Placeables = {
    hose_distributor = { kind = 'distributor', label = 'Verteiler', models = { 'prop_fire_hosereel', 'prop_toolchest_01' }, max = 4 },
    fire_fan = { kind = 'fan', label = 'Überdrucklüfter', models = { 'prop_fan_fire', 'prop_generator_01a' }, max = 2, radius = 14.0 },
    decon_tent = { kind = 'tent', label = 'Dekontaminations-Zelt', models = { 'prop_gazebo_02', 'prop_worklight_03a' }, max = 1, radius = 4.0 },
    barrier_tape = { kind = 'tape', label = 'Sperrzone', models = { 'prop_barrier_work05' }, max = 4, radius = 25.0 },
    fire_cone = { label = 'Leitkegel', models = { 'prop_roadcone02a' }, max = 12 },
    fire_light = { label = 'Lichtmast', models = { 'prop_worklight_03a' }, max = 4 },
}
Config.PlaceReach = 6.0        -- so weit weg darf man etwas hinstellen
Config.PlaceLifetime = 120     -- Minuten, danach verschwindet es (ohne Item zurück)

-- ---------------------------------------------------------------------------
-- Werkzeuge an echten Fahrzeugen
-- ---------------------------------------------------------------------------
Config.Tools = {
    spreadTime = 7000, spreadSkill = { 'easy', 'easy', 'medium' },
    cutTime = 9000, cutSkill = { 'easy', 'medium', 'medium' },
    stabiliseTime = 5000,
    pullTime = 4000,
}

-- ---------------------------------------------------------------------------
-- Einsätze
-- ---------------------------------------------------------------------------
Config.Scenarios = {
    enabled = true,            -- zufällige Einsätze
    interval = { 18, 35 },     -- Minuten zwischen zwei Einsätzen
    minOnDuty = 2,             -- so viele Feuerwehrleute müssen im Dienst sein
    maxActive = 2,
    timeout = 40,              -- Minuten
    -- Wie oft welche Art vorkommt, 0 = nie
    weights = { fire = 30, rescue_fire = 12, accident = 20, tree = 10, oil = 10, hazmat = 8, cat = 8, crane = 5, hiker = 7 },
    reward = { fire = 350, rescue_fire = 500, accident = 450, tree = 200, oil = 200, hazmat = 700, cat = 150, crane = 450, hiker = 400 },
    account = 'bank',          -- 'bank' | 'cash'
    contaminationDamage = 3,   -- je Sekunde
}

-- Orte. Auf Straßen rückt der Client des ersten Helfers den Punkt auf die nächste Fahrbahn, auf Dächern auf die Dachfläche.
-- Ihr könnt jede Art auch an der eigenen Position starten: /feuereinsatz accident
Config.Locations = {
    fire = {
        { coords = vec3(122.14, -223.04, 54.56), label = 'Bekleidungsgeschäft Hawick', type = 'normal' },
        { coords = vec3(-41.45, -1097.81, 26.42), label = 'Autohaus Pillbox', type = 'electrical' },
        { coords = vec3(-1187.88, -2911.93, 13.94), label = 'Flughafen Los Santos', type = 'chemical' },
        { coords = vec3(265.09, -1259.29, 29.14), label = 'Tankstelle Strawberry', type = 'oil' },
    },
    -- victim = Person im Obergeschoss, nur mit der Drehleiter oder über das Treppenhaus zu erreichen
    rescue_fire = {
        { coords = vec3(-41.45, -1097.81, 26.42), victim = vec4(-45.0, -1090.0, 26.42, 160.0), snapVictim = 'roof', label = 'Autohaus Pillbox', type = 'normal' },
    },
    accident = {
        { coords = vec3(-538.0, -330.0, 35.0), label = 'Rockford Hills' }, { coords = vec3(301.0, -1090.0, 29.4), label = 'Strawberry' },
        { coords = vec3(1160.0, -790.0, 57.6), label = 'Mirror Park' }, { coords = vec3(1945.0, 3840.0, 32.2), label = 'Sandy Shores' },
        { coords = vec3(-230.0, 6320.0, 31.4), label = 'Paleto Bay' },
    },
    tree = {
        { coords = vec3(-1490.0, 1530.0, 113.0), label = 'Tongva Hills' }, { coords = vec3(-720.0, 5480.0, 35.0), label = 'Paleto Forest' },
        { coords = vec3(-840.0, 180.0, 70.0), label = 'Rockford Hills' },
    },
    oil = {
        { coords = vec3(790.0, -1430.0, 27.0), label = 'La Mesa' }, { coords = vec3(-1040.0, -770.0, 19.0), label = 'Little Seoul' },
        { coords = vec3(260.0, 180.0, 104.0), label = 'Vinewood' },
    },
    hazmat = {
        { coords = vec3(1070.0, -2140.0, 32.0), label = 'Cypress Flats' }, { coords = vec3(2680.0, 1500.0, 24.5), label = 'Kraftwerk Palmer-Taylor' },
        { coords = vec3(-120.0, -2480.0, 6.0), label = 'Hafen Los Santos' },
    },
    cat = {
        { coords = vec3(25.7, -1345.0, 29.5), label = '24/7 Strawberry' }, { coords = vec3(-48.5, -1757.5, 29.4), label = 'Grove Street Tankstelle' },
        { coords = vec3(1163.4, -323.8, 69.2), label = 'Mirror Park Tankstelle' },
    },
    -- drop = hier kommt die Person beim Abseilen am Boden an
    crane = { { coords = vec3(-119.8, -976.5, 296.0), drop = vec3(-141.0, -950.0, 29.3), label = 'Baustelle Pillbox Hill' } },
    hiker = {
        { coords = vec3(450.7, 5566.6, 781.2), label = 'Mount Chiliad' }, { coords = vec3(-1500.0, 4980.0, 63.0), label = 'Raton Canyon' },
        { coords = vec3(-1410.0, 2110.0, 130.0), label = 'Tongva Hills' },
    },
}

-- ---------------------------------------------------------------------------
-- Brandstiftung und Ermittlung
-- ---------------------------------------------------------------------------
Config.Arson = {
    -- [Item] = Brandbeschleuniger. Wird verbraucht.
    items = {
        fire_accelerant = { label = 'Brandbeschleuniger', type = 'oil', nodes = 6, max = 25 },
    },
    molotov = true,            -- Molotowcocktails lösen einen echten Brand aus
    time = 7000,               -- ms zum Verschütten
    fuse = 8,                  -- Sekunden bis es brennt
    cooldown = 10,             -- Minuten je Spieler
    minFirefighters = 1,       -- so viele müssen im Dienst sein
}
Config.Forensics = {
    rounds = { 'easy', 'easy', 'medium', 'medium', 'hard' },
    needed = 3,                -- so viele Treffer für ein sicheres Ergebnis
    tries = 2,                 -- Versuche je Brandort
    time = 6000,               -- ms
    sceneMinutes = 45,         -- so lange bleibt der Brandort auswertbar
}

-- ---------------------------------------------------------------------------
-- Brandmeldeanlagen. Weitere im Spiel mit /stationcreator oder per Export RegisterBMA.
-- ---------------------------------------------------------------------------
Config.BMA = {
    detectDelay = { 8, 20 },   -- Sekunden vom Brand bis zum Alarm
    falseAlarm = {
        enabled = true, interval = { 40, 90 }, minOnDuty = 1,   -- Minuten
        causes = { ['Kochdunst'] = 45, ['Technischer Defekt'] = 25, ['Baustaub'] = 20, ['Vandalismus'] = 10 },
    },
    manualCooldown = 5,        -- Minuten: Druckknopfmelder je Spieler
    sirenRadius = 35.0,
}

-- ---------------------------------------------------------------------------
-- Alarmierung
-- ---------------------------------------------------------------------------
Config.Alarm = {
    groups = { A = 'Löschzug A', B = 'Löschzug B' },   -- "Vollalarm" gibt es immer dazu
    defaultGroup = 'A',
    gongRadius = 70.0,         -- Alarmgong um jede Wache
    pagerEverywhere = true,    -- auch außerhalb der Wache piept der Melder (Item fire_pager)
    keepMinutes = 60,
    blip = { sprite = 436, colour = 1, scale = 1.0 },
    presets = { 'Brand klein', 'Brand Gebäude', 'Verkehrsunfall, Person eingeklemmt', 'Gefahrgut', 'Technische Hilfe', 'Tierrettung' },
    -- true = jeder neue Brand alarmiert sofort. false = erst über BMA, Notruf oder Export
    autoDispatch = true,
}

-- Weitergabe an andere Dispatch-Scripts, läuft auf dem Server.
-- matrisv_tablet nimmt 'fire' erst an, wenn der Job dort in NAMES und Config.Base.kinds steht. Bei Personenrettung geht der
-- Einsatz deshalb zusätzlich an den Rettungsdienst.
Config.OnDispatch = function(call)
    if GetResourceState('matrisv_tablet') == 'started' then
        local data = { code = call.code, title = call.title, text = call.text, x = call.coords.x, y = call.coords.y, prio = call.prio, place = call.place }
        data.job = 'fire'
        exports.matrisv_tablet:Dispatch(data)
        if call.medical then
            data.job = 'ambulance'
            exports.matrisv_tablet:Dispatch(data)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Wachen und Garage
-- ---------------------------------------------------------------------------
Config.Station = {
    blip = { sprite = 436, colour = 1, scale = 0.8 },
    interactRadius = 1.2,
    maxPoints = 20,            -- Punkte je Art und Wache
}

-- Spind: kostenlose Ausrüstung. max = so viele davon darf man dabeihaben, um noch eins zu bekommen.
Config.Locker = {
    { item = 'WEAPON_FIREEXTINGUISHER', max = 1 }, { item = 'scba', max = 1 }, { item = 'scba_bottle', max = 2 }, { item = 'scba_board', max = 1 }, { item = 'fire_pager', max = 1 },
    { item = 'hose_b', max = 3 }, { item = 'hose_c', max = 3 }, { item = 'fire_nozzle', max = 1 }, { item = 'hose_distributor', max = 1 }, { item = 'suction_hose', max = 1 },
    { item = 'hydraulic_spreader', max = 1 }, { item = 'jaws_of_life', max = 1 }, { item = 'vehicle_stabilisers', max = 2 }, { item = 'fire_chainsaw', max = 1 },
    { item = 'oil_binder', max = 6 }, { item = 'rescue_rope', max = 1 }, { item = 'animal_carrier', max = 1 }, { item = 'fire_medkit', max = 4 },
    { item = 'abc_suit', max = 1 }, { item = 'gas_detector', max = 1 }, { item = 'leak_kit', max = 2 }, { item = 'chem_binder', max = 2 }, { item = 'decon_tent', max = 1 },
    { item = 'barrier_tape', max = 4 }, { item = 'fire_cone', max = 12 }, { item = 'fire_light', max = 2 }, { item = 'fire_fan', max = 1 },
    { item = 'forensics_kit', max = 1 }, { item = 'evidence_bag', max = 5 },
    { item = 'stretcher', max = 1 }, { item = 'wheelchair', max = 1 }, { item = 'crutch', max = 2 },
}

Config.Garage = {
    maxPerPlayer = 1,
    platePrefix = 'FW',
    storeRadius = 25.0,        -- so nah an der Garage muss das Fahrzeug zum Einparken stehen
    warpIntoVehicle = true,
    -- Startliste. Nach der ersten Änderung unter "Fahrzeuge" im /stationcreator gilt die Liste in data/stations.json.
    -- type: 'automobile' | 'bike' | 'heli' | 'boat', price = Kaufpreis aus der Fraktionskasse (Config.Fleet in config_zusatz.lua)
    vehicles = {
        { model = 'firetruk', label = 'LF 20', grade = 0, type = 'automobile' },
        { model = 'ambulance', label = 'RTW', grade = 0, type = 'automobile' },
        { model = 'lguard', label = 'Kommandowagen', price = 35000, grade = 2, type = 'automobile' },
        { model = 'polmav', label = 'Rettungshubschrauber', price = 450000, grade = 3, type = 'heli', livery = 1 },
    },
}

-- Schlüssel beim Ausparken (Server), wie in ms_police
Config.GiveKeysServer = function(source, vehicle, plate, job)
    for _, name in ipairs({ 'ms_carkeys', 'nx_carkeys' }) do
        if GetResourceState(name) == 'started' then
            local ok, done = pcall(function() return exports[name]:SetJobVehicle(vehicle, job) end)
            if ok and done then return end
            return exports[name]:GiveTempKey(source, plate)
        end
    end
    if GetResourceState('qbx_vehiclekeys') == 'started' then
        exports.qbx_vehiclekeys:GiveKeys(source, vehicle)
    end
end

-- Schlüssel und Tank beim Ausparken (Client)
Config.OnVehicleSpawned = function(vehicle, plate)
    if GetResourceState('wasabi_carlock') == 'started' then
        exports.wasabi_carlock:GiveKey(plate)
    elseif GetResourceState('MrNewbVehicleKeys') == 'started' then
        exports.MrNewbVehicleKeys:GiveKeys(vehicle)
    elseif GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerEvent('vehiclekeys:client:SetOwner', plate)
    end
    SetVehicleFuelLevel(vehicle, 100.0)
    if GetResourceState('LegacyFuel') == 'started' then exports.LegacyFuel:SetFuel(vehicle, 100.0) end
end

-- ---------------------------------------------------------------------------
-- Trage, Rollstuhl, Krücken (nur Config.MedicalJobs)
-- ---------------------------------------------------------------------------
Config.Medical = {
    maxPerPlayer = 2,          -- Tragen und Rollstühle, die jemand gleichzeitig draußen hat
    lifetime = 60,             -- Minuten ohne Benutzung
    stretcher = {
        model = 'trump-stretcher',
        resources = { 'ms_firejob_assets', 'ms_stretcher' },   -- läuft eine davon, ist das Modell da
        fallback = 'v_med_emptybed',          -- ohne Assets: Krankenhausbett aus GTA
        -- Rettungswagen: detection = Abstand der Hecktür, depth und height = Lage im Fahrzeug (aus eurer alten config.lua)
        vehicles = {
            ambulance = { detection = 4.8, depth = -3.0, height = 0.45 },
            loreambo1 = { detection = 4.8, depth = -1.5, height = 0.10 },
            ambo1 = { detection = 5.8, depth = -3.0, height = 0.10 },
            c3aw139 = { detection = 1.8, depth = -1.9, height = 1.10 },
        },
        poses = {
            { label = 'Auf den Rücken legen', dict = 'savecouch@', clip = 't_sleep_loop_couch', offset = vec3(0.0, 0.2, 1.1), heading = 180.0 },
            { label = 'Rechts hinsetzen', dict = 'amb@prop_human_seat_chair_food@male@base', clip = 'base', offset = vec3(0.0, -0.2, 0.55), heading = -90.0 },
            { label = 'Links hinsetzen', dict = 'amb@prop_human_seat_chair_food@male@base', clip = 'base', offset = vec3(0.0, -0.2, 0.55), heading = 90.0 },
            { label = 'Aufrecht hinsetzen', dict = 'amb@world_human_stupor@male_looking_left@base', clip = 'base', offset = vec3(0.0, 0.3, 1.5), heading = 180.0 },
        },
        extras = { [3] = 'Rückenbrett', [5] = 'Lifepak', [6] = 'Tasche', [7] = 'Rucksack', [11] = 'Sitz' },
    },
    wheelchair = {
        model = 'prop_wheelchair_01',
        patientMayRoll = false,   -- true = der Patient darf sich selbst langsam bewegen (Pfeiltasten)
        pose = { dict = 'missfinale_c2leadinoutfin_c_int', clip = '_leadin_loop2_lester', offset = vec3(0.0, 0.0, 0.4), heading = 180.0 },
    },
    crutch = {
        clipset = 'move_lester_CaneUp',
        minutes = { 5, 60 },      -- so lange kann ein Sanitäter sie verordnen
        default = 15,
    },
}

-- ---------------------------------------------------------------------------
-- Modelle in der Hand oder am Körper, jeder Client zeigt sie selbst an.
-- bone: 57005 = rechte Hand, 24818 = Rücken. order = Reihenfolge der Drehungen (rotationOrder von AttachEntityToEntity), ohne Angabe 1.
-- ---------------------------------------------------------------------------
Config.Carry = {
    nozzle = { models = { 'w_mg_firehose', 'w_am_fire_exting' }, bone = 57005, pos = vec3(0.12, 0.05, 0.0), rot = vec3(-80.0, 0.0, 0.0) },
    spreader = { models = { 'prop_spreaders', 'prop_tool_consaw' }, bone = 57005, pos = vec3(0.12, 0.05, 0.0), rot = vec3(0.0, 220.0, 200.0) },
    chainsaw = { models = { 'prop_tool_consaw' }, bone = 57005, pos = vec3(0.15, 0.03, 0.0), rot = vec3(-90.0, 0.0, 0.0) },
    scba = { models = { 'p_s_scuba_tank_s' }, bone = 24818, pos = vec3(-0.28, -0.24, 0.0), rot = vec3(180.0, 90.0, 0.0), order = 2 },
    crutch = { models = { 'prop_mads_crutch01', 'prop_cs_walking_stick' }, boneIndex = 70, pos = vec3(1.18, -0.36, -0.20), rot = vec3(-20.0, -87.0, -20.0) },
}
