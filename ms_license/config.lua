Config = {}

-- Ab welcher Entfernung (Meter) ein anderer Spieler deinen Ausweis gezeigt bekommt.
-- Steht niemand in diesem Umkreis, schaust du dir die Karte selbst an.
Config.ShowDistance = 3.0

-- Spieler, die vor dir stehen, werden bevorzugt (Blickwinkel in Grad, 0 = aus).
Config.PreferFacing = 90.0

-- Karte schließt sich automatisch nach X Sekunden (0 = nur per Taste schließen).
Config.AutoClose = 15

-- Tasten zum Schließen (wie jsfour-idcard): 177 = Backspace / Rechtsklick, 322 = ESC
Config.CloseKeys = { 177, 322 }

-- Position der Karte auf dem Bildschirm (Standard wie jsfour-idcard: links am Rand).
Config.Display = {
    side  = 'left',  -- 'left' oder 'right'
    x     = '2%',    -- Abstand zum Bildschirmrand
    y     = '22%',   -- Abstand von oben
    width = 470,     -- Breite der Karte in Pixeln
}

-- Leere Karten (z.B. per /giveitem erstellt) bekommen beim Erstellen bzw. beim
-- ersten Benutzen automatisch die Daten des Spielers, der sie gerade besitzt.
-- Danach sind die Daten fest im Item gespeichert – auch wenn es geklaut wird.
Config.AutoStamp = true

Config.Nationality = 'SAN ANDREAS'

-- Passfoto auf den Karten (wird beim Ausstellen vom Inhaber gemacht)
Config.Photo = {
    Enabled = true,
    -- Für das Foto kurz abgenommen und danach wieder angezogen:
    RemoveProps      = { 0, 1, 2 }, -- 0 = Hut/Helm, 1 = Brille, 2 = Ohr-Accessoires
    RemoveComponents = { 1 },       -- 1 = Maske
}

-- Führerschein <-> esx_dmvschool / esx_license
-- Auf dem Führerschein stehen nur die Klassen, die der Spieler wirklich bestanden hat.
Config.DriverSync = {
    Enabled = true,          -- nur aktiv, wenn es_extended läuft
    -- esx_license-Typ (aus esx_dmvschool)  ->  Klasse auf der Karte (Reihenfolge = Anzeige)
    Classes = {
        { license = 'drive_bike',  class = 'M' }, -- Motorrad
        { license = 'drive',       class = 'B' }, -- PKW
        { license = 'drive_truck', class = 'C' }, -- LKW
    },
    RequireClass    = true,  -- Führerschein nur ausgeben, wenn mind. eine Klasse bestanden ist
    AutoGive        = true,  -- nach bestandener Fahrprüfung automatisch Führerschein ins Inventar
    UpdateCards     = true,  -- eigene Führerscheine bei neuer/entzogener Klasse aktualisieren
    RemoveWhenEmpty = true,  -- alle Klassen entzogen -> eigene Führerscheine werden eingezogen
}

-- Gruppe für /givelicense
Config.AdminGroup = 'group.admin'

-- Item-Name  ->  Kartentyp (html/cards/<type>.html)
Config.Licenses = {
    ms_id_card              = { type = 'id',            label = 'Personalausweis',                prefix = 'SA · ',     validYears = 10 },
    ms_driver_license       = { type = 'driver',        label = 'Führerschein',                   prefix = 'SA-DL-',    validYears = 15, classes = { 'B' } }, -- classes nur ohne DriverSync,
    ms_vip_card             = { type = 'vip',           label = 'VIP-Ausweis',                    prefix = 'SA - ',     validYears = 1 },
    ms_weapon_permit        = { type = 'weapon',        label = 'Waffenschein',                   prefix = 'SA-WP-',    validYears = 5 },
    ms_weapon_permit_ext    = { type = 'weapon_ext',    label = 'Erw. Waffenschein (Fahrzeug)',   prefix = 'SA-WP-',    validYears = 5 },
    ms_weapon_permit_public = { type = 'weapon_public', label = 'Erw. Waffenschein (Öffentlich)', prefix = 'SA-WP-',    validYears = 5 },
}

Config.Locale = {
    shown        = 'Du zeigst %s deine Karte: %s',
    shown_to_you = 'Dir wird eine Karte gezeigt: %s',
    not_loaded   = 'Deine Charakterdaten sind noch nicht geladen.',
    given        = '%s wurde an %s ausgegeben.',
    received     = 'Du hast eine Karte erhalten: %s',
    unknown_type = 'Unbekannter Typ. Erlaubt: %s',
    inv_full     = 'Das Inventar des Spielers ist voll.',
    no_classes   = 'Der Spieler hat noch keine Fahrprüfung bestanden.',
    dl_updated   = 'Dein Führerschein wurde aktualisiert: Klassen %s',
    dl_revoked   = 'Dein Führerschein wurde eingezogen.',
    view_button  = 'Selbst ansehen',
}
