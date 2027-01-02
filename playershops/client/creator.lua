---/playershops: Laeden anlegen, einrichten und zum Verkauf freigeben.
local Creator = {}

local cfg = lib.load('config')
local Place = require 'client.place'

---@type { shops: table[], groups: table[], stores: table[] }
local data

local manage

---@param kind string
---@param text string
local function notify(kind, text)
	lib.notify({ id = 'playershops', type = kind, description = text })
end

---@param name string
---@return any result
local function call(name, ...)
	local result, message = lib.callback.await(('playershops:admin:%s'):format(name), false, ...)

	if not result then notify('error', message or 'Das hat nicht geklappt.') end

	return result
end

---@param shop table
---@param changes table
---@return table shop
local function save(shop, changes)
	local saved = call('save', shop.id, changes)

	if saved then notify('success', 'Gespeichert.') end

	return saved or shop
end

---@param point { x: number, y: number, z: number }
---@return number
local function distanceTo(point)
	return #(GetEntityCoords(cache.ped) - vec3(point.x, point.y, point.z))
end

---@param shop table
---@return string
local function statusOf(shop)
	if shop.status == 'owned' then return ('Gehört %s'):format(shop.ownerName or 'einem Spieler') end
	if shop.status == 'sale' then return ('Zu verkaufen für %s $'):format(math.groupdigits(shop.price)) end

	return shop.missing[1] and ('Entwurf, es fehlt: %s'):format(table.concat(shop.missing, ', ')) or 'Entwurf, bereit zum Freigeben'
end

---@return { value: string, label: string }[]
local function groupOptions()
	local options = {}

	for i, group in ipairs(data.groups) do options[i] = { value = group.key, label = ('%s (%d)'):format(group.label, group.count) } end

	return options
end

