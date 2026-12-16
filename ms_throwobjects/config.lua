--[[
    ============================================================================
    prop_throw – config.lua (Shared: wird von Client UND Server geladen)
    ============================================================================
    Alle Werte für Wurfweite, Wind, Glasbruch und Schaden sind hier einstellbar.

    WICHTIGE EINHEITEN
      Geschwindigkeit ........ Meter pro Sekunde (m/s)
      Schaden ................ HP auf der GTA-Skala (Spieler-Ped: 200 = voll, 100 = tot)
      airDrag ................ 1/s – Geschwindigkeit wird mit exp(-airDrag * dt) multipliziert
                               0.02 = praktisch kein Luftwiderstand, 3.0 = bremst brutal
      angularVelocity ........ rad/s in LOKALEN Achsen des Props:
                               x = Überschlag (end-over-end), y = Rollen, z = Drehung um die Hochachse
]]

Config = {}

-- ============================================================================
-- 1) ALLGEMEIN
-- ============================================================================
Config.Debug = false                  -- true = Konsolen-Ausgaben + Offset-Tuning-Befehl
Config.DebugOffsetCommand = 'propoffset' -- /propoffset x y z rx ry rz  (nur bei Debug, während ein Prop gehalten wird)

-- 'auto'      = ox_target nutzen, wenn die Resource läuft, sonst Raycast
-- 'ox_target' = ox_target erzwingen (Fallback auf Raycast, falls nicht gestartet)
-- 'raycast'   = Standalone-Modus (Blick-Raycast + Taste)
Config.InteractionMode = 'auto'

-- ============================================================================
-- 2) TEXTE (Deutsch)
-- ============================================================================
Config.Text = {
    pickupLabel  = 'Aufheben',                  -- Label im ox_target-Menü
    pickupHint   = '[%s] %s aufheben',          -- 3D-Text im Raycast-Modus (Taste, Propname)
    help         = '%s Werfen (halten = mehr Kraft)~n~%s Zielen / Flugbahn~n~%s Fallen lassen~n~%s Ablegen',
    taken        = 'Jemand anderes hat dieses Objekt bereits.',
    gone         = 'Dieses Objekt ist nicht mehr da.',
    tooFar       = 'Du bist zu weit entfernt.',
    failed       = 'Aufheben fehlgeschlagen.',
    cannot       = 'Das kannst du gerade nicht aufheben.',
}

-- ============================================================================
-- 3) INTERAKTION
-- ============================================================================
-- Modus A: ox_target
Config.OxTarget = {
    name     = 'propthrow_pickup',
    icon     = 'fa-solid fa-hand',
    distance = 2.0,                   -- Interaktionsdistanz in Metern
}

-- Modus B: Raycast / nächstes Objekt (alles ressourcenschonend: Scan nur alle 300 ms)
Config.Raycast = {
    scanInterval    = 300,            -- ms zwischen zwei Scans im Ruhezustand
    maxDistance     = 2.6,            -- Länge des Blick-Strahls ab Kopf
    radius          = 0.22,           -- Dicke der Capsule (größer = leichter anzuvisieren)
    interactDistance = 2.2,           -- maximale Entfernung Spieler <-> Prop
    nearestFallback = true,           -- zusätzlich: nächstes erlaubtes Prop in Blickrichtung suchen
    nearestRadius   = 1.9,            -- Suchradius des Fallbacks (3D-Abstand ab Ped-Mitte, Bodenprops liegen ~1 m tiefer)
    textScale       = 0.34,
    textZOffset     = 0.22,           -- Höhe des 3D-Texts über dem Prop
}

-- Tastenbelegung (control = GTA-Input-ID, token = Hilfetext-Token, label = Anzeige im 3D-Text)
Config.Keys = {
    pickup  = { control = 38, token = '~INPUT_PICKUP~',    label = 'E' },  -- E       (Raycast-Modus)
    throw   = { control = 24, token = '~INPUT_ATTACK~',    label = 'LMB' },-- Linksklick: aufladen & loslassen = werfen
    aim     = { control = 25, token = '~INPUT_AIM~',       label = 'RMB' },-- Rechtsklick: Flugbahn/Ziel-Hilfe
    drop    = { control = 47, token = '~INPUT_DETONATE~',  label = 'G' },  -- G: fallen lassen
    putaway = { control = 73, token = '~INPUT_VEH_DUCK~',  label = 'X' },  -- X: Aufladen abbrechen / vorsichtig ablegen
}

-- Aufheben
Config.Pickup = {
    maxDistance      = 2.6,           -- maximale Distanz beim Start UND nach der Bück-Animation
    turnMs           = 450,           -- Zeit, in der sich der Spieler zum Objekt dreht
    claimTimeoutMs   = 3000,          -- Warten auf die Server-Freigabe
    controlTimeoutMs = 1500,          -- Warten auf Netzwerk-Kontrolle (NetworkRequestControlOfEntity)
    lowThreshold     = -0.55,         -- Prop-Z minus Ped-Z; darunter = Bodenhöhe (Bück-Anim), darüber = Tischhöhe
}

-- Tragen
Config.Hold = {
    bone         = 57005,             -- SKEL_R_Hand
    forceUnarmed = true,              -- Waffe wird beim Tragen weggesteckt
}

