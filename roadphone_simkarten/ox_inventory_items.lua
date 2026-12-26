-- In ox_inventory/data/items.lua eintragen.
-- Den vorhandenen Eintrag ["phone"] ERSETZEN (nicht doppelt anlegen), ['simcard'] neu hinzufuegen.
--
-- Wichtig bei beiden Items:
--   stack = false            jedes Handy / jede SIM hat eigene Daten und darf nicht stapeln
--   kein usetime / consume   sonst verbraucht ox_inventory das Item beim Benutzen
--                            (Handy bzw. SIM samt Nummer und Daten waere weg)

	["phone"] = {
		label = "Phone",
		weight = 1,
		stack = false,
		close = true,
	},

	['simcard'] = {
		label = 'SIM-Karte',
		weight = 5,
		stack = false,
		close = true,
		description = 'SIM-Karte mit eigener Nummer. Im Handy unter Einstellungen > SIM & Mobilfunk einsetzen.',
		client = {
			image = 'sim_card.png',
		},
	},
