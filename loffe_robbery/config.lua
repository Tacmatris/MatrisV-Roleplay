Config = {}

Config.Locale = 'de' -- 'de', 'en', 'nl', 'sv' oder 'custom' (fehlende Texte werden aus 'en' genommen)

-- Wer darf /storerobcreator benutzen? ESX-Gruppen ...
Config.AdminGroups = { 'admin', 'superadmin' }
-- ... oder dieses ACE-Recht (server.cfg: add_ace group.admin loffe_robbery.creator allow)
Config.AdminAce = 'loffe_robbery.creator'

-- Jobs, die als Polizei zählen, alarmiert werden und selbst nicht ausrauben können
Config.PoliceJobs = { 'police' }

Config.Shopkeeper = 416176080 -- Hash des Verkäufer-Peds (mp_m_shopkeep_01)

-- Bekannte Kassenmodelle. Der Creator rastet auf diese ein, andere Objekte lassen sich trotzdem anvisieren.
-- Rechts steht das Modell der aufgebrochenen Kasse, false = Kasse bleibt optisch heil.
Config.Registers = {
    ['prop_till_01'] = 'prop_till_01_dam',
    ['prop_till_02'] = false,
    ['prop_till_03'] = false
}

Config.Safe = {
    window = 10,         -- Minuten nach Beginn des Überfalls, in denen der Tresor geknackt werden kann
    retryDelay = 30,     -- Sekunden Sperre, nachdem jemand am Tresor gescheitert ist
    lockpickItem = false, -- z.B. 'lockpick': wird zum Lockpicken benötigt, abgebrochene Dietriche werden entfernt

    -- Tresormodelle, die im Creator zur Auswahl stehen
    models = {
        { model = 'prop_ld_int_safe_01', label = 'Kleiner Tresor' },
        { model = 'p_v_43_safe_s', label = 'Großer Tresor' }
    },

    -- Schwierigkeitsgrade
    -- lockpick: stages = Anzahl Stifte, tolerance = Trefferbereich in Grad, picks = Dietriche
    -- dial:     numbers = Anzahl Zahlen, tolerance = erlaubte Abweichung, mistakes = erlaubte Fehler
    difficulty = {
        easy   = { lockpick = { stages = 2, tolerance = 14, picks = 5 }, dial = { numbers = 3, tolerance = 2, mistakes = 5 } },
        medium = { lockpick = { stages = 3, tolerance = 9,  picks = 4 }, dial = { numbers = 3, tolerance = 1, mistakes = 4 } },
        hard   = { lockpick = { stages = 4, tolerance = 6,  picks = 3 }, dial = { numbers = 4, tolerance = 1, mistakes = 3 } }
    }
}

-- Startbestand: wird NUR übernommen, solange es noch keine stores.json gibt.
-- Danach werden alle Läden über /storerobcreator verwaltet.
Config.Shops = {
    { coords = vector3(24.03, -1345.63, 28.52), heading = 266.0, money = { 5000, 15000 }, cops = 1, blip = true, name = '7/11', cooldown = 30 },
    { coords = vector3(-705.73, -914.91, 18.24), heading = 91.0, money = { 7500, 20000 }, cops = 1, blip = true, name = '7/11', cooldown = 30 }
}

