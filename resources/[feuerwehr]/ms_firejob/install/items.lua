-- Alle Items der Feuerwehr für ox_inventory/data/items.lua. Den Block unten in die Tabelle kopieren (nicht die ganze Datei),
-- danach ox_inventory und ms_firejob neu starten.
--
-- Die letzten beiden, jaws_of_life und evidence_bag, gibt es auf MatrisV schon. Nur einfügen, wenn sie bei euch fehlen.
-- Für Bilder: PNG mit dem Itemnamen nach ox_inventory/web/images legen, zum Beispiel hose_b.png.
return {
    -- Wasser
    ['hose_b'] = { label = 'B-Schlauch', weight = 3000, stack = true, close = true, description = 'Druckschlauch vom Fahrzeug oder Hydranten zum Verteiler' },
    ['hose_c'] = { label = 'C-Schlauch', weight = 1800, stack = true, close = true, description = 'Angriffsleitung für das Strahlrohr' },
    ['suction_hose'] = { label = 'Saugschlauch', weight = 4000, stack = true, close = true, description = 'Wasserentnahme aus Seen, Flüssen und dem Meer' },
    ['fire_nozzle'] = { label = 'Strahlrohr', weight = 1500, stack = true, close = true, description = 'Ohne Strahlrohr kommt kein Wasser' },
    ['hose_distributor'] = { label = 'Verteiler', weight = 4000, stack = true, close = true, description = 'Aus einer B-Leitung werden zwei C-Leitungen', client = { export = 'ms_firejob.useItem' } },

    -- Atemschutz und Schutzkleidung. stack = false, weil jede Flasche ihren eigenen Druck hat.
    ['scba'] = { label = 'Pressluftatmer', weight = 8000, stack = false, close = true, description = 'Benutzen zum An- und Ablegen', client = { export = 'ms_firejob.useItem' } },
    ['scba_bottle'] = { label = 'PA-Flasche', weight = 5000, stack = false, close = true, description = 'Benutzen, um die Flasche am Rücken zu tauschen', client = { export = 'ms_firejob.useItem' } },
    ['scba_board'] = { label = 'Überwachungstafel', weight = 600, stack = true, close = true, description = 'Atemschutzüberwachung für die Einsatzleitung', client = { export = 'ms_firejob.useItem' } },
    ['abc_suit'] = { label = 'ABC-Schutzanzug', weight = 4000, stack = true, close = true, description = 'Benutzen zum An- und Ausziehen', client = { export = 'ms_firejob.useItem' } },

    -- Technische Hilfe
    ['hydraulic_spreader'] = { label = 'Hydraulischer Spreizer', weight = 9000, stack = true, close = true, description = 'Drückt Fahrzeugtüren auf' },
    ['vehicle_stabilisers'] = { label = 'Stabilisatoren', weight = 5000, stack = true, close = true, description = 'Sichern ein Unfallfahrzeug' },
    ['fire_chainsaw'] = { label = 'Motorsäge', weight = 7000, stack = true, close = true, description = 'Für Bäume auf der Straße' },
    ['oil_binder'] = { label = 'Ölbindemittel', weight = 2500, stack = true, close = true },
    ['rescue_rope'] = { label = 'Rettungsseil mit Gurt', weight = 3000, stack = true, close = true, description = 'Höhenrettung und Sichern von Verletzten' },
    ['animal_carrier'] = { label = 'Tierbox', weight = 2000, stack = true, close = true },
    ['fire_medkit'] = { label = 'Sanitätstasche', weight = 1500, stack = true, close = true, description = 'Erstversorgung an der Einsatzstelle' },

    -- Gefahrgut
    ['gas_detector'] = { label = 'Gasmessgerät', weight = 800, stack = true, close = true },
    ['leak_kit'] = { label = 'Leckdichtset', weight = 3000, stack = true, close = true },
    ['chem_binder'] = { label = 'Chemikalienbinder', weight = 2500, stack = true, close = true },
    ['decon_tent'] = { label = 'Dekontaminations-Zelt', weight = 9000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },

    -- Zum Aufstellen
    ['barrier_tape'] = { label = 'Sperrzone', weight = 500, stack = true, close = true, description = 'Richtet eine Sperrzone ein', client = { export = 'ms_firejob.useItem' } },
    ['fire_cone'] = { label = 'Leitkegel', weight = 500, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },
    ['fire_light'] = { label = 'Lichtmast', weight = 6000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },
    ['fire_fan'] = { label = 'Überdrucklüfter', weight = 9000, stack = true, close = true, description = 'Drückt Rauch aus dem Gebäude', client = { export = 'ms_firejob.useItem' } },

    -- Ermittlung und Alarmierung
    ['forensics_kit'] = { label = 'Forensik-Koffer', weight = 3000, stack = true, close = true, description = 'Brandursache feststellen' },
    ['fire_pager'] = { label = 'Funkmeldeempfänger', weight = 150, stack = true, close = true, description = 'Piept bei Alarm, benutzen öffnet die Einsatzliste', client = { export = 'ms_firejob.useItem' } },

    -- Rettungsdienst: nur Feuerwehr und Rettungsdienst können sie benutzen
    ['stretcher'] = { label = 'Trage', weight = 10000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },
    ['wheelchair'] = { label = 'Rollstuhl', weight = 8000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },
    ['crutch'] = { label = 'Krücken', weight = 1000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },

    -- Brandstiftung, für alle Spieler
    ['fire_accelerant'] = { label = 'Brandbeschleuniger', weight = 3000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },

    -- Auf MatrisV schon vorhanden
    ['jaws_of_life'] = { label = 'Rettungsschere', weight = 6000, stack = true, close = true },
    ['evidence_bag'] = { label = 'Beweismittelbeutel', weight = 200, stack = true, close = true },
}
