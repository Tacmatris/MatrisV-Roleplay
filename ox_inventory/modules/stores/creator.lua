if not lib then return end

---/shopscreator: Laeden anlegen und bearbeiten, mit eigener Ware, Preisen und Lizenzen.
---Der Server prueft bei jeder Aktion die Rechte und die Werte.
local Creator = {}

local Stores = require 'modules.stores.shared'
local Items = require 'modules.items.client'

local cfg = Stores.cfg

local NONE, NEW = '-', '+'

---@type table siehe modules/stores/editor.lua
local context

local function notify(kind, text)
	lib.notify({ id = 'store_editor', type = kind, description = text })
end

---@param store table
---@return string
local function nameOf(store)
	return store.label or ('%s (%s)'):format(cfg.types[store.type].label, store.id)
end

---@param store table
---@return number
local function distanceTo(store)
	return #(GetEntityCoords(cache.ped) - store.coords)
end

---Nur das, was ein Admin einstellt. Den Rest rechnet der Server aus.
---@param store table
---@param changes table
---@return table? store
local function save(store, changes)
	local data = {
		label = store.label, type = store.type, radius = store.radius, license = store.license, blip = store.blip, sortiment = store.sortiment, goods = store.goods, basket = store.basket,
		x = store.coords.x, y = store.coords.y, z = store.coords.z,
	}

	for key, value in pairs(changes) do
		-- NONE loescht einen Wert
		if value == NONE then data[key] = nil else data[key] = value end
	end

	local success, result = lib.callback.await('ox_inventory:shopSave', false, store.id, data)

	notify(success and 'success' or 'error', success and 'Gespeichert.' or result or 'Das hat nicht geklappt.')

	return success and result or nil
end

