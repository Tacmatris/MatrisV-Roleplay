Config = {}

Config.Command = 'aduty'                 -- startet den Admin-Dienst und öffnet das Menü, ohne Schrägstrich
Config.UnfreezeCommand = 'defreeze'      -- /defreeze [ID] lässt einen eingefrorenen Spieler wieder frei
Config.ServerName = 'MatrisV Roleplay'   -- Name im Menükopf

-- Wer das Menü öffnen darf und welche Discord-IDs die gesperrten Outfits bekommen: server/config.lua

-- ---------------------------------------------------------------------------
-- Outfits
-- ---------------------------------------------------------------------------
-- label      = Name im Menü
-- desc       = Text unter dem Menü, darf fehlen
-- restricted = true: nur für die Discord-IDs aus server/config.lua, alle anderen sehen "Nicht Verfügbar"
-- male       = Kleidung für männliche Figuren, female = für weibliche
--
-- Jedes Teil ist {Nummer, Farbe}. Was nicht dasteht, bleibt so, wie es die Figur gerade trägt.
--   Kleidung: mask, arms, pants, bag, shoes, accessory, shirt, vest, decals, jacket
--   Zubehör:  hat, glasses, ears, watch, bracelet   ({-1, 0} = nichts)
--
-- Eigenes Outfit eintragen: im Spiel anziehen, /aduty kopieren eingeben und hier einfügen.
Config.Outfits = {
    {
        label = 'Admin-Outfit 1',
        desc = 'Für alle Admins.',
        male = {
            mask = {0, 0}, arms = {31, 0}, pants = {77, 0}, bag = {0, 0}, shoes = {55, 0},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {178, 0},
            hat = {-1, 0}, glasses = {-1, 0},
        },
        female = {
            mask = {0, 0}, arms = {36, 0}, pants = {79, 0}, bag = {0, 0}, shoes = {58, 0},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {180, 0},
            hat = {-1, 0}, glasses = {-1, 0},
        },
    },
    {
        label = 'Admin-Outfit 2',
        desc = 'Für alle Admins.',
        male = {
            mask = {0, 0}, arms = {31, 0}, pants = {77, 1}, bag = {0, 0}, shoes = {55, 1},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {178, 1},
            hat = {-1, 0}, glasses = {-1, 0},
        },
        female = {
            mask = {0, 0}, arms = {36, 0}, pants = {79, 1}, bag = {0, 0}, shoes = {58, 1},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {180, 1},
            hat = {-1, 0}, glasses = {-1, 0},
        },
    },
    {
        label = 'Admin-Outfit 3',
        restricted = true,
        male = {
            mask = {0, 0}, arms = {31, 0}, pants = {77, 2}, bag = {0, 0}, shoes = {55, 2},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {178, 2},
            hat = {-1, 0}, glasses = {-1, 0},
        },
        female = {
            mask = {0, 0}, arms = {36, 0}, pants = {79, 2}, bag = {0, 0}, shoes = {58, 2},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {180, 2},
            hat = {-1, 0}, glasses = {-1, 0},
        },
    },
    {
        label = 'Admin-Outfit 4',
        restricted = true,
        male = {
            mask = {0, 0}, arms = {31, 0}, pants = {77, 3}, bag = {0, 0}, shoes = {55, 3},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {178, 3},
            hat = {-1, 0}, glasses = {-1, 0},
        },
        female = {
            mask = {0, 0}, arms = {36, 0}, pants = {79, 3}, bag = {0, 0}, shoes = {58, 3},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {180, 3},
            hat = {-1, 0}, glasses = {-1, 0},
        },
    },
    {
        label = 'Admin-Outfit 5',
        restricted = true,
        male = {
            mask = {0, 0}, arms = {31, 0}, pants = {77, 4}, bag = {0, 0}, shoes = {55, 4},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {178, 4},
            hat = {-1, 0}, glasses = {-1, 0},
        },
        female = {
            mask = {0, 0}, arms = {36, 0}, pants = {79, 4}, bag = {0, 0}, shoes = {58, 4},
            accessory = {0, 0}, shirt = {15, 0}, vest = {0, 0}, decals = {0, 0}, jacket = {180, 4},
            hat = {-1, 0}, glasses = {-1, 0},
        },
    },
}

