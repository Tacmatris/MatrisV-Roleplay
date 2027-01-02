-- ============================================================================
--  Laeden: Die Ware steht im Regal, man nimmt sie in die Hand und bezahlt an der Kasse
--
--  Woher kommt die Ware?
--    1. Props, die im Laden stehen (Liste "props"). Mit ox_target nimmt man sie einzeln herunter, es fehlt dann nur dieses Teil.
--    2. Ware, die ein Admin mit /ladeneditor in die Regale stellt. Funktioniert in jedem Laden und jedem MLO.
--    3. Regale und Kuehlschraenke, bei denen die Ware fest im Modell steckt (Liste "shelves"):
--       Dort sucht man sich das Produkt aus einer Liste aus, das Prop kommt in die Hand.
--       GTA kann aus so einem Modell nichts einzeln entfernen, das Regal bleibt also voll.
--    4. Leere Kuehlschraenke (Liste "racks"): Das Script stellt echte Ware in die Faecher, jedes Teil laesst sich einzeln nehmen.
--    5. Waffenvitrine: siehe "showcase"
-- ============================================================================
return {
	-- Hoechstens so viele Teile
	maxHand = 1,
	maxBasket = 20,

	-- Davon darf man auch ohne Korb mehrere nehmen
	handLimit = {
		scratchcard = 10,
	},

	-- In Laeden ohne Korb (Waffenladen) darf man so viele Teile auf einmal zur Kasse tragen
	handsWithoutBasket = 6,

	-- Einkaufskorb
	basket = {
		-- Wer einen Korb nimmt, benutzt automatisch diesen Befehl: der erste, den es auf dem Server gibt.
		-- 'e basket' ist das Korb-Emote aus rpemotes-reborn. commands = {} schaltet das aus.
		commands = { 'basket', 'e basket' },
		-- Und das beendet es, wenn der Korb wieder weg ist
		stopCommands = { 'emotecancel', 'e c' },

		-- Ohne Emote haelt das Script den Korb selbst. Genommen wird das erste Model, das der Client kennt.
		-- grip = Lage an der rechten Hand, anim = Armhaltung, space = Innenraum in Metern (nachgemessen am Model):
		--   floor/rim = Boden und Rand, top = so hoch darf Ware reichen, lower/upper = halbe Breite und Tiefe am Boden und am Rand,
		--   handle = Henkel (ab dieser Hoehe, halbe Breite, freier Platz bis zur Mitte)
		-- Fehlt space, rechnet das Script vorsichtig mit der Groesse des Models.
		models = {
			{
				model = 'bzzz_prop_shop_basket_a',
				grip = { pos = vec3(0.34, -0.25, -0.24), rot = vec3(-146.0, 115.0, 19.0) },
				anim = { dict = 'missfbi4prepp1', clip = 'idle' },
				space = { floor = 0.010, rim = 0.226, top = 0.395, lower = { 0.177, 0.124 }, upper = { 0.218, 0.158 }, handle = { 0.30, 0.028, 0.137 } },
			},
			{ model = 'v_res_tt_basket' },
			{ model = 'prop_washing_basket_01' },
			{ model = 'v_res_fa_basket' },
		},
		-- so viele Produkte sieht man hoechstens im Korb liegen. Was nicht hineinpasst, steht nur auf dem Zettel.
		visible = 20,
	},

	-- Viele Regal-Props sind in GTA eine ganze Reihe aus einem Stueck
	goods = {
		-- Bis zu dieser Groesse (Meter) gilt ein Prop als einzelnes Produkt und darf verschwinden.
		-- Alles Groessere bleibt immer stehen, es verschwindet nie ein ganzes Regal.
		maxSingle = 0.45,
		-- Reihen gleicher Produkte durch einzelne Props ersetzen: Dann fehlt genau das Teil, das man nimmt.
		-- false = Reihen bleiben, wie sie sind, das Produkt kommt trotzdem in die Hand
		splitRows = true,
		maxPerRow = 40,
		-- hoechstens so viele Einzelprops in einem Laden
		maxProps = 500,
	},

	-- Kuehlschraenke und Regale mit leeren Faechern: Das Script stellt die Ware aus der Liste hinein.
	-- Die Hoehe der Faecher sucht es selbst. Passt sie nicht, stell sie im Spiel ein: /ladeneditor, "Faecher einstellen".
	racks = {
		v_ret_ml_fridge = { list = 'getraenke' },
	},

	rack = {
		-- So viele Teile stehen hintereinander
		depth = 2,
		-- hoechstens so viele Teile in einem Kuehlschrank
		maxItems = 120,
	},

	-- Waffenvitrine im Waffenladen: Die Waffen liegen darin, man kann sie ansehen und in 3D drehen.
	-- Den Platz sucht das Script selbst (Tresen vor der Kasse). Passt er nicht: /ladeneditor, "Waffenvitrine einrichten".
	showcase = {
		list = 'waffen',
		-- liegt zusaetzlich in der Vitrine und laesst sich an passende Waffen bauen
		light = 'at_flashlight',
		-- So tief unter der Glasplatte liegen die Waffen, und so viel Platz ist dazwischen (Meter)
		below = 0.13,
		gap = 0.06,
		-- Laengere Waffen passen nicht hinein, die gibt es nur in der 3D-Ansicht
		maxLength = 0.6,
		-- hoechstens so viele Waffen liegen darin, den Rest gibt es in der 3D-Ansicht
		maxItems = 10,
		-- So weit weg darf eine ausgestellte Waffe sein (Meter), zum Beispiel an der Wand hinter der Theke
		reach = 4.0,
	},

	-- Namen fuer Lizenzen. Alle anderen zeigt das Script so, wie sie in der Tabelle "licenses" heissen.
	licenses = {
		weapon = 'Waffenschein',
	},

	-- Genommene Ware steht nach so vielen Minuten wieder im Regal
	restockMinutes = 10,

	-- Reichweite zum Greifen
	reach = 2.2,

	-- Diebstahl: Wer mit unbezahlter Ware den Laden verlaesst
	theft = {
		jobs = { 'police', 'lssd', 'usms' },
		grace = 2000,       -- ms draussen, bevor der Alarm losgeht
		blipSeconds = 90,
		-- Darf der Dieb die Ware behalten?
		keepItems = true,
	},

	payment = {
		-- Zum Zahlen mit Karte braucht man dieses Item. false = geht auch ohne
		cardItem = 'debitcard',
		account = 'bank',
		cashItem = 'money',
	},

	-- Kartenleser fuer die Kameraansicht: das erste Model, das der Client kennt.
	-- GTA selbst hat kein Kartenterminal. 'bzzz_prop_payment_terminal' ist ein kostenloses Prop von BzZz, wird es gestreamt, nimmt das Script es.
	-- Es liegt auf der Theke neben der Kasse und schaut schraeg zum Spieler.
	-- lies = true: Beim Model zeigen die Tasten schon nach oben (Handgeraet), sonst ist es ein Wandgeraet und wird hingelegt.
	-- turn dreht es auf der Theke, falls es verkehrt herum liegt (Grad, zum Beispiel 180.0)
	terminal = {
		{ model = 'bzzz_prop_payment_terminal', lies = true, turn = 0.0 },
		{ model = 'ch_prop_casino_keypad_01' },
		{ model = 'prop_ld_keypad_01' },
	},
	-- So weit ist das Lesegeraet zum Spieler geneigt (Grad, 0 = ganz flach)
	terminalLean = 25.0,
	card = 'prop_cs_credit_card',

	-- Kassen: Hier zahlt man und bekommt den Korb
	registers = { 'prop_till_01', 'prop_till_02', 'prop_till_03', 'p_till_01_s', 'prop_till_01_dam', 'v_ret_gc_cashreg' },

	-- Koerbe, die schon in der Welt stehen und die man nehmen kann
	basketStands = {},

	-- ------------------------------------------------------------------------
	--  Preise in $. Nur was hier steht, gibt es in den Laeden zu kaufen.
	--  license = Lizenz, die man dafuer braucht
	-- ------------------------------------------------------------------------
	products = {
		-- Essen
		bread = 4, toastbrot = 2, fladenbrot = 4, sandwich = 5, chips = 5, donut = 3, chocolate = 2, cornflakes = 5, instantnudeln = 2,
		tomatensuppe = 3, gemuesesuppe = 3, tomatendose = 2, maisdose = 2, thunfischdose = 4, dosenravioli = 4, eier_pack = 4, obstmix = 5,
		gummibaerchen = 3, ego_riegel = 2, meteorite_riegel = 2, ps_qs = 2, kaugummi = 1, kekse = 3, erdnuesse = 3, muesliriegel = 2,
		ketchup = 3, senf = 3, weizenmehl = 2, reis = 4, gurken = 5, salatherz = 5, raps = 8, vanille = 12,
		ham = 15, salami = 6, wurst = 10, packaged_beef = 22, packaged_chicken = 8,

		-- Obst & Gemuese
		apple = 2, banana = 4, erdbeere = 1, zwiebel = 2, potato = 4, ei = 3, hefe = 2, traubensaft = 6,
		apfel = 2, ananas = 3, pfirsich = 3, avocado = 3, banane = 2, melone = 3, mango = 3, kirschen = 2, lime = 1,

		-- Obst aus dem Laden
		apple2 = 2, banana2 = 2, orange2 = 2, pineapple2 = 4, peach2 = 2, avocado2 = 3, melon2 = 5, mango2 = 3,
		cherry2 = 3, strawberry2 = 3, lime2 = 1, lemon2 = 1, pear2 = 2, grape2 = 3, kiwi2 = 1,

		-- Trinken
		water = 1, mineralwasser = 1, cola = 2, drpepper = 2, xrade1 = 2, xrade2 = 2, xrade3 = 2, reddoge = 2, milk = 2, icetea = 3,
		limo_flasche = 2, spryte = 2, orangotang = 2, ejunk = 3, apfelsaft = 3, kakao = 2, protein_shake = 5, coffee_cup = 1,

		-- Alkohol
		beer = 2, am_beer = 3, jakeys_beer = 3, logger_beer = 3, pisswasser = 2, pride_beer = 3, patriot_beer = 3, dusche_beer = 3, blarny_beer = 3, radler = 2,
		whisky = 25, vodka = 30, tequila = 35, wine_chardonnay = 50, wine_merlot = 45,

		-- Haushalt
		waschmittel = 6, shampoo = 4, deo = 3, pflaster = 3, mundspuelung = 4,

		-- Theke
		scratchcard = 50, lighter = 2, cigarette_redwood_pack = 13, cigarette_debonair_pack = 12, cigar_estancia_pack = 12,
		vape_1_blue = 16, vape_2_blue = 16, vape_2_yellow = 16,
		moneybag = 25, dufflebag_small = 120, dufflebag_big = 250, cashcase = 400,

		-- Waffenladen (Magazine kommen automatisch aus data/magazines.lua dazu)
		['ammo-9'] = 5, ['ammo-45'] = 5, ['ammo-38'] = 5, ['ammo-44'] = 6, ['ammo-50'] = 8, ['ammo-shotgun'] = 6, ['ammo-flare'] = 5, ['ammo-firework'] = 5,
		at_flashlight = 200,
		WEAPON_FIREWORK = { price = 9000, license = 'weapon', metadata = { registered = true } },
		WEAPON_PISTOL = { price = 4500, license = 'weapon', metadata = { registered = true } },
		WEAPON_SNSPISTOL = { price = 1200, license = 'weapon', metadata = { registered = true } },
		WEAPON_COMBATPISTOL = { price = 5500, license = 'weapon', metadata = { registered = true } },
		WEAPON_FLAREGUN = { price = 900, license = 'weapon', metadata = { registered = true } },
	},

	-- Kartons: So viele Stueck stecken in einer Packung, wenn man sie aus dem Regal nimmt
	packs = {
		['ammo-9'] = 20, ['ammo-45'] = 20, ['ammo-38'] = 20, ['ammo-44'] = 20, ['ammo-50'] = 10, ['ammo-shotgun'] = 10,
	},

	-- ------------------------------------------------------------------------
	--  Weitere Suchwoerter fuer Ware (/ladeneditor, /shopscreator). Der Name des Items wird immer gefunden.
	-- ------------------------------------------------------------------------
	searchWords = {
		water = 'Wasser Wasserflasche',
		milk = 'Milch',
		chocolate = 'Schokolade',
		apple = 'Apfel',
		banana = 'Banane',
		lighter = 'Feuerzeug',
		at_flashlight = 'Taschenlampe Lampe',
		coffee_cup = 'Kaffeebecher',
		cola = 'Dose',
		drpepper = 'Dr Pepper Limo Dose',
		spryte = 'Sprite Limo Dose',
		reddoge = 'Red Bull Energydrink Dose',
		ejunk = 'Energydrink Dose',
		orangotang = 'Orangenlimo Dose',
		xrade1 = 'Powerade Getränk blau',
		xrade2 = 'Powerade Getränk grün',
		xrade3 = 'Powerade Getränk rosa',
		protein_shake = 'Eiweiß Getränk',
		am_beer = 'Bier',
		beer = 'Bier',
		blarny_beer = 'Bier',
		dusche_beer = 'Bier',
		jakeys_beer = 'Bier',
		logger_beer = 'Bier',
		patriot_beer = 'Bier',
		pisswasser = 'Bier',
		pride_beer = 'Bier',
		radler = 'Bier',
		vodka = 'Wodka Schnaps',
		tequila = 'Schnaps',
		whisky = 'Whiskey Schnaps',
		wine_chardonnay = 'Wein Weißwein',
		wine_merlot = 'Wein Rotwein',
		cigar_estancia_pack = 'Zigarren',
		cigarette_debonair_pack = 'Zigaretten Kippen',
		cigarette_redwood_pack = 'Zigaretten Kippen',
		vape_1_blue = 'E-Zigarette blau',
		vape_2_blue = 'E-Zigarette blau',
		vape_2_yellow = 'E-Zigarette gelb',
		scratchcard = 'Los Lotto',
		packaged_beef = 'Rindfleisch Fleisch',
		packaged_chicken = 'Hähnchen Fleisch',
		ham = 'Fleisch',
		ego_riegel = 'Schokoriegel',
		meteorite_riegel = 'Schokoriegel',
		ps_qs = 'Schokoriegel Süßigkeiten',
		bread = 'Brotlaib',
		raps = 'Rapsöl',
		tomatendose = 'Dosentomaten',
		moneybag = 'Geldtasche',
		dufflebag_small = 'Geldtasche',
		dufflebag_big = 'Geldtasche',
		cashcase = 'Geldtasche',
		WEAPON_PISTOL = 'Pistole Beretta',
		WEAPON_COMBATPISTOL = 'Pistole',
		WEAPON_SNSPISTOL = 'Pistole',
		WEAPON_FLAREGUN = 'Signalpistole Leuchtpistole',
		WEAPON_FIREWORK = 'Feuerwerk Werfer',
		['ammo-9'] = 'Munition Patronen',
		['ammo-38'] = 'Munition Patronen',
		['ammo-44'] = 'Munition Patronen',
		['ammo-45'] = 'Munition Patronen',
		['ammo-50'] = 'Munition Patronen',
		['ammo-shotgun'] = 'Munition Schrot Patronen',
		['ammo-firework'] = 'Munition Feuerwerk',
		['ammo-flare'] = 'Munition Leuchtpatrone',
	},

	-- ------------------------------------------------------------------------
	--  Props in der Welt -> Item
	-- ------------------------------------------------------------------------
	props = {
		-- 24/7
		v_ret_247_bread1 = 'toastbrot',
		v_ret_247_cereal1 = 'cornflakes',
		v_ret_247_choptom = 'tomatendose',
		v_ret_247_cigs = 'cigarette_redwood_pack',
		v_ret_247_donuts = 'donut',
		v_ret_247_eggs = 'eier_pack',
		v_ret_247_flour = 'weizenmehl',
		v_ret_247_fruit = 'obstmix',
		v_ret_247_ketchup1 = 'ketchup',
		v_ret_247_ketchup2 = 'ketchup',
		v_ret_247_lottery = 'scratchcard',
		v_ret_247_mustard = 'senf',
		v_ret_247_noodle1 = 'instantnudeln',
		v_ret_247_noodle2 = 'instantnudeln',
		v_ret_247_noodle3 = 'instantnudeln',
		v_ret_fh_noodle = 'instantnudeln',
		v_ret_247_pharmbetta = 'mundspuelung',
		v_ret_247_pharmbox = 'pflaster',
		v_ret_247_pharmdeo = 'deo',
		v_ret_247_pharmstuff = 'shampoo',
		v_ret_247_popbot4 = 'limo_flasche',
		v_ret_247_popcan2 = 'orangotang',
		v_ret_247_soappowder2 = 'waschmittel',
		v_ret_247_sweetcount = 'gummibaerchen',
		v_ret_247_swtcorn2 = 'maisdose',
		v_ret_247_tomsoup1 = 'tomatensuppe',
		v_ret_247_tuna = 'thunfischdose',
		v_ret_247_vegsoup1 = 'gemuesesuppe',

		-- LTD, Rob's Liquor, Liquor Ace
		v_ret_ml_6bottles = 'pisswasser',
		v_ret_ml_beeram = 'am_beer',
		v_ret_ml_beerbar = 'beer',
		v_ret_ml_beerben1 = 'beer',
		v_ret_ml_beerben2 = 'beer',
		v_ret_ml_beerbla1 = 'blarny_beer',
		v_ret_ml_beerbla2 = 'blarny_beer',
		v_ret_ml_beerdus = 'dusche_beer',
		v_ret_ml_beerjak1 = 'jakeys_beer',
		v_ret_ml_beerjak2 = 'jakeys_beer',
		v_ret_ml_beerlog1 = 'logger_beer',
		v_ret_ml_beerlog2 = 'logger_beer',
		v_ret_ml_beerpat1 = 'patriot_beer',
		v_ret_ml_beerpat2 = 'patriot_beer',
		v_ret_ml_beerpis1 = 'pisswasser',
		v_ret_ml_beerpis2 = 'pisswasser',
		v_ret_ml_beerpride = 'pride_beer',
		v_ret_ml_chips1 = 'chips',
		v_ret_ml_chips2 = 'chips',
		v_ret_ml_chips3 = 'chips',
		v_ret_ml_chips4 = 'chips',
		v_ret_ml_cigs = 'cigarette_redwood_pack',
		v_ret_ml_cigs2 = 'cigarette_debonair_pack',
		v_ret_ml_cigs3 = 'cigarette_redwood_pack',
		v_ret_ml_cigs4 = 'cigarette_debonair_pack',
		v_ret_ml_cigs5 = 'cigarette_redwood_pack',
		v_ret_ml_cigs6 = 'cigar_estancia_pack',
		v_ret_ml_sweet1 = 'gummibaerchen',
		v_ret_ml_sweet2 = 'muesliriegel',
		v_ret_ml_sweet3 = 'meteorite_riegel',
		v_ret_ml_sweet4 = 'kekse',
		v_ret_ml_sweet5 = 'ps_qs',
		v_ret_ml_sweet6 = 'chocolate',
		v_ret_ml_sweet7 = 'kaugummi',
		v_ret_ml_sweet8 = 'meteorite_riegel',
		v_ret_ml_sweet9 = 'erdnuesse',
		v_ret_ml_sweetego = 'ego_riegel',

		-- Waffenladen
		v_ret_gc_ammo1 = 'ammo-9',
		v_ret_gc_ammo2 = 'ammo-45',
		v_ret_gc_ammo3 = 'ammo-38',
		v_ret_gc_ammo4 = 'ammo-44',
		v_ret_gc_ammo5 = 'ammo-shotgun',
		v_ret_gc_ammo8 = 'ammo-50',
		v_ret_gc_mags = 'mag_glock',
	},

	-- ------------------------------------------------------------------------
	--  Regale, bei denen die Ware fest im Modell steckt -> Liste (siehe "lists")
	-- ------------------------------------------------------------------------
	shelves = {
		v_ret_ml_fridge02 = 'limonaden',
		v_ret_ml_fridge02_dr = 'limonaden',
		-- 'sortiment' = Jedes dieser Regale verkauft etwas anderes, und jeder Laden hat eine eigene Auswahl (siehe "types")
		v_ret_247shelves01 = 'sortiment',
		v_ret_247shelves02 = 'sortiment',
		v_ret_247shelves03 = 'sortiment',
		v_ret_247shelves04 = 'sortiment',
		v_ret_247shelves05 = 'sortiment',
		v_ret_ml_liqshelfa = 'whisky',
		v_ret_ml_liqshelfb = 'klare',
		v_ret_ml_liqshelfc = 'wein',
		v_ret_ml_liqshelfd = 'bier',
		v_ret_ml_liqshelfe = 'bier2',
		v_ret_gc_ammostack = 'munition',
		prop_fruit_stand_01 = 'obst',
		prop_fruit_stand_02 = 'exotisch',
		prop_fruit_stand_03 = 'gemuese',
		prop_fruitstand_01 = 'obst',
		prop_fruitstand_b = 'exotisch',
	},

	lists = {
		-- Kuehlschraenke
		getraenke = { label = 'Getränke', items = { 'water', 'cola', 'drpepper', 'xrade1', 'xrade2', 'xrade3', 'milk', 'spryte', 'reddoge' } },
		limonaden = { label = 'Limo & Saft', items = { 'mineralwasser', 'limo_flasche', 'orangotang', 'ejunk', 'icetea', 'apfelsaft', 'traubensaft', 'kakao', 'protein_shake' } },

		-- Sortimente fuer die Regale. Jedes Item steht nur in einem davon.
		backwaren = { label = 'Brot & Gebäck', items = { 'toastbrot', 'bread', 'fladenbrot', 'donut', 'sandwich' } },
		fruehstueck = { label = 'Frühstück', items = { 'cornflakes', 'muesliriegel', 'eier_pack', 'obstmix', 'coffee_cup' } },
		konserven = { label = 'Konserven', items = { 'tomatensuppe', 'gemuesesuppe', 'tomatendose', 'maisdose', 'thunfischdose' } },
		fertig = { label = 'Schnelle Küche', items = { 'instantnudeln', 'dosenravioli', 'reis' } },
		snacks = { label = 'Knabberzeug', items = { 'chips', 'erdnuesse', 'kekse' } },
		suesses = { label = 'Süßigkeiten', items = { 'gummibaerchen', 'chocolate', 'ego_riegel', 'meteorite_riegel', 'ps_qs', 'kaugummi' } },
		kochen = { label = 'Kochen & Backen', items = { 'weizenmehl', 'hefe', 'vanille', 'raps', 'ketchup', 'senf', 'gurken' } },
		kuehltheke = { label = 'Wurst & Fleisch', items = { 'ham', 'salami', 'wurst', 'packaged_beef', 'packaged_chicken' } },
		drogerie = { label = 'Drogerie', items = { 'shampoo', 'deo', 'pflaster', 'mundspuelung', 'waschmittel' } },
		obst = { label = 'Obst', items = { 'apple2', 'banana2', 'orange2', 'pear2', 'peach2', 'cherry2', 'strawberry2', 'grape2' } },
		exotisch = { label = 'Exotische Früchte', items = { 'pineapple2', 'mango2', 'avocado2', 'melon2', 'kiwi2', 'lemon2', 'lime2' } },
		gemuese = { label = 'Gemüse', items = { 'zwiebel', 'potato', 'salatherz', 'ei' } },
		kuechenobst = { label = 'Obst lose', items = { 'apple', 'banana', 'erdbeere', 'apfel', 'ananas', 'pfirsich', 'avocado', 'banane', 'melone', 'mango', 'kirschen', 'lime' } },

		hofladen = { label = 'Hofladen', items = { 'traubensaft', 'hefe', 'gurken', 'raps', 'reis', 'vanille' } },

		-- Alkohol
		whisky = { label = 'Whisky', items = { 'whisky' } },
		klare = { label = 'Wodka & Tequila', items = { 'vodka', 'tequila' } },
		wein = { label = 'Wein', items = { 'wine_chardonnay', 'wine_merlot' } },
		bier = { label = 'Bier', items = { 'beer', 'radler', 'am_beer', 'pisswasser', 'logger_beer' } },
		bier2 = { label = 'Bierspezialitäten', items = { 'jakeys_beer', 'pride_beer', 'patriot_beer', 'dusche_beer', 'blarny_beer' } },

		theke = { label = 'Theke', items = { 'scratchcard', 'cigarette_redwood_pack', 'cigarette_debonair_pack', 'cigar_estancia_pack', 'vape_1_blue', 'vape_2_blue', 'vape_2_yellow', 'lighter', 'moneybag', 'dufflebag_small', 'dufflebag_big', 'cashcase' } },

		munition = { label = 'Munition', items = { 'ammo-9', 'ammo-45', 'ammo-38', 'ammo-44', 'ammo-50', 'ammo-shotgun', 'ammo-flare', 'ammo-firework' } },
		waffen = { label = 'Waffen', items = { 'WEAPON_PISTOL', 'WEAPON_COMBATPISTOL', 'WEAPON_SNSPISTOL', 'WEAPON_FLAREGUN', 'WEAPON_FIREWORK' } },
		zubehoer = { label = 'Zubehör', items = { 'at_flashlight' } },
	},

	-- ------------------------------------------------------------------------
	--  Ladentypen: counter = was es an der Kasse auf Nachfrage gibt,
	--  fallback = Listen an der Kasse, falls in dem Laden gar keine Ware gefunden wird (fremdes MLO)
	--  basket = false: In diesen Laeden gibt es keinen Einkaufskorb
	--  sortiment = Auswahl fuer die Regale. Jeder Laden fuehrt davon "different" Stueck, welche, haengt vom Laden ab.
	--  Willst du es fuer einen Laden selbst bestimmen, schreib unten beim Laden zum Beispiel: sortiment = { 'obst', 'snacks' }
	-- ------------------------------------------------------------------------
	types = {
		markt = {
			label = 'Supermarkt', counter = { 'theke' }, fallback = { 'getraenke', 'limonaden' }, different = 7,
			sortiment = { 'backwaren', 'fruehstueck', 'konserven', 'fertig', 'snacks', 'suesses', 'kochen', 'kuehltheke', 'drogerie', 'obst', 'exotisch', 'gemuese' },
			blip = { id = 59, colour = 69, scale = 0.6 },
		},
		liquor = {
			label = "Liquor Store", counter = { 'theke' }, fallback = { 'getraenke', 'limonaden', 'whisky', 'klare', 'wein', 'bier', 'bier2' }, different = 3,
			sortiment = { 'snacks', 'suesses', 'fertig', 'backwaren', 'drogerie', 'obst' },
			blip = { id = 59, colour = 69, scale = 0.6 },
		},
		walmart = {
			label = 'Walmart', counter = { 'theke' }, fallback = { 'getraenke', 'limonaden', 'whisky', 'klare', 'wein', 'bier', 'bier2' }, different = 99,
			sortiment = { 'backwaren', 'fruehstueck', 'konserven', 'fertig', 'snacks', 'suesses', 'kochen', 'kuehltheke', 'drogerie', 'obst', 'exotisch', 'gemuese', 'kuechenobst' },
			blip = { id = 59, colour = 69, scale = 0.7 },
		},
		-- Nur das, was du mit /shopscreator (oder unten mit goods) eintraegst
		eigen = { label = 'Eigener Laden', counter = {}, fallback = {}, only = true, blip = { id = 52, colour = 69, scale = 0.6 } },
		obst = { label = 'Obststand', counter = { 'obst', 'exotisch', 'gemuese', 'kuechenobst', 'hofladen' }, fallback = {}, blip = { id = 478, colour = 69, scale = 0.4 } },
		waffen = { label = 'Ammunation', basket = false, counter = { 'waffen', 'zubehoer', 'munition', 'magazine' }, fallback = {}, blip = { id = 110, colour = 69, scale = 0.8 } },
	},

	-- ------------------------------------------------------------------------
	--  Spielerlaeden (Script "playershops"): So viel darf ein Besitzer selbst hinstellen
	-- ------------------------------------------------------------------------
	playerStores = {
		maxGoods = 300,
		maxProps = 80,
	},

	-- ------------------------------------------------------------------------
	--  Laeden. coords = Kasse (Ersatz, falls dort kein Kassen-Prop steht), radius = Groesse des Ladens in Metern.
	--  Weitere Laeden gehen auch im Spiel mit /shopscreator. Was du dort aenderst, gilt vor dem, was hier steht.
	--  Moeglich sind auch: label = 'Name', license = 'weapon' (ganzer Laden nur mit Lizenz), blip = false,
	--  goods = { { item = 'phone', price = 500 }, { item = 'WEAPON_KNIFE', price = 80, license = 'weapon', group = 'Messer' } }
	-- ------------------------------------------------------------------------
	stores = {
		{ id = 'strawberry', type = 'markt', coords = vec3(25.7470, -1345.5969, 29.4970), radius = 18.0 },
		{ id = 'grove', type = 'markt', coords = vec3(-47.1594, -1756.4236, 29.4210), radius = 18.0 },
		{ id = 'murrieta', type = 'liquor', coords = vec3(1135.8381, -983.8411, 46.4158), radius = 18.0 },
		{ id = 'vinewood', type = 'markt', coords = vec3(374.2095, 327.7439, 103.5664), radius = 18.0 },
		{ id = 'delperro', type = 'liquor', coords = vec3(-1487.5549, -379.1033, 40.0336), radius = 18.0 },
		{ id = 'littleseoul', type = 'markt', coords = vec3(-707.4091, -913.0303, 19.2156), radius = 18.0 },
		{ id = 'richman', type = 'markt', coords = vec3(-1821.5764, 793.8839, 138.1162), radius = 18.0 },
		{ id = 'banham', type = 'markt', coords = vec3(-3041.0093, 585.2189, 7.9089), radius = 18.0 },
		{ id = 'chumash', type = 'markt', coords = vec3(-3243.9043, 1001.4077, 12.8307), radius = 18.0 },
		{ id = 'harmony', type = 'markt', coords = vec3(548.0792, 2669.1184, 42.1565), radius = 18.0 },
		{ id = 'sandy', type = 'markt', coords = vec3(1960.2458, 3742.2935, 32.3438), radius = 18.0 },
		{ id = 'grapeseed', type = 'markt', coords = vec3(1699.5308, 4923.4541, 42.0636), radius = 18.0 },
		{ id = 'senora', type = 'markt', coords = vec3(1729.9100, 6416.3018, 35.0372), radius = 18.0 },
		{ id = 'paleto', type = 'markt', coords = vec3(162.4227, 6641.6792, 31.6986), radius = 18.0 },
		{ id = 'tataviam', type = 'markt', coords = vec3(2555.5776, 382.1595, 108.6229), radius = 18.0 },
		{ id = 'banham_liquor', type = 'liquor', coords = vec3(-2968.2429, 390.9107, 15.0433), radius = 18.0 },
		{ id = 'route68_liquor', type = 'liquor', coords = vec3(1166.0199, 2708.9387, 38.1472), radius = 18.0 },
		{ id = 'liquorace', type = 'liquor', coords = vec3(1392.5616, 3604.6846, 34.9887), radius = 20.0 },
		{ id = 'insel1', type = 'markt', coords = vec3(-3945.0688, -3255.0662, 20.0057), radius = 18.0 },
		{ id = 'insel2', type = 'markt', coords = vec3(-2810.6768, -3675.8972, 11.6593), radius = 18.0 },
		{ id = 'chiliad', type = 'markt', coords = vec3(433.9714, 5411.9204, 672.2859), radius = 15.0 },
		{ id = 'lagozancudo', type = 'markt', coords = vec3(-2539.1475, 2310.2212, 33.2252), radius = 18.0 },
		{ id = 'davis', type = 'markt', coords = vec3(168.3259, -1548.4180, 29.2577), radius = 15.0 },
		{ id = 'chamberlain', type = 'markt', coords = vec3(-345.3512, -1478.6289, 30.7555), radius = 15.0 },
		{ id = 'downtown', type = 'markt', coords = vec3(646.3879, 262.1762, 103.3022), radius = 18.0 },
		{ id = 'route68', type = 'markt', coords = vec3(259.8341, 2595.2874, 46.3646), radius = 15.0 },
		{ id = 'chiliad2', type = 'markt', coords = vec3(142.5828, 5473.6924, 606.3065), radius = 12.0 },

		{ id = 'walmart_ls', type = 'walmart', coords = vec3(-574.1503, -611.4766, 34.6807), radius = 45.0 },
		{ id = 'walmart_paleto', type = 'walmart', coords = vec3(-3497.3560, -4106.0830, 851.0086), radius = 45.0 },

		{ id = 'obst1', type = 'obst', coords = vec3(-3023.4673, 370.6935, 14.7063), radius = 8.0 },
		{ id = 'obst2', type = 'obst', coords = vec3(-2507.8506, 3616.5879, 13.7628), radius = 8.0 },
		{ id = 'obst3', type = 'obst', coords = vec3(-1045.4863, 5326.8340, 44.6676), radius = 8.0 },
		{ id = 'obst4', type = 'obst', coords = vec3(1983.4025, 3708.3911, 32.1217), radius = 8.0 },
		{ id = 'obst5', type = 'obst', coords = vec3(1800.2415, 4590.4307, 37.6853), radius = 8.0 },
		{ id = 'obst6', type = 'obst', coords = vec3(1969.8778, 3262.0862, 45.5937), radius = 8.0 },

		{ id = 'ammunation_cypress', type = 'waffen', coords = vec3(810.25, -2157.60, 29.62), radius = 20.0 },
		{ id = 'ammunation_paleto', type = 'waffen', coords = vec3(-330.6523, 6084.0205, 31.4548), radius = 20.0 },
		{ id = 'ammunation_sandy', type = 'waffen', coords = vec3(1692.6837, 3759.5652, 34.7053), radius = 20.0 },
	},
}