-- ---------------------------------------------------------------------------
-- Lizenzen
-- ---------------------------------------------------------------------------
---@return table[] options fuer ein Auswahlfeld
local function licenseOptions()
	local licenses, canCreate = lib.callback.await('ox_inventory:shopLicenses', false)
	local options = {}

	for name, label in pairs(licenses or {}) do
		Stores.licenses[name] = label
		options[#options + 1] = { value = name, label = label == name and name or ('%s [%s]'):format(label, name) }
	end

	table.sort(options, function(a, b) return a.label < b.label end)
	table.insert(options, 1, { value = NONE, label = 'Keine Lizenz nötig' })

	if canCreate then options[#options + 1] = { value = NEW, label = 'Neue Lizenz anlegen ...' } end

	return options
end

---@param options table[]
---@param current string?
---@return string
local function known(options, current)
	for i = 1, #options do
		if options[i].value == current then return current end
	end

	-- Die Lizenz gibt es in der Datenbank nicht (mehr), sie soll trotzdem nicht still verschwinden
	if current then
		table.insert(options, 2, { value = current, label = Stores.licenseLabel(current) })
		return current
	end

	return NONE
end

---@param value string? Auswahl aus licenseOptions
---@return string | false | nil license false = keine, nil = abgebrochen
local function resolveLicense(value)
	if value ~= NEW then return value and value ~= NONE and value or false end

	local input = lib.inputDialog('Neue Lizenz', {
		{ type = 'input', label = 'Name', description = 'Zum Beispiel Jagdschein', required = true, max = 40 },
	})

	if not input then return end

	local license, message = lib.callback.await('ox_inventory:shopLicenseAdd', false, input[1])

	if not license then
		notify('error', message or 'Die Lizenz wurde nicht angelegt.')
		return
	end

	Stores.licenses[license] = Stores.licenses[license] or input[1]
	notify('success', ('Lizenz angelegt. Ihr Name in der Datenbank: %s'):format(license))

	return license
end

-- ---------------------------------------------------------------------------
-- Ware
-- ---------------------------------------------------------------------------
---@param store table
---@param index number? vorhandener Eintrag
---@param name string
---@return table store
local function editGood(store, index, name)
	local goods = table.clone(store.goods or {})
	local entry = index and goods[index]
	local product = Stores.product(name, store)
	local licenses = licenseOptions()
	local license = product and product.license

	-- Waffen gibt es normalerweise nur mit Waffenschein
	if not product and Stores.isWeapon(name) then license = 'weapon' end

	local fields = {
		{ type = 'number', label = 'Preis in $', default = product and product.price or 5, min = 0, max = 10000000, required = true },
		{ type = 'select', label = 'Lizenz', options = licenses, default = known(licenses, license), required = true, searchable = true, clearable = false },
		{ type = 'number', label = 'Stück pro Kauf', default = product and product.pack or 1, min = 1, max = 1000, required = true },
		{ type = 'input', label = 'Abteilung', description = 'Zum Beispiel Werkzeug. Jedes Regal zeigt eine Abteilung.', default = entry and entry.group or nil, max = 30 },
	}

	if entry then fields[#fields + 1] = { type = 'checkbox', label = 'Eintrag löschen' } end

	local input = lib.inputDialog(Items[name] and Items[name].label or name, fields)

	if not input then return store end

	if entry and input[5] then
		table.remove(goods, index)
	else
		local needed = resolveLicense(input[2])

		if needed == nil then return store end

		goods[index or #goods + 1] = { item = name, price = input[1], license = needed, pack = input[3], group = input[4] ~= '' and input[4] or nil }
	end

	return save(store, { goods = goods }) or store
end

local manage, register

---@param store table
local function showGoods(store)
	-- "Zurueck" oeffnet das Ladenmenue, wie es zuletzt angelegt wurde. Es muss den neuen Stand kennen.
	register(store)

	local options = {
		{
			title = 'Ware hinzufügen',
			icon = 'plus',
			description = 'Auch um Preis oder Lizenz von Ware zu ändern, die es hier schon gibt',
			onSelect = function()
				local input = lib.inputDialog('Ware hinzufügen', {
					{ type = 'select', label = 'Item', options = require('modules.stores.editor').itemOptions(), searchable = true, required = true },
				})

				if not input then return showGoods(store) end

				local index

				for i, entry in ipairs(store.goods or {}) do
					if entry.item == input[1] then index = i end
				end

				showGoods(editGood(store, index, input[1]))
			end,
		},
	}

	for index, entry in ipairs(store.goods or {}) do
		local product = Stores.product(entry.item, store)
		local details = { ('%s $'):format(math.groupdigits(entry.price)) }

		if product and product.pack > 1 then details[#details + 1] = ('%d Stück'):format(product.pack) end

		details[#details + 1] = product and product.license and ('%s nötig'):format(Stores.licenseLabel(product.license)) or 'ohne Lizenz'

		if entry.group then details[#details + 1] = entry.group end

		options[#options + 1] = {
			title = Items[entry.item] and Items[entry.item].label or entry.item,
			icon = product and product.license and 'id-card' or 'tag',
			description = table.concat(details, ', '),
			onSelect = function() showGoods(editGood(store, index, entry.item)) end,
		}
	end

	lib.registerContext({ id = 'ox_inventory_shop_goods', title = ('Ware: %s'):format(nameOf(store)), menu = 'ox_inventory_shop', options = options })
	lib.showContext('ox_inventory_shop_goods')
end

-- ---------------------------------------------------------------------------
-- Laden
-- ---------------------------------------------------------------------------
---@return table[]
local function typeOptions()
	local options = {}

	for key, entry in pairs(cfg.types) do
		options[#options + 1] = { value = key, label = entry.only and ('%s (nur deine Ware)'):format(entry.label) or entry.label, only = entry.only }
	end

	table.sort(options, function(a, b)
		if a.only ~= b.only then return a.only == true end

		return a.label < b.label
	end)

	return options
end

---@param title string
---@param store table?
---@return { label?: string, type: string, radius: number }?
local function askBasics(title, store)
	local input = lib.inputDialog(title, {
		{ type = 'input', label = 'Name', default = store and store.label or nil, max = 60, required = store == nil },
		{ type = 'select', label = 'Art', options = typeOptions(), default = store and store.type or 'eigen', required = true, clearable = false },
		{ type = 'slider', label = 'Größe in Metern', min = 3, max = 100, default = store and math.floor(store.radius) or 15, required = true },
		store and { type = 'checkbox', label = 'Einkaufskorb an der Kasse', checked = Stores.hasBasket(store) } or nil,
	})

	if not input then return end

	local basket = NONE

	-- Nur merken, was vom Ueblichen dieser Ladenart abweicht
	if store and input[2] == store.type and input[4] ~= (cfg.types[input[2]].basket ~= false) then basket = input[4] == true end

	return { label = input[1] ~= '' and input[1] or NONE, type = input[2], radius = input[3], basket = basket }
end

local function create()
	local input = askBasics('Neuer Laden: Du stehst an der Kasse')

	if not input then return Creator.show() end

	local licenses = licenseOptions()
	local choice = lib.inputDialog('Braucht man hier eine Lizenz?', {
		{ type = 'select', label = 'Lizenz für den ganzen Laden', description = 'Für einzelne Ware stellst du sie danach bei der Ware ein.', options = licenses, default = NONE, required = true, searchable = true, clearable = false },
	})
	local license = choice and resolveLicense(choice[1])

	if license == nil then return Creator.show() end

	local store = save({ coords = GetEntityCoords(cache.ped) }, { label = input.label, type = input.type, radius = input.radius, basket = input.basket, license = license or nil })

	if not store then return Creator.show() end

	-- Ein eigener Laden ist noch leer, also gleich zur Ware
	manage(store)

	if cfg.types[store.type].only then showGoods(store) end
end

---@param store table
local function askLicense(store)
	local licenses = licenseOptions()
	local input = lib.inputDialog('Lizenz für den ganzen Laden', {
		{ type = 'select', label = 'Lizenz', options = licenses, default = known(licenses, store.license), required = true, searchable = true, clearable = false },
	})
	local license = input and resolveLicense(input[1])

	if license == nil then return manage(store) end

	manage(save(store, { license = license or NONE }) or store)
end

---@param store table
local function askLists(store)
	local options = {}

	for key, list in pairs(cfg.lists) do options[#options + 1] = { value = key, label = list.label } end

	table.sort(options, function(a, b) return a.label < b.label end)

	local input = lib.inputDialog('Fertige Abteilungen', {
		{
			type = 'multi-select', label = 'Abteilungen', options = options, default = store.sortiment, searchable = true, clearable = true,
			description = cfg.types[store.type].only and 'Kommen zu deiner eigenen Ware dazu' or 'Leer = das Script wählt für diesen Laden selbst aus',
		},
	})

	if not input then return manage(store) end

	manage(save(store, { sortiment = input[1] and #input[1] > 0 and input[1] or NONE }) or store)
end

---@param store table
local function askBlip(store)
	local blip = store.blip

	if blip == nil then blip = cfg.types[store.type].blip end

	local shown = blip ~= false and blip ~= nil

	blip = blip or { id = 52, colour = 69, scale = 0.6 }

	local input = lib.inputDialog('Kartensymbol', {
		{ type = 'checkbox', label = 'Auf der Karte zeigen', checked = shown },
		{ type = 'number', label = 'Symbol (Nummer)', default = blip.id, min = 0, max = 2000, required = true },
		{ type = 'number', label = 'Farbe (Nummer)', default = blip.colour, min = 0, max = 255, required = true },
		{ type = 'number', label = 'Größe', default = blip.scale, min = 0.1, max = 3, precision = 2, step = 0.1, required = true },
	})

	if not input then return manage(store) end

	local value = false

	if input[1] then value = { id = input[2], colour = input[3], scale = input[4] } end

	manage(save(store, { blip = value }) or store)
end

---@param store table
local function remove(store)
	local text = store.file and 'Der Laden sieht danach wieder so aus wie in data/stores.lua.' or 'Der Laden verschwindet für alle.'

	if lib.alertDialog({ header = store.file and 'Zurücksetzen?' or 'Laden löschen?', content = text, centered = true, cancel = true }) ~= 'confirm' then return manage(store) end

	local success = lib.callback.await('ox_inventory:storeDelete', false, store.entry)

	notify(success and 'success' or 'error', success and (store.file and 'Zurückgesetzt.' or 'Gelöscht.') or 'Das hat nicht geklappt.')
	Wait(200)
	Creator.show()
end

---@param store table
---@return boolean
local function isHere(store)
	local current = context.getStore()

	if current and current.id == store.id and distanceTo(store) <= store.radius then return true end

	notify('error', 'Geh dafür erst in den Laden.')

	return false
end

---@param store table
---@param tool string
local function place(store, tool)
	if not isHere(store) then return manage(store) end

	require('modules.stores.editor').use(context, tool, function() manage(context.stores[store.id] or store) end)
end

---@param store table
function register(store)
	Creator.register()

	local kind = cfg.types[store.type]
	local options = {
		{ title = 'Ware, Preise und Lizenzen', icon = 'tags', description = ('%d eigene Einträge'):format(#(store.goods or {})), arrow = true, onSelect = function() showGoods(store) end },
		{ title = 'Lizenz für den ganzen Laden', icon = 'id-card', description = store.license and ('%s nötig'):format(Stores.licenseLabel(store.license)) or 'Keine', onSelect = function() askLicense(store) end },
		{ title = 'Fertige Abteilungen', icon = 'layer-group', description = store.sortiment and ('%d ausgewählt'):format(#store.sortiment) or kind.only and 'Keine' or 'Automatisch', onSelect = function() askLists(store) end },
		{
			title = 'Name, Art und Größe', icon = 'pen', description = ('%s, %d m'):format(kind.label, math.floor(store.radius)),
			onSelect = function()
				local input = askBasics('Laden ändern', store)

				manage(input and save(store, input) or store)
			end,
		},
		{ title = 'Kartensymbol', icon = 'map-pin', onSelect = function() askBlip(store) end },
		{ title = 'Kasse setzen', icon = 'cash-register', onSelect = function() place(store, 'register') end },
		{ title = 'Ware ins Regal stellen', icon = 'jar', onSelect = function() place(store, 'product') end },
		{ title = 'Props tauschen und entfernen', icon = 'up-down-left-right', onSelect = function() place(store, 'props') end },
	}

	if Stores.sellsWeapons(store) then
		options[#options + 1] = {
			title = 'Waffen einzeln platzieren', icon = 'gun', description = 'Jede Waffe dahin, wo du willst', arrow = true,
			onSelect = function()
				if not isHere(store) then return manage(store) end

				Creator.weapons(context, store, function() manage(context.stores[store.id] or store) end)
			end,
		}
		options[#options + 1] = { title = 'Waffenvitrine einrichten', icon = 'table-cells', description = 'Alle übrigen Waffen in einer Reihe', onSelect = function() place(store, 'showcase') end }
	end

	options[#options + 1] = {
		title = 'Hierher versetzen', icon = 'location-dot', description = 'Die Kasse ist dann dort, wo du stehst.',
		onSelect = function()
			if lib.alertDialog({ header = 'Hierher versetzen?', content = nameOf(store), centered = true, cancel = true }) ~= 'confirm' then return manage(store) end

			local coords = GetEntityCoords(cache.ped)

			manage(save(store, { x = coords.x, y = coords.y, z = coords.z }) or store)
		end,
	}

	options[#options + 1] = {
		title = 'Wegpunkt setzen', icon = 'route', description = ('%d m entfernt'):format(math.floor(distanceTo(store))),
		onSelect = function() SetNewWaypoint(store.coords.x, store.coords.y) end,
	}

	if store.entry then
		options[#options + 1] = { title = store.file and 'Änderungen zurücksetzen' or 'Laden löschen', icon = 'trash', onSelect = function() remove(store) end }
	end

	lib.registerContext({ id = 'ox_inventory_shop', title = nameOf(store), menu = 'ox_inventory_shops', options = options })
end

---@param store table
function manage(store)
	register(store)
	lib.showContext('ox_inventory_shop')
end

---Alle Waffen eines Ladens: wo stehen sie, hinstellen, wegnehmen.
---@param data table
---@param store table der Spieler steht darin
---@param onBack fun()
function Creator.weapons(data, store, onBack)
	context = data

	local Editor = require 'modules.stores.editor'
	local Showcase = require 'modules.stores.showcase'
	local options = {
		{
			title = 'Anschauen und verschieben', icon = 'hand', description = 'Waffe im Laden anschauen, mit E anfassen und woanders ablegen',
			onSelect = function() Editor.use(context, 'weapons', function() Creator.weapons(context, store, onBack) end) end,
		},
	}

	local function again() Creator.weapons(context, store, onBack) end

	for _, name in ipairs(Showcase.names()) do
		local own, hidden = {}, nil

		for _, entry in pairs(context.weaponEntries(store)) do
			if entry.data.item == name then
				if entry.data.hidden then hidden = entry else own[#own + 1] = entry end
			end
		end

		options[#options + 1] = {
			title = Items[name].label,
			icon = hidden and 'eye-slash' or 'gun',
			description = hidden and 'Nicht ausgestellt' or #own > 0 and ('%d mal platziert'):format(#own) or Showcase.pieces()[name] and 'Liegt automatisch in der Vitrine' or 'Noch nicht ausgestellt',
			arrow = true,
			onSelect = function()
				local actions = {
					{ title = #own > 0 and 'Noch eine hinstellen' or 'Hinstellen', icon = 'plus', onSelect = function() Editor.use(context, 'weapon', again, name) end },
				}

				if not hidden then
					actions[#actions + 1] = {
						title = 'Nicht ausstellen', icon = 'eye-slash', description = 'Kaufen kann man sie weiter an der Kasse.',
						onSelect = function()
							local success, message = lib.callback.await('ox_inventory:storeEdit', false, 'weapon', { store = store.id, item = name, hidden = true })

							notify(success and 'success' or 'error', success and 'Gespeichert.' or message or 'Das hat nicht geklappt.')
							again()
						end,
					}
				end

				if hidden or #own > 0 then
					actions[#actions + 1] = {
						title = 'Automatisch in die Vitrine', icon = 'rotate-left',
						onSelect = function()
							if hidden then lib.callback.await('ox_inventory:storeDelete', false, hidden.id) end

							for i = 1, #own do lib.callback.await('ox_inventory:storeDelete', false, own[i].id) end

							again()
						end,
					}
				end

				lib.registerContext({ id = 'ox_inventory_shop_weapon', title = Items[name].label, menu = 'ox_inventory_shop_weapons', options = actions })
				lib.showContext('ox_inventory_shop_weapon')
			end,
		}
	end

	options[#options + 1] = { title = 'Zurück', icon = 'arrow-left', onSelect = onBack }

	lib.registerContext({ id = 'ox_inventory_shop_weapons', title = 'Waffen platzieren', options = options })
	lib.showContext('ox_inventory_shop_weapons')
end

function Creator.register()
	local list = {}

	for _, store in pairs(context.stores) do list[#list + 1] = { store = store, distance = distanceTo(store) } end

	table.sort(list, function(a, b) return a.distance < b.distance end)

	local options = {
		{ title = 'Neuer Laden', icon = 'plus', description = 'Stell dich dorthin, wo die Kasse sein soll.', onSelect = create },
	}

	for i = 1, #list do
		local store, distance = list[i].store, list[i].distance

		options[#options + 1] = {
			title = nameOf(store),
			icon = store.license and 'id-card' or 'store',
			description = ('%s, %s entfernt'):format(cfg.types[store.type].label, distance < 1000 and ('%d m'):format(math.floor(distance)) or ('%.1f km'):format(distance / 1000)),
			arrow = true,
			-- Frisch aus der Liste, ein anderer Admin koennte ihn geaendert haben
			onSelect = function() manage(context.stores[store.id] or store) end,
		}
	end

	lib.registerContext({ id = 'ox_inventory_shops', title = 'Shops', options = options })
end

function Creator.show()
	Creator.register()
	lib.showContext('ox_inventory_shops')
end

---@param data table
function Creator.open(data)
	context = data
	Creator.show()
end

return Creator
