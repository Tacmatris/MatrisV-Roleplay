-- Fixed stashes (lockers, chests, storage rooms).
-- IMPORTANT: coordinates are approximate, check them in game and adjust them.
-- owner = true: every character gets a personal stash at this spot.
return {
	{
		coords = vec3(-275.80, 803.60, 119.38),
		target = {
			loc = vec3(-275.80, 803.60, 119.38),
			length = 1.2,
			width = 1.6,
			heading = 0,
			minZ = 118.4,
			maxZ = 120.6,
			label = 'Spind öffnen'
		},
		name = 'sheriff_locker_valentine',
		label = 'Spind (Sheriffbüro Valentine)',
		owner = true,
		slots = 50,
		weight = 60000,
		groups = shared.police
	},

	{
		coords = vec3(2507.20, -1307.40, 48.95),
		target = {
			loc = vec3(2507.20, -1307.40, 48.95),
			length = 1.2,
			width = 1.6,
			heading = 0,
			minZ = 47.9,
			maxZ = 50.1,
			label = 'Spind öffnen'
		},
		name = 'sheriff_locker_saintdenis',
		label = 'Spind (Polizeiwache Saint Denis)',
		owner = true,
		slots = 50,
		weight = 60000,
		groups = shared.police
	},

	{
		coords = vec3(-287.40, 811.20, 119.40),
		target = {
			loc = vec3(-287.40, 811.20, 119.40),
			length = 1.0,
			width = 1.4,
			heading = 0,
			minZ = 118.4,
			maxZ = 120.6,
			label = 'Arzneischrank öffnen'
		},
		name = 'doctor_cabinet_valentine',
		label = 'Arzneischrank (Arztpraxis Valentine)',
		owner = false,
		slots = 40,
		weight = 40000,
		groups = { ['doctor'] = 0, ['medic'] = 0 }
	},
}
