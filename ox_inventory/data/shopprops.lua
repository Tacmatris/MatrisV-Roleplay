-- ============================================================================
--  Props zum Auswaehlen im /ladeneditor (Taste Q und R blaettern, H oeffnet die Liste)
--
--  Eigene Props: einfach den Model-Namen in eine Gruppe schreiben oder eine neue Gruppe anlegen.
--  goods = true: Diese Gruppe wird auch angeboten, wenn man einzelne Ware hinstellt.
--  Kennt der Client ein Model nicht, wird es uebersprungen.
--  Alle Items aus data/itemprops.lua stehen zusaetzlich unter ihrem Namen in der Liste.
-- ============================================================================
return {
	{ label = 'Regale', props = {
		'v_ret_247shelves01', 'v_ret_247shelves02', 'v_ret_247shelves03', 'v_ret_247shelves04', 'v_ret_247shelves05', 'v_ret_ml_liqshelfa',
		'v_ret_ml_liqshelfb', 'v_ret_ml_liqshelfc', 'v_ret_ml_liqshelfd', 'v_ret_ml_liqshelfe', 'v_ret_ml_shelfrk', 'prop_shelves_01', 'prop_shelves_02',
		'prop_shelves_03', 'prop_display_unit_01', 'prop_display_unit_02', 'prop_food_bs_bshelf', 'prop_food_cb_bshelf',
	} },
	{ label = 'Kühlschränke', props = {
		'v_ret_ml_fridge', 'v_ret_ml_fridge02', 'prop_bar_fridge_01', 'prop_bar_fridge_02', 'prop_bar_fridge_03', 'prop_bar_fridge_04', 'prop_fridge_01',
		'prop_fridge_03', 'prop_ice_box_01', 'prop_vend_fridge01',
	} },
	{ label = 'Obststände', props = {
		'prop_fruit_stand_01', 'prop_fruit_stand_02', 'prop_fruit_stand_03', 'prop_fruitstand_01', 'prop_fruitstand_b', 'prop_juicestand',
		'prop_fruit_plas_crate_01', 'prop_fruit_basket', 'prop_fruit_sign_01',
	} },
	{ label = 'Kassen', props = { 'prop_till_01', 'prop_till_02', 'prop_till_03', 'v_ret_gc_cashreg' } },
	{ label = 'Automaten', props = {
		'prop_vend_snak_01', 'prop_vend_soda_01', 'prop_vend_soda_02', 'prop_vend_water_01', 'prop_vend_coffe_01', 'prop_vend_fags_01', 'prop_vend_condom_01',
		'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_gumball_01', 'prop_gumball_02', 'prop_gumball_03', 'prop_slush_dispenser', 'prop_juice_dispenser',
		'prop_coffee_mac_01', 'prop_coffee_mac_02', 'prop_chip_fryer', 'prop_micro_01', 'prop_micro_02', 'prop_micro_04',
	} },
	{ label = 'Warenreihen', props = {
		'v_ret_247_bread1', 'v_ret_247_cereal1', 'v_ret_247_choptom', 'v_ret_247_cigs', 'v_ret_247_donuts', 'v_ret_247_eggs', 'v_ret_247_flour', 'v_ret_247_fruit',
		'v_ret_247_ketchup1', 'v_ret_247_ketchup2', 'v_ret_247_lottery', 'v_ret_247_mustard', 'v_ret_247_noodle1', 'v_ret_247_noodle2', 'v_ret_247_noodle3',
		'v_ret_247_pharmbetta', 'v_ret_247_pharmbox', 'v_ret_247_pharmdeo', 'v_ret_247_pharmstuff', 'v_ret_247_popbot4', 'v_ret_247_popcan2',
		'v_ret_247_soappowder2', 'v_ret_247_sweetcount', 'v_ret_247_swtcorn2', 'v_ret_247_tomsoup1', 'v_ret_247_tuna', 'v_ret_247_vegsoup1', 'v_ret_247_win1',
		'v_ret_247_win2', 'v_ret_247_win3', 'v_ret_ml_chips1', 'v_ret_ml_chips2', 'v_ret_ml_chips3', 'v_ret_ml_chips4', 'v_ret_ml_cigs', 'v_ret_ml_cigs2',
		'v_ret_ml_cigs3', 'v_ret_ml_cigs4', 'v_ret_ml_cigs5', 'v_ret_ml_cigs6', 'v_ret_ml_sweet1', 'v_ret_ml_sweet2', 'v_ret_ml_sweet3', 'v_ret_ml_sweet4',
		'v_ret_ml_sweet5', 'v_ret_ml_sweet6', 'v_ret_ml_sweet7', 'v_ret_ml_sweet8', 'v_ret_ml_sweet9', 'v_ret_ml_sweetego', 'v_ret_washpow1', 'v_ret_washpow2',
	} },
	{ label = 'Lebensmittel', goods = true, props = {
		'prop_food_bs_bag_01', 'prop_food_bs_burg1', 'prop_food_bs_burg3', 'prop_food_bs_burger2', 'prop_food_bs_chips', 'prop_food_bs_coffee', 'prop_food_bs_juice01',
		'prop_food_bs_juice02', 'prop_food_bs_juice03', 'prop_food_bs_soda_01', 'prop_food_bs_soda_02', 'prop_food_burg1', 'prop_food_burg2', 'prop_food_burg3',
		'prop_food_cb_burg01', 'prop_food_cb_burg02', 'prop_food_cb_chips', 'prop_food_cb_coffee', 'prop_food_cb_donuts', 'prop_food_cb_juice01',
		'prop_food_cb_juice02', 'prop_food_cb_nugets', 'prop_food_cb_soda_01', 'prop_food_cb_soda_02', 'prop_food_chips', 'prop_food_coffee', 'prop_food_juice01',
		'prop_food_juice02', 'prop_food_ketchup', 'prop_food_mustard', 'prop_food_sugarjar', 'prop_donut_01', 'prop_donut_02', 'prop_donut_02b', 'prop_candy_pqs',
		'prop_veg_crop_03_cab', 'prop_veg_crop_03_pump', 'prop_veg_crop_orange', 'prop_ice_cube_01',
	} },
	{ label = 'Dosen und Flaschen', goods = true, props = {
		'prop_ecola_can', 'prop_orang_can_01', 'prop_ld_can_01', 'prop_energy_drink', 'prop_beer_bottle', 'prop_beer_am', 'prop_beer_bar', 'prop_beer_bison',
		'prop_beer_blr', 'prop_beer_jakey', 'prop_beer_logger', 'prop_beer_patriot', 'prop_beer_pissh', 'prop_beer_pride', 'prop_beer_stz', 'prop_beerdusche',
		'prop_rum_bottle', 'prop_vodka_bottle', 'prop_whiskey_bottle', 'prop_wine_bot_01', 'prop_wine_bot_02', 'prop_wine_red', 'prop_wine_rose', 'prop_wine_white',
		'prop_champ_01a', 'prop_champ_01b', 'prop_champ_jer_01a', 'prop_champ_jer_01b',
	} },
	{ label = 'Tüten und Schachteln', goods = true, props = {
		'prop_paper_bag_01', 'prop_paper_bag_small', 'prop_food_bag1', 'prop_food_bag2', 'prop_shopping_bags01', 'prop_shopping_bags02', 'v_ret_baglrg', 'v_ret_bagsml',
		'v_ret_box', 'prop_cigar_pack_01', 'prop_cigar_pack_02', 'prop_cigar_01', 'prop_box_tea01a', 'v_ret_tissue',
	} },
	{ label = 'Waffenladen', props = {
		'v_ret_gc_ammo1', 'v_ret_gc_ammo2', 'v_ret_gc_ammo3', 'v_ret_gc_ammo4', 'v_ret_gc_ammo5', 'v_ret_gc_ammo8', 'v_ret_gc_ammostack', 'v_ret_gc_bag01',
		'v_ret_gc_bag02', 'v_ret_gc_bootdisp', 'v_ret_gc_box1', 'v_ret_gc_box2', 'v_ret_gc_bullet', 'v_ret_gc_ear01', 'v_ret_gc_ear02', 'v_ret_gc_ear03',
		'v_ret_gc_gasmask', 'v_ret_gc_knifehold1', 'v_ret_gc_knifehold2', 'v_ret_gc_mugdisplay', 'v_ret_gc_tshirt1', 'v_ret_gc_tshirt5', 'prop_box_ammo01a',
		'prop_box_ammo02a', 'prop_box_ammo03a', 'prop_box_ammo04a', 'prop_box_ammo07a', 'prop_box_guncase_01a', 'prop_box_guncase_02a', 'prop_box_guncase_03a',
	} },
	{ label = 'Kisten und Kartons', props = {
		'prop_crate_01a', 'prop_crate_02a', 'prop_crate_03a', 'prop_crate_04a', 'prop_crate_05a', 'prop_crate_06a', 'prop_crate_07a', 'prop_crate_08a', 'prop_crate_11a',
		'prop_cratepile_01a', 'prop_cratepile_02a', 'prop_cratepile_03a', 'prop_watercrate_01', 'prop_champ_box_01', 'prop_beer_box_01', 'prop_box_wood01a',
		'prop_box_wood02a', 'prop_box_wood03a', 'prop_boxpile_02b', 'prop_boxpile_06b', 'prop_boxpile_07d', 'prop_cardbordbox_01a', 'prop_cardbordbox_02a',
		'prop_cardbordbox_03a', 'prop_cardbordbox_04a', 'prop_cardbordbox_05a',
	} },
	{ label = 'Tische und Stühle', props = {
		'v_ret_tablesml', 'v_ret_ml_tablea', 'v_ret_ml_tableb', 'v_ret_ml_tablec', 'prop_table_01', 'prop_table_02', 'prop_table_03', 'prop_table_04', 'prop_table_05',
		'prop_table_06', 'prop_tablesmall_01', 'v_ret_chair', 'v_ret_chair_white', 'v_ret_gc_chair01', 'v_ret_gc_chair02', 'v_ret_gc_chair03',
	} },
	{ label = 'Deko', props = {
		'v_ret_flowers', 'v_ret_gc_plant1', 'prop_pot_plant_01a', 'prop_pot_plant_02a', 'prop_pot_plant_03a', 'prop_pot_plant_04a', 'prop_pot_plant_05a',
		'prop_plant_int_01a', 'prop_plant_int_02a', 'prop_plant_int_03a', 'prop_plant_int_04a', 'v_ret_mirror', 'v_ret_gc_clock', 'v_ret_gc_tv', 'v_ret_gc_fan',
		'v_ret_gc_lamp', 'v_ret_gc_bin', 'v_ret_gc_phone', 'v_ret_gc_calc', 'v_ret_gc_print', 'v_ret_247_lotterysign', 'prop_news_disp_01a', 'prop_news_disp_02a',
		'prop_news_disp_03a', 'prop_beer_neon_01', 'prop_beer_neon_02', 'prop_beer_neon_03', 'prop_beer_neon_04', 'v_ret_neon_baracho', 'v_ret_neon_blarneys',
		'v_ret_neon_logger', 'prop_speaker_06', 'prop_kettle_01', 'prop_toaster_01',
	} },
}
