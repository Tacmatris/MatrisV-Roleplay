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
	cornflakes = essen('Cornflakes', 375, 180000, { 'v_ret_247_cereal1', 'v_res_fa_cereal01' }, 'box', { description = 'Knusprig, auch ohne Milch.' }),
	instantnudeln = essen('Instant-Nudeln', 90, 160000, { 'v_ret_247_noodle1', 'prop_ff_noodle_01' }, 'food', { prop = 'pommes', description = 'Deckel auf, Wasser drauf, fertig.' }),
	tomatensuppe = essen('Dose Tomatensuppe', 400, 190000, { 'v_ret_247_tomsoup1', 'v_res_fa_tintomsoup' }, 'can', { thirst = 40000 }),
	gemuesesuppe = essen('Dose Gemüsesuppe', 400, 190000, 'v_ret_247_vegsoup1', 'can', { thirst = 40000 }),
	tomatendose = essen('Gehackte Tomaten', 400, 90000, 'v_ret_247_choptom', 'can', { thirst = 30000 }),
	maisdose = essen('Dosenmais', 300, 110000, 'v_ret_247_swtcorn2', 'can'),
	thunfischdose = essen('Thunfisch in der Dose', 160, 150000, 'v_ret_247_tuna', 'can'),
	eier_pack = essen('Eier (Packung)', 600, 120000, 'v_ret_247_eggs', 'food', { description = 'Vorsicht, zerbrechlich.' }),
	obstmix = essen('Obstmix', 300, 130000, { 'v_ret_247_fruit', 'prop_fruit_basket' }, 'fruit', { thirst = 60000 }),
	gummibaerchen = essen('Gummibärchen', 200, 60000, { 'v_ret_247_sweetcount', 'v_ret_ml_sweet1' }, 'bag'),
	ego_riegel = essen('EgoChaser Riegel', 50, 70000, 'prop_choc_ego', 'small', { prop = snack('prop_choc_ego') }),
	meteorite_riegel = essen('Meteorite Riegel', 50, 70000, 'prop_choc_meto', 'small', { prop = snack('prop_choc_meto') }),
	kaugummi = essen('Kaugummi', 15, 5000, { 'v_ret_ml_sweet7', 'prop_candy_pqs' }, 'small'),
	kekse = essen('Kekse', 200, 90000, { 'v_ret_ml_sweet4', 'v_res_fa_bread03' }, 'food'),
	erdnuesse = essen('Geröstete Erdnüsse', 150, 90000, { 'v_ret_ml_sweet9', 'prop_choc_pq' }, 'bag', { description = 'Macht durstig.', thirst = -20000 }),
	muesliriegel = essen('Müsliriegel', 40, 80000, { 'v_ret_ml_sweet2', 'prop_choc_pq' }, 'small', { prop = snack('prop_choc_pq') }),
	dosenravioli = essen('Dose Ravioli', 450, 230000, { 'v_ret_247_choptom', 'v_ret_247_tomsoup1' }, 'can'),

	-- ------------------------------------------------------------------
	-- Trinken
	-- ------------------------------------------------------------------
	mineralwasser = trinken('Mineralwasser 0,5 l', 530, 330000, { 'prop_ld_flow_bottle', 'prop_water_bottle' }, 'plastic', { prop = flasche('prop_ld_flow_bottle') }),
	limo_flasche = trinken('Zitronenlimo', 530, 240000, { 'v_ret_247_popbot4', 'prop_ld_flow_bottle' }, 'plastic', { prop = flasche('prop_ld_flow_bottle') }),
	apfelsaft = trinken('Apfelsaft', 1050, 280000, { 'prop_cs_milk_01', 'v_res_tt_milk' }, 'box', { prop = 'milk' }),
	kakao = trinken('Kakao', 520, 220000, { 'prop_cs_milk_01', 'v_res_tt_milk' }, 'box', { prop = 'milk' }),
	am_beer = trinken('A.M. Beer', 650, 120000, { 'prop_beer_am', 'v_ret_ml_beeram' }, 'glass', { prop = 'beer' }),
	jakeys_beer = trinken("Jakey's", 650, 120000, { 'prop_beer_jakey', 'v_ret_ml_beerjak1' }, 'glass', { prop = 'beer' }),
	logger_beer = trinken('Logger Beer', 650, 120000, { 'prop_beer_logger', 'v_ret_ml_beerlog1' }, 'glass', { prop = 'beer' }),
	pisswasser = trinken('Pißwasser', 650, 120000, { 'prop_beer_pissh', 'v_ret_ml_beerpis1' }, 'glass', { prop = 'beer' }),
	pride_beer = trinken('Pride Brew', 650, 120000, { 'prop_beer_pride', 'v_ret_ml_beerpride' }, 'glass', { prop = 'beer' }),

	-- Gibt es schon, war aber nicht essbar
	ketchup = essen('Ketchup', 50, 15000, nil, nil),
	senf = essen('Senf', 50, 15000, nil, nil),
	toastbrot = essen('Toastbrot', 50, 90000, nil, nil, { prop = 'waffel' }),

	-- ------------------------------------------------------------------
	-- Haushalt & Drogerie (nicht essbar)
	-- ------------------------------------------------------------------
	waschmittel = { label = 'Waschmittel', weight = 1200, ground = { 'v_ret_247_soappowder2', 'prop_detergent_01a' }, fall = 'box' },
	shampoo = { label = 'Shampoo', weight = 300, ground = { 'v_ret_247_pharmstuff', 'v_serv_bs_shampoo' }, fall = 'plastic' },
	deo = { label = 'Deo', weight = 150, ground = 'v_ret_247_pharmdeo', fall = 'can' },
	pflaster = { label = 'Pflaster', weight = 30, ground = 'v_ret_247_pharmbox', fall = 'small' },
	mundspuelung = { label = 'Mundspülung', weight = 550, ground = 'v_ret_247_pharmbetta', fall = 'plastic' },

	-- ------------------------------------------------------------------
	-- Geldtaschen (Regeln: data/moneybags.lua)
	-- ------------------------------------------------------------------
	moneybag = { label = 'Kleiner Geldsack', weight = 200, stack = false, description = 'Für 10.000 $ bis 99.999 $ Bargeld.', ground = { 'prop_money_bag_01', 'ch_prop_ch_moneybag_01a' }, fall = 'bag' },
	dufflebag_small = { label = 'Kleine Duffletasche', weight = 900, stack = false, description = 'Für 100.000 $ bis 999.999 $ Bargeld. Hat Platz für mehr.', ground = { 'prop_cs_heist_bag_02', 'prop_cs_duffel_01' }, fall = 'bag' },
	dufflebag_big = { label = 'Große Duffletasche', weight = 1800, stack = false, description = 'Für ab 1.000.000 $ Bargeld. Hat viel Platz.', ground = { 'bkr_prop_duffel_bag_01a', 'ch_prop_ch_duffelbag_01x', 'prop_cs_heist_bag_01' }, fall = 'bag' },
	cashcase = { label = 'Geldkoffer', weight = 2500, stack = false, description = 'Nur für Bargeld.', ground = 'prop_cash_case_01', fall = 'box' },
}
