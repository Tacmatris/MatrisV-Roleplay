--[[
    rm_ballistics :: config.lua
    Geldbetraege in CENT. Koordinaten sind Richtwerte und muessen im Spiel geprueft werden.

    Riefenbild (Fingerabdruck einer Waffe) = HMAC(Geheimnis, Seriennummer). Geheimnis: Convar
    `set rm_ballistics_secret "<mind. 32 Zeichen>"`, sonst einmalig erzeugt und in rm_ballistics_kv gespeichert.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'               -- 'auto' = ox_target, wenn gestartet; true/false erzwingt
Config.InteractRadius = 2.0
Config.ConsentTimeoutMs = 20000
Config.SecretConvar = 'rm_ballistics_secret'

Config.Commands = {
    Traces = 'spuren',        -- Gesetz: Tatortspuren in der Naehe anzeigen
    Wipe = 'verwischen',      -- jeder: Spuren an der eigenen Position beseitigen
    Bullet = 'projektil',     -- Arzt/Gesetz: Projektil aus einem Verletzten bergen
    File = 'feilen',          -- Seriennummer der Waffe in der Hand wegfeilen
}

-- Nur Feuerwaffen hinterlassen Huelsen/Projektile mit Riefenbild (Boegen, Wurfwaffen, Nahkampf nicht)
Config.Firearms = {
    Prefixes = { 'WEAPON_REVOLVER_', 'WEAPON_PISTOL_', 'WEAPON_REPEATER_', 'WEAPON_RIFLE_', 'WEAPON_SNIPERRIFLE_', 'WEAPON_SHOTGUN_' },
}

-- Tatortspuren (Huelsen)
Config.Scene = {
    MergeRadius = 15.0,       -- gleiche Waffe in 15 m und 90 s = eine Spur (Anzahl steigt)
    MergeSeconds = 90,
    ExpireMinutes = 120,      -- danach verweht (Regen, Passanten)
    MaxActive = 500,          -- Obergrenze gleichzeitiger Spuren auf dem Server (aelteste fallen weg)
    MaxCount = 60,            -- Huelsen je Spur (nur Anzeige)
    ShotRate = { limit = 30, window = 10000 }, -- Schutz gegen Event-Flut je Spieler
}

Config.Traces = {
    Radius = 30.0,
    ShowSeconds = 90,
    CooldownSeconds = 30,
    Caps = { 'ballistics.analyze', 'ballistics.register', 'law.search' }, -- eine davon genuegt (im Dienst)
    MarkerColor = { r = 184, g = 146, b = 74, a = 180 },
}

Config.Collect = {
    Radius = 2.0,
    Seconds = 5,
    Bag = 'kit_evidence_bag',
    CasingItem = 'evidence_casing',
    BulletItem = 'evidence_bullet',
}

Config.Wipe = { Radius = 4.0, Seconds = 8, CooldownSeconds = 120 }

-- Projektile im Koerper (aus weaponDamageEvent; Ereignis bitte im Spiel pruefen)
Config.Bullet = {
    ExpireMinutes = 45,
    MaxPerVictim = 3,
    Radius = 2.5,
    Seconds = 8,
    Caps = { 'medical.treat', 'medical.autopsy', 'ballistics.analyze' },
}

Config.File = { Item = 'kit_file', Seconds = 10, RemovedSerial = 'ENTFERNT' }

Config.Registry = {
    Fee = 500,                -- $5 Eintragungsgebuehr, zahlt der Halter (an die Stadtkasse)
    DocumentItem = 'document_weapon_registration',
    NearbyRadius = 3.0,       -- Halter muss so nah am Beamten stehen
    StolenCooldownSeconds = 60,
}

Config.Lab = {
    AnalyzeSeconds = 12,
    CompareSeconds = 8,
    TestFireSeconds = 6,
    MaxMatches = 20,          -- Treffer-Liste beim Testschuss
}

-- Waffenregister & Labor (bei den Dienststellen von rm_law; Richtwerte)
Config.Offices = {
    valentine = { label = 'Waffenregister & Labor Valentine', city = 'valentine', coords = vector3(-279.10, 807.10, 119.38) },
    saint_denis = { label = 'Waffenregister & Labor Saint Denis', city = 'saint_denis', coords = vector3(2510.60, -1310.40, 48.95) },
}

Config.Blips = { office = false }       -- Dienststellen haben bereits Blips (rm_law)

Config.Scenarios = {
    collect = 'WORLD_HUMAN_CROUCH_INSPECT',
    lab = 'WORLD_HUMAN_WRITE_NOTEBOOK',
    file = 'WORLD_HUMAN_CROUCH_INSPECT',
}
