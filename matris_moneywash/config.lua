--[[
    ================================================================
      matris_moneywash – Konfiguration
    ================================================================
    WICHTIG:
      * Diese Datei wird an ALLE Clients ausgeliefert (shared_script).
        Trage hier NIEMALS Webhook-URLs oder Geheimnisse ein –
        Webhooks gehören in server/logs.lua.
      * Alle Werte, die für Berechnungen genutzt werden (Beträge,
        Chancen, Zeiten), werden ausschließlich serverseitig ausgewertet.
        Ein manipulierter Client kann sie nicht verändern.
      * Die Koordinaten sind BEISPIELE. Passt sie an eure MLOs an.
]]

Config = {}

-- Debug-Ausgaben (F8 / Serverkonsole) und sichtbare Target-Zonen
Config.Debug = false

-- ================================================================
--  Framework / Inventar / Target
-- ================================================================
-- 'auto' | 'esx' | 'qb' | 'qbox'
Config.Framework = 'auto'
-- 'auto' | 'ox' (ox_inventory) | 'qb' (qb-inventory / ps / lj) | 'esx' (ESX-Standardinventar, ohne Metadata)
Config.Inventory = 'auto'
-- 'auto' | 'ox' (ox_target) | 'qb' (qb-target)
Config.Target = 'auto'

-- ================================================================
--  Persistenz (Maschinen-Timer, Ruf, Business-Warteschlangen, Informanten)
-- ================================================================
Config.Persistence = {
    mode = 'oxmysql',               -- 'oxmysql' oder 'json'
    jsonFile = 'moneywash_data.json', -- Datei im Ressourcenordner (nur bei mode = 'json')
    autosaveSeconds = 60,           -- Sicherheits-Autosave (Änderungen werden zusätzlich sofort gespeichert)
}

-- ================================================================
--  Schwarzgeld
-- ================================================================
-- mode:
--   'auto'        -> ESX: Account 'black_money' | QB/QBox: Item 'markedbills' (Metadata worth)
--   'account'     -> ESX-Account (accountName)
--   'item'        -> Zählbares Item (1 Stück = 1 $), z. B. ox_inventory 'black_money'
--   'markedbills' -> QB-Style Item mit Metadata-Wert (worthKey)
Config.DirtyMoney = {
    mode = 'auto',
    accountName = 'black_money',
    itemName = 'black_money',
    markedBillsItem = 'markedbills',
    worthKey = 'worth',
}

-- Sauberes Geld wird als Bargeld (cash / money) ausgezahlt
Config.CleanMoneyAccount = { esx = 'money', qb = 'cash' }

-- ================================================================
--  Items (alle müssen im Inventar registriert sein -> siehe README.md)
-- ================================================================
Config.Items = {
    prepared   = 'mw_prepared_bills',  -- sortiertes, vorbereitetes Schwarzgeld (Metadata: value)
    wet        = 'mw_wet_cash',        -- nasses Geld aus der Waschmaschine (Metadata: value)
    crate      = 'mw_cash_crate',      -- schwere Geldbündel-Kiste (Metadata: value, washedAt)
    bundle     = 'mw_clean_bundle',    -- ausgepacktes, gebündeltes Bargeld (Metadata: value, smellUntil)
    scraps     = 'mw_paper_scraps',    -- beschädigte Scheine / Papierschnipsel (Metadata: value)
    dyed       = 'mw_dyed_cash',       -- durch Farbpatrone markiertes Geld (Metadata: value)
    receipt    = 'mw_receipt',         -- Fake-Quittung / Rechnung (Metadata)
    detergent  = 'mw_detergent',       -- Waschmittel
    repairkit  = 'mw_repairkit',       -- Reparaturset für Maschinen
    lockpick   = 'lockpick',           -- Dietrich zum Aufbrechen fremder Maschinen
    solvent    = 'mw_solvent',         -- Lösungsmittel (Chemiker)
    evidence   = 'mw_evidence_cash',   -- beschlagnahmtes Geld (Beweismittel, Metadata: value)
}

-- ================================================================
--  Polizei
-- ================================================================
Config.PoliceJobs = { 'police', 'sheriff', 'fib' }
Config.PoliceRequireDuty = true  -- nur Beamte im Dienst zählen / dürfen Razzien durchführen
Config.MinPolice = 2             -- globale Mindestanzahl (pro Standort überschreibbar)

