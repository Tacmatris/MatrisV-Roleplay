-- Diese Einträge in ox_inventory/data/items.lua einfügen,
-- innerhalb der großen Tabelle (vor der letzten schließenden Klammer).

	['boeller_klein'] = {
		label = 'Kleiner Böller',
		description = 'Klein, laut und harmlos.',
		weight = 50,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_klein.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

	['boeller_kanonenschlag'] = {
		label = 'Kanonenschlag',
		description = 'Der Klassiker mit ordentlich Wumms.',
		weight = 150,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_kanonenschlag.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

	['boeller_blitzknaller'] = {
		label = 'Blitzknaller',
		description = 'Abstand halten!',
		weight = 400,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_blitzknaller.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

	['boeller_dynamit'] = {
		label = 'Dynamit-Böller',
		description = 'Definitiv nicht mehr legal.',
		weight = 1000,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_dynamit.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},

	['boeller_fass'] = {
		label = 'Böllerfass',
		description = 'Anzünden und rennen. Weit rennen.',
		weight = 15000,
		client = {
			image = 'nui://matris_feuerwerk/images/boeller_fass.png',
			export = 'matris_feuerwerk.useBoeller'
		}
	},
