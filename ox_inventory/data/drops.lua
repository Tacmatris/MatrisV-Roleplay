-- ============================================================================
--  Einstellungen: Items ablegen, aus dem Auto werfen, leere Becher
--  Welches Item welches Prop bekommt, steht in data/itemprops.lua
-- ============================================================================
return {
	-- Nach so vielen Minuten verschwindet ein abgelegtes Item (0 = erst beim Server-Neustart)
	despawnMinutes = 60,

	-- Entfernung in Metern, ab der die Props sichtbar werden
	renderDistance = 70.0,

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
		-- Fahrer / Beifahrer / hinten links / hinten rechts
		anims = {
			[-1] = { dict = 'veh@drivebystd_ds_grenades', clip = 'throw_90l' },
			[0] = { dict = 'veh@drivebystd_ps_grenades', clip = 'throw_90r' },
			[1] = { dict = 'veh@drivebystd_rds_grenades', clip = 'throw_90l' },
			[2] = { dict = 'veh@drivebystd_rps_grenades', clip = 'throw_90r' },
		},
		duration = 1000,
		release = 800,        -- spaetestens nach so vielen ms loest sich das Item aus der Hand (sonst beim Schwung nach draussen)
		side = 1.8,           -- Schwung nach draussen (Meter pro Sekunde)
		up = 0.8,             -- Schwung nach oben
		window = true,        -- Fenster runter und danach wieder hoch
		windowLead = 350,     -- ms, die das Fenster Vorsprung vor dem Wurf hat
		windowOpenTime = 1500,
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