-- ================================================================
--  Sicherheit / Anti-Exploit
-- ================================================================
Config.Security = {
    actionCooldownMs = 1500,     -- Mindestabstand zwischen zwei Aktionen pro Spieler
    spamWindowSeconds = 10,      -- Zeitfenster für Spam-Erkennung
    spamMaxCalls = 15,           -- maximale Server-Aufrufe im Zeitfenster
    kickOnSpam = false,          -- bei Spam direkt kicken (sonst nur Log + Sperre)
    spamBlockSeconds = 30,       -- temporäre Aktionssperre nach Spam
    interactDistance = 3.0,      -- serverseitiger Distanz-Check (Meter) an Maschinen
    sessionTimeoutSeconds = 180, -- maximale Dauer zwischen Start und Abschluss einer Aktion
    minTimeFactor = 0.85,        -- Abschluss frühestens nach (Progressdauer * Faktor)
}

-- ================================================================
--  Ruf-System (Reputation)
-- ================================================================
Config.Reputation = {
    perAmount = 2500,       -- +1 Ruf pro 2.500 $ erfolgreich gewaschenem Geld
    maxPerWash = 25,        -- maximal pro Ladung
    lossDyePack = 10,       -- Verlust, wenn eine Farbpatrone explodiert
    lossSeized = 15,        -- Verlust, wenn die Polizei deine Maschine beschlagnahmt
    gainTheft = 3,          -- Gewinn für erfolgreichen Maschinen-Raub
    command = 'waschruf',   -- /waschruf zeigt den eigenen Ruf
}

-- ================================================================
--  Arbeitsschritte (Skillchecks, Dauer, Animationen)
--  difficulty: 'easy' | 'medium' | 'hard' oder {areaSize = 40, speedMultiplier = 1.2}
-- ================================================================
Config.Steps = {
    sort = {
        label = 'Sortiere und glätte Schwarzgeld...',
        duration = 12000,
        skill = { 'easy', 'easy', 'medium' },
        anim = { dict = 'anim@amb@business@coc@coc_unpack_cut_left@', clip = 'coke_cut_v5_coccutter', flag = 49 },
    },
    load = {
        label = 'Lege Geld in die Waschmaschine...',
        duration = 8000,
        skill = { 'easy', 'medium' },
        anim = { dict = 'mp_common', clip = 'givetake1_a', flag = 49 },
    },
    collect = {
        label = 'Entnehme nasses Geld...',
        duration = 6000,
        skill = nil,
        anim = { dict = 'mp_common', clip = 'givetake1_b', flag = 49 },
    },
    dry = {
        label = 'Trockne und bündle Geld...',
        duration = 15000,
        skill = { 'easy', 'medium', 'medium' },
        anim = { dict = 'anim@amb@business@coc@coc_unpack_cut_left@', clip = 'coke_cut_v1_coccutter', flag = 49 },
    },
    unpack = {
        label = 'Packe Geldbündel-Kiste aus...',
        duration = 10000,
        skill = { 'easy' },
        anim = { dict = 'anim@heists@money_grab@duffel', clip = 'loop', flag = 1 },
    },
    refill = {
        label = 'Fülle Waschmittel nach...',
        duration = 4000,
        skill = nil,
        anim = { dict = 'mp_common', clip = 'givetake1_a', flag = 49 },
    },
    repair = {
        label = 'Repariere Maschine...',
        duration = 12000,
        skill = { 'medium', 'medium' },
        anim = { dict = 'mini@repair', clip = 'fixing_a_ped', flag = 1 },
    },
    lockpick = {
        label = 'Breche Maschine auf...',
        duration = 7000,
        skill = { 'medium', 'hard', 'hard', { areaSize = 30, speedMultiplier = 1.4 } },
        anim = { dict = 'mp_arresting', clip = 'a_uncuff', flag = 49 },
    },
    seize = {
        label = 'Beschlagnahme Maschineninhalt...',
        duration = 8000,
        skill = nil,
        anim = { dict = 'amb@prop_human_bum_bin@idle_b', clip = 'idle_d', flag = 1 },
    },
    deposit = {
        label = 'Rechne Kasse ab...',
        duration = 10000,
        skill = { 'easy', 'medium' },
        anim = { dict = 'mp_common', clip = 'givetake1_a', flag = 49 },
    },
    bizcollect = {
        label = 'Entnehme Einnahmen...',
        duration = 6000,
        skill = nil,
        anim = { dict = 'mp_common', clip = 'givetake1_b', flag = 49 },
    },
    chemist = {
        label = 'Behandle Scheine mit Lösungsmittel...',
        duration = 15000,
        skill = { 'medium', 'medium', 'hard' },
        anim = { dict = 'anim@amb@business@meth@meth_monitoring_cooking@cooking@', clip = 'chemical_pour_short_cooker', flag = 1 },
    },
    craft = {
        label = 'Mische Lösungsmittel...',
        duration = 10000,
        skill = { 'easy', 'medium' },
        anim = { dict = 'anim@amb@business@meth@meth_monitoring_cooking@cooking@', clip = 'chemical_pour_short_cooker', flag = 1 },
    },
}