-- ============================================================================
-- 4) ANIMATIONEN
--    Hinweis: Existiert ein Dict nicht, wird die Animation automatisch übersprungen
--    (DoesAnimDictExist), das Script läuft trotzdem weiter.
-- ============================================================================
Config.Anim = {
    -- Bücken (Prop auf dem Boden)
    pickupLow  = { dict = 'pickup_object', clip = 'pickup_low',  duration = 1200, grabAt = 650, flag = 0 },
    -- Greifen auf Tisch-/Hüfthöhe
    pickupHigh = { dict = 'mp_common',     clip = 'givetake1_a', duration = 1000, grabAt = 450, flag = 48 },
    -- Vorsichtig ablegen (Taste X)
    putdown    = { dict = 'pickup_object', clip = 'putdown_low', duration = 1000, releaseAt = 550, flag = 0 },
    -- Halte-Loop (Oberkörper, Laufen/Sprinten bleibt möglich: Flag 49 = Loop + UpperBody + Movement)
    hold       = { dict = 'amb@code_human_wander_texting@male@base', clip = 'static', flag = 49 },
    -- Wurf: der erste vorhandene Eintrag wird verwendet. releaseAt = ms bis zum Loslassen des Props
    throw = {
        { dict = 'weapons@projectile@',          clip = 'throw_m_fb_stand', duration = 900,  releaseAt = 330, flag = 48 },
        { dict = 'anim@heists@narcotics@trash',  clip = 'throw_b',          duration = 1100, releaseAt = 450, flag = 48 },
    },
    throwFallbackReleaseMs = 150,     -- falls KEINE Wurf-Animation verfügbar ist
}

-- ============================================================================
-- 5) WURF & FLUG
-- ============================================================================
Config.Throw = {
    chargeTimeMs     = 800,           -- Zeit von minPower bis maxPower bei gehaltener Wurftaste
    minPower         = 0.40,          -- 40 % = Antippen
    maxPower         = 1.00,
    inheritVelocity  = 0.50,          -- Anteil der Ped-Geschwindigkeit, der auf das Prop übertragen wird
    turnToCamera     = true,          -- Ped dreht sich vor dem Wurf in Kamerarichtung
    cooldownMs       = 400,           -- Sperre nach einem Wurf (Aufheben/Werfen)
    ignoreThrowerMs  = 250,           -- so lange wird der Werfer weder getroffen noch kollidiert er mit dem Prop
    maxFlightMs      = 5000,          -- Flug-Tracker endet spätestens nach 5 s
    restSpeed        = 0.35,          -- unter dieser Geschwindigkeit gilt das Prop als „in Ruhe“
    restHoldMs       = 450,           -- so lange muss es unter restSpeed bleiben
}

Config.Flight = {
    -- Shape-Test-Flags: 1 Welt, 2 Fahrzeuge, 4+8 Peds, 16 Objekte
    shapeFlags       = 1 + 2 + 4 + 8 + 16,
    collisionGraceMs = 120,           -- direkt nach dem Abwurf wird HasEntityCollidedWithAnything ignoriert
    minImpactSpeed   = 1.5,           -- unter diesem Tempo zählt Kontakt nicht als „Aufprall“
}

Config.Physics = {
    gravity = 9.81,                   -- für Flugbahn-Vorschau & Ziel-Hilfe
}

-- ECHTE PHYSIK
-- Props mit GTA-Physik werden komplett von der Spiel-Engine bewegt (rollen, kippen, prallen ab).
-- Manche GTA-Modelle haben aber KEINE Physik (bleiben sonst in der Luft stehen). Für diese übernimmt
-- ab dem ersten Frame eine eigene Rigid-Body-Simulation: Schwerkraft, Abprallen, Reibung, Rollen
-- (Flaschen/Dosen/Bälle rollen Hänge hinunter), Umkippen auf die nächstliegende Seite.
-- Es wird NICHTS teleportiert oder „gerade hingestellt“.
Config.Body = {
    stillSpeed      = 0.08,           -- darunter gilt ein Prop als bewegungslos (m/s)
    stillMs         = 150,            -- bewegungslos + nichts darunter = Physik arbeitet nicht -> Simulation
    supportMargin   = 0.10,           -- Toleranz (m) unter der Unterkante beim Suchen nach Untergrund
    watchMs         = 6000,           -- Nachkontrolle nach Wurf/Ablegen
    maxSimMs        = 60000,          -- Sicherheitslimit einer Simulation (rollt sehr lange Hänge hinunter)
    restMs          = 350,            -- so lange ruhig = Simulation endet
    -- Reibung je Form (automatisch aus der Bounding-Box erkannt: Kugel, Zylinder, Kiste)
    rollFriction    = { sphere = 0.08, cylinder = 0.10 },  -- Rollwiderstand (μ) – klein = rollt weiter
    slideFriction   = 0.55,           -- Gleitreibung (μ) für Kisten und Zylinder-Längsrichtung
    staticSlope     = { sphere = 0.02, cylinder = 0.03, box = 0.45 }, -- bis zu dieser Steigung (tan) bleibt es liegen
    restitution     = { sphere = 0.45, cylinder = 0.30, box = 0.15 }, -- Standard-Rückprall (Prop-Feld bounce hat Vorrang)
    tipSpeed        = 6.0,
    maxRollSpeed    = 14.0,           -- Höchsttempo beim Rollen/Rutschen am Boden (m/s)
    dropTumble      = 2.5,            -- zufällige Drehung beim Fallenlassen (rad/s) – Flaschen kippen um            -- wie schnell Kisten/Flaschen auf eine Seite kippen (1/s)
}

