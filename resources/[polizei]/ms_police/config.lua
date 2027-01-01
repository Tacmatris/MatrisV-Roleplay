Config = {}

-- Jobs, die als Polizei zählen: [Jobname] = niedrigster Rang
Config.Jobs = {
    police = 0,
    lssd = 0,
    sahp = 0,
    bp = 0,
    usms = 0,
    hls = 0,
}

-- true = nur im Dienst. Braucht ESX ab 1.11 (job.onDuty). Ältere Versionen gelten immer als im Dienst.
Config.RequireDuty = true

-- ---------------------------------------------------------------------------
-- Dienstgaragen
-- Am einfachsten im Spiel mit /policecreator (nur Admins). Sobald dort etwas gespeichert wurde, gilt der Stand aus der
-- Datenbank statt der Jobs, Garagen, Labore, festen Blitzer und Bußgelder in dieser Datei.
-- Neue Position von Hand: im Spiel hinstellen (oder ins Auto setzen) und /polpos eingeben (nur Admins).
-- Die fertige vec4 liegt dann in der Zwischenablage.
-- ---------------------------------------------------------------------------
Config.Garage = {
    maxPerOfficer = 1,       -- so viele Dienstfahrzeuge darf ein Beamter gleichzeitig draußen haben
    platePrefix = 'POL',     -- Kennzeichen: Präfix + Zahlen, zusammen 8 Zeichen
    returnRadius = 4.0,      -- Umkreis um den Einparkpunkt
    warpIntoVehicle = true,  -- nach dem Ausparken direkt ans Steuer setzen
}

-- ---------------------------------------------------------------------------
-- Fuhrpark: Dienstfahrzeuge werden an der Garage gekauft, die Fraktionskasse zahlt, danach gehören sie dem Job.
-- Kennzeichen und Tuning bleiben gespeichert (Tabelle ms_police_vehicles).
-- ---------------------------------------------------------------------------
Config.Fleet = {
    treasury = 'auto',        -- 'auto' = ms_frakkonto, wenn der Job dort eine Kasse hat, sonst society_<job> aus esx_addonaccount
                              -- 'ms_frakkonto' oder 'esx' = nur diese Kasse
    buyers = {},              -- [Jobname] = Rang, ab dem man kaufen und verkaufen darf. Fehlt der Job: Chef-Ränge und der höchste Rang.
                              -- Auch im /policecreator beim Job einstellbar.
    bossGrades = { 'boss' },  -- Name der Chef-Ränge in job_grades
    sellShare = 0.5,          -- so viel vom Kaufpreis geht beim Verkauf zurück in die Kasse
}

