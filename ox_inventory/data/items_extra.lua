-- ============================================================================
--  Zusaetzliche Items: Waren aus den Laeden und Geldtaschen
--
--  Gibt es ein Item schon in data/items.lua, gilt der Eintrag dort. Hier eingetragene
--  Felder fuellen dann nur Luecken (z.B. Ketchup, der bisher nicht essbar war).
--
--  ground  Prop auf dem Boden, im Regal und in der Hand (wie data/itemprops.lua)
--  fall    Physik-Klasse (wie data/itemphysics.lua)
-- ============================================================================

---Essen. anim/prop: siehe data/animations.lua, prop darf auch ein eigenes { model, pos, rot } sein
local function essen(label, weight, hunger, ground, fall, extra)
	local item = {
		label = label,
		weight = weight,
		stack = true,
		close = true,
		ground = ground,
		fall = fall or 'food',
		client = {
			status = { hunger = hunger },
			anim = 'eating',
			usetime = 4000,
			cancel = true,
		},
	}

	for k, v in pairs(extra or {}) do
		if k == 'thirst' then item.client.status.thirst = v
		elseif k == 'prop' then item.client.prop = v
		else item[k] = v end
	end

	return item
end

local function trinken(label, weight, thirst, ground, fall, extra)
	local item = essen(label, weight, nil, ground, fall, extra)

	item.client.status.thirst = thirst
	item.client.anim = { dict = 'mp_player_intdrink', clip = 'loop_bottle' }
	item.client.usetime = 5000

	return item
end

---Dose oder Flasche, die in der rechten Hand liegt
local function flasche(model)
	return { model = joaat(model), pos = vec3(0.02, 0.008, 0.03), rot = vec3(0.0, 0.0, 0.0) }
end

local function snack(model)
	return { model = joaat(model), pos = vec3(0.02, 0.02, 0.002), rot = vec3(-30.0, -180.0, -200.0) }
end

