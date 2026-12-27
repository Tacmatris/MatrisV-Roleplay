Config = {}

-- Items (ox_inventory)
Config.InstallItem = 'antilag'
Config.RemoveItem  = 'remantilag'

-- Drehzahl. GTA rechnet intern mit 0.0 - 1.0, MaxRpm legt fest wie viel U/min 1.0 entsprechen.
-- Leerlauf ist in GTA ca. 0.2, bei MaxRpm = 8000 also 1600 U/min.
Config.MaxRpm = 8000
Config.Rpm = {
    min  = 2400,            -- kleinster Wert in /antilagconfig
    max  = 7600,            -- groesster Wert in /antilagconfig
    step = 100,
    defaultAntilag = 2800,  -- Startwert nach dem Einbau
    defaultFlames  = 4800
}

-- Zustand direkt nach dem Einbau
Config.DefaultAntilag = true
Config.DefaultFlames  = false

-- Abstand zwischen zwei Antilag-Knallern in ms (zufaellig dazwischen)
Config.PopInterval = { min = 120, max = 260 }

-- Normale Antilag-Flamme (/flames aus)
Config.PopFlame = {
    scale   = 1.8,
    farClip = 150.0         -- Sichtweite in Metern
}

-- Verstaerkte Flamme (/flames an)
Config.BigFlame = {
    scale       = 3.2,      -- Groesse / Reichweite der Flamme
    farClip     = 300.0,    -- Sichtweite in Metern
    duration    = 900,      -- ms: Flamme beim Gaswegnehmen / Hochschalten
    popDuration = 350,      -- ms: Flamme pro Antilag-Knall
    interval    = 60,       -- ms zwischen zwei Flammenstoessen (kleiner = dichter)
    cooldown    = 400,      -- ms Mindestabstand zwischen zwei Ausloesungen
    light       = { enabled = true, r = 255, g = 120, b = 30, range = 5.0, intensity = 4.0 }
}

-- Sound: unsichtbare Explosion ohne Schaden am Auspuff, wird nur vom Fahrer ausgeloest.
-- Falls dein Anticheat Explosionen meldet: auf false stellen oder Typ 61 erlauben.
Config.ExplosionSound = true
Config.ExplosionType  = 61
Config.SoundBursts    = { min = 6, max = 10 }

-- Bis zu dieser Entfernung (Meter) bekommen andere Spieler Flammen und Sound geschickt
Config.SyncRange = 300.0

-- "Anti-Lag" Text unten rechts
Config.ShowHud = true