-- jg:       { id = 'Name der Garage in jg-advancedgarages', type = 'car' | 'air' | 'sea' }. Dann öffnen NPC und Einparkpunkt
--           die Garage von jg, spawns und vehicles entfallen. Der NPC muss dafür nah an der Garage von jg stehen.
-- jobs:     [Jobname] = niedrigster Rang
-- ped:      NPC, an dem man mit ox_target die Garage öffnet (w = Blickrichtung). model = false: nur Zielpunkt ohne NPC
-- spawns:   Stellplätze, der erste freie wird genommen
-- returns:  hier parkt man am Steuer mit [E] ein
-- vehicles: was der Job hier kaufen kann: model, label, price (0 = kostenlos), grade (fahren ab Rang),
--           type ('automobile' | 'bike' | 'heli' | 'boat', Standard 'automobile'), livery, extras = { [1] = true, [2] = false }, colours = { 0, 0 }, category = 'Zivil' (eigene Seite im Menü)
-- Modelle, die auf dem Server fehlen, werden im Menü ausgeblendet.
Config.Garages = {
    {
        id = 'missionrow',
        label = 'Fuhrpark Mission Row',
        jobs = { police = 0 },
        ped = { model = 's_m_y_cop_01', coords = vec4(454.6, -1017.4, 28.43, 90.0) },
        blip = { sprite = 357, colour = 38, scale = 0.7 },
        spawns = {
            vec4(438.42, -1018.30, 27.75, 90.0),
            vec4(441.08, -1024.23, 28.30, 90.0),
            vec4(453.53, -1022.20, 28.02, 90.0),
            vec4(450.97, -1016.55, 28.10, 90.0),
        },
        returns = { vec3(462.74, -1014.40, 28.07), vec3(462.40, -1019.70, 28.10) },
        vehicles = {
            { model = 'polpassat', label = 'VW Passat Streifenwagen', grade = 0 },
            { model = 'police', label = 'Streifenwagen', grade = 0 },
            { model = 'police2', label = 'Streifenwagen Buffalo', grade = 1 },
            { model = 'police3', label = 'Streifenwagen Interceptor', grade = 2 },
            { model = 'policeb', label = 'Motorrad', grade = 2, type = 'bike' },
            { model = 'policet', label = 'Transporter', grade = 3 },
            { model = 'police4', label = 'Zivilstreife', grade = 5 },
            { model = 'onx_polbuff', label = 'Police Buffalo 18', price = 56850, grade = 0, category = 'Streifenwagen' },
            { model = 'onx_polbuff2', label = 'Police Buffalo 04', price = 43200, grade = 0, category = 'Streifenwagen' },
            { model = 'onx_polvigero', label = 'Police Vigero Interceptor', price = 75000, grade = 0, category = 'Streifenwagen' },
            { model = 'onx_poldom', label = 'Police Dominator Interceptor', price = 68500, grade = 0, category = 'Streifenwagen' },
            { model = 'onx_polmonar', label = 'Police Monarch', price = 32000, grade = 1, category = 'Streifenwagen' },
            { model = 'onx_polbuff', label = 'Police Buffalo 18', price = 56850, grade = 2, category = 'Zivil' },
            { model = 'onx_polbuff2', label = 'Police Buffalo 04', price = 43200, grade = 2, category = 'Zivil' },
            { model = 'onx_polmonar', label = 'Police Monarch', price = 32000, grade = 2, category = 'Zivil' },
            { model = 'swatcat', label = 'Swat Cat', price = 95500, grade = 2, category = 'Sonstige' },
            { model = 'riot', label = 'Riot2', price = 113000, grade = 2, category = 'Sonstige' },
        },
    },
    {
        id = 'missionrow_heli',
        label = 'Flugstaffel Mission Row',
        jobs = { police = 3 },
        ped = { model = 's_m_y_pilot_01', coords = vec4(461.1, -981.5, 43.69, 90.0) },
        spawns = { vec4(449.17, -981.33, 43.69, 87.2) },
        returns = { vec3(449.17, -981.33, 43.69) },
        vehicles = {
            { model = 'polmav', label = 'Polizeihubschrauber', grade = 3, type = 'heli', livery = 0 },
        },
    },

    -- Vorlage für eine weitere Behörde: Koordinaten mit /polpos holen und die Kommentare entfernen
    -- {
    --     id = 'lssd',
    --     label = 'Fuhrpark Sheriff',
    --     jobs = { lssd = 0 },
    --     ped = { model = 's_m_y_sheriff_01', coords = vec4(0.0, 0.0, 0.0, 0.0) },
    --     spawns = { vec4(0.0, 0.0, 0.0, 0.0) },
    --     returns = { vec3(0.0, 0.0, 0.0) },
    --     vehicles = { { model = 'sheriff', label = 'Streifenwagen', grade = 0 } },
    -- },
}

-- Schlüssel beim Ausparken (Server). job = Job, dem das Fahrzeug gehört.
-- Mit dem erweiterten ms_carkeys bekommt der ganze Job den Schlüssel, sonst nur, wer ausparkt.
Config.GiveKeysServer = function(source, vehicle, plate, job)
    for _, name in ipairs({ 'ms_carkeys', 'nx_carkeys' }) do
        if GetResourceState(name) == 'started' then
            local ok, done = pcall(function() return exports[name]:SetJobVehicle(vehicle, job) end)
            if ok and done then return end
            print(('[ms_police] %s kennt SetJobVehicle nicht, nur der Fahrer bekommt einen Schlüssel. Nimm die mitgelieferte Version.'):format(name))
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
    end

    SetVehicleFuelLevel(vehicle, 100.0)
    Entity(vehicle).state:set('fuel', 100.0, true) -- ox_fuel
    if GetResourceState('LegacyFuel') == 'started' then
        exports.LegacyFuel:SetFuel(vehicle, 100.0)
    end
end