-- ZERBRECHEN
Config.Break = {
    -- Glas-Erkennung für Props, die NICHT in Config.Props stehen: Oberflächen-Material des Modells.
    -- Material-Hashes (aus dem GTA-MaterialHash-Enum). Mit Config.Debug = true wird das Material
    -- jedes aufgehobenen Props in der F8-Konsole ausgegeben – fehlende Hashes hier ergänzen.
    glassMaterials = {
        937503243,    -- GLASS_SHOOT_THROUGH
        244521486,    -- GLASS_BULLETPROOF
        1500272081,   -- GLASS_OPAQUE
        -1619794068,  -- PERSPEX
    },
    glassSpeed  = 5.0,                -- Bruch-Tempo für automatisch erkannte Glas-Props
    -- Zerbrechliche GTA-Objekte (Fragment-Objekte: Kisten, Stühle, Schilder, ...) brechen über die Engine.
    fragSpeed   = 8.0,                -- ab diesem Aufpralltempo wird zusätzlich aktiv gebrochen
}
-- Wind (greift nur bei Props mit windFactor > 0)
Config.Wind = {
    enabled      = true,
    strength     = 0.8,               -- Gesamtstärke (Beschleunigung = Windspeed * strength * windFactor)
    minWindSpeed = 0.9,               -- Mindestwind, damit leichte Props auch bei Windstille leicht driften
    maxWindSpeed = 12.0,
}

-- Zielen (Rechtsklick)
Config.Aim = {
    enabled         = true,
    maxAimDistance  = 70.0,           -- Reichweite des Ziel-Strahls
    assist          = true,           -- Ballistik-Ziel-Hilfe (nur Props mit wenig Luftwiderstand)
    assistStrength  = 0.85,           -- 0 = aus, 1 = exakte Ballistik zum Zielpunkt
    previewPower    = 0.75,           -- angezeigte Kraft, solange nicht aufgeladen wird
    previewSteps    = 46,
    previewStepTime = 0.07,           -- Sekunden pro Simulationsschritt
    previewRayEvery = 3,              -- Kollisionsprüfung der Vorschau alle N Schritte
    moveRate        = 0.85,           -- Lauftempo beim Zielen
    lineColor       = { 255, 255, 255, 150 },
    hitColor        = { 255, 90, 60, 200 },
}

-- ============================================================================
-- 6) SCHADEN (Treffer auf Spieler / NPCs)
-- ============================================================================
Config.Damage = {
    enabled          = true,
    pvp              = true,          -- false = Spieler können nicht verletzt werden (NPCs weiterhin)
    allowSelfHit     = false,         -- Werfer kann sich nach den ersten 250 ms selbst treffen
    minImpactSpeed   = 6.0,           -- Standard-Mindesttempo für Schaden (pro Prop/Kategorie überschreibbar)
    maxImpactSpeed   = 32.0,          -- ab hier gilt volle Schadensobergrenze
    headMultiplier   = 1.25,
    headRadius       = 0.20,          -- Abstand Aufprallpunkt <-> Kopfknochen für „Kopftreffer“
    ragdollMomentum  = 30.0,          -- Masse * Tempo ab dem das Ziel stolpert/ragdollt
    ragdollMs        = 1800,
    headRagdollMs    = 2600,
    killThreshold    = 100,           -- GTA-Peds: Gesundheit <= 100 = tot (Spieler-Skala)
    painId           = 6,             -- PlayPain-ID (Schmerz-Laut)
}

-- Sounds (PlaySoundFromCoord). false = deaktiviert. Audio-Namen bei Bedarf austauschen.
Config.Sounds = {
    pedHit = { name = 'Drill_Pin_Break', set = 'DLC_HEIST_FLEECA_SOUNDSET', range = 25.0 }, -- dumpfer Aufprall am Körper
}

-- ============================================================================
-- 7) GLASBRUCH
-- ============================================================================
Config.Glass = {
    breakSpeedThreshold = 5.0,        -- Standard-Mindesttempo für Zersplittern (pro Prop überschreibbar)
    syncRadius          = 150.0,      -- Spieler in diesem Radius sehen/hören den Bruch (Server-Sync)
    sound = { name = 'Glass_Smash', set = '', range = 40.0 },
    particles = {                     -- jeder Eintrag wird am Aufprallpunkt abgespielt
        { asset = 'scr_jewelheist', name = 'scr_jewel_cab_smash', scale = 0.55 },
    },
    shards = {
        enabled    = true,
        -- nicht vorhandene Modelle werden automatisch übersprungen (IsModelInCdimage)
        models     = { 'ng_proc_brkbottle02a', 'ng_proc_brkbottle02b', 'ng_proc_brkbottle02c' },
        countMin   = 2,
        countMax   = 3,
        spread     = 0.35,            -- Streuung in Metern
        lifetimeMs = 18000,           -- 15–20 s, danach automatisches Cleanup
        maxTotal   = 40,              -- harte Obergrenze gleichzeitiger Scherben pro Client
    },
}

-- ============================================================================
-- 8) WELT-PROPS & AUFRÄUMEN
-- ============================================================================
-- Statische/ClientLokale Welt-Props (nicht vernetzt) werden beim Aufheben für alle ausgeblendet
-- und durch ein vernetztes Prop in der Hand ersetzt.
Config.WorldProps = {
    hideRadius     = 0.45,            -- Radius des Modell-Ausblendens
    dedupeRadius   = 0.15,            -- zwei Aufheb-Versuche in diesem Radius = dasselbe Prop (klein halten:
                                      -- sonst gelten gleiche Props daneben, z. B. Flaschen im Regal, als vergeben)
    respawnSeconds = 1800,            -- Original erscheint nach 30 min wieder (0 = nie)
}

Config.Cleanup = {
    droppedLifetimeSeconds = 900,     -- vom Script erzeugte, liegen gelassene Props werden nach 15 min gelöscht (0 = nie)
    deleteOnDisconnect     = true,    -- gehaltenes (selbst erzeugtes) Prop beim Verlassen des Spielers löschen
}

