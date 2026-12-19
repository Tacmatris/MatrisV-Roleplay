-- RedM storage definitions
-- trunk    = wagon load (Ladefläche)     { slots, maxWeight }
-- glovebox = horse saddlebags (Satteltaschen)  { slots, maxWeight }
--
-- Persistence: a wagon/horse inventory is saved to the database when the entity carries the
-- state bag `invId` (set it from your stable / wagon script, e.g. Entity(entity).state:set('invId', 'horse_123', true))
-- or when it is registered with exports.ox_inventory:SetEntityInventoryId(netId, id) on the server.
-- Without an id the storage is temporary and is cleared once the entity despawns.
return {
	trunk = {
		-- fallback for any wagon model not listed below (set to false to disable unknown wagons)
		default = { 20, 80000 },
		models = {
			[`cart01`] = { 15, 60000 },
			[`cart02`] = { 15, 60000 },
			[`cart03`] = { 20, 80000 },
			[`cart04`] = { 20, 80000 },
			[`cart05`] = { 15, 60000 },
			[`cart06`] = { 25, 100000 },
			[`cart07`] = { 15, 60000 },
			[`cart08`] = { 15, 60000 },
			[`buggy01`] = { 6, 20000 },
			[`buggy02`] = { 6, 20000 },
			[`buggy03`] = { 6, 20000 },
			[`chuckwagon000x`] = { 35, 160000 },
			[`chuckwagon002x`] = { 35, 160000 },
			[`supplywagon`] = { 40, 200000 },
			[`armysupplywagon`] = { 40, 200000 },
			[`wagon02x`] = { 30, 140000 },
			[`wagon03x`] = { 30, 140000 },
			[`wagon04x`] = { 30, 140000 },
			[`wagon05x`] = { 30, 140000 },
			[`wagon06x`] = { 30, 140000 },
			[`wagontraveller01x`] = { 35, 150000 },
			[`wagonwork01x`] = { 35, 170000 },
			[`wagondoc01x`] = { 25, 100000 },
			[`wagondairy01x`] = { 30, 120000 },
			[`wagonprison01x`] = { 10, 40000 },
			[`policewagon01x`] = { 10, 40000 },
			[`logwagon`] = { 10, 300000 },
			[`oilwagon01x`] = { 10, 200000 },
			[`coal_wagon`] = { 10, 250000 },
			[`huntercart01`] = { 25, 150000 },
			[`coach2`] = { 15, 60000 },
			[`coach3`] = { 15, 60000 },
			[`coach4`] = { 15, 60000 },
			[`coach5`] = { 15, 60000 },
			[`coach6`] = { 15, 60000 },
			[`stagecoach001x`] = { 20, 80000 },
			[`stagecoach002x`] = { 20, 80000 },
			[`stagecoach003x`] = { 20, 80000 },
			[`stagecoach004x`] = { 20, 80000 },
			[`stagecoach005x`] = { 20, 80000 },
			[`stagecoach006x`] = { 20, 80000 },
			[`wagonarmoured01x`] = { 30, 200000 },
			[`canoe`] = { 6, 25000 },
			[`canoetreetrunk`] = { 6, 25000 },
			[`pirogue`] = { 6, 25000 },
			[`rowboat`] = { 10, 40000 },
			[`rowboatswamp`] = { 10, 40000 },
			[`keelboat`] = { 25, 120000 },
		}
	},

	glovebox = {
		-- every horse model uses this size unless listed below
		default = { 10, 25000 },
		-- allow looting saddlebags of dead horses
		deadhorses = true,
		models = {
			-- draft breeds carry more
			[`a_c_horse_shire_darkbay`] = { 14, 40000 },
			[`a_c_horse_shire_lightgrey`] = { 14, 40000 },
			[`a_c_horse_shire_ravenblack`] = { 14, 40000 },
			[`a_c_horse_belgian_blondchestnut`] = { 14, 40000 },
			[`a_c_horse_belgian_mealychestnut`] = { 14, 40000 },
			[`a_c_horse_suffolkpunch_redchestnut`] = { 14, 40000 },
			[`a_c_horse_suffolkpunch_sorrel`] = { 14, 40000 },
			[`a_c_donkey_01`] = { 12, 35000 },
			[`a_c_horsemule_01`] = { 14, 40000 },
		}
	},
}
