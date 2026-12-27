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

-- Dauerflamme. 'veh_nitrous' ist der durchgehende GTA Auspuff-Flammeneffekt.
-- tint faerbt sie orange wie die Standard-Flammen (Werte 0.0 - 1.0), false = Originalfarbe des Effekts.
Config.FlameEffect = {
    asset = 'veh_xs_vehicle_mods',
    name  = 'veh_nitrous',
    tint  = { r = 1.0, g = 0.45, b = 0.1 }
}

-- Normale Antilag-Flamme (/flames aus)
Config.PopFlame = {
    scale   = 1.0,
    farClip = 150.0,        -- Sichtweite in Metern
    hold    = 250,          -- ms, die die Flamme nachbrennt (verhindert Flackern)
    volume  = 0.35          -- Lautstaerke Flammenwerfer-Geraeusch (0.0 - 1.0)
}

-- Verstaerkte Flamme (/flames an)
Config.BigFlame = {
    scale      = 1.9,       -- Groesse / Reichweite der Flamme
    farClip    = 300.0,     -- Sichtweite in Metern
    hold       = 600,       -- ms, die die Flamme nachbrennt (z.B. ueber einen Schaltvorgang hinweg)
    volume     = 0.7,       -- Lautstaerke Flammenwerfer-Geraeusch (0.0 - 1.0)
    onThrottle = true,      -- true = Flamme bleibt den ganzen Rev ueber an, false = nur wenn man vom Gas ist
    light      = { enabled = true, r = 255, g = 120, b = 30, range = 5.0, intensity = 4.0 }
}

-- Brennt die Flamme, geht sie erst so viele U/min unter der eingestellten Drehzahl wieder aus
Config.RpmHysteresis = 400

-- Bis zu dieser Entfernung (Meter) hoert man das Flammenwerfer-Geraeusch
Config.FlameSoundRange = 80.0

-- Auspuff von Hand festlegen, falls ein Addon-Auto keine brauchbaren Auspuff-Daten hat.
-- Spawnname = Liste der Rohre: x = rechts, y = vorne, z = oben (Meter ab Fahrzeugmitte),
-- heading = Drehung in Grad (0 = nach hinten, 90 = nach rechts, -90 = nach links)
Config.ExhaustOverrides = {
    -- ['meinauto'] = { { x = -0.6, y = -2.3, z = -0.25, heading = 0.0 }, { x = 0.6, y = -2.3, z = -0.25, heading = 0.0 } },
}

-- true = Befehl /auspuffcheck: zeigt 20 Sekunden alle gefundenen Rohre und schreibt die Werte in die F8 Konsole
Config.Debug = false

-- Sound: unsichtbare Explosion ohne Schaden am Auspuff, wird nur vom Fahrer ausgeloest.
-- Falls dein Anticheat Explosionen meldet: auf false stellen oder Typ 61 erlauben.
Config.ExplosionSound = true
Config.ExplosionType  = 61
Config.SoundBursts    = { min = 6, max = 10 }

-- Bis zu dieser Entfernung (Meter) bekommen andere Spieler die Antilag-Knaller geschickt
Config.SyncRange = 300.0

-- "Anti-Lag" Text unten rechts
Config.ShowHud = true
