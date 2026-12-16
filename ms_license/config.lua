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
    width = 0,       -- Breite in Pixeln, 0 = automatisch (34 % der Bildschirmbreite, 520–780 px)
}

-- Leere Karten (z.B. per /giveitem erstellt) bekommen beim Erstellen bzw. beim
-- ersten Benutzen automatisch die Daten des Spielers, der sie gerade besitzt.
-- Danach sind die Daten fest im Item gespeichert – auch wenn es geklaut wird.
Config.AutoStamp = true

Config.Nationality = 'SAN ANDREAS'

-- Nationalität (ESX / um-multicharacter)
-- um-multicharacter speichert keine Nationalität. Nach dem ersten Spawn eines neuen
-- Charakters wählt der Spieler sie einmalig aus; gespeichert in users.<Column>.
-- QBCore/Qbox nutzen automatisch charinfo.nationality.
Config.NationalitySelect = {
    Enabled = true,
    Column = 'nationality',   -- Spalte in der Tabelle users
    AutoCreateColumn = true,  -- Spalte beim Start automatisch anlegen
    AllowCustom = false,      -- true = eigene Eingabe erlaubt, false = nur aus der Liste
    AskExisting = true,       -- auch bestehende Charaktere ohne Nationalität einmal fragen
    Options = {
        'San Andreas', 'Deutschland', 'Österreich', 'Schweiz', 'USA', 'Kanada', 'Mexiko',
        'Vereinigtes Königreich', 'Frankreich', 'Italien', 'Spanien', 'Niederlande', 'Belgien',
        'Polen', 'Tschechien', 'Kroatien', 'Serbien', 'Bosnien und Herzegowina', 'Albanien',
        'Kosovo', 'Griechenland', 'Türkei', 'Russland', 'Ukraine', 'Rumänien', 'Bulgarien',
        'Portugal', 'Schweden', 'Norwegen', 'Dänemark', 'Brasilien', 'Kolumbien', 'Kuba',
        'Japan', 'China', 'Südkorea', 'Indien', 'Marokko', 'Ägypten', 'Nigeria', 'Australien',
    },
}

-- Passfoto auf den Karten (wird beim Ausstellen vom Inhaber gemacht)
Config.Photo = {
    Enabled = true,
    -- Für das Foto kurz abgenommen und danach wieder angezogen:
    RemoveProps      = { 0, 1, 2 }, -- 0 = Hut/Helm, 1 = Brille, 2 = Ohr-Accessoires
    RemoveComponents = { 1 },       -- 1 = Maske

    -- 'auto'       = scharfes Kamerafoto über screenshot-basic, falls gestartet, sonst Headshot
    -- 'screenshot' = immer Kamerafoto (screenshot-basic nötig)
    -- 'headshot'   = GTA-Headshot (transparent, aber nur 128 px – wird hochskaliert/geschärft)
    Method = 'auto',
    Width = 360, Height = 480,   -- Größe des gespeicherten Passbilds (Pixel)
    CamDistance = 1.05,          -- Abstand der Kamera zum Kopf (Meter)
    CamFov = 30.0,               -- Brennweite (kleiner = näher)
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

    -- dojOnly = nur das DOJ (bzw. Admins) können diese Karte ausstellen.
    -- esxLicense = wird zusätzlich in esx_license eingetragen/entfernt (z.B. für esx_weaponshop), nil = aus
    ms_weapon_permit        = { type = 'weapon',        label = 'Waffenschein',                   prefix = 'SA-WP-',    validYears = 5, dojOnly = true, esxLicense = 'weapon' },
    ms_weapon_permit_ext    = { type = 'weapon_ext',    label = 'Erw. Waffenschein (Fahrzeug)',   prefix = 'SA-WP-',    validYears = 5, dojOnly = true },
    ms_weapon_permit_public = { type = 'weapon_public', label = 'Erw. Waffenschein (Öffentlich)', prefix = 'SA-WP-',    validYears = 5, dojOnly = true },
}

-- ===================== Bürgeramt (Punkt auf der Map) =====================
Config.Office = {
    Title = 'Bürgeramt',
    Locations = {
        -- Rathaus Rockford Hills (Eingang)
        { coords = vec3(-544.85, -204.13, 38.22) },
        -- weitere Standorte, optional mit Sachbearbeiter-NPC (heading = Blickrichtung):
        -- { coords = vec3(x, y, z), ped = { model = 'a_f_y_business_02', heading = 180.0 } },
    },
    -- ox_target: Zone um coords (radius) bzw. NPC, falls ped gesetzt ist
    Target = { radius = 1.2, distance = 2.0, icon = 'fa-solid fa-id-card', label = 'Bürgeramt' },

    -- 'cash' = Bargeld, 'bank' = Bankkonto
    Account = 'cash',
    -- Was man hier beantragen kann (Kartentyp = Preis, false = nicht im Bürgeramt).
    -- Waffenscheine (dojOnly) sind hier IMMER gesperrt.
    Licenses = {
        id     = 50,
        driver = 150,   -- nur mit bestandener Fahrprüfung (esx_dmvschool)
        vip    = false, -- VIP-Ausweis z.B. nur per /givelicense
    },
    PhotoPrice = 25,       -- neues Passfoto für alle eigenen Karten
    AllowDuplicate = false, -- false = nur, wenn man die Karte nicht schon selbst im Inventar hat
}

-- ===================== DOJ (Waffenscheine) =====================
Config.DOJ = {
    -- Job = Mindest-Rang
    Jobs = { doj = 0 },
    RequireDuty = true,  -- QBCore/Qbox: nur im Dienst
    Command = 'doj',     -- öffnet das Waffenschein-Menü
    Distance = 3.0,      -- Umkreis, in dem Bürger angezeigt werden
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
    -- Bürgeramt
    office_photo    = 'Passfoto erneuern',
    office_photo_d  = 'Neues Foto für alle deine eigenen Karten – $%d',
    office_apply    = '%s beantragen',
    office_price    = 'Gebühr: $%d',
    office_has      = 'Bereits vorhanden',
    office_doj      = 'Nur über das DOJ erhältlich',
    too_far         = 'Du bist zu weit entfernt.',
    not_available   = 'Diese Karte gibt es hier nicht.',
    already_have    = 'Du hast diese Karte bereits.',
    no_money        = 'Du hast nicht genug Geld.',
    no_cards        = 'Du hast keine eigenen Karten dabei.',
    photo_failed    = 'Das Foto konnte nicht gemacht werden.',
    photo_done      = 'Neues Passfoto für %d Karte(n) gespeichert.',
    paid            = 'Du hast $%d bezahlt.',
    -- DOJ
    no_permission   = 'Nur das DOJ kann Waffenscheine ausstellen.',
    no_players      = 'Kein Bürger in deiner Nähe.',
    doj_title       = 'DOJ – Waffenscheine',
    doj_issue       = '%s ausstellen',
    doj_revoke      = '%s entziehen',
    doj_issue_q     = '%s an %s ausstellen?',
    doj_revoke_q    = '%s von %s entziehen?',
    doj_issued      = '%s an %s ausgestellt.',
    doj_revoked     = '%s von %s entzogen.',
    doj_got         = 'Das DOJ hat dir einen %s ausgestellt.',
    doj_lost        = 'Das DOJ hat dir deinen %s entzogen.',
    not_issued      = 'Diese Karte ist ungültig (nicht vom DOJ ausgestellt).',
}
