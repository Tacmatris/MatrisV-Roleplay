Config = {}

-- Wichtig: Steht hier eine Zahl mit Komma (z. B. 50.0), muss sie das auch bleiben.
-- GTA liest eine 50 ohne ".0" an solchen Stellen als 0.

-- =====================================================================
--  ZUGRIFF & SICHERHEIT
-- =====================================================================

Config.Command = 'powers'

-- Nur diese Discord-IDs dürfen das System benutzen. Weitere einfach ergänzen.
Config.AllowedDiscords = {
    'discord:1175405940430868504',
}

Config.Security = {
    EventsPerSecond = 40,     -- so viele Events pro Sekunde nimmt der Server pro Spieler an
    MaxTargets = 40,          -- so viele Ziele darf ein einzelner Stoß treffen
    MaxTargetDistance = 220.0,-- weiter entfernte Ziele werden serverseitig verworfen
    MaxForce = 120.0,         -- Obergrenze für jeden Knockback (m/s)
    MaxDamage = 500,          -- Obergrenze für Schaden pro Treffer
    KickOnAbuse = false,      -- true = Unbefugte, die Events triggern, werden gekickt
}

-- =====================================================================
--  TASTEN
--  key   = Standardtaste. Jeder kann sie unter Einstellungen > Tastenbelegung >
--          FiveM umlegen. Nach dem ersten Öffnen von /powers gilt die dort
--          gespeicherte Taste, eine Änderung hier wirkt dann nicht mehr.
--  label = Text in der Anzeige unten rechts
--  mapper: 'keyboard', 'MOUSE_BUTTON' oder 'MOUSE_WHEEL'
-- =====================================================================

Config.Keys = {
    Primary = { key = 'E',     label = 'E' },
    -- Alternative, rechte Maustaste:
    -- Primary = { key = 'MOUSE_RIGHT', mapper = 'MOUSE_BUTTON', label = 'Rechtsklick' },
    -- (dann unten GripDrop auf 47 = G legen und bei BlockedControls die 25 ergänzen)
    Next  = { key = 'TAB',     label = 'Tab' },
    Punch = { key = 'MOUSE_LEFT', mapper = 'MOUSE_BUTTON', label = 'Linksklick' },
    Kick  = { key = 'Q',       label = 'Q' },
    Jump  = { key = 'SPACE',   label = 'Leertaste' },
}

Config.MouseWheelSwitch = true   -- Kraft auch per Mausrad wechseln
Config.NumberKeys = 5            -- Tasten 1 bis X wählen direkt eine Kraft (0 = aus)
Config.DoubleTapMs = 300         -- Zeitfenster für Leertaste x2

