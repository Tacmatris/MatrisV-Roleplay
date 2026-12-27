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

-- Eigene Flamme von Anti-Lag: Standard GTA Auspuff-Flamme bei jedem Knall
Config.PopFlame = {
    scale   = 1.8,
    farClip = 150.0         -- Sichtweite in Metern
}

-- Dauerflamme, nur mit /flames ein- und ausschaltbar
Config.BigFlame = {
    scale      = 1.9,       -- Groesse / Reichweite der Flamme
    farClip    = 300.0,     -- Sichtweite in Metern
    hold       = 600,       -- ms, die die Flamme nachbrennt (z.B. ueber einen Schaltvorgang hinweg)
    volume     = 0.04,      -- Lautstaerke Feuergeraeusch (0.0 = aus, 0.04 = leise, ab etwa 0.3 sehr laut)
    onThrottle = true,      -- true = Flamme bleibt den ganzen Rev ueber an, false = nur wenn man vom Gas ist
    light      = { enabled = true, range = 5.0, intensity = 4.0 }
}

-- Farben der Dauerflamme, auswaehlbar in /antilagconfig. Eigene Farben einfach ergaenzen (r, g, b von 0 bis 255).
-- nitro = true nutzt den originalen blauen GTA Nitro-Effekt, r/g/b faerbt dort nur das Licht.
Config.FlameColors = {
    { key = 'blau',    label = 'Blau',    r = 60,  g = 120, b = 255, nitro = true },
    { key = 'orange',  label = 'Orange',  r = 255, g = 110, b = 20 },
    { key = 'rot',     label = 'Rot',     r = 255, g = 30,  b = 20 },
    { key = 'gelb',    label = 'Gelb',    r = 255, g = 200, b = 30 },
    { key = 'gruen',   label = 'Grün',    r = 40,  g = 255, b = 60 },
    { key = 'tuerkis', label = 'Türkis',  r = 30,  g = 255, b = 220 },
    { key = 'lila',    label = 'Lila',    r = 150, g = 50,  b = 255 },
    { key = 'pink',    label = 'Pink',    r = 255, g = 50,  b = 170 },
    { key = 'weiss',   label = 'Weiß',    r = 255, g = 255, b = 255 }
}
Config.DefaultFlameColor = 'blau'

-- Ausgleich, damit farbige Flammen bei Tempo nicht hinter dem Auto herhaengen.
-- Haengen sie zurueck: groesser machen (z.B. 1.5), laufen sie voraus: kleiner machen (z.B. 0.0)
Config.FlameLead = 1.0

-- Brennt die Flamme, geht sie erst so viele U/min unter der eingestellten Drehzahl wieder aus
Config.RpmHysteresis = 400

-- Bis zu dieser Entfernung (Meter) hoert man das Feuergeraeusch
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
