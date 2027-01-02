-- ============================================================================
--  Spielerlaeden
--
--  Der Admin richtet einen Laden mit /playershops ein (Platz, PC, Lieferplatz, Tueren, Startware) und gibt ihn zum Verkauf frei.
--  Ein Spieler kauft ihn am PC, bestellt dort Ware, raeumt sie ein und legt die Preise fest.
--  Regale, Korb, Kasse und Diebstahl laufen ueber ox_inventory. Welche Items es gibt und was sie normal kosten: ox_inventory/data/stores.lua
-- ============================================================================
return {
	command = 'playershops',
	-- Wer den Befehl benutzen darf: Gruppen ohne "group." davor
	adminGroups = { 'admin' },

	-- So viele Laeden darf ein Spieler besitzen
	maxShops = 1,
	maxStaff = 8,

	-- Beim Verkauf an den Staat gibt es diesen Teil des Kaufpreises zurueck (0.5 = die Haelfte)
	sellBack = 0.5,

	-- Gekauft wird vom Bankkonto
	account = 'bank',

	order = {
		-- Lieferzeit in Minuten, zufaellig dazwischen
		minutes = { 4, 7 },
		-- Einkaufspreis im Verhaeltnis zum normalen Ladenpreis (0.6 = 60 %)
		priceFactor = 0.6,
		maxCartons = 12,      -- Kartons pro Bestellung
		maxOpen = 2,          -- so viele Bestellungen duerfen gleichzeitig unterwegs sein
		-- So viele Teile stecken in einem Karton. Der erste Eintrag, dessen Preis reicht, gilt.
		cartonSizes = { { price = 500, size = 1 }, { price = 100, size = 4 }, { price = 0, size = 12 } },
		-- Ausnahmen: item = Teile pro Karton
		cartonSize = { scratchcard = 20 },
		-- Diese Abteilungen gibt es nur, wenn der Admin sie fuer den Laden freischaltet
		restricted = { 'waffen', 'munition', 'magazine', 'zubehoer' },
	},

	-- Lieferplatz: So stehen die Kartons
	delivery = {
		model = 'prop_cs_cardbox_01',
		columns = 4, rows = 3, levels = 2,
		-- zusaetzlicher Abstand zwischen den Kartons in Metern
		gap = 0.08,
	},

	-- Karton tragen: Lage an der rechten Hand
	carry = {
		dict = 'anim@heists@box_carry@', clip = 'idle',
		bone = 60309, pos = vec3(0.025, 0.08, 0.255), rot = vec3(-145.0, 290.0, 0.0),
		-- So lange dauert das Einraeumen ins Lager (ms)
		storeTime = 2500,
		refillTime = 6000,
	},

	stock = {
		-- So viele Teile passen insgesamt ins Lager
		max = 3000,
		-- Verkaufte Plaetze im Regal fuellen sich nach so vielen Minuten von selbst, wenn noch Ware im Lager ist.
		-- Schneller geht es, wenn jemand am Lager "Regale auffuellen" nimmt.
		refillMinutes = 10,
		-- Ware aus dem Lager wieder mitnehmen (keine Waffen)
		takeOut = true,
	},

	price = {
		-- So viel mehr als den normalen Ladenpreis darf ein Besitzer hoechstens verlangen
		maxFactor = 5,
		-- Ware ohne normalen Preis (eigene Ware): hoechstens so viel
		max = 50000,
		-- Davon geht ein Teil an den Staat (0.05 = 5 %)
		tax = 0.0,
	},

	-- Eigene Ware: Der Spieler bringt Items aus seinem Inventar ins Lager. Gegenstaende mit eigenen Daten (Waffen, Ausweise, Magazine) gehen nicht.
	ownGoods = {
		enabled = true,
		blacklist = { 'money', 'black_money', 'debitcard', 'identification', 'moneybag', 'dufflebag_small', 'dufflebag_big', 'cashcase' },
	},

	-- Darf der Besitzer auch Regale, Kassen und Deko hinstellen? false = nur Ware
	furniture = true,

	-- PCs, die der Admin hinstellen kann. Das erste haelt man zuerst in der Hand.
	pcModels = { 'prop_laptop_01a', 'prop_laptop_lester2', 'prop_pc_02a', 'prop_dyn_pc', 'prop_dyn_pc_02', 'prop_monitor_01a', 'prop_monitor_w_large', 'prop_monitor_02' },

	-- Zeichen auf der Karte. false = keins
	blips = {
		sale = { id = 52, colour = 5, scale = 0.7 },
		open = { id = 52, colour = 2, scale = 0.7 },
		closed = { id = 52, colour = 40, scale = 0.6 },
	},

	-- So viel Startware je Artikel schlaegt der Creator vor
	starterCount = 12,
}