Translation = {
    ['de'] = {
        ['shopkeeper'] = 'Verkäufer',
        ['robbed'] = 'Ich wurde gerade ausgeraubt und habe ~r~kein ~w~Geld mehr!',
        ['cashrecieved'] = 'Du hast erbeutet:',
        ['currency'] = '$',
        ['no_cops'] = 'Es sind ~r~nicht~w~ genug Polizisten im Dienst!',
        ['cop_msg'] = 'Die Überwachungskamera hat ein Foto des Täters aufgenommen!',
        ['set_waypoint'] = 'Wegpunkt zum Laden setzen',
        ['hide_box'] = 'Hinweis schließen',
        ['robbery'] = 'Laufender Überfall',
        ['walked_too_far'] = 'Du hast dich zu weit entfernt!',
        ['safe_lockpick'] = 'Tresor mit Dietrich knacken',
        ['safe_dial'] = 'Zahlenrad drehen',
        ['safe_take'] = 'Tresor ausräumen',
        ['safe_secured'] = 'Der Tresor ist alarmgesichert. Überfall zuerst den Verkäufer.',
        ['safe_empty'] = 'Der Tresor ist leer.',
        ['safe_expired'] = 'Das Zeitschloss ist zugefallen. Hier geht nichts mehr.',
        ['safe_busy'] = 'Jemand arbeitet bereits an diesem Tresor.',
        ['safe_blocked'] = 'Das Schloss klemmt. Warte noch %s Sekunden.',
        ['safe_no_item'] = 'Du brauchst einen Dietrich.',
        ['safe_failed'] = 'Du bist am Tresor gescheitert.',
        ['safe_full'] = 'Du kannst nicht alles tragen. Der Rest liegt noch im Tresor.',
        ['black_money'] = 'Schwarzgeld',
        ['ui_lockpick_title'] = 'Schloss knacken',
        ['ui_lockpick_help'] = 'Maus bewegen, um den Dietrich zu drehen. Linke Maustaste halten, um das Schloss zu drehen.',
        ['ui_picks'] = 'Dietriche',
        ['ui_pins'] = 'Stifte',
        ['ui_dial_title'] = 'Zahlenkombination',
        ['ui_dial_right'] = 'Rechts herum drehen, bis es klackt',
        ['ui_dial_left'] = 'Links herum drehen, bis es klackt',
        ['ui_dial_help'] = 'Rad mit der Maus ziehen oder Mausrad benutzen. Nach dem Klacken die Richtung wechseln.',
        ['ui_dial_last'] = 'Nach dem letzten Klacken den Griff ziehen.',
        ['ui_dial_handle'] = 'Griff ziehen',
        ['ui_mistakes'] = 'Versuche übrig',
        ['ui_cancel'] = 'Esc zum Abbrechen'
    },
    ['en'] = {
        ['shopkeeper'] = 'shopkeeper',
        ['robbed'] = "I was just robbed and ~r~don't ~w~have any money left!",
        ['cashrecieved'] = 'You got:',
        ['currency'] = '$',
        ['no_cops'] = 'There are ~r~not~w~ enough cops online!',
        ['cop_msg'] = 'We have sent a photo of the robber taken by the CCTV camera!',
        ['set_waypoint'] = 'Set waypoint to the store',
        ['hide_box'] = 'Close this box',
        ['robbery'] = 'Robbery in progress',
        ['walked_too_far'] = 'You walked too far away!',
        ['safe_lockpick'] = 'Pick the safe lock',
        ['safe_dial'] = 'Turn the dial',
        ['safe_take'] = 'Empty the safe',
        ['safe_secured'] = 'The safe is alarmed. Rob the shopkeeper first.',
        ['safe_empty'] = 'The safe is empty.',
        ['safe_expired'] = 'The time lock has engaged. Nothing more to do here.',
        ['safe_busy'] = 'Someone is already working on this safe.',
        ['safe_blocked'] = 'The lock is jammed. Wait %s more seconds.',
        ['safe_no_item'] = 'You need a lockpick.',
        ['safe_failed'] = 'You failed to crack the safe.',
        ['safe_full'] = "You can't carry everything. The rest is still in the safe.",
        ['black_money'] = 'Dirty money',
        ['ui_lockpick_title'] = 'Pick the lock',
        ['ui_lockpick_help'] = 'Move the mouse to rotate the pick. Hold the left mouse button to turn the lock.',
        ['ui_picks'] = 'Picks',
        ['ui_pins'] = 'Pins',
        ['ui_dial_title'] = 'Combination',
        ['ui_dial_right'] = 'Turn right until it clunks',
        ['ui_dial_left'] = 'Turn left until it clunks',
        ['ui_dial_help'] = 'Drag the dial or use the scroll wheel. Change direction after each clunk.',
        ['ui_dial_last'] = 'After the last clunk, pull the handle.',
        ['ui_dial_handle'] = 'Pull handle',
        ['ui_mistakes'] = 'Attempts left',
        ['ui_cancel'] = 'Esc to cancel'
    },
    ['nl'] = {
        ['shopkeeper'] = 'winkelier',
        ['robbed'] = 'Ik ben net beroofd en ik heb ~r~geen ~w~geld meer over!',
        ['cashrecieved'] = 'Je hebt:',
        ['currency'] = '$',
        ['no_cops'] = 'Er zijn ~r~niet ~w~genoeg agenten online!',
        ['cop_msg'] = 'We hebben een foto van de overvaller gestuurd die genomen is door de CCTV camera!',
        ['set_waypoint'] = 'Stel een waypoint in naar de winkel',
        ['hide_box'] = 'Sluit deze doos',
        ['robbery'] = 'Overval gaande',
        ['walked_too_far'] = 'Je bent te ver weg gelopen!'
    },
    ['sv'] = {
        ['shopkeeper'] = 'butiksbiträde',
        ['robbed'] = 'Jag blev precis rånad och har inga pengar kvar!',
        ['cashrecieved'] = 'Du fick:',
        ['currency'] = 'SEK',
        ['no_cops'] = 'Det är inte tillräckligt med poliser online!',
        ['cop_msg'] = 'Vi har skickat en bild på rånaren från övervakningskamerorna!',
        ['set_waypoint'] = 'Sätt GPS punkt på butiken',
        ['hide_box'] = 'Stäng denna rutan',
        ['robbery'] = 'Pågående butiksrån',
        ['walked_too_far'] = 'Du gick för långt bort!'
    },
    ['custom'] = {} -- eigene Übersetzung: Schlüssel aus 'en' kopieren und anpassen
}
