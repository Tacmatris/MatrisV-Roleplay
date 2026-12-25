Config = {}

-- Läuft das Feuerwerk beim allerersten Start? Danach gilt immer der zuletzt gesetzte
-- Status: Nach "/feuerwerk aus" bleibt es auch über Neustarts aus, bis "/feuerwerk an".
Config.StartAktiv = true

-- Wie viele Raketen pro Sekunde rund um jeden Spieler explodieren (Durchschnitt).
-- 1 = ruhig, 3 = Silvester, 6 = Mitternacht. Höhere Werte kosten FPS.
Config.RaketenProSekunde = 3.0

-- Umkreis um die Kamera in Metern, in dem Raketen erscheinen. Der Umkreis wandert mit
-- dem Spieler mit, dadurch ist überall auf der Map Feuerwerk.
Config.Radius = 300.0

-- Explosionshöhe in Metern über dem höchsten Punkt (Dach, Berg) an der jeweiligen Stelle.
Config.HoeheMin = 80.0
Config.HoeheMax = 160.0

-- Größe der Explosionen.
Config.GroesseMin = 1.5
Config.GroesseMax = 3.0

-- Flugzeit der Rakete bis zur Explosion in Millisekunden.
Config.Flugzeit = 1800

-- Leuchtspur der aufsteigenden Rakete und Lichtblitz bei der Explosion.
Config.Leuchtspur = true
Config.Lichtblitz = true

-- Ton: 0.0 (aus) bis 1.0. Spieler stellen ihn für sich selbst mit /feuerwerkton 0-100 ein.
Config.Lautstaerke = 0.35

-- Admin-Befehl, braucht die ACE-Berechtigung "command.feuerwerk".
Config.AdminBefehl = 'feuerwerk'
Config.TonBefehl = 'feuerwerkton'

-- Effekte. gewicht = Häufigkeit, farbe = true färbt den Effekt zufällig ein.
-- "/feuerwerk test" zeigt alle nacheinander mit Namen. Was nicht gefällt oder
-- nichts anzeigt, hier einfach löschen.
Config.Effekte = {
    { asset = 'scr_indep_fireworks', name = 'scr_indep_firework_starburst', gewicht = 4, farbe = true },
    { asset = 'scr_indep_fireworks', name = 'scr_indep_firework_burst_spawn', gewicht = 3, farbe = true },
    { asset = 'scr_indep_fireworks', name = 'scr_indep_firework_trailburst', gewicht = 3, farbe = true },
    { asset = 'scr_indep_fireworks', name = 'scr_indep_firework_shotburst', gewicht = 2, farbe = true },
    { asset = 'proj_indep_firework_v2', name = 'scr_firework_indep_burst_rwb', gewicht = 2 },
    { asset = 'proj_indep_firework_v2', name = 'scr_firework_indep_ring_burst_rwb', gewicht = 2 },
    { asset = 'proj_indep_firework_v2', name = 'scr_firework_indep_spiral_burst_rwb', gewicht = 2 },
    { asset = 'proj_indep_firework_v2', name = 'scr_firework_indep_repeat_burst_rwb', gewicht = 1 },
    { asset = 'proj_xmas_firework', name = 'scr_firework_xmas_burst_rgw', gewicht = 2 },
    { asset = 'proj_xmas_firework', name = 'scr_firework_xmas_ring_burst_rgw', gewicht = 2 },
    { asset = 'proj_xmas_firework', name = 'scr_firework_xmas_spiral_burst_rgw', gewicht = 2 },
    { asset = 'proj_xmas_firework', name = 'scr_firework_xmas_repeat_burst_rgw', gewicht = 1 },
}

-- Farben (Rot, Grün, Blau) für Effekte mit farbe = true, Leuchtspur und Lichtblitz.
Config.Farben = {
    { 255, 200, 90 },  -- Gold
    { 255, 60, 50 },   -- Rot
    { 70, 255, 90 },   -- Grün
    { 80, 130, 255 },  -- Blau
    { 200, 80, 255 },  -- Violett
    { 255, 90, 190 },  -- Pink
    { 80, 240, 255 },  -- Türkis
    { 255, 255, 255 }, -- Weiß
}
