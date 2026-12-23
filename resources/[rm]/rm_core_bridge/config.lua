--[[
    rm_core_bridge :: config.lua
    Alle Geldbetraege in CENT (Integer). 100 = $1.00
]]
Config = {}

Config.Debug = false

-- 'auto' erkennt vorp_core bzw. rsg-core, sonst 'standalone'
Config.Framework = 'auto'           -- 'auto' | 'standalone' | 'vorp' | 'rsg'

-- Nur VORP: Jobwechsel an rm_job_creator vorbei (vorp_admin, vorp_bossmanager, eigene Skripte mit setJob)
-- werden zurueckgesetzt und als security/framework_job_overridden protokolliert. Der Job-Creator bleibt so
-- die einzige Quelle; ox_inventory-Gruppen und VORP-Skripte sehen immer denselben Job. Greift nur, wenn
-- rm_job_creator den Job spiegelt (Config.MirrorFrameworkJob = true dort).
Config.Vorp = {
    RevertForeignJobChanges = true,
}

Config.AdminAce = 'rm.admin'

Config.Money = {
    MaxTransaction = 100000000,      -- $1.000.000 pro Einzelbuchung (Overflow-/Spoof-Schutz)
    Currencies = { 'cash', 'gold' },
}

-- Nur fuer Framework = standalone
Config.Standalone = {
    StartCash = 2500,               -- $25.00
    StartGold = 0,
    DefaultFirstname = 'Neuer',
    DefaultLastname = 'Siedler',
    AllowRenameOnce = true,         -- /ausweisname Vorname Nachname (einmalig)
    SavePositionIntervalSec = 120,
}

Config.Notify = {
    DefaultDuration = 5000,
    UseFrameworkNotify = false,     -- true = VORP/RSG-eigene Notifys statt RM-Western-Toasts
}

-- Stadtkassen (Treasury). Schluessel werden in Jobs/Steuern referenziert (z.B. 'treasury:valentine').
Config.Treasury = {
    StartBalance = 500000,          -- $5.000 je Kasse beim ersten Start
    Cities = {
        valentine   = 'Valentine',
        rhodes      = 'Rhodes',
        saint_denis = 'Saint Denis',
        blackwater  = 'Blackwater',
        strawberry  = 'Strawberry',
        annesburg   = 'Annesburg',
        armadillo   = 'Armadillo',
        tumbleweed  = 'Tumbleweed',
        van_horn    = 'Van Horn',
        state       = 'Staatskasse',
    },
}

-- Spielzeit (fuer Zeitfenster-Regeln). Optionaler Client-Sync (aus, wenn weathersync o.ae. genutzt wird).
Config.Time = {
    MinutesPerGameDay = 48,         -- RDR2-Standard: 1 Spieltag = 48 Echtminuten
    SyncClients = false,
}

-- Jahreszeiten: 'cycle' (automatisch), 'manual' (Admin /saison), 'external' (rm_seasons steuert)
Config.Season = {
    Mode = 'cycle',
    CycleRealDays = 7,
    Order = { 'spring', 'summer', 'autumn', 'winter' },
    Labels = { spring = 'Fruehling', summer = 'Sommer', autumn = 'Herbst', winter = 'Winter' },
}

-- Grobe Regionen (Bundesstaaten) als Boxen. Reihenfolge = Prioritaet. Richtwerte, ggf. anpassen.
Config.Regions = {
    { key = 'guarma',         label = 'Guarma',         bounds = { maxY = -4500 } },
    { key = 'new_austin',     label = 'New Austin',     bounds = { maxX = -2000, maxY = -1700 } },
    { key = 'ambarino',       label = 'Ambarino',       bounds = { minY = 900, maxX = 1700 } },
    { key = 'lemoyne',        label = 'Lemoyne',        bounds = { minX = 1000, maxY = 100 } },
    { key = 'new_hanover',    label = 'New Hanover',    bounds = { minX = -800, minY = 100 } },
    { key = 'west_elizabeth', label = 'West Elizabeth' }, -- Fallback
}

Config.Weather = {
    ApplyToClients = false,         -- true = Bridge setzt Wetter clientseitig (nicht mit weathersync kombinieren)
    ChangeIntervalMinutes = 20,
    KeepChance = 0.45,              -- Wahrscheinlichkeit, dass das Wetter beim Wechsel bleibt
    -- Basistemperaturen in Grad Celsius je Region/Saison
    BaseTemp = {
        ambarino       = { spring = 2,  summer = 12, autumn = 3,  winter = -10 },
        new_hanover    = { spring = 12, summer = 22, autumn = 12, winter = 2 },
        west_elizabeth = { spring = 11, summer = 21, autumn = 11, winter = 1 },
        lemoyne        = { spring = 18, summer = 29, autumn = 19, winter = 9 },
        new_austin     = { spring = 22, summer = 35, autumn = 21, winter = 10 },
        guarma         = { spring = 26, summer = 31, autumn = 27, winter = 24 },
    },
    DiurnalAmplitude = 6.0,         -- Tag/Nacht-Schwankung (+/-)
    TempModifier = {
        SUNNY = 2, HIGHPRESSURE = 3, CLOUDS = 0, OVERCAST = -1, OVERCASTDARK = -2, MISTY = -1, FOG = -1,
        DRIZZLE = -2, RAIN = -3, SHOWER = -3, THUNDER = -3, THUNDERSTORM = -4, HURRICANE = -5,
        SNOWLIGHT = -2, SNOW = -3, SLEET = -3, HAIL = -4, BLIZZARD = -8, GROUNDBLIZZARD = -6, WHITEOUT = -9,
        SANDSTORM = 1,
    },
    -- Gewichtete Wetterpools je Region; Saison-Overrides optional
    Pools = {
        default = { SUNNY = 4, CLOUDS = 3, OVERCAST = 2, DRIZZLE = 1, RAIN = 1, FOG = 1 },
        ambarino = {
            default = { SUNNY = 3, CLOUDS = 3, OVERCAST = 2, SNOWLIGHT = 1, FOG = 1 },
            winter = { SNOW = 3, SNOWLIGHT = 3, BLIZZARD = 1, OVERCAST = 2, SUNNY = 1 },
        },
        lemoyne = {
            default = { SUNNY = 3, CLOUDS = 2, MISTY = 2, FOG = 1, RAIN = 2, THUNDERSTORM = 1 },
            summer = { SUNNY = 3, HIGHPRESSURE = 2, THUNDERSTORM = 2, RAIN = 2, MISTY = 1 },
        },
        new_austin = {
            default = { SUNNY = 5, HIGHPRESSURE = 3, CLOUDS = 1, SANDSTORM = 1 },
        },
        guarma = { default = { SUNNY = 4, CLOUDS = 2, SHOWER = 2, THUNDERSTORM = 1 } },
        new_hanover = {
            winter = { OVERCAST = 3, SNOWLIGHT = 2, CLOUDS = 2, SUNNY = 1, SLEET = 1 },
        },
        west_elizabeth = {
            winter = { OVERCAST = 3, SNOWLIGHT = 1, CLOUDS = 2, SUNNY = 2, RAIN = 1 },
        },
    },
}