-- Animation, wenn ein Spieler eine Geldkiste trägt
Config.CarryCrate = {
    enabled = true,
    prop = 'prop_cs_cardbox_01',
    anim = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },
    bone = 28422,
    offset = vector3(0.0, -0.03, -0.05),
    rotation = vector3(5.0, 0.0, 0.0),
    disableSprint = true,
}

-- ================================================================
--  Ausschuss & Risiko
-- ================================================================
Config.Damage = {
    baseMinPct = 0,        -- Grundverlust pro Schritt (zufällig zwischen min und max)
    baseMaxPct = 2,
    perFailPct = 6,        -- zusätzlicher Verlust pro fehlgeschlagenem Skillcheck
    overloadPct = 10,      -- maximaler Zusatzverlust bei Überladung (linear bis maxLoad)
    wearPct = 8,           -- maximaler Zusatzverlust bei stark abgenutzter Maschine
    maxPct = 45,           -- Obergrenze pro Schritt
}

Config.DyePack = {
    baseChance = 5,            -- % Grundchance, sobald safeLoad überschritten wird
    overloadChance = 35,       -- zusätzliche % bei voller Überladung (maxLoad)
    perFailChance = 4,         -- zusätzliche % pro fehlgeschlagenem Skillcheck
    debuffSeconds = 600,       -- Farbspuren-Debuff (Bewegung / sichtbar bei Kontrollen)
}

-- ================================================================
--  Maschinen-Wartung
-- ================================================================
Config.Maintenance = {
    startDurability = 100,
    startDetergent = 3,        -- Ladungen Waschmittel beim ersten Start
    detergentPerItem = 5,      -- Ladungen pro Waschmittel-Item
    wearPerLoad = { 4, 9 },    -- Abnutzung pro Ladung (min, max)
    wearPerLockpick = 15,      -- Schaden durch Aufbrechen
    brokenBelow = 1,           -- Maschine gilt unter diesem Wert als defekt
}

-- ================================================================
--  Raub fremder Maschinen (Lockpick)
-- ================================================================
Config.Theft = {
    minPolice = 1,            -- Mindestanzahl Polizei, damit Maschinen aufgebrochen werden können
    earlyLossPct = 25,        -- Verlust, wenn ein noch laufender Waschgang aufgebrochen wird
    breakChance = 60,         -- % Chance, dass der Dietrich bei einem Fehlschlag bricht
    notifyOwner = true,       -- Besitzer bekommt eine Warnung
    policeAlertChance = 35,   -- % Chance auf Polizeimeldung beim Aufbrechen
}

-- ================================================================
--  Polizei-Razzia
-- ================================================================
Config.Raid = {
    giveEvidence = true,      -- Beamter erhält das Geld als Beweismittel-Item
    rewardPct = 0,            -- optional: % des Inhalts als Prämie in Bar an den Beamten
}

-- ================================================================
--  Tarnung im öffentlichen Waschsalon
-- ================================================================
Config.Clothes = {
    -- Diese Items gelten als "echte Kleidung" für die Tarnung
    items = { 'mw_dirty_laundry', 'tshirt', 'jeans', 'hoodie' },
    amount = 1,               -- benötigte Anzahl
    returnAfterWash = true,   -- Kleidung kommt nach dem Waschgang zurück
}

