-- ============================================================================
--  Einstellungen: Items ablegen, aus dem Auto werfen, leere Becher
--  Welches Item welches Prop bekommt, steht in data/itemprops.lua
-- ============================================================================
return {
	-- Nach so vielen Minuten verschwindet ein abgelegtes Item (0 = erst beim Server-Neustart)
	despawnMinutes = 60,

	-- Entfernung in Metern, ab der die Props sichtbar werden
	renderDistance = 120.0,

	-- Entfernung, aus der man ein Item mit ox_target aufheben kann
	pickupDistance = 2.2,

	-- Prop fuer Waffen, deren Modell der Client nicht kennt
	weaponFallback = 'prop_gun_case_01',

	-- Prop fuer Drops mit mehreren Items (z.B. Tod, CustomDrop anderer Scripts).
	-- nil = Convar "inventory:dropmodel"
	bagModel = nil,

	-- Wurf zu Fuss (Meter pro Sekunde)
	foot = {
		anim = { dict = 'mp_weapon_drop', clip = 'drop_bh', duration = 900, release = 350 },
		forward = 1.3,
		up = 0.5,
	},

	-- Wurf aus dem Fahrzeug. Die Geschwindigkeit des Autos kommt automatisch dazu.
	-- Das Inventar schliesst sich vorher von selbst.
	vehicle = {
		-- Wer links sitzt, haelt die linke Hand raus, wer rechts sitzt, die rechte. Das gilt auch fuer
		-- Rechtslenker: Es zaehlt, wo man im Fahrzeug sitzt, nicht die Sitznummer.
		-- { links, rechts } fuer vorne und hinten
		anims = {
			default = {
				front = { { dict = 'veh@drivebystd_ds_grenades', clip = 'throw_90l' }, { dict = 'veh@drivebystd_ps_grenades', clip = 'throw_90r' } },
				rear = { { dict = 'veh@drivebystd_rds_grenades', clip = 'throw_90l' }, { dict = 'veh@drivebystd_rps_grenades', clip = 'throw_90r' } },
			},
			van = {
				front = { { dict = 'veh@drivebyvan_ds_grenades', clip = 'throw_90l' }, { dict = 'veh@drivebyvan_ps_grenades', clip = 'throw_90r' } },
				rear = { { dict = 'veh@drivebyvan_rds_grenades', clip = 'throw_90l' }, { dict = 'veh@drivebyvan_rps_grenades', clip = 'throw_90r' } },
			},
			truck = {
				front = { { dict = 'veh@drivebytruck@ds_grenade', clip = 'throw_90l' }, { dict = 'veh@drivebytruck@ps_grenade', clip = 'throw_90r' } },
			},
			bike = {
				front = { { dict = 'veh@drivebybike@sport@front@grenade', clip = 'throw_90l' }, { dict = 'veh@drivebybike@sport@front@grenade', clip = 'throw_90r' } },
				rear = { { dict = 'veh@drivebybike@sport@rear@grenade', clip = 'throw_90l' }, { dict = 'veh@drivebybike@sport@rear@grenade', clip = 'throw_90r' } },
			},
			quad = {
				front = { { dict = 'veh@drivebybike@quad@front@grenade', clip = 'throw_90l' }, { dict = 'veh@drivebybike@quad@front@grenade', clip = 'throw_90r' } },
			},
			bicycle = {
				front = { { dict = 'veh@drivebybicycle@cruiser@grenade', clip = 'throw_90l' }, { dict = 'veh@drivebybicycle@cruiser@grenade', clip = 'throw_90r' } },
			},
		},
		duration = 1000,
		release = 800,        -- spaetestens nach so vielen ms loest sich das Item aus der Hand (sonst beim Schwung nach draussen)
		side = 1.8,           -- Schwung nach draussen (Meter pro Sekunde)
		up = 0.8,             -- Schwung nach oben
		window = true,        -- Fenster runter und danach wieder hoch
		windowLead = 350,     -- ms, die das Fenster Vorsprung vor dem Wurf hat
		windowOpenTime = 1500,
	},

	-- Physik der Props: Welches Item zu welcher Klasse gehoert, steht in data/itemphysics.lua
	--   shape     'box' (Kiste), 'roll' (Dose, Flasche: rollt), 'ball' (rund)
	--   bounce    wie stark es abprallt (0 = gar nicht, 1 = Gummiball)
	--   friction  Reibung am Boden (klein = rutscht weit)
	--   rolling   wie schnell das Rollen ausgebremst wird (klein = rollt lange)
	--   drag      Luftwiderstand (gross = segelt langsam und bleibt hinter dem Auto zurueck)
	--   spin      wie stark es sich beim Werfen dreht (Umdrehungen grob in rad/s)
	physics = {
		can = { shape = 'roll', bounce = 0.35, friction = 0.45, rolling = 0.015, drag = 0.025, spin = 9.0 },
		glass = { shape = 'roll', bounce = 0.22, friction = 0.45, rolling = 0.015, drag = 0.008, spin = 7.0 },
		plastic = { shape = 'roll', bounce = 0.35, friction = 0.45, rolling = 0.018, drag = 0.03, spin = 8.0 },
		cup = { shape = 'roll', bounce = 0.25, friction = 0.5, rolling = 0.02, drag = 0.12, spin = 7.0 },
		stick = { shape = 'roll', bounce = 0.2, friction = 0.5, rolling = 0.02, drag = 0.06, spin = 9.0 },
		tyre = { shape = 'roll', bounce = 0.45, friction = 0.8, rolling = 0.02, drag = 0.004, spin = 2.0 },
		fruit = { shape = 'ball', bounce = 0.25, friction = 0.6, rolling = 0.03, drag = 0.01, spin = 7.0 },
		food = { shape = 'box', bounce = 0.08, friction = 0.75, rolling = 0.1, drag = 0.02, spin = 5.0 },
		paper = { shape = 'box', bounce = 0.02, friction = 0.6, rolling = 0.1, drag = 0.45, spin = 5.0 },
		card = { shape = 'box', bounce = 0.12, friction = 0.4, rolling = 0.05, drag = 0.09, spin = 10.0 },
		money = { shape = 'box', bounce = 0.05, friction = 0.6, rolling = 0.1, drag = 0.03, spin = 6.0 },
		coin = { shape = 'box', bounce = 0.4, friction = 0.35, rolling = 0.02, drag = 0.01, spin = 14.0 },
		bag = { shape = 'box', bounce = 0.03, friction = 0.7, rolling = 0.15, drag = 0.08, spin = 5.0 },
		cloth = { shape = 'box', bounce = 0.02, friction = 0.85, rolling = 0.2, drag = 0.12, spin = 3.0 },
		small = { shape = 'box', bounce = 0.25, friction = 0.5, rolling = 0.04, drag = 0.012, spin = 8.0 },
		box = { shape = 'box', bounce = 0.1, friction = 0.7, rolling = 0.08, drag = 0.02, spin = 2.5 },
		device = { shape = 'box', bounce = 0.18, friction = 0.45, rolling = 0.05, drag = 0.008, spin = 5.0 },
		heavy = { shape = 'box', bounce = 0.12, friction = 0.8, rolling = 0.08, drag = 0.003, spin = 2.5 },
		stone = { shape = 'box', bounce = 0.18, friction = 0.7, rolling = 0.05, drag = 0.004, spin = 5.0 },
		plant = { shape = 'box', bounce = 0.02, friction = 0.7, rolling = 0.15, drag = 0.3, spin = 4.0 },
	},

	-- Leere Becher, die nach dem Trinken fallen gelassen werden
	litter = {
		enabled = true,
		despawnMinutes = 10,
		max = 150,            -- so viele Becher liegen hoechstens gleichzeitig herum
		pickup = true,        -- mit ox_target wegraeumen (gibt kein Item)

		-- Ersatz, falls ein Becher-Prop aus data/items.lua auf dem Client nicht existiert
		fallback = 'p_amb_coffeecup_01',

		models = {
			-- Becher
			'prop_cs_paper_cup',
			'prop_plastic_cup_02',
			'apa_prop_cs_plastic_cup_01',
			'prop_fib_coffee',
			'prop_coffee_cup',
			'p_amb_coffeecup_01',
			'ng_proc_coffee_01a',
			'prop_food_bs_juice01',
			'prop_food_bs_juice02',
			'prop_food_bs_juice03',
			'prop_food_cb_juice01',
			'prop_food_cb_juice02',
			'prop_food_juice01',
			'prop_food_juice02',
			'prop_food_bs_coffee',
			'prop_food_cb_coffee',
			'prop_food_coffee',

			-- Dosen und Flaschen: zum Aktivieren die zwei Striche davor entfernen
			-- 'prop_ecola_can',
			-- 'prop_ld_can_01',
			-- 'ng_proc_sodacan_01a',
			-- 'ng_proc_sodacan_01b',
			-- 'prop_ld_flow_bottle',
			-- 'prop_amb_beer_bottle',
		},
	},
}