-- ---------------------------------------------------------------------------
-- Nagelband: Item benutzen, Einrollen mit ox_target
-- ---------------------------------------------------------------------------
Config.Spikes = {
    item = 'spike_strips',
    policeOnly = true,
    model = 'p_ld_stinger_s',
    segments = 2,            -- so viele Teile werden hintereinander ausgelegt
    gap = 1.0,               -- Abstand vom Beamten zum ersten Teil in Metern
    maxPerOfficer = 2,
    lifetime = 30,           -- Minuten, danach verschwindet es (ohne Item zurück)
    deployTime = 2500,       -- ms
    pickupTime = 2000,       -- ms
    onRim = false,           -- true = Reifen sofort komplett weg, false = platt, aber noch fahrbar
    affectNpcs = true,       -- auch Fahrzeuge von NPCs
}

-- ---------------------------------------------------------------------------
-- Schild: Item benutzen = hochnehmen, nochmal benutzen = wegstecken
-- ---------------------------------------------------------------------------
Config.Shield = {
    policeOnly = true,
    items = {
        -- offset und rot: Lage am linken Handgelenk
        metal_riot_shield = { model = 'prop_ballistic_shield', offset = vec3(0.0, -0.05, -0.10), rot = vec3(-30.0, 180.0, 40.0) },
        glass_riot_shield = { model = 'prop_riot_shield', offset = vec3(0.0, -0.05, -0.10), rot = vec3(-30.0, 180.0, 40.0) },
    },
    -- Haltung mit Schild: links der Schild, rechts die Pistole. Bleibt auch beim Zielen und Schießen.
    -- Gefällt sie nicht: statt beckon gehen auch glances, halt oder overthere
    anim = { dict = 'combat@gestures@gang@pistol_1h@beckon', clip = '0' },
    -- Mit Schild nur einhändige Waffen
    weaponGroups = { 'GROUP_PISTOL', 'GROUP_STUNGUN', 'GROUP_MELEE' },
    allowSprint = false,
}

-- ---------------------------------------------------------------------------
-- Spuren
-- ---------------------------------------------------------------------------
Config.Evidence = {
    flashlight = 'WEAPON_FLASHLIGHT',
    onlyWhileAiming = false,   -- true = Spuren nur sehen, solange man mit der Lampe zielt (Lichtkegel an)
    viewDistance = 9.0,        -- so weit sieht man Spuren mit der Taschenlampe
    collectDistance = 1.7,
    collectTime = 3500,        -- ms
    bagItem = 'evidence_bag',  -- leerer Beutel wird verbraucht, der volle ist dasselbe Item mit Inhalt
    maxTraces = 1500,          -- auf der ganzen Karte, danach verschwinden die ältesten zuerst
}

Config.Casings = {
    lifetime = 45,             -- Minuten
    mergeDistance = 1.5,       -- Hülsen derselben Waffe in diesem Umkreis sind eine Spur
    -- Werfen keine Hülsen aus
    noCasings = {
        'WEAPON_REVOLVER', 'WEAPON_REVOLVER_MK2', 'WEAPON_DOUBLEACTION', 'WEAPON_NAVYREVOLVER',
        'WEAPON_MUSKET', 'WEAPON_FLAREGUN', 'WEAPON_FIREWORK', 'WEAPON_RAILGUN', 'WEAPON_RAYPISTOL',
        'WEAPON_RAYCARBINE', 'WEAPON_RAYMINIGUN', 'WEAPON_STUNGUN', 'WEAPON_STUNGUN_MP',
        'WEAPON_RPG', 'WEAPON_HOMINGLAUNCHER', 'WEAPON_COMPACTLAUNCHER', 'WEAPON_GRENADELAUNCHER',
        'WEAPON_EMPLAUNCHER', 'WEAPON_SNOWLAUNCHER', 'WEAPON_PETROLCAN', 'WEAPON_HAZARDCAN',
        'WEAPON_FERTILIZERCAN', 'WEAPON_FIREEXTINGUISHER',
    },
}

-- Projektile in Wänden und Fahrzeugen
Config.Bullets = {
    lifetime = 60,             -- Minuten
    mergeDistance = 0.5,       -- Treffer derselben Waffe in diesem Umkreis sind eine Spur
    range = 250.0,             -- weiter entfernte Einschläge zählen nicht
    -- Werfen keine Hülsen aus, hinterlassen aber Projektile und Schmauch
    withoutCasings = { 'WEAPON_REVOLVER', 'WEAPON_REVOLVER_MK2', 'WEAPON_DOUBLEACTION', 'WEAPON_NAVYREVOLVER', 'WEAPON_MUSKET' },
}

