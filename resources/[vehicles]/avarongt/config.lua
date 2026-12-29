Config = {}

Config.Model         = 'avarongt'   -- modelName aus vehicles.meta
Config.DisplayName   = 'Avaron GT'
Config.TrackDistance = 120.0        -- bis hier werden fremde Avarons animiert (m)

-- Tasten sind nur Vorgaben. Spieler belegen sie unter Einstellungen > Tastenbelegung > FiveM um.
Config.Keys = {
    mode = 'J',   -- Fahrmodus durchschalten
    aero = 'K',   -- Fluegel: Auto > High Downforce > DRS (flach) > Auto
}

-- ---------------------------------------------------------------------------
-- Fahrmodi. Alle Werte sind FAKTOREN auf die Basis aus data/handling.meta, damit
-- es nur eine Quelle fuer das Grund-Setup gibt.
-- wingKmh:     ab hier stellt der Fluegel automatisch an
-- airbrakeKmh: ab hier darf die Airbrake kommen
-- ---------------------------------------------------------------------------
Config.DefaultMode = 'street'
Config.ModeOrder   = { 'street', 'sport', 'track' }

Config.Modes = {
    street = {
        label = 'Street', wingKmh = 120.0, airbrakeKmh = 120.0, exhaustPops = false,
        handling = {
            fInitialDriveForce = 0.92, fDriveInertia = 0.88,
            fClutchChangeRateScaleUpShift = 0.75, fClutchChangeRateScaleDownShift = 0.75,
            fSteeringLock = 1.00, fTractionCurveMax = 0.98, fTractionCurveMin = 1.00,
            fLowSpeedTractionLossMult = 0.80, fAntiRollBarForce = 0.90, fBrakeForce = 0.95,
        },
    },
    sport = {
        label = 'Sport', wingKmh = 110.0, airbrakeKmh = 100.0, exhaustPops = true,
        handling = {}, -- Sport = Basis aus der handling.meta
    },
    track = {
        label = 'Track', wingKmh = 90.0, airbrakeKmh = 80.0, exhaustPops = true,
        handling = {
            fInitialDriveForce = 1.03, fDriveInertia = 1.10,
            fClutchChangeRateScaleUpShift = 1.25, fClutchChangeRateScaleDownShift = 1.25,
            fSteeringLock = 0.92, fTractionCurveMax = 1.04, fTractionCurveMin = 1.05,
            fLowSpeedTractionLossMult = 1.10, fAntiRollBarForce = 1.15, fBrakeForce = 1.08,
        },
    },
}

-- ---------------------------------------------------------------------------
-- Aktiver Heckfluegel
-- backend:
--   'prop'   Fluegelblatt ist ein eigenes Objekt (avarongt_wing.ydr) am Bone wing_aero.
--            Stufenlos, eigene Schwellen, Override moeglich. EMPFOHLEN.
--   'extra'  Drei Fluegelstellungen als Extras (ohne Zwischenstufen).
--   'native' Bones heissen spoiler/struts, GTA steuert selbst (T20-Prinzip).
--            Kein Override, keine eigene Schwelle, Skript macht dann nichts.
-- ---------------------------------------------------------------------------
Config.Aero = {
    backend   = 'prop',
    propModel = 'avarongt_wing',
    bones     = { 'wing_aero', 'misc_w' },      -- erster vorhandener gewinnt
    fallback  = vector3(0.0, -2.17, 0.47),      -- wenn kein Bone existiert (Fahrzeugursprung 0,55 m ueber Boden)

    -- Anstellwinkel in Grad: 0 = flach, positiv = Hinterkante hoch / Nase runter.
    -- Der erlaubte Bereich muss zum Limit im Blender-Skript passen (WING_MIN/WING_MAX).
    minAngle = 0.0,
    maxAngle = 55.0,
    states = {
        rest  = { angle = 6.0,  handling = {} },
        aero  = { angle = 15.0, handling = { fTractionCurveMax = 1.02, fTractionCurveMin = 1.02 } },
        high  = { angle = 24.0, handling = { fTractionCurveMax = 1.03, fTractionCurveMin = 1.03, fInitialDragCoeff = 1.06 } },
        flat  = { angle = 0.0,  handling = { fTractionCurveMax = 0.98, fTractionCurveMin = 0.98, fInitialDragCoeff = 0.93 } },
        brake = { angle = 55.0, handling = { fBrakeForce = 1.10, fTractionCurveMax = 1.03, fTractionCurveMin = 1.03 } },
    },
    rateDeploy     = 45.0,   -- Grad/s, normales Verstellen
    rateBrake      = 240.0,  -- Grad/s, Airbrake
    smoothing      = 9.0,    -- hoeher = direkter
    hysteresisKmh  = 15.0,   -- einfahren erst bei Schwelle minus diesem Wert
    brakeInput     = 0.65,   -- Bremspedal, ab dem die Airbrake kommt (0..1)
    brakeReleaseKmh = 50.0,
    brakeHoldMs    = 350,    -- Mindestdauer, verhindert Flattern

    -- Spoiler-Mods (Modtyp 0), bei denen das bewegliche Blatt montiert ist. -1 = Serie.
    activeSpoilerMods = { [-1] = true, [1] = true },
    extras = { rest = 2, aero = 3, high = 3, flat = 2, brake = 4 },
}

