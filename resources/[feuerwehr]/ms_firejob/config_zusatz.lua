-- Einstellungen für echte Unfälle, Fuhrpark und Kasse, Einsatzberichte, Hydrantenkarte und Durchsagen.
-- Eigene Datei, damit eine angepasste config.lua bei einem Update liegen bleiben kann.

-- ---------------------------------------------------------------------------
-- Echte Unfälle: Nach einem schweren Crash klemmen Spieler im Auto fest, bis die Feuerwehr sie befreit
-- ---------------------------------------------------------------------------
Config.Crash = {
    enabled = true,
    minSpeed = 90,             -- km/h vor dem Aufprall
    minDrop = 65,              -- so viele km/h muss der Aufprall auf einen Schlag wegnehmen
    chance = 0.6,              -- 0 bis 1, gilt für alle im Fahrzeug zusammen
    minOnDuty = 1,             -- so viele Feuerwehrleute müssen im Dienst sein, sonst klemmt niemand fest
    maxMinutes = 10,           -- danach kann man sich selbst befreien. Geht auch sofort, wenn niemand mehr im Dienst ist.
    cooldown = 30,             -- Minuten, bis dieselbe Person wieder festklemmen kann
    ignoreJobs = {},           -- zum Beispiel { 'police', 'ambulance' }: klemmen nie fest
    alarmDelay = 5,            -- Sekunden bis zum Alarm
    sceneRadius = 60.0,        -- mehrere Autos in diesem Umkreis sind ein Einsatz
    reward = 250,              -- je Person, die mitgeholfen hat (Konto wie Config.Scenarios.account)
}

-- ---------------------------------------------------------------------------
-- Fuhrpark: Fahrzeuge kauft die Leitung aus der Fraktionskasse, wie bei ms_police. Preise stehen in Config.Garage.vehicles
-- (price, fehlt er, ist das Fahrzeug kostenlos). Braucht oxmysql. Ohne oxmysql stehen alle Fahrzeuge aus der Config bereit.
-- ---------------------------------------------------------------------------
Config.Fleet = {
    enabled = true,            -- false = alle Fahrzeuge aus Config.Garage.vehicles stehen ohne Kauf bereit
    treasury = 'auto',         -- 'auto' = die erste Kasse, die es gibt: ms_frakkonto, society_<job> (esx_addonaccount), Renewed-Banking, qb-banking
                               -- oder fest: 'ms_frakkonto' | 'esx' | 'renewed' | 'qb'
    buyers = {},               -- [Jobname] = Rang, ab dem man kaufen und verkaufen darf. Fehlt der Job: Chef-Ränge und der höchste Rang.
    bossGrades = { 'boss' },   -- ESX: Name der Chef-Ränge in job_grades
    sellShare = 0.5,           -- so viel vom Kaufpreis geht beim Verkauf zurück in die Kasse
}

-- ---------------------------------------------------------------------------
-- Einsatzberichte und Statistik (braucht oxmysql). Berichte entstehen von selbst, sobald jemand am Einsatz beteiligt war.
-- ---------------------------------------------------------------------------
Config.Reports = {
    enabled = true,
    keepDays = 180,            -- ältere Berichte löscht das Script beim Start, 0 = nie
    presentRadius = 300.0,     -- "Am Einsatzort" zählt nur in diesem Umkreis
    maxText = 2000,            -- Zeichen im freien Text
}

-- ---------------------------------------------------------------------------
-- Hydrantenkarte (/hydranten). GTA verrät nicht, wo die Hydranten stehen. Wer im Dienst an einem vorbeikommt, trägt ihn von
-- selbst ein. Gespeichert in data/hydrants.json.
-- ---------------------------------------------------------------------------
Config.Hydrants = {
    enabled = true,
    max = 3000,
    maxBlips = 600,            -- so viele zeigt die Karte höchstens, die nächsten zuerst
    blip = { sprite = 1, colour = 3, scale = 0.45 },
}

-- ---------------------------------------------------------------------------
-- Gesprochene Durchsage nach dem Gong. Die Dateien liegen in web/voice (.ogg). Eigene Stimme: Dateien ersetzen, Namen behalten.
-- ---------------------------------------------------------------------------
Config.Announcement = {
    enabled = true,
    volume = 0.9,
    pager = true,              -- auch der Melder spricht, mit Funkklang
    groups = { A = 'zug_a', B = 'zug_b', all = 'vollalarm' },
    otherGroup = 'achtung',    -- für eigene Löschzüge ohne Datei
    urgent = 'prio',           -- wird bei Priorität 1 angehängt, false = nie
    -- Einsatzart oder Stichwort vom Alarm-Terminal = Datei. Ohne Eintrag kommt nur der erste Teil.
    keywords = {
        fire = 'brand', rescue_fire = 'brand_menschen', accident = 'unfall', tree = 'baum', oil = 'oelspur', hazmat = 'gefahrgut', cat = 'katze', crane = 'kran',
        hiker = 'wanderer', bma = 'bma',
        ['Brand klein'] = 'brand_klein', ['Brand Gebäude'] = 'brand_gebaeude', ['Verkehrsunfall, Person eingeklemmt'] = 'unfall', ['Gefahrgut'] = 'gefahrgut',
        ['Technische Hilfe'] = 'technik', ['Tierrettung'] = 'tier',
    },
}