-- Feste GTA-Controls, die gehalten werden (https://docs.fivem.net/docs/game-references/controls/)
Config.Controls = {
    Boost = 21,       -- Shift
    FlyUp = 22,       -- Leertaste
    FlyDown = 36,     -- Strg
    GripThrow = 24,   -- Linksklick: schleudern
    GripDrop = 25,    -- Rechtsklick: sanft absetzen
}

-- Solange Hotbar-Kräfte aktiv sind, blockierte GTA-Controls
-- (Waffenrad, Waffe per Mausrad / 1-5, E = Aufheben/Interaktion)
Config.BlockedControls = { 37, 14, 15, 16, 17, 157, 158, 160, 164, 165, 38 }

-- =====================================================================
--  KRÄFTE (Reihenfolge = Reihenfolge in Menü und Hotbar)
--  slot = true: liegt auf der Hotbar und wird mit der Primärtaste ausgelöst
--  hint: eigener Hinweis in der Anzeige unten rechts
-- =====================================================================

Config.Categories = {
    { id = 'combat',   label = 'Kampf & Angriff',               icon = 'hand-fist' },
    { id = 'movement', label = 'Bewegung & Geschwindigkeit',    icon = 'person-running' },
    { id = 'defense',  label = 'Verteidigung & Spezial',        icon = 'shield-halved' },
}

Config.Powers = {
    { id = 'laser',      category = 'combat', slot = true, label = 'Laser-Augen',   icon = 'eye',            desc = 'Taste halten: Hitzeblick auf das Fadenkreuz' },
    { id = 'fireball',   category = 'combat', slot = true, label = 'Feuerball',     icon = 'fire',           desc = 'Feuerball in Blickrichtung werfen' },
    { id = 'telekinesis',category = 'combat', slot = true, label = 'Telekinese',    icon = 'hand',           desc = 'Halten: Fahrzeug, NPC oder Prop greifen. Loslassen oder Linksklick: schleudern' },
    { id = 'lightning',  category = 'combat', slot = true, label = 'Blitzschlag',   icon = 'cloud-bolt',     desc = 'Blitz vom Himmel auf das Fadenkreuz' },
    { id = 'freeze',     category = 'combat', slot = true, label = 'Eis-Atem',      icon = 'snowflake',      desc = 'Taste halten: friert alles im Strahl ein' },
    { id = 'slam',       category = 'combat', slot = true, label = 'Boden-Riss',    icon = 'house-crack',    desc = 'Druckwelle am Boden nach vorne, auch aus dem Sprung' },
    { id = 'punch',      category = 'combat', label = 'Puls-Schlag',  icon = 'hand-fist', desc = 'Faustschlag mit Druckwelle', hint = { key = 'Punch', text = 'Schlag' } },
    { id = 'kick',       category = 'combat', label = 'Puls-Tritt',   icon = 'shoe-prints', desc = 'Tritt mit Schockwelle', hint = { key = 'Kick', text = 'Tritt' } },

    { id = 'fly',        category = 'movement', label = 'Fliegen',      icon = 'dove',   desc = 'Leertaste x2: abheben oder landen. Shift: Überschall', hint = { key = 'Jump', suffix = ' x2', text = 'Fliegen' } },
    { id = 'landing',    category = 'movement', label = 'Super-Landung', icon = 'person-falling-burst', desc = 'Sturzflug auf den Boden endet mit Schockwelle (braucht Fliegen)' },
    { id = 'speed',      category = 'movement', label = 'Super-Speed',  icon = 'bolt',   desc = 'Sprinten in Lichtgeschwindigkeit' },
    { id = 'blink',      category = 'movement', slot = true, label = 'Blitz-Teleport', icon = 'wand-magic-sparkles', desc = 'Sofort zum Fadenkreuz, auch auf Dächer' },
    { id = 'superjump',  category = 'movement', label = 'Super-Sprung', icon = 'up-long', desc = 'Sprinten + Springen: auf Dächer springen' },

    { id = 'shield',     category = 'defense', label = 'Energieschild', icon = 'shield-halved', desc = 'Kugeln prallen ab, Angreifer werden weggestoßen' },
    { id = 'emp',        category = 'defense', slot = true, label = 'EMP-Impuls',    icon = 'plug-circle-xmark', desc = 'Legt alle Fahrzeuge im Umkreis lahm' },
    { id = 'scream',     category = 'defense', slot = true, label = 'Schall-Schrei', icon = 'volume-high', desc = 'Kegelförmige Schallwelle, zerstört Glas' },
}

-- =====================================================================
--  ALLGEMEIN
-- =====================================================================

Config.SyncRange = 250.0        -- Umkreis in Metern, in dem andere Spieler die Effekte sehen
Config.SoundVolume = 0.5        -- 0.0 bis 1.0
Config.SafeFallSeconds = 15     -- so lange bleibt der Schutz, wenn man in der Luft alles ausschaltet

-- =====================================================================
--  A) KAMPF & ANGRIFF
--  TickMs  = Abstand zwischen Schaden/Partikeln/Server-Events (Anti-Lag, 150 bis 250)
--  Cooldown in Millisekunden. Force = Geschwindigkeit, die das Ziel bekommt (m/s).
-- =====================================================================

Config.Laser = {
    Range = 200.0,
    TickMs = 200,
    DamagePed = 20,            -- pro Tick
    DamageVehicle = 90,        -- pro Tick (Motor und Karosserie, max. 1000)
    Fire = true,               -- Bodenfeuer am Einschlag
    FireEveryMs = 900,
    FireLifetime = 5000,
    MaxFires = 6,
    Explosions = true,
    ExplosionEveryMs = 1400,   -- erst nach dieser Dauerfeuer-Zeit, dann wiederholt
    ExplosionType = 2,         -- 2 = Haftbombe, 3 = Molotow, 18 = Explosivgeschoss
    ExplosionDamage = 0.4,
    Color = { 255, 20, 10 },
    Thickness = 0.012,         -- Dicke jedes Strahls in Metern
}

Config.Fireball = {
    Cooldown = 700,
    Speed = 55.0,              -- m/s
    Range = 140.0,
    ThrowDelay = 280,          -- ms bis der Ball die Hand verlässt
    ExplosionType = 2,
    ExplosionDamage = 1.0,
    FireExplosion = true,      -- zusätzlich Molotow-Feuer am Einschlag
    Anim = { dict = 'weapons@projectile@', name = 'throw_m_fb_stand', flag = 48, duration = 900 },
}

