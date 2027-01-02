-- ============================================================================
--  Werfen (Rechtsklick auf ein Item -> Werfen)
-- ============================================================================
return {
	-- Groesste Wurfweite nach Gewicht { Gramm, Meter }. Dazwischen wird gerechnet.
	-- Ab dem letzten Eintrag ist es zu schwer: Der Charakter holt es heraus und es faellt direkt hin.
	range = {
		{ 0, 100 },
		{ 600, 100 },     -- volle Wasserflasche
		{ 1000, 80 },
		{ 2000, 55 },
		{ 3500, 38 },
		{ 5000, 26 },
		{ 8000, 15 },
		{ 12000, 8 },
		{ 20000, 3 },
		{ 25000, 0 },
	},

	-- Waffen fliegen hoechstens so weit
	weaponRange = 50,

	-- Hoechste Abwurfgeschwindigkeit in Metern pro Sekunde
	maxSpeed = 42,

	-- Ab diesem Gewicht (Gramm) wird beidhaendig geworfen
	twoHands = 5000,

	-- Diese Items sind immer zu schwer, egal welches Gewicht in data/items.lua steht
	heavy = {
		'engine', 'i4_engine', 'v6_engine', 'v8_engine', 'v12_engine', 'ev_motor', 'transmission', 'traction_battery',
		'awd_drivetrain', 'rwd_drivetrain', 'fwd_drivetrain', 'armor_plating', 'mobile_dyno', 'mobile_dyno_monitor', 'bodybag_full', 'foodvan', 'burgerstand', 'hotdogstand',
		'stretcher', 'wheelchair', 'decon_tent', 'barrier_concrete', 'chem_table', 'chemistry_table', 'coke_table', 'coke_oven', 'drug_oven',
		'suspension', 'brick_press', 'boat_anchor', 'biertisch',
		'hydraulic_spreader', 'fire_fan', 'fire_light', 'barrier_road', 'barrier_arrow', 'barrier_water',
	},

	-- Feste Wurfweite fuer einzelne Items in Metern
	items = {
		-- beispiel_item = 25,

		-- Polizei: leicht, aber sperrig
		cone = 12, cone_big = 8, road_pole = 10, warning_light = 20, wheel_clamp = 6, cleaning_cloth = 8,

		-- Feuerwehr und Rettungsdienst
		fire_cone = 12, hose_b = 8, hose_c = 10, suction_hose = 6, fire_nozzle = 20, hose_distributor = 6,
		scba = 4, scba_bottle = 8, scba_board = 15, abc_suit = 8, vehicle_stabilisers = 6, fire_chainsaw = 4,
		oil_binder = 8, chem_binder = 8, rescue_rope = 12, animal_carrier = 4, fire_medkit = 12, leak_kit = 8,
		forensics_kit = 8, fire_accelerant = 12, crutch = 10,

		simcard = 15,

		-- Drogenpaket (loses Pulver, Pillen und Kleinkram fliegt nicht weit)
		dr_baggy = 5,
		dr_coke_fish = 6, dr_coke_colombia = 6, dr_coke_pink = 6, dr_fent_ghost = 6, dr_fent_moon = 6,
		dr_fent_viper = 6, dr_heroin_brown = 6, dr_heroin_white = 6, dr_ket_special = 6, dr_ket_purple = 6,
		dr_ket_arctic = 6, dr_speed_white = 6, dr_speed_yellow = 6, dr_speed_pink = 6,
		dr_filter = 12, dr_soil = 12, dr_substrate = 12, dr_mdma = 12, dr_weed_seed_kush = 12,
		dr_weed_seed_haze = 12, dr_weed_seed_lemon = 12, dr_meth_blue = 12, dr_meth_white = 12, dr_meth_red = 12,
		dr_coke_paste_fish = 12, dr_coke_paste_colombia = 12, dr_coke_paste_pink = 12,
		dr_pot = 15, dr_meth_raw_blue = 15, dr_meth_raw_white = 15, dr_meth_raw_red = 15, dr_crack_white = 15,
		dr_crack_yellow = 15, dr_crack_pink = 15, dr_fent_pill_ghost = 15, dr_fent_pill_moon = 15, dr_fent_pill_viper = 15,
		dr_xtc_heart = 15, dr_xtc_skull = 15, dr_xtc_diamond = 15,
		dr_gloves = 20, dr_heroin_tar = 20,
		dr_solvent = 25, dr_foil = 25, dr_opium = 25,
		dr_hash_afghan = 30, dr_hash_maroc = 30, dr_hash_gold = 30,
		dr_gas = 40, dr_bakepowder = 40,
		dr_coke_brick_fish = 50, dr_coke_brick_colombia = 50, dr_coke_brick_pink = 50,
	},

	-- Leichte Sachen bremst die Luft: range = hoechstens so weit, drag = Luftwiderstand im Flug
	classes = {
		default = { drag = 0.002 },
		paper = { range = 6, drag = 0.15 },
		plant = { range = 7, drag = 0.12 },
		cloth = { range = 15, drag = 0.05 },
		bag = { range = 30, drag = 0.015 },
		cup = { range = 30, drag = 0.015 },
		card = { range = 25, drag = 0.02 },
		stick = { range = 20, drag = 0.03 },
		money = { range = 15, drag = 0.03 },
		coin = { range = 70, drag = 0.003 },
	},

	-- Was geht kaputt? speed = Aufprall in Metern pro Sekunde.
	--   splitter  zerspringt, es bleiben nur Scherben liegen
	--   kaputt    bleibt als kaputter Gegenstand liegen
	-- Beides laesst sich nicht mehr aufheben.
	breaking = {
		classes = {
			glass = { speed = 5.0, mode = 'splitter' },
			device = { speed = 9.0, mode = 'kaputt' },
		},

		items = {
			ei = { speed = 2.5, mode = 'splitter', shards = false },
			eier_pack = { speed = 5.0, mode = 'kaputt' },
			default_lamp = { speed = 5.0, mode = 'splitter' },
			warning_light = { speed = 9.0, mode = 'kaputt' },
			door_camera = { speed = 9.0, mode = 'kaputt' },
			gas_detector = { speed = 9.0, mode = 'kaputt' },
			fire_pager = { speed = 9.0, mode = 'kaputt' },
			tablet_hack = { speed = 9.0, mode = 'kaputt' },
			-- zum Abschalten: item = false
		},

		shards = { 'ng_proc_brkbottle_02a', 'ng_proc_brkbottle_02b', 'ng_proc_brkbottle_02d', 'ng_proc_brkbottle_02f' },
		minutes = 10, -- so lange liegen die Reste
	},

	-- Prop fuer Items, die in data/itemprops.lua fehlen. Auf den Boden legen kann man die weiter nicht, werfen schon.
	fallbackProp = 'prop_paper_bag_small',

	anims = {
		aim = { dict = 'weapons@projectile@', clip = 'aimlive_m' },
		-- Wurf von locker bis fest. release = ms, bis das Item die Hand verlaesst
		soft = { dict = 'weapons@projectile@', clip = 'throw_l_fb_stand', duration = 900, release = 300 },
		medium = { dict = 'weapons@projectile@', clip = 'throw_m_fb_stand', duration = 900, release = 300 },
		hard = { dict = 'weapons@projectile@', clip = 'throw_h_fb_stand', duration = 900, release = 300 },
		carry = { dict = 'anim@heists@box_carry@', clip = 'idle' },
		both = { dict = 'anim@heists@narcotics@trash', clip = 'throw_b', duration = 1000, release = 450 },
	},
}