-- ---------------------------------------------------------------------------
-- Tacho (NUI) + optionales echtes Display im Armaturenbrett (DUI auf Textur)
-- ---------------------------------------------------------------------------
Config.Hud = {
    enabled     = true,
    passenger   = true,      -- Beifahrer sieht den Tacho auch
    intervalMs  = 50,
    redline     = 0.90,      -- Anteil der Maximaldrehzahl
    maxRpm      = 8000,      -- nur Anzeige
    -- Tankinhalt 0..100. Fuer eigene Spritsysteme hier anpassen,
    -- z.B. return Entity(veh).state.fuel or GetVehicleFuelLevel(veh)
    getFuel = function(veh) return GetVehicleFuelLevel(veh) end,

    -- Ersetzt die Textur <txn> aus <txd>. Wirkt lokal auf ALLE gestreamten Avarons,
    -- weil sich Fahrzeuge eines Modells ihre Texturen teilen.
    cockpit = { enabled = false, txd = 'avarongt', txn = 'avarongt_screen', width = 1024, height = 512 },
}

-- ---------------------------------------------------------------------------
-- Welcome Lights
-- Koordinaten relativ zum Fahrzeugursprung, Weg jeweils von innen nach aussen.
-- ---------------------------------------------------------------------------
Config.Welcome = {
    enabled       = true,
    onUnlock      = true,
    onEngineStart = true,
    distance      = 40.0,
    durationMs    = 1700,
    cooldownMs    = 6000,
    peak          = 1.6,     -- kurzes Aufblitzen, danach zurueck auf 1.0
    -- Optionale Emissive-Segmente als Extras (innen > aussen), leer = nur Aufdimmen + Lichtlauf
    segments      = { 10, 11, 12 },
    sweep = {
        { from = vector3(0.30, 2.28, -0.08), to = vector3(0.86, 1.98, 0.08),  color = { 200, 225, 255 } },
        { from = vector3(0.24, -2.36, 0.20), to = vector3(0.84, -2.08, 0.22), color = { 255, 20, 10 } },
    },
    range = 1.6, intensity = 5.0,
}

-- ---------------------------------------------------------------------------
-- Bruchlogik des Fluegels (Splitter, Tueren, Glas usw. bricht GTA ueber die Bones selbst)
-- ---------------------------------------------------------------------------
Config.Damage = {
    enabled        = true,
    wingBreakDelta = 65.0,   -- km/h Geschwindigkeitsverlust in einem Schlag
    wingBreakBody  = 350.0,  -- oder Karosserie unter diesem Wert
    debrisMs       = 20000,
}

Config.Text = {
    mode     = 'Fahrmodus: %s',
    aeroAuto = 'Heckflügel: Automatik',
    aeroHigh = 'Heckflügel: High Downforce',
    aeroFlat = 'Heckflügel: DRS offen',
    wingLost = 'Heckflügel abgerissen',
    notHere  = 'Das geht nur am Steuer eines Avaron GT.',
    menu     = 'Avaron GT',
    keyMode  = 'Avaron GT: Fahrmodus wechseln',
    keyAero  = 'Avaron GT: Heckflügel umschalten',
}

-- Namen im Tuning-Shop (Labels aus data/carcols.meta)
Config.Labels = {
    AVARONGT = Config.DisplayName,
    AVARON   = 'Avaron',
    AVGT_SPOIL_STR = 'Street Ducktail',        AVGT_SPOIL_TRK = 'Track Schwanenhals',
    AVGT_BUMF_STR  = 'Street Lippe',           AVGT_BUMF_TRK  = 'Track Splitter mit Canards',
    AVGT_BUMR_STR  = 'Street Diffusor',        AVGT_BUMR_TRK  = 'Track Diffusor',
    AVGT_SKIRT_STR = 'Street Schweller',       AVGT_SKIRT_TRK = 'Track Schweller mit Finne',
    AVGT_LIV_1 = 'Ohne Design', AVGT_LIV_2 = 'GT-Streifen', AVGT_LIV_3 = 'Startnummer 07', AVGT_LIV_4 = 'Carbon-Akzente',
}