Config.Blood = {
    lifetime = 40,             -- Minuten
    minDamage = 5,             -- Lebenspunkte, ab denen es blutet
    bleedTime = 25,            -- Sekunden, die man danach eine Tropfspur hinterlässt
    dropDistance = 3.0,        -- Meter zwischen zwei Tropfen
    -- Machen keine blutende Wunde
    bluntWeapons = {
        'WEAPON_UNARMED', 'WEAPON_NIGHTSTICK', 'WEAPON_FLASHLIGHT', 'WEAPON_SNOWBALL', 'WEAPON_BALL',
        'WEAPON_BZGAS', 'WEAPON_SMOKEGRENADE',
    },
}

Config.Prints = {
    lifetime = 60,             -- Minuten, Abdrücke an Fahrzeugen und Gegenständen
    perSurface = 3,            -- so viele Personen je Waffe, Sitz oder Gegenstand (die ältesten fallen raus)
    weaponDays = 14,           -- Tage, Abdrücke an Waffen (überstehen einen Neustart)

    -- ox_inventory: Wer diese Inventare öffnet, hinterlässt Abdrücke
    inventories = { trunk = 'Kofferraum', stash = 'Lager', dumpster = 'Müllcontainer' },

    -- Gegenstände in der Welt. Es zählt als Anfassen, wenn man davor steht und E drückt oder ox_target öffnet.
    -- Eigene Scripts (Raub, Türen, ...): exports.ms_police:LeavePrint(source, coords, 'Tresor')
    models = {
        prop_atm_01 = 'Geldautomat',
        prop_atm_02 = 'Geldautomat',
        prop_atm_03 = 'Geldautomat',
        prop_fleeca_atm = 'Geldautomat',
        prop_till_01 = 'Kasse',
        prop_till_02 = 'Kasse',
        prop_till_03 = 'Kasse',
        v_ilev_gangsafedoor = 'Tresor',
        prop_ld_int_safe_01 = 'Tresor',
        p_v_43_safe_s = 'Tresor',
        prop_vend_soda_01 = 'Getränkeautomat',
        prop_vend_soda_02 = 'Getränkeautomat',
        prop_phonebox_01a = 'Telefonzelle',
    },
}

-- Tatort reinigen: Item benutzen, das kann jeder. Wischt alles im Umkreis weg, auch Abdrücke am Auto daneben,
-- an den eigenen Waffen und an Waffen am Boden.
Config.Clean = {
    cleaning_cloth = {   -- eigenes Item, "rag" bleibt frei für Graffiti
        label = 'Spuren abwischen', done = 'Alles abgewischt.', prop = 'rag',
        radius = 2.0, time = 9000, consume = true,
        removes = { blood = true, print = true, shoe = true },
    },
    bleach = {
        label = 'Mit Bleiche putzen', done = 'Alles geputzt, auch deine Hände.', prop = 'bleach',
        radius = 4.5, time = 12000, consume = true, washesHands = true,   -- entfernt auch Schmauch an den Händen
        removes = { blood = true, print = true, shoe = true },
    },
}

-- Handschuhe: Diese Arme (Kleidung, Komponente 3) sind OHNE Handschuhe, alle anderen hinterlassen keine Abdrücke.
-- Eigene Kleidung mit nackten Händen hier ergänzen.
Config.BareHands = {
    male = {
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 18, 26, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62,
        112, 113, 114, 118, 125, 132,
    },
    female = {
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 19, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71,
        129, 130, 131, 135, 142, 149, 153, 157, 161, 165,
    },
}

-- ---------------------------------------------------------------------------
-- Labor und Erkennungsdienst
-- ---------------------------------------------------------------------------
Config.Lab = {
    analyseTime = 8000,        -- ms je Auswertung
    showRegistration = true,   -- registrierte Waffe: Seriennummer und eingetragener Name erscheinen beim Hülsenabgleich
    locations = {
        { coords = vec3(479.15, -996.36, 30.69), radius = 1.2 },    -- Mission Row, bei den Einsatzmitteln
        { coords = vec3(-1068.57, -853.24, 14.86), radius = 1.2 },  -- Asservatenkammer
    },
}

