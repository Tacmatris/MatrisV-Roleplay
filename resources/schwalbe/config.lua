Config = {}

-- Werkslackierung (Salbeigruen wie auf den Fotos). Gilt nur, solange das Fahrzeug die
-- Standardfarbe FactoryIndex traegt; jede andere Farbe aus einer Werkstatt hat Vorrang.
Config.FactoryPaint = true
Config.FactoryIndex = 107
Config.FactoryRGB   = { 163, 170, 140 }

-- Tacho
Config.NeedleDistance = 12.0   -- bis zu dieser Entfernung (m) wird die Nadel angezeigt
Config.DialMax        = 80.0   -- Endwert der Skala in km/h

-- Staender: ausgeklappt wenn niemand faehrt, eingeklappt waehrend der Fahrt
Config.AutoStand = true

-- /schwalbe zum Testen (false auf dem Live-Server; ein Client-Spawn laeuft ohne Rechtepruefung)
Config.TestCommand = false