---@return string[]
local function normalGroups()
	local keys = {}

	for _, group in ipairs(data.groups) do
		if not lib.table.contains(cfg.order.restricted, group.key) then keys[#keys + 1] = group.key end
	end

	return keys
end

---@param title string
---@param text string
---@return boolean
local function sure(title, text)
	return lib.alertDialog({ header = title, content = text, centered = true, cancel = true, labels = { confirm = 'Ja', cancel = 'Abbrechen' } }) == 'confirm'
end

---@param title string
---@param defaults table
---@return table? input
local function askBasics(title, defaults)
	local input = lib.inputDialog(title, {
		{ type = 'input', label = 'Name', default = defaults.name, required = true, min = 2, max = 40 },
		{ type = 'number', label = 'Kaufpreis in $', default = defaults.price or 150000, min = 0, required = true },
		{ type = 'number', label = 'Größe (Meter um die Kasse)', default = math.floor(defaults.radius or 15), min = 3, max = 80, required = true },
	})

	return input and { name = input[1], price = input[2], radius = input[3] }
end

---@param shop table
local function askGroups(shop)
	local input = lib.inputDialog('Was darf man hier bestellen?', {
		{ type = 'multi-select', label = 'Abteilungen', options = groupOptions(), default = shop.groups or normalGroups(), searchable = true, required = true },
	})

	manage(input and save(shop, { groups = input[1] }) or shop)
end

---@param shop table
local function askStarter(shop)
	if shop.status == 'owned' then
		notify('inform', 'Die Startware bekommt erst der nächste Käufer.')
	end

	local input = lib.inputDialog('Startware', {
		{ type = 'multi-select', label = 'Abteilungen', description = 'Damit sind Lager und Regale beim Kauf schon gefüllt. Leer = keine.', options = groupOptions(), default = shop.starter and shop.starter.groups, searchable = true },
		{ type = 'number', label = 'Stück je Artikel', default = shop.starter and shop.starter.count or cfg.starterCount, min = 1, max = 200, required = true },
	})

	manage(input and save(shop, { starter = { groups = input[1] or {}, count = input[2] } }) or shop)
end

---@param shop table
local function askDoors(shop)
	local options = {
		{
			title = 'Tür hinzufügen', icon = 'plus', description = 'Bei Doppeltüren beide Flügel einzeln auswählen.',
			onSelect = function()
				local door = Place.door()
				local doors = table.clone(shop.doors)

				if door then doors[#doors + 1] = door end

				askDoors(door and save(shop, { doors = doors }) or shop)
			end,
		},
	}

	for i, door in ipairs(shop.doors) do
		options[#options + 1] = {
			title = ('Tür %d'):format(i), icon = 'trash', description = ('%.1f m entfernt. Anklicken zum Entfernen.'):format(distanceTo(door)),
			onSelect = function()
				local doors = table.clone(shop.doors)

				table.remove(doors, i)
				askDoors(save(shop, { doors = doors }))
			end,
		}
	end

	options[#options + 1] = { title = 'Zurück', icon = 'arrow-left', onSelect = function() manage(shop) end }

	lib.registerContext({ id = 'playershops_doors', title = 'Türen', options = options })
	lib.showContext('playershops_doors')
end

---@param shop table
---@return boolean
local function isHere(shop)
	if distanceTo(shop) <= shop.radius + 60.0 then return true end

	notify('error', 'Geh dafür erst zum Laden.')

	return false
end

---@param shop table
---@param key string
---@param pick fun(): table?
---@return fun()
local function placing(shop, key, pick)
	return function()
		local point = isHere(shop) and pick()

		manage(point and save(shop, { [key] = point }) or shop)
	end
end

---@param set any
---@param text string
---@return string
local function done(set, text)
	return set and ('Erledigt. %s'):format(text) or ('Fehlt noch. %s'):format(text)
end

---@param shop table
function manage(shop)
	local options = {}

	local function add(title, icon, description, action) options[#options + 1] = { title = title, icon = icon, description = description, onSelect = action } end

	if shop.status ~= 'owned' then
		local onSale = shop.status == 'sale'

		add(onSale and 'Verkauf zurückziehen' or 'Zum Verkauf freigeben', onSale and 'eye-slash' or 'flag-checkered', statusOf(shop), function()
			manage(call('publish', shop.id, not onSale) or shop)
		end)
	end

	add('Regale, Kasse und Props einrichten', 'store', 'Öffnet den Ladeneditor. Stell dich dafür in den Laden.', function() call('furnish') end)
	add('Vorhandenen PC auswählen', 'hand-pointer', done(shop.pc, 'Einen PC im Laden anschauen.'), placing(shop, 'pc', function() return Place.point('Auf den PC schauen') end))
	add('PC hinstellen', 'desktop', 'Wenn im Laden keiner steht.', placing(shop, 'pc', function() return exports.ox_inventory:placeObject('PC', cfg.pcModels) end))
	add('Lieferplatz', 'truck', done(shop.delivery, 'Hier stehen die bestellten Kartons.'), placing(shop, 'delivery', Place.delivery))
	add('Lager', 'boxes-stacked', shop.storage and 'Erledigt. Hier gibt man die Kartons ab.' or 'Freiwillig. Ohne eigenes Lager gibt man die Kartons am PC ab.', placing(shop, 'storage', function() return Place.point('Dahin schauen, wo die Kartons hinkommen') end))
	add('Türen', 'door-closed', shop.doors[1] and ('%d ausgewählt. Sie sind zu, wenn der Laden zu ist.'):format(#shop.doors) or 'Freiwillig. Sie sind zu, wenn der Laden zu ist.', function()
		if isHere(shop) then askDoors(shop) else manage(shop) end
	end)
	add('Startware', 'box-open', shop.starter and shop.starter.groups[1] and ('%d Abteilungen, je %d Stück'):format(#shop.starter.groups, shop.starter.count) or 'Keine. Der Käufer fängt mit leeren Regalen an.', function() askStarter(shop) end)
	add('Bestellbare Abteilungen', 'list-check', shop.groups and ('%d ausgewählt'):format(#shop.groups) or 'Alle außer Waffen und Munition', function() askGroups(shop) end)
	add('Name, Preis und Größe', 'pen', ('%s, %s $, %d m'):format(shop.name, math.groupdigits(shop.price), math.floor(shop.radius)), function()
		local input = askBasics('Laden ändern', shop)

		manage(input and save(shop, input) or shop)
	end)
	add('Kasse und Mitte hierher versetzen', 'location-dot', 'Nötig, wenn im Laden kein Kassen-Prop steht.', function()
		local coords = GetEntityCoords(cache.ped)

		manage(sure('Hierher versetzen?', shop.name) and save(shop, { position = { x = coords.x, y = coords.y, z = coords.z } }) or shop)
	end)
	add(shop.status == 'owned' and 'Besitzer wechseln' or 'Einem Spieler geben', 'user', 'Mit der Server-ID, ohne Bezahlung', function()
		local input = lib.inputDialog('Neuer Besitzer', { { type = 'number', label = 'Server-ID', min = 1, required = true } })

		manage(input and call('owner', shop.id, input[1]) or shop)
	end)

	if shop.status == 'owned' then
		add('Besitzer entfernen', 'user-slash', 'Ware und Ladenkasse sind dann weg, der Laden steht wieder zum Verkauf.', function()
			manage(sure('Besitzer entfernen?', ('%s verliert den Laden mit Ware und Ladenkasse.'):format(shop.ownerName or 'Der Spieler')) and call('owner', shop.id) or shop)
		end)
	end

	add('Wegpunkt setzen', 'route', ('%d m entfernt'):format(math.floor(distanceTo(shop))), function() SetNewWaypoint(shop.x, shop.y) end)
	add('Laden löschen', 'trash', shop.replaces and 'Der normale Laden ist danach wieder da.' or nil, function()
		if not sure('Laden löschen?', 'Besitzer, Ware, Ladenkasse und alles, was hier hingestellt wurde, sind dann weg.') then return manage(shop) end
		if call('remove', shop.id) then notify('success', 'Gelöscht.') end

		Creator.open()
	end)
	add('Zurück', 'arrow-left', nil, Creator.open)

	lib.registerContext({ id = 'playershops_shop', title = shop.name, options = options })
	lib.showContext('playershops_shop')
end

---@param base table? Laden aus ox_inventory
local function create(base)
	local coords = base and base.coords or GetEntityCoords(cache.ped)
	local input = askBasics(base and 'Laden übernehmen' or 'Neuer Laden', base and { name = base.label, radius = base.radius } or {})

	if not input then return Creator.open() end

	input.x, input.y, input.z = coords.x, coords.y, coords.z
	input.replaces = base and base.id

	local shop = call('create', input)

	if shop then manage(shop) else Creator.open() end
end

local function takeOver()
	local options = {}

	table.sort(data.stores, function(a, b) return distanceTo(a.coords) < distanceTo(b.coords) end)

	for i = 1, math.min(#data.stores, 30) do
		local store = data.stores[i]

		options[i] = {
			title = store.label, icon = 'store', description = ('%s, %d m entfernt'):format(store.id, math.floor(distanceTo(store.coords))),
			onSelect = function() create(store) end,
		}
	end

	options[#options + 1] = { title = 'Zurück', icon = 'arrow-left', onSelect = Creator.open }

	lib.registerContext({ id = 'playershops_stores', title = 'Vorhandenen Laden nehmen', options = options })
	lib.showContext('playershops_stores')
end

function Creator.open()
	data = call('list')

	if not data then return end

	table.sort(data.shops, function(a, b) return distanceTo(a) < distanceTo(b) end)

	local options = {
		{ title = 'Neuer Laden', icon = 'plus', description = 'Stell dich dorthin, wo die Kasse sein soll.', onSelect = function() create() end },
		{ title = 'Vorhandenen Laden nehmen', icon = 'store', description = 'Aus einem normalen Laden wird ein Spielerladen. Er schließt, bis ihn jemand kauft.', onSelect = takeOver },
	}

	for _, shop in ipairs(data.shops) do
		options[#options + 1] = {
			title = shop.label or shop.name, icon = shop.status == 'owned' and 'user' or shop.status == 'sale' and 'tag' or 'pen-ruler',
			description = ('%s, %d m entfernt'):format(statusOf(shop), math.floor(distanceTo(shop))), arrow = true, onSelect = function() manage(shop) end,
		}
	end

	lib.registerContext({ id = 'playershops', title = 'Spielerläden', options = options })
	lib.showContext('playershops')
end

return Creator
