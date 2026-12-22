--[[
    rm_job_creator :: shared/presets.lua
    Vorlagen (Templates) und Nischen-Presets. Gehalt in Cent pro Dienststunde.
    Admins koennen jedes Preset in der Admin-UI unter neuem Schluessel instanziieren.
]]

PresetDepartments = {
    { key = 'justice',        label = 'Justiz & Recht',          description = 'Sheriffs, Marshals, Gerichte, Notare' },
    { key = 'health',         label = 'Gesundheitswesen',        description = 'Aerzte, Gerichtsmedizin, Quarantaene' },
    { key = 'administration', label = 'Stadtverwaltung',         description = 'Steuern, Zoll, Lizenzen' },
    { key = 'commerce',       label = 'Handel & Gewerbe',        description = 'Auktionen, Handwerk, Laeden' },
    { key = 'communication',  label = 'Kommunikation & Verkehr', description = 'Telegraph, Post, Bahn' },
}

local function grade(g, label, salary, caps, boss)
    return { grade = g, label = label, salary = salary, boss = boss == true, caps = caps or {} }
end

local SIGNOFF = { signoff = true, signoff_min_grade = 2 }

Presets = {}

---------------------------------------------------------------------------
-- Generische Templates
---------------------------------------------------------------------------
Presets.tpl_authority = {
    _template = true, _label = 'Vorlage: Behoerde',
    key = 'behoerde', label = 'Neue Behoerde', faction = 'government', department = 'administration',
    description = 'Generische Behoerde mit drei Raengen.', whitelisted = true, maxMembers = 10,
    probationDays = 5, noticeDays = 3, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Anwaerter', 1200, { ['job.storage'] = {} }),
        grade(1, 'Beamter', 1800, { ['job.view_members'] = {} }),
        grade(2, 'Amtsleiter', 2600, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.set_mentor'] = {},
            ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 50000, signoff = true, signoff_min_grade = 2 },
            ['job.signoff_approve'] = {}, ['job.audit_view'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'treasury:state', share = 100 } }, probationSalaryFactor = 0.75 },
}

Presets.tpl_business = {
    _template = true, _label = 'Vorlage: Gewerbe',
    key = 'gewerbe', label = 'Neues Gewerbe', faction = 'commerce', department = 'commerce',
    description = 'Privates Gewerbe, finanziert ueber die eigene Kasse.', whitelisted = false, maxMembers = 8,
    probationDays = 3, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Lehrling', 600, { ['job.storage'] = {} }),
        grade(1, 'Geselle', 1000, {}),
        grade(2, 'Meister', 1600, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.fire_immediate'] = {}, ['job.promote'] = {},
            ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 200000 },
            ['job.manage_contracts'] = {}, ['job.signoff_approve'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

-- Ladengeschaeft fuer rm_shops (Verkauf, Auffuellen, Preise, Grosshandel)
local function shopGrades()
    return {
        grade(0, 'Verkaeufer', 700, { ['shop.restock'] = {}, ['job.storage'] = {} }),
        grade(1, 'Geschaeftsfuehrer', 1100, { ['shop.set_price'] = { max_percent = 25 }, ['shop.manage'] = { offduty = true } }),
        grade(2, 'Inhaber', 1500, { ['shop.set_price'] = { max_percent = 50 }, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {},
            ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 150000 },
            ['job.manage_contracts'] = {}, ['job.signoff_approve'] = {} }, true),
    }
end

Presets.tpl_shop = {
    _template = true, _label = 'Vorlage: Ladengeschaeft (rm_shops)',
    key = 'laden', label = 'Neuer Laden', faction = 'commerce', department = 'commerce',
    description = 'Betrieb fuer rm_shops: Verkauf, Auffuellen, Preise, Grosshandel.', whitelisted = false, maxMembers = 6,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = shopGrades(),
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.store_valentine = {
    key = 'store_valentine', label = 'Handelshaus Valentine', faction = 'commerce', department = 'commerce',
    description = 'Spielergefuehrter Laden in Valentine (rm_shops).', whitelisted = false, maxMembers = 6,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = shopGrades(),
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'valentine' },
        salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.tpl_gang = {
    _template = true, _label = 'Vorlage: Bande',
    key = 'bande', label = 'Neue Bande', faction = 'criminal', department = nil,
    description = 'Kriminelle Fraktion ohne Staatsgehalt.', whitelisted = true, maxMembers = 12,
    probationDays = 7, noticeDays = 0, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Mitlaeufer', 0, { ['crime.rob_store'] = { max_uses = { count = 4, per = 'day' } } }),
        grade(1, 'Revolverheld', 0, { ['gang.collect_protection'] = { max_amount = 5000 }, ['smuggle.tunnel_use'] = {},
            ['crime.rob_bank'] = { max_uses = { count = 1, per = 'day' } } }),
        grade(2, 'Anfuehrer', 0, { ['job.hire'] = {}, ['job.fire_immediate'] = {}, ['job.promote'] = {}, ['gang.claim_turf'] = {},
            ['gang.recruit'] = {}, ['job.funds_view'] = {}, ['job.funds_withdraw'] = {}, ['job.funds_deposit'] = {},
            ['gang.collect_protection'] = { max_amount = 50000 }, ['gang.turf_war'] = { max_uses = { count = 2, per = 'day' } },
            ['smuggle.tunnel_build'] = {}, ['launder.operate'] = { max_amount = 500000, max_uses = { count = 6, per = 'day' } } }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } }, multiDuty = false },
}

