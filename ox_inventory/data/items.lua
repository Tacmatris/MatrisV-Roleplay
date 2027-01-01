-- =====================================================================
-- items.lua -- kategorisiert & dedupliziert
-- Items gesamt (eindeutig): 1217
-- Entfernte doppelte Einträge: 8 (siehe duplicate_report.md)
-- Ergänzungen (Fun-Items):
--   salz (neu, fehlte für die Brot/Pizza/Fleisch-Rezepte der Crafting-Tische)
--   used_condom (neu, essbar), bull_milk (neu, trinkbar)
--   dildo1 - dildo5 sind jetzt benutzbar -> Event 'fun_items:dildoX' (Ressource fun_items)
-- Kaputte Umlaute (ä ö ü ß) aus der Vorlage wurden repariert.
-- 150 doppelte Eintraege (141 Keys, v.a. Medizin) entfernt: es gilt weiterhin die jeweils LETZTE Definition,
-- das Ergebnis in ox_inventory ist also identisch (Liste: duplicate_keys.txt).
-- =====================================================================

return {

	-- ======================================================================
	-- Waffen, Munition & Waffenteile (43)
	-- ======================================================================

	['thermal_charge'] = {
		label = 'Thermit',
		weight = 300,
		stack = true,
		close = true,
		description = 'ein schmelzendes Erlebnis'
	},

	['waffe_ak47frame'] = {
		label = 'AK-47 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_gusenbergframe'] = {
		label = 'Thomps MG Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_assaultriflemk2frame'] = {
		label = 'AK-12 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_augcustomframe'] = {
		label = 'AUG MK2 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_augframe'] = {
		label = 'AUG Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_carbineriflemk2frame'] = {
		label = 'AR-15 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_combatshotgunframe'] = {
		label = 'SPAS-12 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_dracoframe'] = {
		label = 'Draco Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_g36frame'] = {
		label = 'G36 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_m4frame'] = {
		label = 'M4 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_mp5frame'] = {
		label = 'MP5 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_p90frame'] = {
		label = 'P90 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_pumpshotgunmk2frame'] = {
		label = 'Reming 870 MK2 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_sawnoffshotgunframe'] = {
		label = 'Sawn Pump Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_scarframe'] = {
		label = 'SCAR Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_scorpionframe'] = {
		label = 'Scorpion Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_smgmk2frame'] = {
		label = 'MP5 MK2 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_tec9frame'] = {
		label = 'TEC-9 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_tarframe'] = {
		label = 'TAR-21 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_uziframe'] = {
		label = 'UZI Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_glock17frame'] = {
		label = 'G 17 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_glock18frame'] = {
		label = 'G 18 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_slide'] = {
		label = 'Slide',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_snsframe'] = {
		label = 'M10 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_vintagepistolframe'] = {
		label = 'FM 1922 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_ceramicpistolframe'] = {
		label = 'Ceramic Pistol Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_scarcustomframe'] = {
		label = 'SCAR MK2 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_m16frame'] = {
		label = 'M16 Frame',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_kurzerlauf'] = {
		label = 'Kurzer Lauf',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_langerlauf'] = {
		label = 'Langer Lauf',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_griffplastik'] = {
		label = 'Griff Plastik',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_griffholz'] = {
		label = 'Griff Holz',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['waffe_teile'] = {
		label = 'Waffenteile',
		weight = 50,
		stack = true,
		close = false,
		description = nil
	},

	['bomb'] = {
		label = 'Bombe',
		weight = 1000,
		stack = false,
		close = true,
		description = 'Könnte explodieren'
	},

	['c4'] = {
		label = 'C4',
		weight = 250,
		stack = false,
		close = true,
		description = nil
	},

	['box_ammo_rifle1'] = { -- idea: Player uses item to show badge prop
		label = 'Ammo Case: 5.56x45 (x120)',
		weight = 5,
		--consume = 0,
		description = "A case of stuff to make problems go away",
		client = {
			anim = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
				clip = 'machinic_loop_mechandplayer', flag = 3 },
			prop = { model = 'prop_box_ammo02a', -- need badge props repo
				pos = vec3(0.0, 0.7, -0.40),
				rot = vec3(0.00, 0.00, 90.00),
				bone = 56604  },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['box_ammo_rifle2'] = { -- idea: Player uses item to show badge prop
		label = 'Ammo Case: 7.62x39 (x120)',
		weight = 5,
		--consume = 0,
		description = "A case of stuff to make problems go away",
		client = {
			anim = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
				clip = 'machinic_loop_mechandplayer', flag = 3 },
			prop = { model = 'prop_box_ammo02a', -- need badge props repo
				pos = vec3(0.0, 0.7, -0.40),
				rot = vec3(0.00, 0.00, 90.00),
				bone = 56604  },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['box_ammo_shotgun'] = { -- idea: Player uses item to show badge prop
		label = 'Ammo Case: 12 Gauge (x60)',
		weight = 5,
		--consume = 0,
		description = "A case of stuff to make problems go away",
		client = {
			anim = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
				clip = 'machinic_loop_mechandplayer', flag = 3 },
			prop = { model = 'prop_box_ammo02a', -- need badge props repo
				pos = vec3(0.0, 0.7, -0.40),
				rot = vec3(0.00, 0.00, 90.00),
				bone = 56604  },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['box_ammo_sniper'] = { -- idea: Player uses item to show badge prop
		label = 'Ammo Case: 7.62x51 (x30)',
		weight = 5,
		--consume = 0,
		description = "A case of stuff to make problems go away",
		client = {
			anim = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
				clip = 'machinic_loop_mechandplayer', flag = 3 },
			prop = { model = 'prop_box_ammo02a', -- need badge props repo
				pos = vec3(0.0, 0.7, -0.40),
				rot = vec3(0.00, 0.00, 90.00),
				bone = 56604  },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['weapon_parts'] = {
		label = 'Waffen-Komponenten',
		weight = 500,
		stack = true,
		close = true
	},

	['explosive_charge'] = {
		label = 'Explosive charge',
		weight = 1,
		stack = true,
		close = true,
	},

	['thermite_charge'] = {
		label = 'Thermite charge',
		weight = 1,
		stack = true,
		close = true,
	},

	['weapon_clean_kit'] = {
		label = 'Waffen-Reinigungsset',
		weight = 400,
		stack = true,
		close = true,
		consume = 0,                  -- Entfernen übernimmt wx_sling serverseitig
		client = { export = 'wx_sling.useCleanKit' },
	},

	['box_bomb'] = {
		label = 'Paket (GoPostal)',
    		weight = 2500,
    		stack = true,
    		close = true,
    		consume = 0,
    		description = 'Ein unauffÃ¤lliges Paket. Bitte nicht schÃ¼tteln.',
    		server = { export = 'box_bomb.useBomb' },
	},

	['bomb_detonator'] = {
    		label = 'FernzÃ¼nder',
    		weight = 300,
    		stack = false,
    		close = true,
    		consume = 0,
    		description = 'LÃ¶st eine abgestellte Paket-Bombe aus.',
    		server = { export = 'box_bomb.useDetonator' },
	},

	['defuse_kit'] = {
    		label = 'EntschÃ¤rfungs-Kit',
    		weight = 1500,
    		stack = true,
    		close = true,
    		consume = 0,
    		description = 'Werkzeug zum EntschÃ¤rfen von SprengsÃ¤tzen.',
	},

	-- ======================================================================
	-- Schutz- & Überlebensausrüstung (20)
	-- ======================================================================

	['kevlar'] = {
		label = 'Kevlar',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['armor'] = {
		label = 'Schutzweste',
		weight = 5000,
		stack = false,
		client = {
			export = 'ms_core.armor',
		}
	},

	['fallschirmschwarz'] = {
		label = 'Schwarzer Fallschirm',
		weight = 1000,
		stack = false,
		close = true,
		client = {
			event = 'ms_core:useParachute',
			args = 'fallschirmschwarz'
		}
	},

	['fallschirmrgb'] = {
		label = 'RGB Fallschirm',
		weight = 1000,
		stack = false,
		close = true,
		client = {
			event = 'ms_core:useParachute',
			args = 'fallschirmrgb'
		}
	},

	['fallschirmrot'] = {
		label = 'Roter Fallschirm',
		weight = 1000,
		stack = false,
		close = true,
		client = {
			event = 'ms_core:useParachute',
			args = 'fallschirmrot'
		}
	},

	['fallschirmusa'] = {
		label = 'USA Fallschirm',
		weight = 1000,
		stack = false,
		close = true,
		client = {
			event = 'ms_core:useParachute',
			args = 'fallschirmusa'
		}
	},

	['fallschirmblau'] = {
		label = 'Blauer Fallschirm',
		weight = 1000,
		stack = false,
		close = true,
		client = {
			event = 'ms_core:useParachute',
			args = 'fallschirmblau'
		}
	},

	['fallschirmhornisse'] = {
		label = 'Hornisse Fallschirm',
		weight = 1000,
		stack = false,
		close = true,
		client = {
			event = 'ms_core:useParachute',
			args = 'fallschirmhornisse'
		}
	},

	['sonar'] = {
		label = 'Sonar',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['divingsuit'] = {
		label = 'Taucheranzug',
		weight = 500,
		stack = true,
		close = true,
		description = nil
	},

	['bodyarmor_1'] = { --  Use to set body armor to 30%
		label = 'Light Ballistic Vest',
		weight = 3000,
		stack = false,
		description = "Bullts hurt a bit less with this",
		client = {
			anim = { dict = 'clothingshirt', clip = 'try_shirt_positive_d' },
			usetime = 6500
		}
	},

	['bodyarmor_2'] = { --  Use to set body armor to 60%
		label = 'Medium Ballistic Vest',
		weight = 4500,
		stack = false,
		description = "Bullets hurt a lot less with this",
		client = {
			anim = { dict = 'clothingshirt', clip = 'try_shirt_positive_d' },
			usetime = 6500
		}
	},

	['bodyarmor_3'] = { --  Use to set body armor to 100%
		label = 'Heavy Ballistic Vest',
		weight = 4500,
		stack = false,
		description = "Keep the extra bullets for personal vest flair",
		client = {
			anim = { dict = 'clothingshirt', clip = 'try_shirt_positive_d' },
			usetime = 6500
		}
	},

	['parachute'] = { -- Use to equip parachute tool
		label = 'Parachute',
		weight = 8000,
		stack = false,
		description = "For your sake, I hope it opens at the last second",
		client = {
			anim = { dict = 'clothingshirt', clip = 'try_shirt_positive_d' },
			usetime = 1500
		}
	},

	['gloves'] = {
		label = 'Gloves',
		weight = 1,
		stack = true,
		close = true,
	},

	['lab_gloves'] = {
		label = 'Lab gloves',
		weight = 1,
		stack = true,
		close = true,
	},

	['scuba_gear'] = {
		label = 'Tauchausrüstung',
		weight = 600,
		stack = false,
		close = true,
		consume = 0,
		description = 'Benutzen zum An-/Ablegen. Unbegrenzter Sauerstoff unter Wasser.',
		client = { export = 'jobcenter.useScuba' }
	},


	-- ======================================================================
	-- Polizei, Justiz & Sicherheit (26)
	-- ======================================================================

	['handcuff'] = {
		label = 'Handschellen',
		weight = 100,
		stack = true,
		client = {
			event = "rlo_handcuff:handcuffplayer"
		},
		close = true,
		description = nil
	},

	['kq_emergency_lights_kit'] = {
		label = "Emergency lights kit",
		weight = 2000,
		stack = true,
		consume = 0,
		server = {
			export = 'kq_emergency.UseItem',
		},
	},

	['ankle_monitor'] = {
		label = 'Ankle Monitor',
		weight = 300,
		stack = true,
		close = true,
		description = 'Electronic ankle monitor'
	},

	['interrogation_cart'] = {
		label = 'Interrogation Cart',
		weight = 1,
		stack = true,
		close = true,
	},

	['interrogation_chair'] = {
		label = 'Interrogation Chair',
		weight = 1,
		stack = true,
		close = true,
	},

	['police_raidram'] = {
		label = 'Police Raid Ram',
		weight = 1,
		stack = true,
		close = true,
	},

	['raid_scanner'] = {
		label = 'Storage scanner',
		weight = 1,
		stack = true,
		close = true,
	},

	['search_warrant'] = {
		label = 'Search Warrant',
		weight = 1,
		stack = true,
		close = true,
	},

	['security_camera'] = {
		label = 'Security camera',
		weight = 1,
		stack = true,
		close = true,
	},

	['torture_pliers'] = {
		label = 'Pliers',
		weight = 1,
		stack = true,
		close = true,
	},

	['metal_detector'] = {
		label = 'Metalldetektor',
		weight = 200,
		stack = false,
		close = true,
		consume = 0,
		description = 'Benutzen zum Ein-/Ausschalten. Piept in der Nähe von Schützen.',
		client = { export = 'jobcenter.useMetalDetector' }
	},

	['evidence_bag'] = {
		label = 'Beweismittelbeutel',
		weight = 200,
		stack = true,
		close = true
	},

	['signal_scanner'] = {
		label = 'Signal-Scanner',
		weight = 400,
		stack = false,
		close = true,
		consume = 0,
		description = 'Fängt Keyless-Go-Funksignale ab und leitet sie an das Fahrzeug weiter.',
		client = {
			export = 'nx_carkeys.useSignalScanner',
		},
	},

	['faraday_bag'] = {
		label = 'Faraday-Tasche',
		weight = 150,
		stack = false,
		close = true,
		description = 'Schirmt die Funksignale deiner Fahrzeugschlüssel ab (blockiert Keyless-Go und Relay-Angriffe).',
	},

	['barrier'] = {
		label = 'Barrier',
		weight = 100,
		stack = true,
		close = true,
	},

	['worklight'] = {
		label = 'Worklight',
		weight = 100,
		stack = true,
		close = true,
	},

	['spike_strips'] = {
		label = 'Spike Strips',
		weight = 100,
		stack = true,
		close = true,
	},

	['speed_camera'] = {
		label = 'Speed Camera',
		weight = 1000,
		stack = true,
		close = true,
	},

	['breathalyzer'] = {
		label = 'Breathalyzer',
		weight = 100,
		stack = true,
		close = true,
	},

	['fingerprint_scanner'] = {
		label = 'Fingerprint Scanner',
		weight = 100,
		stack = true,
		close = true,
	},

	['handcuffs'] = {
		label = 'Handcuffs',
		weight = 100,
		stack = true,
		close = true,
	},

	['dash_cam'] = {
		label = 'Dashcam',
		weight = 100,
		stack = true,
		close = true,
	},

	['glass_riot_shield'] = {
		label = 'Glass Riot Shield',
		weight = 1000,
		stack = true,
		close = true,
		allowArmed = true,
	},

	['metal_riot_shield'] = {
		label = 'Metal Riot Shield',
		weight = 1000,
		stack = true,
		close = true,
		allowArmed = true,
	},

	['night_vision_goggles'] = {
		label = 'Night Vision Goggles',
		weight = 250,
		stack = true,
		close = true,
	},

	['thermal_vision_goggles'] = {
		label = 'Thermal Vision Goggles',
		weight = 250,
		stack = true,
		close = true,
	},


	-- ======================================================================
	-- Medizin & Erste Hilfe (120)
	-- ======================================================================

-- ===== MEDIKAMENTE & AUSRÜSTUNG =====
	-- ======================================================================
	-- Drogen, Chemikalien, Anbau & Crafting (279)
	-- ======================================================================

	['opium_seed'] = {
		label = 'Schlafmohn Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['coke_seed'] = {
		label = 'Cocaine seed',
		weight = 10,
		stack = true,
	},

	['weed_kush_seeds'] = {
		label = 'Kush Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['weed_blue_seeds'] = {
		label = 'Blue Dream Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['weed_purple_seeds'] = {
		label = 'Purple Haze Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['weed_banana_seeds'] = {
		label = 'Banana Haze Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['weed_kush_leaf'] = {
		label = 'Kush Blatt',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['weed_blue_leaf'] = {
		label = 'Blue Dream Blatt',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['weed_purple_leaf'] = {
		label = 'Purple Haze Blatt',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['weed_banana_leaf'] = {
		label = 'Banana Haze Blatt',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['weed_kush'] = {
		label = 'Kush Baggy',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['weed_blue'] = {
		label = 'Blue Dream Baggy',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['weed_purple'] = {
		label = 'Purple Haze Baggy',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['weed_banana'] = {
		label = 'Banana Haze Baggy',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['lsd_seeds'] = {
		label = 'Ergot Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['lsd_shroom'] = {
		label = 'Ergot Pilz',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['lsd'] = {
		label = 'LSD',
		weight = 1,
		stack = true,
	},

	['dunger'] = {
		label = 'Dünger',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['ammonia'] = {
		label = 'Ammonia',
		weight = 500,
		stack = true,
	},

	['toluol'] = {
		label = 'Toluol',
		weight = 250,
		stack = true,
		close = true,
		description = nil
	},

	['methlab'] = {
		label = 'Labor',
		weight = 2500,
		stack = true,
		close = true,
		client = {
			export = 'rlo_meth.methlab',
		},
		description = nil
	},

	['moonlab'] = {
		label = 'Destille',
		weight = 2500,
		stack = true,
		close = true,
		client = {
			export = 'rlo_moonshine.moonlab',
		},
		description = nil
	},

	['eisvan'] = {
		label = 'Vanille Gelato',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['eisschoko'] = {
		label = 'Schoko Gelato',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['eiserdbeer'] = {
		label = 'Erdbeer Gelato',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['sodium_benzoate'] = {
		label = 'Sodium benzoate',
		weight = 750,
		stack = true,
	},

	['meth_tray'] = {
		label = 'Meth tray',
		weight = 1000,
		stack = true,
	},

	['meth_bag'] = {
		label = 'Meth bag',
		weight = 50,
		stack = true,
	},

	['plastic_bag'] = {
		label = 'Plastic bag',
		weight = 40,
		stack = true,
	},

	['coke_leaf'] = {
		label = 'Cocaine leaf',
		weight = 1,
		stack = true,
	},

	['coke_paste'] = {
		label = 'Cocaine paste',
		weight = 10,
		stack = true,
	},

	['coke'] = {
		label = 'Cocaine',
		weight = 1,
		stack = true,
	},

	['coke_bag'] = {
		label = 'Cocaine bag',
		weight = 1,
		stack = true,
	},

	['coke_brick'] = {
		label = 'Cocaine brick',
		weight = 200,
		stack = true,
	},

	['coke_doll'] = {
		label = 'Cocaine doll',
		weight = 500,
		stack = true,
	},

	['weed_pot'] = {
		label = 'Flower Pot',
		weight = 500,
		stack = true,
	},

	['trowel'] = {
		label = 'Trowel',
		weight = 150,
		stack = true,
	},

	['clean_weed_bud'] = {
		label = 'Clean weed bud',
		weight = 20,
		stack = true,
	},

	['cookie_dough'] = {
		label = 'Cookie dough',
		weight = 200,
		stack = true
	},

	['weed_cookie'] = {
		label = 'Weed cookie',
		weight = 50,
		stack = true
	},

	['weed_bag'] = {
		label = 'Weed bag',
		weight = 50,
		stack = true,
	},

	['weed_joint'] = {
		label = 'Weed joint',
		weight = 15,
		stack = true,
	},

	['weed_papers'] = {
		label = 'Weed papers',
		weight = 5,
		stack = true,
	},

	['poppy_seeds'] = {
		label = 'Poppy seeds',
		weight = 5,
		stack = true,
	},

	['poppy_plant'] = {
		label = 'Poppy plant',
		weight = 100,
		stack = true,
	},

	['opium'] = {
		label = 'Opium',
		weight = 1,
		stack = true,
	},

	['heroin_bag'] = {
		label = 'Heroin bag',
		weight = 50,
		stack = true,
	},

	['ergot_fungus'] = {
		label = 'Ergot fungus',
		weight = 50,
		stack = true,
	},

	['generic_leaf'] = {
		label = 'Leaf',
		weight = 20,
		stack = true,
	},

	['lsd_liquid'] = {
		label = 'LSD liquid',
		weight = 25,
		stack = true,
	},

	['art_papers'] = {
		label = 'Art papers',
		weight = 5,
		stack = true,
	},

	['safrole_oil'] = {
		label = 'Safrole oil',
		weight = 300,
		stack = true,
	},

	['ecstasy_crystals'] = {
		label = 'Ecstasy crystals',
		weight = 1,
		stack = true,
	},

	['ecstasy_pill'] = {
		label = 'Ecstasy pill',
		weight = 15,
		stack = true,
	},

	['mushroom_powder'] = {
		label = 'Mushroom powder',
		weight = 1,
		stack = true,
	},

	['mushroom_chocolate'] = {
		label = 'Mushroom chocolate',
		weight = 45,
		stack = true,
	},

	['anesthetic'] = {
		label = 'anesthetic',
		weight = 200,
		stack = true,
	},

	['ketamine'] = {
		label = 'Ketamine',
		weight = 1,
		stack = true,
	},

	['ketamine_bag'] = {
		label = 'Ketamine bag',
		weight = 50,
		stack = true,
	},

	['crack'] = {
		label = 'Crack',
		weight = 1,
		stack = true,
	},

	['crack_bag'] = {
		label = 'Crack bag',
		weight = 50,
		stack = true,
	},

	['crack_pipe'] = {
		label = 'Crack pipe',
		weight = 150,
		stack = true,
	},

	['pipe'] = {
		label = 'Pipe',
		weight = 100,
		stack = true,
	},

	['npp_chemical'] = {
		label = 'NPP chemical',
		weight = 300,
		stack = true,
	},

	['aniline_solution'] = {
		label = 'Aniline solution',
		weight = 250,
		stack = true,
	},

	['fentanyl_bag'] = {
		label = 'Fentanyl bag',
		weight = 25,
		stack = true,
	},

	['meth_table'] = {
		label = 'Meth table',
		weight = 2250,
		stack = false
	},

	['coke_table'] = {
		label = 'Coke table',
		weight = 2250,
		stack = false
	},

	['weed_table'] = {
		label = 'Weed table',
		weight = 2250,
		stack = false
	},

	['chem_table'] = {
		label = 'Chemistry table',
		weight = 2250,
		stack = false
	},

	['water_can'] = {
		label = 'Watering can',
		weight = 250,
		stack = true
	},

	['scale'] = {
		label = 'Feinwaage',
		weight = 100,
		stack = true,
		close = true,
		description = 'Die kleine Feine!'
	},

	['rollingpaper'] = {
		label = 'Papes',
		weight = 10,
		stack = true,
		close = true,
		description = 'Zum Bauen für Joints'
	},

	['baggies'] = {
		label = 'Baggies',
		weight = 10,
		stack = true,
		close = true,
		description = 'Zum Abpacken für Stoff und Waren'
	},

	['grinder'] = {
		label = 'Grinder',
		weight = 10,
		stack = true,
		close = true,
		description = 'Zum Gras grinden'
	},

	['weed_sativa'] = { -- idea: use for player to hype up
		label = '3oz Amnesia Haze',
		consume = 0.267,
		weight = 15,
		description = "Oh man, what a dingus, just Look at em",
		client = {
			anim = { dict = 'amb@world_human_aa_smoke@male@idle_a', clip = 'idle_c', flag = 49 },
			prop = { model = 'bzzz_cigarpack_cig003',
				pos = vec3(-0.01, 0.0, 0.0), rot = vec3(0.0, 180.0, 0.0), bone = 28422 },
			disable = { move = false, car = false, combat = true },
			usetime = 16000,
		}
	},

	['weed_indica'] = { -- idea: use for player to relax
		label = '3oz Afghan Kush',
		consume = 0.267,
		weight = 15,
		description = "Oh man, what a dingus, just Look at em",
		client = {
			anim = { dict = 'amb@world_human_aa_smoke@male@idle_a', clip = 'idle_c', flag = 49 },
			prop = { model = 'bzzz_cigarpack_cig003',
				pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0), bone = 28422 },
			disable = { move = false, car = false, combat = true },
			usetime = 16000,
		}
	},

	['weed_hybrid'] = { -- idea: higher end weed
		label = '3oz White Widow',
		consume = 0.267,
		weight = 15,
		description = "Oh man, what a dingus, just Look at em",
		client = {
			anim = { dict = 'amb@world_human_aa_smoke@male@idle_a', clip = 'idle_c', flag = 49 },
			prop = { model = 'bzzz_cigarpack_cig003',
				pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0), bone = 28422 },
			disable = { move = false, car = false, combat = true },
			usetime = 16000,
		}
	},

	['radioactive_leaf'] = {
		label = 'Radioaktives Kush-Blatt',
		weight = 1,
		stack = true,
		description = 'Dont Smoke that shit!'
	},

	['radioactive_bud'] = {
		label = 'Radioaktiver Kush',
		weight = 2,
		stack = true,
		description = "Dont Smoke that shit trust me!!! IT'LL KILL YOU"
	},

	['radioactive_seed'] = {
		label = 'Radioaktiver Samen',
		weight = 2,
		stack = true,
		description = nil
	},

	['drug_lsd'] = {
		label = 'LSD',
		weight = 1,
		stack = true,
		description = nil
	},

	['drug_ecstasy'] = {
		label = 'Ecstasy',
		weight = 1,
		stack = true,
		description = nil
	},

	['drug_meth'] = {
		label = 'Meth',
		weight = 1,
		stack = true,
		description = nil
	},

	['drug_lean'] = {
		label = 'Lean',
		weight = 1,
		stack = true,
		description = nil
	},

	['radioactive_weed'] = {
		label = 'Bagged Radioaktives Weed',
		weight = 1,
		stack = true,
		description = "Dont Smoke that shit trust me!!! IT'LL KILL YOU"
	},

	['radioactive_joint'] = {
		label = 'Radioaktiver Joint',
		weight = 1,
		stack = true,
		description = "Dont Smoke that shit trust me!!! IT'LL KILL YOU"
	},

	['phos'] = {
		label = 'phos',
		weight = 1,
		stack = true,
	},

	['acid'] = {
		label = 'Acid',
		weight = 1,
		stack = true,
	},

	['pseudo'] = {
		label = 'Pseudo',
		weight = 1,
		stack = true,
	},

	['coke_base'] = {
		label = 'Cocaine Base',
		weight = 1,
		stack = true,
	},

	['meth_cooking_table'] = {
		label = 'Meth Cooking Table',
		weight = 1000,
		stack = true,
	},

	['explosive_meth'] = {
		label = 'Explosive Meth',
		weight = 1,
		stack = true,
	},

	['meth_oven'] = {
		label = 'Meth Oven',
		weight = 2500,
		stack = true,
	},

	['coke_oven'] = {
		label = 'Coke Oven',
		weight = 2500,
		stack = true,
	},

	['acapulcogold_trimmed_bud'] = {     -- ----------  mit den items bis 716 sind joints mit dabei
		label = 'Acapulco Gold Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Acapulco Gold Blüte.'
	},

	['acapulcogold_joint'] = {
		label = 'Acapulco Gold Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Joint aus Acapulco Gold.',
	},

	['amnesia_bud'] = {
		label = 'Amnesia Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Amnesia Blüte.'
	},

	['amnesia_joint'] = {
		label = 'Amnesia Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Joint aus Amnesia.',
	},

	['blue_bud'] = {
		label = 'Blue Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Blue Blüte.'
	},

	['kush_bud'] = {
		label = 'OG Kush Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Take the OG.'
	},

	['banana_bud'] = {
		label = 'Banana Haze Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Banana Blüte.'
	},

	['blue_joint'] = {
		label = 'Blue Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Blue Joint.',
	},

	['cheese_bud'] = {
		label = 'Cheese Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Cheese Blüte.'
	},

	['cheese_joint'] = {
		label = 'Cheese Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Cheese Joint.',
	},

	['colombiangold_trimmed_bud'] = {
		label = 'Colombian Gold Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Colombian Gold Blüte.'
	},

	['colombiangold_joint'] = {
		label = 'Colombian Gold Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Colombian Gold Joint.',
	},

	['granddaddypurple_bud'] = {
		label = 'Granddaddy Purple Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Granddaddy Purple Blüte.'
	},

	['granddaddypurple_joint'] = {
		label = 'Granddaddy Purple Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Granddaddy Purple Joint.',
	},

	['greengelato_trimmed_bud'] = {
		label = 'Green Gelato Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Green Gelato Blüte.'
	},

	['greengelato_joint'] = {
		label = 'Green Gelato Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Green Gelato Joint.',
	},

	['lemon_haze_bud'] = {
		label = 'Lemon Haze Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Lemon Haze Blüte.'
	},

	['lemon_joint'] = {
		label = 'Lemon Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Lemon Joint.',
	},

	['mango_bud'] = {
		label = 'Mango Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Mango Blüte.'
	},

	['mango_joint'] = {
		label = 'Mango Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Mango Joint.',
	},

	['purple_bud'] = {
		label = 'Purple Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Purple Blüte.'
	},

	['silver_joint'] = {
		label = 'Silver Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Silver Joint.',
	},

	['supersilver_bud'] = {
		label = 'Super Silver Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Super Silver Blüte.'
	},

	['sourdiesel_bud'] = {
		label = 'Sour Diesel Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Sour Diesel Blüte.'
	},

	['sourdiesel_joint'] = {
		label = 'Sour Diesel Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Sour Diesel Joint.',
	},

	['stinger_bud'] = {
		label = 'Stinger Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte Stinger Blüte.'
	},

	['stinger_joint'] = {
		label = 'Stinger Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter Stinger Joint.',
	},

	['whitewidow_bud'] = {
		label = 'White Widow Bud',
		weight = 2,
		stack = true,
		close = true,
		description = 'Getrimmte White Widow Blüte.'
	},

	['whitewidow_joint'] = {
		label = 'White Widow Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter White Widow Joint.',
	},

	['banana_joint'] = {
		label = 'Bnanana Haze Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter White Widow Joint.',
	},

	['purple_joint'] = {
		label = 'Purple Haze Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter White Widow Joint.',
	},

	['kush_joint'] = {
		label = 'OG Kush Joint',
		weight = 1,
		stack = true,
		close = true,
		description = 'Gedrehter White Widow Joint.',
	},

	['blank_tab_sheet'] = {
		label = 'Blank tab sheet',
		weight = 1,
		stack = true,
		close = true,
	},

	['blue_dream'] = {
		label = 'Blue Dream',
		weight = 1,
		stack = true,
		close = true,
	},

	['blue_dream_seed'] = {
		label = 'Blue Dream seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['blue_spore'] = {
		label = 'Blue Spore',
		weight = 1,
		stack = true,
		close = true,
	},

	['blue_spore_seed'] = {
		label = 'Blue Spore seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['bolt_cutters'] = {
		label = 'Bolt cutters',
		weight = 1,
		stack = true,
		close = true,
	},

	['brick_mold'] = {
		label = 'Brick mold',
		weight = 1,
		stack = true,
		close = true,
	},

	['brick_press'] = {
		label = 'Brick press',
		weight = 1,
		stack = true,
		close = true,
	},

	['cable_tie'] = {
		label = 'Cable Tie',
		weight = 1,
		stack = true,
		close = true,
	},

	['carbon_filter'] = {
		label = 'Carbon filter',
		weight = 1,
		stack = true,
		close = true,
	},

	['chemical_precursor'] = {
		label = 'Chemical precursor',
		weight = 1,
		stack = true,
		close = true,
	},

	['chemical_reactor'] = {
		label = 'Chemical reactor',
		weight = 1,
		stack = true,
		close = true,
	},

	['chemistry_table'] = {
		label = 'Chemistry table',
		weight = 1,
		stack = true,
		close = true,
	},

	['coco_mix'] = {
		label = 'Coco mix',
		weight = 1,
		stack = true,
		close = true,
	},

	['coke_baggy'] = {
		label = 'Cocaine baggy',
		weight = 1,
		stack = true,
		close = true,
	},

	['coke_powder'] = {
		label = 'Cocaine powder',
		weight = 1,
		stack = true,
		close = true,
	},

	['curing_shelf'] = {
		label = 'Curing shelf',
		weight = 1,
		stack = true,
		close = true,
	},

	['dealer_guide_book'] = {
		label = 'Dealer guide book',
		weight = 1,
		stack = true,
		close = true,
	},

	['desert_ephedra'] = {
		label = 'Desert Ephedra',
		weight = 1,
		stack = true,
		close = true,
	},

	['desert_ephedra_seed'] = {
		label = 'Desert Ephedra seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['desert_root'] = {
		label = 'Desert root',
		weight = 1,
		stack = true,
		close = true,
	},

	['digital_scale'] = {
		label = 'Digital scale',
		weight = 1,
		stack = true,
		close = true,
	},

	['dried_mushroom'] = {
		label = 'Dried mushrooms',
		weight = 1,
		stack = true,
		close = true,
	},

	['drug_generator_t1'] = {
		label = 'Generator T1',
		weight = 1,
		stack = true,
		close = true,
	},

	['drug_generator_t2'] = {
		label = 'Generator T2',
		weight = 1,
		stack = true,
		close = true,
	},

	['drug_generator_t3'] = {
		label = 'Generator T3',
		weight = 1,
		stack = true,
		close = true,
	},

	['drug_generator_t4'] = {
		label = 'Generator T4',
		weight = 1,
		stack = true,
		close = true,
	},

	['drug_generator_t5'] = {
		label = 'Generator T5',
		weight = 1,
		stack = true,
		close = true,
	},

	['drug_oven'] = {
		label = 'Drug oven',
		weight = 1,
		stack = true,
		close = true,
	},

	['drug_packaging'] = {
		label = 'Packaging material',
		weight = 1,
		stack = true,
		close = true,
	},

	['drug_press'] = {
		label = 'Drug press',
		weight = 1,
		stack = true,
		close = true,
	},

	['drying_rack'] = {
		label = 'Drying rack',
		weight = 1,
		stack = true,
		close = true,
	},

	['dryland_root'] = {
		label = 'Dryland Root',
		weight = 1,
		stack = true,
		close = true,
	},

	['dryland_root_seed'] = {
		label = 'Dryland Root seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['empty_baggy'] = {
		label = 'Empty baggy',
		weight = 1,
		stack = true,
		close = true,
	},

	['empty_bottle'] = {
		label = 'Empty bottle',
		weight = 1,
		stack = true,
		close = true,
	},

	['empty_capsule'] = {
		label = 'Empty capsule',
		weight = 1,
		stack = true,
		close = true,
	},

	['empty_cup'] = {
		label = 'Empty cup',
		weight = 1,
		stack = true,
		close = true,
	},

	['empty_jar'] = {
		label = 'Empty jar',
		weight = 1,
		stack = true,
		close = true,
	},

	['ephedra_leaf'] = {
		label = 'Ephedra leaves',
		weight = 1,
		stack = true,
		close = true,
	},

	['foil_pack'] = {
		label = 'Foil packaging',
		weight = 1,
		stack = true,
		close = true,
	},

	['garden_scissors'] = {
		label = 'Garden scissors',
		weight = 1,
		stack = true,
		close = true,
	},

	['gelato'] = {
		label = 'Gelato',
		weight = 1,
		stack = true,
		close = true,
	},

	['gelato_seed'] = {
		label = 'Gelato seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['grow_lamp'] = {
		label = 'Grow lamp',
		weight = 1,
		stack = true,
		close = true,
	},

	['grow_tent'] = {
		label = 'Grow tent',
		weight = 1,
		stack = true,
		close = true,
	},

	['heist_planning_table'] = {
		label = 'Heist planning table',
		weight = 1,
		stack = true,
		close = true,
	},

	['herbal_extract'] = {
		label = 'Herbal extract',
		weight = 1,
		stack = true,
		close = true,
	},

	['herbal_pill'] = {
		label = 'Herbal capsule',
		weight = 1,
		stack = true,
		close = true,
	},

	['herbal_stimulant'] = {
		label = 'Herbal stimulant',
		weight = 1,
		stack = true,
		close = true,
	},

	['herbal_stimulant_seed'] = {
		label = 'Herbal stimulant seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['hydro_bucket'] = {
		label = 'Hydro bucket',
		weight = 1,
		stack = true,
		close = true,
	},

	['industrial_fan'] = {
		label = 'Industrial fan',
		weight = 1,
		stack = true,
		close = true,
	},

	['industrial_lamp'] = {
		label = 'Industrial lamp',
		weight = 1,
		stack = true,
		close = true,
	},

	['lab_filter'] = {
		label = 'Lab filter',
		weight = 1,
		stack = true,
		close = true,
	},

	['lab_shelf_large'] = {
		label = 'Secured storage rack',
		weight = 1,
		stack = true,
		close = true,
	},

	['lab_shelf_medium'] = {
		label = 'Industrial shelf',
		weight = 1,
		stack = true,
		close = true,
	},

	['lab_shelf_small'] = {
		label = 'Small storage shelf',
		weight = 1,
		stack = true,
		close = true,
	},

	['lab_supply_kit'] = {
		label = 'Lab supply kit',
		weight = 1,
		stack = true,
		close = true,
	},

	['label_printer'] = {
		label = 'Label printer',
		weight = 1,
		stack = true,
		close = true,
	},

	['lean'] = {
		label = 'Lean',
		weight = 1,
		stack = true,
		close = true,
	},

	['lean_bottle'] = {
		label = 'Lean bottle',
		weight = 1,
		stack = true,
		close = true,
	},

	['lean_cup'] = {
		label = 'Lean cup',
		weight = 1,
		stack = true,
		close = true,
	},

	['lean_mix'] = {
		label = 'Syrup mixture',
		weight = 1,
		stack = true,
		close = true,
	},

	['lean_seed'] = {
		label = 'Lean seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['living_soil'] = {
		label = 'Living soil',
		weight = 1,
		stack = true,
		close = true,
	},

	['lsd_seed'] = {
		label = 'LSD seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['lsd_tab_unpacked'] = {
		label = 'Unpacked tab',
		weight = 1,
		stack = true,
		close = true,
	},

	['lsd_tabs'] = {
		label = 'LSD tabs',
		weight = 1,
		stack = true,
		close = true,
	},

	['meth_baggy'] = {
		label = 'Crystal baggy',
		weight = 1,
		stack = true,
		close = true,
	},

	['meth_crystal'] = {
		label = 'Meth crystals',
		weight = 1,
		stack = true,
		close = true,
	},

	['meth_seed'] = {
		label = 'Meth seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['mixing_table'] = {
		label = 'Mixing table',
		weight = 1,
		stack = true,
		close = true,
	},

	['mountain_coca'] = {
		label = 'Mountain Coca',
		weight = 1,
		stack = true,
		close = true,
	},

	['mountain_coca_seed'] = {
		label = 'Mountain Coca seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['mushroom_baggy'] = {
		label = 'Mushroom baggy',
		weight = 1,
		stack = true,
		close = true,
	},

	['og_kush'] = {
		label = 'OG Kush',
		weight = 1,
		stack = true,
		close = true,
	},

	['og_kush_seed'] = {
		label = 'OG Kush seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['packaging_table'] = {
		label = 'Packaging table',
		weight = 1,
		stack = true,
		close = true,
	},

	['plant_medicine'] = {
		label = 'Plant treatment',
		weight = 1,
		stack = true,
		close = true,
	},

	['plant_nutrients'] = {
		label = 'Plant nutrients',
		weight = 1,
		stack = true,
		close = true,
	},

	['potting_soil'] = {
		label = 'Potting soil',
		weight = 1,
		stack = true,
		close = true,
	},

	['precision_scissors'] = {
		label = 'Precision scissors',
		weight = 1,
		stack = true,
		close = true,
	},

	['purple_haze'] = {
		label = 'Purple Haze',
		weight = 1,
		stack = true,
		close = true,
	},

	['purple_haze_seed'] = {
		label = 'Purple Haze seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['purple_poppy'] = {
		label = 'Purple Poppy',
		weight = 1,
		stack = true,
		close = true,
	},

	['purple_poppy_seed'] = {
		label = 'Purple Poppy seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['rare_weed_seed'] = {
		label = 'Rare weed seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['raw_weed'] = {
		label = 'Weed buds',
		weight = 1,
		stack = true,
		close = true,
	},

	['resin_rich_seed'] = {
		label = 'Resin-rich weed seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['resin_scraper'] = {
		label = 'Resin scraper',
		weight = 1,
		stack = true,
		close = true,
	},

	['resin_tap'] = {
		label = 'Resin tap',
		weight = 1,
		stack = true,
		close = true,
	},

	['rolling_paper'] = {
		label = 'Rolling paper',
		weight = 1,
		stack = true,
		close = true,
	},

	['sealed_bottle_pack'] = {
		label = 'Sealed bottle pack',
		weight = 1,
		stack = true,
		close = true,
	},

	['small_fan'] = {
		label = 'Small fan',
		weight = 1,
		stack = true,
		close = true,
	},

	['small_grow_lamp'] = {
		label = 'Small grow lamp',
		weight = 1,
		stack = true,
		close = true,
	},

	['small_shovel'] = {
		label = 'Small shovel',
		weight = 1,
		stack = true,
		close = true,
	},

	['spore_sample'] = {
		label = 'Spore sample',
		weight = 1,
		stack = true,
		close = true,
	},

	['stolen_recipe_notes'] = {
		label = 'Stolen recipe notes',
		weight = 1,
		stack = false,
		close = true,
	},

	['syrup_base'] = {
		label = 'Syrup base',
		weight = 1,
		stack = true,
		close = true,
	},

	['tab_solution'] = {
		label = 'Tab solution',
		weight = 1,
		stack = true,
		close = true,
	},

	['trimming_shears'] = {
		label = 'Trimming shears',
		weight = 1,
		stack = true,
		close = true,
	},

	['trimming_table'] = {
		label = 'Trimming table',
		weight = 1,
		stack = true,
		close = true,
	},

	['vacuum_bag'] = {
		label = 'Vacuum bag',
		weight = 1,
		stack = true,
		close = true,
	},

	['water_canister'] = {
		label = 'Water Canister',
		weight = 1,
		stack = true,
		close = true,
	},

	['weed'] = {
		label = 'Weed',
		weight = 1,
		stack = true,
		close = true,
	},

	['weed_baggy'] = {
		label = 'Weed baggy',
		weight = 1,
		stack = true,
		close = true,
	},

	['weed_cured'] = {
		label = 'Cured buds',
		weight = 1,
		stack = true,
		close = true,
	},

	['weed_dried'] = {
		label = 'Dried buds',
		weight = 1,
		stack = true,
		close = true,
	},

	['weed_premium_jar'] = {
		label = 'Premium weed jar',
		weight = 1,
		stack = true,
		close = true,
	},

	['white_widow'] = {
		label = 'White Widow',
		weight = 1,
		stack = true,
		close = true,
	},

	['white_widow_seed'] = {
		label = 'White Widow seed',
		weight = 1,
		stack = true,
		close = true,
	},

	['wild_mushroom'] = {
		label = 'Wild mushrooms',
		weight = 1,
		stack = true,
		close = true,
	},

	['weed_og_kush'] = {
		label = 'OG Kush',
		weight = 40,
		stack = true,
		close = true,
	},

	['weed_purple_haze'] = {
		label = 'Purple Haze',
		weight = 40,
		stack = true,
		close = true,
	},

	['weed_amnesia_haze'] = {
		label = 'Amnesia Haze',
		weight = 40,
		stack = true,
		close = true,
	},

	['weed_white_widow'] = {
		label = 'White Widow',
		weight = 40,
		stack = true,
		close = true,
	},

	['joint_og_kush'] = {
		label = 'OG Kush Joint',
		weight = 20,
		stack = true,
		close = true,
	},

	['joint_purple_haze'] = {
		label = 'Purple Haze Joint',
		weight = 20,
		stack = true,
		close = true,
	},

	['joint_amnesia_haze'] = {
		label = 'Amnesia Haze Joint',
		weight = 20,
		stack = true,
		close = true,
	},

	['joint_white_widow'] = {
		label = 'White Widow Joint',
		weight = 20,
		stack = true,
		close = true,
	},

	['rolling_papers_pack'] = {
		label = 'Rolling Papers Pack',
		weight = 50,
		stack = true,
		close = true,
	},

	['jolly_rancher_pack'] = {
		label = 'Jolly Rancher Pack',
		weight = 100,
		stack = true,
		close = true,
		description = 'A sealed pack of Jolly Rancher Gummies'
	},

	['stoney_thc_pack'] = {
		label = 'Stoney THC Pack',
		weight = 100,
		stack = true,
		close = true,
		description = 'A sealed pack of Stoney THC Gummies'
	},

	['whis_bites_pack'] = {
		label = 'Wake N Bakey Pack',
		weight = 100,
		stack = true,
		close = true,
		description = 'A sealed pack of Wake N Bakey Bites'
	},

	['jolly_rancher_gummies'] = {
		label = 'Jolly Rancher Gummies',
		weight = 20,
		stack = true,
		close = true,
		description = 'A THC-infused gummy'
	},

	['stoney_thc_gummies'] = {
		label = 'Stoney THC Gummies',
		weight = 20,
		stack = true,
		close = true,
		description = 'A potent THC-infused gummy'
	},

	['whis_bites_gummies'] = {
		label = 'Wake N Bakey Bites',
		weight = 20,
		stack = true,
		close = true,
		description = 'A THC-infused breakfast bite'
	},

	['drug_package'] = {
		label = 'Verdächtiges Päckchen',
		weight = 250,
		stack = true,
		close = true
	},

	['oxlyn_coke_plate'] = {
		label = 'Small plate',
		weight = 180,
		stack = false,
		close = true,
		consume = 0,
		description = 'Small black ceramic plate. Use it to place it on a surface.',
		client = {
			export = 'oxlyn-cokesnort.usePlate'
		}
	},

	['oxlyn_coke_tray'] = {
		label = 'Serving tray',
		weight = 350,
		stack = false,
		close = true,
		consume = 0,
		description = 'Small serving tray. Place it, prepare powder on it or carry it to another surface.',
		client = {
			export = 'oxlyn-cokesnort.useTray'
		}
	},

	['oxlyn_coke_bag'] = {
		label = 'Coke bag',
		weight = 10,
		stack = true,
		close = true,
		consume = 0,
		description = 'Use it to pour onto a flat surface, or approach an empty plate.',
		client = {
			export = 'oxlyn-cokesnort.useBag'
		}
	},

	['amnesia_seeds'] = {    ---- samen
		label = 'Amnesia Seeds',
		weight = 2,
		stack = true,
		close = true,
		description = 'Amnesia Samen.'
	},

	['cheese_seeds'] = { -- --------------- Samen
		label = 'Cheese Samen',
		weight = 2,
		stack = true,
		close = true,
		description = 'Cheese Samen.'
	},

	['granddaddypurple_seeds'] = {  -- ----------- Samen
		label = 'Granddaddy Purple Samen',
		weight = 2,
		stack = true,
		close = true,
		description = 'Granddaddy Purple Samen.'
	},

	['greengelato_seeds'] = { -- --------------------- Samen
		label = 'Green Gelato Samen',
		weight = 2,
		stack = true,
		close = true,
		description = 'Green Gelato Samen.'
	},

	['sourdiesel_seeds'] = { -- --------------------- Samen
		label = 'Sour Diesel Samen',
		weight = 2,
		stack = true,
		close = true,
		description = nil
	},

	['whitewidow_seeds'] = {
		label = 'White Widow Samen',
		weight = 2,
		stack = true,
		close = true,
		description = nil
	},

	['specter_buds'] = {
    label = 'Specter Buds',
    weight = 50,
    stack = false,
    close = true,
    description = 'Wireless earbuds. Connect them in the Specter Buds app.',
},


["promethazine_codeine"] = {
	label = "Promethazine w/ Codeine",
	weight = 250,
	stack = true,
	close = true,
	description = "A prescription purple syrup often used in lean."
},
["actavis_og"] = {
	label = "Actavis OG",
	weight = 250,
	stack = true,
	close = true,
	description = "Rare and discontinued high-quality purple syrup."
},
["hitech_syrup"] = {
	label = "Hi-Tech Syrup",
	weight = 250,
	stack = true,
	close = true,
	description = "Pharmaceutical-grade purple syrup, commonly used in lean."
},
["tussionex_yellow"] = {
	label = "Tussionex Syrup",
	weight = 250,
	stack = true,
	close = true,
	description = "Thick yellow syrup containing hydrocodone."
},
["robitussin_ac"] = {
	label = "Robitussin AC",
	weight = 250,
	stack = true,
	close = true,
	description = "Weaker red syrup containing codeine, often used as a cheap lean alternative."
},

['weed_seed'] = {
    label = 'Cannabis-Samen',
    weight = 1,
    stack = true,
    close = true,
    description = 'Samen einer Cannabis-Pflanze. Braucht Erde, Wasser und Geduld.',
    consume = 0,
    server = { export = 'nx_drugs.plantSeed' },
},

['plant_pot'] = {
    label = 'Blumentopf',
    weight = 800,
    stack = true,
    close = true,
    description = 'Ein großer Topf mit Erde. Erlaubt Anbau in Innenräumen und auf Beton.',
    consume = 0,
    server = { export = 'nx_drugs.placePot' },
},

['fertilizer'] = {
    label = 'Dünger',
    weight = 500,
    stack = true,
    close = true,
    description = 'Nährstoffreicher Dünger. Mehr Ertrag und bessere Reinheit.',
},

-- ----------------------------- Rohstoffe / Drogen (alle mit purity-Metadaten) -----------------------------
['weed_bud'] = {
    label = 'Cannabis-Blüte',
    weight = 5,
    stack = true,                      -- stackt nur bei identischer Reinheit
    close = true,
    description = 'Getrocknete Cannabis-Blüte.',
    consume = 0,
    buttons = {
        {
            label = 'Strecken',
            action = function(slot) TriggerEvent('nx_drugs:client:openCutMenu', slot) end,
        },
        {
            label = 'Joint drehen',
            action = function(slot) TriggerEvent('nx_drugs:client:rollJoint', slot) end,
        },
    },
},

['papers'] = {
    label = 'Blättchen',
    weight = 2,
    stack = true,
    close = true,
    description = 'Zigarettenpapier – perfekt zum Drehen.',
},

['joint'] = {
    label = 'Joint',
    weight = 10,
    stack = false,                     -- jeder Joint hat eigene Züge/Reinheit
    close = true,
    description = 'Selbstgedreht. Mehrere Züge – kann geteilt werden.',
    consume = 0,
    degrade = 0,                       -- kein Zeit-Verfall; Balken steuert nx_drugs über metadata.durability
    server = { export = 'nx_drugs.useJoint' },
    -- Standardmetadaten beim Drehen: { purity = <x>, uses = 5, maxUses = 5, durability = 100 }
},

['cocaine'] = {
    label = 'Kokain',
    weight = 3,
    stack = true,
    close = true,
    description = 'Feines weißes Pulver.',
    consume = 0,
    server = { export = 'nx_drugs.useCocaine' },
    buttons = {
        { label = 'Strecken', action = function(slot) TriggerEvent('nx_drugs:client:openCutMenu', slot) end },
    },
},

['meth'] = {
    label = 'Methamphetamin',
    weight = 3,
    stack = true,
    close = true,
    description = 'Kristalline Substanz mit bläulichem Schimmer.',
    consume = 0,
    server = { export = 'nx_drugs.useMeth' },
    buttons = {
        { label = 'Strecken', action = function(slot) TriggerEvent('nx_drugs:client:openCutMenu', slot) end },
    },
},

['heroin'] = {
    label = 'Heroin',
    weight = 3,
    stack = true,
    close = true,
    description = 'Braunes Pulver. Extrem gefährlich.',
    consume = 0,
    server = { export = 'nx_drugs.useHeroin' },
    buttons = {
        { label = 'Strecken', action = function(slot) TriggerEvent('nx_drugs:client:openCutMenu', slot) end },
    },
},

['lsd_tab'] = {
    label = 'LSD-Blotter',
    weight = 1,
    stack = true,
    close = true,
    description = 'Ein bedrucktes Papierstück. Nicht blinzeln.',
    consume = 0,
    server = { export = 'nx_drugs.useLSD' },
},

['magic_mushroom'] = {
    label = 'Zauberpilze',
    weight = 4,
    stack = true,
    close = true,
    description = 'Getrocknete Psilocybin-Pilze.',
    consume = 0,
    server = { export = 'nx_drugs.useMushroom' },
},

-- Rohstoffe für Labore (können purity-Metadaten tragen; Airdrop-Ware = 100)
['poppy_resin'] = {
    label = 'Opium-Harz',
    weight = 20,
    stack = true,
    close = true,
    description = 'Eingedickter Milchsaft des Schlafmohns.',
},

['pseudoephedrine'] = {
    label = 'Pseudoephedrin',
    weight = 15,
    stack = true,
    close = true,
    description = 'Grundstoff für Methamphetamin.',
},

['lithium'] = {
    label = 'Lithium-Zellen',
    weight = 30,
    stack = true,
    close = true,
    description = 'Ausgeschlachtete Lithium-Batterien.',
},

['acetone'] = {
    label = 'Aceton',
    weight = 100,
    stack = true,
    close = true,
    description = 'Lösungsmittel. Leicht entzündlich.',
},

['chemical_solvent'] = {
    label = 'Chemisches Lösungsmittel',
    weight = 150,
    stack = true,
    close = true,
    description = 'Industrielles Lösungsmittel für Extraktionen.',
},

['lsd_precursor'] = {
    label = 'Mutterkorn-Extrakt',
    weight = 10,
    stack = true,
    close = true,
    description = 'Ausgangsstoff für LSD.',
},

-- ----------------------------- MODUL 1: Strecken -----------------------------
['baking_soda'] = {
    label = 'Backpulver',
    weight = 30,
    stack = true,
    close = true,
    description = 'Harmlos aussehendes weißes Pulver. Streckmittel.',
},

-- ----------------------------- MODUL 3: Labore -----------------------------
['lab_keycard'] = {
    label = 'Labor-Keycard',
    weight = 10,
    stack = false,
    close = true,
    description = 'Magnetkarte ohne Aufdruck. Öffnet ein verstecktes Labor.',
    -- Metadaten: { tier = 1..3, lab = '<labId>'|nil, serial = '…' }
},

['police_ram'] = {
    label = 'Polizei-Rammbock',
    weight = 7000,
    stack = false,
    close = true,
    description = 'Zum gewaltsamen Öffnen von Labor-Eingängen. Nur für den Dienst.',
},

-- ----------------------------- MODUL 4: Konsum / Behandlung -----------------------------
['rehab_pills'] = {
    label = 'Reha-Tabletten',
    weight = 20,
    stack = true,
    close = true,
    description = 'Lindert Entzugserscheinungen und senkt langfristig die Abhängigkeit.',
    consume = 0,
    server = { export = 'nx_drugs.useRehabPills' },
},

['naloxone'] = {
    label = 'Naloxon-Spritze',
    weight = 50,
    stack = true,
    close = true,
    description = 'Beendet eine Opioid-Überdosis. Lebensretter.',
    consume = 0,
    server = { export = 'nx_drugs.useNaloxone' },
},

-- ----------------------------- MODUL 5: Geld / Handel -----------------------------
-- 'black_money' ist in ox_inventory bereits enthalten.                      [SKIP-WENN-VORHANDEN]
-- ['black_money'] = { label = 'Schwarzgeld', weight = 0, stack = true, close = true },

['drug_brick'] = {
    label = 'Drogen-Brick',
    weight = 1000,
    stack = true,                      -- stackt nur bei identischen Metadaten (drug + purity)
    close = true,
    description = 'Fest verschweißtes Paket. Hochwertige Schmuggelware.',
    -- Metadaten: { drug = 'cocaine'|'meth'|'weed_bud'|'heroin', purity = 1..100 }
},

-- ----------------------------- MODUL 6: Schmuggler -----------------------------
-- ----------------------------- MODUL 7: Verstecke & Polizei -----------------------------
['stash_can'] = {
    label = 'Präparierte Cola-Dose',
    weight = 150,
    stack = false,
    close = true,
    description = 'Sieht aus wie eine normale Dose. Der Boden lässt sich abdrehen.',
    consume = 0,
    server = { export = 'nx_drugs.useStashCan' },
    -- Metadaten: { stashId = 'nx_can_<uuid>' } – wird beim ersten Öffnen vergeben
},

['hidden_box'] = {
    label = 'Versteckkiste',
    weight = 2500,
    stack = true,
    close = true,
    description = 'Wasserdichte Kiste zum Vergraben. Braucht eine Schaufel.',
    consume = 0,
    server = { export = 'nx_drugs.buryBox' },
},

['drug_testkit'] = {
    label = 'Drogen-Schnelltest',
    weight = 100,
    stack = false,
    close = true,
    description = 'Speicheltest auf THC, Kokain, Meth und Psychedelika.',
    consume = 0,
    -- Metadaten: { uses = 5, maxUses = 5, durability = 100 }
},

-- ----------------------------- MODUL 8: Events -----------------------------
['cartel_pager'] = {
    label = 'Kartell-Pager',
    weight = 100,
    stack = false,
    close = true,
    description = 'Piept bei großen Lieferungen. Wer ihn trägt, ist im Spiel.',
},

-- ----------------------------- MODUL 9: Informanten -----------------------------
['police_wire'] = {
    label = 'Verdeckter Sender',
    weight = 80,
    stack = false,
    close = true,
    description = 'Winziger Sender mit GPS und Mikrofon. Darf nicht entdeckt werden.',
    consume = 0,
    -- Metadaten: { serial, informant = '<identifier>', durability = 0..100 (Akku), active = true }
},

---------------------------------
-- ?? Baby Bottles (1 Line Left)
---------------------------------
["babybottle_promethazine_codeine_1line"] = {
	label = "Baby Bottle (Promethazine w/ Codeine - 1 Line)",
	weight = 300,
	stack = true,
	close = true,
	description = "A baby bottle with only 1 line of Promethazine w/ Codeine lean left."
},
["babybottle_actavis_og_1line"] = {
	label = "Baby Bottle (Actavis OG - 1 Line)",
	weight = 300,
	stack = true,
	close = true,
	description = "A baby bottle with only 1 line of Actavis OG lean left."
},
["babybottle_hitech_syrup_1line"] = {
	label = "Baby Bottle (Hi-Tech Syrup - 1 Line)",
	weight = 300,
	stack = true,
	close = true,
	description = "A baby bottle with only 1 line of Hi-Tech lean left."
},
["babybottle_tussionex_yellow_1line"] = {
	label = "Baby Bottle (Tussionex Syrup - 1 Line)",
	weight = 300,
	stack = true,
	close = true,
	description = "A baby bottle with only 1 line of yellow Tussionex lean left."
},
["babybottle_robitussin_ac_1line"] = {
	label = "Baby Bottle (Robitussin AC - 1 Line)",
	weight = 300,
	stack = true,
	close = true,
	description = "A baby bottle with only 1 line of Robitussin AC lean left."
},

---------------------------------
-- ?? Baby Bottles (Empty)
---------------------------------
["babybottle_empty"] = {
	label = "Empty Baby Bottle",
	weight = 100,
	stack = true,
	close = true,
	description = "An empty baby bottle, ready to be filled."
},

---------------------------------
-- ?? Sodas (Bottles)
---------------------------------
["lemon_lime_soda"] = {
	label = "Lemon-Lime Soda",
	weight = 350,
	stack = true,
	close = true,
	description = "A refreshing lemon-lime flavored soda."
},
["orange_soda"] = {
	label = "Orange Soda",
	weight = 350,
	stack = true,
	close = true,
	description = "A sweet and fruity orange-flavored soda."
},

---------------------------------
-- ?? Sodas (Cups Only)
---------------------------------
["cup_lemon_lime_soda"] = {
	label = "Cup of Lemon-Lime Soda",
	weight = 200,
	stack = true,
	close = true,
	description = "A styrofoam cup filled with lemon-lime soda."
},
["cup_orange_soda"] = {
	label = "Cup of Orange Soda",
	weight = 200,
	stack = true,
	close = true,
	description = "A styrofoam cup filled with orange soda."
},

---------------------------------
-- ?? Lemon-Lime Soda + Lean
---------------------------------
["cup_lemon_lime_promethazine_codeine"] = {
	label = "Lemon-Lime Soda with Codeine",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with codeine syrup."
},
["cup_lemon_lime_actavis_og"] = {
	label = "Lemon-Lime Soda with Actavis",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with Actavis syrup."
},
["cup_lemon_lime_hitech_syrup"] = {
	label = "Lemon-Lime Soda with Hi-Tech",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with Hi-Tech syrup."
},
["cup_lemon_lime_tussionex_yellow"] = {
	label = "Lemon-Lime Soda with Tussionex",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with yellow Tussionex syrup."
},
["cup_lemon_lime_robitussin_ac"] = {
	label = "Lemon-Lime Soda with Robitussin AC",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with Robitussin AC syrup."
},

---------------------------------
-- ?? Orange Soda + Lean
---------------------------------
["cup_orange_promethazine_codeine"] = {
	label = "Orange Soda with Codeine",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with codeine syrup."
},
["cup_orange_actavis_og"] = {
	label = "Orange Soda with Actavis",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with Actavis syrup."
},
["cup_orange_hitech_syrup"] = {
	label = "Orange Soda with Hi-Tech",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with Hi-Tech syrup."
},
["cup_orange_tussionex_yellow"] = {
	label = "Orange Soda with Tussionex",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with yellow Tussionex syrup."
},
["cup_orange_robitussin_ac"] = {
	label = "Orange Soda with Robitussin AC",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with Robitussin AC syrup."
},

---------------------------------
-- ?? Lemon-Lime Soda + Lean (Iced)
---------------------------------
["cup_lemon_lime_promethazine_codeine_ice"] = {
	label = "Lemon-Lime Soda with Codeine (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with codeine syrup and ice cubes."
},
["cup_lemon_lime_actavis_og_ice"] = {
	label = "Lemon-Lime Soda with Actavis (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with Actavis syrup and ice cubes."
},
["cup_lemon_lime_hitech_syrup_ice"] = {
	label = "Lemon-Lime Soda with Hi-Tech (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with Hi-Tech syrup and ice cubes."
},
["cup_lemon_lime_tussionex_yellow_ice"] = {
	label = "Lemon-Lime Soda with Tussionex (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with yellow Tussionex syrup and ice cubes."
},
["cup_lemon_lime_robitussin_ac_ice"] = {
	label = "Lemon-Lime Soda with Robitussin AC (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of lemon-lime soda mixed with Robitussin AC syrup and ice cubes."
},

---------------------------------
-- ?? Orange Soda + Lean (Iced)
---------------------------------
["cup_orange_promethazine_codeine_ice"] = {
	label = "Orange Soda with Codeine (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with codeine syrup and ice cubes."
},
["cup_orange_actavis_og_ice"] = {
	label = "Orange Soda with Actavis (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with Actavis syrup and ice cubes."
},
["cup_orange_hitech_syrup_ice"] = {
	label = "Orange Soda with Hi-Tech (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with Hi-Tech syrup and ice cubes."
},
["cup_orange_tussionex_yellow_ice"] = {
	label = "Orange Soda with Tussionex (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with yellow Tussionex syrup and ice cubes."
},
["cup_orange_robitussin_ac_ice"] = {
	label = "Orange Soda with Robitussin AC (Ice)",
	weight = 250,
	stack = true,
	close = true,
	description = "A cup of orange soda mixed with Robitussin AC syrup and ice cubes."
},

---------------------------------
-- ?? Misc
---------------------------------
["styrofoam_cup_empty"] = {
	label = "Empty Styrofoam Cup",
	weight = 50,
	stack = true,
	close = true,
	description = "A plain styrofoam cup, ready to be filled."
},
["ice_cubes"] = {
	label = "Ice Cubes",
	weight = 100,
	stack = true,
	close = true,
	description = "A small bag of ice cubes for chilling drinks."
},

	-- ======================================================================
	-- Werkzeuge & Handwerk (51)
	-- ======================================================================

	['schere'] = {
		label = 'Schere',
		weight = 50,
		stack = false,
		close = true,
		client = {
			export = 'rlo_blindfold.blindfoldoff',
		},
		description = nil
	},

	['drill'] = {
		label = 'Bohrmaschine',
		weight = 800,
		stack = false,
		close = true,
		client = {
			export = 'atmrobbery:client:UseItem',
		},
		description = nil
	},

	['lockpick'] = {
		label = 'Dietrich',
		weight = 160,
		stack = true,
		close = true,
		consume = 0,
		description = 'Ein einfaches Werkzeug, um Fahrzeugschlösser zu knacken.',
		client = {
			export = 'nx_carkeys.useLockpick',
		},
	},

	['kabelschneider'] = {
		label = 'Kabelschneider',
		weight = 200,
		stack = false,
		close = true,
		client = {
			export = 'autokeys.hotwire',
		},
		description = nil
	},

	['bobbypin'] = {
		label = 'Handschellenschlüssel',
		weight = 10,
		stack = false,
		client = {
			event = "rlo_handcuff:uncuffplayer"
		},
		close = true,
		description = nil
	},

	['raspberry'] = {
		label = 'Raspberry Mini',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['kabel'] = {
		label = 'Kabel',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['pcb'] = {
		label = 'PCB',
		weight = 250,
		stack = true,
		close = true,
		description = nil
	},

	['schraubenzieher'] = {
		label = 'Schraubenzieher',
		weight = 100,
		stack = false,
		close = true,
		description = nil
	},

	['msrp_tape'] = {
		label = 'Klebeband',
		weight = 100,
		stack = true,
		close = true,
		client = {
			export = 'Matris_fakeplates.tape'
		}
	},

	['msrp_scharber'] = {
		label = 'Schaber',
		weight = 100,
		stack = true,
		close = true,
		client = {
			export = 'Matris_fakeplates.scharber'
		}
	},

	['spray'] = {
		label = 'Sprühdose',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['spray_remover'] = {
		label = 'Sprühfarbe Putztuch',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['wood'] = {
		label = 'Holz',
		weight = 300,
		stack = true,
		close = true,
		description = nil
	},

	['cutted_wood'] = {
		label = 'Geschnittenes Holz',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['packaged_plank'] = {
		label = 'Holzplanken',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['ladeakku'] = {
		label = 'Ladegerät',
		weight = 500,
		stack = false,
		close = true,
		description = 'Der Benzinkanister für E-Autos!'
	},

	['jail_schraubenzieher'] = {
		label = 'Alter Schraubenzieher',
		weight = 10,
		stack = false,
		close = true,
		degrade = 180,
		description = 'Etwas rostig, aber er funktioniert'
	},

	['jail_kabel'] = {
		label = 'Altes Kabel',
		weight = 10,
		stack = false,
		close = true,
		degrade = 180,
		description = 'Könnte noch nützlich sein'
	},

	['schaufel'] = {
		label = 'Schaufel',
		weight = 500,
		stack = true,
		close = true,
		description = 'Damit kann man sicher gut graben'
	},

	['electrician_ladder'] = {
		label = 'Leiter',
		weight = 100,
		stack = true,
		description = ""
	},

	['electrician_lift'] = {
		label = 'Lift',
		weight = 100,
		stack = true,
		description = ""
	},

	['electrician_rail'] = {
		label = 'Liftschiene',
		weight = 2500,
		stack = true,
		description = ""
	},

	['fixtool'] = {
		label = 'Fix Tool',
		weight = 1200,
		stack = false,
		close = true,
		description = 'Repair kit for damaged equipment'
	},

	['rope'] = {
		label = 'Seil',
		weight = 500,
		stack = false,
		close = true,
		description = "Der Feind eines ATMs",
		client = {
			export = 'atmrobbery.atm',
		}
	},

	['copperwire'] = {
		label = 'Kupferkabel',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['spray_can'] = {
		label = 'Spray Can',
		weight = 500,
		stack = true,
		close = true,
		description = 'Used for repaint jobs'
	},

	['press'] = {
		label = 'Press',
		weight = 2500,
		stack = true,
	},

	['antilag'] = {
		label = 'Antilag',
		weight = 50,
		stack = false,
		close = true,
		client = {
			export = 'T_Antilag.installanti',
		},
		description = nil
	},

	['remantilag'] = {
		label = 'Antilag Remover',
		weight = 50,
		stack = true,
		close = true,
		client = {
			export = 'T_Antilag.remanti',
		},
		description = nil
	},

	['steel'] = {
    label = 'Steel',
    weight = 1000,
    stack = true,
    close = true,
    consume = 0,
    description = 'Material used by imported weapon-route examples',
},

	['blowtorch'] = {
		label = 'Blowtorch',
		weight = 1,
		stack = true,
		close = true,
	},

	['car_battery'] = {
		label = 'Car Battery',
		weight = 1,
		stack = true,
		close = true,
	},

	['crowbar'] = {
		label = 'Crowbar',
		weight = 1,
		stack = true,
		close = true,
	},

	['fuel_can'] = {
		label = 'Fuel can',
		weight = 1,
		stack = true,
		close = true,
	},

	['paint_remover'] = {
		label = 'Paint remover',
		weight = 1,
		stack = true,
		close = true,
	},

	['vault_drill'] = {
		label = 'Vault drill',
		weight = 1,
		stack = true,
		close = true,
	},

	['pickaxe'] = {
		label = 'Spitzhacke',
		weight = 250,
		stack = false,
		close = true,
		description = 'Zum Abbau von Gestein in der Mine.'
	},

	['toolbox'] = {
		label = 'Werkzeugkasten',
		weight = 300,
		stack = false,
		close = true,
		description = 'Für Reparaturen an Stromkästen.'
	},

	['hedge_trimmer'] = {
		label = 'Heckenschere',
		weight = 150,
		stack = false,
		close = true,
		description = 'Zum Schneiden von Hecken.'
	},

	['jumper_cable'] = {
		label = 'Starthilfekabel',
		weight = 120,
		stack = false,
		close = true,
		description = 'Gibt liegengebliebenen Fahrzeugen Starthilfe.'
	},

	['cleaning_spray'] = {
		label = 'Reinigungsspray',
		weight = 500,
		stack = false,
		close = true,
		description = 'Löst Graffiti von Wänden.'
	},

	['underwater_torch'] = {
		label = 'Unterwasser-Schweißbrenner',
		weight = 250,
		stack = false,
		close = true,
		description = 'Schweißt versunkene Frachtkisten auf.'
	},

	['shovel'] = {
		label = 'Schaufel',
		weight = 200,
		stack = false,
		close = true,
		description = 'Zum Ausgraben von Fundstücken am Strand.'
	},

	['rag'] = {
		label = 'Lappen',
		weight = 10,
		stack = true,
		close = true,
		description = 'Zum Abschrubben von Graffiti.'
	},

	['wood_log'] = {
		label = 'Holzstamm',
		weight = 600,
		stack = true,
		close = true,
		description = 'Im Sägewerk zu Brettern verarbeiten.'
	},

	['wood_plank'] = {
		label = 'Holzbrett',
		weight = 800,
		stack = true,
		close = true
	},

	['frame'] = {
    label = 'Frame',
    weight = 1500,
    stack = true,
    close = true,
    consume = 0,
    description = 'Hang it on a wall and put a photo in it',
    server = {
        export = '0r-pictures.useFrame'
    }
},


	-- ======================================================================
	-- Elektronik, Hacking & Kommunikation (66)
	-- ======================================================================

	['gamestation'] = {
		label = 'MatrisGameStation',
	},

	['fplate'] = {
		label = 'Festplatte',
		weight = 1,
		stack = false,
		close = true,
		description = 'Combat Force Unit',
	},

	['fplate2'] = {
		label = 'Festplatte',
		weight = 1,
		stack = false,
		close = true,
		description = 'Doomsday Homerun',
	},

	['fplate3'] = {
		label = 'Festplatte',
		weight = 1,
		stack = false,
		close = true,
		description = 'Deplyment CF-110',
	},

	['fplate4'] = {
		label = 'Festplatte',
		weight = 1,
		stack = false,
		close = true,
		description = 'Muhammad Abdul Kjafir',
	},

	['boombox'] = {
		label = 'Boombox',
		weight = 1,
		stack = false,
		close = true,
		description = 'BE a Gangster with ts',
	},

	['switch'] = {
		label = 'MatrisV Switch',
		weight = 100,
		stack = false,
		close = true,
		description = nil
	},

	['laptop'] = {
		label = 'Laptop',
		weight = 2000,
		stack = false,
		close = true,
		description = nil
	},

	['laptop_h'] = {
		label = 'Hacker Laptop',
		weight = 2000,
		stack = false,
		close = true,
		description = nil
	},

	['secure_card'] = {
		label = 'Bank Zugangskarte',
		weight = 100,
		stack = false,
		close = true,
		description = nil
	},

	['id_card_f'] = {
		label = 'Hacking Karte',
		weight = 100,
		stack = false,
		close = true,
		description = nil
	},

	['burner_phone'] = {
		label = 'Burner phone',
		weight = 200,
		stack = true
	},

	['light1'] = {
		label = 'Portable Lamp',
		weight = 2000,
		stack = true
	},

	['light2'] = {
		label = 'Portable Lamp',
		weight = 2000,
		stack = true
	},

	['powerbank'] = {
		label = 'Powerbank',
		weight = 350,
		stack = true,
		close = true,
		description = 'Powerbank für dein Smartphone',
		consume = 0.50,
		client = {
			export = 'lb-charging.powerbank',
		}
	},

	['vape'] = { -- social item that causes slight damage to health
		label = 'Vape',
		weight = 115,
		description = "Vape-nash bruh, tastes like dissapointment",
		consume = 0,
		degrade = 60,
		client = {
			anim = { dict = 'amb@world_human_smoking@male@male_b@base', clip = 'base', flag = 49 },
			prop = { model = 'xm3_prop_xm3_vape_01a',
				pos = vec3(-0.02, -0.02, 0.02), rot = vec3(70.0, 110.0, 10.0), bone = 28422 },

			disable = { move = false, car = false, combat = false },
			usetime = 7000,
		}
	},

['radio'] = {
	label = 'Funkgerat',
	weight = 500,
	stack = false,
	close = true,
	description = 'Ein Funkgerät zur Kommunikation',
	client = {
		event = 'scully_radio:openRadio',
	},
},

	['jail_brokenphone'] = {
		label = 'Kaputtes Phone',
		weight = 10,
		stack = false,
		close = true,
		degrade = 180,
		description = 'Ein kaputtes Phone'
	},

	['jail_phone'] = {
		label = 'Phone',
		weight = 150,
		stack = false,
		close = true,
		degrade = 180,
		description = 'Phone mit Jailbreak 11.0'
	},

	['bodycam'] = {
   		label = 'AVION Bodycam',
    		description = 'Zeichnet den Einsatz auf',
    		weight = 300,
    		stack = false,
    		close = true,
    		consume = 0,
    		client = { image = 'bodycam.png', export = 'matris_bodycam.useBodycam' },
	},

	['phone_burner'] = { -- If you aren't using NPWD, remove the client section of this item
		label = 'Burner Phone',
		weight = 190,
		stack = false,
		consume = 0.17

	},

	['phonebroken'] = {
		label = 'Kaputtes Handy',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['default_lamp'] = {
		label = 'Lamp',
		weight = 200,
		stack = true,
	},

	['business_tablet'] = {
		label = 'Business Tablet',
		weight = 1,
		stack = true,
		close = true,
		description = 'Verwalte dein Business komplett uebers Tablet',
	},

	['drone'] = {
		label = 'Drohne',
		weight = 1,
		stack = true,
		close = true,
		description = 'FLIEG, FLIEG WIE EIN FUGL',
	},

	['hacktool'] = {
		label = 'Hacking tool',
		weight = 1,
		stack = true,
		close = true,
	},

	['keycard_cloner'] = {
		label = 'Keycard cloner',
		weight = 1,
		stack = true,
		close = true,
	},

	['signal_jammer'] = {
		label = 'Signal jammer',
		weight = 1,
		stack = true,
		close = true,
	},

	['stolen_burner_phone'] = {
		label = 'Stolen burner phone',
		weight = 1,
		stack = false,
		close = true,
	},

	['tablet'] = {
		label = 'Tablet',
		weight = 100,
		stack = false,
		close = true,
	},

	['oxlyn_tower'] = {
		label = 'OXLYN SOUND Tower', weight = 2850, stack = false, close = true, consume = 0,
		description = 'A full party tower. Deep bass, long reach, RGB all the way up.',
		client = { export = 'oxlyn_boombox.useBoombox', image = 'oxlyn_tower.png' }
	},

	['oxlyn_studio21'] = {
		label = 'OXLYN SOUND Studio 2.1', weight = 1850, stack = false, close = true, consume = 0,
		description = 'A 2.1 system: subwoofer and two satellites.',
		client = { export = 'oxlyn_boombox.useBoombox', image = 'oxlyn_studio21.png' }
	},

	['oxlyn_nomad'] = {
		label = 'OXLYN SOUND Nomad', weight = 4500, stack = false, close = true, consume = 0,
		description = 'A portable box with RGB rings and a full-bodied sound.',
		client = { export = 'oxlyn_boombox.useBoombox', image = 'oxlyn_nomad.png' }
	},

	['oxlyn_soundbar'] = {
		label = 'OXLYN SOUND Soundbar', weight = 2200, stack = false, close = true, consume = 0,
		description = 'A modern soundbar with an RGB line and directional audio.',
		client = { export = 'oxlyn_boombox.useBoombox', image = 'oxlyn_soundbar.png' }
	},

	['oxlyn_mini'] = {
		label = 'OXLYN SOUND Mini', weight = 850, stack = false, close = true, consume = 0,
		description = 'A pocket speaker with RGB lights, for a table or a corner.',
		client = { export = 'oxlyn_boombox.useBoombox', image = 'oxlyn_mini.png' }
	},

	['vape_battery'] = {
		label = 'Vape Battery',
		weight = 80,
		stack = true,
		close = true,
	},

	['vape_1_red'] = {
		label = 'Red Vape (Model 1)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_1_blue'] = {
		label = 'Blue Vape (Model 1)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_1_pink'] = {
		label = 'Pink Vape (Model 1)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_1_turquoise'] = {
		label = 'Turquoise Vape (Model 1)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_1_yellow'] = {
		label = 'Yellow Vape (Model 1)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_1_white'] = {
		label = 'White Vape (Model 1)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_2_red'] = {
		label = 'Red Vape (Model 2)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_2_blue'] = {
		label = 'Blue Vape (Model 2)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_2_pink'] = {
		label = 'Pink Vape (Model 2)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_2_turquoise'] = {
		label = 'Turquoise Vape (Model 2)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_2_yellow'] = {
		label = 'Yellow Vape (Model 2)',
		weight = 120,
		stack = true,
		close = true,
	},

	['vape_2_white'] = {
		label = 'White Vape (Model 2)',
		weight = 120,
		stack = true,
		close = true,
	},

	['piano'] = {
		label = 'piano',
		weight = 250,
		close = true,
		consume = 0,
		client = {},
		server = {
			export = 'rcore_piano.piano',
		},
	},

	['decrypter_usb'] = {
    label = 'Decrypter USB', weight = 100, stack = true, close = true,
    description = 'Knackt die PIN-Sperre des Black Sellers (Minigame).',
},

	['antivirus_floppy'] = {
    label = 'Antivirus-Diskette', weight = 80, stack = true, close = true,
    description = 'Repariert ein vom Virus befallenes Terminal (Bluescreen).',
},

	['floppy_disk'] = {
    label = 'Diskette (3,5")', weight = 80, stack = true, close = true, consume = 0,
    description = 'Speichert Auftragsdaten. Leere Disketten werden im Auftrags-Board beschrieben.',
    server = { export = 'deepnet_blackmarket.useItem' },
},

	['vpn_dongle'] = {
    label = 'VPN-Dongle', weight = 100, stack = false, close = true,
    description = 'Verlangsamt/pausiert die Ortung am Terminal (muss im Inventar sein).',
},

	['jammer'] = {
    label = 'Signal-Stoerer', weight = 1500, stack = true, close = true, consume = 0,
    description = 'Unterdrueckt automatische Polizei-Dispatches im Umkreis.',
    server = { export = 'deepnet_blackmarket.useItem' },
},

	['wiretap'] = {
    label = 'Polizei-Wanze', weight = 200, stack = true, close = true, consume = 0,
    description = 'Nur fuer Behoerden: an Dead Drops anbringen.',
    server = { export = 'deepnet_blackmarket.useItem' },
},

	['bug_detector'] = {
    label = 'Wanzen-Finder', weight = 400, stack = false, close = true, consume = 0,
    description = 'Prueft Dead Drops auf Wanzen und entfernt sie.',
    server = { export = 'deepnet_blackmarket.useItem' },
},

	['fake_cash'] = {
    label = 'Falschgeld', weight = 0, stack = true, close = true,
    description = 'Sieht echt aus... ist aber wertlos.',
},

	['tablet2'] = {
    label = 'Tablet',
    weight = 500,
    stack = false,
    close = true,
    client = {
        event = 'ls_tablet:useItem'
    }
},

	['cad_phone'] = {
    label = 'Arbeitshandy',
    weight = 200,
    stack = false,
    close = true,
    consume = 0, -- Item wird beim Benutzen NICHT verbraucht
    description = 'Behörden-CAD als Handy mit Kamera- und Foto-App.',
    server = { export = 'ms_cad.useItem' }
},

	['cad_tablet'] = {
    label = 'CAD-Tablet',
    weight = 600,
    stack = false,
    close = true,
    consume = 0, -- Item wird beim Benutzen NICHT verbraucht
    description = 'Behörden-CAD als Tablet.',
    server = { export = 'ms_cad.useItem' }
},

['jail_tablet'] = {
    label = 'Gefängnis-Tablet',
    weight = 600,
    stack = false,
    close = true,
    description = 'Haftverwaltung: Gefangene einsehen, Kaution festlegen, Entlassungen.',
    client = { event = 'ms_jail:openTablet' },
},

['flipphone'] = {
    label = 'Flip Phone',
    weight = 150,
    stack = false,
    close = true,
    consume = 0,
    description = 'Ein klassisches Retro-Flip-Phone.',
    client = {
        image = 'flipphone.png',
        usetime = 1000,
        -- Hier kannst du ein Event eintragen, das beim Benutzen ausgeführt wird (z.B. Handy-UI öffnen)
        -- export = 'my_phone_script:openPhone'
    }
},

['sim_card'] = {
    label = 'SIM-Karte',
    weight = 5,
    stack = true,
    close = true,
    description = 'Eine kleine SIM-Karte für Mobilgeräte.',
    client = {
        image = 'sim_card.png',
        usetime = 500
    }
},

['prepaid_card'] = {
    label = 'Prepaid-Karte',
    weight = 5,
    stack = true,
    close = true,
    description = 'Guthabenkarte zum Aufladen des Handys.',
    client = {
        image = 'prepaid_card.png',
        usetime = 1500,
        -- Beispiel für ein Use-Event, falls du die Karte direkt einlösen möchtest:
        -- event = 'my_phone:usePrepaidCard'
    }
},

	-- ======================================================================
	-- Schlüssel & Zugangsmittel (12)
	-- ======================================================================

	['keys_master_key'] = {
		label = 'Master Key',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['keys_master_key_single_use'] = {
		label = 'Master Key',
		weight = 1,
		stack = true,
		close = true,
		description = 'Wenn jemand das wegnimmt wird diese Person ohne vorwarnung gebannt!!!!'
	},

	['keys_missionrow_pd_front'] = {
		label = 'Mission Row PD Key (Front)',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['general_keycard'] = {
		label = 'General keycard',
		weight = 1,
		stack = false,
		close = true,
	},

	['stolen_lab_keycard'] = {
		label = 'Stolen lab keycard',
		weight = 1,
		stack = false,
		close = true,
	},

	['vault_keycard'] = {
		label = 'Vault keycard',
		weight = 1,
		stack = false,
		close = true,
	},

	['car_key'] = {
		label = 'Autoschlüssel',
		weight = 50,
		stack = false,
		close = true,
		consume = 0,
		description = 'Funkschlüssel für ein Fahrzeug.',
		client = {
			export = 'nx_carkeys.useCarKey',
		},
	},

	['police_masterkey'] = {
    label = 'Dienstschlüssel Polizei',
    weight = 50,
    stack = false,
    close = true,
    consume = 0,
    description = 'Öffnet alle von der Polizei ausgeparkten Dienstfahrzeuge.',
    client = {
        export = 'nx_carkeys.useMasterKey',
    },
},

	['ambulance_masterkey'] = {
    label = 'Dienstschlüssel Rettungsdienst',
    weight = 50,
    stack = false,
    close = true,
    consume = 0,
    description = 'Öffnet alle vom Rettungsdienst ausgeparkten Dienstfahrzeuge.',
    client = {
        export = 'nx_carkeys.useMasterKey',
    },
},

	['bp_masterkey'] = {
    label = 'Dienstschlüssel Border Patrol',
    weight = 50,
    stack = false,
    close = true,
    consume = 0,
    description = 'Öffnet alle von der Werkstatt ausgeparkten Dienstfahrzeuge.',
    client = {
        export = 'nx_carkeys.useMasterKey',
    },
},

	['fire_key'] = {
    label = 'Dienstschlüssel Fire Department',
    weight = 50,
    stack = false,
    close = true,
    consume = 0,
    description = 'Öffnet alle vom Lieferdienst ausgeparkten Dienstfahrzeuge.',
    client = {
        export = 'nx_carkeys.useMasterKey',
    },
},

	['usms_masterkey'] = {
    label = 'Dienstschlüssel USMS',
    weight = 50,
    stack = false,
    close = true,
    consume = 0,
    description = 'Öffnet alle vom USMS ausgeparkten Dienstfahrzeuge.',
    client = {
        export = 'nx_carkeys.useMasterKey',
    },
},

	['sahp_masterkey'] = {
    label = 'Dienstschlüssel SAHP',
    weight = 50,
    stack = false,
    close = true,
    consume = 0,
    description = 'Öffnet alle vom SAHP ausgeparkten Dienstfahrzeuge.',
    client = {
        export = 'nx_carkeys.useMasterKey',
    },
},


	-- ======================================================================
	-- Dokumente, Lizenzen & Ausweise (19)
	-- ======================================================================

	['newspaper'] = {
		label = 'Zeitung',
		weight = 150,
		stack = true,
		close = true,
		description = 'Weazel News – für die Briefkästen.'
	},

	['contract'] = {
		label = 'Fahrzeugübertragung',
		weight = 0,
		stack = false,
		close = true,
		description = 'Dokument um einer Person ein Fahrzeug zu übertragen',
	},

	['gym_membership'] = {
		label = 'Fitnessstudio Mitgliedskarte',
		weight = 1,
		stack = false,
		close = true,
		client = {
			export = 'ms_core.ShowGymCard',
			args = 'gym_membership'
		}
	},

	['weaponlic'] = {
		label = 'Waffenschein',
		description = 'Nur gültig mit Eintragung im Waffenschein',
		weight = 1,
		stack = false,
		close = true,
		client = {
			export = 'ms_core.ShowIdentityCard',
			args = 'weaponlic'
		},
	},

	['drivinglic'] = {
		label = 'Fuhrerschein',
		description = 'Fahrerlaubnis für eingetragene Fahrzeuge',
		weight = 1,
		stack = false,
		close = true,
		client = {
			export = 'ms_core.ShowIdentityCard',
			args = 'drivinglic'
		},
	},

	['identitycard'] = {
		label = 'Ausweis',
		description = 'Eindeutiges Identifikationsmittel',
		weight = 1,
		stack = false,
		close = true,
		client = {
			export = 'ms_core.ShowIdentityCard',
			args = 'identitycard'
		},
	},

       ['debitcard'] = {
               label = 'Debitkarte',
               weight = 10,
              stack = false,
              close = true,
              client = {
                      export = 'esx_banking.useDebitCard'
              }
       },

       ['checkbook'] = {
              label = 'Scheckheft',
              weight = 50,
              stack = false,
              close = true
       },

       ['bank_check'] = {
		label = 'Scheck',
		weight = 5,
		stack = false,
		close = true,
		description = 'Ein ausgestellter Bankscheck.', -- Optional: Beschreibung hinzufügen
		client = {
			export = 'esx_banking.useCheck'
		}
	},

       ['bank_statement'] = {
              label = 'Kontoauszug',
              weight = 5,
              stack = false,
              close = true
       },

       ['hacking_device'] = {
              label = 'Hacking-Gerät',
              weight = 500,
              stack = false,
              close = true
       },

       ['cayo_peso'] = { 
              label = 'Cayo Peso', 
              weight = 1, 
              stack = true,
              close = true
       },

	['scratchcard'] = {
		label = 'Rubbellos',
		weight = 10,
		stack = false,
		close = true,
		description = nil
	},

        ['small_backpack'] = {
		label = 'Kleiner Rucksack',
		weight = 500,
		stack = false,
		close = true,
		description = 'Ein kleiner Rucksack für deine Ausrüstung.',
		client = {
			image = 'small_backpack.png',
		},
		-- Aktiviert die Container-Funktion von ox_inventory
		consume = 0,
	},

	['big_backpack'] = {
		label = 'Grosser Rucksack',
		weight = 1000,
		stack = false,
		close = true,
		description = 'Ein grosser Rucksack für zusätzlichen Stauraum.',
		client = {
			image = 'big_backpack.png',
		},
		-- Aktiviert die Container-Funktion von ox_inventory
		consume = 0,
	},

	['wallet'] = { -- Use to hold licenses
		label = 'Wallet',
		weight = 115,
		description = "If you lose this, you're gonna be sorry",
		client = {
			anim = { dict = 'missheistdockssetup1clipboard@idle_a', clip = 'idle_a', flag = 49 },
			prop = { model = 'prop_rolled_sock_02',
				pos = vec3(-0.14, -0.14, -0.08), rot = vec3(-50.0, -50.0, 0.0) },
			disable = { move = true, car = true, combat = true },
			usetime = 2500,
		}
	},

	['badge_fib'] = { -- idea: Player uses item to show badge prop
		label = 'FIB Badge',
		weight = 444,
		consume = 0,
		description = "For official use by FIB Agents only",
		client = {
			anim = { dict = 'paper_1_rcm_alt1-8', clip = 'player_one_dual-8', flag = 49 },
			prop = { model = 'prop_fibb_badge', -- need badge props repo
				pos = vec3(0.13, 0.023, -0.04), rot = vec3(-90.0, -180.0, 300.0), bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['badge_bcso'] = { -- idea: Player uses item to show badge prop
		label = 'USMS Badge',
		weight = 444,
		consume = 0,
		description = "USMS BADGE",
		client = {
			anim = { dict = 'paper_1_rcm_alt1-8', clip = 'player_one_dual-8', flag = 49 },
			prop = { model = 'prop_bcso_badge', -- need badge props repo
				pos = vec3(0.13, 0.023, -0.04), rot = vec3(-90.0, -180.0, 300.0), bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['badge_lssd'] = { -- idea: Player uses item to show badge prop
		label = 'LSSD Badge',
		weight = 50,
		consume = 0,
		description = "LSSD BADGE",
		client = {
			anim = { dict = 'paper_1_rcm_alt1-8', clip = 'player_one_dual-8', flag = 49 },
			prop = { model = 'prop_lssd_badge', -- need badge props repo
				pos = vec3(0.13, 0.023, -0.04), rot = vec3(-90.0, -180.0, 300.0), bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['badge_lspd'] = { -- idea: Player uses item to show badge prop
		label = 'LSPD Badge',
		weight = 50,
		consume = 0,
		description = "For official use by LSPD Agents only",
		client = {
			anim = { dict = 'paper_1_rcm_alt1-8', clip = 'player_one_dual-8', flag = 49 },
			prop = { model = 'prop_lspd_badge', -- need badge props repo
				pos = vec3(0.13, 0.023, -0.04), rot = vec3(-90.0, -180.0, 300.0), bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['mbaticket_lux'] = {
		label = 'MBA Ticket: Luxury',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "VIP lounge with a kitchen and bar",
	},

	['mbaticket_dlx'] = {
		label = 'MBA Ticket: Delux',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "Sit in the upper area for a better view",
	},

	['mbaticket_std'] = {
		label = 'MBA Ticket: Standard',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "Standard seating close to the arena",

	},

	['businesscard'] = {
		label = 'businesscard',
		weight = 10,
		stack = true,
		close = true,
		client = {
			export = 'ejj_businesscard.businesscard'
		},
	},

	['book'] = {
		label = 'Book',
		weight = 200,
		stack = false,
		close = true,
		consume = 0,
		description = 'A readable book. Metadata uses bookUid (UUID) linked to qs_books.unique_id.',
		server = {
			export = 'qs-book-creator.useBook',
		},
	},

	['paper_blank'] = {
		label = 'Blank Sheet',
		weight = 10,
		stack = false,
		close = true,
		client = {
			image = 'nui://b2b_documents/web/images/paper.png',
			export = 'b2b_documents.usePaper'
		}
	},

	['document'] = {
		label = 'Document',
		weight = 10,
		stack = false,
		close = true,
		client = {
			image = 'nui://b2b_documents/web/images/document.png',
			export = 'b2b_documents.usePaper'
		}
	},


	-- ======================================================================
	-- Geld, Chips & Finanzielles (22)
	-- ======================================================================

	['black_money'] = {
		label = 'Schwarzgeld',
		weight = 0,
		stack = true,
		close = true
	},

	['money'] = {
		label = 'Money',
	},

	['casino_goldchip'] = {
		label = 'Chip',
	},

	['matris_coin'] = {
		label = 'MatrisV Light Coin',
	},

	['um_money'] = {
		label = 'Money',
		stack = true,
		close = true,
		description = 'Unmarkierter Schein'
	},

	['casino_chips'] = {
		label = 'Casino Chips',
		weight = 0,
		stack = true,
		close = true,
		description = 'Wie Echtgeld, nur aus Plastik'
	},

	['bag_blackmoney'] = {
		label = 'MBA Ticket: Luxury',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "VIP lounge with a kitchen and bar",
	},

	['drill_thermal'] = {
		label = 'MBA Ticket: Delux',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "Sit in the upper area for a better view",
	},

	['hack_tablet'] = {
		label = 'MBA Ticket: Standard',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "Standard seating close to the arena",
	},

	['scard_fleeca'] = {
		label = 'MBA Ticket: Luxury',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "VIP lounge with a kitchen and bar",
	},

	['cig_69brand'] = {
		label = 'MBA Ticket: Delux',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "Sit in the upper area for a better view",
	},

	['cig_debonaire'] = {
		label = 'MBA Ticket: Standard',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "Standard seating close to the arena",
	},

	['one_cent'] = {
		label = 'one Cent',
	},

	['five_cent'] = {
		label = 'five cent',
	},

	['ten_cent'] = {
		label = 'ten cent',
	},

	['twentyfive_cent'] = {
		label = 'twentyfive cent',
	},

	['fifty_cent'] = {
		label = 'fifty cent',
	},

	['1_dollar'] = {
		label = 'one Dollar',
	},

	['share'] = {
		label = 'Matris Family`s gun store Aktie',
	},

	['share2'] = {
		label = 'Matris Family`s Club Aktie',
	},

	['share3'] = {
		label = 'Murphy`s Motorsports Aktie',
	},

	['share4'] = {
		label = 'DOJ Aktie',
	},


	-- ======================================================================
	-- Juwelen, Edelmetalle & Wertgegenstände (38)
	-- ======================================================================

	['jewels'] = {
		label = 'Juwelen',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['silver_ore'] = {
		label = 'Silbererz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['gold_ore'] = {
		label = 'Golderz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['platin_ore'] = {
		label = 'Platinerz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['ruby_ore'] = {
		label = 'Rubinerz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['emerald_ore'] = {
		label = 'Smaragderz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['diamond_ore'] = {
		label = 'Diamanterz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['silver'] = {
		label = 'Silber',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['gold'] = {
		label = 'Gold',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['platin'] = {
		label = 'Platin',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['ruby'] = {
		label = 'Rubin',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['emerald'] = {
		label = 'Smaragd',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['diamond'] = {
		label = 'Diamant',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['schatzkarte'] = {
		label = 'Schatzkarte',
		weight = 5,
		stack = true,
		close = true,
		description = nil
	},

	['goldcoin'] = {
		label = 'Goldmünze',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['diamondring'] = {
		label = 'Diamantring',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['silverring'] = {
		label = 'Silberring',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['rubyring'] = {
		label = 'Rubinring',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['emeraldring'] = {
		label = 'Smaragdring',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['crowexgold1'] = {
		label = 'Crowlex Day Gold',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['crowexgold2'] = {
		label = 'Crowlex Sub Gold',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['crowexsilver1'] = {
		label = 'Crowlex Day Silber',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['crowexsilver2'] = {
		label = 'Crowlex Sub Silber',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['goldkette'] = {
		label = 'Goldkette',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['goldarmkette'] = {
		label = 'Goldarmband',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['emeraldbrosche'] = {
		label = 'Smaragdbrosche',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['piratensilver'] = {
		label = 'Piratensilber',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['piratengold'] = {
		label = 'Piratengold',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['gold_cards'] = {
		label = 'Goldcard',
		weight = 500,
		stack = false,
		description = "1000000 $",
	},

	['goldfish'] = {
		label = 'Goldfish',
		weight = 500,
		stack = true,
		close = true,
		description = 'its a goldfish'
	},

	['gold_nugget'] = {
		label = 'Goldnugget',
		weight = 10,
		stack = true,
		close = true,
		description = 'Fünf Nuggets ergeben einen Goldbarren.'
	},

	['gold_bar'] = {
		label = 'Goldbarren',
		weight = 1000,
		stack = true,
		close = true
	},

	['bottle_cap'] = {
		label = 'Kronkorken',
		weight = 5,
		stack = true,
		close = true
	},

	['old_coin'] = {
		label = 'Alte Münze',
		weight = 20,
		stack = true,
		close = true
	},

	['gold_watch'] = {
		label = 'Goldene Uhr',
		weight = 150,
		stack = true,
		close = true
	},

	['ancient_relic'] = {
		label = 'Antikes Artefakt',
		weight = 500,
		stack = true,
		close = true
	},

	['colombiangold_seeds'] = {  -- ---------------------- Samen
		label = 'Colombian Gold Samen',
		weight = 2,
		stack = true,
		close = true,
		description = 'Colombian Gold Samen.'
	},

	['supersilver_seeds'] = { -- ---------------------- Samen
		label = 'Super Silver Samen',
		weight = 2,
		stack = true,
		close = true,
		description = nil
	},


	-- ======================================================================
	-- Rohstoffe, Erze & Baumaterial (37)
	-- ======================================================================

	['cotton'] = {
		label = 'Baumwolle',
		weight = 1,
		stack = true,
		close = true,
		description = 'Pflue die Baumwolle so wie damals'
	},

	['essence'] = {
		label = 'Gas',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['fabric'] = {
		label = 'Polyester',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['oil'] = {
		label = 'Rohöl',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['motoroil'] = {
		label = 'Motoröl',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['plastic'] = {
		label = 'Kunststoff',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['wool'] = {
		label = 'Wolle',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['jail_elektroschrott'] = {
		label = 'Elektroschrott',
		weight = 10,
		stack = false,
		close = true,
		degrade = 180,
		description = 'Die Einzelteile könnten nützlich sein'
	},

	['stone'] = {
		label = 'Stein',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['iron_ore'] = {
		label = 'Eisenerz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['copper_ore'] = {
		label = 'Kupfererz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['aluminium_ore'] = {
		label = 'Aluminiumerz',
		weight = 400,
		stack = true,
		close = true,
		description = nil
	},

	['iron'] = {
		label = 'Eisen',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['copper'] = {
		label = 'Kupfer',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['aluminium'] = {
		label = 'Aluminium',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['candycorn'] = {
		label = 'Gummi Maiskolben',
		degrade = 120,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		weight = 100,
		stack = true,
		description = 'Special Halloween 2024',
	},

	['candygumworm'] = {
		label = 'Gummiwürmer',
		degrade = 120,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		weight = 100,
		stack = true,
		description = 'Special Halloween 2024',
	},

	['candypumpkins'] = {
		label = 'Gummikürbisse',
		degrade = 120,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		weight = 100,
		stack = true,
		description = 'Special Halloween 2024',
	},

	['scrap'] = {
		label = 'Schrott',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['rubber'] = {
		label = 'Gummi',
		weight = 5,
		stack = true,
		close = true,
		description = nil
	},

	['tech_parts'] = {
		label = 'Elektronik',
		weight = 5,
		stack = true,
		close = true,
		description = nil
	},

	['kerosene'] = {
		label = 'Kerosin',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['gasoline'] = {
		label = 'Gasoline',
		weight = 500,
		stack = true,
	},

	['fabric_pot'] = {
		label = 'Fabric pot',
		weight = 1,
		stack = true,
		close = true,
	},

	['machine_oil'] = {
		label = 'Machine oil',
		weight = 1,
		stack = true,
		close = true,
	},

	['plastic_wrap'] = {
		label = 'Plastic wrap',
		weight = 1,
		stack = true,
		close = true,
	},

	['stone_patch_pack'] = {
		label = 'Stone Patch Pack',
		weight = 100,
		stack = true,
		close = true,
		description = 'A sealed pack of Stone Patch Gummies'
	},

	['stone_patch_gummies'] = {
		label = 'Stone Patch Gummies',
		weight = 20,
		stack = true,
		close = true,
		description = 'A THC-infused gummy'
	},

	['spare_tire'] = {
		label = 'Ersatzreifen',
		weight = 800,
		stack = true,
		close = true,
		description = 'Wird beim Reifenwechsel verbraucht.'
	},

	['raw_ore'] = {
		label = 'Roherz',
		weight = 150,
		stack = true,
		close = true,
		description = 'Muss am Fluss gewaschen werden.'
	},

	['clean_ore'] = {
		label = 'Gewaschenes Erz',
		weight = 120,
		stack = true,
		close = true,
		description = 'Kann im Schmelzofen zu Eisenbarren verarbeitet werden.'
	},

	['iron_bar'] = {
		label = 'Eisenbarren',
		weight = 2000,
		stack = true,
		close = true
	},

	['raw_cotton'] = {
		label = 'Rohbaumwolle',
		weight = 300,
		stack = true,
		close = true,
		description = 'Am Webstuhl zu Stoffballen verarbeiten.'
	},

	['fabric_roll'] = {
		label = 'Stoffballen',
		weight = 1500,
		stack = true,
		close = true,
		description = 'An der Schneiderbank zu Kleidung nähen.'
	},

	['rusty_ring'] = {
		label = 'Rostiger Ring',
		weight = 20,
		stack = true,
		close = true
	},

	['salvaged_cargo'] = {
		label = 'Bergungsgut',
		weight = 5000,
		stack = true,
		close = true,
		description = 'Beim Hafen-Händler verkaufen.'
	},

	['haargummi'] = {
    label = 'Haargummi',
    weight = 50,
    stack = true,
    close = true,
    description = 'Praktisch, um die Haare unter einer Maske zu verstecken.',
    client = {
        image = 'haargummi.png',
    }
},


	-- ======================================================================
	-- Jagd, Angeln & Tierprodukte (75)
	-- ======================================================================

	['bear_pelt_1'] = {
		label = 'Bär Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['bear_pelt_2'] = {
		label = 'Bär Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['bear_pelt_3'] = {
		label = 'Bär Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['donkey_pelt_1'] = {
		label = 'Esel Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['donkey_pelt_2'] = {
		label = 'Esel Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['donkey_pelt_3'] = {
		label = 'Esel Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['skunk_pelt_1'] = {
		label = 'Stinktier Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['skunk_pelt_2'] = {
		label = 'Stinktier Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['skunk_pelt_3'] = {
		label = 'Stinktier Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['boar_pelt_1'] = {
		label = 'Wildschwein Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['boar_pelt_2'] = {
		label = 'Wildschwein Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['boar_pelt_3'] = {
		label = 'Wildschwein Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['pig_pelt_1'] = {
		label = 'Schwein Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['pig_pelt_2'] = {
		label = 'Schwein Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['pig_pelt_3'] = {
		label = 'Schwein Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['deer_pelt_1'] = {
		label = 'Reh Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['deer_pelt_2'] = {
		label = 'Reh Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['deer_pelt_3'] = {
		label = 'Reh Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['coyote_pelt_1'] = {
		label = 'Kojote Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['coyote_pelt_2'] = {
		label = 'Kojote Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['coyote_pelt_3'] = {
		label = 'Kojote Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['lion_pelt_1'] = {
		label = 'Löwe Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['lion_pelt_2'] = {
		label = 'Löwe Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['lion_pelt_3'] = {
		label = 'Löwe Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['rabbit_pelt_1'] = {
		label = 'Hase Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['rabbit_pelt_2'] = {
		label = 'Hase Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['rabbit_pelt_3'] = {
		label = 'Hase Pelz',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['cormoran_pelt_1'] = {
		label = 'Kormoran',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['cormoran_pelt_2'] = {
		label = 'Kormoran',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['cormoran_pelt_3'] = {
		label = 'Kormoran',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['chickenhawk_pelt_1'] = {
		label = 'Falke',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Low'
	},

	['chickenhawk_pelt_2'] = {
		label = 'Falke',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: Med'
	},

	['chickenhawk_pelt_3'] = {
		label = 'Falke',
		weight = 500,
		stack = true,
		close = true,
		description = 'Qualität: High'
	},

	['deer_horn'] = {
		label = 'Geweih',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['meat'] = {
		label = 'Wildfleisch',
		weight = 300,
		stack = true,
		close = true,
		description = nil
	},

	['huntingbait'] = {
		label = 'Tierköder',
		weight = 200,
		stack = true,
		close = true,
		description = 'Kann im Wald ausgelegt werden',
		client = {
			export = 'paleto_hunting.bait',
		},
	},

	['turtlebait'] = {
		label = 'Schildkröten Köder',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['fishbait'] = {
		label = 'Fisch Köder',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['fishingrod'] = {
		label = 'Angel',
		weight = 500,
		stack = false,
		close = true,
		description = nil
	},

	['turtle'] = {
		label = 'Turtle',
		weight = 2000,
		stack = true,
		close = true,
		description = 'its a turtle'
	},

	['shark'] = {
		label = 'Shark',
		weight = 3000,
		stack = true,
		close = true,
		description = 'its a shark'
	},

	['shark_cooked'] = {
		label = 'Gekochter Hai',
		weight = 500,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['rainbowtrout'] = {
		label = 'Regenbogenforelle',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['rainbowtrout_cooked'] = {
		label = 'Gekochte Regenbogenforelle',
		weight = 50,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['largemouthbass'] = {
		label = 'Forellenbarsch',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['largemouthbass_cooked'] = {
		label = 'Gekochter Forellenbarsch',
		weight = 50,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['crappie'] = {
		label = 'Crappie',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['crappie_cooked'] = {
		label = 'Gekochter Crappie',
		weight = 50,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['catfish'] = {
		label = 'Wels',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['catfish_cooked'] = {
		label = 'Gekochter Wels',
		weight = 50,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['lobster'] = {
		label = 'Hummer',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['lobster_cooked'] = {
		label = 'Gekochter Hummer',
		weight = 50,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['pufferfish'] = {
		label = 'Kugelfische',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['pufferfish_cooked'] = {
		label = 'Gekochter Kugelfisch',
		weight = 50,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['tuna'] = {
		label = 'Thunfisch',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['tuna_cooked'] = {
		label = 'Gekochter Thunfisch',
		weight = 50,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['salmon'] = {
		label = 'Lachs',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['salmon_cooked'] = {
		label = 'Gekochter Lachs',
		weight = 50,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['lachssemmel'] = {
		label = 'Lachsbrötchen',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['thunfischsemmel'] = {
		label = 'Thunfischbrötchen',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 500000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['shrimp'] = {
		label = 'Shrimp',
		weight = 25,
		stack = true,
		close = true,
	},

	['shrimp_cooked'] = {
		label = 'Gekochter Shrimp',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 500000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pizzatuna'] = {
		label = 'Pizza Thunfisch',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 800000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['box_pizza_dmt'] = { -- idea: Player uses item to show badge prop
		label = 'Box of Double Meat Pizza',
		weight = 3500,
		--consume = 0,
		description = "A box of cheesy goodness, my guy",
		client = {
			anim = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },
			prop = { model = 'bzzz_pizzahut_box_a', -- need badge props repo
				pos = vec3(0.010, -0.100, -0.159),
				rot = vec3(20.000, 0.000, 0.000),
				bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['pizza_dmt'] = { -- A simple sandwich for a simple day
		label = 'Double Meat Pizza',
		weight = 350,
		stack = true,
		close = true,
		description = "When one meat isn't enough and 3 is weird",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'knjgh_pizzaslice1',
				pos = vec3(0.0500, -0.0300, -0.0700),
				rot = vec3(300.0, -10.0, 160.0),
				bone = 60309 },
			usetime = 7500,
		},
	},

	['shark_blue'] = {
		label = 'Sharkcard Blue',
		weight = 500,
		stack = false,
		description = "250,000 $",
	},

	['shark_grey'] = {
		label = 'Sharkcard Grey',
		weight = 500,
		stack = false,
		description = "400000 $",
	},

	['shark_yellow'] = {
		label = 'Sharkcard Yellow',
		weight = 500,
		stack = false,
		description = "800000 $",
	},

	['shark_red'] = {
		label = 'Sharkcard Red',
		weight = 500,
		stack = false,
		description = "600000 $",
	},

	['premium_fishing_rod'] = {
		label = 'Premium Fishing Rod',
		weight = 1000,
		stack = false,
		close = true,
		description = 'a premium fishing rod'
	},

	['clownfish'] = {
		label = 'Clownfish',
		weight = 300,
		stack = true,
		close = true,
		description = 'its a clownfish'
	},

	['fishing_rod'] = {
		label = 'Fishing Rod',
		weight = 1000,
		stack = false,
		close = true,
		description = 'a fishing rod'
	},

	['boat_anchor'] = {
		label = 'Boat Anchor',
		weight = 2000,
		stack = false,
		close = true,
		description = 'an anchor for your boat'
	},

	['basic_rod'] = {
		label = 'Fishing rod',
		stack = false,
		weight = 250
	},

	['dog_treat'] = {
		label = 'Hundeleckerli',
		weight = 50,
		stack = true,
		close = true,
		description = 'Beruhigt aggressive Wachhunde.'
	},


	-- ======================================================================
	-- Lebensmittel & Zutaten (158)
	-- ======================================================================

	['dragonfruit_seed'] = {
		label = 'Drachenfrucht Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['dragonfruit'] = {
		label = 'Drachenfrucht',
		weight = 100,
		client = {
			status = { hunger = 100000 },
			anim = 'eating',
			usetime = 2500,
		},
		stack = true,
		close = true,
		description = nil
	},

	['mushroom'] = {
		label = 'Pilz',
		weight = 10,
		--[[client = {
		status = { hunger = 100000 },
		anim = 'eating',
		usetime = 2500,
		},]]
		stack = true,
		close = true,
		description = nil
	},

	['mushroom_seed'] = {
		label = 'Pilz Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['erdbeere'] = {
		label = 'Erdbeere',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['lime'] = {
		label = 'Limette',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['erdbeere_seed'] = {
		label = 'Erdbeer Samen',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['orange'] = {
		label = 'Orange',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['tomato'] = {
		label = 'Tomate',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['tomatenpassiert'] = {
		label = 'Passierte Tomaten',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['alive_chicken'] = {
		label = 'Lebendes Huhn',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['raw_chicken'] = {
		label = 'Rohes Hühnerfleisch',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['cooked_chicken'] = {
		label = 'Gebratenes Huhn',
		weight = 50,
		stack = true,
		close = true,
		description = 'Besonders Nahrhaft'
	},

	['packaged_chicken'] = {
		label = 'Verpacktes Huhn',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['cow'] = {
		label = 'Tote Kuh',
		weight = 1000,
		stack = true,
		close = true,
		description = nil
	},

	['raw_beef'] = {
		label = 'Rohes Rindfleisch',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['packaged_beef'] = {
		label = 'Verpacktes Rind',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['packaged_groundbeef'] = {
		label = 'Verpacktes Rinderhack',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['ham'] = {
		label = 'Schinken',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['salami'] = {
		label = 'Salami',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['cheese'] = {
		label = 'Käse',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['hdbun'] = {
		label = 'Hot Dog Bun',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['ketchup'] = {
		label = 'Ketchup',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['senf'] = {
		label = 'Senf',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['wurst'] = {
		label = 'Wurst',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['gurken'] = {
		label = 'Gewürzgurken',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['salatherz'] = {
		label = 'Salatherzen',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['hackfleisch'] = {
		label = 'Hackfleisch',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['bun'] = {
		label = 'Buns',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['zwiebel'] = {
		label = 'Zwiebel',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['ei'] = {
		label = 'Ei',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['semmelbroesel'] = {
		label = 'Semmelbrösel',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['raps'] = {
		label = 'Rapsöl',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['fladenbrot'] = {
		label = 'Fladenbrot',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['toastbrot'] = {
		label = 'Toastbrot',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['nudeln'] = {
		label = 'Nudeln',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['semmel'] = {
		label = 'Semmel',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['reis'] = {
		label = 'Reis',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['eis'] = {
		label = 'Eis',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['zuckerrohr'] = {
		label = 'Zuckerrohr',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['potato'] = {
		label = 'Kartoffel',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['zucker'] = {
		label = 'Zucker',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['salz'] = {
		label = 'Salz',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['vanille'] = {
		label = 'Vanille',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['hefe'] = {
		label = 'Hefe',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['weintrauben'] = {
		label = 'Weintrauben',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['pumpkin'] = {
		label = 'Kürbis',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

	['weintraubenhell'] = {
		label = 'Weintrauben Hell',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['weintraubendunkel'] = {
		label = 'Weintrauben Dunkel',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['weizen'] = {
		label = 'Weizen',
		weight = 10,
		stack = true,
		close = true,
		description = nil
	},

	['weizenmehl'] = {
		label = 'Weizenmehl',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['mais'] = {
		label = 'Mais',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['maismehl'] = {
		label = 'Maismehl',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['pearlsfish'] = {
		label = 'Pearls Plüsch',
		weight = 50,
		stack = true,
		close = true,
		description = 'Pearls Plüsch zum knuddeln',
		client = {
			export = 'ms_core.pearlsfish',
		}
	},

	['fishandchips'] = {
		label = 'Fish And Chips',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 500000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['dinofishsticks'] = {
		label = 'Dino Fischstäbchen',
		weight = 100,
		degrade = 2880,
		client = {
			status = { hunger = 500000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['backfischsemmel'] = {
		label = 'Backfischbrötchen',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 800000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['seafood'] = {
		label = 'Seafood Teller',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 1000000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['sushiteller'] = {
		label = 'Sushi Teller',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 1000000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['rexplusch'] = {
		label = 'Rex Plüsch',
		weight = 50,
		stack = true,
		close = true,
		description = 'Rex Diner Plüsch zum knuddeln',
		client = {
			export = 'rlo_core.rexplusch',
		}
	},

	['waffel'] = {
		label = 'Waffel',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'waffel',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['schokowaffel'] = {
		label = 'Schokowaffel',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'waffel',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['rexburger'] = {
		label = 'Rex Burger',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['rexdonut'] = {
		label = 'Rex Donut',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['rexhotdog'] = {
		label = 'Rex Hotdog',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'hotdog',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pancake'] = {
		label = 'Rex Pancake',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['zwiebelringe'] = {
		label = 'Rex Zwiebelringe',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['rexsteak'] = {
		label = 'Rex Steak',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['bruschetta'] = {
		label = 'Bruschetta',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pizzasalami'] = {
		label = 'Pizza Salami',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pizzaschinken'] = {
		label = 'Pizza Schinken',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pizzahawaii'] = {
		label = 'Pizza Hawaii',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 800000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pizzamargherita'] = {
		label = 'Pizza Margherita',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 330000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pizzamarinara'] = {
		label = 'Pizza Marinara',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 250000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pizzaspeciale'] = {
		label = 'Pizza Speciale',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 1000000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['doner'] = {
		label = 'Döner',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 350000 },
			anim = 'eating',
			prop = 'doner',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['pide'] = {
		label = 'Pide',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'pizza',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['durum'] = {
		label = 'Dürüm',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 350000 },
			anim = 'eating',
			prop = 'doner',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['salat'] = {
		label = 'Gartensalat',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 300000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['hamburger'] = {
		label = 'Hamburger',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['cheeseburger'] = {
		label = 'Cheeseburger',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 700000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['chickenburger'] = {
		label = 'Chickenburger',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 700000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['bigburger'] = {
		label = 'Big Burger',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 1000000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['chickennuggets'] = {
		label = '9er Nuggets',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 660000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['schnitzel'] = {
		label = 'Schnitzel',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 300000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['pommes'] = {
		label = 'Pommes',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'pommes',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['hotdog'] = { -- A test hamburger that you can eat
		label = 'Hotdog',
		weight = 350,
		stack = true,
		close = true,
		description = "Not made with real dogs or meat",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_cs_hotdog_01',
				pos = vec3(0.06, -0.01, -0.03), rot = vec3(60.0, -90.0, 0.0) },
			usetime = 7500,
		},
	},

	['sushi'] = {
		label = 'Sushi',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 300000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['steak'] = {
		label = 'Steak',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 300000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['grillhaenchen'] = {
		label = 'Grillhähnchen',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 300000 },
			anim = 'eating',
			prop = 'nuggets',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['schinkensemmel'] = {
		label = 'Schinkensemmel',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['salamisemmel'] = {
		label = 'Salamisemmel',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['cupcake'] = {
		label = 'Muffin',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['pasta'] = {
		label = 'Pasta',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 600000 },
			anim = 'eating',
			prop = 'pommes',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['donut'] = {
		label = 'Donut',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunde'
	},

	['xmaswaffel'] = {
		label = 'Waffel',
		weight = 250,
		degrade = 60,
		client = {
			status = { hunger = 15000 },
			anim = 'eating',
			prop = 'waffel',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 1 Stunde'
	},

	['sportlunch'] = {
		label = 'Proteinriegel',
		weight = 250,
		degrade = 60,
		client = {
			status = { hunger = 35000 },
			anim = 'eating',
			prop = 'choco',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 1 Stunde'
	},

	['bread'] = {
		label = 'Brot',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'waffel',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['brezel'] = {
		label = 'Brezel',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'waffel',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 1 Stunde'
	},

	['chocolate'] = {
		label = 'Chocolate',
		weight = 75,
		stack = true,
		close = true,
		description = 'Rich chocolate for flavoring coffee',
		client = {
			image = 'chocolate.png',
		}
	},

	['sandwich'] = { -- A simple sandwich for a simple day
		label = 'Sandwich',
		weight = 350,
		stack = true,
		close = true,
		description = "A simple sandwich for a simple day",
		client = {
			status = { hunger = 200000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_sandwich_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['chips'] = {
		label = 'Chips',
		weight = 150,
		degrade = 120,
		client = {
			status = { hunger = 15000 },
			anim = 'eating',
			prop = 'chips',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 1 Stunde'
	},

	['croissant'] = {
		label = 'Croissant',
		weight = 150,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'bread',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['cookies'] = {
		label = 'Keks',
		weight = 150,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'bread',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['churro'] = {
		label = 'Churro',
		weight = 150,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['tiramisu'] = {
		label = 'Tiramisu',
		weight = 250,
		degrade = 1440,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['schokotor'] = {
		label = 'Schokoladentorte',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 400000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['sahnetor'] = {
		label = 'Sahnetorte',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 350000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['erdbeertor'] = {
		label = 'Erdbeertorte',
		weight = 250,
		degrade = 2880,
		client = {
			status = { hunger = 400000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['apfel'] = {
		label = 'Apfel',
		weight = 50,
		stack = true,
		close = true,
		description = 'Apfel'
	},

	['ananas'] = {
		label = 'Ananas',
		weight = 50,
		stack = true,
		close = true,
		description = 'Ananas'
	},

	['pfirsich'] = {
		label = 'Pfirsich',
		weight = 50,
		stack = true,
		close = true,
		description = 'Pfirsich'
	},

	['avocado'] = {
		label = 'Avocado',
		weight = 50,
		stack = true,
		close = true,
		description = 'Avocado'
	},

	['banane'] = {
		label = 'Banane',
		weight = 50,
		stack = true,
		close = true,
		description = 'Banane'
	},

	['melone'] = {
		label = 'Melone',
		weight = 50,
		stack = true,
		close = true,
		description = 'Melone'
	},

	['mango'] = {
		label = 'Mango',
		weight = 50,
		stack = true,
		close = true,
		description = 'Mango'
	},

	['kirschen'] = {
		label = 'Kirschen',
		weight = 50,
		stack = true,
		close = true,
		description = 'Kirschen'
	},

	['caramel'] = {
		label = 'Caramel',
		weight = 50,
		stack = true,
		close = true,
		description = 'Sweet caramel syrup for coffee',
		client = {
			image = 'caramel.png',
		}
	},

	['ice'] = {
		label = 'Ice',
		weight = 25,
		stack = true,
		close = true,
		description = 'Ice cubes for cold coffee drinks',
		client = {
			image = 'ice.png',
		}
	},

	['sugar'] = {
		label = 'Sugar',
		weight = 25,
		stack = true,
		close = true,
		description = 'Sugar for sweetening coffee',
		client = {
			image = 'sugar.png',
		}
	},

	['cream'] = {
		label = 'Cream',
		weight = 100,
		stack = true,
		close = true,
		description = 'Heavy cream for rich coffee drinks',
		client = {
			image = 'cream.png',
		}
	},

	['protein_shake'] = {
		label = 'Protein Shake',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 350000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['mushrooms'] = {
		label = 'Mushrooms',
		weight = 1,
		stack = true,
	},

	['chocolate_chips'] = {
		label = 'Chocolate chips',
		weight = 30,
		stack = true,
	},

	['box_pizza_chs'] = { -- idea: Player uses item to show badge prop
		label = 'Box of Cheese Pizza',
		weight = 3500,
		--consume = 0,
		description = "A box of cheesy goodness, my guy",
		client = {
			anim = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },
			prop = { model = 'bzzz_pizzahut_box_a', -- need badge props repo
				pos = vec3(0.010, -0.100, -0.159),
				rot = vec3(20.000, 0.000, 0.000),
				bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['box_pizza_pep'] = { -- idea: Player uses item to show badge prop
		label = 'Box of Pepperoni Pizza',
		weight = 3500,
		--consume = 0,
		description = "A box of cheesy goodness, my guy",
		client = {
			anim = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },
			prop = { model = 'bzzz_pizzahut_box_a', -- need badge props repo
				pos = vec3(0.010, -0.100, -0.159),
				rot = vec3(20.000, 0.000, 0.000),
				bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['box_pizza_msh'] = { -- idea: Player uses item to show badge prop
		label = 'Box of Mushroom Pizza',
		weight = 3500,
		--consume = 0,
		description = "A box of cheesy goodness, my guy",
		client = {
			anim = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },
			prop = { model = 'bzzz_pizzahut_box_a', -- need badge props repo
				pos = vec3(0.010, -0.100, -0.159),
				rot = vec3(20.000, 0.000, 0.000),
				bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['box_pizza_mgt'] = { -- idea: Player uses item to show badge prop
		label = 'Box of Margherita Pizza',
		weight = 3500,
		--consume = 0,
		description = "A box of cheesy goodness, my guy",
		client = {
			anim = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },
			prop = { model = 'bzzz_pizzahut_box_a', -- need badge props repo
				pos = vec3(0.010, -0.100, -0.159),
				rot = vec3(20.000, 0.000, 0.000),
				bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['burger'] = { -- A test hamburger that you can eat
		label = 'Hamburger',
		weight = 350,
		stack = true,
		close = true,
		description = "A test hamburger that you can eat",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_cs_burger_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['burger_chs'] = { -- A test hamburger that you can eat
		label = 'Cheese Burger',
		weight = 350,
		stack = true,
		close = true,
		description = "A test hamburger that you can eat, with cheese",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_cs_burger_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['burger_chsbcn'] = { -- A test hamburger that you can eat
		label = 'Bacon Cheese Burger',
		weight = 350,
		stack = true,
		close = true,
		description = "A test hamburger that you can eat, with cheese & bacon",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_cs_burger_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['noodles'] = { -- Fuck those baked shits are good af
		label = 'Thai Noodles',
		weight = 350,
		stack = true,
		close = true,
		description = "????????????",
		client = {
			status = { hunger = 230000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_ret_fh_noodle',
				pos = vec3(-0.03, 0.01, 0.05),
				rot = vec3(0.0, 0.0, -40.0) },
			usetime = 7500,
		},
	},

	['fr_fries'] = { -- A test hamburger that you can eat
		label = 'French Fries',
		weight = 350,
		stack = true,
		close = true,
		description = "Rib flavored chips, made with real wood chips",
		client = {
			status = { hunger = 180000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_food_chips',
				pos = vec3(-0.01, 0.0, -0.02), rot = vec3(0.0, 0.0, -45.0) },
			usetime = 5000,
		},
	},

	['pizza_pep'] = { -- A simple sandwich for a simple day
		label = 'Peperoni Pizza',
		weight = 350,
		stack = true,
		close = true,
		description = "Who put cheese on my pepperoni",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'knjgh_pizzaslice5',
				pos = vec3(0.0500, -0.0300, -0.0700),
				rot = vec3(300.0, -10.0, 160.0),
				bone = 60309 },
			usetime = 7500,
		},
	},

	['pizza_chs'] = { -- A simple sandwich for a simple day
		label = 'Cheese Pizza',
		weight = 350,
		stack = true,
		close = true,
		description = "Is it enough cheese? No",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'knjgh_pizzaslice4',
				pos = vec3(0.0500, -0.0300, -0.0700),
				rot = vec3(300.0, -10.0, 160.0),
				bone = 60309 },
			usetime = 7500,
		},
	},

	['pizza_msh'] = { -- A simple sandwich for a simple day
		label = 'Mushroom Pizza',
		weight = 350,
		stack = true,
		close = true,
		description = "Fungi on my pizza? Who thought of this?",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'knjgh_pizzaslice3',
				pos = vec3(0.0500, -0.0300, -0.0700),
				rot = vec3(300.0, -10.0, 160.0),
				bone = 60309 },
			usetime = 7500,
		},
	},

	['pizza_mgt'] = { -- A simple sandwich for a simple day
		label = 'Margherita Pizza',
		weight = 350,
		stack = true,
		close = true,
		description = "I know, I thought it was alcohol pizza too",
		client = {
			status = { hunger = 330000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'knjgh_pizzaslice2',
				pos = vec3(0.0500, -0.0300, -0.0700),
				rot = vec3(300.0, -10.0, 160.0),
				bone = 60309 },
			usetime = 7500,
		},
	},

	['phatc_rib'] = { -- A skeletons favorite snack
		label = 'Phat Chips: Ribs',
		weight = 350,
		stack = true,
		close = true,
		description = "Rib flavored chips, made with real wood chips",
		client = {
			status = { hunger = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_food_chips01b',
				pos = vec3(0.0, 0.08, 0.05), rot = vec3(90.0, 0.0, -45.0) },
			usetime = 5000,
		},
	},

	['phatc_bch'] = { -- Biggie Cheese
		label = 'Phat Chips: Big Cheese',
		weight = 350,
		stack = true,
		close = true,
		description = "Cheese flavored chips, made with real rats",
		client = {
			status = { hunger = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_food_chips01a',
				pos = vec3(0.0, 0.08, 0.05), rot = vec3(90.0, 0.0, -45.0) },
			usetime = 5000,
		},
	},

	['apple'] = { -- Apple good
		label = 'Apple',
		weight = 350,
		stack = true,
		close = true,
		description = "Yes, from the trees comes deez apples",
		client = {
			status = { hunger = 90000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'sf_prop_sf_apple_01a',
				pos = vec3(0.03, -0.02, -0.03), rot = vec3(300.0, 340.0, 170.0) },
			usetime = 3000,
		},
	},

	['banana'] = { -- banana good
		label = 'Banana',
		weight = 350,
		stack = true,
		close = true,
		description = "b a n a n a n a n a n a",
		client = {
			status = { hunger = 90000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'v_res_tre_banana',
				pos = vec3(0.05, -0.02, 0.01), rot = vec3(270.0, 90.0, 0.0) },
			usetime = 3000,
		},
	},

	['donut_chc'] = { -- Fuck those baked shits are good af
		label = 'Chocolate Donut',
		weight = 350,
		stack = true,
		close = true,
		description = "Mmmmm, refrence",
		client = {
			status = { hunger = 150000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_foodpack_donut002',
				bone = 18905,
				pos = vec3(0.13, 0.050, 0.020),
				rot = vec3(-50.0, 100.0, 270.0) },
			usetime = 7500,
		},
	},

	['donut_sby'] = { -- Fuck those baked shits are good af
		label = 'Strawberry Donut',
		weight = 350,
		stack = true,
		close = true,
		description = "Mmmmm, refrence",
		client = {
			status = { hunger = 150000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_foodpack_donut001',
				bone = 18905,
				pos = vec3(0.13, 0.050, 0.020),
				rot = vec3(-50.0, 100.0, 270.0) },
			usetime = 7500,
		},
	},

	['smore'] = { -- Fuck those baked shits are good af
		label = 'Smore',
		weight = 350,
		stack = true,
		close = true,
		description = "Mmmmm, refrence",
		client = {
			status = { hunger = 90000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_food_dessert_a',
				bone = 18905,
				pos = vec3(0.15, 0.03, 0.03),
				rot = vec3(-42.0, -36.0, 0.0) },
			usetime = 7500,
		},
	},

	['icecream_chr'] = { -- brain cold go brrrrr
		label = 'Cherry Ice Cream',
		weight = 350,
		stack = true,
		close = true,
		description = "Why yes, your brain is freezing",
		client = {
			status = { hunger = 50000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_icecream_cherry',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},

	['icecream_chc'] = { -- brain cold go brrrrr
		label = 'Chocolate Ice Cream',
		weight = 350,
		stack = true,
		close = true,
		description = "Why yes, your brain is freezing",
		client = {
			status = { hunger = 50000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_icecream_chocolate',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},

	['icecream_lmn'] = { -- brain cold go brrrrr
		label = 'Lemon Ice Cream',
		weight = 350,
		stack = true,
		close = true,
		description = "Why yes, your brain is freezing",
		client = {
			status = { hunger = 50000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_icecream_lemon',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},

	['icecream_pso'] = { -- brain cold go brrrrr
		label = 'Pistachio Ice Cream',
		weight = 350,
		stack = true,
		close = true,
		description = "Why yes, your brain is freezing",
		client = {
			status = { hunger = 50000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_icecream_pistachio',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},

	['icecream_rpy'] = { -- brain cold go brrrrr
		label = 'Raspberry Ice Cream',
		weight = 350,
		stack = true,
		close = true,
		description = "Why yes, your brain is freezing",
		client = {
			status = { hunger = 50000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_icecream_raspberry',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},

	['icecream_ckd'] = { -- brain cold go brrrrr
		label = 'Cookie Dough Ice Cream',
		weight = 350,
		stack = true,
		close = true,
		description = "Why yes, your brain is freezing",
		client = {
			status = { hunger = 50000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_icecream_stracciatella',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},

	['icecream_sby'] = { -- brain cold go brrrrr
		label = 'Strawberry Ice Cream',
		weight = 350,
		stack = true,
		close = true,
		description = "Why yes, your brain is freezing",
		client = {
			status = { hunger = 50000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_icecream_strawberry',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},

	['icecream_vna'] = { -- brain cold go brrrrr
		label = 'Vanilla Ice Cream',
		weight = 350,
		stack = true,
		close = true,
		description = "Why yes, your brain is freezing",
		client = {
			status = { hunger = 50000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'bzzz_icecream_walnut',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},

	['burek'] = {
		label = 'Burek',
		weight = 250,
		stack = true,
		close = true,
		description = "Kein Plan was das ist es schmeckt aber tot gut",
		client = {
			status = { hunger = 200000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_sandwich_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['cevapi'] = {
		label = 'Cevapi',
		weight = 250,
		stack = true,
		close = true,
		description = "Kein Plan was das ist es schmeckt aber tot gut",
		client = {
			status = { hunger = 200000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_sandwich_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['grilplata'] = {
		label = 'Grilplata',
		weight = 250,
		stack = true,
		close = true,
		description = "Kein Plan was das ist es schmeckt aber tot gut",
		client = {
			status = { hunger = 200000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_sandwich_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['pljeskavica'] = {
		label = 'Pljeskavica',
		weight = 250,
		stack = true,
		close = true,
		description = "Kein Plan was das ist es schmeckt aber tot gut",
		client = {
			status = { hunger = 200000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_sandwich_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['sarma'] = {
		label = 'Sarma',
		weight = 250,
		stack = true,
		close = true,
		description = "Kein Plan was das ist es schmeckt aber tot gut",
		client = {
			status = { hunger = 200000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_sandwich_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['mntije'] = {
		label = 'Mantije',
		weight = 250,
		stack = true,
		close = true,
		description = "Kein Plan was das ist es schmeckt aber tot gut",
		client = {
			status = { hunger = 200000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_sandwich_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

	['kahva'] = {
		label = 'Kahva',
		weight = 250,
		stack = true,
		close = true,
		description = "Kahva krasser wie alles andere",
		client = {
			status = { hunger = 200000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'prop_sandwich_01',
				pos = vec3(0.05, -0.02, -0.03), rot = vec3(150.0, 340.0, 170.0) },
			usetime = 7500,
		},
	},

-- ============================================================================
--  restaurant_system | In  ox_inventory/data/items.lua einfÃ¼gen (innerhalb von return { ... })
--  Automatisch aus config.lua erzeugt. Icons (web/images/<item>.png) bitte selbst ergÃ¤nzen.
-- ============================================================================

    	-- Systemitems
    	['receipt'] = { label = 'Kassenzettel', weight = 10, stack = false, close = true, consume = 0, description = 'Bestellbeleg â€“ benutzen zum Anzeigen.', server = { export = 'restaurant_system.receipt' } },
    	['restaurant_tablet'] = { label = 'KÃ¼chen-Tablet', weight = 600, stack = false, close = true, consume = 0, description = 'BestellÃ¼bersicht fÃ¼r Mitarbeiter.', server = { export = 'restaurant_system.restaurant_tablet' } },
    	['empty_cup'] = { label = 'Leerer Becher', weight = 20, description = 'Am GetrÃ¤nkespender befÃ¼llbar.' },
    	['loyalty_card'] = { label = 'Kundenkarte', weight = 5, stack = false, description = 'Sammelt Treuepunkte (nur bei Config.Loyalty.mode = card).' },
    	['chef_special'] = { label = 'Chef-Special', weight = 350, client = { status = { hunger = 350000 }, anim = 'eating', prop = 'burger', usetime = 3500, notification = 'Das Gericht der Woche war kÃ¶stlich!' } },

    	-- Gerichte (je Marke)
    	-- Bean Machine
    	['bm_bagel'] = { label = 'Bagel mit FrischkÃ¤se', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Bagel mit FrischkÃ¤se gegessen â€“ lecker!' } },
    	['bm_panini'] = { label = 'Schinken-KÃ¤se-Panini', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Schinken-KÃ¤se-Panini gegessen â€“ lecker!' } },
    	['bm_croissant'] = { label = 'Butter-Croissant', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Butter-Croissant gegessen â€“ lecker!' } },
    	['bm_muffin'] = { label = 'Blaubeer-Muffin', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Blaubeer-Muffin gegessen â€“ lecker!' } },
    	['bm_cookie'] = { label = 'Schoko-Cookie', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Schoko-Cookie gegessen â€“ lecker!' } },
    	['bm_brownie'] = { label = 'Brownie', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Brownie gegessen â€“ lecker!' } },
    	['bm_coffee'] = { label = 'Kaffee', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Kaffee getrunken.' } },
    	['bm_latte'] = { label = 'Latte Macchiato', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Latte Macchiato getrunken.' } },
    	['bm_cappuccino'] = { label = 'Cappuccino', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Cappuccino getrunken.' } },
    	['bm_hotchoc'] = { label = 'HeiÃŸe Schokolade', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'HeiÃŸe Schokolade getrunken.' } },
    	['bm_cheesecake'] = { label = 'KÃ¤sekuchen', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'KÃ¤sekuchen gegessen â€“ lecker!' } },
    	['bm_icecream'] = { label = 'Affogato', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Affogato gegessen â€“ lecker!' } },
    	['bm_kids'] = { label = 'Kinder-FrÃ¼hstÃ¼ck', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Kinder-FrÃ¼hstÃ¼ck gegessen â€“ lecker!' } },
    	-- Bite!
    	['bt_club'] = { label = 'Club Sandwich', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Club Sandwich gegessen â€“ lecker!' } },
    	['bt_sub'] = { label = 'Italian Sub', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Italian Sub gegessen â€“ lecker!' } },
    	['bt_wrap'] = { label = 'Veggie Wrap', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Veggie Wrap gegessen â€“ lecker!' } },
    	['bt_blt'] = { label = 'BLT Sandwich', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'BLT Sandwich gegessen â€“ lecker!' } },
    	['bt_chips'] = { label = 'Kartoffelchips', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Kartoffelchips gegessen â€“ lecker!' } },
    	['bt_salad'] = { label = 'Beilagensalat', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Beilagensalat gegessen â€“ lecker!' } },
    	['bt_pickle'] = { label = 'GurkenspieÃŸe', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'GurkenspieÃŸe gegessen â€“ lecker!' } },
    	['bt_ecola'] = { label = 'eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'eCola getrunken.' } },
    	['bt_sprunk'] = { label = 'Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Sprunk getrunken.' } },
    	['bt_lemonade'] = { label = 'Limonade', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Limonade getrunken.' } },
    	['bt_cookie'] = { label = 'Cookie', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Cookie gegessen â€“ lecker!' } },
    	['bt_brownie'] = { label = 'Brownie', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Brownie gegessen â€“ lecker!' } },
    	['bt_kids'] = { label = 'Mini-Bite-Kids-MenÃ¼', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Mini-Bite-Kids-MenÃ¼ gegessen â€“ lecker!' } },
    	-- BurgerShot
    	['bs_bleeder'] = { label = 'The Bleeder', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'The Bleeder gegessen â€“ lecker!' } },
    	['bs_heart'] = { label = 'The Heart Stopper', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'The Heart Stopper gegessen â€“ lecker!' } },
    	['bs_moneyshot'] = { label = 'The Money Shot', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'The Money Shot gegessen â€“ lecker!' } },
    	['bs_veggie'] = { label = 'Meat-Free Burger', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Meat-Free Burger gegessen â€“ lecker!' } },
    	['bs_fries'] = { label = 'Pommes', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Pommes gegessen â€“ lecker!' } },
    	['bs_rings'] = { label = 'Zwiebelringe', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Zwiebelringe gegessen â€“ lecker!' } },
    	['bs_nuggets'] = { label = 'Nuggets (6 Stk.)', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Nuggets (6 Stk.) gegessen â€“ lecker!' } },
    	['bs_ecola'] = { label = 'eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'eCola getrunken.' } },
    	['bs_sprunk'] = { label = 'Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Sprunk getrunken.' } },
    	['bs_orange'] = { label = 'Orang-O-Tang', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Orang-O-Tang getrunken.' } },
    	['bs_softice'] = { label = 'Softeis', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Softeis gegessen â€“ lecker!' } },
    	['bs_sundae'] = { label = 'Sundae', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Sundae gegessen â€“ lecker!' } },
    	['bs_kids'] = { label = 'Shot-Kids-MenÃ¼', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Shot-Kids-MenÃ¼ gegessen â€“ lecker!' } },
    	-- Chihuahua Hotdogs
    	['ch_classic'] = { label = 'Classic Hotdog', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Classic Hotdog gegessen â€“ lecker!' } },
    	['ch_chili'] = { label = 'Chili Cheese Dog', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Chili Cheese Dog gegessen â€“ lecker!' } },
    	['ch_chicago'] = { label = 'Chicago Dog', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Chicago Dog gegessen â€“ lecker!' } },
    	['ch_jumbo'] = { label = 'Jumbo Dog', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Jumbo Dog gegessen â€“ lecker!' } },
    	['ch_fries'] = { label = 'Pommes', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Pommes gegessen â€“ lecker!' } },
    	['ch_cheesefries'] = { label = 'Cheese Fries', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Cheese Fries gegessen â€“ lecker!' } },
    	['ch_onion'] = { label = 'Zwiebelringe', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Zwiebelringe gegessen â€“ lecker!' } },
    	['ch_ecola'] = { label = 'eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'eCola getrunken.' } },
    	['ch_sprunk'] = { label = 'Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Sprunk getrunken.' } },
    	['ch_lemonade'] = { label = 'Limonade', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Limonade getrunken.' } },
    	['ch_softice'] = { label = 'Softeis', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Softeis gegessen â€“ lecker!' } },
    	['ch_pretzel'] = { label = 'Softpretzel', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Softpretzel gegessen â€“ lecker!' } },
    	['ch_kids'] = { label = 'Mini-Dog-Kids-MenÃ¼', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Mini-Dog-Kids-MenÃ¼ gegessen â€“ lecker!' } },
    	-- Cluckin' Bell
    	['cb_fowl'] = { label = 'Fowl Burger', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Fowl Burger gegessen â€“ lecker!' } },
    	['cb_bigbell'] = { label = 'Big Bell Burger', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Big Bell Burger gegessen â€“ lecker!' } },
    	['cb_wrap'] = { label = 'Cluckin Wrap', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Cluckin Wrap gegessen â€“ lecker!' } },
    	['cb_nuggets'] = { label = 'Cluckin Nuggets (10)', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Cluckin Nuggets (10) gegessen â€“ lecker!' } },
    	['cb_fries'] = { label = 'Pommes', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Pommes gegessen â€“ lecker!' } },
    	['cb_salad'] = { label = 'Beilagensalat', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Beilagensalat gegessen â€“ lecker!' } },
    	['cb_rings'] = { label = 'Onion Rings', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Onion Rings gegessen â€“ lecker!' } },
    	['cb_ecola'] = { label = 'eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'eCola getrunken.' } },
    	['cb_sprunk'] = { label = 'Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Sprunk getrunken.' } },
    	['cb_orange'] = { label = 'Orang-O-Tang', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Orang-O-Tang getrunken.' } },
    	['cb_sundae'] = { label = 'Sundae', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Sundae gegessen â€“ lecker!' } },
    	['cb_pie'] = { label = 'Apfeltasche', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Apfeltasche gegessen â€“ lecker!' } },
    	['cb_kids'] = { label = 'Little-Cluckin-Kids-MenÃ¼', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Little-Cluckin-Kids-MenÃ¼ gegessen â€“ lecker!' } },
    	-- Lucky Plucker
    	['lp_crispy'] = { label = 'Crispy Chicken Burger', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Crispy Chicken Burger gegessen â€“ lecker!' } },
    	['lp_tenders'] = { label = 'Tenders (5 Stk.)', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Tenders (5 Stk.) gegessen â€“ lecker!' } },
    	['lp_wings'] = { label = 'Hot Wings (8 Stk.)', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Hot Wings (8 Stk.) gegessen â€“ lecker!' } },
    	['lp_wrap'] = { label = 'Chicken Wrap', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Chicken Wrap gegessen â€“ lecker!' } },
    	['lp_fries'] = { label = 'Pommes', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Pommes gegessen â€“ lecker!' } },
    	['lp_coleslaw'] = { label = 'Krautsalat', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Krautsalat gegessen â€“ lecker!' } },
    	['lp_biscuit'] = { label = 'Butter-Biscuit', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Butter-Biscuit gegessen â€“ lecker!' } },
    	['lp_ecola'] = { label = 'eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'eCola getrunken.' } },
    	['lp_sprunk'] = { label = 'Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Sprunk getrunken.' } },
    	['lp_orange'] = { label = 'Orang-O-Tang', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Orang-O-Tang getrunken.' } },
    	['lp_pie'] = { label = 'Apfeltasche', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Apfeltasche gegessen â€“ lecker!' } },
    	['lp_softice'] = { label = 'Softeis', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Softeis gegessen â€“ lecker!' } },
    	['lp_kids'] = { label = 'Lucky-Kids-MenÃ¼', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Lucky-Kids-MenÃ¼ gegessen â€“ lecker!' } },
    	-- Taco Bomb
    	['tb_taco'] = { label = 'Taco Bomb', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Taco Bomb gegessen â€“ lecker!' } },
    	['tb_burrito'] = { label = 'Mega Burrito', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Mega Burrito gegessen â€“ lecker!' } },
    	['tb_quesadilla'] = { label = 'Quesadilla', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Quesadilla gegessen â€“ lecker!' } },
    	['tb_nachos'] = { label = 'Nachos Supreme', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Nachos Supreme gegessen â€“ lecker!' } },
    	['tb_chips'] = { label = 'Tortilla Chips + Salsa', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Tortilla Chips + Salsa gegessen â€“ lecker!' } },
    	['tb_rice'] = { label = 'Mexican Rice', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Mexican Rice gegessen â€“ lecker!' } },
    	['tb_guac'] = { label = 'Guacamole', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Guacamole gegessen â€“ lecker!' } },
    	['tb_sprunk'] = { label = 'Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Sprunk getrunken.' } },
    	['tb_ecola'] = { label = 'eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'eCola getrunken.' } },
    	['tb_horchata'] = { label = 'Horchata', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Horchata getrunken.' } },
    	['tb_churros'] = { label = 'Churros', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Churros gegessen â€“ lecker!' } },
    	['tb_flan'] = { label = 'Flan', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Flan gegessen â€“ lecker!' } },
    	['tb_kids'] = { label = 'Mini-Bomb-Kids-MenÃ¼', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Mini-Bomb-Kids-MenÃ¼ gegessen â€“ lecker!' } },
    	-- Up-n-Atom Burger
    	['ua_atom'] = { label = 'Up-n-Atom Burger', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Up-n-Atom Burger gegessen â€“ lecker!' } },
    	['ua_double'] = { label = 'Double Atom', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Double Atom gegessen â€“ lecker!' } },
    	['ua_bacon'] = { label = 'Bacon Bomb', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Bacon Bomb gegessen â€“ lecker!' } },
    	['ua_chicken'] = { label = 'Atomic Chicken', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Atomic Chicken gegessen â€“ lecker!' } },
    	['ua_fries'] = { label = 'Pommes', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Pommes gegessen â€“ lecker!' } },
    	['ua_rings'] = { label = 'Onion Rings', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Onion Rings gegessen â€“ lecker!' } },
    	['ua_slaw'] = { label = 'Atom-Slaw', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Atom-Slaw gegessen â€“ lecker!' } },
    	['ua_ecola'] = { label = 'eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'eCola getrunken.' } },
   	['ua_sprunk'] = { label = 'Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Sprunk getrunken.' } },
    	['ua_shake'] = { label = 'Milchshake', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Milchshake getrunken.' } },
    	['ua_sundae'] = { label = 'Atom-Sundae', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Atom-Sundae gegessen â€“ lecker!' } },
    	['ua_float'] = { label = 'Eiscreme-Float', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Eiscreme-Float gegessen â€“ lecker!' } },
    	['ua_kids'] = { label = 'Atom-Kids-MenÃ¼', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Atom-Kids-MenÃ¼ gegessen â€“ lecker!' } },
    	-- Wigwam Burger
    	['ww_classic'] = { label = 'Wigwam Burger', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Wigwam Burger gegessen â€“ lecker!' } },
    	['ww_chief'] = { label = 'Big Chief', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Big Chief gegessen â€“ lecker!' } },
    	['ww_bbq'] = { label = 'BBQ Bacon Burger', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'BBQ Bacon Burger gegessen â€“ lecker!' } },
    	['ww_chicken'] = { label = 'Prairie Chicken', weight = 300, client = { status = { hunger = 300000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Prairie Chicken gegessen â€“ lecker!' } },
    	['ww_fries'] = { label = 'Pommes', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Pommes gegessen â€“ lecker!' } },
    	['ww_rings'] = { label = 'Onion Rings', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Onion Rings gegessen â€“ lecker!' } },
    	['ww_beans'] = { label = 'Baked Beans', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Baked Beans gegessen â€“ lecker!' } },
    	['ww_ecola'] = { label = 'eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'eCola getrunken.' } },
    	['ww_sprunk'] = { label = 'Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Sprunk getrunken.' } },
    	['ww_orange'] = { label = 'Orang-O-Tang', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Orang-O-Tang getrunken.' } },
    	['ww_pie'] = { label = 'Apple Pie', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Apple Pie gegessen â€“ lecker!' } },
    	['ww_softice'] = { label = 'Softeis', weight = 300, client = { status = { hunger = 150000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Softeis gegessen â€“ lecker!' } },
    	['ww_kids'] = { label = 'Papoose-Kids-MenÃ¼', weight = 300, client = { status = { hunger = 250000 }, anim = 'eating', prop = 'burger', usetime = 3000, notification = 'Papoose-Kids-MenÃ¼ gegessen â€“ lecker!' } },

    	-- BefÃ¼llte Becher (GetrÃ¤nkespender)
   	['cup_coffee'] = { label = 'Becher: Kaffee', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Kaffee getrunken.' } },
    	['cup_latte'] = { label = 'Becher: Latte Macchiato', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Latte Macchiato getrunken.' } },
    	['cup_cappuccino'] = { label = 'Becher: Cappuccino', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Cappuccino getrunken.' } },
    	['cup_espresso'] = { label = 'Becher: Espresso', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Espresso getrunken.' } },
    	['cup_hotchoc'] = { label = 'Becher: HeiÃŸe Schokolade', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: HeiÃŸe Schokolade getrunken.' } },
    	['cup_tea'] = { label = 'Becher: Tee', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Tee getrunken.' } },
    	['cup_ecola'] = { label = 'Becher: eCola', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: eCola getrunken.' } },
    	['cup_sprunk'] = { label = 'Becher: Sprunk', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Sprunk getrunken.' } },
    	['cup_lemonade'] = { label = 'Becher: Limonade', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Limonade getrunken.' } },
    	['cup_orangotang'] = { label = 'Becher: Orang-O-Tang', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Orang-O-Tang getrunken.' } },
    	['cup_horchata'] = { label = 'Becher: Horchata', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Horchata getrunken.' } },
    	['cup_shake'] = { label = 'Becher: Milchshake', weight = 350, client = { status = { thirst = 200000 }, anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }, prop = { model = `prop_cs_paper_cup`, pos = vec3(0.01, 0.0, 0.0), rot = vec3(0.0, 0.0, -1.5) }, usetime = 2500, notification = 'Becher: Milchshake getrunken.' } },

    	-- Zutaten (Filial-Lager / Stash)
    	['bacon'] = { label = 'Bacon', weight = 100 },
    	['burger_bun'] = { label = 'BurgerbrÃ¶tchen', weight = 100 },
    	['cheese_slice'] = { label = 'KÃ¤sescheiben', weight = 100 },
    	['chicken_raw'] = { label = 'HÃ¤hnchenfleisch', weight = 100 },
    	['coffee_beans'] = { label = 'Kaffeebohnen', weight = 100 },
    	['fries_raw'] = { label = 'Pommes (roh)', weight = 100 },
    	['ham'] = { label = 'Schinken', weight = 100 },
    	['hotdog_bun'] = { label = 'Hotdog-BrÃ¶tchen', weight = 100 },
    	['ice_cream_mix'] = { label = 'Eismasse', weight = 100 },
    	['kids_box'] = { label = 'Kids-Boxen', weight = 100 },
    	['lettuce'] = { label = 'Salat', weight = 100 },
    	['meat_patty'] = { label = 'Fleisch-Patty', weight = 100 },
    	['milk'] = { label = 'Milch', weight = 100 },
    	['onion'] = { label = 'Zwiebeln', weight = 100 },
    	['pastry_dough'] = { label = 'GebÃ¤ckteig', weight = 100 },
    	['pickles'] = { label = 'Gurken', weight = 100 },
    	['sandwich_bread'] = { label = 'Sandwich-Brot', weight = 100 },
    	['sausage'] = { label = 'WÃ¼rstchen', weight = 100 },
    	['soda_syrup'] = { label = 'GetrÃ¤nkesirup', weight = 100 },
    	['taco_shell'] = { label = 'Taco-Schalen', weight = 100 },
    	['tea_leaves'] = { label = 'TeeblÃ¤tter', weight = 100 },
    	['tomato'] = { label = 'Tomaten', weight = 100 },
    	['tortilla'] = { label = 'Tortillas', weight = 100 },

    	-- Sammelfiguren (Kids-MenÃ¼)
    	['toy_chrome_ranger'] = { label = 'Republican Space Ranger (Chrom)', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
    	['toy_clucky'] = { label = 'Clucky das Huhn', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
    	['toy_clucky_gold'] = { label = 'Clucky (Gold-Edition)', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
    	['toy_gold_rage'] = { label = 'Impotent Rage (Gold-Edition)', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
    	['toy_impotent_rage'] = { label = 'Impotent Rage', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
    	['toy_lunar_ranger'] = { label = 'Lunar Space Ranger', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
    	['toy_princess_robot'] = { label = 'Princess Robot Bubblegum', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
	['toy_space_ranger'] = { label = 'Republican Space Ranger', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
	['toy_weeny_issi'] = { label = 'Weeny Issi Spielzeugauto', weight = 50, description = 'Sammelfigur aus dem Kids-MenÃ¼.' },
	

	-- ======================================================================
	-- Getränke (alkoholisch & alkoholfrei) (112)
	-- ======================================================================

	['orangensaft'] = {
		label = 'Orangensaft',
		weight = 50,
		degrade = 2440,
		client = {
			status = { thirst = 500000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = "Turn Up, einfach Orangensaft"
	},

	['wine_xmas_cold'] = {
		label = 'Kalter Glühwein',
		weight = 50,
		stack = true,
		close = true,
		description = "Den muss man noch erhitzen"
	},

	['traubensaft'] = {
		label = 'Traubensaft',
		weight = 50,
		degrade = 2440,
		client = {
			status = { thirst = 500000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = false,
		},
		stack = true,
		close = true,
		description = nil
	},

	['smoothie'] = {
		label = 'Smoothie',
		weight = 50,
		degrade = 2440,
		client = {
			status = { thirst = 700000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = nil
	},

	['wine_sauvignon'] = {
		label = 'Sauvignon Blanc',
		weight = 250,
		client = {
			status = { drunk = 150000 },
			anim = 'drink',
			prop = 'wine',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['wine_chardonnay'] = {
		label = 'Chardonnay',
		weight = 250,
		client = {
			status = { drunk = 150000 },
			anim = 'drink',
			prop = 'wine',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['wine_zinfandel'] = {
		label = 'Zinfandel',
		weight = 250,
		client = {
			status = { drunk = 150000 },
			anim = 'drink',
			prop = 'wine',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['wine_merlot'] = {
		label = 'Merlot',
		weight = 250,
		client = {
			status = { drunk = 150000 },
			anim = 'drink',
			prop = 'wine',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['cocktail_sexonthebeach'] = {
		label = 'SexOnTheBeach Cocktail',
		weight = 250,
		degrade = 2880,
		client = {
			status = { drunk = 350000 },
			anim = 'drink',
			prop = 'prop_daiquiri',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['cocktail_gintonic'] = {
		label = 'Gin Tonic Cocktail',
		weight = 250,
		client = {
			status = { drunk = 300000 },
			anim = 'drink',
			prop = 'prop_wheat_grass_glass',
			usetime = 2500,
			cancel = true,
		},
		degrade = 2880,
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['cocktail_mojito'] = {
		label = 'Mojito Cocktail',
		weight = 250,
		client = {
			status = { drunk = 350000 },
			anim = 'drink',
			prop = 'prop_mojito',
			usetime = 2500,
			cancel = true,
		},
		degrade = 2880,
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['milkshake_blaubeere'] = {
		label = 'Blueberry Milkshake',
		weight = 250,
		degrade = 2880,
		client = {
			status = { thirst = 660000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['milkshake_erdbeere'] = {
		label = 'Strawberry Milkshake',
		weight = 250,
		degrade = 2880,
		client = {
			status = { thirst = 660000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['milkshake_schoko'] = {
		label = 'Chocolate Milkshake',
		weight = 250,
		degrade = 2880,
		client = {
			status = { thirst = 660000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['cola'] = {
		label = 'Cakto Cola',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 250000 },
			anim = 'drink',
			prop = 'cola',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['water'] = { -- Carbonized syrup is good for the soul
		label = 'Water Bottle',
		weight = 350,
		stack = true,
		close = true,
		description = "If you think you need more, you do",
		client = {
			status = { thirst = 330000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'vw_prop_casino_water_bottle_01a',
				pos = vec3(0.008, 0.0, -0.05), rot = vec3(0.0, 0.0, -40.0) },
			usetime = 7500,
		},
	},

	['coffe'] = {
		label = 'Kaffee',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 200000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['espresso'] = {
		label = 'Espresso',
		weight = 200,
		stack = true,
		close = true,
		description = 'A strong shot of coffee with rich flavor and aroma',
		client = {
			image = 'espresso.png',
			usetime = 2500,
			prop = {
				model = 'prop_coffee_cup',
				pos = vec3(0.06, 0.04, 0.06),
				rot = vec3(220.0, 0.0, 0.0)
			},
			anim = {
				dict = 'amb@world_human_aa_coffee@idle_a',
				clip = 'idle_a'
			}
		}
	},

	['cappuccino'] = {
		label = 'Cappuccino',
		weight = 250,
		stack = true,
		close = true,
		description = 'Espresso topped with steamed milk foam',
		client = {
			image = 'cappuccino.png',
			usetime = 2500,
			prop = {
				model = 'prop_coffee_cup',
				pos = vec3(0.06, 0.04, 0.06),
				rot = vec3(220.0, 0.0, 0.0)
			},
			anim = {
				dict = 'amb@world_human_aa_coffee@idle_a',
				clip = 'idle_a'
			}
		}
	},

	['latte'] = {
		label = 'Latte',
		weight = 300,
		stack = true,
		close = true,
		description = 'Smooth espresso with plenty of steamed milk',
		client = {
			image = 'latte.png',
			usetime = 2500,
			prop = {
				model = 'prop_coffee_cup',
				pos = vec3(0.06, 0.04, 0.06),
				rot = vec3(220.0, 0.0, 0.0)
			},
			anim = {
				dict = 'amb@world_human_aa_coffee@idle_a',
				clip = 'idle_a'
			}
		}
	},

	['americano'] = {
		label = 'Americano',
		weight = 250,
		stack = true,
		close = true,
		description = 'Espresso diluted with hot water for a milder taste',
		client = {
			image = 'americano.png',
			usetime = 2500,
			prop = {
				model = 'prop_coffee_cup',
				pos = vec3(0.06, 0.04, 0.06),
				rot = vec3(220.0, 0.0, 0.0)
			},
			anim = {
				dict = 'amb@world_human_aa_coffee@idle_a',
				clip = 'idle_a'
			}
		}
	},

	['mocha'] = {
		label = 'Mocha',
		weight = 300,
		stack = true,
		close = true,
		description = 'Chocolate-flavored coffee drink with steamed milk',
		client = {
			image = 'mocha.png',
			usetime = 2500,
			prop = {
				model = 'prop_coffee_cup',
				pos = vec3(0.06, 0.04, 0.06),
				rot = vec3(220.0, 0.0, 0.0)
			},
			anim = {
				dict = 'amb@world_human_aa_coffee@idle_a',
				clip = 'idle_a'
			}
		}
	},

	['macchiato'] = {
		label = 'Macchiato',
		weight = 280,
		stack = true,
		close = true,
		description = 'Espresso with a dollop of foamed milk and caramel',
		client = {
			image = 'macchiato.png',
			usetime = 2500,
			prop = {
				model = 'prop_coffee_cup',
				pos = vec3(0.06, 0.04, 0.06),
				rot = vec3(220.0, 0.0, 0.0)
			},
			anim = {
				dict = 'amb@world_human_aa_coffee@idle_a',
				clip = 'idle_a'
			}
		}
	},

	['frappe'] = {
		label = 'Frappé',
		weight = 350,
		stack = true,
		close = true,
		description = 'Iced coffee drink blended with milk and ice',
		client = {
			image = 'frappe.png',
			usetime = 2500,
			prop = {
				model = 'prop_plastic_cup_02',
				pos = vec3(0.06, 0.04, 0.06),
				rot = vec3(220.0, 0.0, 0.0)
			},
			anim = {
				dict = 'amb@world_human_drinking@coffee@male@idle_a',
				clip = 'idle_a'
			}
		}
	},

	['irish_coffee'] = {
		label = 'Irish Coffee',
		weight = 300,
		stack = true,
		close = true,
		description = 'Coffee with Irish whiskey, cream, and sugar',
		client = {
			image = 'irish_coffee.png',
			usetime = 2500,
			prop = {
				model = 'prop_ceramic_jug_01',
				pos = vec3(0.06, 0.04, 0.06),
				rot = vec3(220.0, 0.0, 0.0)
			},
			anim = {
				dict = 'amb@world_human_aa_coffee@idle_a',
				clip = 'idle_a'
			}
		}
	},

	['coffee_beans'] = {
		label = 'Coffee Beans',
		weight = 50,
		stack = true,
		close = true,
		description = 'Premium roasted coffee beans for brewing',
		client = {
			image = 'coffee_beans.png',
		}
	},

	['milk'] = { -- milky milky milky
		label = 'Milk Carton',
		weight = 350,
		stack = true,
		close = true,
		description = "You need strong bones for crimes",
		client = {
			status = { thirst = 330000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_tt_milk',
				bone = 18905,
				pos = vec3(0.10, 0.008, 0.070),
				rot = vec3(240.0, -60.0, 0.0) },
			usetime = 7500,
		},
	},

	['icetea'] = {
		label = 'Eistee',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 200000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['reddoge'] = {
		label = 'Red Skull',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 200000 },
			anim = 'drink',
			prop = 'reddoge',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['xrade1'] = {
		label = 'Xrade Blue',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 500000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['xrade2'] = {
		label = 'Xrade Green',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 500000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['xrade3'] = {
		label = 'Xrade Pink',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 500000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['milkshake'] = {
		label = 'Milchshake',
		weight = 100,
		degrade = 1440,
		client = {
			status = { thirst = 300000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['drpepper'] = {
		label = 'Dr Pepps',
		weight = 250,
		degrade = 1440,
		client = {
			status = { thirst = 250000 },
			anim = 'drink',
			prop = 'cola',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['wine_xmas'] = {
		label = 'Glühwein',
		weight = 250,
		degrade = 1440,
		client = {
			status = { drunk = 200000 },
			anim = 'drink',
			prop = 'xmas',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['rawmilk'] = {
		label = 'Roh Milch',
		weight = 100,
		client = {
			status = { drunk = -100000000 },
			anim = 'drink',
			prop = 'milk',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'Vermutlicher Durchfall'
	},

	['whisky'] = {
		label = 'Whisky',
		weight = 250,
		client = {
			status = { drunk = 250000 },
			anim = 'drink',
			prop = 'whisky',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['vodka'] = {
		label = 'Vodka',
		weight = 250,
		client = {
			status = { drunk = 350000 },
			anim = 'drink',
			prop = 'vodka',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['tequila'] = {
		label = 'Tequila',
		weight = 250,
		client = {
			status = { drunk = 250000 },
			anim = 'drink',
			prop = 'tequila',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['absynthe'] = {
		label = 'Absynth',
		weight = 250,
		client = {
			status = { drunk = 350000 },
			anim = 'drink',
			prop = 'absynthe',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['beer'] = {
		label = 'Huppendorfer',
		weight = 250,
		client = {
			status = { drunk = 150000 },
			anim = 'drink',
			prop = 'beer',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['radler'] = {
		label = 'Radler',
		weight = 250,
		client = {
			status = { drunk = 150000 },
			anim = 'drink',
			prop = 'beer',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['moonshine'] = {
		label = 'Moonshine',
		weight = 250,
		client = {
			status = { drunk = 150000 },
			anim = 'drink',
			prop = 'tequila',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['schaumwein'] = {
		label = 'Schaumwein',
		weight = 250,
		client = {
			status = { drunk = 200000 },
			anim = 'drink',
			prop = 'champagne',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['gintonic'] = {
		label = 'Gin Tonic',
		weight = 250,
		client = {
			status = { drunk = 200000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['gin'] = {
		label = 'Gin',
		weight = 250,
		stack = true,
		close = true,
		description = 'Der lässt sich sicher gut mischen'
	},

	['pinacolada'] = {
		label = 'Pina Colada',
		weight = 250,
		client = {
			status = { drunk = 250000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['vodkadoge'] = {
		label = 'Vodka Doge',
		weight = 250,
		client = {
			status = { drunk = 250000 },
			anim = 'drink',
			prop = 'cola',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['rwine'] = {
		label = 'Alter Rotwein',
		weight = 250,
		stack = true,
		close = true,
		description = 'Lasse diese Weinflasche beim Weingut umtauschen'
	},

	['wwine'] = {
		label = 'Alter Weißwein',
		weight = 250,
		stack = true,
		close = true,
		description = 'Lasse diese Weinflasche beim Weingut umtauschen'
	},

	['rumcola'] = {
		label = 'Cuba Libre',
		weight = 250,
		client = {
			status = { drunk = 200000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: Unbegrenzt'
	},

	['coffee_cup'] = {
		label = 'Kaffee Becher',
		weight = 10,
		stack = true,
		close = true,
		description = 'Für was heißes in deiner Hand'
	},

	['box_rancho_beer'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Rancho Beer',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love beer",
	},

	['box_dusche_beer'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Dusche Beer',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love beer",
	},

	['box_stronzo_beer'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Stronzo Beer',
		weight = 3500,
		--consume = 0,
		description = "Oh boy I love beer",
		client = {
			anim = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
				clip = 'machinic_loop_mechandplayer', flag = 3 },
			prop = { model = 'v_ind_cfbox2', -- need badge props repo
				pos = vec3(-0.05, 0.8, -0.25),
				rot = vec3(0.00, 0.00, 0.00),
				bone = 56604 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['box_patriot_beer'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Patriot Beer',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love beer",
	},

	['ps_qs'] = { -- is that candy
		label = 'P\'s & Q\'s',
		weight = 350,
		stack = true,
		close = true,
		description = "Candy make your tongue go brrrr",
		client = {
			status = { hunger = 100000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_candy_pqs',
				pos = vec3(0.0, 0.02, 0.05), rot = vec3(90.0, 0.0, -45.0) },
			usetime = 5000,
		},
	},

	['coffee_black'] = { -- Carbonized syrup is good for the soul
		label = 'Black Coffee',
		weight = 350,
		stack = true,
		close = true,
		description = "As black as the color wheel lets it be",
		client = {
			status = { thirst = 280000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_coffee_01a',
				pos = vec3(0.008, 0.0, -0.05), rot = vec3(0.0, 0.0, -40.0) },
			usetime = 7500,
		},
	},

	['coffee_mocha'] = { -- Carbonized syrup is good for the soul
		label = 'Mocha',
		weight = 350,
		stack = true,
		close = true,
		description = "What even is a mocha",
		client = {
			status = { thirst = 280000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_coffee_01a',
				pos = vec3(0.008, 0.0, -0.05), rot = vec3(0.0, 0.0, -40.0) },
			usetime = 7500,
		},
	},

	['coffee_cpcno'] = { -- Carbonized syrup is good for the soul
		label = 'Cappuccino',
		weight = 350,
		stack = true,
		close = true,
		description = "That might wake you up a smidge",
		client = {
			status = { thirst = 280000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_coffee_01a',
				pos = vec3(0.008, 0.0, -0.05), rot = vec3(0.0, 0.0, -40.0) },
			usetime = 7500,
		},
	},

	['coffee_amrcno'] = { -- Carbonized syrup is good for the soul
		label = 'Americano',
		weight = 350,
		stack = true,
		close = true,
		description = "American coffee, with an o",
		client = {
			status = { thirst = 280000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_coffee_01a',
				pos = vec3(0.008, 0.0, -0.05), rot = vec3(0.0, 0.0, -40.0) },
			usetime = 7500,
		},
	},

	['ecola'] = { -- Carbonized syrup is good for the soul
		label = 'eCola',
		weight = 350,
		stack = true,
		close = true,
		description = "Hey, there is soda in my cocaine",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_ecola_can',
				pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 130.0) },
			usetime = 5000,
		},
	},

	['sprunk'] = { -- Carbonized syrup is good for the soul
		label = 'Sprunk',
		weight = 350,
		stack = true,
		close = true,
		description = "It tastes like water punched you in the throat",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_sodacan_01b',
				pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) },
			usetime = 5000,
		},
	},

	['orangotang'] = { -- Carbonized syrup is good for the soul
		label = 'Orang-o-tang',
		weight = 350,
		stack = true,
		close = true,
		description = "I didn't even know people wanted this",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_orang_can_01',
				pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 130.0) },
			usetime = 5000,
		},
	},

	['ejunk'] = { -- Drinking too much of this wont kill you. I think.
		label = 'Junk Energy',
		weight = 350,
		stack = true,
		close = true,
		description = "Drinking too much of this wont kill you. I think.",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'sf_prop_sf_can_01a',
				pos = vec3(0.025, 0.010, 0.05), rot = vec3(5.0, 5.0, -180.5) },
			usetime = 5000,
		},
	},

	['xeon'] = { -- Drinking too much of this wont kill you. I think.
		label = 'Xeon Energy',
		weight = 350,
		stack = true,
		close = true,
		description = "Drinking too much of this wont kill you. I guess.",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'sf_prop_sf_can_01a',
				pos = vec3(0.025, 0.010, 0.05), rot = vec3(5.0, 5.0, -180.5) },
			usetime = 5000,
		},
	},

	['pulsar'] = { -- Carbonized syrup is good for the soul
		label = 'Pulsar Energy',
		weight = 350,
		stack = true,
		close = true,
		description = "It tastes like water punched you in the throat",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_sodacan_01b',
				pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) },
			usetime = 5000,
		},
	},

	['sprite'] = { -- Carbonized syrup is good for the soul
		label = 'Sprite',
		weight = 150,
		stack = true,
		close = true,
		description = "It tastes like water punched you in the throat",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_sodacan_01b',
				pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) },
			usetime = 5000,
		},
	},

	['rancho_beer'] = { -- Good ol imported beer from mexico
		label = 'Cerbesa Barracho',
		weight = 290,
		stack = true,
		close = true,
		description = "Good ol imported beer from mexico",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_beer_bottle',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['dusche_beer'] = { -- Good ol imported beer from germany
		label = 'Dusche Beer',
		weight = 290,
		stack = true,
		close = true,
		description = "Good ol imported beer from germany",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_beerdusche',
				pos = vec3(0.01, -0.01, -0.12), rot = vec3(5.0, 5.0, -180.5) },
			usetime = 7500,
		},
	},

	['blarny_beer'] = { -- Good ol imported beer from italy
		label = 'Blarny\'s Stout',
		weight = 290,
		stack = true,
		close = true,
		description = "Good ol imported stout from ireland",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_beer_blr',
				pos = vec3(0.01, -0.02, -0.15), rot = vec3(5.0, 5.0, -180.5) },
			usetime = 7500,
		},
	},

	['patriot_beer'] = { -- Good ol homemade beer from the brewery
		label = 'Patriot Beer',
		weight = 290,
		stack = true,
		close = true,
		description = "Good ol homemade beer from the brewery",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_beer_patriot',
				pos = vec3(0.01, -0.02, -0.15), rot = vec3(5.0, 5.0, -180.5) },
			usetime = 7500,
		},
	},

	['bb_bourgeoix'] = { -- Good ol imported beer from mexico
		label = 'Bottle of Bourgeoix Cognac',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 450000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_bottle_cognac',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['bb_cariaque'] = { -- Good ol imported beer from mexico
		label = 'Bottle of Cariaque Bourbon',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 450000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_bottle_brandy',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['cb_bleuterd'] = { -- Good ol imported beer from mexico
		label = 'Bottle of Bleuter\'d Champagne',
		weight = 290,
		stack = true,
		close = true,
		description = "For those fancy events",
		client = {
			status = { drunk = 450000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_champ_01b',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['rb_ragga'] = { -- Good ol imported beer from mexico
		label = 'Bottle of Ragga Rum',
		weight = 290,
		stack = true,
		close = true,
		description = "A pirates drink for me",
		client = {
			status = { drunk = 450000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_rum_bottle',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['tb_tequilya'] = { -- Good ol imported beer from mexico
		label = 'Bottle of Tequilya Tequila',
		weight = 290,
		stack = true,
		close = true,
		description = "For extra kick, add snake venom",
		client = {
			status = { drunk = 450000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_tequila_bottle',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['vb_nogo'] = { -- Good ol imported beer from mexico
		label = 'Bottle of Nogo Vodka',
		weight = 290,
		stack = true,
		close = true,
		description = "Chilled like the mountains of Siberia",
		client = {
			status = { drunk = 450000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_vodka_bottle',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['wb_mount'] = { -- Good ol imported beer from mexico
		label = 'Bottle of Mount Whiskey',
		weight = 290,
		stack = true,
		close = true,
		description = "The cowboy's choice for getting plastered",
		client = {
			status = { drunk = 450000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_cs_whiskey_bottle',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['wb_richards'] = { -- Good ol imported beer from mexico
		label = 'Bottle of Richard\'s Whiskey',
		weight = 290,
		stack = true,
		close = true,
		description = "For the refined taste buds you so clearly have",
		client = {
			status = { drunk = 450000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'prop_bottle_richard',
				pos = vec3(0.02, -0.01, -0.14), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['bg_bourgeiox'] = { -- Good ol imported beer from mexico
		label = 'Glass of Bourgeoix Cognac',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 70000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_drink_whisky',
				pos = vec3(0.16, -0.02, -0.06),
				rot = vec3(270.00, 0.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['bg_cariaque'] = { -- Good ol imported beer from mexico
		label = 'Glass of Cariaque Bourbon',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 70000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_drink_whisky',
				pos = vec3(0.16, -0.02, -0.06),
				rot = vec3(270.00, 0.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['bs_bourgeiox'] = { -- Good ol imported beer from mexico
		label = 'Shot of Bourgeoix Cognac',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'p_cs_shot_glass_2_s',
				pos = vec3(0.02, -0.01, 0.08),
				rot = vec3(1.0, 5.0, -182.5) },
			usetime = 2000,
		},
	},

	['bs_cariaque'] = { -- Good ol imported beer from mexico
		label = 'Shot of Cariaque Bourbon',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'p_cs_shot_glass_2_s',
				pos = vec3(0.02, -0.01, 0.08),
				rot = vec3(1.0, 5.0, -182.5) },
			usetime = 2000,
		},
	},

	['cg_bleuterd'] = { -- Good ol imported beer from mexico
		label = 'Glass of Bleuter\'d Champagne',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 70000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_drink_champ',
				pos = vec3(0.16, -0.19, -0.06),
				rot = vec3(270.00, 0.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['tg_martini'] = { -- Good ol imported beer from mexico
		label = 'Martini',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_tequila',
				pos = vec3(0.16, -0.12, -0.06),
				rot = vec3(280.00, 90.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['tg_sunrise'] = { -- Good ol imported beer from mexico
		label = 'Tequilya Sunrise',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_tequsunrise',
				pos = vec3(0.16, -0.1, -0.05),
				rot = vec3(270.00, 0.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['tg_tequilya'] = { -- Good ol imported beer from mexico
		label = 'Glass of Tequilya',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 70000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_drink_whisky',
				pos = vec3(0.16, -0.02, -0.06),
				rot = vec3(270.00, 0.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['ts_tequilya'] = { -- Good ol imported beer from mexico
		label = 'Shot of Tequilya',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'p_cs_shot_glass_2_s',
				pos = vec3(0.02, -0.01, 0.08),
				rot = vec3(1.0, 5.0, -182.5) },
			usetime = 2000,
		},
	},

	['vg_nogo'] = { -- Good ol imported beer from mexico
		label = 'Glass of Nogo Vodka',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 70000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_drink_whisky',
				pos = vec3(0.16, -0.02, -0.06),
				rot = vec3(270.00, 0.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['vs_nogo'] = { -- Good ol imported beer from mexico
		label = 'Shot of Nogo Vodka',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'p_cs_shot_glass_2_s',
				pos = vec3(0.02, -0.01, 0.08),
				rot = vec3(1.0, 5.0, -182.5) },
			usetime = 2000,
		},
	},

	['wg_mount'] = { -- Good ol imported beer from mexico
		label = 'Glass of Mount Whiskey',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 70000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_drink_whisky',
				pos = vec3(0.16, -0.02, -0.06),
				rot = vec3(270.00, 0.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['wg_richards'] = { -- Good ol imported beer from mexico
		label = 'Glass of Richard\'s Whiskey',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 70000 },
			anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
			prop = { model = 'prop_drink_whisky',
				pos = vec3(0.16, -0.02, -0.06),
				rot = vec3(270.00, 0.00, 0.00),
				bone = 57005},
			usetime = 12000,
		},
	},

	['ws_mount'] = { -- Good ol imported beer from mexico
		label = 'Shot of Mount Whiskey',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'p_cs_shot_glass_2_s',
				pos = vec3(0.02, -0.01, 0.08),
				rot = vec3(1.0, 5.0, -182.5) },
			usetime = 2000,
		},
	},

	['ws_richards'] = { -- Good ol imported beer from mexico
		label = 'Shot of Richard\'s Whiskey',
		weight = 290,
		stack = true,
		close = true,
		description = "Like whiskey, but more ouch",
		client = {
			status = { drunk = 120000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'p_cs_shot_glass_2_s',
				pos = vec3(0.02, -0.01, 0.08),
				rot = vec3(1.0, 5.0, -182.5) },
			usetime = 2000,
		},
	},

	['box_blarny_beer'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Blarny\'s Stout',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love beer",
	},

	['box_bourgeoix_liquor'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Bourgeoix Cognac',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love liquor",
	},

	['box_cariaque_liquor'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Cariaque Bourbon',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love liquor",
	},

	['box_bleuterd_liquor'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Bleuter\'d Champagne',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love liquor",
	},

	['box_ragga_liquor'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Ragga Rum',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love liquor",
	},

	['box_tequilya_liquor'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Tequilya Tequila',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love liquor",
	},

	['box_nogo_liquor'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Nogo Vodka',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love liquor",
	},

	['box_mount_liquor'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Mount Whiskey',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love liquor",
	},

	['box_richards_liquor'] = { -- idea: Player uses item to show badge prop
		label = 'Case of Richard\'s Whiskey',
		weight = 8500,
		--consume = 0,
		description = "Oh boy I love liquor",
	},

	['mixer'] = {
		label = 'Mixer',
		weight = 1,
		stack = true,
	},

	['water_bottle'] = {
		label = 'Water Bottle',
		weight = 100,
		stack = true,
	},

	['hotchoc'] = {
		label = 'Hot Choclate',
		weight = 250,
		degrade = 2880,
		client = {
			status = { thirst = 660000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = false,
		close = true,
		description = 'MHD: 48 Stunden'
	},

	['cedevita'] = { -- Carbonized syrup is good for the soul
		label = 'Cedevita',
		weight = 350,
		stack = true,
		close = true,
		description = "Schmeckt!!!!!",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_sodacan_01b',
				pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) },
			usetime = 5000,
		},
	},

	['limunada'] = {
		label = 'Limunada',
		weight = 350,
		stack = true,
		close = true,
		description = "Besser als Normale Limo",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_sodacan_01b',
				pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) },
			usetime = 5000,
		},
	},

	['jogurt'] = { -- Carbonized syrup is good for the soul
		label = 'Jogurt',
		weight = 350,
		stack = true,
		close = true,
		description = "Frisch gemolken woher sag ich aber nicht.",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_sodacan_01b',
				pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) },
			usetime = 5000,
		},
	},

	['cockta'] = { -- Carbonized syrup is good for the soul
		label = 'Cockta',
		weight = 350,
		stack = true,
		close = true,
		description = "Cockta ist da",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_sodacan_01b',
				pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) },
			usetime = 5000,
		},
	},

	['skycola'] = {
		label = 'Sky Cola',
		weight = 350,
		stack = true,
		close = true,
		description = "warum normale cola wenn SkyCola",
		client = {
			status = { thirst = 210000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'ng_proc_sodacan_01b',
				pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) },
			usetime = 5000,
		},
	},


	-- ======================================================================
	-- Casino-Verzehr (10)
	-- ======================================================================

	['casino_beer'] = {
		label = 'Casino beer',
		weight = 0,
		client = {
			status = { drunk = 200000 },
			anim = 'drink',
			prop = 'beer',
			usetime = 2500,
			cancel = false,
		},
		stack = true,
		close = true,
		description = 'Das Bier für Gewinner!'
	},

	['casino_burger'] = {
		label = 'Casino burger',
		weight = 0,
		client = {
			status = { hunger = 180000 },
			anim = 'eating',
			prop = 'burger',
			usetime = 2500,
		},
		stack = true,
		close = true,
		description = 'Der Burger für Gewinner!'
	},

	['casino_coffee'] = {
		label = 'Casino coffee',
		weight = 0,
		client = {
			status = { thirst = 200000 },
			anim = 'drink',
			prop = 'coffee',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'Der Kaffee für alle die nicht weg wollen'
	},

	['casino_coke'] = {
		label = 'Casino kofola',
		weight = 0,
		client = {
			status = { thirst = 250000 },
			anim = 'drink',
			prop = 'cola',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'Die Cola die dich Wach hält'
	},

	['casino_donut'] = {
		label = 'Casino donut',
		weight = 0,
		client = {
			status = { hunger = 100000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = true,
		close = true,
		description = 'Der Lieblingssnack der Casino Cops!'
	},

	['casino_ego_chaser'] = {
		label = 'Casino ego chaser',
		weight = 0,
		client = {
			status = { hunger = 100000 },
			anim = 'eating',
			prop = 'choco',
			usetime = 2500,
		},
		stack = true,
		close = true,
		description = 'Der Powerriegel für die echten!'
	},

	['casino_luckypotion'] = {
		label = 'Casino lucky potion',
		weight = 0,
		client = {
			status = { thirst = 200000 },
			anim = 'drink',
			prop = 'water',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = nil
	},

	['casino_psqs'] = {
		label = 'Casino PS & GS',
		weight = 0,
		stack = true,
		close = true,
		description = nil
	},

	['casino_sandwitch'] = {
		label = 'Casino Sandwitch',
		weight = 0,
		client = {
			status = { hunger = 150000 },
			anim = 'eating',
			prop = 'sandwich',
			usetime = 2500,
		},
		stack = true,
		close = true,
		description = 'Immerhin besser als die von der Tanke'
	},

	['casino_sprite'] = {
		label = 'Casino Sprite',
		weight = 0,
		client = {
			status = { thirst = 250000 },
			anim = 'drink',
			prop = 'cola',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'Die Sprite wo man nicht so oft aufs Klo muss'
	},


	-- ======================================================================
	-- Essensrationen (MRE) (13)
	-- ======================================================================

	['mre_1'] = {
		label = 'MRE-001',
		weight = 3500,
		stack = false,
		close = false,
		description = "Contains: Meal, Side, Bread, Dessert",
	},

	['mre_2'] = {
		label = 'MRE-002',
		weight = 3500,
		stack = false,
		close = false,
		description = "Contains: Meal, Side, Bread, Dessert",
	},

	['mre_3'] = {
		label = 'MRE-003',
		weight = 3500,
		stack = false,
		close = false,
		description = "Contains: Meal, Side, Bread, Dessert",
	},

	['mre_4'] = {
		label = 'MRE-004',
		weight = 3500,
		stack = false,
		close = false,
		description = "Contains: Meal, Side, Bread, Dessert",
	},

	['mre_5'] = {
		label = 'MRE-005',
		weight = 3500,
		stack = false,
		close = false,
		description = "Contains: Meal, Side, Bread, Dessert",
	},

	['mre_chilimac'] = {
		label = 'MRE - Chili Mac',
		weight = 1250,
		stack = true,
		close = true,
		description = "Meal-ready-to-eat",
		client = {
			status = { hunger = 250000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_fa_tincorn',
				pos = vec3(-0.01, -0.01, 0.01), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['mre_beefstew'] = {
		label = 'MRE - Beef Stew',
		weight = 1250,
		stack = true,
		close = true,
		description = "Meal-ready-to-eat",
		client = {
			status = { hunger = 250000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_fa_tincorn',
				pos = vec3(-0.01, -0.01, 0.01), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['mre_chkenchilada'] = {
		label = 'MRE - Chkn Enchiladas',
		weight = 1250,
		stack = true,
		close = true,
		description = "Meal-ready-to-eat",
		client = {
			status = { hunger = 250000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_fa_tincorn',
				pos = vec3(-0.01, -0.01, 0.01), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['mre_veggieomelet'] = {
		label = 'MRE - Veggie Omelet',
		weight = 1250,
		stack = true,
		close = true,
		description = "Meal-ready-to-eat",
		client = {
			status = { hunger = 250000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_fa_tincorn',
				pos = vec3(-0.01, -0.01, 0.01), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['mre_chknking'] = {
		label = 'MRE - Chicken-a-la-king',
		weight = 1250,
		stack = true,
		close = true,
		description = "Meal-ready-to-eat",
		client = {
			status = { hunger = 250000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_fa_tincorn',
				pos = vec3(-0.01, -0.01, 0.01), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['mre_tmsoup'] = {
		label = 'MRE Tom. soup',
		weight = 1250,
		stack = true,
		close = true,
		description = "Standard military side soup",
		client = {
			status = { hunger = 250000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_fa_tintomsoup',
				pos = vec3(-0.01, -0.01, 0.01), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['mre_corn'] = {
		label = 'MRE Canned Corn',
		weight = 1250,
		stack = true,
		close = true,
		description = "Standard military side dish",
		client = {
			status = { hunger = 250000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_fa_tincorn',
				pos = vec3(-0.01, -0.01, 0.01), rot = vec3(1.0, 5.0, -182.5) },
			usetime = 7500,
		},
	},

	['mre_bread'] = {
		label = 'MRE Bread',
		weight = 1250,
		stack = true,
		close = true,
		description = "Standard military bread",
		client = {
			status = { hunger = 250000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			prop = { model = 'v_res_fa_bread03',
				bone = 18905,
				pos = vec3(0.14, 0.03, 0.01),
				rot = vec3(85.0, 70.0, -203.0) },
			usetime = 7500,
		},
	},


	-- ======================================================================
	-- Tabak, Shisha & Vape (42)
	-- ======================================================================

	['tobacco'] = {
		label = 'Tabbak',
		weight = 1,
		stack = true,
		close = true,
		description = nil
	},

	['lighter'] = {
		label = 'Lighter',
		weight = 100,
		stack = true,
		close = true,
		description = 'Used to ignite vehicles or configured props'
	},

	['cigarett'] = {
		label = 'Zigarette',
		weight = 10,
		stack = true,
		close = true,
		description = 'Rauchen ist Ungesund!!'
	},

	['cigarette'] = {
		label = 'Cigarette',
		weight = 20,
		stack = true,
		close = true,
		description = 'Prison trade item'
	},

	['redwoods'] = {
		label = 'Redwoods',
		weight = 0,
		stack = false,
		close = true,
		description = 'Pack of Original Red Wood Killer Cigarettes',
		consume = 0,
		client = {
			status = { stress = -100000 },
			anim = { dict = 'amb@world_human_aa_smoke@male@idle_a', clip = 'idle_c', flag = 49 },
			prop = { model = 'bzzz_cigarpack_cig002',
				pos = { x = 0.00, y = 0.0, z = -0.00},
				rot = { x = 0.0, y = 0.0, z = 0.0},
				bone = 28422 },
			usetime = 15000,
		},
		buttons = {
			{
				label = 'Remove Cigarette',
				action = function(slot)
					TriggerServerEvent('gr8_stuff:item:removeCig', slot, {indent=true})
				end
			},
		}
	},

	['cigar'] = { -- social item that causes slight damage to health
		label = 'Cigar',
		weight = 115,
		description = "These REALLY aren't good for you, but fuck it",
		client = {
			anim = { dict = 'amb@world_human_aa_smoke@male@idle_a', clip = 'idle_c', flag = 49 },
			prop = { model = 'bzzz_cigarpack_cig001',
				pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 180.0, 0.0), bone = 28422 },
			disable = { move = false, car = false, combat = true },
			usetime = 15000,
		}
	},

	['cig_redwood'] = {
		label = 'MBA Ticket: Standard',
		weight = 500,
		stack = false,
		degrade = 2,
		consume = 1,
		description = "Standard seating close to the arena",
	},

	['veloro_pack'] = {
		label = 'Veloro Zigaretten',
		weight = 200,
		stack = false, -- wichtig wegen durability!
		close = true,
		description = 'Eine Packung mit 20 Zigaretten',
		durability = 20, -- 20 Nutzungen = 20 Zigaretten
		client = {
			event = 'cigarettes:usePack'
		}
	},

	['veloro_cigarette'] = {
		label = 'Veloro Zigarette',
		weight = 10,
		stack = true,
		close = true,
		description = 'Nimm das was dich Umbringt',
		client = {
			event = 'cigarettes:smoke'
		}
	},

	['shisha_charcoal_box'] = {
		label = 'Shisha Charcoal',
		weight = 200,
		stack = true,
		close = true,
	},

	['shisha_tobacco_apple'] = {
		label = 'Apple Shisha Tobacco',
		weight = 50,
		stack = true,
		close = true,
	},

	['shisha_tobacco_blueberry'] = {
		label = 'Blueberry Shisha Tobacco',
		weight = 50,
		stack = true,
		close = true,
	},

	['shisha_tobacco_lemon'] = {
		label = 'Lemon Shisha Tobacco',
		weight = 50,
		stack = true,
		close = true,
	},

	['shisha_tobacco_mint'] = {
		label = 'Mint Shisha Tobacco',
		weight = 50,
		stack = true,
		close = true,
	},

	['shisha_tobacco_orange'] = {
		label = 'Orange Shisha Tobacco',
		weight = 50,
		stack = true,
		close = true,
	},

	['shisha_tobacco_strawberry'] = {
		label = 'Strawberry Shisha Tobacco',
		weight = 50,
		stack = true,
		close = true,
	},

	['shisha_tobacco_vanilla'] = {
		label = 'Vanilla Shisha Tobacco',
		weight = 50,
		stack = true,
		close = true,
	},

	['shisha_tobacco_watermelon'] = {
		label = 'Watermelon Shisha Tobacco',
		weight = 50,
		stack = true,
		close = true,
	},

	['shisha_0'] = {
		label = 'Shisha (Blue)',
		weight = 1500,
		stack = true,
		close = true,
	},

	['shisha_1'] = {
		label = 'Shisha (Red)',
		weight = 1500,
		stack = true,
		close = true,
	},

	['shisha_2'] = {
		label = 'Shisha (Pink)',
		weight = 1500,
		stack = true,
		close = true,
	},

	['shisha_3'] = {
		label = 'Shisha (Green)',
		weight = 1500,
		stack = true,
		close = true,
	},

	['shisha_4'] = {
		label = 'Shisha (Yellow)',
		weight = 1500,
		stack = true,
		close = true,
	},

	['shisha_5'] = {
		label = 'Shisha (Gray)',
		weight = 1500,
		stack = true,
		close = true,
	},

	['eliquid_box_apple'] = {
		label = 'Apple E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_blueberry'] = {
		label = 'Blueberry E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_cherry'] = {
		label = 'Cherry E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_ecola'] = {
		label = 'E-Cola E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_grape'] = {
		label = 'Grape E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_lemon'] = {
		label = 'Lemon E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_mint'] = {
		label = 'Mint E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_orange'] = {
		label = 'Orange E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_peach'] = {
		label = 'Peach E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_strawberry'] = {
		label = 'Strawberry E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_vanilla'] = {
		label = 'Vanilla E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['eliquid_box_watermelon'] = {
		label = 'Watermelon E-Liquid Box',
		weight = 200,
		stack = true,
		close = true,
	},

	['cigarette_redwood'] = {
		label = 'Redwood Cigarette',
		weight = 20,
		stack = true,
		close = true,
	},

	['cigarette_debonair'] = {
		label = 'Debonair Cigarette',
		weight = 20,
		stack = true,
		close = true,
	},

	['cigar_estancia'] = {
		label = 'Estancia Cigar',
		weight = 30,
		stack = true,
		close = true,
	},

	['cigarette_redwood_pack'] = {
		label = 'Redwood Pack',
		weight = 120,
		stack = true,
		close = true,
	},

	['cigarette_debonair_pack'] = {
		label = 'Debonair Pack',
		weight = 120,
		stack = true,
		close = true,
	},

	['cigar_estancia_pack'] = {
		label = 'Estancia Pack',
		weight = 160,
		stack = true,
		close = true,
	},


	-- ======================================================================
	-- Kleidung & Accessoires (23)
	-- ======================================================================

	['skateboard'] = {
		label = 'Skateboard',
		weight = 1000,
		stack = false,
		close = true,
		description = nil
	},

	['snowboard'] = {
		label = 'Snowboard',
		weight = 1000,
		stack = false,
		close = true,
		description = nil
	},

	['clothe'] = {
		label = 'Kleidung',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['frisbee'] = {
		label = 'Frisbee',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['clothing_bag'] = { -- If you aren't using NPWD, remove the client section of this item
		label = 'Clothing Bag',
		weight = 3250,
		description = "For changing your outfit on the fly",
		stack = false,
		consume = 1,
		client = {
			--anim = { dict = 'missheistdockssetup1clipboard@idle_a', clip = 'idle_a', flag = 49 },
			--prop = { model = 'prop_rolled_sock_02',
			--pos = vec3(-0.14, -0.14, -0.08), rot = vec3(-50.0, -50.0, 0.0) },
			disable = { move = true, car = true, combat = true },
			--usetime = 2500,
		}
	},

	['dildo1'] = {
		label = '10cm Dildo',
		weight = 100,
		stack = false,
		close = true,
		consume = 0, -- wird beim Benutzen NICHT verbraucht
		description = "Für die kleinen dinge im Leben",
		client = { event = 'fun_items:dildo1' }, -- Emote + ggf. Schaden: siehe Ressource fun_items
	},

	['dildo2'] = {
		label = '20cm Dildo',
		weight = 200,
		stack = false,
		close = true,
		consume = 0, -- wird beim Benutzen NICHT verbraucht
		description = "Für das Harte Erlebnis, damit der schlag ins Gesicht nicht das einzige harte war",
		client = { event = 'fun_items:dildo2' }, -- Emote + ggf. Schaden: siehe Ressource fun_items
	},

	['dildo3'] = {
		label = '30cm Dildo',
		weight = 300,
		stack = false,
		close = true,
		consume = 0, -- wird beim Benutzen NICHT verbraucht
		description = "30 Zentimeter pure Verzweiflung aus Silikon. Ideal für einsame Nächte, schlechte Entscheidungen oder sehr Verstörende Verhöre",
		client = { event = 'fun_items:dildo3' }, -- Emote + ggf. Schaden: siehe Ressource fun_items
	},

	['dildo4'] = {
		label = '40cm Dildo',
		weight = 400,
		stack = false,
		close = true,
		consume = 0, -- wird beim Benutzen NICHT verbraucht
		description = "Hat mehr Leute Zerstört als die Wirtschaftskrise",
		client = { event = 'fun_items:dildo4' }, -- Emote + ggf. Schaden: siehe Ressource fun_items
	},

	['dildo5'] = {
		label = '50cm Dildo',
		weight = 500,
		stack = false,
		close = true,
		consume = 0, -- wird beim Benutzen NICHT verbraucht
		description = "Black feels Better",
		client = { event = 'fun_items:dildo5' }, -- Emote + ggf. Schaden: siehe Ressource fun_items
	},

	-- ---------------- Spaß-Items ----------------
	['used_condom'] = {
		label = 'Benutztes Kondom',
		weight = 10,
		stack = true,
		close = true,
		description = 'Bereits benutzt. Essbar, aber definitiv keine gute Idee.',
		client = {
			status = { hunger = 10000 },
			anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
			usetime = 3000,
			notification = 'Du hast ein benutztes Kondom gegessen... warum?',
		},
	},

	['bull_milk'] = {
		label = 'Bullen Milch',
		weight = 350,
		stack = true,
		close = true,
		description = 'Das Sperma der männlichen Kuh',
		client = {
			status = { thirst = 150000 },
			anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
			prop = { model = 'v_res_tt_milk',
				bone = 18905,
				pos = vec3(0.10, 0.008, 0.070),
				rot = vec3(240.0, -60.0, 0.0) },
			usetime = 5000,
			notification = 'Du hast Bullenmilch getrunken. Das war ein Fehler.',
		},
	},

	['paint_white'] = {
		label = 'white',
		weight = 10,
		stack = true,
		close = true,
	},

	['paint_red'] = {
		label = 'red',
		weight = 10,
		stack = true,
		close = true,
	},

	['paint_pink'] = {
		label = 'pink',
		weight = 10,
		stack = true,
		close = true,
	},

	['paint_blue'] = {
		label = 'blue',
		weight = 10,
		stack = true,
		close = false,
	},

	['paint_yellow'] = {
		label = 'yellow',
		weight = 10,
		stack = true,
		close = false,
	},

	['paint_green'] = {
		label = 'green',
		weight = 10,
		stack = true,
		close = false,
	},

	['paint_orange'] = {
		label = 'orange',
		weight = 10,
		stack = true,
		close = false,
	},

	['paint_brown'] = {
		label = 'brown',
		weight = 10,
		stack = true,
		close = false,
	},

	['paint_purple'] = {
		label = 'purple',
		weight = 10,
		stack = true,
		close = false,
	},

	['paint_grey'] = {
		label = 'grey',
		weight = 10,
		stack = true,
		close = false,
	},

	['paint_black'] = {
		label = 'black',
		weight = 10,
		stack = true,
		close = false,
	},

	['backpack'] = {
		label = 'Backpack',
		weight = 220,
		stack = false,
		consume = 0,
		client = {
			export = 'wasabi_backpack.openBackpack'
		}
	},

	['clothes_pack'] = {
		label = 'Kleidungspaket',
		weight = 2000,
		stack = true,
		close = true,
		description = 'Lieferung für Bekleidungsgeschäfte.'
	},


	-- ======================================================================
	-- Möbel, Garten, Camping & Deko (34)
	-- ======================================================================

	['kochtopf'] = {
		label = 'Kochtopf',
		weight = 300,
		stack = true,
		description = 'Kann fürs Kochen benutzt werden',
		client = {
			export = 'ms_crafting.cook',
		},
	},

	['pfanne'] = {
		label = 'Pfanne',
		weight = 300,
		stack = true,
		description = 'Kann fürs Braten benutzt werden',
		client = {
			export = 'ms_crafting.cook',
		},
	},

	['glasflasche'] = {
		label = 'Glasflasche',
		weight = 50,
		stack = true,
		close = true,
		description = nil
	},

	['flaschenkiste'] = {
		label = 'Flaschenkiste',
		weight = 200,
		stack = true,
		close = true,
		description = nil
	},

	['milcheimer'] = {
		label = 'Milcheimer',
		weight = 500,
		stack = true,
		close = true,
		description = 'Frische Milch'
	},

	['jackolantern'] = {
		label = 'Kürbiseimer 2024',
		weight = 500,
		stack = false,
		close = true,
		description = "Ein Andenken an Halloween 2024",
		--[[
		client = {
		export = 'rlo_halloween_candyscript.usePumpkin',
		}
		--]]
	},

	['candyghosts'] = {
		label = 'Schokogeister',
		weight = 150,
		degrade = 120,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		stack = true,
		description = 'Special Halloween 2024',
	},

	['candygreen'] = {
		label = 'Grüne Schokolade',
		degrade = 120,
		client = {
			status = { hunger = 200000 },
			anim = 'eating',
			prop = 'cupcake',
			usetime = 2500,
		},
		weight = 150,
		stack = true,
		description = 'Special Halloween 2024',
	},

	['xmascookie'] = {
		label = 'Christmas Cookie',
		weight = 100,
		client = {
			status = { hunger = 100000 },
			anim = 'eating',
			usetime = 2500,
		},
		stack = true,
		close = true,
		description = nil
	},

	['xmascookie2'] = {
		label = 'Christmas Cookie',
		weight = 100,
		client = {
			status = { hunger = 100000 },
			anim = 'eating',
			usetime = 2500,
		},
		stack = true,
		close = true,
		description = nil
	},

	['xmascookie3'] = {
		label = 'Christmas Cookie',
		weight = 100,
		client = {
			status = { hunger = 100000 },
			anim = 'eating',
			usetime = 2500,
		},
		stack = true,
		close = true,
		description = nil
	},

	['candycock'] = {
		label = 'Christmas Cocktail',
		weight = 250,
		degrade = 1440,
		client = {
			status = { drunk = 200000 },
			anim = 'drink',
			prop = 'xmas',
			usetime = 2500,
			cancel = true,
		},
		stack = true,
		close = true,
		description = 'MHD: 24 Stunden'
	},

	['gazebo_1'] = {
		label = 'Pavillon',
		weight = 5000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "gazebo_1",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['gazebo_3'] = {
		label = 'Pavillon',
		weight = 5000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "gazebo_3",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['tent_1'] = {
		label = 'Zelt',
		weight = 2000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "tent_1",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['tent_2'] = {
		label = 'Zelt',
		weight = 2000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "tent_2",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['box'] = {
		label = 'Kiste',
		weight = 10,
		stack = false,
		description = 'Mit dieser Kiste kannst du deine Gegenstände wieder einsammeln',
        client = {
			export = 'ms_inventoryprops.removeinvprop',
        },
	},

	['chair_1'] = {
		label = 'Stuhl',
		weight = 1500,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "chair_1",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['chair_2'] = {
		label = 'Stuhl',
		weight = 1500,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "chair_2",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['chair_3'] = {
		label = 'Stuhl',
		weight = 1500,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "chair_3",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['gartenstuhl'] = {
		label = 'Stuhl',
		weight = 1500,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "gartenstuhl",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['aufklapptisch'] = {
		label = 'Tisch',
		weight = 2000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "aufklapptisch",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['bbq1'] = {
		label = 'Grill',
		weight = 2000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "bbq1",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['bbq2'] = {
		label = 'Grill',
		weight = 2000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "bbq2",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['burgerstand'] = {
		label = 'Burgerstand',
		weight = 7000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "burgerstand",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['hotdogstand'] = {
		label = 'Hotdogstand',
		weight = 7000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "hotdogstand",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['foodvan'] = {
		label = 'Großer Stand',
		weight = 10000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "foodvan",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['gartenschirm'] = {
		label = 'Gartenschirm',
		weight = 500,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "gartenschirm",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['gartenliege'] = {
		label = 'Liege',
		weight = 1500,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "gartenliege",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['gartentisch'] = {
		label = 'Tisch',
		weight = 2000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "gartentisch",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['schirmtisch'] = {
		label = 'Tisch mit Schirm',
		weight = 2100,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "schirmtisch",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['biertisch'] = {
		label = 'Biertisch',
		weight = 2000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "biertisch",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['flattv'] = {
		label = 'Flatscreen TV',
		weight = 3000,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "flattv",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['fireplace'] = {
		label = 'Feuerstelle',
		weight = 500,
		stack = false,
		close = true,
		description = 'Benötigt eine Kiste um es wieder abzubauen',
        client = {
            prop = "fireplace",
			export = 'ms_inventoryprops.spawninvprop',
        },
	},

	['ssign'] = {
		label = 'Tempolimit Schild',
		weight = 1500,
		stack = false,
		close = true,
		description = 'Tempolimit ist fuer Fahranfänger',
        client = {
            prop = "Strassenschild",
			export = 'ms_inventoryprops.spawninvprop',
        },
        },

	-- ======================================================================
	-- Fahrzeugzubehör & Sonstige Ausrüstung (6)
	-- ======================================================================

	['racing_gps'] = {
		label = 'Racing GPS'
	},

	['binoculars'] = {
		label = 'Fernglas',
		weight = 250,
		stack = true,
		close = true,
		description = nil
	},

	['single_nossystem'] = {
    label = '1-Bottle NOS Rack',
    weight = 5000,
    stack = true,
    close = true,
    description = 'Single bottle mounting rack. Requires welding into chassis.'
},

	['dual_nossystem'] = {
    label = '2-Bottle NOS Rack',
    weight = 7500,
    stack = true,
    close = true,
    description = 'Dual bottle mounting rack. Requires welding into chassis.'
},

	['nos_bottle'] = {
    label = 'Nitrous Cylinder',
    weight = 3000,
    stack = true,
    close = true,
    description = 'Pressurized nitrous oxide cylinder.'
},

	['nos_elite_bottle'] = {
    label = 'Elite Cylinder',
    weight = 3500,
    stack = true,
    close = true,
    description = 'High-capacity elite nitrous cylinder.'
},

['chip1'] = {
    label = 'Tuningchip Stage 1',
    description = 'Software-Optimierung. An der Motorhaube einbauen.',
    weight = 100,
    stack = false,
    close = true,
    client = { export = 'T-Chip.chip1' }
},

['chip2'] = {
    label = 'Tuningchip Stage 2',
    description = 'Optimierung für Downpipe & Ladeluftkühler. An der Motorhaube einbauen.',
    weight = 100,
    stack = false,
    close = true,
    client = { export = 'T-Chip.chip2' }
},

['chip3'] = {
    label = 'Tuningchip Stage 3',
    description = 'Kennfeld für größeren Lader. An der Motorhaube einbauen.',
    weight = 100,
    stack = false,
    close = true,
    client = { export = 'T-Chip.chip3' }
},

['chip4'] = {
    label = 'Tuningchip Stage 4',
    description = 'Rennsport-Kennfeld. An der Motorhaube einbauen.',
    weight = 100,
    stack = false,
    close = true,
    client = { export = 'T-Chip.chip4' }
},

	-- ======================================================================
	-- Gefängnis- & Crafting-Schrott (2)
	-- ======================================================================

	['jail_mull'] = {
		label = 'Müll',
		weight = 10,
		stack = true,
		close = true,
		description = 'Kann gegen Geld eingetauscht werden'
	},

	['jail_scherben'] = {
		label = 'Scherben',
		weight = 10,
		stack = true,
		close = true,
		description = 'Nur Müll oder doch verwendbar?'
	},


	-- ======================================================================
	-- Müll & Verbrauchsmaterial (9)
	-- ======================================================================

	['shaker'] = {
		label = 'Shaker',
		weight = 300,
		stack = true,
		close = true,
		description = nil
	},

	['icecube'] = {
		label = 'Eiswürfel',
		weight = 5,
		stack = true,
		close = true,
		description = nil
	},

	['taschentuch'] = {
		label = 'Taschentuch',
		weight = 20,
		client = {
			anim = 'eating',
			usetime = 800,
		},
		stack = true,
		close = true,
		description = 'Dont Cry'
	},

	['plastikmull'] = {
		label = 'Plastikmüll',
		weight = 10,
		stack = true,
		close = false,
		description = nil
	},

	['paperbag'] = {
		label = 'Papiersack',
		weight = 10,
		stack = true,
		close = false,
		consume = 0
	},

	['garbage'] = {
		label = 'Müll',
		weight = 10,
		stack = true,
		close = false,
		description = nil
	},

	['abfall'] = {
		label = 'Bio Abfall',
		weight = 10,
		stack = true,
		close = false,
		description = nil
	},

	['dingus'] = { -- idea: Player uses item to show badge prop
		label = 'Dingus',
		weight = 6969,
		consume = 0,
		description = "Oh man, what a dingus, just Look at em",
		client = {
			anim = { dict = 'paper_1_rcm_alt1-8', clip = 'player_one_dual-8', flag = 49 },
			prop = { model = 'dingus', -- need badge props repo
				pos = vec3(0.13, 0.023, -0.04), rot = vec3(-90.0, -180.0, 300.0), bone = 28422 },
			disable = { move = false, car = false, combat = false },
			usetime = 5000,
		}
	},

	['feet2'] = {
		label = 'Zombie Füße',
		weight = 100,
		stack = true,
		close = true,
		description = nil
	},

['zip_ties'] = {
    label = 'Kabelbinder',
    weight = 40,
    stack = true,
    close = true,
    description = 'Einweg-Fessel. Lässt sich mit Messer oder Schere durchschneiden.',
},

['knife'] = {
    label = 'Messer',
    weight = 300,
    stack = true,
    close = true,
    description = 'Schneidet Kabelbinder durch (wird nicht verbraucht).',
},

['scissors'] = {
    label = 'Schere',
    weight = 150,
    stack = true,
    close = true,
    description = 'Schneidet Kabelbinder durch (wird nicht verbraucht).',
},

['leg_cuffs'] = {
    label = 'Fußfesseln',
    weight = 800,
    stack = false,
    close = true,
    description = 'Fußfesseln mit GPS-Sender (10 Minuten Ortung).',
},

['head_bag'] = {
    label = 'Kopfbeutel',
    weight = 120,
    stack = true,
    close = true,
    description = 'Nimmt dem Träger die Sicht.',
},

['gag_tape'] = {
    label = 'Klebeband',
    weight = 60,
    stack = true,
    close = true,
    description = 'Zum Zukleben des Mundes.',
},

['notepad'] = {
    label = 'Notizblock',
    weight = 150,
    stack = false,
    close = true,
    description = 'Zum Ausstellen von Rechnungen (50 Nutzungen).',
},

['empty_notebook'] = {
    label = 'Leeres Notizbuch',
    weight = 100,
    stack = true,
    close = true,
    description = 'Alle Seiten sind voll.',
},

['receipt_paper'] = {
    label = 'Rechnung / Quittung',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'Eine Rechnung. Benutzen zum Ansehen und Bezahlen.',
    client = { export = 'ms_core.useReceipt' },
},


	["0_blue_dream_seed"] = {
		label = "Blue Dream",
		weight = 1,
		stack = true,
		close = true,
	},

	["0_mountain_coca_seed"] = {
		label = "Mountain Coca",
		weight = 1,
		stack = true,
		close = true,
	},

	["0_og_kush_seed"] = {
		label = "OG Kush Seeds (Configuration)",
		weight = 1,
		stack = true,
		close = true,
	},

	["0_white_widow_seed"] = {
		label = "White Widow Seeds (Configuration)",
		weight = 1,
		stack = true,
		close = true,
	},

	["advanced_lockpick"] = {
		label = "Advanced Lockpick",
		weight = 1,
		stack = true,
		close = true,
	},

	["airfilter"] = {
		label = "Air Filter",
		weight = 1,
		stack = true,
		close = true,
	},

	["aluminum"] = {
		label = "Aluminium",
		weight = 100,
		stack = true,
		close = true,
	},

	["aluminumoxide"] = {
		label = "Aluminium Powder",
		weight = 100,
		stack = true,
		close = true,
	},

	["amoxicillin"] = {
		label = "Amoxicillin",
		weight = 1,
		stack = true,
		close = true,
	},

	["antilagflash"] = {
		label = "Anti-Lag-Flash",
		weight = 1,
		stack = true,
		close = true,
	},

	["armor_plating"] = {
		label = "Armor Plating",
		weight = 20000,
		stack = true,
		close = true,
	},

	["aspirin"] = {
		label = "Aspirin",
		weight = 1,
		stack = true,
		close = true,
	},

	["baseraidkit"] = {
		label = "Base Raid Kit",
		weight = 1,
		stack = true,
		close = true,
	},

	["beamer"] = {
		label = "Beamer",
		weight = 3,
		stack = true,
		close = true,
	},

	["beamer_remote"] = {
		label = "Beamer-Fernbedienung",
		weight = 1,
		stack = true,
		close = true,
	},

	["blank_plate"] = {
		label = "Blank Plate",
		weight = 500,
		stack = true,
		close = true,
	},

	["blood_100"] = {
		label = "Blood (100ml)",
		weight = 1,
		stack = true,
		close = true,
	},

	["blood_1000"] = {
		label = "Blood (1000ml)",
		weight = 1,
		stack = true,
		close = true,
	},

	["blood_250"] = {
		label = "Blood (250ml)",
		weight = 1,
		stack = true,
		close = true,
	},

	["blood_500"] = {
		label = "Blood (500ml)",
		weight = 1,
		stack = true,
		close = true,
	},

	["blood_750"] = {
		label = "Blood (750ml)",
		weight = 1,
		stack = true,
		close = true,
	},

	["pistol_ammo"] = {
		label = "Pistol ammo",
		weight = 200,
		stack = true,
		close = true,
	},

	["plate_printer"] = {
		label = "Plate Printer",
		weight = 3000,
		stack = true,
		close = true,
	},

	["plate_scanner"] = {
		label = "Plate Scanner",
		weight = 1200,
		stack = true,
		close = true,
	},

	["pl_drill"] = {
		label = "Drill",
		weight = 1,
		stack = true,
		close = true,
	},

	["pl_hackingdevice"] = {
		label = "Hacking Device",
		weight = 1,
		stack = true,
		close = true,
	},

	["pl_rope"] = {
		label = "Rope",
		weight = 1,
		stack = true,
		close = true,
	},

	["produce"] = {
		label = "Fresh Produce",
		weight = 1500,
		stack = true,
		close = true,
	},

	["propofol_100"] = {
		label = "Propofol 100ml",
		weight = 1,
		stack = true,
		close = true,
	},

	["propofol_250"] = {
		label = "Propofol 250ml",
		weight = 1,
		stack = true,
		close = true,
	},

	["repairkit"] = {
		label = "Repairkit",
		weight = 2500,
		stack = true,
		close = true,
	},

	["bluttestkit"] = {
		label = "Bluttest Kit",
		weight = 1,
		stack = true,
		close = true,
	},

	["body_kit"] = {
		label = "Body Kit",
		weight = 2500,
		stack = true,
		close = true,
	},

	["brakes"] = {
		label = "Brakes",
		weight = 5000,
		stack = true,
		close = true,
	},

	["brake_fluid"] = {
		label = "Brake Fluid",
		weight = 800,
		stack = true,
		close = true,
	},

	["sbftabletbroken"] = {
		label = "Broken Tablet",
		weight = 1,
		stack = true,
		close = true,
	},

	["schiene"] = {
		label = "Schiene",
		weight = 1,
		stack = true,
		close = true,
	},

	["schutzmaske"] = {
		label = "Schutzmaske",
		weight = 1,
		stack = true,
		close = true,
	},

	["cannabis"] = {
		label = "Cannabis",
		weight = 3,
		stack = true,
		close = true,
	},

	["carokit"] = {
		label = "Body Kit",
		weight = 3,
		stack = true,
		close = true,
	},

	["carotool"] = {
		label = "Tools",
		weight = 2,
		stack = true,
		close = true,
	},

	["slaughtered_chicken"] = {
		label = "Slaughtered chicken",
		weight = 1,
		stack = true,
		close = true,
	},

	["smg_ammo"] = {
		label = "SMG ammo",
		weight = 500,
		stack = true,
		close = true,
	},

	["snikkel_candy"] = {
		label = "Snikkel",
		weight = 100,
		stack = true,
		close = true,
	},

	["spark_plugs"] = {
		label = "Spark Plugs",
		weight = 400,
		stack = true,
		close = true,
	},

	["spraypaint"] = {
		label = "Spray Paint",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_black"] = {
		label = "Black Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_blue"] = {
		label = "Blue Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_free"] = {
		label = "Free Color Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_green"] = {
		label = "Green Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["chemicals"] = {
		label = "Industrial Chemicals",
		weight = 1000,
		stack = true,
		close = true,
	},

	["spraypaint_orange"] = {
		label = "Orange Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_pink"] = {
		label = "Pink Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_red"] = {
		label = "Red Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_violet"] = {
		label = "Violet Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_white"] = {
		label = "White Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["spraypaint_yellow"] = {
		label = "Yellow Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["chip_4"] = {
		label = "Tuning Chip Stufe 4",
		weight = 1,
		stack = true,
		close = true,
	},

	["sprayspongeerraser"] = {
		label = "Eraser Sponge",
		weight = 300,
		stack = true,
		close = true,
	},

	["clothes"] = {
		label = "Clothing",
		weight = 500,
		stack = true,
		close = true,
	},

	["stance_kit"] = {
		label = "Stance Kit",
		weight = 3000,
		stack = true,
		close = true,
	},

	["coca_leaf"] = {
		label = "Coca-Blaetter",
		weight = 1,
		stack = true,
		close = true,
	},

	["coffee"] = {
		label = "Coffee",
		weight = 200,
		stack = true,
		close = true,
	},

	["straightpipe"] = {
		label = "Straight Pipe",
		weight = 2,
		stack = true,
		close = true,
	},

	["surgical_kit"] = {
		label = "Surgical kit",
		weight = 1,
		stack = true,
		close = true,
	},

	["suspension"] = {
		label = "Suspension",
		weight = 12000,
		stack = true,
		close = true,
	},

	["crude_oil"] = {
		label = "Barrel of Crude Oil",
		weight = 5000,
		stack = true,
		close = true,
	},

	["defibrillator"] = {
		label = "Defibrillator",
		weight = 1,
		stack = true,
		close = true,
	},

	["traction_battery"] = {
		label = "Traction Battery",
		weight = 45000,
		stack = true,
		close = true,
	},

	["transmission"] = {
		label = "Transmission",
		weight = 35000,
		stack = true,
		close = true,
	},

	["desinfektionsmittel"] = {
		label = "Desinfektionsmittel",
		weight = 1,
		stack = true,
		close = true,
	},

	["desinfektionsspray"] = {
		label = "Desinfektionsspray",
		weight = 1,
		stack = true,
		close = true,
	},

	["tuning_usb"] = {
		label = "Tuning USB-Stick",
		weight = 1,
		stack = true,
		close = true,
	},

	["downpipe"] = {
		label = "Downpipe",
		weight = 2,
		stack = true,
		close = true,
	},

	["doxycyclin"] = {
		label = "Doxycyclin",
		weight = 1,
		stack = true,
		close = true,
	},

	["tv_remote"] = {
		label = "TV-Fernbedienung",
		weight = 1,
		stack = true,
		close = true,
	},

	["driftflash"] = {
		label = "Differential-Flash",
		weight = 1,
		stack = true,
		close = true,
	},

	["drift_tyres"] = {
		label = "Drift Tyres",
		weight = 15000,
		stack = true,
		close = true,
	},

	["vehicle_lights"] = {
		label = "Vehicle Lights",
		weight = 1500,
		stack = true,
		close = true,
	},

	["vehicle_wax"] = {
		label = "Vehicle Wax",
		weight = 500,
		stack = true,
		close = true,
	},

	["verband"] = {
		label = "Verband",
		weight = 1,
		stack = true,
		close = true,
	},

	["virustest"] = {
		label = "Virus Test",
		weight = 1,
		stack = true,
		close = true,
	},

	["vitamin_c"] = {
		label = "Vitamin C",
		weight = 1,
		stack = true,
		close = true,
	},

	["vitamin_d"] = {
		label = "Vitamin D",
		weight = 1,
		stack = true,
		close = true,
	},

	["washed_stone"] = {
		label = "Washed stone",
		weight = 1,
		stack = true,
		close = true,
	},

	["wash_sponge"] = {
		label = "Wash Sponge",
		weight = 200,
		stack = true,
		close = true,
	},

	["ecg_monitor"] = {
		label = "ECG Monitor",
		weight = 1,
		stack = true,
		close = true,
	},

	["ecurepair"] = {
		label = "ECU Reparatur-Kit",
		weight = 2,
		stack = true,
		close = true,
	},

	["ecustage1"] = {
		label = "ECU Stage 1",
		weight = 1,
		stack = true,
		close = true,
	},

	["ecustage2"] = {
		label = "ECU Stage 2",
		weight = 1,
		stack = true,
		close = true,
	},

	["ecustage3"] = {
		label = "ECU Stage 3",
		weight = 1,
		stack = true,
		close = true,
	},

	["ecu_tuning_kit"] = {
		label = "ECU Tuning Kit",
		weight = 2000,
		stack = true,
		close = true,
	},

	["elastic_bandage"] = {
		label = "Elastic bandage",
		weight = 1,
		stack = true,
		close = true,
	},

	["electronickit"] = {
		label = "Electronic Kit",
		weight = 100,
		stack = true,
		close = true,
	},

	["emergency_revive_kit"] = {
		label = "Emergency revive kit",
		weight = 1,
		stack = true,
		close = true,
	},

	["weapon_smg"] = {
		label = "SMG",
		weight = 1000,
		stack = true,
		close = true,
	},

	["weapon_sniperrifle"] = {
		label = "Sniper Rifle",
		weight = 1000,
		stack = true,
		close = true,
	},

	["weapon_snspistol"] = {
		label = "SNS Pistol",
		weight = 1000,
		stack = true,
		close = true,
	},

	["weapon_wrench"] = {
		label = "Wrench",
		weight = 1000,
		stack = true,
		close = true,
	},

	["endschalldaempfer"] = {
		label = "Endschalldämpfer",
		weight = 3,
		stack = true,
		close = true,
	},

	["engine"] = {
		label = "Engine",
		weight = 50000,
		stack = true,
		close = true,
	},

	["engine_coolant"] = {
		label = "Engine Coolant",
		weight = 1000,
		stack = true,
		close = true,
	},

	["engine_sound_kit"] = {
		label = "Engine Sound Kit",
		weight = 1500,
		stack = true,
		close = true,
	},

	["wheels"] = {
		label = "Wheels",
		weight = 15000,
		stack = true,
		close = true,
	},

	["whiskey"] = {
		label = "Whiskey",
		weight = 500,
		stack = true,
		close = true,
	},

	["epipen"] = {
		label = "EpiPen",
		weight = 1,
		stack = true,
		close = true,
	},

	["wine"] = {
		label = "Wine",
		weight = 300,
		stack = true,
		close = true,
	},

	["fake_plate_kit"] = {
		label = "Fake Plate Kit",
		weight = 900,
		stack = true,
		close = true,
	},

	["field_dressing"] = {
		label = "Field dressing",
		weight = 1,
		stack = true,
		close = true,
	},

	["fish"] = {
		label = "Fish",
		weight = 1,
		stack = true,
		close = true,
	},

	["fixkit"] = {
		label = "Repair Kit",
		weight = 3,
		stack = true,
		close = true,
	},

	["fix_kit"] = {
		label = "Fix Kit",
		weight = 2000,
		stack = true,
		close = true,
	},

	["fuel"] = {
		label = "Refined Fuel",
		weight = 1500,
		stack = true,
		close = true,
	},

	["gas_mask"] = {
		label = "Gas Mask",
		weight = 1,
		stack = true,
		close = true,
	},

	["gazbottle"] = {
		label = "Gas Bottle",
		weight = 2,
		stack = true,
		close = true,
	},

	["getriebeflash"] = {
		label = "Getriebe-Flash",
		weight = 1,
		stack = true,
		close = true,
	},

	["gipsverband"] = {
		label = "Gipsverband",
		weight = 1,
		stack = true,
		close = true,
	},

	["goldbar"] = {
		label = "Gold Bar",
		weight = 5,
		stack = true,
		close = true,
	},

	["goldenchain"] = {
		label = "Golden Chain",
		weight = 2,
		stack = true,
		close = true,
	},

	["grain"] = {
		label = "Sack of Grain",
		weight = 2000,
		stack = true,
		close = true,
	},

	["grape"] = {
		label = "Grape",
		weight = 100,
		stack = true,
		close = true,
	},

	["grapejuice"] = {
		label = "Grape Juice",
		weight = 200,
		stack = true,
		close = true,
	},

	["hustensaft"] = {
		label = "Hustensaft",
		weight = 1,
		stack = true,
		close = true,
	},

	["ifaks"] = {
		label = "ifaks",
		weight = 200,
		stack = true,
		close = true,
	},

	["impfstoff_grippe"] = {
		label = "Grippe Impfstoff",
		weight = 1,
		stack = true,
		close = true,
	},

	["impfstoff_pandemie"] = {
		label = "Pandemie Impfstoff",
		weight = 1,
		stack = true,
		close = true,
	},

	["industrial_graffiti_remover"] = {
		label = "Industrial Graffiti Remover",
		weight = 1000,
		stack = true,
		close = true,
	},

	["inverter"] = {
		label = "Power Inverter",
		weight = 9000,
		stack = true,
		close = true,
	},

	["jerry_can"] = {
		label = "Jerrycan 20L",
		weight = 20000,
		stack = true,
		close = true,
	},

	["kurkakola"] = {
		label = "Cola",
		weight = 500,
		stack = true,
		close = true,
	},

	["laborprobe"] = {
		label = "Laborprobe",
		weight = 1,
		stack = true,
		close = true,
	},

	["ladeluftkuehler"] = {
		label = "Ladeluftkühler",
		weight = 3,
		stack = true,
		close = true,
	},

	["weapon_pumpshotgun"] = {
		label = "Pump Shotgun",
		weight = 1000,
		stack = true,
		close = true,
	},

	["weapon_pistol"] = {
		label = "Pistol",
		weight = 1000,
		stack = true,
		close = true,
	},

	["weapon_militaryrifle"] = {
		label = "Military Rifle",
		weight = 1000,
		stack = true,
		close = true,
	},

	["ls_jackstand_alt"] = {
		label = "Jack Stand",
		weight = 4,
		stack = true,
		close = true,
	},

	["lug_wrench"] = {
		label = "Lug Wrench",
		weight = 2500,
		stack = true,
		close = true,
	},

	["weapon_machinepistol"] = {
		label = "Tec-9",
		weight = 1000,
		stack = true,
		close = true,
	},

	["manual_shifter"] = {
		label = "Schalthebel",
		weight = 2,
		stack = true,
		close = true,
	},

	["marijuana"] = {
		label = "Marijuana",
		weight = 2,
		stack = true,
		close = true,
	},

	["weapon_combatmg"] = {
		label = "Combat MG",
		weight = 1000,
		stack = true,
		close = true,
	},

	["weapon_carbinerifle"] = {
		label = "Carbine Rifle",
		weight = 1000,
		stack = true,
		close = true,
	},

	["weapon_assaultrifle"] = {
		label = "Assault Rifle",
		weight = 1000,
		stack = true,
		close = true,
	},

	["twerks_candy"] = {
		label = "Twerks",
		weight = 100,
		stack = true,
		close = true,
	},

	["turbo"] = {
		label = "Turbo Upgrade",
		weight = 4,
		stack = true,
		close = true,
	},

	["transmission_fluid"] = {
		label = "Transmission Fluid",
		weight = 1000,
		stack = true,
		close = true,
	},

	["mobile_dyno"] = {
		label = "Mobile Dyno",
		weight = 25000,
		stack = true,
		close = true,
	},

	["mobile_dyno_monitor"] = {
		label = "Dyno Monitor",
		weight = 5000,
		stack = true,
		close = true,
	},

	["tosti"] = {
		label = "Grilled Cheese Sandwich",
		weight = 200,
		stack = true,
		close = true,
	},

	["tavor"] = {
		label = "Tavor",
		weight = 1,
		stack = true,
		close = true,
	},

	["chip_1"] = {
		label = "Tuning Chip Stufe 1",
		weight = 1,
		stack = true,
		close = true,
	},

	["multivitamin"] = {
		label = "Multivitamin",
		weight = 1,
		stack = true,
		close = true,
	},

	["chip_2"] = {
		label = "Tuning Chip Stufe 2",
		weight = 1,
		stack = true,
		close = true,
	},

	["chip_3"] = {
		label = "Tuning Chip Stufe 3",
		weight = 1,
		stack = true,
		close = true,
	},

	["musicdesk1"] = {
		label = "Never gonna give you up",
		weight = 1,
		stack = true,
		close = true,
	},

	["musicdesk2"] = {
		label = "He´s a Pirate!",
		weight = 1,
		stack = true,
		close = true,
	},

	["musicdesk3"] = {
		label = "Ra-Ra-Rasputin!",
		weight = 1,
		stack = true,
		close = true,
	},

	["musicdesk4"] = {
		label = "Revenge!",
		weight = 1,
		stack = true,
		close = true,
	},

	["naloxon"] = {
		label = "Naloxon",
		weight = 1,
		stack = true,
		close = true,
	},

	["nasenspray"] = {
		label = "Nasenspray",
		weight = 1,
		stack = true,
		close = true,
	},

	["nitrous"] = {
		label = "Nitrous",
		weight = 1000,
		stack = true,
		close = true,
	},

	["nitro_kit"] = {
		label = "Nitro Kit",
		weight = 8000,
		stack = true,
		close = true,
	},

	["obdadapter"] = {
		label = "OBD Adapter",
		weight = 1,
		stack = true,
		close = true,
	},

	["catalytic_converter"] = {
		label = "Catalytic Converter",
		weight = 6000,
		stack = true,
		close = true,
	},

	["shotgun_ammo"] = {
		label = "Shotgun ammo",
		weight = 500,
		stack = true,
		close = true,
	},

	["oseltamivir"] = {
		label = "Oseltamivir",
		weight = 1,
		stack = true,
		close = true,
	},

	["rifle_ammo"] = {
		label = "Rifle ammo",
		weight = 1000,
		stack = true,
		close = true,
	},

	["spraypaint_lightblue"] = {
		label = "Light Blue Spray",
		weight = 500,
		stack = true,
		close = true,
	},

	["rgb_controller"] = {
		label = "RGB Controller",
		weight = 800,
		stack = true,
		close = true,
	},

	["packing_bandage"] = {
		label = "Packing bandage",
		weight = 1,
		stack = true,
		close = true,
	},

	["painkillers"] = {
		label = "Painkillers",
		weight = 0,
		stack = true,
		close = true,
	},

	["spraysponge"] = {
		label = "Spray Sponge",
		weight = 200,
		stack = true,
		close = true,
	},

	["paracetamol"] = {
		label = "Paracetamol",
		weight = 1,
		stack = true,
		close = true,
	},

	["petrol"] = {
		label = "Oil",
		weight = 1,
		stack = true,
		close = true,
	},

	["petrol_raffin"] = {
		label = "Processed oil",
		weight = 1,
		stack = true,
		close = true,
	},

	["phone"] = {
		label = "Phone",
		weight = 1,
		stack = false,
		close = true,
	},

	['simcard'] = {
		label = 'SIM-Karte',
		weight = 5,
		stack = false,
		close = true,
		description = 'SIM-Karte mit eigener Nummer. Im Handy unter Einstellungen > SIM & Mobilfunk einsetzen.',
		client = {
			image = 'sim_card.png',
		},
	},

	["sbftablet"] = {
		label = "Tablet",
		weight = 1,
		stack = true,
		close = true,
	},

	["tourniquet"] = {
		label = "Tourniquet",
		weight = 1,
		stack = true,
		close = true,
	},

	["testing_kit"] = {
		label = "Anbau-Scanner",
		weight = 1,
		stack = true,
		close = true,
	},

	["medikit"] = {
		label = "Medikit",
		weight = 2,
		stack = true,
		close = true,
	},

	["blindfold"] = {
		label = "Blindfold",
		weight = 1,
		stack = true,
		close = true,
	},

	["recovery_sling"] = {
		label = "Recovery Sling",
		weight = 1,
		stack = true,
		close = true,
	},

	["quickclot"] = {
		label = "Quickclot",
		weight = 1,
		stack = true,
		close = true,
	},

	["morphine"] = {
		label = "Morphine injector",
		weight = 1,
		stack = true,
		close = true,
	},

	["ibuprofen"] = {
		label = "Ibuprofen",
		weight = 1,
		stack = true,
		close = true,
	},

-------------------------------------------------------------------------------
-- WEIHNACHTS-EVENT ITEMS (FOOD, SWEETS & DRINKS FOR OX_INVENTORY)
-------------------------------------------------------------------------------

-- ==========================================
-- 1. SPEISEN & HAUPTGERICHTE (FOOD)
-- ==========================================

['christmas_roast'] = {
	label = 'Weihnachtsbraten',
	weight = 800,
	stack = true,
	close = true,
	description = 'Ein saftiger Festtagsbraten mit feiner Sauce.',
	client = {
		status = { hunger = 450000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
		prop = { model = `prop_cs_burger_01`, pos = vec3(0.02, 0.02, -0.02), rot = vec3(0.0, 0.0, 0.0) },
	}
},

['christmas_goose'] = {
	label = 'Festtagsgans',
	weight = 1200,
	stack = true,
	close = true,
	description = 'Traditionelle knusprige Gans mit Beilagen.',
	client = {
		status = { hunger = 550000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['rinderbraten'] = {
	label = 'Schmorbraten',
	weight = 850,
	stack = true,
	close = true,
	description = 'Zarter Rinderbraten in dunkler Rotweinsauce.',
	client = {
		status = { hunger = 500000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['weihnachtskarpfen'] = {
	label = 'Weihnachtskarpfen',
	weight = 750,
	stack = true,
	close = true,
	description = 'Traditionell gebackener Karpfen mit Kartoffelsalat.',
	client = {
		status = { hunger = 480000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['hirschgulasch'] = {
	label = 'Hirschgulasch',
	weight = 700,
	stack = true,
	close = true,
	description = 'Deftiges Wildgulasch mit Preiselbeeren.',
	client = {
		status = { hunger = 460000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['wuerstchen_kartoffelsalat'] = {
	label = 'Würstchen mit Kartoffelsalat',
	weight = 500,
	stack = true,
	close = true,
	description = 'Der Heiligabend-Klassiker.',
	client = {
		status = { hunger = 400000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['nut_roast'] = {
	label = 'Nussbraten (Vegan)',
	weight = 650,
	stack = true,
	close = true,
	description = 'Würziger Festtagsbraten aus Nüssen und Pilzen.',
	client = {
		status = { hunger = 420000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['raclette_plate'] = {
	label = 'Raclette-Pfännchen',
	weight = 350,
	stack = true,
	close = true,
	description = 'Geschmolzener Käse mit Kartoffeln und Schinken.',
	client = {
		status = { hunger = 350000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['fondue_bread'] = {
	label = 'Käsefondue-Brot',
	weight = 200,
	stack = true,
	close = true,
	description = 'In heißen Käse getunktes Brotstück.',
	client = {
		status = { hunger = 220000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['graved_lachs'] = {
	label = 'Lachshäppchen',
	weight = 180,
	stack = true,
	close = true,
	description = 'Beizlachs auf Honig-Senf-Dill-Sauce.',
	client = {
		status = { hunger = 200000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['feldsalat'] = {
	label = 'Festtagssalat',
	weight = 200,
	stack = true,
	close = true,
	description = 'Feldsalat mit Speckwürfeln und Walnüssen.',
	client = {
		status = { hunger = 150000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['rottkraut'] = {
	label = 'Rotkohl',
	weight = 300,
	stack = true,
	close = true,
	description = 'Würziger Rotkohl mit Apfelnote.',
	client = {
		status = { hunger = 150000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['knodel'] = {
	label = 'Kartoffelknödel',
	weight = 250,
	stack = true,
	close = true,
	description = 'Hausgemachte Semmel- oder Kartoffelknödel.',
	client = {
		status = { hunger = 200000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['baguette_garlic'] = {
	label = 'Kräuterbaguette',
	weight = 200,
	stack = true,
	close = true,
	description = 'Ofenfrisches Baguette mit Kräuterbutter.',
	client = {
		status = { hunger = 120000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

-- ==========================================
-- 2. DESSERTS & SÜSSIGKEITEN (SWEETS)
-- ==========================================

['bratapfel'] = {
	label = 'Bratapfel',
	weight = 250,
	stack = true,
	close = true,
	description = 'Gefüllter Apfel mit Rosinen, Nüssen und Vanillesauce.',
	client = {
		status = { hunger = 200000, thirst = 50000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['weihnachtstiramisu'] = {
	label = 'Spekulatius-Tiramisu',
	weight = 250,
	stack = true,
	close = true,
	description = 'Schichten aus Mascarpone, Zimt-Spekulatius und Kirschen.',
	client = {
		status = { hunger = 260000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['christstollen'] = {
	label = 'Christstollen',
	weight = 500,
	stack = true,
	close = true,
	description = 'Traditioneller Stollen mit Puderzucker und Rosinen.',
	client = {
		status = { hunger = 250000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['gingerbread'] = {
	label = 'Lebkuchen',
	weight = 100,
	stack = true,
	close = true,
	description = 'Süßer, würziger Weihnachtslebkuchen.',
	client = {
		status = { hunger = 80000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['spekulatius'] = {
	label = 'Spekulatius',
	weight = 150,
	stack = true,
	close = true,
	description = 'Knuspriges Gewürzgebäck.',
	client = {
		status = { hunger = 90000 },
	}
},

['zimtstern'] = {
	label = 'Zimtstern',
	weight = 50,
	stack = true,
	close = true,
	description = 'Nussiges Gebäck mit feinem Zimtgeschmack.',
	client = {
		status = { hunger = 60000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['vanillekipferl'] = {
	label = 'Vanillekipferl',
	weight = 50,
	stack = true,
	close = true,
	description = 'Zartes Mürbeteiggebäck mit Puderzucker.',
	client = {
		status = { hunger = 60000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['dominostein'] = {
	label = 'Dominostein',
	weight = 40,
	stack = true,
	close = true,
	description = 'Schichten aus Lebkuchen, Gelee und Marzipan.',
	client = {
		status = { hunger = 50000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['schokoweihnachtsmann'] = {
	label = 'Schokoweihnachtsmann',
	weight = 100,
	stack = true,
	close = true,
	description = 'Hohlfigur aus Vollmilchschokolade.',
	client = {
		status = { hunger = 120000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['gebrannte_mandeln'] = {
	label = 'Gebrannte Mandeln',
	weight = 150,
	stack = true,
	close = true,
	description = 'Karamellisierte Mandeln vom Weihnachtsmarkt.',
	client = {
		status = { hunger = 120000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['maroni'] = {
	label = 'Heiße Maronen',
	weight = 150,
	stack = true,
	close = true,
	description = 'Frisch geröstete Esskastanien.',
	client = {
		status = { hunger = 180000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['nussknacker_marzipan'] = {
	label = 'Marzipankartoffeln',
	weight = 120,
	stack = true,
	close = true,
	description = 'Kleine Kugeln aus feinstem Edelmarzipan mit Kakaopulver.',
	client = {
		status = { hunger = 110000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['pralinen_box'] = {
	label = 'Festtags-Pralinen',
	weight = 200,
	stack = true,
	close = true,
	description = 'Edle Schokoladenpralinen mit verschiedenen Cremefüllungen.',
	client = {
		status = { hunger = 180000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['schoko_fruchte'] = {
	label = 'Schoko-Erdbeerspieß',
	weight = 120,
	stack = true,
	close = true,
	description = 'Frische Erdbeeren überzogen mit knackiger Vollmilchschokolade.',
	client = {
		status = { hunger = 100000, thirst = 30000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['baumkuchen'] = {
	label = 'Baumkuchenspitzen',
	weight = 180,
	stack = true,
	close = true,
	description = 'Zarter Schichtenkuchen getaucht in dunkle Herrenschokolade.',
	client = {
		status = { hunger = 170000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

['churros_sugar'] = {
	label = 'Churros mit Zimtzucker',
	weight = 200,
	stack = true,
	close = true,
	description = 'Frisch frittierte Teiggebäck-Stangen in Zimt und Zucker gewälzt.',
	client = {
		status = { hunger = 210000 },
		anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger' },
	}
},

-- ==========================================
-- 3. ALKOHOLISCHE GETRÄNKE (ALCOHOLIC DRINKS)
-- ==========================================

['gluehwein'] = {
	label = 'Glühwein',
	weight = 400,
	stack = true,
	close = true,
	description = 'Heißer, gewürzter Rotwein gegen die Winterkälte.',
	client = {
		status = { thirst = 200000, inebriate = 100000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

['feuerzangenbowle'] = {
	label = 'Feuerzangenbowle',
	weight = 400,
	stack = true,
	close = true,
	description = 'Rotwein mit in Rum getränktem, brennendem Zuckerhut.',
	client = {
		status = { thirst = 200000, inebriate = 250000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

['lumumba'] = {
	label = 'Lumumba',
	weight = 350,
	stack = true,
	close = true,
	description = 'Heiße Schokolade mit einem kräftigen Schuss Rum und Schlagsahne.',
	client = {
		status = { thirst = 220000, inebriate = 150000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

['baileys_coffee'] = {
	label = 'Baileys Coffee',
	weight = 300,
	stack = true,
	close = true,
	description = 'Heißer Kaffee verfeinert mit cremigem Irish Cream Likör.',
	client = {
		status = { thirst = 200000, inebriate = 120000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

['jagertee'] = {
	label = 'Jägertee',
	weight = 350,
	stack = true,
	close = true,
	description = 'Österreichische Spezialität aus Schwarztee und Inländer-Rum.',
	client = {
		status = { thirst = 200000, inebriate = 220000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

['amaretto_punch'] = {
	label = 'Amaretto-Punsch',
	weight = 350,
	stack = true,
	close = true,
	description = 'Wärmender Apfel-Kirsch-Punsch mit Amaretto und Zimt.',
	client = {
		status = { thirst = 230000, inebriate = 160000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

['hot_toddy'] = {
	label = 'Hot Toddy',
	weight = 300,
	stack = true,
	close = true,
	description = 'Heißes Mixgetränk aus Bourbon Whiskey, Honig, Zitrone und Gewürzen.',
	client = {
		status = { thirst = 200000, inebriate = 180000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

['eggnog'] = {
	label = 'Eierpunsch (Eggnog)',
	weight = 350,
	stack = true,
	close = true,
	description = 'Cremig-süßer Eierpunsch mit einer Note Muskat.',
	client = {
		status = { hunger = 50000, thirst = 200000, inebriate = 120000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
	}
},

['red_wine'] = {
	label = 'Flasche Rotwein',
	weight = 1000,
	stack = true,
	close = true,
	description = 'Ein edler Tropfen für das Festmahl.',
	client = {
		status = { thirst = 150000, inebriate = 200000 },
		anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
		prop = { model = `prop_wine_bot_01`, pos = vec3(0.0, 0.0, -0.2), rot = vec3(0.0, 0.0, 0.0) },
	}
},

['white_wine'] = {
	label = 'Flasche Weißwein',
	weight = 1000,
	stack = true,
	close = true,
	description = 'Fruchtiger Grauburgunder für die Feiertage.',
	client = {
		status = { thirst = 150000, inebriate = 180000 },
		anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
		prop = { model = `prop_wine_bot_01`, pos = vec3(0.0, 0.0, -0.2), rot = vec3(0.0, 0.0, 0.0) },
	}
},

['champagne'] = {
	label = 'Champagner',
	weight = 1200,
	stack = true,
	close = true,
	description = 'Zum Anstoßen auf die Feiertage.',
	client = {
		status = { thirst = 150000, inebriate = 250000 },
		anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
		prop = { model = `prop_wine_bot_02`, pos = vec3(0.0, 0.0, -0.2), rot = vec3(0.0, 0.0, 0.0) },
	}
},

['festbier'] = {
	label = 'Weihnachtsbier',
	weight = 500,
	stack = true,
	close = true,
	description = 'Ein eingebrautes, starkes Festbier.',
	client = {
		status = { thirst = 200000, inebriate = 80000 },
		anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
		prop = { model = `prop_amb_beer_bottle`, pos = vec3(0.0, 0.0, -0.15), rot = vec3(0.0, 0.0, 0.0) },
	}
},

['marzipan_likor'] = {
	label = 'Marzipanlikör',
	weight = 500,
	stack = true,
	close = true,
	description = 'Süßer, cremiger Likör mit feinem Mandel- und Marzipanaroma.',
	client = {
		status = { thirst = 120000, inebriate = 190000 },
		anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
		prop = { model = `prop_wine_bot_01`, pos = vec3(0.0, 0.0, -0.2), rot = vec3(0.0, 0.0, 0.0) },
	}
},

['bratfeige_schnaps'] = {
	label = 'Bratapfel-Likör',
	weight = 500,
	stack = true,
	close = true,
	description = 'Fruchtig-würziger Winterschnaps mit Apfel- und Zimtnote.',
	client = {
		status = { thirst = 130000, inebriate = 210000 },
		anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
		prop = { model = `prop_wine_bot_02`, pos = vec3(0.0, 0.0, -0.2), rot = vec3(0.0, 0.0, 0.0) },
	}
},

-- ==========================================
-- 4. ALKOHOLFREIE GETRÄNKE (NON-ALCOHOLIC DRINKS)
-- ==========================================

['kinderpunsch'] = {
	label = 'Kinderpunsch',
	weight = 400,
	stack = true,
	close = true,
	description = 'Fruchtiger, alkoholfreier Punsch.',
	client = {
		status = { thirst = 250000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

['hot_chocolate'] = {
	label = 'Heiße Schokolade',
	weight = 350,
	stack = true,
	close = true,
	description = 'Cremige Schokolade mit Sahnehaube und Marshmallows.',
	client = {
		status = { hunger = 80000, thirst = 250000 },
		anim = { dict = 'amb@world_human_drinking@coffee@male@idle_a', clip = 'idle_c' },
		prop = { model = `p_amb_coffeecup_01`, pos = vec3(0.12, 0.008, 0.03), rot = vec3(-240.0, -20.0, 0.0) },
	}
},

-- ==========================================
-- 5. ZUTATEN & CRACKER (OPTIONAL)
-- ==========================================

['gluehwein_spice'] = {
	label = 'Glühweingewürz',
	weight = 50,
	stack = true,
	close = false,
	description = 'Mischung aus Zimtstangen, Sternanis und Nelken.',
},

['gravy_base'] = {
	label = 'Bratenfond',
	weight = 500,
	stack = true,
	close = false,
	description = 'Grundlage für eine schmackhafte Festtagssauce.',
},

['snowchains'] = {
    label = 'Schneeketten',
    weight = 8000,
    stack = true,
    close = true,
    description = 'Schneeketten zur Verbesserung der Traktion. Auf das Rad eines Fahrzeugs zielen (Target), um sie anzubringen.'
},

-- =========================================
-- 6. Tuning
-- =========================================
  ["engine_oil"] = {
    label = "Engine Oil",
    weight = 1000,
  },
  ["tyre_replacement"] = {
    label = "Tyre Replacement",
    weight = 1000,
  },
  ["clutch_replacement"] = {
    label = "Clutch Replacement",
    weight = 1000,
  },
  ["air_filter"] = {
    label = "Air Filter",
    weight = 100,
  },
  ["spark_plug"] = {
    label = "Spark Plug",
    weight = 1000,
  },
  ["brakepad_replacement"] = {
    label = "Brakepad Replacement",
    weight = 1000,
  },
  ["suspension_parts"] = {
    label = "Suspension Parts",
    weight = 1000,
  },
  -- Engine Items
  ["i4_engine"] = {
    label = "I4 Engine",
    weight = 1000,
  },
  ["v6_engine"] = {
    label = "V6 Engine",
    weight = 1000,
  },
  ["v8_engine"] = {
    label = "V8 Engine",
    weight = 1000,
  },
  ["v12_engine"] = {
    label = "V12 Engine",
    weight = 1000,
  },
  ["turbocharger"] = {
    label = "Turbocharger",
    weight = 1000,
  },
  -- Electric Engines
  ["ev_motor"] = {
    label = "EV Motor",
    weight = 1000,
  },
  ["ev_battery"] = {
    label = "EV Battery",
    weight = 1000,
  },
  ["ev_coolant"] = {
    label = "EV Coolant",
    weight = 1000,
  },
  -- Drivetrain Items
  ["awd_drivetrain"] = {
    label = "AWD Drivetrain",
    weight = 1000,
  },
  ["rwd_drivetrain"] = {
    label = "RWD Drivetrain",
    weight = 1000,
  },
  ["fwd_drivetrain"] = {
    label = "FWD Drivetrain",
    weight = 1000,
  },
  -- Tuning Items
  ["slick_tyres"] = {
    label = "Slick Tyres",
    weight = 1000,
  },
  ["semi_slick_tyres"] = {
    label = "Semi Slick Tyres",
    weight = 1000,
  },
  ["offroad_tyres"] = {
    label = "Offroad Tyres",
    weight = 1000,
  },
  ["drift_tuning_kit"] = {
    label = "Drift Tuning Kit",
    weight = 1000,
  },
  ["ceramic_brakes"] = {
    label = "Ceramic Brakes",
    weight = 1000,
  },
  -- Cosmetic Items
  ["lighting_controller"] = {
    label = "Lighting Controller",
    weight = 100,
    client = {
      event = "jg-mechanic:client:show-lighting-controller",
    }
  },
  ["stancing_kit"] = {
    label = "Stancer Kit",
    weight = 100,
    client = {
      event = "jg-mechanic:client:show-stancer-kit",
    }
  },
  ["cosmetic_part"] = {
    label = "Cosmetic Parts",
    weight = 100,
  },
  ["respray_kit"] = {
    label = "Respray Kit",
    weight = 1000,
  },
  ["vehicle_wheels"] = {
    label = "Vehicle Wheels Set",
    weight = 1000,
  },
  ["tyre_smoke_kit"] = {
    label = "Tyre Smoke Kit",
    weight = 1000,
  },
  ["bulletproof_tyres"] = {
    label = "Bulletproof Tyres",
    weight = 1000,
  },
  ["extras_kit"] = {
    label = "Extras Kit",
    weight = 1000,
  },
  -- Nitrous & Cleaning Items
  ["nitrous_bottle"] = {
    label = "Nitrous Bottle",
    weight = 1000,
    client = {
      event = "jg-mechanic:client:use-nitrous-bottle",
    }
  },
  ["empty_nitrous_bottle"] = {
    label = "Empty Nitrous Bottle",
    weight = 1000,
  },
  ["nitrous_install_kit"] = {
    label = "Nitrous Install Kit",
    weight = 1000,
  },
  ["cleaning_kit"] = {
    label = "Cleaning Kit",
    weight = 1000,
    client = {
      event = "jg-mechanic:client:clean-vehicle",
    }
  },
  ["repair_kit"] = {
    label = "Repair Kit",
    weight = 1000,
    client = {
      event = "jg-mechanic:client:repair-vehicle",
    }
  },
  ["duct_tape"] = {
    label = "Duct Tape",
    weight = 1000,
    client = {
      event = "jg-mechanic:client:use-duct-tape",
    }
  },
  -- Performance Item
  ["performance_part"] = {
    label = "Performance Parts",
    weight = 1000,
  },
  -- Mechanic Tablet Item
  ["mechanic_tablet"] = {
    label = "Mechanic Tablet",
    weight = 1000,
    client = {
      event = "jg-mechanic:client:use-tablet",
    }
  },
  -- Gearbox
  ["manual_gearbox"] = {
    label = "Manual Gearbox",
    weight = 1000,
  },

    -- ===== MEDIKAMENTE =====
    ['paracetamol_500'] = { label = 'Paracetamol 500mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 20 Tabletten · Wofür: Schmerzen, Fieber, Kopfschmerzen', server = { export = 'ms_ambulancejob.useMed' } },
    ['ibuprofen_400'] = { label = 'Ibuprofen 400mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 20 Tabletten · Wofür: Schmerzen, Fieber, Kopfschmerzen', server = { export = 'ms_ambulancejob.useMed' } },
    ['novalgin_500'] = { label = 'Novalgin (Metamizol) 500mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Tabletten · Wofür: Schmerzen, Fieber, Kopfschmerzen', server = { export = 'ms_ambulancejob.useMed' } },
    ['tramadol_100'] = { label = 'Tramadol 100mg (Rx)', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Kapseln · Wofür: starke Schmerzen', server = { export = 'ms_ambulancejob.useMed' } },
    ['morphine_10'] = { label = 'Morphin 10mg (BtM)', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: starke Schmerzen', server = { export = 'ms_ambulancejob.useMed' } },
    ['fentanyl_patch'] = { label = 'Fentanyl-Pflaster 50µg (BtM)', weight = 20, stack = true, close = true, consume = 0, description = 'Pflaster: 1 Pflaster · Wofür: starke Schmerzen', server = { export = 'ms_ambulancejob.useMed' } },
    ['epipen_300'] = { label = 'EpiPen / Adrenalin 0,3mg', weight = 50, stack = true, close = true, consume = 0, description = 'Autoinjektor: 1 Dosis · Wofür: Herzrhythmus, Allergieschock', server = { export = 'ms_ambulancejob.useMed' } },
    ['atropine_1mg'] = { label = 'Atropin 1mg', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: Herzrhythmus, Puls zu langsam', server = { export = 'ms_ambulancejob.useMed' } },
    ['nitro_spray'] = { label = 'Nitrospray (Glyceroltrinitrat)', weight = 100, stack = false, close = true, consume = 0, description = 'Spray: 50 Sprühstöße · Wofür: Brustschmerz', server = { export = 'ms_ambulancejob.useMed' } },
    ['amiodarone_150'] = { label = 'Amiodaron 150mg', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: Herzrhythmus', server = { export = 'ms_ambulancejob.useMed' } },
    ['dobutamine_250'] = { label = 'Dobutamin 250mg', weight = 500, stack = true, close = true, consume = 0, description = 'Infusionsbeutel: 1 Beutel · Wofür: Schock', server = { export = 'ms_ambulancejob.useMed' } },
    ['urapidil_25'] = { label = 'Urapidil 25mg', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: Kopfschmerzen, Bluthochdruck', server = { export = 'ms_ambulancejob.useMed' } },
    ['diazepam_10'] = { label = 'Diazepam (Valium) 10mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Tabletten · Wofür: Panik / Stress, Krampfanfall', server = { export = 'ms_ambulancejob.useMed' } },
    ['midazolam_5'] = { label = 'Midazolam 5mg', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: Narkose', server = { export = 'ms_ambulancejob.useMed' } },
    ['propofol_200'] = { label = 'Propofol 200mg', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: Narkose', server = { export = 'ms_ambulancejob.useMed' } },
    ['ketamine_500'] = { label = 'Ketamin 500mg', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: starke Schmerzen, Narkose', server = { export = 'ms_ambulancejob.useMed' } },
    ['lorazepam_2'] = { label = 'Lorazepam (Tavor) 2mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Tabletten · Wofür: Panik / Stress, Krampfanfall', server = { export = 'ms_ambulancejob.useMed' } },
    ['ketanest_s_25'] = { label = 'Ketanest S (Esketamin) 25mg', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: starke Schmerzen', server = { export = 'ms_ambulancejob.useMed' } },
    ['naloxone_04'] = { label = 'Naloxon (Narcan) 0,4mg', weight = 50, stack = true, close = true, consume = 0, description = 'Autoinjektor: 1 Dosis · Wofür: Opioid-Überdosis', server = { export = 'ms_ambulancejob.useMed' } },
    ['flumazenil_05'] = { label = 'Anexate (Flumazenil) 0,5mg', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: Sedierung aufheben', server = { export = 'ms_ambulancejob.useMed' } },
    ['activated_charcoal'] = { label = 'Aktivkohle 50g', weight = 100, stack = false, close = true, consume = 0, description = 'Beutel: 4 Portionen · Wofür: Vergiftung oral', server = { export = 'ms_ambulancejob.useMed' } },
    ['atropine_antidote'] = { label = 'Atropin-Autoinjektor 2mg (Antidot)', weight = 50, stack = true, close = true, consume = 0, description = 'Autoinjektor: 1 Dosis · Wofür: Nervengift', server = { export = 'ms_ambulancejob.useMed' } },
    ['dimaval_dmps'] = { label = 'Dimaval (DMPS) 100mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Kapseln · Wofür: Strahlung', server = { export = 'ms_ambulancejob.useMed' } },
    ['antivenom_snake'] = { label = 'Antivenin (Schlangengift-Antidot)', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: Schlangengift', server = { export = 'ms_ambulancejob.useMed' } },
    ['dimenhydrinate_vomex'] = { label = 'Vomex A (Dimenhydrinat) 150mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 20 Tabletten · Wofür: Übelkeit', server = { export = 'ms_ambulancejob.useMed' } },
    ['metoclopramide_mcp_10'] = { label = 'MCP (Metoclopramid) 10mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 20 Tabletten · Wofür: Übelkeit', server = { export = 'ms_ambulancejob.useMed' } },
    ['pantoprazole_40'] = { label = 'Pantoprazol 40mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 14 Tabletten · Wofür: Magenschutz', server = { export = 'ms_ambulancejob.useMed' } },
    ['buscopan_20'] = { label = 'Buscopan 20mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 20 Tabletten · Wofür: Bauchkrämpfe', server = { export = 'ms_ambulancejob.useMed' } },
    ['loperamide_2'] = { label = 'Loperamid 2mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 12 Kapseln · Wofür: Durchfall', server = { export = 'ms_ambulancejob.useMed' } },
    ['ondansetron_4'] = { label = 'Ondansetron 4mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Tabletten · Wofür: Übelkeit', server = { export = 'ms_ambulancejob.useMed' } },
    ['salbutamol_inhaler'] = { label = 'Salbutamol-Inhalator', weight = 80, stack = false, close = true, consume = 0, description = 'Inhalator: 50 Hübe · Wofür: Atemnot, Husten', server = { export = 'ms_ambulancejob.useMed' } },
    ['codeine_syrup'] = { label = 'Codein-Hustensaft', weight = 200, stack = false, close = true, consume = 0, description = 'Flasche: 10 Dosen · Wofür: Husten', server = { export = 'ms_ambulancejob.useMed' } },
    ['prednisolone_50'] = { label = 'Prednisolon 50mg (Cortison)', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Tabletten · Wofür: Allergieschock, Atemnot, Rauchgas', server = { export = 'ms_ambulancejob.useMed' } },
    ['bronchicum_syrup'] = { label = 'Bronchicum Hustensaft', weight = 200, stack = false, close = true, consume = 0, description = 'Flasche: 10 Dosen · Wofür: Husten', server = { export = 'ms_ambulancejob.useMed' } },
    ['ipratropium_atrovent'] = { label = 'Atrovent (Ipratropium) Inhalator', weight = 80, stack = false, close = true, consume = 0, description = 'Inhalator: 50 Hübe · Wofür: Atemnot', server = { export = 'ms_ambulancejob.useMed' } },
    ['theophylline_200'] = { label = 'Theophyllin 200mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 20 Tabletten · Wofür: Atemnot', server = { export = 'ms_ambulancejob.useMed' } },
    ['nacl_09_500'] = { label = 'NaCl 0,9% Kochsalzlösung 500ml', weight = 500, stack = true, close = true, consume = 0, description = 'Infusionsbeutel: 1 Beutel · Wofür: Schock, Flüssigkeit', server = { export = 'ms_ambulancejob.useMed' } },
    ['ringer_lactate_500'] = { label = 'Ringer-Laktat 500ml', weight = 500, stack = true, close = true, consume = 0, description = 'Infusionsbeutel: 1 Beutel · Wofür: Schock, Flüssigkeit', server = { export = 'ms_ambulancejob.useMed' } },
    ['blood_apos_bag'] = { label = 'Vollblut-Konserve A+', weight = 500, stack = true, close = true, consume = 0, description = 'Infusionsbeutel: 1 Beutel · Wofür: Schock', server = { export = 'ms_ambulancejob.useMed' } },
    ['plasma_expander'] = { label = 'Plasma-Expander 500ml', weight = 500, stack = true, close = true, consume = 0, description = 'Infusionsbeutel: 1 Beutel · Wofür: Schock', server = { export = 'ms_ambulancejob.useMed' } },
    ['glucose_5_250'] = { label = 'Glukose 5% 250ml', weight = 500, stack = true, close = true, consume = 0, description = 'Infusionsbeutel: 1 Beutel · Wofür: Unterzuckerung, Flüssigkeit', server = { export = 'ms_ambulancejob.useMed' } },
    ['haes_6_500'] = { label = 'HAES 6% Lösung 500ml', weight = 500, stack = true, close = true, consume = 0, description = 'Infusionsbeutel: 1 Beutel · Wofür: Schock', server = { export = 'ms_ambulancejob.useMed' } },
    ['amoxicillin_1000'] = { label = 'Amoxicillin 1000mg (Rx)', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 14 Tabletten · Wofür: Wundentzündung', server = { export = 'ms_ambulancejob.useMed' } },
    ['ciprofloxacin_500'] = { label = 'Ciprofloxacin 500mg (Rx)', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Tabletten · Wofür: Wundentzündung', server = { export = 'ms_ambulancejob.useMed' } },
    ['ibu_gargle'] = { label = 'Ibu-Gurgellösung', weight = 150, stack = false, close = true, consume = 0, description = 'Flasche: 20 Anwendungen · Wofür: Husten, Impfung', server = { export = 'ms_ambulancejob.useMed' } },
    ['vaccine_dose'] = { label = 'Impfstoff-Dosis', weight = 30, stack = true, close = true, consume = 0, description = 'Ampulle: 1 Dosis · Wofür: Grippe, Corona, Impfung', server = { export = 'ms_ambulancejob.useMed' } },
    ['penicillin_v'] = { label = 'Penicillin V 1,5 Mio (Rx)', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 20 Tabletten · Wofür: Wundentzündung', server = { export = 'ms_ambulancejob.useMed' } },
    ['azithromycin_500'] = { label = 'Azithromycin 500mg (Rx)', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 3 Tabletten · Wofür: Wundentzündung, Grippe', server = { export = 'ms_ambulancejob.useMed' } },
    ['octenisept_spray'] = { label = 'Octenisept-Spray', weight = 100, stack = false, close = true, consume = 0, description = 'Spray: 50 Sprühstöße · Wofür: Wunddesinfektion', server = { export = 'ms_ambulancejob.useMed' } },
    ['betaisodona_ointment'] = { label = 'Betaisodona Jod-Salbe', weight = 80, stack = false, close = true, consume = 0, description = 'Tube: 20 Anwendungen · Wofür: Wunddesinfektion', server = { export = 'ms_ambulancejob.useMed' } },
    ['wound_alcohol'] = { label = 'Wundalkohol', weight = 150, stack = false, close = true, consume = 0, description = 'Flasche: 30 Anwendungen · Wofür: Wunddesinfektion', server = { export = 'ms_ambulancejob.useMed' } },
    ['burn_gel'] = { label = 'Brandwunden-Gel', weight = 80, stack = false, close = true, consume = 0, description = 'Tube: 20 Anwendungen · Wofür: Verbrennung', server = { export = 'ms_ambulancejob.useMed' } },
    ['zinc_ointment'] = { label = 'Zinksalbe', weight = 80, stack = false, close = true, consume = 0, description = 'Tube: 30 Anwendungen · Wofür: Wundheilung', server = { export = 'ms_ambulancejob.useMed' } },
    ['hydrogen_peroxide'] = { label = 'Wasserstoffperoxid 3%', weight = 150, stack = false, close = true, consume = 0, description = 'Flasche: 30 Anwendungen · Wofür: Wunddesinfektion', server = { export = 'ms_ambulancejob.useMed' } },
    ['ear_drops'] = { label = 'Ohrentropfen', weight = 80, stack = false, close = true, consume = 0, description = 'Tropfflasche: 20 Anwendungen · Wofür: Gehör', server = { export = 'ms_ambulancejob.useMed' } },
    ['hangover_effervescent'] = { label = 'Anti-Kater-Brause', weight = 60, stack = false, close = true, consume = 0, description = 'Röhrchen: 10 Brausetabletten · Wofür: Kater', server = { export = 'ms_ambulancejob.useMed' } },
    ['haloperidol_5'] = { label = 'Haloperidol 5mg (Psychopharmakon)', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Tabletten · Wofür: Psychose', server = { export = 'ms_ambulancejob.useMed' } },
    ['calming_tea'] = { label = 'Beruhigungstee', weight = 60, stack = false, close = true, consume = 0, description = 'Packung: 20 Teebeutel · Wofür: Panik / Stress, Schlaf', server = { export = 'ms_ambulancejob.useMed' } },
    ['nootropic_focus'] = { label = 'Nootropikum (Fokus-Pille)', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 10 Tabletten · Wofür: Fokus', server = { export = 'ms_ambulancejob.useMed' } },
    ['melatonin_3'] = { label = 'Melatonin 3mg', weight = 40, stack = false, close = true, consume = 0, description = 'Blisterpackung: 30 Tabletten · Wofür: Schlaf', server = { export = 'ms_ambulancejob.useMed' } },
    -- ===== AUSRÜSTUNG & MATERIAL =====
    ['bandage'] = { label = 'Verband', weight = 50, stack = true, close = true },
    ['disinfectant'] = { label = 'Desinfektionsmittel', weight = 80, stack = true, close = true },
    ['suture_kit'] = { label = 'Nahtset', weight = 80, stack = true, close = true },
    ['plaster_cast'] = { label = 'Gipsverband', weight = 300, stack = true, close = true },
    ['firstaid'] = { label = 'Erste-Hilfe-Set', weight = 300, stack = true, close = true },
    ['sample_kit'] = { label = 'Probenentnahme-Set', weight = 100, stack = true, close = true },
    ['c_collar'] = { label = 'Halskrause', weight = 200, stack = true, close = true },
    ['bodybag'] = { label = 'Leichensack', weight = 400, stack = true, close = true },
    ['blood_bag'] = { label = 'Blutbeutel', weight = 150, stack = false, close = true },
    ['aed'] = { label = 'AED-Defibrillator', weight = 3000, stack = true, close = true },
    ['ecmo_device'] = { label = 'Mobiles ECMO-Gerät', weight = 8000, stack = true, close = true },
    ['vacuum_mattress'] = { label = 'Vakuummatratze', weight = 3000, stack = true, close = true },
    ['scoop_stretcher'] = { label = 'Schaufeltrage', weight = 3000, stack = true, close = true },
    ['iv_stand'] = { label = 'Infusionsständer', weight = 2000, stack = true, close = true },
    ['oxygen_bottle'] = { label = 'Sauerstoffflasche', weight = 4000, stack = true, close = true },
    ['oxygen_mask'] = { label = 'Sauerstoffmaske', weight = 300, stack = true, close = true },
    ['antidote_bio'] = { label = 'Bio-Antidot', weight = 150, stack = true, close = true },
    ['prussian_blue'] = { label = 'Preußischblau', weight = 100, stack = true, close = true },
    ['antiviral_flu'] = { label = 'Virostatikum (Influenza)', weight = 100, stack = true, close = true },
    ['antiviral_cov'] = { label = 'Virostatikum (SARS-CoV-2)', weight = 100, stack = true, close = true },
    ['antiviral_rab'] = { label = 'Tollwut-Immunglobulin', weight = 100, stack = true, close = true },
    ['jaws_of_life'] = { label = 'Rettungsschere', weight = 6000, stack = true, close = true },
    ['hazmat_suit'] = { label = 'HAZMAT-Anzug', weight = 2000, stack = true, close = true },
    ['k9_whistle'] = { label = 'Hundepfeife', weight = 50, stack = true, close = true },
    ['blowpipe'] = { label = 'Blasrohr', weight = 300, stack = true, close = true },
    ['alcotest'] = { label = 'Alcotest', weight = 300, stack = true, close = true },
    ['drugwipe'] = { label = 'Drugwipe', weight = 100, stack = true, close = true },
    ['lab_sample'] = { label = 'Laborprobe', weight = 50, stack = false, close = true },
    ['lab_report'] = { label = 'Laborbefund', weight = 10, stack = false, close = true },
    ['alcohol_evidence'] = { label = 'Beweis: Alkoholtest', weight = 10, stack = false, close = true },
    ['drug_evidence'] = { label = 'Beweis: Drogentest', weight = 10, stack = false, close = true },
    ['autopsy_report'] = { label = 'Autopsiebericht', weight = 10, stack = false, close = true },
    ['bodybag_full'] = { label = 'Leichensack (belegt)', weight = 20000, stack = false, close = true },

-- ===================== RUCKSAECKE (Einstellungen: data/backpacks.lua) =====================
-- Benutzen = anlegen / nochmal benutzen = ablegen. Am Spieler ist nichts zu sehen.
    ['backpack_small'] = {
        label = 'Rucksack (Klein)',
        weight = 600,
        stack = false,
        close = false,
        allowArmed = true,         -- auch mit gezogener Waffe an-/ablegbar
        description = 'Kleiner Rucksack: +10 Inventar-Slots. Benutzen zum An-/Ablegen.',
    },

    ['backpack_medium'] = {
        label = 'Rucksack (Mittel)',
        weight = 1200,
        stack = false,
        close = false,
        allowArmed = true,         -- auch mit gezogener Waffe an-/ablegbar
        description = 'Mittlerer Rucksack: +25 Inventar-Slots und +5 kg Tragkraft. Benutzen zum An-/Ablegen.',
    },

    ['backpack_large'] = {
        label = 'Rucksack (Gross)',
        weight = 2000,
        stack = false,
        close = false,
        allowArmed = true,         -- auch mit gezogener Waffe an-/ablegbar
        description = 'Grosser Rucksack: +50 Inventar-Slots und +10 kg Tragkraft. Benutzen zum An-/Ablegen.',
    },


    ['towbar_kit'] = {
        label = 'AnhÃ¤ngerkupplungs-Set',
        weight = 2500,
        stack = false,
        close = true,
        client = { event = 'towbar:client:useKit' },
    },

    ['tracker_gps'] = {
        label = 'GPS-Tracker',
        weight = 300,
        stack = false,
        close = true,
        description = 'Verbindet dich mit einer Funk-/GPS-Frequenz.',
        client = { event = 'gps_tracker:client:use' }
    },

    ['hack_cam_stick'] = {
        label = 'Hack USB',
        weight = 100,
        stack = false,          -- WICHTIG: jeder Stick bekommt eine eigene Haltbarkeit (Metadaten)
        close = true,
        consume = 0,            -- wird nicht verbraucht
        description = 'Modifizierter USB-Stick zum Kapern von Ãœberwachungskameras.',
        client = { event = 'cam_system:client:useStick' },
    },

	['lspd_badge'] = {
		label = 'LSPD Dienstausweis',
		weight = 50,
		stack = false,
		close = true,
		consume = 0,
		description = 'Offizieller Dienstausweis.',
		client = {
			image = 'lspd_badge.png',
			export = 'dienstausweis.useBadgeItem',
		},
		server = {
			export = 'dienstausweis.useBadge',
		},
	},

	['lsmd_badge'] = {
		label = 'LSMD Dienstausweis',
		weight = 50,
		stack = false,
		close = true,
		consume = 0,
		description = 'Offizieller Dienstausweis.',
		client = {
			image = 'lsmd_badge.png',
			export = 'dienstausweis.useBadgeItem',
		},
		server = {
			export = 'dienstausweis.useBadge',
		},
	},

	['mechanic_badge'] = {
		label = 'Mechaniker-Ausweis',
		weight = 50,
		stack = false,
		close = true,
		consume = 0,
		description = 'Werkstattausweis.',
		client = {
			image = 'mechanic_badge.png',
			export = 'dienstausweis.useBadgeItem',
		},
		server = {
			export = 'dienstausweis.useBadge',
		},
	},

	['doj_badge'] = {
		label = 'DOJ Dienstausweis',
		weight = 50,
		stack = false,
		close = true,
		consume = 0,
		description = 'Offizieller Dienstausweis.',
		client = {
			image = 'doj_badge.png',
			export = 'dienstausweis.useBadgeItem',
		},
		server = {
			export = 'dienstausweis.useBadge',
		},
	},

	['sub_badge'] = {
		label = 'Zusatz-Abzeichen',
		weight = 40,
		stack = false,
		close = true,
		consume = 0,
		description = 'Abteilungs-/Spezialeinheiten-Badge.',
		client = {
			image = 'sub_badge.png',
			export = 'dienstausweis.useBadgeItem',
		},
		server = {
			export = 'dienstausweis.useBadge',
		},
	},

	['visitor_badge'] = {
		label = 'Besucherausweis',
		weight = 20,
		stack = false,
		close = true,
		consume = 0,
		description = 'Zeitlich begrenzter Besucherausweis.',
		client = {
			image = 'visitor_badge.png',
			export = 'dienstausweis.useBadgeItem',
		},
		server = {
			export = 'dienstausweis.useBadge',
		},
	},

	['press_badge'] = {
		label = 'Presseausweis',
		weight = 20,
		stack = false,
		close = true,
		consume = 0,
		description = 'Zeitlich begrenzter Presseausweis.',
		client = {
			image = 'press_badge.png',
			export = 'dienstausweis.useBadgeItem',
		},
		server = {
			export = 'dienstausweis.useBadge',
		},
	},

	['job_id'] = {
		label = 'Dienstausweis',
		weight = 50,
		stack = false,
		close = true,
		consume = 0,
		description = 'Offizieller Dienstausweis.',
		client = {
			image = 'job_id.png',
			export = 'dienstausweis.useBadgeItem',
		},
		server = {
			export = 'dienstausweis.useBadge',
		},
	},

	['badge_scanner'] = {
		label = 'QR-PrÃ¼fgerÃ¤t',
		weight = 300,
		stack = false,
		close = true,
		consume = 0,
		description = 'PrÃ¼ft Dienstausweise per QR-Code.',
		client = {
			image = 'badge_scanner.png',
			export = 'dienstausweis.useScannerItem',
		},
		server = {
			export = 'dienstausweis.useScanner',
		},
	},

	['badge_blank'] = {
		label = 'Ausweis-Rohling',
		weight = 20,
		stack = true,
		close = true,
		consume = 0,
		description = 'Blanko-Ausweis. LÃ¤sst sich beschriften...',
		client = {
			image = 'badge_blank.png',
			export = 'dienstausweis.useBlankItem',
		},
		server = {
			export = 'dienstausweis.useBlank',
		},
	},

    ['horse_brush'] = {
        label = 'Horse Brush',
        weight = 300,
        stack = false,
        close = true,
        description = 'A stiff brush to groom your horse. It is not used up.',
    },

    ['horse_shampoo'] = {
        label = 'Horse Shampoo',
        weight = 500,
        stack = true,
        close = true,
        description = 'Used up when you wash your horse.',
    },

    ['horse_saddlebag'] = {
        label = 'Horse Saddlebags',
        weight = 3000,
        stack = false,
        close = true,
        description = 'Two saddlebags for your horse: 50 kg and 20 slots on each side.',
    },

	["radio_battery"] = {
		label = "FunkgerÃ¤t-Ersatzbatterie",
		weight = 1,
		stack = true,
		close = true,
	},

	["radio_headset"] = {
		label = "Bluetooth-Headset",
		weight = 1,
		stack = true,
		close = true,
	},

	["epinephrine"] = {
		label = "Epinephrine injector",
		weight = 1,
		stack = true,
		close = true,
	},

	["fentanyl"] = {
		label = "Fentanyl",
		weight = 1,
		stack = true,
		close = true,
	},

['mw_prepared_bills'] = {
	label = 'Sortiertes Schwarzgeld',
	weight = 500,
	stack = false,
	close = true,
},

['mw_wet_cash'] = {
	label = 'Nasses Geld',
	weight = 1500,
	stack = false,
	close = true,
},

['mw_cash_crate'] = {
	label = 'Geldbündel-Kiste',
	weight = 15000,
	stack = false,
	close = true,
},

['mw_clean_bundle'] = {
	label = 'Geldbündel',
	weight = 250,
	stack = false,
	close = true,
},

['mw_paper_scraps'] = {
	label = 'Papierschnipsel',
	weight = 200,
	stack = false,
},

['mw_dyed_cash'] = {
	label = 'Farbmarkiertes Geld',
	weight = 500,
	stack = false,
},

['mw_receipt'] = {
	label = 'Rechnung',
	weight = 10,
	stack = false,
	close = true,
},

['mw_evidence_cash'] = {
	label = 'Beweismittel: Geld',
	weight = 500,
	stack = false,
},

['mw_detergent'] = {
	label = 'Waschmittel',
	weight = 1000,
},

['mw_repairkit'] = {
	label = 'Maschinen-Reparaturset',
	weight = 2000,
},

['mw_solvent'] = {
	label = 'Lösungsmittel',
	weight = 500,
},

['mw_laundry_keycard'] = {
	label = 'Keycard Hinterzimmer',
	weight = 10,
},

['mw_dirty_laundry'] = {
	label = 'Schmutzwäsche',
	weight = 800,
},

['acetone'] = {
	label = 'Aceton',
	weight = 300,
},

['bleach'] = {
	label = 'Bleichmittel',
	weight = 300,
},

['ms_id_card'] = {
    label = 'Personalausweis',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'Personalausweis der San Andreas Republic',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_id_card.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_driver_license'] = {
    label = 'FÃ¼hrerschein',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'FÃ¼hrerschein der San Andreas Republic',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_driver_license.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_vip_card'] = {
    label = 'VIP-Ausweis',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'VIP-Ausweis der San Andreas Republic',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_vip_card.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_weapon_permit'] = {
    label = 'Waffenschein',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'Waffenberechtigung (HWF / SB / LW)',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_weapon_permit.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_weapon_permit_ext'] = {
    label = 'Erw. Waffenschein (Fahrzeug)',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'STG/SSG â€“ Lagerung und FÃ¼hrung in Fahrzeugen',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_weapon_permit_ext.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

['ms_weapon_permit_public'] = {
    label = 'Erw. Waffenschein (Ã–ffentlich)',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'STG/SSG â€“ Ã¶ffentliches RumfÃ¼hren',
    client = {
        export = 'ms_license.useLicense',
        image = 'nui://ms_license/install/images/ms_weapon_permit_public.png',
    },
    buttons = {
        {
            label = 'Selbst ansehen',
            action = function(slot)
                exports.ms_license:viewLicense(slot)
            end,
        },
    },
},

	['boeller_klein'] = {
		label = 'Kleiner BÃ¶ller',
		description = 'Klein, laut und harmlos.',
		weight = 50,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_klein.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

	['boeller_kanonenschlag'] = {
		label = 'Kanonenschlag',
		description = 'Der Klassiker mit ordentlich Wumms.',
		weight = 150,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_kanonenschlag.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

	['boeller_blitzknaller'] = {
		label = 'Blitzknaller',
		description = 'Abstand halten!',
		weight = 400,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_blitzknaller.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

	['boeller_dynamit'] = {
		label = 'Dynamit-BÃ¶ller',
		description = 'Definitiv nicht mehr legal.',
		weight = 1000,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_dynamit.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

	['boeller_fass'] = {
		label = 'BÃ¶llerfass',
		description = 'AnzÃ¼nden und rennen. Weit rennen.',
		weight = 15000,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_fass.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

    ['gsr_test'] = { label = 'Schmauchspurentest', weight = 50, stack = true, close = true, client = { image = 'nui://ms_police/web/items/gsr_test.png' } },
    ['cleaning_cloth'] = { label = 'Putzlappen', weight = 50, stack = true, close = true, client = { image = 'nui://ms_police/web/items/cleaning_cloth.png' } },
    ['wheel_clamp'] = { label = 'Parkkralle', weight = 3000, stack = true, close = true, client = { image = 'nui://ms_police/web/items/wheel_clamp.png' } },
    ['flashbang'] = { label = 'Blendgranate', weight = 400, stack = true, close = true, client = { image = 'nui://ms_police/web/items/flashbang.png' } },
    ['door_camera'] = { label = 'TÃ¼r-Kamera', weight = 500, stack = true, close = true, client = { image = 'nui://ms_police/web/items/door_camera.png' } },
    ['cone'] = { label = 'Leitkegel', weight = 100, stack = true, close = true, client = { image = 'nui://ms_police/web/items/cone.png' } },
    ['cone_big'] = { label = 'GroÃŸer Leitkegel', weight = 300, stack = true, close = true, client = { image = 'nui://ms_police/web/items/cone_big.png' } },
    ['road_pole'] = { label = 'Leitpfosten', weight = 200, stack = true, close = true, client = { image = 'nui://ms_police/web/items/road_pole.png' } },
    ['warning_light'] = { label = 'Warnleuchte', weight = 300, stack = true, close = true, client = { image = 'nui://ms_police/web/items/warning_light.png' } },
    ['barrier_road'] = { label = 'StraÃŸensperre', weight = 2000, stack = true, close = true, client = { image = 'nui://ms_police/web/items/barrier_road.png' } },
    ['barrier_arrow'] = { label = 'Pfeilsperre', weight = 2500, stack = true, close = true, client = { image = 'nui://ms_police/web/items/barrier_arrow.png' } },
    ['barrier_water'] = { label = 'Kunststoffsperre', weight = 3000, stack = true, close = true, client = { image = 'nui://ms_police/web/items/barrier_water.png' } },
    ['barrier_concrete'] = { label = 'Betonsperre', weight = 8000, stack = true, close = true, client = { image = 'nui://ms_police/web/items/barrier_concrete.png' } },
    ['flare'] = { label = 'Warnfackel', weight = 200, stack = true, close = true, client = { image = 'nui://ms_police/web/items/flare.png' } },

    ['hose_b'] = { label = 'B-Schlauch', weight = 3000, stack = true, close = true, description = 'Druckschlauch vom Fahrzeug oder Hydranten zum Verteiler' },
    ['hose_c'] = { label = 'C-Schlauch', weight = 1800, stack = true, close = true, description = 'Angriffsleitung fÃ¼r das Strahlrohr' },
    ['suction_hose'] = { label = 'Saugschlauch', weight = 4000, stack = true, close = true, description = 'Wasserentnahme aus Seen, FlÃ¼ssen und dem Meer' },
    ['fire_nozzle'] = { label = 'Strahlrohr', weight = 1500, stack = true, close = true, description = 'Ohne Strahlrohr kommt kein Wasser' },
    ['hose_distributor'] = { label = 'Verteiler', weight = 4000, stack = true, close = true, description = 'Aus einer B-Leitung werden zwei C-Leitungen', client = { export = 'ms_firejob.useItem' } },

    -- Atemschutz und Schutzkleidung. stack = false, weil jede Flasche ihren eigenen Druck hat.
    ['scba'] = { label = 'Pressluftatmer', weight = 8000, stack = false, close = true, description = 'Benutzen zum An- und Ablegen', client = { export = 'ms_firejob.useItem' } },
    ['scba_bottle'] = { label = 'PA-Flasche', weight = 5000, stack = false, close = true, description = 'Benutzen, um die Flasche am RÃ¼cken zu tauschen', client = { export = 'ms_firejob.useItem' } },
    ['scba_board'] = { label = 'Ãœberwachungstafel', weight = 600, stack = true, close = true, description = 'AtemschutzÃ¼berwachung fÃ¼r die Einsatzleitung', client = { export = 'ms_firejob.useItem' } },
    ['abc_suit'] = { label = 'ABC-Schutzanzug', weight = 4000, stack = true, close = true, description = 'Benutzen zum An- und Ausziehen', client = { export = 'ms_firejob.useItem' } },

    -- Technische Hilfe
    ['hydraulic_spreader'] = { label = 'Hydraulischer Spreizer', weight = 9000, stack = true, close = true, description = 'DrÃ¼ckt FahrzeugtÃ¼ren auf' },
    ['vehicle_stabilisers'] = { label = 'Stabilisatoren', weight = 5000, stack = true, close = true, description = 'Sichern ein Unfallfahrzeug' },
    ['fire_chainsaw'] = { label = 'MotorsÃ¤ge', weight = 7000, stack = true, close = true, description = 'FÃ¼r BÃ¤ume auf der StraÃŸe' },
    ['oil_binder'] = { label = 'Ã–lbindemittel', weight = 2500, stack = true, close = true },
    ['rescue_rope'] = { label = 'Rettungsseil mit Gurt', weight = 3000, stack = true, close = true, description = 'HÃ¶henrettung und Sichern von Verletzten' },
    ['animal_carrier'] = { label = 'Tierbox', weight = 2000, stack = true, close = true },
    ['fire_medkit'] = { label = 'SanitÃ¤tstasche', weight = 1500, stack = true, close = true, description = 'Erstversorgung an der Einsatzstelle' },

    -- Gefahrgut
    ['gas_detector'] = { label = 'GasmessgerÃ¤t', weight = 800, stack = true, close = true },
    ['leak_kit'] = { label = 'Leckdichtset', weight = 3000, stack = true, close = true },
    ['chem_binder'] = { label = 'Chemikalienbinder', weight = 2500, stack = true, close = true },
    ['decon_tent'] = { label = 'Dekontaminations-Zelt', weight = 9000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },

    -- Zum Aufstellen
    ['barrier_tape'] = { label = 'Sperrzone', weight = 500, stack = true, close = true, description = 'Richtet eine Sperrzone ein', client = { export = 'ms_firejob.useItem' } },
    ['fire_cone'] = { label = 'Leitkegel', weight = 500, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },
    ['fire_light'] = { label = 'Lichtmast', weight = 6000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },
    ['fire_fan'] = { label = 'ÃœberdrucklÃ¼fter', weight = 9000, stack = true, close = true, description = 'DrÃ¼ckt Rauch aus dem GebÃ¤ude', client = { export = 'ms_firejob.useItem' } },

    -- Ermittlung und Alarmierung
    ['forensics_kit'] = { label = 'Forensik-Koffer', weight = 3000, stack = true, close = true, description = 'Brandursache feststellen' },
    ['fire_pager'] = { label = 'FunkmeldeempfÃ¤nger', weight = 150, stack = true, close = true, description = 'Piept bei Alarm, benutzen Ã¶ffnet die Einsatzliste', client = { export = 'ms_firejob.useItem' } },

    -- Rettungsdienst: nur Feuerwehr und Rettungsdienst kÃ¶nnen sie benutzen
    ['stretcher'] = { label = 'Trage', weight = 10000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },
    ['wheelchair'] = { label = 'Rollstuhl', weight = 8000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },
    ['crutch'] = { label = 'KrÃ¼cken', weight = 1000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },

    -- Brandstiftung, fÃ¼r alle Spieler
    ['fire_accelerant'] = { label = 'Brandbeschleuniger', weight = 3000, stack = true, close = true, client = { export = 'ms_firejob.useItem' } },

    -- Auf MatrisV schon vorhanden
    ['jaws_of_life'] = { label = 'Rettungsschere', weight = 6000, stack = true, close = true },
    ['evidence_bag'] = { label = 'Beweismittelbeutel', weight = 200, stack = true, close = true },


	["tablet_hack"] = {
		label = "Hacker-Tool",
		weight = 1,
		stack = true,
		close = true,
	},
}