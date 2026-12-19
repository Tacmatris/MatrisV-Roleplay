-- Crafting benches for the RedM / VORP port.
-- Ingredients: whole numbers are consumed, values below 1 only wear the tool down (0.05 = 5 % durability).
-- A bench without points / zones can be opened anywhere: the "campfire" bench opens when a
-- kit_campfire is used (see modules/items/client.lua).
-- IMPORTANT: coordinates are approximate, check them in game and adjust them.

local meats = {
	'game', 'big_game', 'venison', 'mature_venison', 'prime_beef', 'beef', 'pork', 'gristly_mutton',
	'stringy', 'plump_bird', 'bird', 'exotic_bird', 'herptile', 'flaky_fish', 'succulent_fish', 'crustacean',
}

local campfire = {}

for i = 1, #meats do
	local meat = meats[i]

	campfire[#campfire + 1] = {
		name = ('meat_%s_cooked'):format(meat),
		ingredients = { [('meat_%s_raw'):format(meat)] = 1 },
		duration = 5000,
		count = 1,
	}

	campfire[#campfire + 1] = {
		name = ('meat_%s_seasoned'):format(meat),
		ingredients = { [('meat_%s_raw'):format(meat)] = 1, herb_creeping_thyme = 1 },
		duration = 6000,
		count = 1,
	}
end

-- gutting fish
local smallFish = { 'bluegill', 'perch', 'rock_bass', 'redfin_pickerel', 'bullhead_catfish', 'chain_pickerel' }
local bigFish = { 'channel_catfish', 'lake_sturgeon', 'largemouth_bass', 'longnose_gar', 'muskie', 'northern_pike', 'smallmouth_bass', 'sockeye_salmon', 'steelhead_trout' }