---------------------------------------------------------------------------
-- Gesetz
---------------------------------------------------------------------------
Presets.sheriff = {
    key = 'sheriff', label = 'Sheriff-Buero New Hanover', faction = 'law', department = 'justice',
    description = 'Bezirkssheriff mit Zustaendigkeit in New Hanover.', whitelisted = true, maxMembers = 20,
    probationDays = 7, noticeDays = 3, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Hilfssheriff (Probe)', 1500, { ['law.cuff'] = { requires_mentor = true }, ['law.escort'] = {},
            ['law.search'] = { level = 1 }, ['law.inspect_documents'] = {}, ['law.fine'] = { max_amount = 2500 }, ['job.storage'] = {}, ['market.inspect'] = {} }),
        grade(1, 'Deputy', 2200, { ['law.search'] = { level = 2 }, ['law.arrest'] = {}, ['law.jail'] = { max_minutes = 30 },
            ['law.fine'] = { max_amount = 10000 }, ['law.wanted_set'] = {}, ['law.armory'] = {}, ['ballistics.register'] = {},
            ['law.confiscate_license'] = {}, ['market.remove_stall'] = {}, ['law.k9'] = {}, ['hunt.warden'] = {} }),
        grade(2, 'Sergeant', 2800, { ['law.search'] = { level = 3 }, ['law.seize'] = {}, ['law.jail'] = { max_minutes = 60 },
            ['job.signoff_approve'] = {}, ['job.set_mentor'] = {}, ['law.posse'] = { delegable = true, max_uses = { count = 3, per = 'day' } },
            ['civil.issue_weapon_license'] = { max_uses = { count = 10, per = 'day' } }, ['law.tunnel_seal'] = {}, ['law.identify_alias'] = {} }),
        grade(3, 'Sheriff', 3600, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.fire_immediate'] = {}, ['job.promote'] = {},
            ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 100000, signoff = true, signoff_min_grade = 2 },
            ['job.set_escalation'] = { max_level = 2 }, ['job.undercover'] = {}, ['job.audit_view'] = {}, ['job.manage_contracts'] = {},
            ['law.search_warrantless'] = { signoff = true, signoff_min_grade = 2 }, ['law.bounty_post'] = { max_amount = 50000 },
            ['law.override_immunity'] = { signoff = true, signoff_job = 'marshal', signoff_min_grade = 1 } }, true),
    },
    pools = {
        { type = 'animal', model = 'A_C_Horse_Morgan_Bay', label = 'Dienstpferd (Morgan)', minGrade = 0, maxOut = 1 },
        { type = 'animal', model = 'A_C_Horse_KentuckySaddle_Black', label = 'Dienstpferd (Kentucky)', minGrade = 1, maxOut = 1 },
        { type = 'vehicle', model = 'wagonPrison01x', label = 'Gefangenenwagen', minGrade = 1, maxOut = 1 },
        { type = 'animal', model = 'A_C_DogBluetickCoonhound_01', label = 'Spuerhund', minGrade = 1, maxOut = 1 },
    },
    settings = {
        inheritCaps = true,
        jurisdiction = { 'region:new_hanover' },
        dutyZones = { 'valentine', 'annesburg', 'van_horn' },
        undercover = { enabled = true, minGrade = 3, coverLabel = 'Viehtreiber', zones = {} },
        escalation = {
            decayMinutes = 60,
            levels = {
                { level = 0, label = 'Normal', equipment = { 'weapon_revolver_cattleman', 'lasso' } },
                { level = 1, label = 'Erhoehte Bereitschaft', equipment = { 'weapon_repeater_carbine' } },
                { level = 2, label = 'Ausnahmezustand', equipment = { 'weapon_rifle_springfield', 'weapon_shotgun_pump' } },
            },
        },
        salaryMix = { { source = 'treasury:valentine', share = 70 }, { source = 'job_account', share = 30 } },
        probationSalaryFactor = 0.75,
        dutyQuota = { minutesPerWeek = 240, penalty = 'flag' },
        mentor = { required = true, minGrade = 2, radius = 60.0 },
        careerPath = {
            { from = 0, to = 1, minDays = 7, minDutyHours = 8, mentorApproval = true },
            { from = 1, to = 2, minDays = 14, minDutyHours = 20 },
            { from = 2, to = 3, minDays = 21, minDutyHours = 40 },
        },
    },
}

Presets.marshal = {
    key = 'marshal', label = 'US Marshal Service', faction = 'law', department = 'justice',
    description = 'Bundesweite Zustaendigkeit, Aufsicht ueber die Sheriffs.', whitelisted = true, maxMembers = 10,
    probationDays = 10, noticeDays = 5, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Deputy Marshal', 2600, { ['law.cuff'] = {}, ['law.escort'] = {}, ['law.search'] = { level = 2 }, ['law.arrest'] = {},
            ['law.jail'] = { max_minutes = 60 }, ['law.fine'] = { max_amount = 20000 }, ['law.inspect_documents'] = {},
            ['law.armory'] = {}, ['ballistics.analyze'] = {}, ['ballistics.register'] = {}, ['job.storage'] = {}, ['law.tunnel_seal'] = {},
            ['law.identify_alias'] = {}, ['hunt.warden'] = {} }),
        grade(1, 'Marshal', 3400, { ['law.search'] = { level = 3 }, ['law.seize'] = {}, ['law.warrant_issue'] = { signoff = true, signoff_job = 'notary', signoff_min_grade = 0 },
            ['job.signoff_approve'] = {}, ['job.set_mentor'] = {}, ['law.bounty_post'] = { max_amount = 200000 } }),
        grade(2, 'US Marshal (Leitung)', 4500, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.fire_immediate'] = {}, ['job.promote'] = {},
            ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 200000, signoff = true, signoff_min_grade = 1 },
            ['job.set_escalation'] = { max_level = 2 }, ['job.undercover'] = {}, ['job.audit_view'] = {}, ['dept.manage'] = {},
            ['law.override_immunity'] = { signoff = true, signoff_min_grade = 1 } }, true),
    },
    pools = {
        { type = 'animal', model = 'A_C_Horse_Turkoman_Gold', label = 'Marshal-Pferd (Turkoman)', minGrade = 0, maxOut = 1 },
        { type = 'vehicle', model = 'wagonPrison01x', label = 'Gefangenenwagen', minGrade = 0, maxOut = 1 },
    },
    settings = {
        inheritCaps = true, jurisdiction = {}, dutyZones = {},
        undercover = { enabled = true, minGrade = 2, coverLabel = 'Reisender', zones = {} },
        escalation = { decayMinutes = 90, levels = {
            { level = 0, label = 'Normal', equipment = {} },
            { level = 1, label = 'Einsatz', equipment = { 'weapon_rifle_springfield' } },
            { level = 2, label = 'Kriegsrecht', equipment = { 'weapon_rifle_boltaction' } },
        } },
        salaryMix = { { source = 'treasury:state', share = 100 } },
        probationSalaryFactor = 0.8,
        dutyQuota = { minutesPerWeek = 300, penalty = 'flag' },
        mentor = { required = false, minGrade = 1, radius = 80.0 },
        careerPath = { { from = 0, to = 1, minDays = 14, minDutyHours = 25 }, { from = 1, to = 2, minDays = 30, minDutyHours = 60 } },
    },
}

Presets.bounty_hunter = {
    key = 'bounty_hunter', label = 'Lizenzierte Kopfgeldjaeger', faction = 'law', department = 'justice',
    description = 'Freischaffende Jaeger mit staatlicher Lizenz, Bezahlung ueber Kopfgelder.', whitelisted = true, maxMembers = 15,
    probationDays = 3, noticeDays = 0, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Lizenzierter Jaeger', 0, { ['bounty.hunt_licensed'] = { offduty = false, ignore_jurisdiction = true }, ['bounty.capture_alive'] = {},
            ['law.cuff'] = { max_uses = { count = 10, per = 'day' } }, ['law.inspect_documents'] = {} }),
        grade(1, 'Gildenmeister', 0, { ['job.hire'] = {}, ['job.fire_immediate'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = {}, ['job.signoff_approve'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } }, multiDuty = false,
        dutyQuota = { minutesPerWeek = 0 } },
}

