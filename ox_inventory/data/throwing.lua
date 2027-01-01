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
	},

	-- Feste Wurfweite fuer einzelne Items in Metern
	items = {
		-- beispiel_item = 25,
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