return {
	-- ------------------------------------------------------------------
	-- Essen
	-- ------------------------------------------------------------------
	cornflakes = essen('Cornflakes', 375, 180000, { 'v_res_fa_cereal01', 'v_res_tt_cereal01' }, 'box', { description = 'Knusprig, auch ohne Milch.' }),
	instantnudeln = essen('Instant-Nudeln', 90, 160000, { 'v_res_fa_potnoodle', 'prop_ff_noodle_01' }, 'food', { prop = 'pommes', description = 'Deckel auf, Wasser drauf, fertig.' }),
	tomatensuppe = essen('Dose Tomatensuppe', 400, 190000, { 'v_res_fa_tintomsoup' }, 'can', { thirst = 40000 }),
	gemuesesuppe = essen('Dose Gemüsesuppe', 400, 190000, { 'v_res_fa_tintomsoup' }, 'can', { thirst = 40000 }),
	tomatendose = essen('Gehackte Tomaten', 400, 90000, { 'v_res_fa_tintomsoup' }, 'can', { thirst = 30000 }),
	maisdose = essen('Dosenmais', 300, 110000, { 'v_res_fa_tincorn' }, 'can'),
	thunfischdose = essen('Thunfisch in der Dose', 160, 150000, { 'v_res_fa_tincorn' }, 'can'),
	eier_pack = essen('Eier (Packung)', 600, 120000, { 'v_ret_247_eggs', 'v_res_tt_cbbox' }, 'food', { description = 'Vorsicht, zerbrechlich.' }),
	obstmix = essen('Obstmix', 300, 130000, { 'v_ret_247_fruit', 'prop_fruit_basket' }, 'fruit', { thirst = 60000 }),
	gummibaerchen = essen('Gummibärchen', 200, 60000, { 'ng_proc_food_chips01b', 'v_ret_ml_sweet1' }, 'bag'),

	-- Obst aus den Laeden. Die 2 am Ende haelt es von apple, banana, lime usw. getrennt, die andere Scripts benutzen.
	apple2 = essen('Frischer Apfel', 180, 90000, { 'sf_prop_sf_apple_01a', 'ng_proc_food_aple1a' }, 'fruit', { thirst = 20000 }),
	banana2 = essen('Frische Banane', 150, 100000, { 'bzzz_drink_juice_fruit_banana', 'ng_proc_food_nana1a' }, 'fruit', { thirst = 5000 }),
	orange2 = essen('Frische Orange', 180, 80000, { 'bzzz_fruits_mandarin_a', 'ng_proc_food_ornge1a' }, 'fruit', { thirst = 40000 }),
	pineapple2 = essen('Frische Ananas', 900, 160000, 'prop_pineapple', 'fruit', { thirst = 90000 }),
	peach2 = essen('Frischer Pfirsich', 150, 80000, { 'bzzz_drink_juice_fruit_peach', 'ng_proc_food_aple1a' }, 'fruit', { thirst = 30000 }),
	avocado2 = essen('Frische Avocado', 200, 120000, { 'bzzz_fruits_avocado_b', 'ng_proc_food_ornge1a' }, 'fruit'),
	melon2 = essen('Frische Melone', 2000, 150000, { 'ms_prop_melone', 'prop_veg_crop_03_pump' }, 'fruit', { thirst = 150000 }),
	mango2 = essen('Frische Mango', 300, 110000, { 'bzzz_fruits_mango_a', 'ng_proc_food_ornge1a' }, 'fruit', { thirst = 40000 }),
	cherry2 = essen('Frische Kirschen', 150, 60000, { 'bzzz_drink_juice_fruit_cherry', 'ng_proc_food_aple1a' }, 'fruit', { thirst = 20000 }),
	strawberry2 = essen('Frische Erdbeeren', 200, 70000, { 'bzzz_drink_juice_fruit_strawberry', 'ng_proc_food_aple1a' }, 'fruit', { thirst = 30000 }),
	lime2 = essen('Frische Limette', 70, 20000, { 'ms_prop_lime', 'ng_proc_food_ornge1a' }, 'fruit', { thirst = 30000 }),
	lemon2 = essen('Frische Zitrone', 100, 20000, 'ng_proc_food_ornge1a', 'fruit', { thirst = 40000 }),
	pear2 = essen('Frische Birne', 180, 90000, 'ng_proc_food_aple1a', 'fruit', { thirst = 25000 }),
	grape2 = essen('Frische Weintrauben', 250, 90000, 'ng_proc_food_aple1a', 'fruit', { thirst = 40000 }),
	kiwi2 = essen('Frische Kiwi', 80, 50000, 'ng_proc_food_ornge1a', 'fruit', { thirst = 20000 }),

	ego_riegel = essen('EgoChaser Riegel', 50, 70000, 'prop_choc_ego', 'small', { prop = snack('prop_choc_ego') }),
	meteorite_riegel = essen('Meteorite Riegel', 50, 70000, 'prop_choc_meto', 'small', { prop = snack('prop_choc_meto') }),
	kaugummi = essen('Kaugummi', 15, 5000, 'prop_candy_pqs', 'small'),
	kekse = essen('Kekse', 200, 90000, { 'prop_ld_snack_01', 'v_res_fa_bread03' }, 'food'),
	erdnuesse = essen('Geröstete Erdnüsse', 150, 90000, { 'ng_proc_food_chips01c', 'prop_choc_pq' }, 'bag', { description = 'Macht durstig.', thirst = -20000 }),
	muesliriegel = essen('Müsliriegel', 40, 80000, 'prop_choc_pq', 'small', { prop = snack('prop_choc_pq') }),
	dosenravioli = essen('Dose Ravioli', 450, 230000, 'v_res_fa_tintomsoup', 'can'),

	-- ------------------------------------------------------------------
	-- Trinken
	-- ------------------------------------------------------------------
	mineralwasser = trinken('Mineralwasser 0,5 l', 530, 330000, { 'prop_ld_flow_bottle', 'prop_water_bottle' }, 'plastic', { prop = flasche('prop_ld_flow_bottle') }),
	limo_flasche = trinken('Zitronenlimo', 530, 240000, { 'prop_ld_flow_bottle', 'v_ret_247_popbot4' }, 'plastic', { prop = flasche('prop_ld_flow_bottle') }),
	spryte = trinken('Spryte', 350, 210000, 'ng_proc_sodacan_01b', 'can', { prop = { model = joaat('ng_proc_sodacan_01b'), pos = vec3(0.005, -0.001, 0.08), rot = vec3(0.0, 0.0, 160.0) } }),
	apfelsaft = trinken('Apfelsaft', 1050, 280000, { 'prop_cs_milk_01', 'v_res_tt_milk' }, 'box', { prop = 'milk' }),
	kakao = trinken('Kakao', 520, 220000, { 'prop_cs_milk_01', 'v_res_tt_milk' }, 'box', { prop = 'milk' }),
	am_beer = trinken('A.M. Beer', 650, 120000, 'prop_beer_am', 'glass', { prop = 'beer' }),
	jakeys_beer = trinken("Jakey's", 650, 120000, 'prop_beer_jakey', 'glass', { prop = 'beer' }),
	logger_beer = trinken('Logger Beer', 650, 120000, 'prop_beer_logger', 'glass', { prop = 'beer' }),
	pisswasser = trinken('Pißwasser', 650, 120000, 'prop_beer_pissh', 'glass', { prop = 'beer' }),
	pride_beer = trinken('Pride Brew', 650, 120000, 'prop_beer_pride', 'glass', { prop = 'beer' }),

	-- Gibt es schon, war aber nicht essbar
	ketchup = essen('Ketchup', 50, 15000, nil, nil),
	senf = essen('Senf', 50, 15000, nil, nil),
	toastbrot = essen('Toastbrot', 50, 90000, nil, nil, { prop = 'waffel' }),

	-- ------------------------------------------------------------------
	-- Haushalt & Drogerie (nicht essbar)
	-- ------------------------------------------------------------------
	waschmittel = { label = 'Waschmittel', weight = 1200, ground = { 'v_res_fa_washlq', 'prop_detergent_01a' }, fall = 'box' },
	shampoo = { label = 'Shampoo', weight = 300, ground = { 'v_serv_bs_shampoo', 'prop_toilet_shamp_01' }, fall = 'plastic' },
	deo = { label = 'Deo', weight = 150, ground = { 'v_serv_bs_spray', 'v_ret_247_pharmdeo' }, fall = 'can' },
	pflaster = { label = 'Pflaster', weight = 30, ground = { 'v_res_tt_pharm1', 'v_ret_247_pharmbox' }, fall = 'small' },
	mundspuelung = { label = 'Mundspülung', weight = 550, ground = { 'v_res_tt_pharm2', 'v_ret_247_pharmbetta' }, fall = 'plastic' },

	-- ------------------------------------------------------------------
	-- Geldtaschen (Regeln: data/moneybags.lua)
	-- ------------------------------------------------------------------
	moneybag = { label = 'Kleiner Geldsack', weight = 200, stack = false, description = 'Für 10.000 $ bis 99.999 $ Bargeld.', ground = { 'prop_money_bag_01', 'ch_prop_ch_moneybag_01a' }, fall = 'bag' },
	dufflebag_small = { label = 'Kleine Duffletasche', weight = 900, stack = false, description = 'Für 100.000 $ bis 999.999 $ Bargeld. Hat Platz für mehr.', ground = { 'prop_cs_heist_bag_02', 'prop_cs_duffel_01' }, fall = 'bag' },
	dufflebag_big = { label = 'Große Duffletasche', weight = 1800, stack = false, description = 'Für ab 1.000.000 $ Bargeld. Hat viel Platz.', ground = { 'bkr_prop_duffel_bag_01a', 'ch_prop_ch_duffelbag_01x', 'prop_cs_heist_bag_01' }, fall = 'bag' },
	cashcase = { label = 'Geldkoffer', weight = 2500, stack = false, description = 'Nur für Bargeld.', ground = 'prop_cash_case_01', fall = 'box' },
}
