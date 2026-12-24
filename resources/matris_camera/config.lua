Config = {}

Config.Locale  = 'de'          -- 'de' oder 'en'
Config.Command = 'kamera'      -- öffnet das Einstellungsmenü

-- Standardtasten. Spieler ändern sie unter Einstellungen > Tastenbelegung > FiveM.
-- '' = nicht belegt. Die Ansicht wechselt mit der normalen GTA-Kamerataste (V).
Config.Keys = {
    shoulder  = 'H',
    freelook  = 'C',
    leanLeft  = '',            -- Q/E sind auf RP-Servern meist vergeben
    leanRight = '',
}

-- Startwerte für neue Spieler
Config.Defaults = {
    enabled     = true,
    onFoot      = true,
    shoulderAim = true,        -- aus: beim Zielen übernimmt die normale GTA-Kamera
    firstPerson = true,        -- aus: vierte Ansicht ist die normale GTA-Egoperspektive
    vehicle     = true,
    effects     = 'normal',    -- 'off' | 'soft' | 'normal' | 'strong'
    distance    = 1.0,         -- 0.7 - 1.4
    fov         = 0,           -- -10 bis +15 Grad
    sensitivity = 1.0,         -- Umsehen im Fahrzeug, 0.3 - 2.5
    headBob     = 0.4,         -- 0 - 1
    invertY     = false,       -- Umsehen mit der Maus im Fahrzeug
}

-- Vom Server erzwungene Werte. Spieler sehen sie im Menü, können sie aber nicht ändern.
-- Beispiel: Config.Locks = { shoulderAim = false, effects = 'soft' }
Config.Locks = {}

-- Erzwungene Egoperspektive
Config.ForceFirstPerson = {
    indoors = false,
    aiming  = false,
}

Config.OnFoot = {
    -- Abstand nach hinten, Versatz zur Schulter
    views = {
        { back = 1.35, side = 0.48 },
        { back = 2.10, side = 0.52 },
        { back = 3.30, side = 0.55 },
    },
    aim          = { back = 0.95, side = 0.50, fov = 42.0 },
    fov          = 52.0,
    sprintFov    = 4.0,
    indoorFactor = 0.8,
    follow       = 14.0,       -- höher = Kamera folgt straffer
    maxLag       = 0.35,       -- Meter
    reticle      = true,       -- eigener Zielpunkt beim Schulterzielen
    smallProp    = 0.9,        -- Props unter dieser Größe (m) schieben die Kamera nicht weg
}

Config.FirstPerson = {
    fov       = 62.0,
    forward   = 0.13,          -- Augen vor dem Kopfknochen
    up        = 0.09,
    nearClip  = 0.12,
    turnLag   = 20.0,          -- niedriger = schwerer Kopf
    turnRoll  = 1.8,           -- maximale Neigung beim Drehen (Grad)
    leanSide  = 0.24,          -- Meter
    leanRoll  = 8.0,           -- Grad
    bodyTurn  = 55.0,          -- ab diesem Winkel dreht sich der Körper mit
}

Config.Vehicle = {
    gaps      = { 2.7, 3.7, 5.2 },  -- Abstand hinter dem Heck je Ansicht
    fov       = 54.0,
    speedFov  = 11.0,
    topSpeed  = 60.0,               -- m/s, ab hier volle Geschwindigkeitswirkung
    pitch     = -6.0,
    drift     = 0.55,               -- wie stark die Kamera der Rutschrichtung folgt
    recenter  = 1.3,                -- Sekunden ohne Umsehen bis zur Rückkehr hinters Auto
    -- Klassen mit normaler GTA-Kamera: 15 Helikopter, 16 Flugzeuge, 21 Züge
    nativeClasses = { [15] = true, [16] = true, [21] = true },
}

Config.EffectLevels = { off = 0.0, soft = 0.5, normal = 1.0, strong = 1.6 }

-- Charakter je Fahrzeugklasse: engine = Motorvibration, body = Stöße und Fahrwerk
Config.ClassFeel = {
    default = { engine = 1.0, body = 1.0 },
    [1]  = { engine = 0.8, body = 0.9 },   -- Limousinen
    [2]  = { engine = 0.9, body = 1.1 },   -- SUV
    [4]  = { engine = 1.5, body = 1.1 },   -- Muscle
    [5]  = { engine = 1.4, body = 1.1 },   -- Sport-Klassiker
    [6]  = { engine = 1.1, body = 1.1 },   -- Sport
    [7]  = { engine = 1.2, body = 1.2 },   -- Super
    [8]  = { engine = 1.5, body = 0.9 },   -- Motorräder
    [9]  = { engine = 1.2, body = 0.8 },   -- Gelände
    [10] = { engine = 1.6, body = 0.7 },   -- Industrie
    [13] = { engine = 0.0, body = 0.6 },   -- Fahrräder
    [14] = { engine = 0.8, body = 0.7 },   -- Boote
    [20] = { engine = 1.6, body = 0.7 },   -- Nutzfahrzeuge
}

-- Rückstoß der Kamera beim Schulterzielen (verändert die Treffer nicht)
Config.Recoil = {
    GROUP_PISTOL  = 0.8,
    GROUP_SMG     = 0.5,
    GROUP_RIFLE   = 0.7,
    GROUP_MG      = 0.8,
    GROUP_SHOTGUN = 2.0,
    GROUP_SNIPER  = 2.2,
    GROUP_HEAVY   = 2.5,
}