-- Item benutzen: nimmt Fingerabdruck und DNA der nächsten Person auf. Erst dann nennt das Labor Namen.
Config.Scanner = {
    item = 'fingerprint_scanner',
    distance = 2.5,
    time = 5000,               -- ms
}

-- ---------------------------------------------------------------------------
-- Tests an der nächsten Person
-- ---------------------------------------------------------------------------
-- Schmauchspuren. Das Item gibt es noch nicht, siehe README.
Config.Residue = {
    item = 'gsr_test',
    consume = true,
    distance = 2.0,
    time = 5000,               -- ms
    lifetime = 45,             -- Minuten nach dem letzten Schuss, im ersten Drittel deutlich, danach schwach
    swimmingWashes = true,     -- fünf Sekunden schwimmen wäscht sie ab
}

Config.Breathalyzer = {
    item = 'breathalyzer',
    distance = 2.0,
    time = 4000,               -- ms
    limit = 0.5,               -- Promille
    maxPromille = 3.0,         -- Anzeige bei vollem Alkoholpegel (drunk = 1000000 in der items.lua)
    soberMinutes = 60,         -- so lange dauert es, bis ein voller Pegel abgebaut ist
}

-- ---------------------------------------------------------------------------
-- Absperrungen: Item benutzen = mit Vorschau platzieren, mehrere hintereinander, abbauen mit ox_target
-- ---------------------------------------------------------------------------
Config.Props = {
    policeOnly = true,
    maxPerOfficer = 30,
    lifetime = 120,            -- Minuten, danach verschwinden sie (ohne Item zurück)
    placeTime = 1500,          -- ms
    pickupTime = 1500,         -- ms
    reach = 6.0,               -- so weit weg darf man etwas hinstellen (Meter)
    flame = { asset = 'core', name = 'exp_grd_flare', scale = 1.0, lightDistance = 80.0 }, -- Effekt bei burns = true
    -- [Item] = Bezeichnung und Modell, dazu wahlweise lifetime (eigene Dauer in Minuten) und burns (brennt).
    -- Weitere Sorten hier eintragen und das Item in ox_inventory anlegen.
    items = {
        barrier = { label = 'Absperrung', model = 'prop_barrier_work05' },
        cone = { label = 'Leitkegel', model = 'prop_roadcone02a' },
        worklight = { label = 'Scheinwerfer', model = 'prop_worklight_03a' },
        cone_big = { label = 'Großer Leitkegel', model = 'prop_roadcone01a' },
        road_pole = { label = 'Leitpfosten', model = 'prop_roadpole_01a' },
        warning_light = { label = 'Warnleuchte', model = 'prop_warninglight_01' },
        barrier_road = { label = 'Straßensperre', model = 'prop_barrier_work06a' },
        barrier_arrow = { label = 'Pfeilsperre', model = 'prop_mp_arrow_barrier_01' },
        barrier_water = { label = 'Kunststoffsperre', model = 'prop_barrier_wat_03b' },
        barrier_concrete = { label = 'Betonsperre', model = 'prop_barier_conc_01a' },
        flare = { label = 'Warnfackel', model = 'prop_flare_01', lifetime = 20, burns = true },
    },
}

-- ---------------------------------------------------------------------------
-- Ramme: Item vor einer verschlossenen Tür benutzen
-- ---------------------------------------------------------------------------
Config.Ram = {
    item = 'police_raidram',
    jobs = nil,                -- nur bestimmte Jobs oder Ränge: { police = 3 }, nil = alle aus Config.Jobs
    distance = 2.0,
    time = 6000,               -- ms
    openTime = 300,            -- Sekunden, danach ist die Tür wieder zu (bei ox_doorlock gilt dessen autolock)
    protected = {},            -- geben nie nach: Position (vec3) oder Name aus ox_doorlock
    -- Nur nötig für Türen, die von selbst nicht erkannt werden. Läuft auf dem Server.
    -- Gib eine Funktion zurück, die die Tür öffnet.
    findDoor = function(source, coords)
        return nil
    end,
}

