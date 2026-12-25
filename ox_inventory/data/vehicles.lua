return {
	-- 0	vehicle has no storage
	-- 1	vehicle has no trunk storage
	-- 2	vehicle has no glovebox storage
	-- 3	vehicle has trunk in the hood
	Storage = {
		[`jester`] = 3,
		[`adder`] = 3,
		[`osiris`] = 1,
		[`pfister811`] = 1,
		[`penetrator`] = 1,
		[`autarch`] = 1,
		[`bullet`] = 1,
		[`cheetah`] = 1,
		[`cyclone`] = 1,
		[`voltic`] = 1,
		[`reaper`] = 3,
		[`entityxf`] = 1,
		[`t20`] = 1,
		[`taipan`] = 1,
		[`tezeract`] = 1,
		[`torero`] = 3,
		[`turismor`] = 1,
		[`fmj`] = 1,
		[`infernus`] = 1,
		[`italigtb`] = 3,
		[`italigtb2`] = 3,
		[`nero2`] = 1,
		[`vacca`] = 3,
		[`vagner`] = 1,
		[`visione`] = 1,
		[`prototipo`] = 1,
		[`zentorno`] = 1,
		[`trophytruck`] = 0,
		[`trophytruck2`] = 0,
		[`streamer216`] = 1,

	},

	-- slots, maxWeight; default weight is 8000 per slot
	glovebox = {
		[0] = {11, 1000},		-- Compact
		[1] = {11, 1000},		-- Sedan
		[2] = {50, 5000},		-- SUV
		[3] = {11, 1000},		-- Coupe
		[4] = {11, 1000},		-- Muscle
		[5] = {11, 1000},		-- Sports Classic
		[6] = {11, 1000},		-- Sports
		[7] = {11, 1000},		-- Super
		[8] = {11, 1000},		-- Motorcycle
		[9] = {11, 1000},		-- Offroad
		[10] = {500, 50000},		-- Industrial
		[11] = {11, 1000},		-- Utility
		[12] = {10, 10000},		-- Van
		[14] = {11, 1000},		-- Boat
		[15] = {500, 5000000},		-- Helicopter
		[16] = {500, 50000},		-- Plane
		[17] = {11, 1000},		-- Service
		[18] = {11, 1000},		-- Emergency
		[19] = {11, 1000},		-- Military
		[20] = {500, 50000},		-- Commercial (trucks)
		models = {
			[`streamer216`] = {500, 5000000},
			[`titan`] = {500, 50000}
		}
	},

	trunk = {
		[0] = {20, 20000},		-- Compact
		[1] = {20, 25000},		-- Sedan
		[2] = {30, 300000},		-- SUV
		[3] = {20, 20000},		-- Coupe
		[4] = {20, 20000},		-- Muscle
		[5] = {20, 20000},		-- Sports Classic
		[6] = {20, 20000},		-- Sports
		[7] = {5, 5000},		-- Super
		[8] = {5, 2000},		-- Motorcycle
		[9] = {30, 300000},		-- Offroad
		[10] = {40, 400000},	-- Industrial
		[11] = {40, 400000},	-- Utility
		[12] = {35, 350000},	-- Van
		-- [14] -- Boat
		-- [15] -- Helicopter
		-- [16] -- Plane
		[17] = {40, 40000},	-- Service
		[18] = {50, 50000},	-- Emergency
		[19] = {40, 40000},	-- Military
		[20] = {100, 30000},	-- Commercial
		models = {
			[`docktrailer`] = {500, 5000000},
			[`trailers`] = {500, 5000000},
			[`trailers2`] = {500, 5000000},
			[`benson`] = {500, 5000000},
			[`trflat`] = {500, 100000},
			[`baletrailer`] = {50, 5000000},
			[`graintrailer`] = {50, 5000000},
			[`trailers4`] = {500, 5000000},
			[`trailerlogs`] = {500, 5000000},
			[`titan`] = {500, 5000000},
			[`mule`] = {500, 5000000},
			[`streamer216`] = {500, 500000}

			
		},
		boneIndex = {
			[`pounder`] = 'chassis'
		}
	}
}