for i = 1, #smallFish do
	campfire[#campfire + 1] = { name = 'meat_flaky_fish_raw', ingredients = { ['fish_' .. smallFish[i]] = 1, WEAPON_MELEE_KNIFE = 0.01 }, duration = 3000, count = 1 }
end

for i = 1, #bigFish do
	campfire[#campfire + 1] = { name = 'meat_succulent_fish_raw', ingredients = { ['fish_' .. bigFish[i]] = 1, WEAPON_MELEE_KNIFE = 0.01 }, duration = 4000, count = 2 }
end

local function add(list, recipe) list[#list + 1] = recipe end

add(campfire, { name = 'meat_crustacean_raw', ingredients = { fish_crayfish = 2 }, duration = 3000, count = 1 })
add(campfire, { name = 'meat_herptile_raw', ingredients = { fish_frog_legs = 1 }, duration = 2000, count = 1 })
add(campfire, { name = 'consumable_stew', ingredients = { meat_game_raw = 1, herb_wild_carrot = 1, herb_oregano = 1, kit_cooking_pot = 0.02 }, duration = 10000, count = 1 })
add(campfire, { name = 'consumable_fish_stew', ingredients = { meat_flaky_fish_raw = 1, herb_wild_carrot = 1, herb_creeping_thyme = 1, kit_cooking_pot = 0.02 }, duration = 10000, count = 1 })
add(campfire, { name = 'consumable_beans_bacon', ingredients = { consumable_canned_beans = 1, consumable_bacon = 1, kit_frying_pan = 0.02 }, duration = 6000, count = 1 })
add(campfire, { name = 'consumable_potato', ingredients = { provision_seeds_potato = 1 }, duration = 6000, count = 1 })
add(campfire, { name = 'consumable_corn_cob', ingredients = { provision_corn = 1 }, duration = 5000, count = 1 })
add(campfire, { name = 'consumable_egg_boiled', ingredients = { provision_egg_chicken = 1, kit_cooking_pot = 0.01 }, duration = 4000, count = 1 })
add(campfire, { name = 'consumable_tea', ingredients = { herb_chamomile = 1, consumable_water = 1, kit_coffee_pot = 0.01 }, duration = 5000, count = 1 })
add(campfire, { name = 'consumable_porridge', ingredients = { horse_oats = 1, consumable_water = 1, kit_cooking_pot = 0.01 }, duration = 6000, count = 1 })

local workbench = {
	{ name = 'kit_lockpick', ingredients = { provision_scrap_metal = 1, kit_hammer = 0.05 }, duration = 5000, count = 2 },
	{ name = 'provision_rope', ingredients = { provision_twine = 3 }, duration = 6000, count = 1 },
	{ name = 'provision_wood_plank', ingredients = { provision_wood_log = 1, kit_saw = 0.02 }, duration = 8000, count = 4 },
	{ name = 'provision_firewood', ingredients = { provision_wood_log = 1, kit_axe = 0.02 }, duration = 6000, count = 4 },
	{ name = 'kit_campfire', ingredients = { provision_firewood = 2, provision_stone = 3 }, duration = 5000, count = 1 },
	{ name = 'container_sack', ingredients = { provision_canvas = 1, provision_twine = 1 }, duration = 5000, count = 1 },
	{ name = 'container_satchel', ingredients = { provision_leather = 2, provision_thread = 1, kit_sewing = 0.05 }, duration = 12000, count = 1 },
	{ name = 'consumable_bandage', ingredients = { provision_cloth = 1 }, duration = 3000, count = 2 },
	{ name = 'provision_leather', ingredients = { animal_hide_raw = 1, provision_salt = 1 }, duration = 10000, count = 1 },
	{ name = 'provision_nails', ingredients = { provision_iron_bar = 1, kit_hammer = 0.02 }, duration = 6000, count = 10 },
	{ name = 'provision_iron_bar', ingredients = { provision_iron_ore = 2, provision_coal = 1 }, duration = 12000, count = 1 },
	{ name = 'provision_horseshoe', ingredients = { provision_iron_bar = 1, kit_hammer = 0.02, kit_tongs = 0.02 }, duration = 8000, count = 2 },
	{ name = 'provision_gunpowder', ingredients = { provision_saltpeter = 2, provision_sulfur = 1, provision_charcoal = 1 }, duration = 8000, count = 2 },
	{ name = 'ammo_revolver', ingredients = { provision_lead = 1, provision_gunpowder = 1, provision_bullet_casings = 1 }, duration = 8000, count = 12 },
	{ name = 'ammo_repeater', ingredients = { provision_lead = 1, provision_gunpowder = 1, provision_bullet_casings = 1 }, duration = 8000, count = 10 },
	{ name = 'ammo_rifle', ingredients = { provision_lead = 2, provision_gunpowder = 1, provision_bullet_casings = 1 }, duration = 9000, count = 8 },
	{ name = 'ammo_shotgun', ingredients = { provision_lead = 2, provision_gunpowder = 1, provision_bullet_casings = 1 }, duration = 9000, count = 8 },
	{ name = 'ammo_arrow', ingredients = { provision_wood_plank = 1, feather_turkey = 2, provision_scrap_metal = 1 }, duration = 8000, count = 6 },
	{ name = 'ammo_arrow_fire', ingredients = { ammo_arrow = 3, provision_lamp_oil = 1, provision_cloth = 1 }, duration = 6000, count = 3 },
	{ name = 'ammo_arrow_poison', ingredients = { ammo_arrow = 3, herb_oleander_sage = 2 }, duration = 6000, count = 3 },
	{ name = 'consumable_cigarette', ingredients = { provision_tobacco_leaf = 1, provision_cigarette_papers = 1 }, duration = 3000, count = 2 },
}

local herbalist = {
	{ name = 'tonic_health_cure', ingredients = { herb_yarrow = 2, herb_burdock_root = 1, provision_bottle_alcohol = 1, provision_empty_bottle = 1 }, duration = 8000, count = 1 },
	{ name = 'tonic_health_cure_special', ingredients = { tonic_health_cure = 1, herb_american_ginseng = 1, herb_feverfew = 1 }, duration = 10000, count = 1 },
	{ name = 'tonic_snake_oil', ingredients = { animal_snake_venom = 1, herb_wild_mint = 1, provision_bottle_alcohol = 1, provision_empty_bottle = 1 }, duration = 8000, count = 1 },
	{ name = 'tonic_stamina', ingredients = { herb_alaskan_ginseng = 1, herb_wintergreen = 1, provision_bottle_alcohol = 1, provision_empty_bottle = 1 }, duration = 8000, count = 1 },
	{ name = 'tonic_miracle', ingredients = { tonic_health_cure = 1, tonic_snake_oil = 1, tonic_stamina = 1 }, duration = 12000, count = 1 },
	{ name = 'tonic_ginseng_elixir', ingredients = { herb_american_ginseng = 2, herb_alaskan_ginseng = 1, provision_empty_bottle = 1 }, duration = 8000, count = 1 },
	{ name = 'tonic_valerian', ingredients = { herb_chamomile = 2, herb_feverfew = 1, provision_bottle_alcohol = 1, provision_empty_bottle = 1 }, duration = 8000, count = 1 },
	{ name = 'tonic_antidote', ingredients = { animal_snake_venom = 1, herb_milkweed = 1, herb_echinacea = 1, provision_empty_bottle = 1 }, duration = 9000, count = 1 },
	{ name = 'tonic_cough_syrup', ingredients = { consumable_honey = 1, herb_wild_mint = 1, provision_empty_bottle = 1 }, duration = 6000, count = 2 },
	{ name = 'consumable_bandage_herbal', ingredients = { consumable_bandage = 1, herb_yarrow = 1 }, duration = 4000, count = 1 },
	{ name = 'consumable_ointment', ingredients = { animal_fat = 1, herb_yarrow = 1, provision_empty_jar = 1 }, duration = 6000, count = 2 },
	{ name = 'consumable_cover_scent', ingredients = { animal_skunk_gland = 1, herb_desert_sage = 1, provision_empty_jar = 1 }, duration = 6000, count = 1 },
	{ name = 'tonic_horse_medicine', ingredients = { herb_burdock_root = 1, herb_yarrow = 1, provision_empty_bottle = 1 }, duration = 8000, count = 1 },
	{ name = 'tonic_horse_stimulant', ingredients = { herb_alaskan_ginseng = 1, horse_sugarcube = 1, provision_empty_bottle = 1 }, duration = 8000, count = 1 },
	{ name = 'provision_herbal_mix', ingredients = { herb_oregano = 1, herb_creeping_thyme = 1, herb_wild_mint = 1 }, duration = 4000, count = 2 },
	{ name = 'bait_herbivore', ingredients = { provision_corn = 1, herb_burdock_root = 1 }, duration = 4000, count = 1 },
	{ name = 'bait_predator', ingredients = { meat_stringy_raw = 1, herb_oregano = 1 }, duration = 4000, count = 1 },
}

local still = {
	{ name = 'provision_mash', ingredients = { provision_corn = 3, provision_sugar = 1, consumable_water = 1, provision_yeast = 1 }, duration = 15000, count = 1 },
	{ name = 'consumable_moonshine', ingredients = { provision_mash = 1, provision_empty_jug = 1 }, duration = 20000, count = 1 },
	{ name = 'provision_bottle_alcohol', ingredients = { provision_mash = 1, provision_empty_bottle = 1 }, duration = 20000, count = 1 },
	{ name = 'consumable_beer', ingredients = { provision_barley = 2, provision_hops = 1, provision_yeast = 1, consumable_water = 1 }, duration = 15000, count = 3 },
}

return {
	{
		name = 'campfire',
		label = 'Lagerfeuer',
		items = campfire,
	},
	{
		name = 'workbench',
		label = 'Werkbank',
		items = workbench,
		points = {
			vec3(-370.60, 796.20, 116.20),   -- Valentine, behind the stables
			vec3(2852.30, -1231.90, 47.60),  -- Saint Denis, docks
			vec3(-5520.40, -2950.10, -1.80), -- Tumbleweed
		},
		blip = { id = 'blip_shop_blacksmith', name = 'Werkbank' },
	},
	{
		name = 'herbalist',
		label = 'Kräutertisch',
		items = herbalist,
		points = {
			vec3(-289.60, 810.20, 119.40),   -- Valentine, doctor
			vec3(2723.40, -1235.10, 50.40),  -- Saint Denis, doctor
		},
	},
	{
		name = 'moonshine_still',
		label = 'Destille',
		items = still,
		points = {
			vec3(1785.20, -820.40, 42.80),   -- hidden in the woods near Rhodes / Lemoyne
		},
	},
}