-- Server-Plausibilitätsprüfungen (Anti-Cheat)
Config.Server = {
    maxPickupDistance = 8.0,
    maxHitDistance    = 95.0,         -- max. Abstand Werfer <-> getroffenes Ziel
    maxBreakDistance  = 130.0,        -- max. Abstand Werfer <-> gemeldeter Glasbruch
    claimCooldownMs   = 150,
    hitCooldownMs     = 100,
}

-- ============================================================================
-- 9) KATEGORIE-VORGABEN (Default-Werte, die jedes Prop individuell überschreiben kann)
-- ============================================================================
Config.Categories = {
    -- Steine, Ziegel, schweres Werkzeug: weit, wuchtig, kaum Luftwiderstand
    heavy = {
        capsuleRadius = 0.10,
        minHitSpeed   = 6.0,
    },
    -- Glas: weit & präzise, zersplittert ab Schwellwert
    glass = {
        capsuleRadius = 0.07,
        minHitSpeed   = 6.0,
    },
    -- Papier/Becher/Zigaretten: starker Luftwiderstand, Wind, Trudeln, sanftes Landen
    light_paper = {
        capsuleRadius = 0.06,
        minHitSpeed   = 999.0,        -- verursacht nie Schaden
        flutter       = { amp = 2.6, freq = 8.5, wobbleMs = 140 }, -- seitliches Flattern (m/s², Hz-ähnlich, Taktung)
        liftFactor    = 0.55,         -- Anteil der Schwerkraft, der durch Auftrieb aufgehoben wird (0..1)
        maxFallSpeed  = 2.4,          -- maximale Fallgeschwindigkeit (m/s) -> sanftes Segeln
    },
    -- Dosen, Schuhe, Bälle, Elektronik: mittel, Bälle springen
    medium = {
        capsuleRadius = 0.08,
        minHitSpeed   = 5.0,
    },
    -- Alle Props, die NICHT in Config.Props stehen (siehe Config.AnyProp)
    generic = {
        capsuleRadius = 0.10,
        minHitSpeed   = 6.0,
    },
}

-- ============================================================================
-- 9b) BELIEBIGE PROPS
--     Ist das aktiv, kann JEDES Objekt der Welt aufgehoben und geworfen werden – nicht nur die
--     Props aus Config.Props. Masse, Wurfweite, Schaden und Hand-Position werden automatisch aus
--     der Größe des Modells (Bounding-Box) berechnet. Einträge in Config.Props haben immer Vorrang.
-- ============================================================================
Config.AnyProp = {
    enabled     = true,
    label       = 'Objekt',           -- Anzeigename für nicht konfigurierte Props
    minSize     = 0.03,               -- Kantenlängen werden auf diesen Bereich begrenzt (m)
    maxSize     = 2.2,                -- größte Kantenlänge – größere Objekte (Laternen, Container, ...) sind ausgeschlossen
    ignoreDoors = true,               -- im Door-System registrierte Türen nie aufheben
    density     = 220.0,              -- kg/m³ – Masse = Volumen der Bounding-Box * density
    minMass     = 0.05,
    maxMass     = 30.0,
    speedBase   = 24.0,               -- Wurftempo = speedBase - Masse * speedPerKg (begrenzt auf min/maxSpeed)
    speedPerKg  = 0.6,
    minSpeed    = 6.0,
    maxSpeed    = 26.0,
    damagePerKg = 3.0,                -- max. Schaden = Masse * damagePerKg (begrenzt auf maxDamage)
    maxDamage   = 30,
    -- Modelle, die NIE aufgehoben werden dürfen (Modellnamen)
    blacklist   = {
        'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm',
        'prop_gas_pump_1a', 'prop_gas_pump_1b', 'prop_gas_pump_1c', 'prop_gas_pump_1d',
        'prop_gas_pump_old2', 'prop_gas_pump_old3', 'prop_vintage_pump',
    },
}

