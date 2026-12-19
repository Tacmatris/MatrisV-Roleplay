-- RDR shops for the RedM / VORP port.
-- Prices are written in DOLLARS (1.25 = $1.25); money / gold are stored in cents internally.
-- Use currency = 'gold' to sell for gold instead of dollars.
--
-- IMPORTANT: the coordinates are approximate positions of the shop counters in the towns.
-- Check them in game (e.g. with a coords command) and adjust them for your map / MLOs.
-- Blip ids are RDR blip sprite names (converted with joaat), e.g. 'blip_shop_store'.

local generalStock = {
	{ name = 'consumable_bread', price = 0.40 },
	{ name = 'consumable_cornbread', price = 0.35 },
	{ name = 'consumable_crackers', price = 0.30 },
	{ name = 'consumable_hardtack', price = 0.20 },
	{ name = 'consumable_cheese', price = 0.80 },
	{ name = 'consumable_jerky', price = 0.60 },
	{ name = 'consumable_salted_pork', price = 1.00 },
	{ name = 'consumable_canned_beans', price = 0.50 },
	{ name = 'consumable_canned_kidney_beans', price = 0.50 },
	{ name = 'consumable_canned_corn', price = 0.45 },
	{ name = 'consumable_canned_peas', price = 0.45 },
	{ name = 'consumable_canned_peaches', price = 0.80 },
	{ name = 'consumable_canned_apricots', price = 0.80 },
	{ name = 'consumable_canned_salmon', price = 1.20 },
	{ name = 'consumable_canned_corned_beef', price = 1.10 },
	{ name = 'consumable_apple', price = 0.15 },
	{ name = 'consumable_carrot', price = 0.10 },
	{ name = 'consumable_chocolate', price = 0.60 },
	{ name = 'consumable_candy', price = 0.20 },
	{ name = 'consumable_coffee', price = 0.75 },
	{ name = 'consumable_water', price = 0.25 },
	{ name = 'consumable_sarsaparilla', price = 0.40 },
	{ name = 'consumable_bandage', price = 0.75 },
	{ name = 'tonic_health_cure', price = 3.00 },
	{ name = 'tonic_snake_oil', price = 3.00 },
	{ name = 'tonic_stamina', price = 2.50 },
	{ name = 'consumable_soap', price = 0.25 },
	{ name = 'consumable_cigarette', price = 0.15 },
	{ name = 'consumable_cigar', price = 0.50 },
	{ name = 'consumable_chewing_tobacco', price = 0.40 },
	{ name = 'provision_matches', price = 0.10 },
	{ name = 'provision_lamp_oil', price = 0.50 },
	{ name = 'provision_sugar', price = 0.40 },
	{ name = 'provision_flour', price = 0.60 },
	{ name = 'provision_salt', price = 0.20 },
	{ name = 'provision_rope', price = 1.50 },
	{ name = 'kit_canteen', price = 1.50 },
	{ name = 'kit_campfire', price = 2.00 },
	{ name = 'kit_bedroll', price = 10.00 },
	{ name = 'kit_pocket_watch', price = 12.00 },
	{ name = 'kit_compass', price = 4.00 },
	{ name = 'kit_playing_cards', price = 0.50 },
	{ name = 'document_map', price = 1.00 },
	{ name = 'document_newspaper', price = 0.10 },
	{ name = 'bait_worm', price = 0.10 },
	{ name = 'bait_cricket', price = 0.15 },
	{ name = 'bait_bread', price = 0.05 },
	{ name = 'bait_cheese', price = 0.10 },
	{ name = 'bait_corn', price = 0.05 },
	{ name = 'bait_lure_river', price = 1.50 },
	{ name = 'bait_lure_lake', price = 1.50 },
	{ name = 'bait_lure_swamp', price = 1.50 },
	{ name = 'bait_herbivore', price = 1.00 },
	{ name = 'bait_predator', price = 1.25 },
	{ name = 'horse_hay', price = 0.25 },
	{ name = 'horse_oats', price = 0.75 },
	{ name = 'horse_carrot', price = 0.20 },
	{ name = 'horse_sugarcube', price = 0.30 },
	{ name = 'container_satchel', price = 8.00 },
	{ name = 'container_sack', price = 1.00 },
}