---------------------------------------------------------------------------
-- Medizin
---------------------------------------------------------------------------
Presets.doctor = {
    key = 'doctor', label = 'Arztpraxis', faction = 'medical', department = 'health',
    description = 'Aerzte und Krankenpfleger.', whitelisted = true, maxMembers = 15,
    probationDays = 5, noticeDays = 3, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Krankenpfleger', 1400, { ['medical.treat'] = {}, ['medical.inspect'] = {}, ['job.storage'] = {} }),
        grade(1, 'Arzt', 2400, { ['medical.revive'] = {}, ['medical.prescribe'] = {}, ['medical.death_certificate'] = {} }),
        grade(2, 'Chirurg', 3000, { ['medical.surgery'] = { skill = { difficulty = 'medium' } }, ['job.signoff_approve'] = {}, ['job.set_mentor'] = {} }),
        grade(3, 'Chefarzt', 3800, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.funds_deposit'] = {},
            ['job.funds_withdraw'] = { max_amount = 80000, signoff = true, signoff_min_grade = 2 }, ['job.manage_contracts'] = {}, ['job.audit_view'] = {} }, true),
    },
    pools = { { type = 'vehicle', model = 'wagonDoc01x', label = 'Arztwagen', minGrade = 1, maxOut = 1 } },
    settings = {
        inheritCaps = true, jurisdiction = {}, dutyZones = {},
        salaryMix = { { source = 'treasury:state', share = 50 }, { source = 'job_account', share = 50 } },
        probationSalaryFactor = 0.8,
        dutyQuota = { minutesPerWeek = 180, penalty = 'flag' },
        mentor = { required = true, minGrade = 1, radius = 40.0 },
        careerPath = { { from = 0, to = 1, minDays = 5, minDutyHours = 6, mentorApproval = true }, { from = 1, to = 2, minDays = 14, minDutyHours = 20 } },
    },
}

Presets.coroner = {
    key = 'coroner', label = 'Gerichtsmedizin', faction = 'medical', department = 'health',
    description = 'Obduktionen, Todesursachen, Beweissicherung fuer Gerichte.', whitelisted = true, maxMembers = 4,
    probationDays = 5, noticeDays = 3, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Assistent der Gerichtsmedizin', 1600, { ['medical.inspect'] = {}, ['ballistics.analyze'] = { max_uses = { count = 20, per = 'day' } } }),
        grade(1, 'Gerichtsmediziner', 2800, { ['medical.autopsy'] = { skill = { difficulty = 'easy' } }, ['medical.death_certificate'] = {},
            ['archive.write_official'] = {}, ['job.signoff_approve'] = {} }),
        grade(2, 'Leitender Gerichtsmediziner', 3400, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['archive.read_sealed'] = { signoff = true, signoff_job = 'marshal', signoff_min_grade = 1 } }, true),
    },
    pools = { { type = 'vehicle', model = 'wagon02x', label = 'Leichenwagen', minGrade = 0, maxOut = 1 } },
    settings = { inheritCaps = true, salaryMix = { { source = 'treasury:state', share = 100 } }, dutyQuota = { minutesPerWeek = 120, penalty = 'flag' } },
}

Presets.quarantine = {
    key = 'quarantine', label = 'Quarantaene-Inspektion', faction = 'medical', department = 'health',
    description = 'Seuchenschutz: Inspektion, Sperrzonen, Quarantaene.', whitelisted = true, maxMembers = 6,
    probationDays = 5, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Inspektor', 1800, { ['medical.inspect'] = {}, ['civil.sanitation'] = {}, ['market.inspect'] = {} }),
        grade(1, 'Oberinspektor', 2600, { ['medical.quarantine'] = { signoff = true, signoff_job = 'doctor', signoff_min_grade = 2, max_uses = { count = 5, per = 'day' } },
            ['market.remove_stall'] = {}, ['job.signoff_approve'] = {} }),
        grade(2, 'Seuchenkommissar', 3200, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.set_escalation'] = { max_level = 2 } }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'treasury:state', share = 100 } },
        escalation = { decayMinutes = 120, levels = {
            { level = 0, label = 'Beobachtung', equipment = {} }, { level = 1, label = 'Warnstufe', equipment = { 'medicine_mask' } },
            { level = 2, label = 'Seuchenalarm', equipment = { 'medicine_mask', 'carbolic_soap' } } } } },
}

---------------------------------------------------------------------------
-- Verwaltung
---------------------------------------------------------------------------
Presets.tax_collector = {
    key = 'tax_collector', label = 'Steuerbehoerde', faction = 'government', department = 'administration',
    description = 'Steuereintreiber: Gewerbe- und Grundsteuern, Pfaendungen.', whitelisted = true, maxMembers = 6,
    probationDays = 5, noticeDays = 3, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Steuereintreiber', 1700, { ['economy.collect_tax'] = { max_amount = 50000, max_uses = { count = 30, per = 'day' } }, ['law.inspect_documents'] = {},
            ['gov.treasury_view'] = {} }),
        grade(1, 'Steuerinspektor', 2500, { ['economy.freeze_account'] = { signoff = true, signoff_job = 'notary', signoff_min_grade = 0 },
            ['law.seize'] = { signoff = true, signoff_job = 'sheriff', signoff_min_grade = 2 }, ['job.signoff_approve'] = {},
            ['economy.audit_company'] = { max_uses = { count = 6, per = 'day' } } }),
        grade(2, 'Steuerdirektor', 3300, { ['economy.set_tax'] = { max_percent = 15, signoff = true, signoff_job = 'mayor_office', signoff_min_grade = 0 },
            ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {} }, true),
    },
    pools = { { type = 'animal', model = 'A_C_Horse_AmericanStandardbred_Black', label = 'Amtspferd', minGrade = 0, maxOut = 1 } },
    settings = { inheritCaps = true, salaryMix = { { source = 'treasury:state', share = 100 } }, dutyQuota = { minutesPerWeek = 150, penalty = 'flag' } },
}