-- ---------------------------------------------------------------------------
-- Schuhabdrücke und Reifenspuren
-- ---------------------------------------------------------------------------
Config.Tracks = {
    lifetime = 25,             -- Minuten
    max = 800,                 -- auf der ganzen Karte, zählt getrennt von den anderen Spuren
    perPerson = 12,            -- so viele Abdrücke je Person, danach verschwindet der älteste
    perVehicle = 8,
    stepDistance = 7.0,        -- Meter zwischen zwei Schuhabdrücken
    skidDistance = 9.0,        -- Meter zwischen zwei Reifenspuren
    afterShot = 40,            -- Sekunden: Wer schießt oder blutet, hinterlässt so lange auch auf hartem Boden Abdrücke
    ignoreOfficers = true,     -- Beamte im Dienst zertrampeln den Tatort nicht
    -- Eigene Namen für Schuhe im Labor: [Kleidung, Komponente 6] = Name. Ohne Eintrag steht dort die Modellnummer.
    shoeNames = {
        male = { [34] = 'barfuß' },
        female = { [35] = 'barfuß' },
    },
}

-- ---------------------------------------------------------------------------
-- Spürhund: Pfeife benutzen = rufen oder wegschicken, ansetzen mit ox_target auf Fahrzeug oder Person
-- ---------------------------------------------------------------------------
Config.Dog = {
    item = 'k9_whistle',
    jobs = nil,                -- nur bestimmte Jobs oder Ränge: { police = 2 }, nil = alle aus Config.Jobs
    model = 'a_c_shepherd',
    searchTime = 9000,         -- ms
    -- Ein Item riecht nach Drogen, wenn eins dieser Wörter zwischen den Unterstrichen steht (weed_bag, lemon_joint)
    drugWords = { 'weed', 'joint', 'coke', 'cocaine', 'cannabis', 'meth', 'heroin', 'crack', 'lsd', 'ecstasy', 'opium', 'drug' },
    drugItems = { 'magic_mushroom', 'dried_mushroom', 'mushroom_baggy', 'mushroom_powder', 'mushroom_chocolate', 'fentanyl_bag' },
    -- Riechen nicht: Geräte, Verpackung, Beweise
    ignore = {
        'weed_papers', 'weed_pot', 'weed_table', 'coke_table', 'meth_table', 'meth_cooking_table', 'meth_oven', 'coke_oven',
        'drug_oven', 'drug_press', 'drug_packaging', 'drug_testkit', 'drug_evidence',
        'drug_generator_t1', 'drug_generator_t2', 'drug_generator_t3', 'drug_generator_t4', 'drug_generator_t5',
        'WEAPON_FLASHLIGHT', 'WEAPON_FIREEXTINGUISHER', 'WEAPON_PETROLCAN', 'WEAPON_SNOWBALL', 'WEAPON_BALL',
    },
}

-- ---------------------------------------------------------------------------
-- Parkkralle und Abschleppen
-- ---------------------------------------------------------------------------
Config.Clamp = {
    item = 'wheel_clamp',
    distance = 5.0,            -- bis zur Mitte des Fahrzeugs
    placeTime = 6000,          -- ms
    removeTime = 5000,         -- ms
    model = 'h4_prop_h4_chain_lock_01a',   -- am linken Vorderrad
    offset = vec3(-0.15, 0.0, 0.0),
    rot = vec3(0.0, 0.0, 90.0),
}

Config.Tow = {
    time = 10000,              -- ms
    -- Bringt das Fahrzeug auf den Hof. Läuft auf dem Server, plate ohne Leerzeichen am Rand.
    -- Erkennt jg-advancedgarages und esx_garage. Andere Garagen hier eintragen, sonst verschwindet das Fahrzeug nur von der Straße.
    -- return 'form' = jg öffnet sein Formular (Grund, Gebühr, Wartezeit) und holt das Fahrzeug selbst ab
    impound = function(source, plate)
        if GetResourceState('jg-advancedgarages') == 'started' then
            local owned = MySQL.scalar.await('SELECT 1 FROM `owned_vehicles` WHERE TRIM(`plate`) = ? LIMIT 1', { plate })
            return owned and 'form' or nil -- Autos ohne Besitzer kennt jg nicht, die verschwinden einfach
        end
        if GetResourceState('esx_garage') ~= 'started' then return end
        local version = tostring(GetResourceMetadata('esx_garage', 'version', 0) or '1')
        if (tonumber(version:match('%d+')) or 1) >= 2 then
            MySQL.update.await('UPDATE `owned_vehicles` SET `stored` = 1, `parking` = NULL, `pound` = ? WHERE TRIM(`plate`) = ?', { 'los_santos', plate })
        else
            MySQL.update.await('UPDATE `owned_vehicles` SET `stored` = 2, `pound` = ? WHERE TRIM(`plate`) = ?', { 'LosSantos', plate })
        end
    end,
}