-- ================================================================
--  Polizei-Alarm, Stromausfall & Dispatch
-- ================================================================
Config.Dispatch = {
    system = 'builtin',             -- 'builtin' oder 'custom' (siehe Config.CustomDispatch)
    acceptKey = 'Y',                -- Taste zum Annehmen eines Wäsche-Einsatzes (builtin)
    acceptCommand = 'waescheeinsatz',
    alertSeconds = 90,              -- wie lange der Einsatz annehmbar / Blip sichtbar ist
    vagueRadius = 250.0,            -- Ungenauigkeit beim Stromverbrauch-Hinweis
    exactRadius = 60.0,             -- Ungenauigkeit bei Passanten-Meldungen
    blipSprite = 500,
    blipColour = 1,
    customAcceptDelay = 45,         -- bei 'custom': nach X Sek. gilt der Einsatz als "angenommen" (Informanten)
}

-- Optionaler Hook für externe Dispatch-Systeme (wird serverseitig aufgerufen).
-- data = { coords = vector3, title = string, message = string, code = string, location = string }
Config.CustomDispatch = function(data)
    -- Beispiel ps-dispatch / cd_dispatch hier einbauen.
    -- Wird nur genutzt, wenn Config.Dispatch.system = 'custom'.
end

Config.PowerSurge = {
    enabled = true,
    threshold = 50000,        -- ab diesem Betrag pro Ladung flackert das Licht
    flickerRadius = 120.0,
    flickerSeconds = 4,
    dispatchChance = 80,      -- % Chance für den vagen Dispatch-Hinweis
}

-- ================================================================
--  Markiertes / frisches Bargeld
-- ================================================================
Config.FreshMoney = {
    smellMinutes = 15,        -- "feucht / riecht nach Waschmittel"
}

-- ================================================================
--  Auspacken der Geldbündel-Kiste (Transportrisiko)
-- ================================================================
Config.Unpack = {
    quietRadius = 25.0,       -- kein anderer Spieler darf in diesem Radius sein
    vanQuietRadius = 4.0,     -- im eigenen Geldtransporter reicht ein kleiner Radius
    minDistanceFromLaundry = 150.0, -- nicht direkt am Waschort auspacken
    bundlesPerCrate = 4,      -- in wie viele Bündel eine Kiste aufgeteilt wird
}

-- ================================================================
--  Chemiker / Fälscher
-- ================================================================
Config.Chemist = {
    enabled = true,
    jobs = nil,               -- nil = jeder | z. B. { chemist = 0, ['lost'] = 2 } (Job oder Gang -> Mindestrang)
    scrapsRestorePct = 45,    -- % des Wertes, der aus Papierschnipseln gerettet wird
    dyeRestorePct = 75,       -- % des Wertes, der aus Farbpatronen-Geld gerettet wird
    failLossPct = 30,         -- zusätzlicher Verlust je fehlgeschlagenem Skillcheck (vom geretteten Betrag)
    recipe = {                -- Rezept für 1x Lösungsmittel
        { item = 'acetone', amount = 1 },
        { item = 'bleach', amount = 1 },
    },
    benches = {
        { coords = vector3(1391.84, 3605.95, 38.94), heading = 200.0, size = vector3(1.6, 0.8, 1.2), prop = 'v_ret_ml_tablea' },
    },
}

-- ================================================================
--  Informanten-Netzwerk (korrupter Beamter)
-- ================================================================
Config.Informant = {
    enabled = true,
    ped = { model = 's_m_y_cop_01', coords = vector4(-1101.25, -1636.85, 4.62, 300.0), scenario = 'WORLD_HUMAN_SMOKING' },
    price = 7500,             -- Schmiergeld (Bargeld)
    durationHours = 24,       -- Dauer der Vorwarnung
    onlyInvolved = false,     -- true = nur Spieler mit Maschine am betroffenen Standort werden gewarnt
    sender = 'Unbekannte Nummer',
}

-- Optionaler Handy-Hook (serverseitig). Standard: ox_lib Benachrichtigung im SMS-Stil.
-- Beispiel lb-phone:  exports['lb-phone']:SendMessage(...)  /  qb-phone: TriggerEvent('qb-phone:server:sendNewMailToOffline', ...)
Config.SendPhoneMessage = function(src, sender, message)
    TriggerClientEvent('matris_moneywash:client:phoneMessage', src, sender, message)
end