Presets.customs = {
    key = 'customs', label = 'Hafen- & Zollamt', faction = 'government', department = 'administration',
    description = 'Zollkontrollen an Haefen und Bahnhoefen.', whitelisted = true, maxMembers = 8,
    probationDays = 5, noticeDays = 3, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Zollgehilfe', 1500, { ['economy.customs_inspect'] = {}, ['law.inspect_documents'] = {} }),
        grade(1, 'Zollbeamter', 2200, { ['economy.customs_fee'] = { max_amount = 20000 }, ['law.seize'] = { max_uses = { count = 10, per = 'day' } }, ['port.manage'] = {},
            ['law.tunnel_seal'] = {} }),
        grade(2, 'Hafenmeister', 3000, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.signoff_approve'] = {}, ['job.funds_view'] = {},
            ['job.manage_contracts'] = {} }, true),
    },
    pools = { { type = 'vehicle', model = 'wagon02x', label = 'Zollwagen', minGrade = 1, maxOut = 1 } },
    settings = { inheritCaps = true, jurisdiction = { 'saint_denis_port', 'van_horn_port', 'saint_denis' },
        salaryMix = { { source = 'treasury:saint_denis', share = 60 }, { source = 'treasury:state', share = 40 } } },
}

Presets.notary = {
    key = 'notary', label = 'Notariat', faction = 'justice', department = 'justice',
    description = 'Beurkundungen, Vertraege, Testamente, Gegenzeichnung fuer Behoerden.', whitelisted = true, maxMembers = 4,
    probationDays = 7, noticeDays = 5, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Notar', 2400, { ['justice.notary_seal'] = {}, ['justice.testament_certify'] = {}, ['job.signoff_approve'] = {}, ['civil.issue_id'] = {} }),
        grade(1, 'Oberster Notar', 3200, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, immunity = { 'search' }, salaryMix = { { source = 'job_account', share = 50 }, { source = 'treasury:state', share = 50 } } },
}

Presets.court = {
    key = 'court', label = 'Bezirksgericht', faction = 'justice', department = 'justice',
    description = 'Anklage, Verhandlung, Urteil, Kaution und Begnadigungsantraege (rm_justice_crime).', whitelisted = true, maxMembers = 8,
    probationDays = 7, noticeDays = 5, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Gerichtsschreiber', 1600, { ['justice.clerk'] = {}, ['law.inspect_documents'] = {} }),
        grade(1, 'Anwalt', 2000, { ['justice.defend'] = {} }),
        grade(2, 'Staatsanwalt', 2800, { ['justice.prosecute'] = { max_uses = { count = 12, per = 'day' } }, ['job.signoff_approve'] = {} }),
        grade(3, 'Richter', 3600, { ['justice.judge'] = { max_minutes = 60, max_amount = 50000 }, ['justice.bail'] = { max_amount = 100000 } }),
        grade(4, 'Oberrichter', 4500, { ['justice.judge'] = { max_minutes = 240, max_amount = 500000 }, ['justice.bail'] = { max_amount = 500000 },
            ['justice.pardon'] = { signoff = true, signoff_job = 'mayor_office', signoff_min_grade = 1 },
            ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'treasury:state', share = 100 } } },
}

Presets.mayor_office = {
    key = 'mayor_office', label = 'Buergermeisteramt', faction = 'government', department = 'administration',
    description = 'Gewaehlter Buergermeister und Stab (Wahl ueber rm_elections).', whitelisted = true, maxMembers = 4,
    probationDays = 0, noticeDays = 0, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Stadtschreiber', 1500, { ['gov.issue_license'] = {}, ['gov.treasury_view'] = {}, ['job.signoff_approve'] = {}, ['archive.write_official'] = {} }),
        grade(1, 'Buergermeister', 3000, { ['gov.mayor'] = {}, ['gov.revoke_license'] = {}, ['market.remove_stall'] = {},
            ['gov.tax_debt'] = { max_amount = 50000, max_uses = { count = 5, per = 'week' } },
            ['gov.treasury_withdraw'] = { max_amount = 100000, signoff = true, signoff_min_grade = 0 },
            ['economy.price_cap'] = { max_percent = 30 }, ['economy.subsidy'] = { max_amount = 50000, max_uses = { count = 3, per = 'week' } },
            ['job.hire'] = {}, ['job.fire_immediate'] = {}, ['job.promote'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, immunity = { 'fine' }, salaryMix = { { source = 'treasury:valentine', share = 100 } } },
}

---------------------------------------------------------------------------
-- Handel & Kommunikation
---------------------------------------------------------------------------
Presets.auctioneer = {
    key = 'auctioneer', label = 'Auktionshaus', faction = 'commerce', department = 'commerce',
    description = 'Leitet Auktionen (rm_auctions) inkl. Sniping-Schutz.', whitelisted = true, maxMembers = 5,
    probationDays = 3, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Auktionsgehilfe', 900, { ['auction.host'] = {} }),
        grade(1, 'Auktionator', 1600, { ['auction.hammer'] = { max_uses = { count = 50, per = 'day' } }, ['job.signoff_approve'] = {} }),
        grade(2, 'Auktionshausleiter', 2400, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 300000 }, ['job.manage_contracts'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } } },
}

Presets.telegraph = {
    key = 'telegraph', label = 'Telegraphenamt', faction = 'transport', department = 'communication',
    description = 'Telegraphen-Operatoren fuer Nachrichten, Steckbriefe und Kurierauftraege.', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Telegraphist', 1000, { ['telegraph.operate'] = {}, ['post.deliver'] = {} }),
        grade(1, 'Stationsvorsteher', 1700, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.signoff_approve'] = {},
            ['telegraph.intercept'] = { signoff = true, signoff_job = 'marshal', signoff_min_grade = 1, max_uses = { count = 2, per = 'day' } } }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'treasury:state', share = 100 } } },
}

Presets.blacksmith = {
    key = 'blacksmith', label = 'Schmiede & Hufschmied', faction = 'craft', department = 'commerce',
    description = 'Werkzeuge, Hufeisen, Waffenreparatur (rm_blacksmith).', whitelisted = false, maxMembers = 6,
    probationDays = 3, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Lehrling', 500, { ['smith.repair'] = {}, ['smith.craft_tool'] = {}, ['job.storage'] = {} }),
        grade(1, 'Geselle', 900, { ['smith.horseshoe'] = {} }),
        grade(2, 'Schmiedemeister', 1400, { ['smith.craft_weapon'] = { skill = { difficulty = 'medium' } }, ['job.hire'] = {}, ['job.fire'] = {},
            ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = {}, ['job.manage_contracts'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } } },
}

---------------------------------------------------------------------------
-- Teil 3: Bank und Produktionsbetriebe (rm_banking, rm_economy_jobs)
---------------------------------------------------------------------------
local BANK_CITIES = { 'valentine', 'rhodes', 'saint_denis', 'blackwater' }