-- ---------------------------------------------------------------------------
-- Lackierungen, im Menü mit links und rechts wählbar
-- ---------------------------------------------------------------------------
-- label              = Name im Menü
-- primary, secondary = GTA-Farbnummer oder eigene Farbe als {Rot, Grün, Blau}
-- matte              = true: eigene Farbe matt statt glänzend
-- pearl, wheels      = Perleffekt und Felgenfarbe als GTA-Farbnummer, dürfen fehlen
-- livery             = Folierung vom Fahrzeug, 1 = die erste, darf fehlen
Config.Paints = {
    { label = 'MatrisV',      primary = {255, 99, 110}, secondary = {36, 12, 38}, wheels = 0 },
    { label = 'Schwarz',      primary = 0,   secondary = 0,   wheels = 0 },
    { label = 'Mattschwarz',  primary = 12,  secondary = 12,  wheels = 12 },
    { label = 'Weiß',         primary = 111, secondary = 111, wheels = 0 },
    { label = 'Dunkelrot',    primary = {110, 8, 20}, secondary = {110, 8, 20}, wheels = 0 },
    { label = 'Nachtblau',    primary = {14, 24, 74}, secondary = {14, 24, 74}, wheels = 0 },
    { label = 'Chrom',        primary = 120, secondary = 120, wheels = 120 },
    { label = 'Gold',         primary = 158, secondary = 158, wheels = 158 },
}

-- ---------------------------------------------------------------------------
-- Fahrzeuge
-- ---------------------------------------------------------------------------
-- label  = Name im Menü
-- model  = Spawnname
-- type   = 'automobile' (Standard, auch Quads), 'bike', 'heli', 'plane' oder 'boat'. Muss zum Modell passen.
-- pursuit = true: damit kann man Spieler per Sirene anhalten. Das Fahrzeug braucht dafür selbst Blaulicht.
-- paint  = Nummer der Lackierung, die zuerst angezeigt wird (Standard 1)
-- paints = eigene Liste nur für dieses Fahrzeug, gleicher Aufbau wie Config.Paints. Zum Beispiel für Folierungen:
--          paints = { { label = 'Admin-Folierung', primary = 111, secondary = 111, livery = 1 } }
Config.Vehicles = {
    { label = 'Homeland Security Limousine', model = 'fbi', pursuit = true, paint = 2 },
    { label = 'Homeland Security SUV', model = 'fbi2', pursuit = true, paint = 2 },
    { label = 'Admin-Limousine',  model = 'jugular' },
    { label = 'Admin-SUV',        model = 'toros' },
    { label = 'Admin-Geländewagen', model = 'dubsta3', paint = 3 },
    { label = 'Admin-Motorrad',   model = 'bf400', type = 'bike' },
    { label = 'Admin-Helikopter', model = 'buzzard2', type = 'heli', paint = 2 },
}

Config.Plate = 'ADMIN'           -- Kennzeichen, dahinter steht die Spieler-ID. Höchstens 8 Zeichen zusammen.
Config.BulletproofTires = true   -- Reifen platzen nicht
Config.WindowTint = 1            -- 0 = keine Tönung, 1 = schwarz, 2 = dunkel, 3 = leicht

-- Tank und Schlüssel, die auf dem Client vergeben werden. Schlüssel auf dem Server: server/config.lua
Config.OnVehicleSpawned = function(vehicle, plate)
    if GetResourceState('wasabi_carlock') == 'started' then
        exports.wasabi_carlock:GiveKey(plate)
    elseif GetResourceState('MrNewbVehicleKeys') == 'started' then
        exports.MrNewbVehicleKeys:GiveKeys(vehicle)
    end

    SetVehicleFuelLevel(vehicle, 100.0)
    Entity(vehicle).state:set('fuel', 100.0, true) -- ox_fuel
    if GetResourceState('LegacyFuel') == 'started' then
        exports.LegacyFuel:SetFuel(vehicle, 100.0)
    end
end

-- ---------------------------------------------------------------------------
-- Anhalten per Sirene
-- ---------------------------------------------------------------------------
-- Fährt ein Admin im Dienst mit Sirene in einem Fahrzeug mit pursuit = true hinter einem Spieler, bekommt der
-- Fahrer die Nachricht und den Timer. Wer bis zum Ende nicht anhält, wird stillgelegt.
Config.Pursuit = {
    seconds = 10,       -- Zeit zum Anhalten
    range = 40.0,       -- so weit darf der Admin höchstens dahinter sein, in Metern
    behind = 1.5,       -- so viele Sekunden muss der Admin dahinter fahren, damit es im Gegenverkehr nicht auslöst
    minSpeed = 10,      -- stehende und langsamere Spieler bekommen keine Nachricht, in km/h
    cooldown = 5,       -- nach dem Anhalten so viele Sekunden Pause, bevor derselbe Spieler wieder dran ist
}