-- ================================================================
--  Gepanzerter Geldtransporter
-- ================================================================
Config.ArmoredVan = {
    enabled = true,
    minReputation = 150,
    model = 'stockade',
    price = 15000,            -- Mietgebühr (Bargeld)
    cooldownMinutes = 60,
    despawnMinutes = 30,
    platePrefix = 'MW',
    -- Wer darf? nil = jeder mit genug Ruf | sonst Job/Gang -> Mindestrang
    allowed = nil,
    dealer = {
        ped = { model = 's_m_m_security_01', coords = vector4(-31.72, -1112.03, 26.42, 160.0), scenario = 'WORLD_HUMAN_CLIPBOARD' },
        spawn = vector4(-25.44, -1104.35, 26.42, 160.0),
    },
}

-- Schlüsselübergabe (clientseitig aufgerufen, nachdem der Transporter gespawnt ist)
Config.GiveVehicleKeys = function(vehicle, plate)
    if GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerEvent('vehiclekeys:client:SetOwner', plate)
    elseif GetResourceState('wasabi_carlock') == 'started' then
        exports.wasabi_carlock:GiveKey(plate)
    end
    -- qbx_vehiclekeys vergibt Schlüssel serverseitig (siehe server/main.lua)
end

-- ================================================================
--  Geldwäsche-Standorte
-- ================================================================
--[[
    Felder je Standort:
      id          eindeutige ID (NIEMALS nachträglich ändern, sonst gehen persistierte Timer verloren)
      label       Anzeigename
      area        Gebietsname für den vagen Dispatch ("Verdächtiger Stromverbrauch im Bereich X")
      public      true = öffentlicher Waschsalon (Kleidungs-Tarnung, Passanten-Verdacht)
      minPolice   überschreibt Config.MinPolice
      minLoad / safeLoad / maxLoad   Mindestbetrag / sichere Ladung / harte Obergrenze pro Ladung
      washMinutes { min, max } Echtzeit-Timer – skaliert mit dem Betrag
      suspicion   { base, noClothes, perSafeLoad } Alarmchance in %
      requirements { jobs = { job/gang = minGrade }, item = 'name', removeItem = false, minReputation = 0 }
      washers / dryers / tables  { coords, heading, size, prop }
      peds        optionale Deko-NPCs { model, coords (vector4), scenario }
]]
Config.Locations = {
    {
        id = 'spin_clean',
        label = 'Spin & Clean Waschsalon',
        area = 'Vespucci Canals',
        public = true,
        minPolice = 2,
        minLoad = 1000,
        safeLoad = 15000,
        maxLoad = 30000,
        washMinutes = { 10, 20 },
        suspicion = { base = 5, noClothes = 30, perSafeLoad = 10 },
        requirements = nil,
        washers = {
            { coords = vector3(-1182.55, -1569.10, 4.30), heading = 35.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_02' },
            { coords = vector3(-1181.45, -1570.70, 4.30), heading = 35.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_02' },
            { coords = vector3(-1180.35, -1572.30, 4.30), heading = 35.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_02' },
        },
        dryers = {
            { coords = vector3(-1185.05, -1571.00, 4.30), heading = 215.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_03' },
        },
        tables = {
            { coords = vector3(-1183.30, -1573.40, 4.30), heading = 125.0, size = vector3(1.6, 0.8, 1.0), prop = 'prop_table_03' },
        },
        peds = {
            { model = 'a_f_m_downtown_01', coords = vector4(-1186.20, -1568.40, 3.30, 120.0), scenario = 'WORLD_HUMAN_STAND_MOBILE' },
        },
    },
    {
        id = 'backroom_strawberry',
        label = 'Hinterzimmer Strawberry',
        area = 'Strawberry',
        public = false,
        minPolice = 3,
        minLoad = 5000,
        safeLoad = 40000,
        maxLoad = 80000,
        washMinutes = { 15, 30 },
        suspicion = { base = 0, noClothes = 0, perSafeLoad = 5 },
        requirements = { item = 'mw_laundry_keycard', removeItem = false, minReputation = 25 },
        washers = {
            { coords = vector3(98.12, -1309.44, 29.29), heading = 120.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_02' },
            { coords = vector3(97.12, -1307.84, 29.29), heading = 120.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_02' },
        },
        dryers = {
            { coords = vector3(95.42, -1305.12, 29.29), heading = 120.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_03' },
        },
        tables = {
            { coords = vector3(100.92, -1306.84, 29.29), heading = 30.0, size = vector3(1.6, 0.8, 1.0), prop = 'prop_table_03' },
        },
        peds = nil,
    },
    {
        id = 'gang_cellar',
        label = 'Keller der Familie',
        area = 'Grove Street',
        public = false,
        minPolice = 3,
        minLoad = 10000,
        safeLoad = 75000,
        maxLoad = 150000,
        washMinutes = { 20, 30 },
        suspicion = { base = 0, noClothes = 0, perSafeLoad = 5 },
        requirements = { jobs = { ['families'] = 0, ['ballas'] = 2 }, minReputation = 100 },
        washers = {
            { coords = vector3(-12.36, -1430.44, 31.10), heading = 0.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_02' },
        },
        dryers = {
            { coords = vector3(-14.36, -1430.44, 31.10), heading = 0.0, size = vector3(0.9, 0.9, 1.2), prop = 'prop_washer_03' },
        },
        tables = {
            { coords = vector3(-16.66, -1432.04, 31.10), heading = 90.0, size = vector3(1.6, 0.8, 1.0), prop = 'prop_table_03' },
        },
        peds = nil,
    },
}

-- ================================================================
--  Business-Geldwäsche (Kassen)
-- ================================================================
--[[
    requireDuty: nur Mitarbeiter im Dienst dürfen die Kasse nutzen (QB/QBox; ESX ohne Duty = immer erlaubt)
    payoutMode:
      'society' -> sauberes Geld landet nach Ablauf automatisch auf dem Firmenkonto
      'cash'    -> Mitarbeiter holt das Geld an der Kasse als Geldbündel-Kiste ab
    receipts: Vorlagen für Fake-Rechnungen (Alibi). Der Betrag wird auf mehrere Belege verteilt.
]]
Config.Businesses = {
    {
        id = 'vanilla_unicorn',
        label = 'Vanilla Unicorn',
        area = 'Strawberry',
        jobs = { ['unicorn'] = 0 },
        requireDuty = true,
        minPolice = 2,
        coords = vector3(129.25, -1284.85, 29.27),
        heading = 300.0,
        size = vector3(0.8, 0.8, 1.0),
        prop = nil,
        minAmount = 2500,
        maxAmount = 50000,
        dailyLimit = 150000,
        feePct = 15,
        processMinutes = 30,
        payoutMode = 'society',
        maxReceipts = 5,
        receipts = {
            'VIP-Flaschenpaket',
            'Private Lounge (3 Std.)',
            'Champagner Magnum',
            'Junggesellenabschied Komplettpaket',
            'Tischreservierung Premium',
        },
        invoicePrefix = 'VU',
    },
    {
        id = 'bennys',
        label = "Benny's Original Motor Works",
        area = 'Strawberry',
        jobs = { ['mechanic'] = 2 },
        requireDuty = true,
        minPolice = 2,
        coords = vector3(-196.21, -1314.35, 31.09),
        heading = 90.0,
        size = vector3(0.8, 0.8, 1.0),
        prop = nil,
        minAmount = 2500,
        maxAmount = 40000,
        dailyLimit = 120000,
        feePct = 12,
        processMinutes = 25,
        payoutMode = 'cash',
        maxReceipts = 4,
        receipts = {
            'Motor-Tuning Stufe 3',
            'Komplettlackierung Sonderfarbe',
            'Fahrwerksumbau Lowrider',
            'Turbo-Kit inkl. Einbau',
        },
        invoicePrefix = 'BN',
    },
    {
        id = 'diamond_casino',
        label = 'Diamond Casino & Resort',
        area = 'Vinewood',
        jobs = { ['casino'] = 1 },
        requireDuty = false,
        minPolice = 3,
        coords = vector3(1117.18, 219.78, -49.44),
        heading = 90.0,
        size = vector3(0.8, 0.8, 1.0),
        prop = nil,
        minAmount = 5000,
        maxAmount = 100000,
        dailyLimit = 300000,
        feePct = 18,
        processMinutes = 40,
        payoutMode = 'society',
        maxReceipts = 6,
        receipts = {
            'Chip-Auszahlung High-Roller-Tisch',
            'Penthouse-Suite (2 Nächte)',
            'Jackpot-Auszahlung Slot #27',
            'VIP-Mitgliedschaft Platin',
        },
        invoicePrefix = 'DC',
    },
}