Presets.bank = {
    key = 'bank', label = 'Bankgesellschaft', faction = 'commerce', department = 'commerce',
    description = 'Schalter, Kredite, Schliessfaecher und Tresore aller Filialen (rm_banking).', whitelisted = true, maxMembers = 10,
    probationDays = 5, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Kassierer', 1300, { ['bank.teller'] = {}, ['job.storage'] = {} }),
        grade(1, 'Kreditberater', 2000, { ['bank.loan_approve'] = { max_amount = 500000, max_uses = { count = 10, per = 'day' } },
            ['job.signoff_approve'] = {}, ['job.set_mentor'] = {} }),
        grade(2, 'Filialleiter', 2800, { ['bank.loan_approve'] = { max_amount = 5000000, signoff = true, signoff_min_grade = 1 },
            ['bank.vault_open'] = { signoff = true, signoff_min_grade = 1 }, ['bank.manage'] = {},
            ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.funds_deposit'] = {},
            ['job.funds_withdraw'] = { max_amount = 100000, signoff = true, signoff_min_grade = 1 }, ['job.audit_view'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = BANK_CITIES, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

-- Produktionsbetriebe: Rohstoff -> Verarbeitung -> Warenboerse/Auftraege. Gehalt aus der eigenen Kasse (Kreislauf).
local function producerGrades(gatherCap, processCap, gatherLabel, processLabel, bossLabel)
    return {
        grade(0, gatherLabel, 600, { [gatherCap] = {}, ['job.storage'] = {} }),
        grade(1, processLabel, 900, { [processCap] = {} }),
        grade(2, 'Vorarbeiter', 1300, { ['eco.wholesale'] = { max_amount = 100000 }, ['eco.post_order'] = { max_amount = 100000 },
            ['job.manage_contracts'] = {}, ['job.set_mentor'] = {}, ['job.signoff_approve'] = {} }),
        grade(3, bossLabel, 1800, { ['eco.wholesale'] = { max_amount = 500000 }, ['eco.post_order'] = { max_amount = 500000 },
            ['job.hire'] = {}, ['job.fire'] = {}, ['job.fire_immediate'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 200000 } }, true),
    }
end

Presets.tpl_producer = {
    _template = true, _label = 'Vorlage: Produktionsbetrieb (rm_economy_jobs)',
    key = 'betrieb', label = 'Neuer Betrieb', faction = 'craft', department = 'commerce',
    description = 'Rohstoffe gewinnen, verarbeiten und ueber Warenboerse/Auftraege verkaufen.', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = producerGrades('eco.logging', 'eco.sawmill', 'Arbeiter', 'Facharbeiter', 'Inhaber'),
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.lumber_mill = {
    key = 'lumber_mill', label = 'Holzfaeller & Saegewerk', faction = 'craft', department = 'commerce',
    description = 'Holzschlag in den Waeldern von West Elizabeth und Saegewerk (rm_economy_jobs).', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = producerGrades('eco.logging', 'eco.sawmill', 'Holzfaeller', 'Saeger', 'Saegewerksbesitzer'),
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'strawberry', 'blackwater' }, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.mining_company = {
    key = 'mining_company', label = 'Minengesellschaft Annesburg', faction = 'craft', department = 'commerce',
    description = 'Erzabbau und Schmelze (rm_economy_jobs).', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = producerGrades('eco.mining', 'eco.smelting', 'Bergmann', 'Schmelzer', 'Minendirektor'),
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'annesburg', 'valentine' }, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.farm_coop = {
    key = 'farm_coop', label = 'Farmgenossenschaft Emerald', faction = 'craft', department = 'commerce',
    description = 'Ackerbau nach Jahreszeit und Muehle (rm_economy_jobs).', whitelisted = false, maxMembers = 12,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = producerGrades('eco.farming', 'eco.milling', 'Landarbeiter', 'Mueller', 'Grossbauer'),
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'rhodes' }, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

---------------------------------------------------------------------------
-- Teil 3: Stadtdienste (rm_civil_licenses) - Meldeamt, Stadtfuehrer, Sanitaetsdienst
---------------------------------------------------------------------------
Presets.town_services = {
    key = 'town_services', label = 'Stadtdienste & Fremdenverkehr', faction = 'government', department = 'administration',
    description = 'Meldeamt (Ausweise, Kontrollen), offizielle Stadtfuehrer und Sanitaetsdienst (rm_civil_licenses).', whitelisted = false, maxMembers = 14,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Stadtfuehrer', 700, { ['civil.guide'] = {}, ['civil.sanitation'] = {} }),
        grade(1, 'Meldebeamter', 1400, { ['civil.issue_id'] = { max_uses = { count = 40, per = 'day' } }, ['civil.inspect_id'] = {},
            ['job.signoff_approve'] = {} }),
        grade(2, 'Amtsvorsteher', 2000, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.audit_view'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'rhodes', 'saint_denis', 'blackwater', 'strawberry', 'armadillo' },
        salaryMix = { { source = 'treasury:state', share = 100 } }, probationSalaryFactor = 0.8 },
}

---------------------------------------------------------------------------
-- Teil 4: Tiere (rm_stables, rm_vet_breeding, rm_wrangler, rm_companions)
---------------------------------------------------------------------------
Presets.stables = {
    key = 'stables', label = 'Mietstall, Zwinger & Pferdehandel', faction = 'commerce', department = 'commerce',
    description = 'Stallarbeit, Pferdehandel ueber die Job-Kasse und Hundeausbildung (rm_stables, rm_companions).', whitelisted = false,
    maxMembers = 12, probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Stallbursche', 600, { ['stable.care'] = {}, ['companion.train'] = {}, ['job.storage'] = {} }),
        grade(1, 'Pferdehaendler', 1100, { ['stable.manage'] = {}, ['stable.trade'] = { max_amount = 150000, max_uses = { count = 10, per = 'day' } } }),
        grade(2, 'Stallmeister', 1700, { ['stable.trade'] = { max_amount = 600000 }, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {},
            ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 200000 }, ['job.manage_contracts'] = {},
            ['job.signoff_approve'] = {} }, true),
    },
    pools = { { type = 'vehicle', model = 'cart06', label = 'Futterkarren', minGrade = 0, maxOut = 1 } },
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'rhodes', 'saint_denis', 'blackwater', 'strawberry', 'tumbleweed' },
        salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.vet = {
    key = 'vet', label = 'Tierarztpraxis', faction = 'medical', department = 'health',
    description = 'Behandlung von Pferden und Hunden, Zuchtzertifikate (rm_vet_breeding).', whitelisted = false, maxMembers = 10,
    probationDays = 3, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Tierarzt-Gehilfe', 900, { ['vet.treat'] = {}, ['vet.bill'] = { max_amount = 2500 }, ['job.storage'] = {} }),
        grade(1, 'Tierarzt', 1600, { ['vet.bill'] = { max_amount = 10000 }, ['vet.breed_certify'] = { max_uses = { count = 10, per = 'day' } } }),
        grade(2, 'Leitender Tierarzt', 2200, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.funds_deposit'] = {},
            ['job.funds_withdraw'] = { max_amount = 80000 }, ['job.signoff_approve'] = {}, ['job.audit_view'] = {} }, true),
    },
    pools = { { type = 'vehicle', model = 'wagonDoc01x', label = 'Tierarztwagen', minGrade = 1, maxOut = 1 } },
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'strawberry', 'saint_denis', 'blackwater', 'tumbleweed' },
        salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.wranglers = {
    key = 'wranglers', label = 'Wildpferde-Faenger', faction = 'craft', department = 'commerce',
    description = 'Wildpferde fangen, zureiten und verkaufen (rm_wrangler).', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Faenger', 700, { ['wrangler.capture'] = { max_uses = { count = 12, per = 'day' } }, ['job.storage'] = {} }),
        grade(1, 'Zureiter', 1100, { ['wrangler.capture'] = { max_uses = { count = 20, per = 'day' } }, ['wrangler.break'] = {} }),
        grade(2, 'Vormann', 1600, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.funds_deposit'] = {},
            ['job.funds_withdraw'] = { max_amount = 150000 }, ['job.manage_contracts'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = {}, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

---------------------------------------------------------------------------
-- Teil 6: Grundbuchamt (rm_housing), Gerberei (rm_hunting_tanning)
---------------------------------------------------------------------------
Presets.land_office = {
    key = 'land_office', label = 'Grundbuchamt & Immobilienmakler', faction = 'government', department = 'administration',
    description = 'Verkauf und Verpachtung staedtischer Immobilien, Grundbuch, Raeumungen und Zwangsversteigerungen (rm_housing).',
    whitelisted = true, maxMembers = 8, probationDays = 3, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Makler', 900, { ['housing.broker'] = {}, ['housing.registry'] = {} }),
        grade(1, 'Grundbuchbeamter', 1600, { ['housing.evict'] = { signoff = true, signoff_min_grade = 2, max_uses = { count = 3, per = 'day' } },
            ['job.signoff_approve'] = {} }),
        grade(2, 'Amtsleiter', 2200, { ['housing.foreclose'] = { signoff = true, signoff_job = 'mayor_office', signoff_min_grade = 0,
            max_uses = { count = 2, per = 'day' } }, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 100000 }, ['job.audit_view'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'rhodes', 'saint_denis', 'blackwater', 'strawberry' },
        salaryMix = { { source = 'job_account', share = 60 }, { source = 'treasury:state', share = 40 } }, probationSalaryFactor = 0.8 },
}

Presets.tannery = {
    key = 'tannery', label = 'Gerberei & Pelzhandel', faction = 'craft', department = 'commerce',
    description = 'Schlachten von Wild, Gerben von Fellen zu Leder (rm_hunting_tanning).', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Abdecker', 600, { ['hunt.butcher'] = {}, ['job.storage'] = {} }),
        grade(1, 'Gerber', 1000, { ['hunt.tan'] = { max_uses = { count = 30, per = 'day' } } }),
        grade(2, 'Gerbermeister', 1500, { ['hunt.tan'] = {}, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 100000 }, ['job.manage_contracts'] = {} }, true),
    },
    pools = { { type = 'vehicle', model = 'cart06', label = 'Felltransport', minGrade = 0, maxOut = 1 } },
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'saint_denis', 'strawberry', 'tumbleweed' },
        salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

---------------------------------------------------------------------------
-- Teil 7: Eisenbahn (rm_railroad), Post & Postkutschen (rm_postal_stagecoach), Flussdampfer (rm_steamboats),
-- Treck-Gesellschaft (rm_convoys). Telegraph und Zoll/Hafen gibt es schon (telegraph, customs).
---------------------------------------------------------------------------
Presets.railroad = {
    key = 'railroad', label = 'Eisenbahngesellschaft', faction = 'transport', department = 'communication',
    description = 'Fahrkarten, Schaffnerdienst, Zuege, Gueterverkehr und Fahrdienstleitung (rm_railroad).',
    whitelisted = false, maxMembers = 16, probationDays = 3, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Schaffner', 900, { ['rail.conduct'] = {} }),
        grade(1, 'Lokfuehrer', 1300, { ['rail.freight_manage'] = {}, ['job.storage'] = {} }),
        grade(2, 'Fahrdienstleiter', 1700, { ['rail.dispatch'] = { max_uses = { count = 6, per = 'day' } }, ['job.signoff_approve'] = {} }),
        grade(3, 'Bahnhofsvorsteher', 2300, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 150000 }, ['job.manage_contracts'] = {}, ['job.audit_view'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'rhodes', 'saint_denis', 'blackwater', 'annesburg', 'van_horn', 'armadillo' },
        salaryMix = { { source = 'job_account', share = 70 }, { source = 'treasury:state', share = 30 } }, probationSalaryFactor = 0.8 },
}

Presets.postal = {
    key = 'postal', label = 'Post & Postkutschen', faction = 'transport', department = 'communication',
    description = 'Briefe, Pakete, Postfaecher, Eilboten und Postkutschen zwischen den Aemtern (rm_postal_stagecoach).',
    whitelisted = false, maxMembers = 14, probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Postbote', 800, { ['post.deliver'] = {} }),
        grade(1, 'Postkutscher', 1200, { ['post.stagecoach_drive'] = {} }),
        grade(2, 'Postmeister', 1800, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 100000 }, ['job.audit_view'] = {} }, true),
    },
    pools = { { type = 'vehicle', model = 'coach2', label = 'Postkutsche', minGrade = 1, maxOut = 2 } },
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'rhodes', 'saint_denis', 'blackwater', 'strawberry', 'annesburg', 'armadillo', 'tumbleweed' },
        salaryMix = { { source = 'job_account', share = 70 }, { source = 'treasury:state', share = 30 } }, probationSalaryFactor = 0.8 },
}