Config.Punch = {
    Cooldown = 450,
    HitDelay = 170,            -- ms zwischen Klick und Druckwelle
    Range = 6.0,
    ConeDot = 0.45,            -- 1.0 = nur genau geradeaus, 0.0 = halber Kreis
    Force = 28.0,
    Up = 7.0,
    DamagePed = 25,
    DamageVehicle = 120,
    Ragdoll = 3500,
    Anim = { dict = 'melee@unarmed@streamed_core', name = 'heavy_punch_a', flag = 48, duration = 700 },
}

Config.Kick = {
    Cooldown = 700,
    HitDelay = 260,
    Range = 7.5,
    ConeDot = 0.5,
    Force = 38.0,
    Up = 10.0,
    DamagePed = 35,
    DamageVehicle = 180,
    Ragdoll = 4500,
    Anim = { dict = 'melee@unarmed@streamed_core', name = 'kick_far_a', flag = 0, duration = 900 },
}

Config.Telekinesis = {
    Range = 60.0,
    TickMs = 200,
    HoldDistance = 9.0,        -- Abstand vor dem Spieler, per Mausrad verstellbar
    MinDistance = 5.0,
    MaxDistance = 25.0,
    HoldHeight = 1.0,          -- über der Blicklinie
    Pull = 5.0,                -- wie straff das Ziel nachgezogen wird
    MaxPullSpeed = 45.0,
    ThrowForce = 75.0,
    ThrowUp = 4.0,
    Color = { 150, 90, 255 },

    Props = true,              -- auch Gegenstände greifen (Mülltonnen, Kegel, Bänke ...)
    MaxPropSize = 8.0,         -- längste Seite in Metern, größere Props bleiben stehen
    PropLifetime = 120,        -- Sekunden nach dem Loslassen, dann steht das Prop wieder am alten Platz
    MaxProps = 25,             -- so viele bewegte Props gleichzeitig, das älteste verschwindet zuerst
    PropBlacklist = {          -- diese Modelle nie greifen
        'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm',
    },

    Anim = { dict = 'guard_reactions', name = '1hand_aiming_cycle', flag = 49, duration = -1 },
}

Config.Lightning = {
    Cooldown = 1200,
    Range = 180.0,
    Delay = 150,               -- ms zwischen Auslösen und Einschlag
    Radius = 7.0,
    Force = 16.0,
    Up = 9.0,
    DamagePed = 80,
    DamageVehicle = 450,
    Ragdoll = 4000,
    ExplosionType = 2,
    ExplosionDamage = 1.0,
    Anim = { dict = 'weapons@projectile@', name = 'throw_h_fb_stand', flag = 48, duration = 900 },
}

Config.Freeze = {
    Range = 25.0,
    Width = 1.8,               -- Radius des Strahls
    TickMs = 250,
    Duration = 6000,           -- Freeze-Dauer in ms, jeder Treffer startet sie neu
    Color = { 150, 220, 255 },
}

Config.Slam = {
    Cooldown = 1500,
    Steps = 12,                -- Anzahl der Einschläge in der Reihe
    StepDistance = 4.0,        -- Meter zwischen zwei Einschlägen
    StepMs = 90,               -- Zeit zwischen zwei Einschlägen
    StepRadius = 4.0,
    Up = 13.0,                 -- wie hoch Autos geworfen werden
    Forward = 5.0,
    DamagePed = 30,
    DamageVehicle = 80,
    Ragdoll = 3500,
    Anim = { dict = 'melee@unarmed@streamed_core', name = 'ground_attack_on_spot', flag = 0, duration = 900 },
    HitDelay = 420,
}

-- =====================================================================
--  B) BEWEGUNG & GESCHWINDIGKEIT
-- =====================================================================

Config.Fly = {
    Speed = 22.0,              -- m/s
    BoostSpeed = 85.0,         -- m/s mit Shift
    Acceleration = 3.5,
    TakeoffSpeed = 9.0,
    BoostFov = 18.0,           -- zusätzliches Sichtfeld beim Boost
    BoostShake = 0.35,
    HoverAnim = { dict = 'skydive@base', name = 'free_idle', flag = 9, duration = -1 },
    FlyAnim = { dict = 'skydive@freefall', name = 'free_forward', flag = 9, duration = -1 },
    -- Weitere Haltungen zum Ausprobieren:
    -- FlyAnim = { dict = 'missfam5_flying', name = 'falling_to_skydive', flag = 10, duration = -1 },
    -- FlyAnim = { dict = 'swimming@swim', name = 'dive_glide', flag = 9, duration = -1 },
}

Config.Landing = {
    MinDownSpeed = 18.0,       -- ab dieser Sinkgeschwindigkeit gibt es die Super-Landung
    Radius = 14.0,
    Up = 9.0,
    Force = 8.0,
    DamagePed = 20,
    DamageVehicle = 50,
    Ragdoll = 3000,
    ImpactAnim = { dict = 'move_fall@beastjump', name = 'high_land_stand', flag = 0, duration = 450 },
    KneelAnim = { dict = 'amb@medic@standing@kneel@base', name = 'base', flag = 1, duration = 900 },
}

