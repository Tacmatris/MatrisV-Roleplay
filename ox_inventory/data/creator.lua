return {
	-- Wer /invcreator benutzen darf: Gruppen aus der server.cfg bzw. aus ESX, ohne "group." davor.
	-- Beispiel fuer weitere Gruppen: { 'admin', 'superadmin' }
	-- Der Server prueft das bei jeder Aktion, nicht nur beim Oeffnen.
	groups = { 'admin' },

	-- So weit (in Metern) lassen sich vorhandene Props in der Umgebung auswaehlen
	pickDistance = 15.0,
}
