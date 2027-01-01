-- ============================================================================
--  Alle alten Shops sind abgeschaltet.
--
--  Die komplette alte Liste (Shops, Items, Preise, Koordinaten) liegt als Vorlage in
--      data/shops_vorlage.lua
--  Daraus wird nichts geladen, solange der Name hier unten nicht eingetragen ist.
--
--  Eingekauft wird jetzt an den Regalen in der Welt: data/stores.lua
--
--  Willst du einen alten Shop wieder als normales Shop-Fenster haben (z.B. die Waffenkammer
--  der Polizei), schreib seinen Namen in die Liste:
--      local aktiv = { 'PoliceArmoury', 'LSSDArmoury' }
-- ============================================================================
local aktiv = {}

local shops = {}

if #aktiv > 0 then
	local vorlage = data 'shops_vorlage'

	for i = 1, #aktiv do
		local name = aktiv[i]

		if vorlage[name] then
			shops[name] = vorlage[name]
		else
			warn(('data/shops.lua: "%s" gibt es in data/shops_vorlage.lua nicht.'):format(name))
		end
	end
end

return shops