return {
	GeneralStore = {
		name = 'Gemischtwarenladen',
		blip = { id = 'blip_shop_store', name = 'Gemischtwarenladen' },
		inventory = generalStock,
		locations = {
			vec3(-324.63, 803.98, 117.88),   -- Valentine
			vec3(2824.90, -1319.70, 46.76),  -- Saint Denis
			vec3(1330.23, -1293.41, 77.02),  -- Rhodes
			vec3(-785.18, -1323.75, 43.88),  -- Blackwater
			vec3(-1789.66, -387.84, 160.33), -- Strawberry
			vec3(-3687.34, -2622.53, -13.43), -- Armadillo
			vec3(-5485.70, -2938.12, -0.40), -- Tumbleweed
			vec3(2932.78, 1365.69, 45.19),   -- Annesburg
		},
	},

	Gunsmith = {
		name = 'Büchsenmacher',
		blip = { id = 'blip_shop_gunsmith', name = 'Büchsenmacher' },
		inventory = {
			{ name = 'WEAPON_REVOLVER_CATTLEMAN', price = 50.00, license = 'weapon' },
			{ name = 'WEAPON_REVOLVER_DOUBLEACTION', price = 127.00, license = 'weapon' },
			{ name = 'WEAPON_REVOLVER_SCHOFIELD', price = 192.00, license = 'weapon' },
			{ name = 'WEAPON_REVOLVER_NAVY', price = 275.00, license = 'weapon' },
			{ name = 'WEAPON_REVOLVER_LEMAT', price = 317.00, license = 'weapon' },
			{ name = 'WEAPON_PISTOL_VOLCANIC', price = 150.00, license = 'weapon' },
			{ name = 'WEAPON_PISTOL_MAUSER', price = 450.00, license = 'weapon' },
			{ name = 'WEAPON_PISTOL_SEMIAUTO', price = 537.00, license = 'weapon' },
			{ name = 'WEAPON_PISTOL_M1899', price = 600.00, license = 'weapon' },
			{ name = 'WEAPON_REPEATER_CARBINE', price = 90.00, license = 'weapon' },
			{ name = 'WEAPON_REPEATER_WINCHESTER', price = 230.00, license = 'weapon' },
			{ name = 'WEAPON_REPEATER_HENRY', price = 315.00, license = 'weapon' },
			{ name = 'WEAPON_REPEATER_EVANS', price = 450.00, license = 'weapon' },
			{ name = 'WEAPON_RIFLE_VARMINT', price = 72.00, license = 'hunting' },
			{ name = 'WEAPON_RIFLE_SPRINGFIELD', price = 156.00, license = 'weapon' },
			{ name = 'WEAPON_RIFLE_BOLTACTION', price = 216.00, license = 'weapon' },
			{ name = 'WEAPON_SNIPERRIFLE_ROLLINGBLOCK', price = 411.00, license = 'weapon' },
			{ name = 'WEAPON_SNIPERRIFLE_CARCANO', price = 456.00, license = 'weapon' },
			{ name = 'WEAPON_SHOTGUN_DOUBLEBARREL', price = 95.00, license = 'weapon' },
			{ name = 'WEAPON_SHOTGUN_SAWEDOFF', price = 65.00, license = 'weapon' },
			{ name = 'WEAPON_SHOTGUN_PUMP', price = 207.00, license = 'weapon' },
			{ name = 'WEAPON_SHOTGUN_REPEATING', price = 305.00, license = 'weapon' },
			{ name = 'WEAPON_SHOTGUN_SEMIAUTO', price = 540.00, license = 'weapon' },
			{ name = 'WEAPON_BOW', price = 25.00, license = 'hunting' },
			{ name = 'WEAPON_MELEE_KNIFE', price = 4.00 },
			{ name = 'WEAPON_MELEE_HATCHET', price = 6.00 },
			{ name = 'WEAPON_MELEE_MACHETE', price = 30.00 },
			{ name = 'WEAPON_MELEE_LANTERN', price = 6.00 },
			{ name = 'WEAPON_MELEE_TORCH', price = 1.00 },
			{ name = 'WEAPON_LASSO', price = 10.00 },
			{ name = 'WEAPON_FISHINGROD', price = 8.00 },
			{ name = 'WEAPON_KIT_BINOCULARS', price = 15.00 },
			{ name = 'WEAPON_THROWN_THROWING_KNIVES', price = 2.00, license = 'weapon' },
			{ name = 'WEAPON_THROWN_TOMAHAWK', price = 5.00, license = 'weapon' },
			{ name = 'WEAPON_THROWN_BOLAS', price = 3.00 },
			{ name = 'ammo_revolver', price = 0.08 },
			{ name = 'ammo_revolver_express', price = 0.20 },
			{ name = 'ammo_revolver_high_velocity', price = 0.25 },
			{ name = 'ammo_revolver_split_point', price = 0.25 },
			{ name = 'ammo_pistol', price = 0.08 },
			{ name = 'ammo_pistol_express', price = 0.20 },
			{ name = 'ammo_pistol_high_velocity', price = 0.25 },
			{ name = 'ammo_pistol_split_point', price = 0.25 },
			{ name = 'ammo_repeater', price = 0.10 },
			{ name = 'ammo_repeater_express', price = 0.22 },
			{ name = 'ammo_repeater_high_velocity', price = 0.28 },
			{ name = 'ammo_repeater_split_point', price = 0.28 },
			{ name = 'ammo_rifle', price = 0.15 },
			{ name = 'ammo_rifle_express', price = 0.30 },
			{ name = 'ammo_rifle_high_velocity', price = 0.35 },
			{ name = 'ammo_rifle_split_point', price = 0.35 },
			{ name = 'ammo_22', price = 0.05 },
			{ name = 'ammo_shotgun', price = 0.15 },
			{ name = 'ammo_shotgun_slug', price = 0.30 },
			{ name = 'ammo_arrow', price = 0.10 },
			{ name = 'ammo_arrow_small_game', price = 0.10 },
			{ name = 'ammo_arrow_improved', price = 0.25 },
			{ name = 'kit_gun_oil', price = 1.00 },
			{ name = 'kit_gun_cleaning', price = 3.00 },
			{ name = 'container_ammo_box', price = 4.00 },
		},
		locations = {
			vec3(-281.20, 780.60, 119.50),   -- Valentine
			vec3(1322.60, -1322.40, 77.90),  -- Rhodes
			vec3(2715.90, -1285.00, 49.60),  -- Saint Denis
			vec3(2946.50, 1319.60, 44.80),   -- Annesburg
			vec3(-5508.10, -2964.40, -0.60), -- Tumbleweed
		},
	},

	Doctor = {
		name = 'Arztpraxis',
		blip = { id = 'blip_shop_doctor', name = 'Arzt' },
		inventory = {
			{ name = 'consumable_bandage', price = 0.75 },
			{ name = 'consumable_bandage_herbal', price = 1.50 },
			{ name = 'consumable_ointment', price = 1.20 },
			{ name = 'consumable_smelling_salts', price = 1.00 },
			{ name = 'tonic_health_cure', price = 3.00 },
			{ name = 'tonic_health_cure_special', price = 6.00 },
			{ name = 'tonic_snake_oil', price = 3.00 },
			{ name = 'tonic_miracle', price = 5.00 },
			{ name = 'tonic_stamina', price = 2.50 },
			{ name = 'tonic_antidote', price = 2.00 },
			{ name = 'tonic_cough_syrup', price = 1.00 },
			{ name = 'tonic_valerian', price = 3.50 },
			{ name = 'tonic_ginseng_elixir', price = 3.50 },
			{ name = 'tonic_horse_medicine', price = 4.00 },
			{ name = 'tonic_horse_stimulant', price = 3.00 },
			{ name = 'tonic_horse_reviver', price = 8.00 },
			{ name = 'consumable_cover_scent', price = 2.00 },
		},
		locations = {
			vec3(-288.20, 808.50, 119.40),   -- Valentine
			vec3(2721.30, -1233.40, 50.40),  -- Saint Denis
			vec3(-1803.20, -431.00, 158.80), -- Strawberry
		},
	},

	Saloon = {
		name = 'Saloon',
		blip = { id = 'blip_saloon', name = 'Saloon' },
		inventory = {
			{ name = 'consumable_beer', price = 0.25 },
			{ name = 'consumable_whiskey', price = 1.50 },
			{ name = 'consumable_bourbon', price = 1.75 },
			{ name = 'consumable_rum', price = 1.50 },
			{ name = 'consumable_gin', price = 1.25 },
			{ name = 'consumable_brandy', price = 3.00 },
			{ name = 'consumable_tequila', price = 1.50 },
			{ name = 'consumable_wine', price = 2.00 },
			{ name = 'consumable_champagne', price = 6.00 },
			{ name = 'consumable_lemonade', price = 0.20 },
			{ name = 'consumable_coffee', price = 0.50 },
			{ name = 'consumable_stew', price = 1.00 },
			{ name = 'consumable_beans_bacon', price = 0.80 },
			{ name = 'consumable_steak', price = 1.50 },
			{ name = 'consumable_cigar', price = 0.50 },
			{ name = 'kit_playing_cards', price = 0.50 },
			{ name = 'kit_dice', price = 0.75 },
		},
		locations = {
			vec3(-313.70, 805.40, 118.98),   -- Valentine
			vec3(2638.60, -1225.00, 53.38),  -- Saint Denis
			vec3(1340.20, -1374.60, 80.48),  -- Rhodes
			vec3(-817.60, -1318.60, 43.68),  -- Blackwater
		},
	},

	Butcher = {
		name = 'Metzgerei',
		blip = { id = 'blip_shop_butcher', name = 'Metzger' },
		inventory = {
			{ name = 'meat_game_raw', price = 0.60 },
			{ name = 'meat_beef_raw', price = 0.80 },
			{ name = 'meat_pork_raw', price = 0.70 },
			{ name = 'meat_bird_raw', price = 0.40 },
			{ name = 'consumable_sausage', price = 0.60 },
			{ name = 'consumable_ham', price = 1.00 },
			{ name = 'consumable_bacon', price = 0.70 },
			{ name = 'animal_fat', price = 0.30 },
			{ name = 'provision_salt', price = 0.20 },
			{ name = 'provision_lard', price = 0.40 },
		},
		locations = {
			vec3(-341.30, 767.50, 116.70),   -- Valentine
			vec3(2816.40, -1322.60, 46.60),  -- Saint Denis
			vec3(1297.00, -1278.00, 75.90),  -- Rhodes
			vec3(-753.60, -1285.00, 43.40),  -- Blackwater
		},
	},

	Stable = {
		name = 'Stallungen',
		blip = { id = 'blip_shop_horse', name = 'Stall' },
		inventory = {
			{ name = 'horse_hay', price = 0.25 },
			{ name = 'horse_oats', price = 0.75 },
			{ name = 'horse_oatcake', price = 1.20 },
			{ name = 'horse_reviving_oats', price = 2.50 },
			{ name = 'horse_carrot', price = 0.20 },
			{ name = 'horse_apple', price = 0.20 },
			{ name = 'horse_celery', price = 0.25 },
			{ name = 'horse_sugarcube', price = 0.30 },
			{ name = 'horse_peppermint', price = 0.40 },
			{ name = 'tonic_horse_medicine', price = 4.00 },
			{ name = 'tonic_horse_stimulant', price = 3.00 },
			{ name = 'tonic_horse_reviver', price = 8.00 },
			{ name = 'consumable_horse_ointment', price = 1.50 },
			{ name = 'kit_horse_brush', price = 2.00 },
			{ name = 'kit_hoof_pick', price = 0.75 },
			{ name = 'provision_horseshoe', price = 1.00 },
			{ name = 'provision_saddle_soap', price = 0.75 },
			{ name = 'provision_horse_blanket', price = 6.00 },
		},
		locations = {
			vec3(-366.80, 782.00, 116.20),   -- Valentine
			vec3(2508.00, -1453.00, 46.60),  -- Saint Denis
			vec3(-873.40, -1365.70, 43.50),  -- Blackwater
		},
	},

	Fence = {
		name = 'Hehler',
		blip = { id = 'blip_shop_fence', name = 'Hehler' },
		inventory = {
			{ name = 'kit_lockpick', price = 2.00 },
			{ name = 'kit_crowbar', price = 5.00 },
			{ name = 'provision_rope', price = 2.00 },
			{ name = 'container_sack', price = 1.50 },
			{ name = 'consumable_moonshine', price = 2.00 },
			{ name = 'consumable_cocaine_gum', price = 1.00 },
			{ name = 'WEAPON_THROWN_DYNAMITE', price = 12.00 },
			{ name = 'WEAPON_THROWN_MOLOTOV', price = 4.00 },
			{ name = 'provision_gunpowder', price = 1.50 },
			{ name = 'provision_fuse', price = 0.50 },
		},
		locations = {
			vec3(1420.50, 375.60, 90.30),    -- Emerald Ranch
		},
	},

	SheriffArmory = {
		name = 'Waffenkammer des Sheriffs',
		groups = shared.police,
		inventory = {
			{ name = 'WEAPON_REVOLVER_CATTLEMAN', price = 0 },
			{ name = 'WEAPON_REVOLVER_SCHOFIELD', price = 0, grade = 2 },
			{ name = 'WEAPON_REPEATER_CARBINE', price = 0 },
			{ name = 'WEAPON_REPEATER_WINCHESTER', price = 0, grade = 2 },
			{ name = 'WEAPON_SHOTGUN_PUMP', price = 0, grade = 3 },
			{ name = 'WEAPON_LASSO_REINFORCED', price = 0 },
			{ name = 'ammo_revolver', price = 0 },
			{ name = 'ammo_repeater', price = 0 },
			{ name = 'ammo_shotgun', price = 0 },
			{ name = 'kit_handcuffs', price = 0 },
			{ name = 'kit_handcuff_key', price = 0 },
			{ name = 'consumable_bandage', price = 0 },
			{ name = 'document_warrant', price = 0 },
			{ name = 'document_wanted_poster', price = 0 },
		},
		locations = {
			vec3(-277.50, 805.00, 119.38),   -- Valentine
			vec3(1361.40, -1303.00, 77.70),  -- Rhodes
			vec3(2508.30, -1309.00, 48.95),  -- Saint Denis
			vec3(-764.00, -1272.00, 44.00),  -- Blackwater
			vec3(-1810.00, -350.00, 164.60), -- Strawberry
		},
	},
}