-- ============================================================================
-- 10) DIE 36 PROPS
--     pos/rot = Offset an der rechten Hand (Bone 57005). Die Werte sind sorgfältig geschätzt;
--     per Config.Debug + /propoffset lassen sie sich im Spiel live feinjustieren.
-- ============================================================================
Config.Props = {
    -- ------------------------------------------------------------------ HEAVY
    {   -- 1
        model = 'ng_proc_brick_01a', label = 'Ziegelstein', category = 'heavy',
        mass = 2.3, throwSpeed = 25.0, upwardLift = 0.16, airDrag = 0.02, windFactor = 0.0,
        angularVelocity = vector3(4.0, 2.0, 1.0),
        damage = { min = 18, max = 30 }, breakable = false,
        pos = vector3(0.11, 0.01, -0.03), rot = vector3(10.0, 0.0, 90.0),
    },
    {   -- 1
        model = 'prop_barbell_01', label = 'Hantel', category = 'heavy',
        mass = 2.3, throwSpeed = 25.0, upwardLift = 0.16, airDrag = 0.02, windFactor = 0.0,
        angularVelocity = vector3(4.0, 2.0, 1.0),
        damage = { min = 18, max = 30 }, breakable = false,
        pos = vector3(0.11, 0.01, -0.03), rot = vector3(10.0, 0.0, 90.0),
    },
    {   -- 2
        model = 'prop_rock_4_cl_2', label = 'Kleiner Stein', category = 'heavy',
        mass = 3.5, throwSpeed = 24.0, upwardLift = 0.17, airDrag = 0.02, windFactor = 0.0,
        angularVelocity = vector3(3.0, 3.0, 2.0),
        damage = { min = 20, max = 30 }, breakable = false,
        pos = vector3(0.10, 0.02, -0.04), rot = vector3(0.0, 0.0, 0.0),
    },
    {   -- 3
        model = 'prop_cs_hammer', label = 'Hammer', category = 'heavy',
        mass = 1.1, throwSpeed = 26.0, upwardLift = 0.15, airDrag = 0.03, windFactor = 0.0,
        angularVelocity = vector3(9.0, 0.0, 0.0),
        damage = { min = 18, max = 28 }, breakable = false,
        pos = vector3(0.10, 0.03, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 4
        model = 'prop_cs_wrench', label = 'Schraubenschlüssel', category = 'heavy',
        mass = 0.9, throwSpeed = 26.0, upwardLift = 0.15, airDrag = 0.03, windFactor = 0.0,
        angularVelocity = vector3(10.0, 0.0, 0.0),
        damage = { min = 16, max = 26 }, breakable = false,
        pos = vector3(0.10, 0.03, -0.02), rot = vector3(-90.0, 0.0, 10.0),
    },
    {   -- 5
        model = 'prop_cs_trowel', label = 'Maurerkelle', category = 'heavy',
        mass = 0.5, throwSpeed = 26.0, upwardLift = 0.14, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(8.0, 0.0, 3.0),
        damage = { min = 14, max = 24 }, breakable = false,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 6
        model = 'prop_cs_screw_drvr', label = 'Schraubenzieher', category = 'heavy',
        mass = 0.3, throwSpeed = 27.0, upwardLift = 0.14, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(7.0, 6.0, 0.0),
        damage = { min = 10, max = 18 }, breakable = false,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 7
        model = 'prop_bar_stool_01', label = 'Bar Hocker', category = 'heavy',
        mass = 0.3, throwSpeed = 27.0, upwardLift = 0.14, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(7.0, 6.0, 0.0),
        damage = { min = 10, max = 18 }, breakable = false,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 8
        model = 'prop_till_01', label = 'Kasse', category = 'heavy',
        mass = 0.3, throwSpeed = 27.0, upwardLift = 0.14, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(7.0, 6.0, 0.0),
        damage = { min = 10, max = 18 }, breakable = false,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    -- ------------------------------------------------------------------ GLASS
    {   -- 7
        model = 'prop_amb_beer_bottle', label = 'Bierflasche', category = 'glass',
        mass = 0.55, throwSpeed = 28.0, upwardLift = 0.15, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(11.0, 0.0, 2.0),
        damage = { min = 15, max = 22 }, breakable = true, breakSpeedThreshold = 4.5,
        pos = vector3(0.09, 0.02, -0.02), rot = vector3(-90.0, 0.0, 20.0),
    },
    {   -- 8
        model = 'prop_beer_bot_01', label = 'Braune Bierflasche', category = 'glass',
        mass = 0.55, throwSpeed = 28.0, upwardLift = 0.15, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(11.0, 0.0, 2.0),
        damage = { min = 15, max = 22 }, breakable = true, breakSpeedThreshold = 4.5,
        pos = vector3(0.09, 0.02, -0.02), rot = vector3(-90.0, 0.0, 20.0),
    },
    {   -- 9
        model = 'prop_wine_bot_01', label = 'Weinflasche', category = 'glass',
        mass = 1.2, throwSpeed = 26.0, upwardLift = 0.16, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(9.0, 0.0, 1.0),
        damage = { min = 18, max = 25 }, breakable = true, breakSpeedThreshold = 5.0,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 20.0),
    },
    {   -- 10
        model = 'prop_rum_bottle', label = 'Rumflasche', category = 'glass',
        mass = 1.1, throwSpeed = 26.0, upwardLift = 0.16, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(9.0, 0.0, 1.0),
        damage = { min = 18, max = 25 }, breakable = true, breakSpeedThreshold = 5.0,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 20.0),
    },
    {   -- 11
        model = 'prop_vodka_bottle', label = 'Wodkaflasche', category = 'glass',
        mass = 1.0, throwSpeed = 27.0, upwardLift = 0.16, airDrag = 0.05, windFactor = 0.0,
        angularVelocity = vector3(10.0, 0.0, 1.0),
        damage = { min = 18, max = 25 }, breakable = true, breakSpeedThreshold = 5.0,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 20.0),
    },
    {   -- 12
        model = 'prop_cs_ashtray', label = 'Glas-Aschenbecher', category = 'glass',
        mass = 0.8, throwSpeed = 22.0, upwardLift = 0.18, airDrag = 0.12, windFactor = 0.0,
        angularVelocity = vector3(3.0, 6.0, 5.0),
        damage = { min = 14, max = 20 }, breakable = true, breakSpeedThreshold = 6.0,
        pos = vector3(0.09, 0.03, -0.03), rot = vector3(0.0, 0.0, 0.0),
    },

    -- ------------------------------------------------------------------ LIGHT_PAPER
    {   -- 13
        model = 'prop_cs_newspaper', label = 'Zeitung', category = 'light_paper',
        mass = 0.15, throwSpeed = 10.0, upwardLift = 0.22, airDrag = 2.2, windFactor = 1.4,
        angularVelocity = vector3(2.5, 1.0, 3.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.12, 0.03, -0.03), rot = vector3(0.0, 0.0, 90.0),
    },
    {   -- 14
        model = 'ng_proc_litter_01a', label = 'Loses Papierblatt', category = 'light_paper',
        mass = 0.02, throwSpeed = 8.0, upwardLift = 0.25, airDrag = 3.0, windFactor = 1.8,
        angularVelocity = vector3(3.0, 2.0, 4.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.10, 0.03, -0.02), rot = vector3(0.0, 0.0, 90.0),
    },
    {   -- 15
        model = 'ng_proc_litter_02a', label = 'Zeitungsseite', category = 'light_paper',
        mass = 0.03, throwSpeed = 8.0, upwardLift = 0.25, airDrag = 3.1, windFactor = 1.9,
        angularVelocity = vector3(3.0, 2.0, 4.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.10, 0.03, -0.02), rot = vector3(0.0, 0.0, 90.0),
    },
    {   -- 16
        model = 'ng_proc_litter_03a', label = 'Zerknülltes Papier', category = 'light_paper',
        mass = 0.03, throwSpeed = 11.0, upwardLift = 0.20, airDrag = 1.8, windFactor = 0.9,
        angularVelocity = vector3(4.0, 3.0, 2.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.09, 0.02, -0.03), rot = vector3(0.0, 0.0, 0.0),
    },
    {   -- 17
        model = 'prop_cs_rolled_paper', label = 'Gerolltes Papier', category = 'light_paper',
        mass = 0.06, throwSpeed = 11.5, upwardLift = 0.20, airDrag = 1.6, windFactor = 0.8,
        angularVelocity = vector3(6.0, 0.0, 2.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.10, 0.03, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 18
        model = 'prop_plastic_cup_02', label = 'Plastikbecher', category = 'light_paper',
        mass = 0.02, throwSpeed = 9.5, upwardLift = 0.22, airDrag = 2.4, windFactor = 1.3,
        angularVelocity = vector3(3.0, 1.0, 1.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.10, 0.02, -0.03), rot = vector3(0.0, 0.0, 0.0),
    },
    {   -- 19
        model = 'prop_cs_paper_cup', label = 'Pappbecher', category = 'light_paper',
        mass = 0.02, throwSpeed = 9.5, upwardLift = 0.22, airDrag = 2.3, windFactor = 1.2,
        angularVelocity = vector3(3.0, 1.0, 1.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.10, 0.02, -0.03), rot = vector3(0.0, 0.0, 0.0),
    },
    {   -- 20
        model = 'p_ing_coffeecup_01', label = 'Kaffeebecher', category = 'light_paper',
        mass = 0.05, throwSpeed = 10.0, upwardLift = 0.21, airDrag = 2.0, windFactor = 1.0,
        angularVelocity = vector3(2.5, 1.0, 1.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.10, 0.02, -0.03), rot = vector3(0.0, 0.0, 0.0),
    },
    {   -- 21
        model = 'prop_cs_ciggy_01', label = 'Zigarette', category = 'light_paper',
        mass = 0.01, throwSpeed = 7.0, upwardLift = 0.25, airDrag = 3.4, windFactor = 2.0,
        angularVelocity = vector3(5.0, 3.0, 2.0),
        damage = { min = 0, max = 0 }, breakable = false,
        flutter = { amp = 1.8, freq = 10.0, wobbleMs = 120 },
        pos = vector3(0.09, 0.02, -0.01), rot = vector3(0.0, 0.0, 90.0),
    },
    {   -- 22
        model = 'p_cs_cigar_01', label = 'Zigarre', category = 'light_paper',
        mass = 0.03, throwSpeed = 8.0, upwardLift = 0.24, airDrag = 3.0, windFactor = 1.1,
        angularVelocity = vector3(6.0, 2.0, 1.0),
        damage = { min = 0, max = 0 }, breakable = false,
        flutter = { amp = 1.4, freq = 9.0, wobbleMs = 140 },
        pos = vector3(0.09, 0.02, -0.01), rot = vector3(0.0, 0.0, 90.0),
    },
    {   -- 23
        model = 'v_ret_ml_cigs', label = 'Zigarettenschachtel', category = 'light_paper',
        mass = 0.03, throwSpeed = 10.5, upwardLift = 0.21, airDrag = 2.1, windFactor = 0.9,
        angularVelocity = vector3(4.0, 2.0, 3.0),
        damage = { min = 0, max = 0 }, breakable = false,
        pos = vector3(0.10, 0.03, -0.03), rot = vector3(0.0, 0.0, 90.0),
    },

    -- ------------------------------------------------------------------ MEDIUM
    {   -- 24
        model = 'prop_ld_flow_bottle', label = 'Plastik-Wasserflasche', category = 'medium',
        mass = 0.5, throwSpeed = 21.0, upwardLift = 0.17, airDrag = 0.25, windFactor = 0.05,
        angularVelocity = vector3(7.0, 0.0, 1.0),
        damage = { min = 1, max = 3 }, breakable = false, bounce = 0.30,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 20.0),
    },
    {   -- 25
        model = 'ng_proc_sodacan_01a', label = 'Getränkedose', category = 'medium',
        mass = 0.35, throwSpeed = 22.0, upwardLift = 0.17, airDrag = 0.20, windFactor = 0.05,
        angularVelocity = vector3(8.0, 0.0, 1.0),
        damage = { min = 2, max = 4 }, breakable = false, bounce = 0.30,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 26
        model = 'ng_proc_sodacan_01b', label = 'Cola-Dose', category = 'medium',
        mass = 0.35, throwSpeed = 22.0, upwardLift = 0.17, airDrag = 0.20, windFactor = 0.05,
        angularVelocity = vector3(8.0, 0.0, 1.0),
        damage = { min = 2, max = 4 }, breakable = false, bounce = 0.30,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 27
        model = 'prop_ld_can_01', label = 'Konservendose', category = 'medium',
        mass = 0.45, throwSpeed = 22.0, upwardLift = 0.16, airDrag = 0.15, windFactor = 0.0,
        angularVelocity = vector3(7.0, 0.0, 1.0),
        damage = { min = 4, max = 6 }, breakable = false, bounce = 0.25,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 28
        model = 'prop_cs_bottle_opener', label = 'Flaschenöffner', category = 'medium',
        mass = 0.08, throwSpeed = 21.0, upwardLift = 0.17, airDrag = 0.30, windFactor = 0.0,
        angularVelocity = vector3(9.0, 3.0, 0.0),
        damage = { min = 2, max = 4 }, breakable = false, bounce = 0.20,
        pos = vector3(0.09, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 29
        model = 'prop_cs_burger_01', label = 'Burger', category = 'medium',
        mass = 0.25, throwSpeed = 14.0, upwardLift = 0.20, airDrag = 0.80, windFactor = 0.10,
        angularVelocity = vector3(3.0, 1.0, 1.0),
        damage = { min = 0, max = 0 }, breakable = false, bounce = 0.0,
        pos = vector3(0.10, 0.03, -0.03), rot = vector3(0.0, 0.0, 0.0),
    },
    {   -- 30
        model = 'prop_ld_shoe_01', label = 'Linker Schuh', category = 'medium',
        mass = 0.6, throwSpeed = 19.0, upwardLift = 0.18, airDrag = 0.25, windFactor = 0.0,
        angularVelocity = vector3(6.0, 2.0, 3.0),
        damage = { min = 2, max = 4 }, breakable = false, bounce = 0.20,
        pos = vector3(0.10, 0.03, -0.02), rot = vector3(-80.0, 0.0, 0.0),
    },
    {   -- 31
        model = 'prop_ld_shoe_02', label = 'Rechter Schuh', category = 'medium',
        mass = 0.6, throwSpeed = 19.0, upwardLift = 0.18, airDrag = 0.25, windFactor = 0.0,
        angularVelocity = vector3(6.0, 2.0, 3.0),
        damage = { min = 2, max = 4 }, breakable = false, bounce = 0.20,
        pos = vector3(0.10, 0.03, -0.02), rot = vector3(-80.0, 0.0, 0.0),
    },
    {   -- 32
        model = 'prop_cs_remote_01', label = 'TV-Fernbedienung', category = 'medium',
        mass = 0.15, throwSpeed = 20.0, upwardLift = 0.17, airDrag = 0.30, windFactor = 0.0,
        angularVelocity = vector3(8.0, 2.0, 0.0),
        damage = { min = 2, max = 4 }, breakable = false, bounce = 0.25,
        pos = vector3(0.09, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 33
        model = 'prop_cs_walkie_talkie', label = 'Walkie-Talkie', category = 'medium',
        mass = 0.4, throwSpeed = 21.0, upwardLift = 0.16, airDrag = 0.20, windFactor = 0.0,
        angularVelocity = vector3(7.0, 1.0, 0.0),
        damage = { min = 4, max = 6 }, breakable = false, bounce = 0.20,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 34
        model = 'prop_cs_spray_can', label = 'Spraydose', category = 'medium',
        mass = 0.45, throwSpeed = 22.0, upwardLift = 0.16, airDrag = 0.18, windFactor = 0.0,
        angularVelocity = vector3(8.0, 0.0, 1.0),
        damage = { min = 4, max = 6 }, breakable = false, bounce = 0.30,
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(-90.0, 0.0, 0.0),
    },
    {   -- 35
        model = 'prop_tennis_ball', label = 'Tennisball', category = 'medium',
        mass = 0.06, throwSpeed = 30.0, upwardLift = 0.14, airDrag = 0.10, windFactor = 0.02,
        angularVelocity = vector3(10.0, 0.0, 0.0),
        damage = { min = 1, max = 2 }, breakable = false, bounce = 0.75,
        capsuleRadius = 0.05, minHitSpeed = 4.0,
        pos = vector3(0.09, 0.02, -0.02), rot = vector3(0.0, 0.0, 0.0),
    },
    {   -- 36
        model = 'prop_golf_ball', label = 'Golfball', category = 'medium',
        mass = 0.046, throwSpeed = 38.0, upwardLift = 0.12, airDrag = 0.03, windFactor = 0.0,
        angularVelocity = vector3(14.0, 0.0, 0.0),
        damage = { min = 4, max = 6 }, breakable = false, bounce = 0.80,
        capsuleRadius = 0.04, minHitSpeed = 6.0,
        pos = vector3(0.09, 0.02, -0.02), rot = vector3(0.0, 0.0, 0.0),
    },
}

-- ============================================================================
-- 11) INTERNER AUFBAU (nichts ändern)
--     Baut Lookup-Tabellen und verknüpft jedes Prop mit seiner Kategorie-Vorgabe.
-- ============================================================================
Config.PropsByHash = {}   -- [uint32-Hash] = Prop
Config.PropsByName = {}   -- [modelname]   = Prop
Config.PropModels  = {}   -- { 'modelname', ... }  (für ox_target)
Config.PropHashes  = {}   -- { hash, ... }          (für GetClosestObjectOfType)