Presets.steamboat_line = {
    key = 'steamboat_line', label = 'Flussdampfer-Linie', faction = 'transport', department = 'communication',
    description = 'Passagen auf Fluessen und Seen, Kapitaene, Fahrgeld (rm_steamboats).', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Deckhand', 700, { ['job.storage'] = {} }),
        grade(1, 'Kapitaen', 1500, { ['steamboat.captain'] = {} }),
        grade(2, 'Reeder', 2100, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 100000 } }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'saint_denis', 'saint_denis_port', 'van_horn', 'van_horn_port', 'annesburg', 'blackwater' },
        salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.trail_company = {
    key = 'trail_company', label = 'Treck-Gesellschaft', faction = 'transport', department = 'communication',
    description = 'Fuehrt Siedler- und Wagenzuege ueber feste Routen, Kundschafter und Begleitschutz (rm_convoys).', whitelisted = false, maxMembers = 12,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Kundschafter', 700, {}),
        grade(1, 'Treckfuehrer', 1300, { ['convoy.lead'] = { max_uses = { count = 4, per = 'day' } } }),
        grade(2, 'Treckmeister', 1800, { ['convoy.lead'] = {}, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 80000 } }, true),
    },
    pools = { { type = 'vehicle', model = 'chuckwagon000x', label = 'Proviantwagen', minGrade = 1, maxOut = 1 } },
    settings = { inheritCaps = true, dutyZones = { 'valentine', 'strawberry', 'blackwater', 'armadillo', 'tumbleweed', 'rhodes' },
        salaryMix = { { source = 'job_account', share = 60 }, { source = 'treasury:state', share = 40 } }, probationSalaryFactor = 0.8 },
}

