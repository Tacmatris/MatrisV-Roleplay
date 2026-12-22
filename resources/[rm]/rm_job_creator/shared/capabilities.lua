--[[
    rm_job_creator :: shared/capabilities.lua
    Zentraler Capability-Katalog (Single Source of Truth fuer ALLE Module).
    Module koennen zur Laufzeit weitere registrieren: exports.rm_job_creator:RegisterCapability(name, meta)

    Namensschema: <modul>.<aktion>
    meta:
      label     Anzeigename (Admin-UI)
      category  Gruppierung
      risk      'low' | 'medium' | 'high' | 'critical'  (critical ohne Gegenzeichnung -> Konflikt-Warnung)
      immunity  Immunitaets-Schluessel, gegen den das Ziel geschuetzt sein kann (arrest/search/fine/seize/detain)
      params    zusaetzliche, capability-spezifische Parameter (Schema fuer die Admin-UI)
      economic  true = Wirtschaftseingriff (benoetigt Limits)
]]

-- Gemeinsame Parameter, die JEDE Capability-Vergabe tragen kann
CapabilityCommonParams = {
    offduty             = { type = 'bool',   label = 'Auch ausser Dienst nutzbar' },
    undercover_ok       = { type = 'bool',   label = 'Im Undercover-Modus nutzbar' },
    zones               = { type = 'zones',  label = 'Nur in Zonen (ueberschreibt Zustaendigkeit)' },
    ignore_jurisdiction = { type = 'bool',   label = 'Zustaendigkeitsgebiet ignorieren' },
    weather             = { type = 'weather',label = 'Wetter-Regeln {forbid=[..], minTemp, maxTemp}' },
    hours               = { type = 'hours',  label = 'Spielzeit-Fenster {from, to}' },
    min_escalation      = { type = 'int',    label = 'Mindest-Eskalationsstufe', min = 0, max = 5 },
    requires_mentor     = { type = 'bool',   label = 'In Probezeit nur mit Mentor in der Naehe' },
    signoff             = { type = 'bool',   label = 'Zwei-Personen-Freigabe noetig' },
    signoff_min_grade   = { type = 'int',    label = 'Freigabe ab Rang', min = 0, max = 50 },
    signoff_count       = { type = 'int',    label = 'Anzahl Freigaben', min = 1, max = 3 },
    signoff_radius      = { type = 'num',    label = 'Freigebender muss in Reichweite sein (m)', min = 0, max = 500 },
    signoff_job         = { type = 'key',    label = 'Freigabe durch anderen Job (z.B. judge)' },
    max_uses            = { type = 'quota',  label = 'Nutzungs-Quote {count, per=hour|day|week}' },
    delegable           = { type = 'bool',   label = 'Darf zeitweise delegiert werden' },
    skill               = { type = 'skill',  label = 'Skill-Check {difficulty=easy|medium|hard}' },
    max_amount          = { type = 'int',    label = 'Hoechstbetrag in Cent', min = 0 },
    max_percent         = { type = 'num',    label = 'Hoechstwert in Prozent', min = 0, max = 100 },
}

