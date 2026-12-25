---wip types

---@class OxShop
---@field name string
---@field blip? { id: number, colour: number, scale: number }
---@field inventory { name: string, price: number, count?: number, currency?: string }
---@field locations? vector3[]
---@field targets? { loc: vector3, length: number, width: number, heading: number, minZ: number, maxZ: number, distance: number, debug?: boolean, drawSprite?: boolean }[]
---@field groups? string | string[] | { [string]: number }

return {
	General = {
		name = 'Shop',
		blip = {
			id = 59, colour = 69, scale = 0.6
		}, 
		inventory = {
			{ name = 'water', price = 1 },
			{ name = 'cola', price = 2 },
			{ name = 'drpepper', price = 2 },
			{ name = 'xrade1', price = 2},
			{ name = 'xrade2', price = 2},
			{ name = 'xrade3', price = 2},
			{ name = 'milk', price = 2},
			{ name = 'spryte', price = 2},
			{ name = 'reddoge', price = 2},
			{ name = 'beer', price = 2},
			{ name = 'chocolate', price = 2},
			{ name = 'chips', price = 5},
			{ name = 'sandwich', price = 5},
			{ name = 'lighter', price = 2},
			{ name = 'scratchcard', price = 50},
			{ name = 'cigarette_redwood_pack', price = 13},
			{ name = 'cigarette_debonair_pack', price = 12},
			{ name = 'cigar_estancia_pack', price = 12},
			{ name = 'vape_1_blue', price = 16},
			{ name = 'vape_2_blue', price = 16},
			{ name = 'vape_2_yellow', price = 16},
		}, 
		locations = {
            -- 24/7, LTD & Tankstellen (unter die Map verschoben)
            vector3(25.7470, -1345.5969, 29.4970),
            vector3(-47.1594, -1756.4236, 29.4210),
            vector3(1135.8381, -983.8411, 46.4158),
            vector3(374.2095, 327.7439, 103.5664),
            vector3(-1488.1847, -378.1051, 40.1634),
            vector3(-707.4091, -913.0303, 19.2156),
            vector3(-1821.5764, 793.8839, 138.1162),
            vector3(-3041.0093, 585.2189, 7.9089),
            vector3(-3243.9043, 1001.4077, 12.8307),
            vector3(548.0792, 2669.1184, 42.1565),
            vector3(1960.2458, 3742.2935, 32.3438),
            vector3(1699.5308, 4923.4541, 42.0636),
            vector3(1729.9100, 6416.3018, 35.0372),
            vector3(162.4227, 6641.6792, 31.6986),
            vector3(-3945.0688, -3255.0662, 20.0057),

            -- DEINE 5 KOORDINATEN (Komplett unver�ndert auf der Map)
            vec3(-1487.5549, -379.1033, 40.0336),
            vec3(-2968.2429, 390.9107, 15.0433),
            vec3(1166.0199, 2708.9387, 38.1472),
            vec3(1392.5616, 3604.6846, 34.9887),
            vec3(433.9714, 5411.9204, 672.2859),			
            vec3(-2539.1475, 2310.2212, 33.2252),			
            vec3(-3944.8745, -3255.0361, 20.0057),			
            vec3(-2810.6768, -3675.8972, 11.6593),
            vec3(2555.5776, 382.1595, 108.6229),
            vec3(168.3259, -1548.4180, 29.2577),
            vec3(-345.3512, -1478.6289, 30.7555),																				
            vec3(646.3879, 262.1762, 103.3022),																				
            vec3(259.8341, 2595.2874, 46.3646),																																								
			
		},
	},

	ChilliardFood = {
		name = 'Shop',
		blip = {
			id = 59, colour = 69, scale = 0.6
		}, inventory = {
			{ name = 'cola', price = 2 },
			{ name = 'drpepper', price = 2 },
			{ name = 'xrade1', price = 2},
			{ name = 'xrade2', price = 2},
			{ name = 'xrade3', price = 2},
			{ name = 'chocolate', price = 2},
			{ name = 'chips', price = 8},
			{ name = 'sandwich', price = 5},
			{ name = 'cigarett', price = 9},
			{ name = 'lighter', price = 2},
			{ name = 'scratchcard', price = 50}
		}, locations = {
            vec3(142.5828, 5473.6924, 606.3065), -- Mount Chilliard
		}
	},

	ChilliardFood = {
		name = 'Fruit Stand',
		blip = {
			id = 478, colour = 69, scale = 0.4
		}, inventory = {
			{ name = 'apple', price = 2 },
			{ name = 'banana', price = 4 },
			{ name = 'erdbeere', price = 1},
			{ name = 'traubensaft', price = 6},
			{ name = 'hefe', price = 2},
			{ name = 'gurken', price = 4},
			{ name = 'zwiebel', price = 2},
			{ name = 'ei', price = 3},
			{ name = 'raps', price = 6},
			{ name = 'reis', price = 4},
			{ name = 'potato', price = 4},
			{ name = 'vanille', price = 16},
		}, locations = {
            vec3(-579.9845, -612.5487, 34.6807), 
            vec3(-3023.4673, 370.6935, 14.7063), 
            vec3(-2507.8506, 3616.5879, 13.7628), 
            vec3(-1045.4863, 5326.8340, 44.6676), 
            vec3(1983.4025, 3708.3911, 32.1217), 
            vec3(1800.2415, 4590.4307, 37.6853), 
            vec3(1969.8778, 3262.0862, 45.5937), 
		}
	},

	WalmartFood = {
		name = 'Walmart Essen',
		inventory = {
			{ name = 'chocolate', price = 2},
			{ name = 'chips', price = 8},
			{ name = 'sandwich', price = 5},
			{ name = 'fladenbrot', price = 4 },
			{ name = 'toastbrot', price = 2 },
		}, locations = {
            vector3(-574.1503, -611.4766, 34.6807),
            vector3(-3497.3560, -4106.0830, 851.0086),
		}	
	},

	WalmartFood2 = {
		name = 'Walmart Fr�chte',
		inventory = {
			{ name = 'apfel', price = 2 },
			{ name = 'ananas', price = 3},
			{ name = 'pfirsich', price = 3},
			{ name = 'avocado', price = 3},
			{ name = 'banane', price = 2},
			{ name = 'melone', price = 3},
			{ name = 'mango', price = 3},
			{ name = 'kirschen', price = 2},
			{ name = 'erdbeere', price = 1},
			{ name = 'lime', price = 1},
			
		}, locations = {
            vector3(-574.9387, -613.9005, 34.6807),
            vector3(-3500.7542, -4100.2886, 851.0091),  ------Paleto
            vector3(-3498.7361, -4098.1914, 851.0089),
            vector3(-3500.7827, -4096.2715, 851.0090),
            vector3(-3502.8413, -4098.2017, 851.0091),
		}	
	},
	
	WalmartFood3 = {
		name = 'Walmart Zutaten',
		inventory = {
			{ name = 'senf', price = 3},
			{ name = 'ketchup', price = 3},
			{ name = 'gurken', price = 5 },
			{ name = 'zwiebel', price = 3 },
			{ name = 'raps', price = 8 },
			{ name = 'reis', price = 4 },
			{ name = 'vanille', price = 12 },
			{ name = 'salatherz', price = 5 },
		}, locations = {
            vector3(-571.5222, -611.0118, 34.6807),
            vector3(-3502.9490, -4091.8506, 851.0088),
            vector3(-3498.8186, -4091.9521, 851.0088),
            vector3(-3494.1973, -4091.8572, 851.0088),
		}	
	},
	
	WalmartFood4 = {
		name = 'Walmart K�hlung',
		inventory = {

			{ name = 'ham', price = 15 },
			{ name = 'salami', price = 6 },
			{ name = 'wurst', price = 10 },
			{ name = 'cheeese', price = 9 },
			{ name = 'packaged_beef', price = 22 },
			{ name = 'packaged_chicken', price = 8 },
		
			
		}, locations = {
            vector3(-573.8815, -616.3348, 34.6807),
            vector3(-3492.1013, -4091.7971, 851.0088),
            vector3(-3504.0818, -4092.0664, 851.0088),
            vector3(-3508.0947, -4091.8789, 851.0088),
		}	
	},


	WalmartTrink = {
		name = 'Walmart Trinken',
		inventory = {
			{ name = 'water', price = 5 },
			{ name = 'cola', price = 9 },
			{ name = 'drpepper', price = 9 },
			{ name = 'xrade1', price = 2},
			{ name = 'xrade2', price = 2},
			{ name = 'xrade3', price = 2},
			{ name = 'icetea', price = 9},
			{ name = 'wine_chardonnay', price = 50},
			{ name = 'wine_merlot', price = 45},
			{ name = 'protein_shake', price = 5},
			{ name = 'whisky', price = 25},
			{ name = 'vodka', price = 30},
			{ name = 'tequila', price = 35},
			{ name = 'beer', price = 5},
			{ name = 'radler', price = 2},
			{ name = 'coffee_cup', price = 1},
			{ name = 'tschau_coffee', price = 5},
			{ name = 'milk', price = 2},
		}, locations = {
            vector3(-583.4326, -610.8301, 34.6807),
			vector3(-583.4329, -612.4269, 34.6807),
			vector3(-583.4270, -613.8725, 34.6807),
			vector3(-583.4326, -615.4487, 34.6807), 
			vector3(66.9915, -1761.5831, 29.2934),
			vector3(68.9380, -1763.3164, 29.2924),
                        vector3(-491.2263, -334.0201, 42.3279),
                        vector3(-3510.0142, -4100.1431, 851.0088), -----Paleto
                        vector3(-3510.0107, -4102.0239, 851.0088),		
		}
	},

	Walmart = {
		name = 'Walmart',
		inventory = {
			{ name = 'sleepingbag', price = 40 },
			{ name = 'lithium', price = 255 },
			{ name = 'radio', price = 50 },
			{ name = 'tape', price = 5 },
			{ name = 'binoculars', price = 150 },
			{ name = 'gazebo_1', price = 599 },
			{ name = 'gazebo_3', price = 599 },
			{ name = 'campfire', price = 20 },
			{ name = 'tent_1', price = 120 },
			{ name = 'tent_2', price = 120 },
			{ name = 'box', price = 10 },
			{ name = 'chair_1', price = 24 },
			{ name = 'chair_2', price = 25 },
			{ name = 'chair_3', price = 25 },
			{ name = 'gartenstuhl', price = 22 },
			{ name = 'aufklapptisch', price = 155 },
			{ name = 'bbq1', price = 399 },
			{ name = 'bbq2', price = 499 },
			{ name = 'burgerstand', price = 199 },
			{ name = 'hotdogstand', price = 399 },
			{ name = 'foodvan', price = 499 },
			{ name = 'gartenschirm', price = 1799 },
			{ name = 'gartenliege', price = 200 },
			{ name = 'gartentisch', price = 200 },
			{ name = 'schirmtisch', price = 60 },
			{ name = 'biertisch', price = 500 },
			{ name = 'flattv', price = 4500 },
			{ name = 'fireplace', price = 5000 },
			{ name = 'snowchains', price = 150 },
			{ name = 'poster', price = 20 },
			{ name = 'repair_kit', price = 500 },
			{ name = 'oxlyn_tower', price = 500 },
			{ name = 'oxlyn_studio21', price = 700 },
			{ name = 'oxlyn_nomad', price = 1500 },
			{ name = 'oxlyn_soundbar', price = 1200 },
			{ name = 'oxlyn_mini', price = 150 },
			{ name = 'backpack_small', price = 1500 },
			{ name = 'backpack_medium', price = 3000 },
			{ name = 'backpack_large', price = 5000 },
			{ name = 'wallet', price = 5 },
			{ name = 'lockpick', price = 10 },
			{ name = 'lockpick', price = 100 },

		}, locations = {
			vec3(-562.8121, -616.5304, 34.6807),
			vec3(-3495.9683, -4098.9116, 851.0088),
		}
	},

	WalmartWea = {
		name = 'walmart Heimbedarf',
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 199 },
			{ name = 'WEAPON_BAT', price = 169 },
			{ name = 'WEAPON_BALL', price = 59 },
			{ name = 'WEAPON_HAMMER', price = 119 },
			{ name = 'WEAPON_CROWBAR', price = 229 },
			{ name = 'WEAPON_WRENCH', price = 129 },
			{ name = 'WEAPON_GOLFCLUB', price = 499 },
			{ name = 'schraubenzieher', price = 169 },
			{ name = 'kabelschneider', price = 399 },
			{ name = 'schere', price = 119 },
			{ name = 'scharber', price = 59 },
			{ name = 'WEAPON_PICKAXE', price = 200 },
			{ name = 'drill', price = 979 },
			{ name = 'fishingrod', price = 500 },
			{ name = 'fishbait', price = 50 },
			{ name = 'huntingbait', price = 50 },
			{ name = 'turtlebait', price = 100 },
			{ name = 'cement', price = 68 },

		}, locations = {
			vec3(-560.8010, -616.5503, 34.6807),
			vec3( -3493.4966, -4098.6021, 851.0088),
		}	
	},
	
	Ammunation = {
		name = 'Ammunation',
		blip = {
			id = 110, colour = 69, scale = 0.8
		},
                inventory = {
			{ name = 'ammo-9', price = 5, },
			{ name = 'ammo-45', price = 5, },
			{ name = 'ammo-flare', price = 5, },
			{ name = 'ammo-firework', price = 5, },
			{ name = 'WEAPON_FIREWORK', price = 9000, metadata = { registered = true }, license = 'weapon' },
			{ name = 'WEAPON_PISTOL', price = 4500, metadata = { registered = true }, license = 'weapon' },
			{ name = 'WEAPON_SNSPISTOL', price = 1200, metadata = { registered = true }, license = 'weapon' },
			{ name = 'WEAPON_COMBATPISTOL', price = 5500, metadata = { registered = true }, license = 'weapon' },
			{ name = 'WEAPON_FLAREGUN', price = 900, metadata = { registered = true }, license = 'weapon' }

		}, locations = {
			vec3(810.25, -2157.60, 29.62)
		}, targets = {
			{ loc = vec3(808.86, -2158.50, 29.73), length = 0.6, width = 0.5, heading = 360.0, minZ = 29.6, maxZ = 30.0, distance = 2.0 }
		}
	},

	PBAmmunation = {
    		name = 'Paleto Bay Ammunation',
    		blip = {
        		id = 110, colour = 69, scale = 0.8
    		},
    		inventory = {
        		{ name = 'ammo-9', price = 5 },
        		{ name = 'ammo-45', price = 5 },
        		{ name = 'ammo-shotgun', price = 5 },
        		{ name = 'ammo-rifle', price = 5 },
        		{ name = 'ammo-flare', price = 5 },
        		{ name = 'ammo-firework', price = 5 },

        		{ name = 'WEAPON_firework', price = 9000, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_PISTOL', price = 4500, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_SNSPISTOL', price = 1200, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_COMBATPISTOL', price = 5500, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_APPISTOL', price = 99999, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_flaregun', price = 900, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_pumpshotgun_mk2', price = 8500, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_carbinerifle', price = 9500, metadata = { registered = true }, license = 'weapon' }

		}, locations = {
			vec3(-330.6523, 6084.0205, 31.4548)
		}, targets = {
			{ loc = vec3(808.86, -2158.50, 29.73), length = 0.6, width = 0.5, heading = 360.0, minZ = 29.6, maxZ = 30.0, distance = 2.0 }
		}
	},

	SSAmmunation = {
    		name = 'Sandy Shores Ammunation',
    		blip = {
        		id = 110, colour = 69, scale = 0.8
    		},
    		inventory = {
        		{ name = 'ammo-9', price = 5 },
        		{ name = 'ammo-45', price = 5 },
        		{ name = 'ammo-shotgun', price = 5 },
        		{ name = 'ammo-rifle', price = 5 },
        		{ name = 'ammo-flare', price = 5 },
        		{ name = 'ammo-firework', price = 5 },

        		{ name = 'WEAPON_firework', price = 9000, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_PISTOL', price = 4500, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_SNSPISTOL', price = 1200, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_COMBATPISTOL', price = 5500, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_APPISTOL', price = 99999, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_flaregun', price = 900, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_pumpshotgun_mk2', price = 8500, metadata = { registered = true }, license = 'weapon' },
        		{ name = 'WEAPON_carbinerifle', price = 9500, metadata = { registered = true }, license = 'weapon' }

		}, locations = {
			vec3(1692.6837, 3759.5652, 34.7053)
		}, targets = {
			{ loc = vec3(1692.6837, 3759.5652, 34.7053), length = 0.6, width = 0.5, heading = 212.0, minZ = 29.6, maxZ = 30.0, distance = 2.0 }
		}
	},
		
	HomelandArmoury = {
		name = 'Homeland Ausrüstung',
		groups = {['hls'] = 0},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 0 },
			{ name = 'WEAPON_NIGHTSTICK', price = 0 },
			{ name = 'WEAPON_STUNGUN_MP', price = 0, metadata = { registered = true, serial = 'HLS'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 0, metadata = { registered = true, serial = 'HLS' }},
			{ name = 'WEAPON_SPECIALCARBINE', price = 0, metadata = { registered = true, serial = 'HLS' }},
			{ name = 'WEAPON_CARBINERIFLE', price = 0, metadata = { registered = true, serial = 'HLS' }},
			{ name = 'WEAPON_SMG', price = 0, metadata = { registered = true, serial = 'HLS' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 0, metadata = { registered = true, serial = 'HLS' }},
			{ name = 'spikes', price = 0 },
			{ name = 'armor', price = 0 },
			{ name = 'ammo-9', price = 0},
			{ name = 'ammo-44', price = 0},
			{ name = 'ammo-rifle', price = 0},
			{ name = 'ammo-sniper', price = 0},
			{ name = 'ammo-musket', price = 0},
			{ name = 'ammo-shotgun', price = 0},
			{ name = 'ammo-flare', price = 0},
			{ name = 'at_clip_extended_pistol', price = 0},
			{ name = 'at_clip_extended_shotgun', price = 0},
			{ name = 'at_clip_extended_sniper', price = 0},
			{ name = 'at_clip_extended_smg', price = 0},
			{ name = 'at_clip_extended_rifle', price = 0},
			{ name = 'at_clip_extended_mg', price = 0},
			{ name = 'at_clip_drum_shotgun', price = 0},
			{ name = 'at_clip_drum_smg', price = 0},
			{ name = 'at_clip_drum_rifle', price = 0},
			{ name = 'at_grip', price = 0},
			{ name = 'at_barrel', price = 0},
			{ name = 'at_muzzle_flat', price = 0},
			{ name = 'at_suppressor_light', price = 0},
			{ name = 'at_suppressor_heavy', price = 0},
			{ name = 'at_compensator', price = 0},
			{ name = 'at_flashlight', price = 0},
			{ name = 'at_scope_small', price = 0},
			{ name = 'at_scope_medium', price = 0},
			{ name = 'at_scope_advanced', price = 0},
			{ name = 'at_scope_zoom', price = 0},
		
		}, locations = {
			vec3(1776.5017, 3646.7473, 35.6406),
			vec3(1777.8459, 3646.5737, 35.6406)
		}
	},

	PoliceArmoury = {
		name = 'LAPD Waffenkammer',
		groups = {['police'] = 0},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'POL'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 3500, metadata = { registered = true, serial = 'POL' }},
         		{ name = 'WEAPON_CARBINERIFLE', price = 6500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_Pistol', price = 7500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 3350, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
		
		}, locations = {
			vec3(485.3856, -995.2992, 30.6896),
			vec3(-140.6751, 10198.7188, 980.2679),
			vec3(-140.6751, 10198.7188, 980.2679),
			vec3(-140.6751, 10198.7188, 980.2679),
		}
	},

	PoliceArmoury2 = {
		name = 'LSPD Einsatzmittel',
		groups = {['police'] = 0},
		inventory = {
			{ name = 'handcuffs', price = 20 },
			{ name = 'bobbypin', price = 5 },
			{ name = 'zip_ties', price = 1 },
			{ name = 'knife', price = 15 },
			{ name = 'notepad', price = 5 },
			{ name = 'radio', price = 100 },
			{ name = 'bodycam', price = 50 },	
			{ name = 'dash_cam', price = 100 },
			{ name = 'fingerprint_scanner', price = 100 },
			{ name = 'breathalyzer', price = 100 },
			{ name = 'speed_camera', price = 10 },
			{ name = 'spike_strips', price = 500 },
			{ name = 'cone', price = 10 },
			{ name = 'barrier', price = 10 },
			{ name = 'worklight', price = 10 },
			{ name = 'cad_tablet', price = 100 },
			{ name = 'cad_phone', price = 100 },
			{ name = 'bodyarmor_3', price = 550 },
			{ name = 'tourniquet', price = 50 },
			{ name = 'quickclot', price = 5 },
			{ name = 'metal_riot_shield', price = 1000 },
		}, locations = {
			vec3(479.1515, -996.3555, 30.6925),
			vec3(-140.6751, 10198.7188, 980.2679),
			vec3(-140.6751, 10198.7188, 980.2679),
			vec3(-140.6751, 10198.7188, 980.2679),
		}
	},

	PoliceArmoury3 = {
		name = 'SWAT Waffenkammer & Einsatzmittel',
		groups = {['police'] = 7},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'POL'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 1500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_HEAVYPISTOL', price = 2500, metadata = { registered = true, serial = 'POL' }},	
			{ name = 'WEAPON_PISTOL', price = 1500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_GLOCK19GEN4', price = 2500, metadata = { registered = true, serial = 'POL' }},
         		{ name = 'WEAPON_CARBINERIFLE_MK2', price = 9500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_SMG', price = 6500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 5350, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_LBRS', price = 9500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_SNIPERRIFLE', price = 10500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-sniper', price = 4},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
			{ name = 'WEAPON_BZGAS', price = 1500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_STICKYBOMB', price = 500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'metal_riot_shield', price = 1000 },		
		}, locations = {
			vec3(482.4745, -995.2653, 30.6896),
		}
	},

	LSSDArmoury = {
		name = 'LSSD Waffenkammer',
		groups = {['lssd'] = 0},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'POL'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 3500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_heavypistol', price = 5500, metadata = { registered = true, serial = 'POL' }},	
         		{ name = 'WEAPON_CARBINERIFLE', price = 6500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_Pistol', price = 7500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_SMG', price = 3500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 3350, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
		
		}, locations = {
			vec3(487.6490, 2653.5386, 39.5193),
		}
	},

	LSSDARMORY = {
		name = 'LSSD Einsatzmittel',
		groups = {['lssd'] = 0},
		inventory = {
			{ name = 'handcuffs', price = 20 },
			{ name = 'bobbypin', price = 5 },
			{ name = 'zip_ties', price = 1 },
			{ name = 'knife', price = 15 },
			{ name = 'notepad', price = 5 },
			{ name = 'radio', price = 100 },
			{ name = 'bodycam', price = 50 },	
			{ name = 'dash_cam', price = 100 },
			{ name = 'fingerprint_scanner', price = 100 },
			{ name = 'breathalyzer', price = 100 },
			{ name = 'speed_camera', price = 10 },
			{ name = 'spike_strips', price = 500 },
			{ name = 'cone', price = 10 },
			{ name = 'barrier', price = 10 },
			{ name = 'worklight', price = 10 },
			{ name = 'cad_tablet', price = 100 },
			{ name = 'cad_phone', price = 100 },
			{ name = 'bodyarmor_3', price = 550 },
			{ name = 'tourniquet', price = 50 },
			{ name = 'quickclot', price = 5 },
			{ name = 'metal_riot_shield', price = 1000 },
		}, locations = {
			vec3(482.1166, 2651.3613, 39.5193),
		}
	},

	LSSDArmoury3 = {
		name = 'ERT Waffenkammer & Einsatzmittel',
		groups = {['lssd'] = 5},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'BCSO'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 1500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_HEAVYPISTOL', price = 2500, metadata = { registered = true, serial = 'BCSO' }},	
			{ name = 'WEAPON_PISTOL', price = 1500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_GLOCK19GEN4', price = 2500, metadata = { registered = true, serial = 'BCSO' }},
         		{ name = 'WEAPON_CARBINERIFLE_MK2', price = 9500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_SMG', price = 6500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 5350, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_LBRS', price = 9500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_SNIPERRIFLE', price = 10500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-sniper', price = 4},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
			{ name = 'WEAPON_BZGAS', price = 1500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_STICKYBOMB', price = 500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'metal_riot_shield', price = 1000 },		
		}, locations = {
			vec3(491.4726, 2653.1064, 39.5193),
		}
	},


	SAHPArmoury = {
		name = 'SAHP Waffenkammer',
		groups = {['sahp'] = 0},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'POL'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 3500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_heavypistol', price = 5500, metadata = { registered = true, serial = 'POL' }},	
         		{ name = 'WEAPON_CARBINERIFLE', price = 6500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_Pistol', price = 7500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_SMG', price = 3500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 3350, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
		
		}, locations = {
			vec3(-819.0931, 5379.5049, 30.8901),
		}
	},

	SAHPARMORY = {
		name = 'SAHP Einsatzmittel',
		groups = {['sahp'] = 0},
		inventory = {
			{ name = 'handcuffs', price = 20 },
			{ name = 'bobbypin', price = 5 },
			{ name = 'zip_ties', price = 1 },
			{ name = 'knife', price = 15 },
			{ name = 'notepad', price = 5 },
			{ name = 'radio', price = 100 },
			{ name = 'bodycam', price = 50 },	
			{ name = 'dash_cam', price = 100 },
			{ name = 'fingerprint_scanner', price = 100 },
			{ name = 'breathalyzer', price = 100 },
			{ name = 'speed_camera', price = 10 },
			{ name = 'spike_strips', price = 500 },
			{ name = 'cone', price = 10 },
			{ name = 'barrier', price = 10 },
			{ name = 'worklight', price = 10 },
			{ name = 'cad_tablet', price = 100 },
			{ name = 'cad_phone', price = 100 },
			{ name = 'bodyarmor_3', price = 550 },
			{ name = 'tourniquet', price = 50 },
			{ name = 'quickclot', price = 5 },
			{ name = 'metal_riot_shield', price = 1000 },
		}, locations = {
			vec3(-820.2770, 5381.6543, 30.8901),
		}
	},

	SAHPArmoury3 = {
		name = 'SRT Waffenkammer & Einsatzmittel',
		groups = {['sahp'] = 5},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'BCSO'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 1500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_HEAVYPISTOL', price = 2500, metadata = { registered = true, serial = 'BCSO' }},	
			{ name = 'WEAPON_PISTOL', price = 1500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_GLOCK19GEN4', price = 2500, metadata = { registered = true, serial = 'BCSO' }},
         		{ name = 'WEAPON_CARBINERIFLE_MK2', price = 9500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_SMG', price = 6500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 5350, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_LBRS', price = 9500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_SNIPERRIFLE', price = 10500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-sniper', price = 4},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
			{ name = 'WEAPON_BZGAS', price = 1500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'WEAPON_STICKYBOMB', price = 500, metadata = { registered = true, serial = 'BCSO' }},
			{ name = 'metal_riot_shield', price = 1000 },		
		}, locations = {
			vec3(-819.6850, 5377.2466, 30.8901),
		}
	},

	PatrolArmoury = {
		name = 'Border Patrol Waffenkammer',
		groups = {['bp'] = 0},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'BP'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 3500, metadata = { registered = true, serial = 'BP' }},
			{ name = 'WEAPON_heavypistol', price = 5500, metadata = { registered = true, serial = 'BP' }},	
         		{ name = 'WEAPON_CARBINERIFLE', price = 6500, metadata = { registered = true, serial = 'BP' }},
			{ name = 'WEAPON_BAR15', price = 7500, metadata = { registered = true, serial = 'BP' }},
			{ name = 'WEAPON_SMG', price = 3500, metadata = { registered = true, serial = 'BP' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 3350, metadata = { registered = true, serial = 'BP' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'BP' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
		
		}, locations = {
			vec3(1568.7555, 813.0645, 77.2141),
		}
	},

	PatrolArmoury2 = {
		name = 'Border Patrol Einsatzmittel',
		groups = {['bp'] = 0},
		inventory = {
			{ name = 'handcuffs', price = 20 },
			{ name = 'bobbypin', price = 5 },
			{ name = 'zip_ties', price = 1 },
			{ name = 'knife', price = 15 },
			{ name = 'notepad', price = 5 },
			{ name = 'radio', price = 100 },
			{ name = 'bodycam', price = 50 },	
			{ name = 'dash_cam', price = 100 },
			{ name = 'fingerprint_scanner', price = 100 },
			{ name = 'breathalyzer', price = 100 },
			{ name = 'speed_camera', price = 10 },
			{ name = 'spike_strips', price = 500 },
			{ name = 'cone', price = 10 },
			{ name = 'barrier', price = 10 },
			{ name = 'worklight', price = 10 },
			{ name = 'cad_tablet', price = 100 },
			{ name = 'cad_phone', price = 100 },
			{ name = 'bodyarmor_3', price = 550 },
			{ name = 'tourniquet', price = 50 },
			{ name = 'quickclot', price = 5 },
			{ name = 'metal_riot_shield', price = 1000 },
		
		}, locations = {
			vec3(1570.8655, 816.0635, 77.2141),
		}
	},

	PrisonArmoury1 = {
		name = 'US Marshal Waffen',
		groups = {['usms'] = 1},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'USMS'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 3500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_heavypistol', price = 5500, metadata = { registered = true, serial = 'USMS' }},	
         		{ name = 'WEAPON_CARBINERIFLE', price = 6500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_BAR15', price = 7500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_SMG', price = 3500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 3350, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
		
		}, locations = {
			vec3(-570.2070, -196.2385, 38.1688), -- HQ
			vec3(1835.7542, 2571.0801, 46.0143), -- Prison
		}
	},
	
	PrisonArmoury2 = {
		name = 'USMS Waffen',
		groups = {['usms'] = 0},
		inventory = {
			{ name = 'handcuff', price = 20 },
			{ name = 'bobbypin', price = 5 },
			{ name = 'radio', price = 100 },
			{ name = 'body_armor2', price = 100 },
			{ name = 'bodycam', price = 50 },	
			{ name = 'dash_cam', price = 100 },
			{ name = 'fingerprint_scanner', price = 100 },
			{ name = 'breathalyzer', price = 100 },
			{ name = 'metal_riot_shield', price = 1000 },
			{ name = 'glass_riot_shield', price = 1000 },
			{ name = 'spike_strips', price = 500 },
			{ name = 'cone', price = 10 },
			{ name = 'barrier', price = 10 },
			{ name = 'worklight', price = 10 },
			{ name = 'bodyarmor_3', price = 550 },
		
		}, locations = {
			vec3(2489.14, -378.82, 82.69) -- HQ
		}
	},

	UsmsArmoury2 = {
		name = 'US Marshal Einsatzmittel',
		groups = {['usms'] = 0},
		inventory = {
			{ name = 'handcuffs', price = 20 },
			{ name = 'bobbypin', price = 5 },
			{ name = 'zip_ties', price = 1 },
			{ name = 'knife', price = 15 },
			{ name = 'notepad', price = 5 },
			{ name = 'radio', price = 100 },
			{ name = 'bodycam', price = 50 },	
			{ name = 'dash_cam', price = 100 },
			{ name = 'fingerprint_scanner', price = 100 },
			{ name = 'breathalyzer', price = 100 },
			{ name = 'speed_camera', price = 10 },
			{ name = 'spike_strips', price = 500 },
			{ name = 'cone', price = 10 },
			{ name = 'barrier', price = 10 },
			{ name = 'worklight', price = 10 },
			{ name = 'cad_tablet', price = 100 },
			{ name = 'cad_phone', price = 100 },
			{ name = 'bodyarmor_3', price = 550 },
			{ name = 'tourniquet', price = 50 },
			{ name = 'quickclot', price = 5 },
			{ name = 'metal_riot_shield', price = 1000 },
		}, locations = {
			vec3(-569.0178, -205.6855, 38.1689) -- armory
		}
	},

	USMSArmoury3 = {
		name = 'USMS Waffenkammer & Einsatzmittel',
		groups = {['usms'] = 5},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 10 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'USMS'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 1500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_HEAVYPISTOL', price = 2500, metadata = { registered = true, serial = 'USMS' }},	
			{ name = 'WEAPON_PISTOL', price = 1500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_GLOCK19GEN4', price = 2500, metadata = { registered = true, serial = 'USMS' }},
         		{ name = 'WEAPON_CARBINERIFLE_MK2', price = 9500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_SMG', price = 6500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 5350, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 3500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_LBRS', price = 9500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'WEAPON_SNIPERRIFLE', price = 10500, metadata = { registered = true, serial = 'USMS' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-sniper', price = 4},
			{ name = 'ammo-shotgun', price = 2},
			{ name = 'at_flashlight', price = 200 },	
			{ name = 'at_grip', price = 200 },
			{ name = 'at_scope_medium', price = 200 },
			{ name = 'at_scope_small', price = 200 },
			{ name = 'WEAPON_BZGAS', price = 1500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_STICKYBOMB', price = 500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'metal_riot_shield', price = 1000 },		
		}, locations = {
			vec3(-571.2313, -194.4322, 38.1689),
		}
	},

	SecuArmoury = {
		name = 'Security Shop',
		groups = {['security'] = 0},
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 200 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'SEC'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 500, metadata = { registered = true, serial = 'SEC' }},
			{ name = 'armor', price = 100, },
			{ name = 'handcuff', price = 90 },
			{ name = 'bobbypin', price = 20 },
			{ name = 'radio', price = 100 },
		
		}, locations = {
			vec3(834.5110, -1295.4379, 24.3204)
		}
	},

	Medicine = {
		name = 'AMR Shop',
		groups = {
			['ambulance'] = 0
		},
		inventory = {
			{ name = 'ems_mdt', price = 3000 },
			{ name = 'medikit', price = 350 },
			{ name = 'bandage', price = 100 },
			{ name = 'pflaster', price = 10 },
			{ name = 'spritze', price = 10 },
			{ name = 'spritze3', price = 40 },
			{ name = 'skalpell', price = 30 },
			{ name = 'fentanyl', price = 150 },
			{ name = 'propofol_100', price = 30 },
			{ name = 'epinephrine', price = 60 },
			{ name = 'propofol_250', price = 20 },
			{ name = 'ecg_monitor', price = 20 },
			{ name = 'emergency_revive_kit', price = 20 },
			{ name = 'surgical_kit', price = 20 },
			{ name = 'ibuprofen', price = 20 },
			{ name = 'beruhigung', price = 20 },
			{ name = 'defibrillator', price = 40 },
			{ name = 'antidepressiva', price = 50 },
			{ name = 'morphine', price = 50 },
			{ name = 'radio', price = 100 },
			{ name = 'schmerzmittel', price = 50 },
			{ name = 'field_dressing', price = 50 },
			{ name = 'packing_bandage', price = 50 },
			{ name = 'elastic_bandage', price = 50 },
			{ name = 'quickclot', price = 50 },
			{ name = 'blood_250', price = 50 },
			{ name = 'blood_1000', price = 50 },
			{ name = 'schmerzmittel', price = 50 },
			{ name = 'schmerzmittel', price = 50 },

		}, locations = {
			vec3(-722.6318, 325.5125, 85.3479),
			vec3(-720.1293, 325.2066, 85.3479)
		}
	},
	
	Medicine2 = {
		name = 'LAFD Shop',
		groups = {
			['fire'] = 0
		},
		inventory = {
			{ name = 'medikit', price = 350 },
			{ name = 'bandage', price = 100 },
			{ name = 'pflaster', price = 10 },
			{ name = 'spritze', price = 10 },
			{ name = 'spritze3', price = 40 },
			{ name = 'skalpell', price = 30 },
			{ name = 'fentanyl', price = 150 },
			{ name = 'propofol_100', price = 30 },
			{ name = 'epinephrine', price = 60 },
			{ name = 'propofol_250', price = 20 },
			{ name = 'ecg_monitor', price = 20 },
			{ name = 'emergency_revive_kit', price = 20 },
			{ name = 'surgical_kit', price = 20 },
			{ name = 'ibuprofen', price = 20 },
			{ name = 'beruhigung', price = 20 },
			{ name = 'defibrillator', price = 40 },
			{ name = 'antidepressiva', price = 50 },
			{ name = 'morphine', price = 50 },
			{ name = 'radio', price = 100 },
			{ name = 'schmerzmittel', price = 50 },
			{ name = 'field_dressing', price = 50 },
			{ name = 'packing_bandage', price = 50 },
			{ name = 'elastic_bandage', price = 50 },
			{ name = 'quickclot', price = 50 },
			{ name = 'blood_250', price = 50 },
			{ name = 'blood_1000', price = 50 },
			{ name = 'schmerzmittel', price = 50 },

		}, locations = {
			vec3(-1708.2034, 76.3013, 67.5478),
		}
	},

	VendingMachineDrinks = {
		name = 'Getränke Automat',
		inventory = {
			{ name = 'water', price = 10 },
			{ name = 'cola', price = 10 },
		},
		model = {
			`prop_vend_soda_02`, `prop_vend_fridge01`, `prop_vend_water_01`, `prop_vend_soda_01`
		}
	},

	Autohaus = {
		name = 'Autohaus',
		groups = {['cardealer'] = 0},
		inventory = {
			{ name = 'coffe', price = 26 },
		}, locations = {
			vec3(-1152.7150, -1729.7675, 4.4604),
		}
	},

	Angelshop = {
		name = 'Angelshop',
		inventory = {
			{ name = 'sonar', price = 2049 },
			{ name = 'divingsuit', price = 1024 },
			{ name = 'turtlebait', price = 20 },
			{ name = 'fishbait', price = 10 },
		}, locations = {
			vec3(-1594.291, 5199.10, 4.35),
		}
	},

	Apotheke = {
		name = 'Apotheke',
		blip = {
			id = 51, colour = 0, scale = 0.3
		}, inventory = {
			{ name = 'heilsalbe', price = 19 },
			{ name = 'voltaren', price = 19 },
			{ name = 'abfuhrmittel', price = 29 },
			{ name = 'reizdarm', price = 39 },
			{ name = 'ibuprofen', price = 19 },
			{ name = 'beruhigung', price = 39 },
			{ name = 'babypille', price = 39 },
			{ name = 'pflaster', price = 18 },
			{ name = 'condom1', price = 5 },
			{ name = 'condom2', price = 5 },
			{ name = 'condom3', price = 5 },
			{ name = 'condom4', price = 10 },
			{ name = 'taschentuch', price = 3 },
			{ name = 'medkit', price = 25 },
			{ name = 'bandage', price = 10 },
			
		}, locations = {
			vec3(-506.7008, 290.5266, 83.3881),
                        vec3(-1120.6266, -2803.5867, 21.3611),
                        vec3(-585.4061, -601.1783, 34.6807)
		}
	},
	
	--[[
	Bar = {
		name = 'Bar',
		inventory = {
			{ name = 'lighter', price = 5 },
			{ name = 'whisky', price = 49 },
			{ name = 'vodka', price = 27 },
			{ name = 'beer', price = 6 },
			{ name = 'tequila', price = 39 },
			{ name = 'cigarett', price = 9 },
			{ name = 'water', price = 1 },
			{ name = 'cola', price = 2 },
			{ name = 'drpepper', price = 2 },
			{ name = 'reddoge', price = 4 },
		}, locations = {
			vector3(127.8, -1284.8, 29.2), --StripClub
			vector3(-1393.4, -606.6, 30.3), --Bahamamas
			vector3(-559.9, 287.0, 82.1), --Tequila la
			vector3(2512.06, 4098.33, 38.58), -- Biker
			vector3(-1147.9655, -2798.6045, 21.3616), -- Airport
		}
	},]]

	Cafe = {
		name = 'Cafe',
		inventory = {
			{ name = 'icetea', price = 29 },
			{ name = 'coffe', price = 26 },
			{ name = 'sandwich', price = 15 },
			{ name = 'water', price = 20 },
			{ name = 'cola', price = 20 },
			{ name = 'xrade1', price = 29},
		}, locations = {
			vec3(119.848, -1039.244, 29.27),
			vec3(-1025.1079, -2762.4209, 21.3679),
			vec3(1780.9366, 2558.6943, 45.6731),
			vec3(2517.0286, -340.6513, 94.0923),
			vec3(-1870.4033, -341.0247, 53.7387),
			
			--Airport
		}
	},

	--[[
	Kebab = {
		name = 'Chef Döner',
		inventory = {
			{ name = 'doner', price = 25 },
			{ name = 'durum', price = 25 },

		}, locations = {
			vec3(235.1764, -933.0751, 29.5073),
		}
	},]]

	--[[
	Fastfood = {
		name = 'Up-n-Atom',
		blip = {
			id = 668, colour = 0, scale = 0.6
		}, inventory = {
			{ name = 'bigburger', price = 4 },
			{ name = 'hamburger', price = 2 },
			{ name = 'cheeseburger', price = 2 },
			{ name = 'chickennuggets', price = 4},
			{ name = 'chickenburger', price = 4 },
			{ name = 'cola', price = 2 },
			{ name = 'pommes', price = 2 },
			{ name = 'coffe', price = 4 },
			{ name = 'icetea', price = 9},
			{ name = 'water', price = 1 },

		}, locations = {
			vec3(96.56, 284.568, 109.97),
		}
	},]]

	Hunting = {
		name = 'Jagdzubehör',
		blip = {
			id = 442, colour = 0, scale = 0.6
		}, inventory = {
			{ name = 'huntingbait', price = 4 },


		}, locations = {
			vec3(-773.580, 5602.750, 33.75),
		}
	},

	Mechaniker = {
		name = 'Mechaniker',
		groups = {
			['mechanic'] = 2
		},
		 inventory = {
			{ name = 'nitrous_installer', price = 250 },
			{ name = 'nitrous_bottle', price = 500 },
			{ name = 'ceramic_brakes', price = 300 },
			{ name = 'motor_oil', price = 300 },
			{ name = 'gchip1', price = 300 },
			{ name = 'chip2', price = 300 },
			{ name = 'awd_drivetrain', price = 300 },
			{ name = 'rwd_drivetrain', price = 300 },
		}, locations = {
			vec3(-351.321, -171.823, 39.01),
		}
	},

	Applestore = {
		name = 'Electronic Store',
		blip = {
			id = 899, colour = 0, scale = 0.6
		}, inventory = {
			{ name = 'phone', price = 499 },
			{ name = 'sbftablet', price = 1500 },
			{ name = 'switch', price = 850 },

		}, locations = {
			vec3(149.3435, -232.8361, 54.4240),
			vec3(-567.2089, -586.5228, 34.6807),
		}
	},

	Electronic = {
		name = 'Ray`s Electronic',
		inventory = {
			{ name = 'phone', price = 499 },
			{ name = 'sbftablet', price = 1500 },
			{ name = 'switch', price = 850 },

		}, locations = {
			vec3(-3501.5254, -4099.2651, 801.0086),
		}
	},

	Weedshop = {
		name = 'Smoke On The Water',
		blip = {
			id = 140, colour = 69, scale = 0.8
		}, inventory = {
			{ name = 'dunger', price = 250 },
			{ name = 'vape', price = 99 },
			{ name = 'lighter', price = 59 },
			{ name = 'cigarett', price = 24 },
			{ name = 'scale', price = 59 },
			{ name = 'rollingpaper', price = 5 },
			{ name = 'baggy', price = 1 },
			{ name = 'grinder', price = 39 },
			{ name = 'acapulcogold_joint', price = 10 },
			{ name = 'amnesia_joint', price = 15 },
			{ name = 'cheese_joint', price = 20 },
			{ name = 'granddaddypurple_joint', price = 13 },
			{ name = 'lemon_joint', price = 25 },
			{ name = 'sourdiesel_joint', price = 12 },
			{ name = 'mango_joint', price = 39 },
			{ name = 'joint', price = 6 },
			{ name = 'fertilizer', price = 25 },
			{ name = 'weed_purple_seeds', price = 3 },
			{ name = 'water', price = 1 },
		}, locations = {
			vec3(376.4094, -828.1786, 29.3024),
		}

	},
	
	OConnorTuningShop = {
		name = 'OConnor Tuning Shop',
		groups = {
			['mip'] = 0
		},
		inventory = {
			{ name = 'mechanic_tablet', price = 50 },
			{ name = 'awd_drivetrain', price = 200 },
			{ name = 'brakepad_replacement', price = 200 },
			{ name = 'cleaning_kit', price = 200 },
			{ name = 'clutch_replacement', price = 200 },
			{ name = 'cosmetic_part', price = 200 },
			{ name = 'drift_tuning_kit', price = 200 },
			{ name = 'duct_tape', price = 200 },
			{ name = 'extras_kit', price = 200 },
			{ name = 'fwd_drivetrain', price = 200 },
			{ name = 'i4_engine', price = 2000 },
			{ name = 'lighting_controller', price = 200 },
			{ name = 'manual_gearbox', price = 200 },
			{ name = 'nitrous_bottle', price = 200 },
			{ name = 'nitrous_install_kit', price = 200 },
			{ name = 'offroad_tyres', price = 200 },
			{ name = 'performance_part', price = 200 },
			{ name = 'repair_kit', price = 200 },
			{ name = 'respray_kit', price = 200 },
			{ name = 'rwd_drivetrain', price = 200 },
			{ name = 'semi_slick_tyres', price = 200 },
			{ name = 'slick_tyres', price = 200 },
			{ name = 'stancing_kit', price = 200 },
			{ name = 'suspension_parts', price = 200 },
			{ name = 'turbocharger', price = 200 },
			{ name = 'tyre_replacement', price = 200 },
			{ name = 'tyre_smoke_kit', price = 200 },
			{ name = 'v6_engine', price = 200 },
			{ name = 'v8_engine', price = 200 },
			{ name = 'v12_engine', price = 200 },
			{ name = 'vehicle_wheels', price = 200 },
			{ name = 'chip1', price = 200 },
			{ name = 'chip2', price = 200 },
			{ name = 'chip3', price = 200 },
			{ name = 'antilag', price = 200 },
			{ name = 'remantilag', price = 200 },
			{ name = 'engine_oil', price = 200 },
			{ name = 'clutch_replacement', price = 200 },
			{ name = 'air_filter', price = 200 },
			{ name = 'spark_plug', price = 200 },

		}, locations = {
			vec3(1225.6130, -3106.0125, 6.0280)
		}
	},

	Betrugo = {
		name = 'Betrugo Tuning Shop',
		groups = {
			['bto'] = 0
		},
		inventory = {
			{ name = 'mechanic_tablet', price = 500 },
			{ name = 'awd_drivetrain', price = 2000 },
			{ name = 'brakepad_replacement', price = 2000 },
			{ name = 'cleaning_kit', price = 2000 },
			{ name = 'clutch_replacement', price = 2000 },
			{ name = 'cosmetic_part', price = 2000 },
			{ name = 'drift_tuning_kit', price = 2000 },
			{ name = 'duct_tape', price = 2000 },
			{ name = 'extras_kit', price = 2000 },
			{ name = 'fwd_drivetrain', price = 2000 },
			{ name = 'i4_engine', price = 2000 },
			{ name = 'lighting_controller', price = 2000 },
			{ name = 'manual_gearbox', price = 2000 },
			{ name = 'nitrous_bottle', price = 2000 },
			{ name = 'nitrous_install_kit', price = 2000 },
			{ name = 'offroad_tyres', price = 2000 },
			{ name = 'performance_part', price = 2000 },
			{ name = 'repair_kit', price = 2000 },
			{ name = 'respray_kit', price = 2000 },
			{ name = 'rwd_drivetrain', price = 2000 },
			{ name = 'semi_slick_tyres', price = 2000 },
			{ name = 'slick_tyres', price = 2000 },
			{ name = 'stancing_kit', price = 2000 },
			{ name = 'suspension_parts', price = 2000 },
			{ name = 'turbocharger', price = 2000 },
			{ name = 'tyre_replacement', price = 2000 },
			{ name = 'tyre_smoke_kit', price = 2000 },
			{ name = 'v6_engine', price = 2000 },
			{ name = 'v8_engine', price = 2000 },
			{ name = 'v12_engine', price = 2000 },
			{ name = 'vehicle_wheels', price = 2000 },
			{ name = 'fixkit', price = 200 },
			{ name = 'engine_oil', price = 200 },
			{ name = 'clutch_replacement', price = 200 },
			{ name = 'air_filter', price = 200 },
			{ name = 'spark_plug', price = 200 },
			{ name = 'ceramic_brakes', price = 200 },

		}, locations = {
			vec3(810.7061, -2010.7744, 29.3444)
		}
	},

	StadtwerkeShop = {
		name = 'Tuning Shop',
		groups = {
			['mts'] = 12
		},
		inventory = {
			{ name = 'mechanic_tablet', price = 500 },
			{ name = 'awd_drivetrain', price = 2000 },
			{ name = 'brakepad_replacement', price = 2000 },
			{ name = 'bulletproof_tyres', price = 2000 },
			{ name = 'cleaning_kit', price = 2000 },
			{ name = 'clutch_replacement', price = 2000 },
			{ name = 'cosmetic_part', price = 2000 },
			{ name = 'drift_tuning_kit', price = 2000 },
			{ name = 'duct_tape', price = 2000 },
			{ name = 'empty_nitrous_bottle', price = 2000 },
			{ name = 'extras_kit', price = 2000 },
			{ name = 'fwd_drivetrain', price = 2000 },
			{ name = 'i4_engine', price = 2000 },
			{ name = 'lighting_controller', price = 2000 },
			{ name = 'manual_gearbox', price = 2000 },
			{ name = 'nitrous_bottle', price = 2000 },
			{ name = 'nitrous_install_kit', price = 2000 },
			{ name = 'offroad_tyres', price = 2000 },
			{ name = 'performance_part', price = 2000 },
			{ name = 'repair_kit', price = 2000 },
			{ name = 'respray_kit', price = 2000 },
			{ name = 'rwd_drivetrain', price = 2000 },
			{ name = 'semi_slick_tyres', price = 2000 },
			{ name = 'slick_tyres', price = 2000 },
			{ name = 'stancing_kit', price = 2000 },
			{ name = 'suspension_parts', price = 2000 },
			{ name = 'turbocharger', price = 2000 },
			{ name = 'tyre_replacement', price = 2000 },
			{ name = 'tyre_smoke_kit', price = 2000 },
			{ name = 'v6_engine', price = 2000 },
			{ name = 'v8_engine', price = 2000 },
			{ name = 'v12_engine', price = 2000 },
			{ name = 'engine_oil', price = 2000 },
			{ name = 'clutch_replacement', price = 2000 },
			{ name = 'air_filter', price = 2000 },
			{ name = 'spark_plug', price = 2000 },
			{ name = 'fixkit', price = 2000 },
			{ name = 'chip1', price = 2000 },
			{ name = 'chip2', price = 2000 },
			{ name = 'chip3', price = 2000 },
			{ name = 'chip4', price = 2000 },
			{ name = 'antilag', price = 200 },
			{ name = 'remantilag', price = 200 },

		}, locations = {
			vec3(1458.1156, 1088.6450, 114.3339)
		}
	},

	Tierladen = {
		name = 'Tiergeschäft',
		blip = {id = 463, colour = 3, scale = 0.7},
		inventory = {
			{ name = 'tennisball', price = 50},
			{ name = 'frisbee', price = 50},
			{ name = 'petfood', price = 80},
		}, locations = {
            vector3(233.8622, -18.0981, 74.9868),
		}	
	},

	Staat = {
		name = 'Dokumentenausgabe',
		inventory = {
			{ name = 'contract', price = 50 },
			{ name = 'ms_id_card', price = 200 },
			{ name = 'ms_driver_license', price = 200 },
			{ name = 'ms_weapon_permit', price = 250 },
			{ name = 'ms_weapon_permit_ext', price = 500 },
			{ name = 'ms_weapon_permit_public', price = 750 },
		}, locations = {
			vec3(-556.8599, -187.8383, 38.2212),
		}
	},
	
	Staat2 = {
		name = 'Dokumentenausgabe',
		groups = {
			['doj'] = 6
		},
		inventory = {
			{ name = 'identitycard', price = 0 },
			{ name = 'drivinglic', price = 0 },
			{ name = 'weaponlic', price = 0 },
			{ name = 'contract', price = 0 },
			{ name = 'taschentuch', price = 0 },
			{ name = 'badge', price = 50 },
		}, locations = {
			vec3(-555.6752, -182.8108, 38.2212),
		}
	},

	JJsBar = {
		name = 'JJs Food & Drinks',
		inventory = {
			{ name = 'orangensaft', price = 5  },
			{ name = 'traubensaft', price = 5 },
			{ name = 'smoothie', price = 5 },
			{ name = 'waffel', price = 5 },
			{ name = 'schokowaffel', price = 5 },
			{ name = 'milkshake_blaubeere', price = 5 },
			{ name = 'milkshake_erdbeere', price = 5 },
			{ name = 'milkshake_schoko', price = 5 },
			{ name = 'pancake', price = 5 },
			{ name = 'pizzasalami', price = 5 },
			{ name = 'pizzamargherita', price = 5 },
			{ name = 'doner', price = 5 },

		}, locations = {
			vec3(-241.1958, 6067.6602, 31.3783),
		}
	},
	
	OssisBar = {
		name = 'Ossis Drinks',
		inventory = {
			{ name = 'orangensaft', price = 5  },
			{ name = 'traubensaft', price = 5 },
			{ name = 'cola', price = 5 },
			{ name = 'wasser', price = 5 },
			{ name = 'coffel', price = 5 },
			{ name = 'icetea', price = 5 },
			{ name = 'bier', price = 5 },

		}, locations = {
			vec3(-331.3716, -166.0174, 39.0280),
		}
	},

	Homeland = {
		name = 'Homeland',
		groups = {
			['hls'] = 0
		},
		inventory = {
			{ name = 'identitycard', price = 0 },
			{ name = 'drivinglic', price = 0 },
			{ name = 'weaponlic', price = 0 },
		}, locations = {
			vec3(1759.5986, 3651.5430, 35.6406),
			vec3(1757.3792, 3650.2444, 35.6406),
		}
	},

	SecretServiceArmoury = {
		name = 'USSS Waffenkammer',
		groups = { 
                        ['usss'] = 0
                },
		inventory = {
			{ name = 'WEAPON_FLASHLIGHT', price = 200 },
			{ name = 'WEAPON_NIGHTSTICK', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 500, metadata = { registered = true, serial = 'POL'}},
			{ name = 'WEAPON_COMBATPISTOL', price = 500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_SPECIALCARBINE', price = 500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_CARBINERIFLE', price = 500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_CARBINERIFLE_MK2', price = 500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_SMG', price = 500, metadata = { registered = true, serial = 'POL' }},
			{ name = 'WEAPON_PUMPSHOTGUN', price = 1000, metadata = { registered = true, serial = 'POL' }},
			{ name = 'ammo-9', price = 1},
			{ name = 'ammo-rifle', price = 2},
			{ name = 'ammo-shotgun', price = 2},
		
		}, locations = {
			vec3(-1301.1991, -555.5516, 30.5668),
		}
	},


	BetrugoDrinks = {
		name = 'Oconnors Bar',
		groups = { 
                        ['mip'] = 0
                },
		inventory = {
			{ name = 'orangensaft', price = 5  },
			{ name = 'traubensaft', price = 5 },
			{ name = 'smoothie', price = 5 },
			{ name = 'milkshake_blaubeere', price = 5 },
			{ name = 'milkshake_erdbeere', price = 5 },
			{ name = 'milkshake_schoko', price = 5 },
			{ name = 'water', price = 5 },
			{ name = 'cola', price = 9 },
			{ name = 'drpepper', price = 9 },
			{ name = 'coffe', price = 11},
			{ name = 'xrade1', price = 29},
			{ name = 'xrade2', price = 29},
			{ name = 'xrade3', price = 29},
			{ name = 'icetea', price = 9},

		}, locations = {
			vec3(-1157.8939, -2002.2228, 13.5381),
		}
	},

	SilikonStuff = {
		name = 'Silikon Stuff',
		blip = {
			id = 274, colour = 83, scale = 0.6
		}, inventory = {
			{ name = 'dildo1', price = 100 },
			{ name = 'dildo2', price = 200 },
			{ name = 'dildo3', price = 300 },
			{ name = 'dildo4', price = 400 },
			{ name = 'dildo5', price = 500 },
		}, locations = {
			vec3(-1638.6664, -1019.6187, 13.1496) -- Near theme park peer
		}
	},

	USArmyArmoury = {
		name = 'Army Ausrüstung',
		groups = {['army'] = 0},
		inventory = {
			{ name = 'WEAPON_FLARE', price = 100 },
			{ name = 'WEAPON_SMOKEGRENADE', price = 100 },
			{ name = 'WEAPON_STUNGUN_MP', price = 100, metadata = { registered = true, serial = 'army'}},
			{ name = 'WEAPON_HEAVYPISTOL', price = 1000, metadata = { registered = true, serial = 'army' }},
			{ name = 'WEAPON_COMBATPDW', price = 1000, metadata = { registered = true, serial = 'army' }},
			{ name = 'WEAPON_CARBINERIFLE_MK2', price = 1000, metadata = { registered = true, serial = 'army' }},
			{ name = 'WEAPON_HEAVYSNIPER_MK2', price = 10000, metadata = { registered = true, serial = 'army' }},
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 1000, metadata = { registered = true, serial = 'army' }},
			{ name = 'spikes', price = 10 },
			{ name = 'armor', price = 10 },
			{ name = 'ammo-9', price = 10},
			{ name = 'ammo-44', price = 10},
			{ name = 'ammo-rifle', price = 10},
			{ name = 'ammo-sniper', price = 10},
			{ name = 'ammo-musket', price = 10},
			{ name = 'ammo-shotgun', price = 10},
			{ name = 'ammo-flare', price = 10},
			{ name = 'at_clip_extended_pistol', price = 1000},
			{ name = 'at_clip_extended_shotgun', price = 1000},
			{ name = 'at_clip_extended_sniper', price = 1000},
			{ name = 'at_clip_extended_smg', price = 1000},
			{ name = 'at_clip_extended_rifle', price = 1000},
			{ name = 'at_clip_extended_mg', price = 1000},
			{ name = 'at_clip_drum_shotgun', price = 1000},
			{ name = 'at_clip_drum_smg', price = 1000},
			{ name = 'at_clip_drum_rifle', price = 1000},
			{ name = 'at_grip', price = 1000},
			{ name = 'at_barrel', price = 1000},
			{ name = 'at_muzzle_flat', price = 1000},
			{ name = 'at_suppressor_light', price = 1000},
			{ name = 'at_suppressor_heavy', price = 1000},
			{ name = 'at_compensator', price = 1000},
			{ name = 'at_flashlight', price = 1000},
			{ name = 'at_scope_small', price = 1000},
			{ name = 'at_scope_medium', price = 1000},
			{ name = 'at_scope_advanced', price = 1000},
			{ name = 'at_scope_zoom', price = 1000},
		
		}, locations = {
			vec3(-2353.7825, 3259.8059, 32.8107),
		}
	},
	
	Juwelier = {
		name = 'Vankov Jewels',
		inventory = {

			{ name = 'diamondring', price = 3500 },
			{ name = 'silverring', price = 2000 },
			{ name = 'rubyring', price = 10000 },
			{ name = 'emeraldring', price = 9500 },
			{ name = 'crowexgold1', price = 22000 },
			{ name = 'crowexgold2', price = 12000 },
			{ name = 'crowexsilver1', price = 10000 },
			{ name = 'crowexsilver2', price = 9500 },
			{ name = 'goldkette', price = 8000 },
			{ name = 'goldarmkette', price = 6500 },	
			{ name = 'emeraldbrosche', price = 8999 },	
			{ name = 'gold', price = 10000 },	
			{ name = 'ruby', price = 8000 },	
			{ name = 'diamond', price = 12000 },			
		
			
		}, locations = {
            vector3(-527.7427, -607.1622, 41.7886),
		}	
	},

	MatrisFamilyBar = {
		name = 'Matris Family Bar',
		groups = { 
                        ['mts'] = 0
                },
		inventory = {
			{ name = 'cocktail_sexonthebeach', price = 1 },
			{ name = 'cocktail_gintonic', price = 1 },
			{ name = 'cocktail_mojito', price = 1 },
			{ name = 'whisky', price = 1 },
			{ name = 'vodka', price = 1 },
			{ name = 'tequila', price = 1 },
			{ name = 'beer', price = 1 },
			{ name = 'moonshine', price = 1 },
			{ name = 'schaumwein', price = 1 },
			{ name = 'gintonic', price = 1 },
			{ name = 'gin', price = 1 },
			{ name = 'pinacolada', price = 1 },
			{ name = 'vodkadoge', price = 1 },
			{ name = 'rwine', price = 1 },
			{ name = 'wwine', price = 1 },
			{ name = 'rumcola', price = 1 },
			{ name = 'bb_bourgeoix', price = 1 },	
			{ name = 'bb_cariaque', price = 1 },	
			{ name = 'cb_bleuterd', price = 1 },	
			{ name = 'rb_ragga', price = 1 },	
			{ name = 'tb_tequilya', price = 1 },	
			{ name = 'vb_nogo', price = 1 },	
			{ name = 'wb_mount', price = 1 },	
			{ name = 'wb_richards', price = 1 },	
			{ name = 'bg_bourgeiox', price = 1 },	
			{ name = 'bg_cariaque', price = 1 },	
			{ name = 'bs_bourgeiox', price = 1 },	
			{ name = 'bs_cariaque', price = 1 },	
			{ name = 'cg_bleuterd', price = 1 },
			{ name = 'tg_martini', price = 1 },
			{ name = 'tg_sunrise', price = 1 },
			{ name = 'tg_tequilya', price = 1 },
			{ name = 'ts_tequilya', price = 1 },
			{ name = 'vg_nogo', price = 1 },
			{ name = 'ws_richards', price = 1 },
			{ name = 'ws_mount', price = 1 },
			{ name = 'cigar', price = 1 },			
		}, locations = {
			vec3(-4208.2959, 1822.1245, 28.3735),
			vec3(-3023.6604, 40.2278, 10.1179),
			vec3(889.4965, -1033.9540, 35.2422),
			vec3(-22.6070, 276.4783, 94.9525),
			vec3(-25.0032, 279.8885, 99.4003),
		}
	},

	TheBarShop = {
		name = 'The Bar shop',
		groups = { 
                        ['tb'] = 0
                },
		inventory = {
			{ name = 'cocktail_sexonthebeach', price = 1 },
			{ name = 'cocktail_gintonic', price = 1 },
			{ name = 'cocktail_mojito', price = 1 },
			{ name = 'whisky', price = 1 },
			{ name = 'vodka', price = 1 },
			{ name = 'tequila', price = 1 },
			{ name = 'beer', price = 1 },
			{ name = 'moonshine', price = 1 },
			{ name = 'schaumwein', price = 1 },
			{ name = 'gintonic', price = 1 },
			{ name = 'gin', price = 1 },
			{ name = 'pinacolada', price = 1 },
			{ name = 'vodkadoge', price = 1 },
			{ name = 'rwine', price = 1 },
			{ name = 'wwine', price = 1 },
			{ name = 'rumcola', price = 1 },
			{ name = 'bb_bourgeoix', price = 1 },	
			{ name = 'bb_cariaque', price = 1 },	
			{ name = 'cb_bleuterd', price = 1 },	
			{ name = 'rb_ragga', price = 1 },	
			{ name = 'tb_tequilya', price = 1 },	
			{ name = 'vb_nogo', price = 1 },	
			{ name = 'wb_richards', price = 1 },	
			{ name = 'bg_bourgeiox', price = 1 },	
			{ name = 'bg_cariaque', price = 1 },	
			{ name = 'bs_bourgeiox', price = 1 },	
			{ name = 'bs_cariaque', price = 1 },	
			{ name = 'cg_bleuterd', price = 1 },
			{ name = 'tg_martini', price = 1 },
			{ name = 'tg_sunrise', price = 1 },
			{ name = 'tg_tequilya', price = 1 },
			{ name = 'ts_tequilya', price = 1 },
			{ name = 'vg_nogo', price = 1 },
			{ name = 'ws_richards', price = 1 },
			{ name = 'cigar', price = 1 },			
		}, locations = {
			vec3(889.4500, -1034.0928, 35.2422),
			vec3(-685.4417, -2027.1630, 9.0001),
		}
	},

	MAtrisFamily = {
		name = 'MTS ILLEGAL Shop',
		groups = {
			['mts'] = 12
		},
		inventory = {
			{ name = 'waffe_ak47frame', price = 1000 },
			{ name = 'waffe_gusenbergframe', price = 1000 },
			{ name = 'waffe_assaultriflemk2frame', price = 1000},
			{ name = 'waffe_augcustomframe', price = 1000},
			{ name = 'waffe_augframe', price = 1000},
			{ name = 'waffe_carbineriflemk2frame', price = 1000},
			{ name = 'waffe_combatshotgunframe', price = 1000},
			{ name = 'waffe_dracoframe', price = 1000},
			{ name = 'waffe_g36frame', price = 1000},
			{ name = 'waffe_m4frame', price = 1000},
			{ name = 'waffe_mp5frame', price = 1000},
			{ name = 'waffe_p90frame', price = 1000},
			{ name = 'waffe_pumpshotgunmk2frame', price = 1000},
			{ name = 'waffe_sawnoffshotgunframe', price = 1000},
			{ name = 'waffe_scarframe', price = 1000},
			{ name = 'waffe_scorpionframe', price = 1000},
			{ name = 'waffe_smgmk2frame', price = 1000},
			{ name = 'waffe_tec9frame', price = 1000},
			{ name = 'waffe_uziframe', price = 1000},
			{ name = 'waffe_glock17frame', price = 1000},
			{ name = 'waffe_glock18frame', price = 1000},
			{ name = 'waffe_slide', price = 1000},
			{ name = 'waffe_snsframe', price = 1000},
			{ name = 'waffe_vintagepistolframe', price = 1000},
			{ name = 'waffe_ceramicpistolframe', price = 1000},
			{ name = 'waffe_scarcustomframe', price = 1000},
			{ name = 'waffe_m16frame', price = 1000},
			{ name = 'waffe_kurzerlauf', price = 1000},
			{ name = 'waffe_langerlauf', price = 1000},
			{ name = 'waffe_griffplastik', price = 1000},
			{ name = 'waffe_griffholz', price = 1000},
			{ name = 'waffe_teile', price = 1000},
			{ name = 'glock_switch', price = 1000},
		}, locations = {
			vec3(899.2802, -3223.6372, -98.2630),
			vec3(-268.0015, -2209.2463, 10.0671),
		}
	},

	DONUTS = {
		name = 'Meetingpoint Donuts',
		blip = {
			id = 270, colour = 8, scale = 0.6
		}, inventory = {
			{ name = 'waffel', price = 6 },
			{ name = 'schokowaffel', price = 8 },
			{ name = 'rexdonut', price = 4 },
			{ name = 'donut', price = 5 },
			{ name = 'cupcake', price = 3 },
		}, locations = {
			vec3(1542.5413, 3780.7397, 34.0565) -- Sandy Shores
		}
	},

	MatrisFamilyArmoury = {
		name = 'Matris Illegal Shop',
		groups = {['mts'] = 13},
		inventory = {
			{ name = 'WEAPON_BATTLERIFLE', price = 5000 },
			{ name = 'WEAPON_TECPISTOL', price = 5000 },
			{ name = 'WEAPON_ADVANCEDRIFLE', price = 5000 },
			{ name = 'WEAPON_APPISTOL', price = 5000 },
			{ name = 'WEAPON_ASSAULTRIFLE', price = 5000 },
			{ name = 'WEAPON_ASSAULTRIFLE_MK2', price = 5000 },
			{ name = 'WEAPON_ASSAULTSHOTGUN', price = 5000 },
			{ name = 'WEAPON_ASSAULTSMG', price = 5000 },
			{ name = 'WEAPON_BULLPUPRIFLE', price = 5000 },
			{ name = 'WEAPON_BULLPUPRIFLE_MK2', price = 5000 },
			{ name = 'WEAPON_BULLPUPSHOTGUN', price = 5000 },
			{ name = 'WEAPON_CARBINERIFLE', price = 5000 },
			{ name = 'WEAPON_CARBINERIFLE_MK2', price = 5000 },
			{ name = 'WEAPON_CERAMICPISTOL', price = 5000 },
			{ name = 'WEAPON_PISTOLXM3', price = 5000 },
			{ name = 'WEAPON_COMBATMG', price = 5000 },
			{ name = 'WEAPON_COMBATMG_MK2', price = 5000 },
			{ name = 'WEAPON_COMBATPDW', price = 5000 },
			{ name = 'WEAPON_COMBATPISTOL', price = 5000 },
			{ name = 'WEAPON_COMBATSHOTGUN', price = 5000 },
			{ name = 'WEAPON_COMPACTLAUNCHER', price = 5000 },
			{ name = 'WEAPON_COMPACTRIFLE', price = 5000 },
			{ name = 'WEAPON_DBSHOTGUN', price = 5000  },
			{ name = 'WEAPON_DOUBLEACTION', price = 5000 },
			{ name = 'WEAPON_EMPLAUNCHER', price = 5000 },
			{ name = 'WEAPON_FLARE', price = 5000 },
			{ name = 'WEAPON_FLAREGUN', price = 5000 },
			{ name = 'WEAPON_GRENADE', price = 5000 },
			{ name = 'WEAPON_GUSENBERG', price = 5000 },
			{ name = 'WEAPON_HEAVYRIFLE', price = 5000 },
			{ name = 'WEAPON_HEAVYPISTOL', price = 5000 },
			{ name = 'WEAPON_HEAVYSHOTGUN', price = 5000 },
			{ name = 'WEAPON_HEAVYSNIPER', price = 5000 },
			{ name = 'WEAPON_HEAVYSNIPER_MK2', price = 5000 },
			{ name = 'WEAPON_MACHINEPISTOL', price = 5000 },
			{ name = 'WEAPON_MARKSMANPISTOL', price = 5000 },
			{ name = 'WEAPON_MARKSMANRIFLE', price = 5000 },
			{ name = 'WEAPON_MARKSMANRIFLE_MK2', price = 5000 },
			{ name = 'WEAPON_MG', price = 5000 },
			{ name = 'WEAPON_MICROSMG', price = 5000 },
			{ name = 'WEAPON_MILITARYRIFLE', price = 5000 },
			{ name = 'WEAPON_MINISMG', price = 5000 },
			{ name = 'WEAPON_MOLOTOV', price = 5000 },
			{ name = 'WEAPON_NAVYREVOLVER', price = 5000 },
			{ name = 'WEAPON_GADGETPISTOL', price = 5000 },
			{ name = 'WEAPON_PISTOL', price = 5000 },
			{ name = 'WEAPON_PISTOL50', price = 5000 },
			{ name = 'WEAPON_PISTOL_MK2', price = 5000 },
			{ name = 'WEAPON_PUMPSHOTGUN', price = 5000 },
			{ name = 'WEAPON_PUMPSHOTGUN_MK2', price = 5000 },
			{ name = 'WEAPON_REVOLVER', price = 5000 },
			{ name = 'WEAPON_REVOLVER_MK2', price = 5000 },
			{ name = 'WEAPON_SAWNOFFSHOTGUN', price = 5000 },
			{ name = 'WEAPON_SMG', price = 5000 },
			{ name = 'WEAPON_SMG_MK2', price = 5000 },
			{ name = 'WEAPON_SMOKEGRENADE', price = 5000 },
			{ name = 'WEAPON_SNIPERRIFLE', price = 5000 },
			{ name = 'WEAPON_SNSPISTOL', price = 5000 },
			{ name = 'WEAPON_SNSPISTOL_MK2', price = 5000 },
			{ name = 'WEAPON_SPECIALCARBINE', price = 5000 },
			{ name = 'WEAPON_SPECIALCARBINE_MK2', price = 5000 },
			{ name = 'WEAPON_AUTOSHOTGUN', price = 5000 },
			{ name = 'WEAPON_VINTAGEPISTOL', price = 5000 },
			{ name = 'WEAPON_PRECISIONRIFLE', price = 5000 },
			{ name = 'WEAPON_TACTICALRIFLE', price = 5000 },
			{ name = 'WEAPON_GLOCK17C', price = 5000 },
			{ name = 'WEAPON_GLOCK19GEN4', price = 5000 },
			{ name = 'WEAPON_SAFARIBFKNIFE', price = 5000 },
			{ name = 'WEAPON_SCORCHEDBFKNIFE', price = 5000 },
			{ name = 'WEAPON_SLAUGHTERBFKNIFE', price = 5000 },
			{ name = 'WEAPON_STAINEDBFKNIFE', price = 5000 },
			{ name = 'WEAPON_URBANBFKNIFE', price = 5000 },
			{ name = 'WEAPON_BLUEARP', price = 5000 },
			{ name = 'WEAPON_DAR15', price = 5000 },
			{ name = 'WEAPON_M16', price = 5000 },
			{ name = 'WEAPON_SPEAR', price = 5000 },
			{ name = 'WEAPON_MK47', price = 5000 },
			{ name = 'WEAPON_RAM7K', price = 5000 },
			{ name = 'WEAPON_REDAUG', price = 5000 },
			{ name = 'WEAPON_CZBREN', price = 5000 },
			{ name = 'WEAPON_TP9SF', price = 5000 },
			{ name = 'WEAPON_G19XD', price = 5000 },
			{ name = 'WEAPON_G17B', price = 5000 },
			{ name = 'WEAPON_GLOCK18', price = 5000 },
			{ name = 'WEAPON_GLOCK20S', price = 5000 },
			{ name = 'WEAPON_GLOCK22', price = 5000 },
			{ name = 'WEAPON_GLOCK22S', price = 5000 },
			{ name = 'WEAPON_GLOCK45', price = 5000 },
			{ name = 'WEAPON_GLOCKDEMON', price = 5000 },
			{ name = 'WEAPON_M9A3', price = 5000 },
			{ name = 'WEAPON_ILLGLOCK19X', price = 5000 },
			{ name = 'WEAPON_SR9', price = 5000 },
			{ name = 'WEAPON_GX4', price = 5000 },
			{ name = 'WEAPON_TGLOCK45', price = 5000  },
			{ name = 'WEAPON_SUB2000', price = 5000 },
			{ name = 'WEAPON_MAC4A1', price = 5000 },
			{ name = 'WEAPON_MICROMP5', price = 5000 },
			{ name = 'WEAPON_MINIAK47', price = 5000 },
			{ name = 'WEAPON_RAM9D', price = 5000 },
			{ name = 'WEAPON_UDP9', price = 5000 },
			{ name = 'WEAPON_BERETTA1301', price = 5000 },
			{ name = 'WEAPON_MINISHOTGUN', price = 5000 },	
			{ name = 'WEAPON_TANG18X', price = 5000 },
			{ name = 'WEAPON_TANFN', price = 5000 },
			{ name = 'WEAPON_SCREW', price = 5000 },
			{ name = 'WEAPON_G20X', price = 5000 },
			{ name = 'WEAPON_KNIFEFLAG', price = 5000 },
			{ name = 'WEAPON_GREENDRUMARP', price = 5000 },
			{ name = 'WEAPON_TANBUMPSTOCK', price = 5000 },
			{ name = 'WEAPON_BANANADRAC', price = 5000 },
			{ name = 'WEAPON_BAGGLOCK', price = 5000 },
			{ name = 'WEAPON_ARPBO', price = 5000 },
			{ name = 'WEAPON_60RDDRAC', price = 5000 },
			{ name = 'WEAPON_3DGLOCK', price = 5000 },
			{ name = 'weapon_bzgas', price = 10000 },			
			{ name = 'weapon_molotov', price = 10000 },			
			{ name = 'weapon_stickybomb', price = 10000 },			
			{ name = 'weapon_flare', price = 10000 },			
			{ name = 'fallschirmschwarz', price = 10000 },
			{ name = 'bodyarmor_1', price = 100},
			{ name = 'bodyarmor_2', price = 100},
			{ name = 'bodyarmor_3', price = 100},
			{ name = 'ammo-22', price = 1},			
			{ name = 'ammo-38', price = 1},			
			{ name = 'ammo-44', price = 1},			
			{ name = 'ammo-45', price = 1},			
			{ name = 'ammo-50', price = 1},			
			{ name = 'ammo-9', price = 1},			
			{ name = 'ammo-firework', price = 1},
			{ name = 'ammo-flare', price = 1},					
			{ name = 'ammo-grenade', price = 1},					
			{ name = 'ammo-heavysniper', price = 1},					
			{ name = 'ammo-musket', price = 1},					
			{ name = 'ammo-rifle', price = 1},					
			{ name = 'ammo-rifle2', price = 1},										
                        { name = 'ammo-shotgun', price = 1},
			{ name = 'ammo-sniper', price = 1},
			{ name = 'ammo-emp', price = 1},
			{ name = 'at_clip_extended_pistol', price = 1},
			{ name = 'at_clip_extended_pistol', price = 1},
			{ name = 'at_clip_extended_shotgun', price = 1},
			{ name = 'at_clip_extended_sniper', price = 1},
			{ name = 'at_clip_extended_smg', price = 1},
			{ name = 'at_clip_extended_rifle', price = 1},
			{ name = 'at_clip_extended_mg', price = 1},
			{ name = 'at_clip_drum_shotgun', price = 1},
			{ name = 'at_clip_drum_smg', price = 1},
			{ name = 'at_clip_drum_rifle', price = 1},
			{ name = 'at_grip', price = 1},
			{ name = 'at_barrel', price = 1},
			{ name = 'at_muzzle_flat', price = 1},
			{ name = 'at_suppressor_light', price = 1},
			{ name = 'at_suppressor_heavy', price = 1},
			{ name = 'at_compensator', price = 1},
			{ name = 'at_flashlight', price = 1},
			{ name = 'at_scope_small', price = 1},
			{ name = 'at_scope_medium', price = 1},
			{ name = 'at_scope_advanced', price = 1},
			{ name = 'at_scope_zoom', price = 1},

		}, locations = {
			vec3(898.0925, -3221.5496, -98.2476),
			vec3(-261.2438, -2209.0032, 10.0691),
		}
	},

	Juwelier = {
		name = 'Los Santos Customs Mall',
		inventory = {
			{ name = 'single_nossystem', price = 3500 },	
			{ name = 'nos_bottle', price = 500 },	
			{ name = 'chip1', price = 2500 },					
		}, locations = {
            vector3(-546.0455, -585.2945, 34.6788),
		}	
	},
}