-- ---------------------------------------------------------------------------
-- Blendgranate: Item benutzen = werfen, in Blickrichtung
-- ---------------------------------------------------------------------------
Config.Flashbang = {
    item = 'flashbang',
    jobs = nil,                -- wie bei der Ramme
    model = 'w_ex_grenadesmoke',
    speed = 14.0,              -- Wurfgeschwindigkeit in m/s
    fuse = 2000,               -- ms bis zum Knall
    range = 14.0,              -- Meter, nur bei freier Sicht
    blind = 7.0,               -- Sekunden direkt daneben mit Blick darauf. Wer wegschaut, ist kürzer geblendet
}

-- ---------------------------------------------------------------------------
-- Tür-Kamera: Item vor einer Tür benutzen, zeigt den Raum dahinter
-- ---------------------------------------------------------------------------
Config.DoorCam = {
    item = 'door_camera',
    jobs = nil,
    distance = 1.6,
    maxTime = 45,              -- Sekunden
    turn = 75.0,               -- Grad nach links und rechts
}

-- ---------------------------------------------------------------------------
-- Blitzer: Item benutzen = in Blickrichtung aufstellen, Messungen und Abbau mit ox_target
-- ---------------------------------------------------------------------------
Config.SpeedCamera = {
    item = 'speed_camera',
    jobs = nil,                -- wie bei der Ramme
    model = { 'bzzz_police_prop_radar_c', 'prop_tv_cam_02' }, -- das erste, das es auf dem Server gibt. Das Radargerät kommt aus BzZz_Pdradar
    turn = 0.0,                -- Grad, falls das Modell in die falsche Richtung schaut. Gemessen wird immer in Blickrichtung des Beamten
    maxPerOfficer = 1,
    lifetime = 60,             -- Minuten, danach verschwindet er (ohne Item zurück)
    placeTime = 4000,          -- ms
    pickupTime = 3000,         -- ms
    range = 25.0,              -- Meter vor dem Gerät
    limit = 80,                -- Vorschlag beim Aufstellen in km/h
    minLimit = 30,
    maxLimit = 250,
    tolerance = 5,             -- km/h, die abgezogen werden
    cooldown = 45,             -- Sekunden, bis derselbe Blitzer dasselbe Fahrzeug wieder erfasst
    exempt = { 'ambulance' },  -- Beamte im Dienst werden nie geblitzt

    -- Ab so vielen km/h zu schnell (Toleranz schon abgezogen) gilt die Zeile. fine = Bußgeld, 0 = nur die Meldung im CAD.
    -- licence = true: Der Führerschein des Fahrers wird sofort gelöscht. Geht auch ingame: /policecreator -> Bußgelder
    fines = {
        { from = 1, fine = 60 },
        { from = 11, fine = 120 },
        { from = 21, fine = 260 },
        { from = 31, fine = 480 },
        { from = 41, fine = 900 },
        { from = 61, fine = 1800, licence = true },
    },
    licences = { 'drive', 'drive_bike', 'drive_truck', 'drive_bus' }, -- was dabei gelöscht wird. Mit 'dmv' auch die Theorieprüfung

    -- Das Geld geht an die Kasse des Jobs, der den Blitzer aufgestellt hat. Feste Blitzer ohne eigenen Job zahlen hierhin.
    society = 'police',

    -- Feste Blitzer. Euer Tablet hat schon eigene (Config.Traffic), hier keine an denselben Stellen eintragen.
    -- { name = 'Route 68', coords = vec4(0.0, 0.0, 0.0, 0.0), limit = 100, job = 'sahp' },   -- Position mit /polpos, w = Messrichtung
    fixed = {},

    -- Schreibt das Bußgeld als Rechnung (esx_billing, ic3d_billing) und gibt ihre Nummer zurück.
    -- Läuft auf dem Server, owner ist der Halter und kann offline sein.
    fine = function(owner, sender, society, label, amount)
        return MySQL.insert.await('INSERT INTO `billing` (`identifier`, `sender`, `target_type`, `target`, `label`, `amount`) VALUES (?, ?, ?, ?, ?, ?)',
            { owner, sender, 'society', 'society_' .. society, label, amount })
    end,
}