-- ---------------------------------------------------------------------------
-- Texte
-- ---------------------------------------------------------------------------
Config.Texts = {
    title = 'Admin-Dienst',

    duty_start = 'Admin-Dienst gestartet. Du bist unverwundbar.',
    duty_end = 'Admin-Dienst beendet',
    duty_end_button = 'Dienst beenden',
    duty_end_desc = 'Eigene Kleidung zurück, Adminfahrzeug weg, alle Adminrechte aus.',
    duty_end_moving = 'Erst landen und anhalten, dann den Dienst beenden',
    duty_first = 'Starte zuerst den Admin-Dienst mit /%s',
    duty_blocked = 'Das geht nicht, solange dich ein Admin anhält',

    -- Die Kacheln
    vehicles = 'Adminfahrzeuge',
    vehicles_info = '%s Fahrzeuge',
    vehicles_desc = 'Voll getunt und direkt in der gewählten Lackierung.',
    outfits = 'Outfits',
    outfits_info = '%s Outfits',
    outfits_desc = 'Admin-Outfit anziehen oder zurück zur eigenen Kleidung.',

    blips = 'Blips',
    blips_desc = 'Zeigt alle Spieler auf der Karte.',
    names = 'Names',
    names_desc = 'Zeigt Name und ID über Spielern in deiner Nähe.',
    on = 'An',
    off = 'Aus',

    vehicle_desc = 'Links und rechts wählt die Lackierung, Enter holt das Fahrzeug.',
    vehicle_remove = 'Fahrzeug entfernen',
    vehicle_remove_desc = 'Löscht dein aktuelles Adminfahrzeug.',
    vehicle_removed = 'Dein Adminfahrzeug ist entfernt',
    vehicle_leave = 'Steig zuerst aus deinem Fahrzeug aus',
    vehicle_unknown = 'Das Modell "%s" gibt es auf dem Server nicht',
    vehicle_failed = 'Das Fahrzeug konnte nicht geladen werden. Versuch es noch einmal.',

    outfit_locked = 'Nicht Verfügbar',
    outfit_locked_desc = 'Dieses Outfit ist nur für bestimmte Admins freigegeben.',
    outfit_worn = 'Angezogen',
    outfit_own = 'Eigene Kleidung',
    outfit_own_desc = 'Zieht wieder an, was du vorher getragen hast.',
    outfit_no_model = 'Für deine Figur ist bei diesem Outfit nichts eingetragen',
    outfit_missing = 'Ein Teil dieses Outfits gibt es nicht. Welches, steht in der F8-Konsole.',

    copied = 'Kleidung kopiert. Füge sie in der config.lua beim Outfit ein.',
    copy_wrong_ped = 'Das geht nur mit einer normalen männlichen oder weiblichen Figur',

    -- Nachricht beim Spieler. %s = Sekunden aus Config.Pursuit.seconds
    stop_sender = 'Homeland Security',
    stop_message = 'Ein Admin ist hinter dir. Fahr rechts ran, du hast %s Sekunden, ansonsten wirst du stillgelegt.',
    stop_timer = 'Fahr rechts ran',
    stop_done = 'Bleib stehen und warte auf den Admin',
    stop_cancelled = 'Du kannst weiterfahren',

    -- Nachrichten beim Admin. %s = Name und ID des Spielers
    admin_stop = '%s hat %s Sekunden zum Anhalten',
    admin_stopped = '%s hat angehalten',
    admin_frozen = '%s ist eingefroren. Freilassen: /%s %s',
    admin_unfrozen = '%s ist wieder frei',
    admin_left = '%s hat den Server verlassen, während er eingefroren war',

    freeze = 'Freeze',
    unfreeze = 'Unfreeze',
    frozen = 'Ein Admin hat dich stillgelegt',
    unfrozen = 'Du bist wieder frei',
    freeze_far = 'Du bist zu weit weg',
    freeze_admin = 'Admins im Dienst kannst du nicht einfrieren',
    unfreeze_usage = 'So geht es: /%s [ID]',
    unfreeze_none = 'Dieser Spieler ist nicht eingefroren',

    no_permission = 'Das ist nur für Admins',
    dead = 'Das geht nicht, solange du bewusstlos bist',
}