---------------------------------------------------------------------------
-- Teil 8: Saloon (rm_saloon), Theater & Boxclub (rm_theater_boxing), Jahrmarkt (rm_fair_circus),
-- Turnierverband (rm_tournaments), Zeitung & Fotografie (rm_photography)
---------------------------------------------------------------------------
local function saloonGrades()
    return {
        grade(0, 'Schankhilfe', 500, { ['saloon.serve'] = {}, ['job.storage'] = {} }),
        grade(1, 'Croupier', 900, { ['saloon.dealer'] = {} }),
        grade(2, 'Wirt', 1400, { ['saloon.manage'] = {}, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 100000 }, ['job.manage_contracts'] = {}, ['job.signoff_approve'] = {} }, true),
    }
end

Presets.tpl_saloon = {
    _template = true, _label = 'Vorlage: Saloon',
    key = 'saloon', label = 'Neuer Saloon', faction = 'entertainment', department = 'commerce',
    description = 'Saloon mit Ausschank und Spieltischen (rm_saloon). In der rm_saloon-Konfiguration dem Saloon zuordnen.',
    whitelisted = false, maxMembers = 8, probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = saloonGrades(), pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.saloon_valentine = {
    key = 'saloon_valentine', label = 'Saloon zum Goldenen Hufeisen', faction = 'entertainment', department = 'commerce',
    description = 'Ausschank, Blackjack und Poker in Valentine (rm_saloon).', whitelisted = false, maxMembers = 8,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = saloonGrades(), pools = {},
    settings = { inheritCaps = true, dutyZones = { 'valentine' }, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.theater_saint_denis = {
    key = 'theater_saint_denis', label = 'Theater & Variete Saint Denis', faction = 'entertainment', department = 'commerce',
    description = 'Vorstellungen, Kartenverkauf, Ensemble und Gagen (rm_theater_boxing).', whitelisted = false, maxMembers = 12,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Buehnenhelfer', 600, { ['job.storage'] = {} }),
        grade(1, 'Darsteller', 900, { ['fair.perform'] = {} }),
        grade(2, 'Intendant', 1600, { ['theater.manage'] = {}, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 100000 }, ['job.signoff_approve'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'saint_denis' }, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.boxing_club = {
    key = 'boxing_club', label = 'Boxclub Saint Denis', faction = 'entertainment', department = 'commerce',
    description = 'Boxkaempfe, Ringrichter, Wettschalter und Rangliste (rm_theater_boxing).', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Sekundant', 500, { ['job.storage'] = {} }),
        grade(1, 'Ringrichter', 900, { ['boxing.referee'] = {} }),
        grade(2, 'Promoter', 1500, { ['theater.manage'] = { max_uses = { count = 8, per = 'day' } }, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {},
            ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 80000 } }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'saint_denis' }, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.traveling_fair = {
    key = 'traveling_fair', label = 'Wanderjahrmarkt & Zirkus', faction = 'entertainment', department = 'commerce',
    description = 'Zieht von Stadt zu Stadt: Eintritt, Buden, Tombola und Manege (rm_fair_circus).', whitelisted = false, maxMembers = 14,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Schausteller', 600, { ['job.storage'] = {} }),
        grade(1, 'Artist', 900, { ['fair.perform'] = {} }),
        grade(2, 'Direktor', 1500, { ['fair.manage'] = {}, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 100000 } }, true),
    },
    pools = { { type = 'vehicle', model = 'wagon05x', label = 'Schaustellerwagen', minGrade = 0, maxOut = 2 } },
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.tournament_league = {
    key = 'tournament_league', label = 'Schuetzen- & Reiterverband', faction = 'entertainment', department = 'commerce',
    description = 'Schiess- und Reitturniere mit Startgeld, Preisgeld, Wetten und Rangliste (rm_tournaments).', whitelisted = false, maxMembers = 8,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Helfer', 500, {}),
        grade(1, 'Kampfrichter', 1000, { ['tournament.referee'] = { max_uses = { count = 6, per = 'day' } } }),
        grade(2, 'Verbandspraesident', 1600, { ['tournament.referee'] = {}, ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {},
            ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 80000 } }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

Presets.newspaper = {
    key = 'newspaper', label = 'New Hanover Courier', faction = 'press', department = 'communication',
    description = 'Zeitung, Fotostudio, Dunkelkammer und Presseausweise (rm_photography).', whitelisted = false, maxMembers = 10,
    probationDays = 2, noticeDays = 1, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Volontaer', 500, { ['job.storage'] = {} }),
        grade(1, 'Fotograf', 900, { ['press.photograph'] = {} }),
        grade(2, 'Reporter', 1100, { ['press.photograph_restricted'] = {} }),
        grade(3, 'Chefredakteur', 1700, { ['press.publish'] = { max_uses = { count = 4, per = 'day' } }, ['press.issue_pass'] = {}, ['job.hire'] = {},
            ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.funds_deposit'] = {}, ['job.funds_withdraw'] = { max_amount = 80000 } }, true),
    },
    pools = {},
    settings = { inheritCaps = true, dutyZones = { 'saint_denis', 'valentine', 'rhodes', 'blackwater' },
        salaryMix = { { source = 'job_account', share = 100 } }, probationSalaryFactor = 0.8 },
}

---------------------------------------------------------------------------
-- Teil 9: Kirchengemeinde (rm_church_legacy), Wahlausschuss (rm_elections), Staatsarchiv (rm_archives).
-- Auktionshaus (auctioneer) und Buergermeisteramt (mayor_office) gibt es seit Teil 0/1.
---------------------------------------------------------------------------
Presets.parish = {
    key = 'parish', label = 'Kirchengemeinde', faction = 'church', department = 'administration',
    description = 'Trauungen, Beerdigungen, Friedhof, Kollekte und Testamentszeugen (rm_church_legacy).', whitelisted = true, maxMembers = 6,
    probationDays = 3, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Kuester', 600, { ['job.storage'] = {} }),
        grade(1, 'Pfarrer', 1400, { ['church.funeral'] = {}, ['church.marry'] = {}, ['church.testament_witness'] = { max_uses = { count = 10, per = 'day' } } }),
        grade(2, 'Dekan', 1900, { ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.funds_deposit'] = {},
            ['job.funds_withdraw'] = { max_amount = 50000 } }, true),
    },
    pools = { { type = 'vehicle', model = 'wagon02x', label = 'Leichenwagen', minGrade = 1, maxOut = 1 } },
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 50 }, { source = 'treasury:state', share = 50 } } },
}

Presets.election_board = {
    key = 'election_board', label = 'Wahlausschuss', faction = 'government', department = 'administration',
    description = 'Schreibt Wahlen aus, beaufsichtigt Wahllokale und zaehlt mit Gegenzeichnung aus (rm_elections).', whitelisted = true, maxMembers = 6,
    probationDays = 3, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Wahlhelfer', 900, { ['election.supervise'] = {}, ['job.signoff_approve'] = {} }),
        grade(1, 'Wahlleiter', 1600, { ['election.count'] = { signoff = true, signoff_min_grade = 0 }, ['job.hire'] = {}, ['job.fire'] = {},
            ['job.promote'] = {}, ['job.funds_view'] = {} }, true),
    },
    pools = {},
    settings = { inheritCaps = true, immunity = { 'fine' }, salaryMix = { { source = 'treasury:state', share = 100 } } },
}

Presets.state_archive = {
    key = 'state_archive', label = 'Staatsarchiv', faction = 'government', department = 'administration',
    description = 'Chronik, Register, Hinterlegungen, beglaubigte Abschriften und Lesesaal (rm_archives).', whitelisted = true, maxMembers = 5,
    probationDays = 3, noticeDays = 2, defaultGrade = 0, active = true,
    grades = {
        grade(0, 'Archivgehilfe', 700, { ['job.storage'] = {} }),
        grade(1, 'Archivar', 1300, { ['archive.write_official'] = {}, ['archive.certify'] = { max_uses = { count = 30, per = 'day' } } }),
        grade(2, 'Archivdirektor', 1900, { ['archive.read_sealed'] = { signoff = true, signoff_job = 'court', signoff_min_grade = 3 },
            ['job.hire'] = {}, ['job.fire'] = {}, ['job.promote'] = {}, ['job.funds_view'] = {}, ['job.funds_deposit'] = {},
            ['job.funds_withdraw'] = { max_amount = 50000 } }, true),
    },
    pools = {},
    settings = { inheritCaps = true, salaryMix = { { source = 'job_account', share = 40 }, { source = 'treasury:state', share = 60 } } },
}

-- Reihenfolge der automatischen Erstanlage (Templates werden NICHT automatisch angelegt)
PresetSeedOrder = { 'sheriff', 'marshal', 'bounty_hunter', 'doctor', 'coroner', 'quarantine', 'tax_collector',
    'customs', 'notary', 'mayor_office', 'auctioneer', 'telegraph', 'blacksmith', 'store_valentine',
    'bank', 'lumber_mill', 'mining_company', 'farm_coop', 'town_services', 'stables', 'vet', 'wranglers', 'court', 'land_office', 'tannery',
    'railroad', 'postal', 'steamboat_line', 'trail_company', 'saloon_valentine', 'theater_saint_denis', 'boxing_club',
    'traveling_fair', 'tournament_league', 'newspaper', 'parish', 'election_board', 'state_archive' }

-- Presets spaeterer Etappen: werden auf bestehenden Servern einmalig nachgetragen (Config.SeedLatePresets)
PresetLateSeed = { 'bank', 'lumber_mill', 'mining_company', 'farm_coop', 'town_services', 'stables', 'vet', 'wranglers', 'court',
    'land_office', 'tannery', 'railroad', 'postal', 'steamboat_line', 'trail_company', 'saloon_valentine', 'theater_saint_denis',
    'boxing_club', 'traveling_fair', 'tournament_league', 'newspaper', 'parish', 'election_board', 'state_archive' }

-- Standard-Aktivitaetsregeln (Rivalitaets-Quoten). Andere Module pruefen per CheckActivityRule.
PresetActivityRules = {
    { key = 'bank_robbery',   label = 'Bankueberfall',       requiredType = 'faction', requiredValue = 'law', minOnDuty = 3, ratio = 1.5 },
    { key = 'train_robbery',  label = 'Zugueberfall',        requiredType = 'faction', requiredValue = 'law', minOnDuty = 2, ratio = 2.0 },
    { key = 'store_robbery',  label = 'Ladenueberfall',      requiredType = 'faction', requiredValue = 'law', minOnDuty = 1, ratio = 2.0 },
    { key = 'turf_war',       label = 'Revierkampf',         requiredType = 'faction', requiredValue = 'law', minOnDuty = 2, ratio = 3.0 },
    { key = 'smuggling_run',  label = 'Schmuggelfahrt',      requiredType = 'job',     requiredValue = 'customs', minOnDuty = 1, ratio = 4.0 },
    { key = 'burglary',       label = 'Einbruch',            requiredType = 'faction', requiredValue = 'law', minOnDuty = 1, ratio = 3.0 },
    { key = 'convoy_raid',    label = 'Ueberfall auf Wagenzug', requiredType = 'faction', requiredValue = 'law', minOnDuty = 1, ratio = 3.0 },
}

-- Aktivitaetsregeln spaeterer Etappen: werden auf bestehenden Servern einmalig nachgetragen
PresetLateRules = { 'burglary', 'convoy_raid' }

-- Standard-Doppeljob-Regeln
PresetMatrix = {
    { 'sheriff', 'marshal', 'deny' },
    { 'doctor', 'coroner', 'allow_offduty' },
    { 'notary', 'mayor_office', 'deny' },
    { 'bank', 'tax_collector', 'deny' },
    { 'court', 'sheriff', 'deny' },
    { 'court', 'marshal', 'deny' },
    { 'election_board', 'mayor_office', 'deny' },
}