Config.Audit = {
    FlushIntervalMs = 5000,
    ConsoleSeverity = 2,            -- ab dieser Schwere zusaetzlich in die Server-Konsole
}

-- ox_inventory-Adapter (es gibt kein eigenes RM-Inventar)
Config.Inventory = {
    Resource = 'ox_inventory',
    StashPrefix = 'rm_',                -- alle RM-Lager tragen dieses Praefix
    BlockClientStashOpen = true,        -- rm_-Lager nur ueber OpenStash (Server prueft Abstand + Rechte)
    BlockedItems = { money = true, gold = true }, -- Waehrung nur ueber AddMoney/RemoveMoney
    MaxCount = 100000,                  -- Obergrenze je AddItem/RemoveItem-Aufruf
    DistanceTolerance = 1.5,            -- Netzwerk-Toleranz auf den Lager-Radius (m)
    DefaultStash = { Slots = 50, MaxWeight = 100000, Radius = 2.5 },
    PlayerSearch = {
        MaxDistance = 2.5,              -- Abstand Durchsuchender <-> Ziel (m)
        LawCapability = 'law.search',   -- Capability aus dem Job-Creator
        LawLevel = 2,                   -- Stufe 2 = Inventar durchsuchen
        InspectLevel = 1,               -- Stufe 1 = nur ansehen (Abtasten)
        AllowCanSteal = true,           -- ox-Raub (Haende hoch / bewusstlos) zulassen
    },
    AuditTransfers = true,              -- Uebergaben Spieler<->Spieler und rm_-Lager protokollieren
    OpenRate = { Limit = 6, WindowMs = 10000 },
}

-- Signierte Dokumente (Items mit HMAC-Siegel in den Metadaten)
-- Geheimnis: Convar `set rm_document_secret "<mind. 32 Zeichen>"` in der server.cfg (empfohlen).
-- Ohne Convar erzeugt die Bridge einmalig ein Geheimnis und speichert es in rm_kv (namespace 'bridge').
-- Installations-Selbsttest (/rmcheck, Konsole: rmcheck). Liest nur, aendert nichts.
Config.SelfCheck = {
    RunOnStart = true,                  -- einmal nach dem Start; meldet nur Warnungen und Fehler in der Konsole
    StartDelaySec = 90,                 -- Wartezeit, damit alle Module Migrationen und Seeds abschliessen
    SlowQueryMs = 250,                  -- Antwortzeit der Datenbank, ab der gewarnt wird
    ClockSkewSec = 120,                 -- erlaubte Abweichung Server-Uhr zu Datenbank-Uhr
    CooldownSec = 15,                   -- Mindestabstand zwischen zwei Laeufen je Admin im Spiel
    MaxLines = 500,                     -- Zeilen, die an die F8-Konsole eines Admins gehen
}

Config.Documents = {
    SecretConvar = 'rm_document_secret',
    MinSecretLength = 32,
    MaxDataFields = 16,                 -- Felder in doc.data (nur Skalare)
    CacheSeconds = 30,                  -- Status-Cache fuer Widerruf/Einloesung
}

-- Lebens-/Heil-Dienste und Einsatzmeldungen
Config.Services = {
    -- Client-Event des Frameworks fuer Wiederbelebung/Heilung (false = eigener Bridge-Fallback).
    -- VORP: vorp_core-Client-Events. RSG: Event deines Medic-Scripts eintragen (z.B. aus rsg-medic) - bitte pruefen.
    ReviveEvent = { vorp = 'vorp:resurrectPlayer', rsg = false, standalone = false },
    HealEvent   = { vorp = 'vorp:heal', rsg = false, standalone = false },
    DeadStateKeys = { 'isDead', 'IsDead', 'dead' }, -- State-Bag-Schluessel, die Frameworks fuer "tot" setzen
    ReviveHealth = 150,                 -- Lebenspunkte nach Bridge-Fallback-Wiederbelebung
    Dispatch = {
        DefaultDuration = 90000,        -- Blip-Dauer (ms)
        MaxDuration = 600000,
        DefaultSprite = 'blip_ambient_sheriff',
        MaxRecipients = 64,
    },
}
