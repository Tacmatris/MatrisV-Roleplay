-- ============================================================================
--  Geldsaecke, Duffletaschen und Geldkoffer
--
--  Der Spieler packt sein Bargeld selbst hinein. Ab dem Mindestbetrag (min) hat er die Tasche
--  fuer alle sichtbar in der linken Hand.
--
--  min / max   Bargeld, fuer das die Tasche gedacht ist. Mehr als max passt nicht hinein
--  slots       Platz in der Tasche
--  maxWeight   Tragkraft in Gramm
--  only        nur diese Items duerfen hinein (fehlt es, passt alles hinein, auch Drogen)
--  showFilled  Prop auch zeigen, wenn etwas anderes als Geld darin ist
--  model       Prop in der Hand und auf dem Boden (das erste, das der Client kennt)
--  open        Prop, das beim Anbieten gezeigt wird
--  grip        feste Lage in der Hand { pos = vec3(), rot = vec3() }. Leer = wird aus der Groesse berechnet
-- ============================================================================
return {
	-- Items, die als Bargeld zaehlen
	money = { 'money', 'black_money' },

	-- So lange (Sekunden) hat der andere Spieler Zeit, anzunehmen
	offerTime = 10,
	offerDistance = 2.5,

	bags = {
		moneybag = {
			min = 10000, max = 99999,
			slots = 5, maxWeight = 1000,
			only = { 'money', 'black_money' },
			model = { 'prop_money_bag_01', 'ch_prop_ch_moneybag_01a' },
		},

		cashcase = {
			min = 1, max = 999999,
			slots = 5, maxWeight = 1000,
			only = { 'money', 'black_money' },
			model = { 'prop_cash_case_01' },
			open = { 'prop_cash_case_02' },
		},

		dufflebag_small = {
			min = 100000, max = 999999,
			slots = 20, maxWeight = 20000,
			showFilled = true,
			model = { 'prop_cs_heist_bag_02', 'prop_cs_duffel_01' },
		},

		dufflebag_big = {
			min = 1000000, max = 999999999,
			slots = 40, maxWeight = 45000,
			showFilled = true,
			model = { 'bkr_prop_duffel_bag_01a', 'ch_prop_ch_duffelbag_01x', 'prop_cs_heist_bag_01' },
		},
	},

	-- Wer mehrere dabei hat, zeigt die erste passende aus dieser Liste
	order = { 'dufflebag_big', 'dufflebag_small', 'cashcase', 'moneybag' },
}