Config.Speed = {
    Speed = 38.0,              -- m/s (38 = ca. 137 km/h)
    Acceleration = 2.5,
    LegRate = 2.6,             -- Geschwindigkeit der Laufanimation
    Fov = 14.0,
    MotionBlur = 0.6,
    TickMs = 150,              -- Prüfung auf gestreifte Autos
    HitRadius = 3.5,
    HitForce = 16.0,
    HitUp = 4.0,
}

Config.Blink = {
    Cooldown = 600,
    Range = 50.0,
}

Config.SuperJump = {
    Up = 15.0,                 -- Absprung-Geschwindigkeit, normal sind ca. 4 bis 5
    Forward = 15.0,
    Cooldown = 500,
}

-- =====================================================================
--  C) VERTEIDIGUNG & SPEZIAL
-- =====================================================================

Config.Shield = {
    Radius = 2.6,              -- sichtbare Größe
    PushRadius = 5.5,          -- ab hier werden Fahrzeuge/NPCs weggestoßen
    TickMs = 150,
    ForceVehicle = 16.0,
    ForcePed = 11.0,
    Up = 2.5,
    Ragdoll = 1800,
    Color = { 60, 170, 255 },
}

Config.Emp = {
    Cooldown = 4000,
    Radius = 50.0,
    Duration = 12000,          -- so lange bleiben Motoren aus
    FlickerMs = 2200,          -- so lange flackern die Scheinwerfer vorher
    TyreBurstChance = 0.25,    -- Chance pro Reifen zu platzen (0.0 = nie)
    CityLights = true,         -- Straßenbeleuchtung flackert mit
}

Config.Scream = {
    Cooldown = 2000,
    Range = 28.0,
    ConeDot = 0.72,
    Force = 15.0,
    Up = 4.0,
    DamagePed = 10,
    Ragdoll = 4000,
    Shake = 0.9,
    BreakGlass = true,         -- auch Scheiben der Umgebung (unsichtbare Explosion ohne Schaden)
}

-- =====================================================================
--  PARTIKEL { Bibliothek, Effekt, Größe }
--  Alle Namen: https://github.com/DurtyFree/gta-v-data-dumps (particleEffectsCompact.json)
-- =====================================================================

Config.Fx = {
    LaserHit     = { { 'core', 'ent_dst_elec_fire_sp', 0.8 }, { 'core', 'ent_dst_metal_frag', 0.6 } },
    FireballLoop = { { 'core', 'fire_object', 0.9 }, { 'core', 'ent_amb_torch_fire', 1.6 } },
    FireballTrail= { { 'core', 'exp_sht_flame', 0.5 } },
    FireballHand = { { 'core', 'ent_sht_petrol_fire', 0.6 } },
    Shockwave    = { { 'core', 'exp_xs_mine_kinetic', 0.8 } },
    Punch        = { { 'core', 'ent_dst_dust', 1.4 } },
    Ground       = { { 'core', 'ent_dst_concrete_large', 1.5 }, { 'core', 'ent_dst_rocks', 1.2 }, { 'core', 'ent_dst_dust', 2.5 } },
    Lightning    = { { 'core', 'exp_arc_stun_grenade', 2.0 }, { 'core', 'ent_dst_elec_crackle', 3.0 }, { 'core', 'ent_dst_elec_fire_sp', 2.0 } },
    Ice          = { { 'core', 'ent_sht_extinguisher', 0.7 } },
    IceHit       = { { 'core', 'exp_grd_snowball', 1.5 }, { 'core', 'ent_dst_snow_tombs', 0.6 } },
    Grip         = { { 'core', 'ent_dst_elec_crackle', 1.5 } },
    BlinkOut     = { { 'scr_powerplay', 'scr_powerplay_beast_vanish', 1.0 } },
    BlinkIn      = { { 'scr_powerplay', 'scr_powerplay_beast_appear', 1.0 } },
    Boost        = { { 'core', 'exp_xs_mine_kinetic', 0.5 } },
    SpeedTrail   = { { 'scr_bike_adversary', 'scr_adversary_trail_lightning', 1.0 }, { 'scr_minigamestuntplane', 'scr_stuntplane_trail', 0.4 } },
    Emp          = { { 'core', 'exp_sec_launched_emp', 2.0 }, { 'core', 'exp_xs_mine_emp', 2.0 } },
    ShieldHit    = { { 'core', 'ent_dst_elec_crackle', 0.8 } },
}
