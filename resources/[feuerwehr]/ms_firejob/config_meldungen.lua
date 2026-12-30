-- Einstellungen aus 1.4: Meldung bei Unfällen, echte Brände und die Flasche auf dem Rücken.
-- Eigene Datei, damit angepasste config.lua und config_zusatz.lua bei einem Update liegen bleiben können.

-- ---------------------------------------------------------------------------
-- Meldung bei jedem Unfall, auch wenn niemand festklemmt. Geht an die Feuerwehr und über matrisv_tablet an den Rettungsdienst.
-- Wann jemand festklemmt, steht bei Config.Crash in der config_zusatz.lua. Dort steht auch der Umkreis, in dem mehrere Autos ein Einsatz sind.
-- ---------------------------------------------------------------------------
Config.Crash.report = {
    enabled = true,
    minSpeed = 50,             -- km/h vor dem Aufprall
    minDrop = 35,              -- so viele km/h muss der Aufprall wegnehmen
    cooldown = 3,              -- Minuten: so lange meldet dieselbe Person keinen weiteren Unfall
    minutes = 15,              -- danach schließt sich der Einsatz, wenn niemand ausgerückt ist
    ignoreJobs = {},           -- zum Beispiel { 'police' }: deren Unfälle meldet das Script nicht
}

-- ---------------------------------------------------------------------------
-- Echte Brände: Brennt oder explodiert ein Fahrzeug, wird daraus ein Brand, der alarmiert und gelöscht werden muss
-- ---------------------------------------------------------------------------
Config.RealFires = {
    enabled = true,
    minOnDuty = 1,             -- so viele Feuerwehrleute müssen im Dienst sein, sonst brennt nur das Fahrzeug wie immer
    max = 5,                   -- gleichzeitige Brände dieser Art
    radius = 15.0,             -- brennt es in diesem Umkreis schon, kommt kein zweiter Brand dazu
    vehicle = { label = 'Fahrzeugbrand', type = 'oil', size = 3, max = 10 },
    -- Explosionen: [Nummer aus GTA] = Brand
    explosions = {
        [7] = { label = 'Fahrzeugbrand', type = 'oil', size = 3, max = 10 },             -- Auto
        [17] = { label = 'Fahrzeugbrand', type = 'oil', size = 5, max = 16 },            -- Lkw
        [8] = { label = 'Brand nach Flugzeugabsturz', type = 'oil', size = 6, max = 20 },
        [9] = { label = 'Brand an der Tankstelle', type = 'oil', size = 8, max = 25 },   -- Zapfsäule
        [31] = { label = 'Tanklaster in Brand', type = 'oil', size = 8, max = 25 },
    },
}

-- Gesprochene Durchsage dazu (web/voice)
Config.Announcement.keywords.crash = Config.Announcement.keywords.crash or 'verkehrsunfall'
Config.Announcement.keywords.vehicle_fire = Config.Announcement.keywords.vehicle_fire or 'fahrzeugbrand'

-- ---------------------------------------------------------------------------
-- Atemschutzflasche auf dem Rücken. Gehört zur Kleidung schon eine Flasche, hängt das Script beim Anlegen kein zweites Gerät darüber.
-- [Komponente] = { drawables }. /fwcheck zeigt die Nummern, die du gerade trägst. Dazu zählt alles aus Config.Outfits mit bottle = true.
-- ---------------------------------------------------------------------------
Config.ScbaClothes = {
    male = { [8] = { 151 } },
    female = { [8] = { 187 } },
    peds = { 's_m_y_fireman_01' },
}
Config.Carry.scba.order = Config.Carry.scba.order or 2      -- Reihenfolge der Drehungen, mit einer anderen steht das Gerät auf dem Kopf