do
    local required = { 'model', 'label', 'category', 'mass', 'throwSpeed', 'upwardLift', 'airDrag',
                       'windFactor', 'angularVelocity', 'damage', 'breakable', 'pos', 'rot' }
    for i, prop in ipairs(Config.Props) do
        local preset = Config.Categories[prop.category]
        if not preset then
            print(('^1[prop_throw] Prop #%d (%s): unbekannte Kategorie "%s"^7'):format(i, tostring(prop.model), tostring(prop.category)))
        else
            for _, key in ipairs(required) do
                if prop[key] == nil then
                    print(('^1[prop_throw] Prop #%d (%s): Feld "%s" fehlt^7'):format(i, tostring(prop.model), key))
                end
            end
            setmetatable(prop, { __index = preset })
            prop.hash = GetHashKey(prop.model) & 0xFFFFFFFF
            Config.PropsByHash[prop.hash] = prop
            Config.PropsByName[prop.model] = prop
            Config.PropModels[#Config.PropModels + 1] = prop.model
            Config.PropHashes[#Config.PropHashes + 1] = prop.hash
        end
    end
end

Config.GlassMaterialSet = {}  -- [uint32-Material] = true
for _, m in ipairs(Config.Break.glassMaterials or {}) do Config.GlassMaterialSet[m & 0xFFFFFFFF] = true end

Config.BlacklistHashes = {}   -- [uint32-Hash] = true
for _, name in ipairs(Config.AnyProp.blacklist or {}) do
    Config.BlacklistHashes[GetHashKey(name) & 0xFFFFFFFF] = true
end

-- ============================================================================
-- 12) GETEILTE BERECHNUNGEN (Client + Server nutzen exakt dieselbe Formel)
-- ============================================================================

local function cclamp(v, lo, hi)
    if v ~= v then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

--- Baut die Wurf-Werte für ein Prop, das nicht in Config.Props steht, aus seiner Größe (m).
--- Client und Server rufen das mit denselben (vom Server begrenzten) Maßen auf -> identischer Schaden.
function Config.BuildGenericDef(hash, dx, dy, dz, glass)
    local a = Config.AnyProp
    dx = cclamp(tonumber(dx) or a.minSize, a.minSize, a.maxSize)
    dy = cclamp(tonumber(dy) or a.minSize, a.minSize, a.maxSize)
    dz = cclamp(tonumber(dz) or a.minSize, a.minSize, a.maxSize)
    local size = math.max(dx, dy, dz)
    local mass = cclamp(dx * dy * dz * a.density, a.minMass, a.maxMass)
    local speed = cclamp(a.speedBase - mass * a.speedPerKg, a.minSpeed, a.maxSpeed)
    local spin = cclamp(1.0 / size, 0.4, 3.0)
    local dmgMax = math.floor(cclamp(mass * a.damagePerKg, 0, a.maxDamage))
    local def = {
        model = ('0x%08X'):format(hash), label = a.label, category = 'generic', generic = true,
        hash = hash, dims = { dx, dy, dz },
        mass = mass, throwSpeed = speed, upwardLift = 0.16, airDrag = 0.04, windFactor = 0.0,
        angularVelocity = vector3(5.0 * spin, 2.0 * spin, 1.0 * spin),
        damage = { min = math.floor(dmgMax * 0.6), max = dmgMax }, breakable = false, bounce = 0.20,
        capsuleRadius = cclamp(size * 0.25, 0.05, 0.35),
        pos = vector3(0.10, 0.02, -0.02), rot = vector3(0.0, 0.0, 0.0),
    }
    if glass then
        def.breakable, def.breakSpeedThreshold, def.glass = true, Config.Break.glassSpeed, true
    end
    return setmetatable(def, { __index = Config.Categories.generic })
end

--- Liefert die Prop-Definition für einen Modell-Hash: zuerst Config.Props, sonst (falls erlaubt)
--- automatisch erzeugte Werte. nil = darf nicht aufgehoben werden.
--- dims = { dx, dy, dz }, glass = Glas-Material erkannt (nur für nicht konfigurierte Props nötig)
function Config.ResolveDef(hash, dims, glass)
    if type(hash) ~= 'number' then return nil end
    hash = math.floor(hash) & 0xFFFFFFFF
    local def = Config.PropsByHash[hash]
    if def then return def end
    if not Config.AnyProp.enabled or Config.BlacklistHashes[hash] then return nil end
    if type(dims) ~= 'table' then return nil end
    local a = Config.AnyProp
    local dx, dy, dz = tonumber(dims[1]), tonumber(dims[2]), tonumber(dims[3])
    if not (dx and dy and dz) then return nil end
    if math.max(dx, dy, dz) > a.maxSize then return nil end
    return Config.BuildGenericDef(hash, dx, dy, dz, glass == true)
end

--- Schaden für einen Treffer. speed = Aufprallgeschwindigkeit in m/s.
--- Gibt 0 zurück, wenn das Prop keinen Schaden macht oder zu langsam war.
function Config.ComputeDamage(def, speed, head)
    local d = Config.Damage
    if not d.enabled or not def or not def.damage or def.damage.max <= 0 then return 0 end
    local minSpeed = def.minHitSpeed or d.minImpactSpeed
    if speed < minSpeed then return 0 end
    local t = (speed - minSpeed) / math.max(0.001, d.maxImpactSpeed - minSpeed)
    if t < 0.0 then t = 0.0 elseif t > 1.0 then t = 1.0 end
    local dmg = def.damage.min + (def.damage.max - def.damage.min) * t
    if head then dmg = dmg * d.headMultiplier end
    return math.floor(dmg + 0.5)
end

--- Soll das Ziel stolpern/ragdollen? (Kopftreffer oder genug Impuls = Masse * Tempo)
function Config.ShouldRagdoll(def, speed, head)
    if head then return true end
    return (def.mass or 0.0) * speed >= Config.Damage.ragdollMomentum
end