Capabilities = {
    -- Job-Verwaltung ---------------------------------------------------------
    ['job.hire']             = { label = 'Personal einstellen', category = 'job', risk = 'medium' },
    ['job.fire']             = { label = 'Kuendigen (mit Frist)', category = 'job', risk = 'medium' },
    ['job.fire_immediate']   = { label = 'Fristlos entlassen', category = 'job', risk = 'high' },
    ['job.promote']          = { label = 'Befoerdern/Degradieren', category = 'job', risk = 'medium' },
    ['job.promote_override'] = { label = 'Karrierepfad uebergehen', category = 'job', risk = 'high' },
    ['job.set_mentor']       = { label = 'Mentor zuweisen', category = 'job', risk = 'low' },
    ['job.view_members']     = { label = 'Mitgliederliste einsehen', category = 'job', risk = 'low' },
    ['job.funds_view']       = { label = 'Kasse einsehen', category = 'job', risk = 'low' },
    ['job.funds_deposit']    = { label = 'In Kasse einzahlen', category = 'job', risk = 'low' },
    ['job.funds_withdraw']   = { label = 'Aus Kasse entnehmen', category = 'job', risk = 'high', params = { max_amount = CapabilityCommonParams.max_amount } },
    ['job.manage_contracts'] = { label = 'Liefervertraege verwalten', category = 'job', risk = 'medium' },
    ['job.set_escalation']   = { label = 'Eskalationsstufe setzen', category = 'job', risk = 'high', params = { max_level = { type = 'int', label = 'Hoechste Stufe', min = 0, max = 5 } } },
    ['job.signoff_approve']  = { label = 'Gegenzeichnen / Veto', category = 'job', risk = 'medium' },
    ['job.undercover']       = { label = 'Undercover-Dienst', category = 'job', risk = 'high' },
    ['job.audit_view']       = { label = 'Audit-Flags einsehen/aufloesen', category = 'job', risk = 'medium' },
    ['job.storage']          = { label = 'Dienstlager nutzen', category = 'job', risk = 'low' },
    ['dept.manage']          = { label = 'Abteilung leiten (Unter-Jobs verwalten)', category = 'job', risk = 'high' },

    -- Gesetz (rm_law) ---------------------------------------------------------
    ['law.cuff']             = { label = 'Fesseln', category = 'law', risk = 'medium', immunity = 'detain' },
    ['law.escort']           = { label = 'Abfuehren', category = 'law', risk = 'medium', immunity = 'detain' },
    ['law.search']           = { label = 'Durchsuchen', category = 'law', risk = 'high', immunity = 'search',
        params = { level = { type = 'int', label = 'Durchsuchungsstufe (1 Abtasten, 2 Inventar, 3 Behaelter/Haus, 4 ohne Beschluss)', min = 1, max = 4 } } },
    ['law.search_warrantless'] = { label = 'Durchsuchung ohne Beschluss (Stufe 4)', category = 'law', risk = 'critical', immunity = 'search' },
    ['law.arrest']           = { label = 'Verhaften', category = 'law', risk = 'high', immunity = 'arrest' },
    ['law.jail']             = { label = 'Einsperren', category = 'law', risk = 'high', immunity = 'arrest',
        params = { max_minutes = { type = 'int', label = 'Max. Haftminuten', min = 1, max = 600 } } },
    ['law.fine']             = { label = 'Bussgeld verhaengen', category = 'law', risk = 'medium', immunity = 'fine', params = { max_amount = CapabilityCommonParams.max_amount } },
    ['law.seize']            = { label = 'Beschlagnahmen', category = 'law', risk = 'high', immunity = 'seize' },
    ['law.wanted_set']       = { label = 'Fahndung ausschreiben', category = 'law', risk = 'medium' },
    ['law.warrant_issue']    = { label = 'Haftbefehl ausstellen', category = 'law', risk = 'critical' },
    ['law.armory']           = { label = 'Waffenkammer', category = 'law', risk = 'high' },
    ['law.override_immunity']= { label = 'Immunitaet aufheben', category = 'law', risk = 'critical' },
    ['law.inspect_documents']= { label = 'Dokumente pruefen (Faelschungs-Check)', category = 'law', risk = 'low' },
    ['law.confiscate_license']={ label = 'Schein einziehen', category = 'law', risk = 'medium' },
    ['law.bounty_post']      = { label = 'Kopfgeld ausschreiben', category = 'law', risk = 'high', params = { max_amount = CapabilityCommonParams.max_amount } },
    ['law.posse']            = { label = 'Aufgebot (Hilfssheriff) bilden', category = 'law', risk = 'high' },
    ['law.k9']               = { label = 'Spuerhund einsetzen (Faehrte aufnehmen)', category = 'law', risk = 'medium' },

    -- Medizin (rm_doctor) -----------------------------------------------------
    ['medical.revive']       = { label = 'Wiederbeleben', category = 'medical', risk = 'medium' },
    ['medical.treat']        = { label = 'Behandeln', category = 'medical', risk = 'low' },
    ['medical.surgery']      = { label = 'Operieren', category = 'medical', risk = 'high' },
    ['medical.prescribe']    = { label = 'Rezepte ausstellen', category = 'medical', risk = 'medium' },
    ['medical.autopsy']      = { label = 'Obduktion (Gerichtsmedizin)', category = 'medical', risk = 'medium' },
    ['medical.death_certificate'] = { label = 'Totenschein ausstellen', category = 'medical', risk = 'medium' },
    ['medical.quarantine']   = { label = 'Quarantaene verhaengen', category = 'medical', risk = 'high', immunity = 'detain' },
    ['medical.inspect']      = { label = 'Gesundheits-Inspektion', category = 'medical', risk = 'low' },

    -- Wirtschaft / Verwaltung (rm_economy_jobs, rm_government, rm_banking) ------
    ['economy.set_tax']      = { label = 'Steuersatz aendern', category = 'economy', risk = 'critical', economic = true, params = { max_percent = CapabilityCommonParams.max_percent } },
    ['economy.price_cap']    = { label = 'Preisdeckel setzen', category = 'economy', risk = 'high', economic = true, params = { max_percent = CapabilityCommonParams.max_percent } },
    ['economy.subsidy']      = { label = 'Subvention zahlen', category = 'economy', risk = 'high', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['economy.freeze_account'] = { label = 'Konto einfrieren', category = 'economy', risk = 'critical', economic = true },
    ['economy.collect_tax']  = { label = 'Steuern eintreiben', category = 'economy', risk = 'medium', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['economy.customs_inspect'] = { label = 'Zoll-Kontrolle', category = 'economy', risk = 'medium', immunity = 'search' },
    ['economy.customs_fee']  = { label = 'Zollgebuehr erheben', category = 'economy', risk = 'medium', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['gov.issue_license']    = { label = 'Lizenzen/Scheine ausstellen', category = 'government', risk = 'medium' },
    ['gov.revoke_license']   = { label = 'Lizenzen entziehen', category = 'government', risk = 'high' },
    ['gov.treasury_withdraw']= { label = 'Stadtkasse entnehmen', category = 'government', risk = 'critical', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['gov.mayor']            = { label = 'Buergermeister-Befugnisse', category = 'government', risk = 'critical' },
    ['gov.treasury_view']    = { label = 'Stadtkasse/Haushalt einsehen', category = 'government', risk = 'low' },
    ['gov.tax_debt']         = { label = 'Steuerschulden stunden/erlassen', category = 'government', risk = 'high', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['bank.teller']          = { label = 'Bankschalter', category = 'bank', risk = 'medium' },
    ['bank.loan_approve']    = { label = 'Kredit genehmigen', category = 'bank', risk = 'high', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['bank.vault_open']      = { label = 'Tresor oeffnen', category = 'bank', risk = 'critical' },
    ['bank.manage']          = { label = 'Bank verwalten', category = 'bank', risk = 'high' },

    -- Produktion & Warenkreislauf (rm_economy_jobs) ---------------------------
    ['eco.logging']          = { label = 'Holz schlagen', category = 'economy', risk = 'low' },
    ['eco.mining']           = { label = 'Erz abbauen', category = 'economy', risk = 'low' },
    ['eco.farming']          = { label = 'Felder bestellen', category = 'economy', risk = 'low' },
    ['eco.sawmill']          = { label = 'Saegewerk bedienen', category = 'economy', risk = 'low' },
    ['eco.smelting']         = { label = 'Schmelze bedienen', category = 'economy', risk = 'low' },
    ['eco.milling']          = { label = 'Muehle bedienen', category = 'economy', risk = 'low' },
    ['eco.wholesale']        = { label = 'Grosseinkauf an der Warenboerse (Job-Kasse)', category = 'economy', risk = 'medium', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['eco.post_order']       = { label = 'Auftraege ausschreiben (Job-Kasse)', category = 'economy', risk = 'medium', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },

    -- Recht & Urkunden (rm_justice_crime, rm_church_legacy) ---------------------
    ['justice.judge']        = { label = 'Richten / Urteilen', category = 'justice', risk = 'critical' },
    ['justice.notary_seal']  = { label = 'Notarielles Siegel', category = 'justice', risk = 'high' },
    ['justice.testament_certify'] = { label = 'Testament beurkunden', category = 'justice', risk = 'high' },
    ['justice.pardon']       = { label = 'Begnadigen', category = 'justice', risk = 'critical' },
    ['justice.prosecute']    = { label = 'Anklage erheben', category = 'justice', risk = 'high' },
    ['justice.defend']       = { label = 'Verteidigen / Akteneinsicht', category = 'justice', risk = 'low' },
    ['justice.bail']         = { label = 'Kaution festsetzen', category = 'justice', risk = 'high', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['justice.clerk']        = { label = 'Gerichtskanzlei (Termine, Vorladungen)', category = 'justice', risk = 'medium' },
    ['church.funeral']       = { label = 'Beerdigung leiten', category = 'church', risk = 'low' },
    ['church.marry']         = { label = 'Trauung vollziehen', category = 'church', risk = 'low' },
    ['church.testament_witness'] = { label = 'Testament bezeugen', category = 'church', risk = 'medium' },

    -- Handel, Handwerk, Verkehr ------------------------------------------------
    ['shop.manage']          = { label = 'Laden verwalten', category = 'trade', risk = 'medium' },
    ['shop.restock']         = { label = 'Laden auffuellen', category = 'trade', risk = 'low' },
    ['shop.set_price']       = { label = 'Preise setzen', category = 'trade', risk = 'medium', params = { max_percent = CapabilityCommonParams.max_percent } },
    ['auction.host']         = { label = 'Auktion leiten', category = 'trade', risk = 'medium' },
    ['auction.hammer']       = { label = 'Zuschlag erteilen', category = 'trade', risk = 'high' },
    ['market.inspect']       = { label = 'Marktstaende kontrollieren', category = 'trade', risk = 'low' },
    ['market.remove_stall']  = { label = 'Marktstand abbauen lassen', category = 'trade', risk = 'medium' },
    ['smith.craft_weapon']   = { label = 'Waffen schmieden', category = 'craft', risk = 'high' },
    ['smith.craft_tool']     = { label = 'Werkzeug schmieden', category = 'craft', risk = 'low' },
    ['smith.horseshoe']      = { label = 'Hufbeschlag', category = 'craft', risk = 'low' },
    ['smith.repair']         = { label = 'Reparieren', category = 'craft', risk = 'low' },
    ['hunt.tan']             = { label = 'Gerben', category = 'craft', risk = 'low' },
    ['hunt.butcher']         = { label = 'Schlachten', category = 'craft', risk = 'low' },
    ['hunt.trap_license']    = { label = 'Fallen-Lizenz pruefen', category = 'craft', risk = 'low' },
    ['stable.manage']        = { label = 'Stall verwalten', category = 'animals', risk = 'medium' },
    ['stable.care']          = { label = 'Stallarbeit (fremde Pferde versorgen)', category = 'animals', risk = 'low' },
    ['stable.trade']         = { label = 'Pferdeankauf (Job-Kasse)', category = 'animals', risk = 'medium', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['vet.treat']            = { label = 'Tiere behandeln', category = 'animals', risk = 'low' },
    ['vet.breed_certify']    = { label = 'Zucht zertifizieren', category = 'animals', risk = 'medium' },
    ['vet.bill']             = { label = 'Tierarztrechnung stellen', category = 'animals', risk = 'low', params = { max_amount = CapabilityCommonParams.max_amount } },
    ['wrangler.capture']     = { label = 'Wildpferde fangen', category = 'animals', risk = 'low' },
    ['wrangler.break']       = { label = 'Pferde zureiten', category = 'animals', risk = 'low' },
    ['companion.train']      = { label = 'Hunde ausbilden (fremde Tiere)', category = 'animals', risk = 'low' },
    ['rail.conduct']         = { label = 'Zug fuehren & Fahrkarten pruefen', category = 'transport', risk = 'medium' },
    ['rail.dispatch']        = { label = 'Fahrdienstleitung', category = 'transport', risk = 'medium' },
    ['rail.freight_manage']  = { label = 'Gueterverkehr verwalten', category = 'transport', risk = 'medium' },
    ['post.deliver']         = { label = 'Post zustellen', category = 'transport', risk = 'low' },
    ['post.stagecoach_drive']= { label = 'Postkutsche fahren', category = 'transport', risk = 'low' },
    ['telegraph.operate']    = { label = 'Telegraph bedienen', category = 'transport', risk = 'low' },
    ['telegraph.intercept']  = { label = 'Telegramme abfangen', category = 'transport', risk = 'critical' },
    ['port.manage']          = { label = 'Hafen verwalten', category = 'transport', risk = 'medium' },
    ['convoy.lead']          = { label = 'Wagenzug fuehren', category = 'transport', risk = 'low' },
    ['steamboat.captain']    = { label = 'Dampfer fuehren', category = 'transport', risk = 'medium' },

    -- Gesellschaft & Unterhaltung ---------------------------------------------
    ['saloon.manage']        = { label = 'Saloon verwalten', category = 'social', risk = 'medium' },
    ['saloon.serve']         = { label = 'Ausschenken', category = 'social', risk = 'low' },
    ['saloon.dealer']        = { label = 'Spieltisch leiten', category = 'social', risk = 'medium' },
    ['press.publish']        = { label = 'Zeitung veroeffentlichen', category = 'social', risk = 'medium' },
    ['press.photograph_restricted'] = { label = 'Fotos in Sperrbereichen', category = 'social', risk = 'medium' },
    ['fair.manage']          = { label = 'Jahrmarkt verwalten', category = 'social', risk = 'medium' },
    ['fair.perform']         = { label = 'Auftreten', category = 'social', risk = 'low' },
    ['theater.manage']       = { label = 'Theater/Boxclub verwalten', category = 'social', risk = 'medium' },
    ['tournament.referee']   = { label = 'Turnier richten', category = 'social', risk = 'medium' },
    ['archive.read_sealed']  = { label = 'Versiegelte Akten lesen', category = 'social', risk = 'high' },
    ['archive.write_official'] = { label = 'Amtliche Akten schreiben', category = 'social', risk = 'medium' },
    ['archive.certify']      = { label = 'Beglaubigte Abschriften ausstellen', category = 'social', risk = 'medium' },

    -- Politik ----------------------------------------------------------------
    ['election.run']         = { label = 'Kandidieren', category = 'politics', risk = 'low' },
    ['election.supervise']   = { label = 'Wahl beaufsichtigen', category = 'politics', risk = 'high' },
    ['election.count']       = { label = 'Stimmen auszaehlen', category = 'politics', risk = 'critical' },

    -- Kriminelle Fraktionen ----------------------------------------------------
    ['gang.claim_turf']      = { label = 'Revier beanspruchen', category = 'crime', risk = 'high' },
    ['gang.collect_protection'] = { label = 'Schutzgeld kassieren', category = 'crime', risk = 'high', params = { max_amount = CapabilityCommonParams.max_amount } },
    ['gang.recruit']         = { label = 'Bande rekrutieren', category = 'crime', risk = 'medium' },
    ['gang.turf_war']        = { label = 'Revierkampf ansagen', category = 'crime', risk = 'high' },
    ['crime.rob_store']      = { label = 'Laden ueberfallen', category = 'crime', risk = 'medium' },
    ['crime.rob_bank']       = { label = 'Bank ueberfallen', category = 'crime', risk = 'high' },
    ['smuggle.tunnel_use']   = { label = 'Schmuggeltunnel nutzen', category = 'crime', risk = 'high' },
    ['smuggle.tunnel_build'] = { label = 'Tunnel instand setzen / Schluessel ausgeben', category = 'crime', risk = 'high' },
    ['launder.operate']      = { label = 'Geldwaesche betreiben', category = 'crime', risk = 'critical', economic = true, params = { max_amount = CapabilityCommonParams.max_amount } },
    ['forgery.craft']        = { label = 'Dokumente faelschen', category = 'crime', risk = 'critical' },

    -- Kopfgeld / Ballistik / Zivil --------------------------------------------
    ['bounty.hunt_licensed'] = { label = 'Lizenzierte Kopfgeldjagd', category = 'bounty', risk = 'high', immunity = 'detain' },
    ['bounty.capture_alive'] = { label = 'Lebend festnehmen (Kopfgeld)', category = 'bounty', risk = 'high', immunity = 'detain' },
    ['ballistics.register']  = { label = 'Waffen registrieren', category = 'law', risk = 'medium' },
    ['ballistics.analyze']   = { label = 'Ballistik-Analyse', category = 'law', risk = 'medium' },
    ['law.tunnel_seal']      = { label = 'Geheimgaenge aufspueren & versiegeln', category = 'law', risk = 'medium' },
    ['law.identify_alias']   = { label = 'Rufzeichen einer Person zuordnen', category = 'law', risk = 'high' },
    ['economy.audit_company']= { label = 'Betriebspruefung (Firmenbuecher)', category = 'economy', risk = 'high' },
    ['civil.issue_id']       = { label = 'Ausweise ausstellen', category = 'civil', risk = 'medium' },
    ['civil.inspect_id']     = { label = 'Ausweise pruefen', category = 'civil', risk = 'low' },
    ['civil.sanitation']     = { label = 'Sanitaetsdienst (Kadaverbeseitigung)', category = 'civil', risk = 'low' },
    ['civil.guide']          = { label = 'Stadtfuehrungen', category = 'civil', risk = 'low' },
    ['civil.issue_weapon_license'] = { label = 'Waffen-Trageschein ausstellen', category = 'civil', risk = 'high' },

    -- Teil 6: Immobilien, Jagdaufsicht (rm_housing, rm_hunting_tanning) ---------
    ['housing.registry']     = { label = 'Grundbuch einsehen', category = 'housing', risk = 'low' },
    ['housing.broker']       = { label = 'Immobilien vermitteln (Makler, Provision)', category = 'housing', risk = 'medium' },
    ['housing.evict']        = { label = 'Zwangsraeumung anordnen', category = 'housing', risk = 'high' },
    ['housing.foreclose']    = { label = 'Zwangsversteigerung wegen Steuerschuld', category = 'housing', risk = 'critical' },
    ['hunt.warden']          = { label = 'Wildhut (Jagdkontrolle, Wilderei ahnden)', category = 'law', risk = 'medium', immunity = 'search' },

    -- Teil 8: Boxen, Fotografie, Presse (rm_theater_boxing, rm_photography) -----
    ['boxing.referee']       = { label = 'Ringrichter (Boxkampf leiten und werten)', category = 'social', risk = 'medium' },
    ['press.photograph']     = { label = 'Fotograf (Studio-Portraits, Dunkelkammer)', category = 'social', risk = 'low' },
    ['press.issue_pass']     = { label = 'Presseausweise ausstellen', category = 'social', risk = 'medium' },
}

Factions = {
    law = 'Gesetzeshueter', medical = 'Medizin', government = 'Verwaltung', justice = 'Justiz',
    commerce = 'Handel', craft = 'Handwerk', transport = 'Verkehr', press = 'Presse',
    religious = 'Kirche', entertainment = 'Unterhaltung', criminal = 'Kriminell', civil = 'Zivil',
}

ImmunityTypes = {
    arrest = 'Verhaftung', search = 'Durchsuchung', fine = 'Bussgeld', seize = 'Beschlagnahme', detain = 'Festhalten',
}

SearchLevels = {
    [1] = 'Abtasten (nur sichtbare Gegenstaende)',
    [2] = 'Volle Inventar-Durchsuchung',
    [3] = 'Behaelter, Pferde & Gebaeude',
    [4] = 'Ohne richterlichen Beschluss',
}
