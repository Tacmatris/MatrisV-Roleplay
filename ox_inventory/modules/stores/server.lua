if not lib then return end

---Laeden: Der Server fuehrt den Einkauf, prueft Preise, Geld und Platz und meldet Diebstahl.
local Stores = require 'modules.stores.shared'
local Carry = require 'modules.carry.server'
local Items = require 'modules.items.server'
local Inventory = require 'modules.inventory.server'
local Drops = require 'modules.drops.server'
local DropRules = require 'modules.drops.shared'

local cfg = Stores.cfg
local TABLE = 'ox_inventory_shelves'
local COMMAND = 'ladeneditor'

---@type table<string, table> alle Laeden (Datei und Editor)
local stores = {}

---@type table<number, { id: number, kind: string, data: table }> im Spiel angelegt
local entries = {}

---@type table<string, { store: string, model: number, coords: vector3, expires?: number }> Genommene Props
local taken = {}

---mounts = Waffen, an denen die Taschenlampe schon dran ist
---@type table<number, { store: string, basket: boolean, items: table[], mounts?: string[], busy?: boolean, outside?: number }>
local carts = {}

local MAX_TAKEN = 4000

-- ---------------------------------------------------------------------------
-- Laeden zusammenstellen
-- ---------------------------------------------------------------------------
local function rebuild()
	table.wipe(stores)
	table.wipe(Stores.customPrices)

	for i = 1, #cfg.stores do
		local store = cfg.stores[i]

		stores[store.id] = { id = store.id, type = store.type, label = store.label, coords = store.coords, radius = store.radius, sortiment = store.sortiment }
	end

	for id, entry in pairs(entries) do
		local data = entry.data

		if entry.kind == 'store' then
			local storeId = ('db%d'):format(id)

			stores[storeId] = { id = storeId, type = data.type, label = data.label, coords = vec3(data.x, data.y, data.z), radius = data.radius, entry = id }
		elseif data.price and data.item then
			Stores.customPrices[data.item] = data.price
		end
	end
end

---@param source number
---@param message string?
---@param kind string?
local function notify(source, message, kind)
	TriggerClientEvent('ox_lib:notify', source, { id = 'store', type = kind or 'error', description = message })
end

---@param source number
---@param store table
---@param extra number?
local function inside(source, store, extra)
	return #(GetEntityCoords(GetPlayerPed(source)) - store.coords) <= store.radius + (extra or 3.0)
end

---@param source number
local function syncCart(source)
	local cart = carts[source]

	if not cart then
		Carry.set(source, 'basket', nil)
		Carry.set(source, 'goods', nil)

		return TriggerClientEvent('ox_inventory:storeCart', source)
	end

	local goods, list = {}, {}

	for i = 1, #cart.items do
		local entry = cart.items[i]

		list[i] = { name = entry.name, count = entry.count }

		for _ = 1, entry.count do goods[#goods + 1] = entry.name end
	end

	Carry.set(source, 'basket', cart.basket or nil)
	Carry.set(source, 'goods', goods[1] and goods or nil)
	TriggerClientEvent('ox_inventory:storeCart', source, { store = cart.store, basket = cart.basket, items = list })
end

-- ---------------------------------------------------------------------------
-- Genommene Props
-- ---------------------------------------------------------------------------
---@param key string
local function restore(key)
	if not taken[key] then return end

	taken[key] = nil
	TriggerClientEvent('ox_inventory:storeProp', -1, key)
end

---Verkaufte oder geklaute Ware steht nach einer Weile wieder da.
---@param cart table
local function sold(cart)
	local expires = os.time() + cfg.restockMinutes * 60

	for i = 1, #cart.items do
		for _, key in ipairs(cart.items[i].keys) do
			-- In die Waffenvitrine legt der Verkaeufer gleich wieder etwas hinein
			if key and taken[key] then taken[key].expires = taken[key].display and os.time() + 20 or expires end
		end
	end
end

---@param source number
---@param returnGoods boolean
local function dropCart(source, returnGoods)
	local cart = carts[source]

	if not cart then return end

	carts[source] = nil

	if returnGoods then
		for i = 1, #cart.items do
			for _, key in ipairs(cart.items[i].keys) do
				if key then restore(key) end
			end
		end
	else
		sold(cart)
	end

	syncCart(source)
end

CreateThread(function()
	while true do
		Wait(15000)

		local now = os.time()

		for key, entry in pairs(taken) do
			if entry.expires and now >= entry.expires then restore(key) end
		end
	end
end)

-- ---------------------------------------------------------------------------
-- Nehmen und zuruecklegen
-- ---------------------------------------------------------------------------
---@param source number
---@param storeId any
---@return table? cart, table? store, OxInventory? inventory
local function cartFor(source, storeId)
	local store = type(storeId) == 'string' and stores[storeId]
	local inventory = Inventory(source)

	if not store or not inventory?.player or not inside(source, store) then return end

	local cart = carts[source]

	if cart and cart.store ~= storeId then return end
	if cart and cart.busy then return end

	return cart or { store = storeId, basket = false, items = {} }, store, inventory
end

---@param model any
---@return string? item
local function itemOfModel(model)
	for name, item in pairs(cfg.props) do
		if DropRules.hash(name) == model then return item end
	end

	for _, entry in pairs(entries) do
		if entry.kind == 'assign' and DropRules.hash(entry.data.model) == model then return entry.data.item end
	end
end

---@param key string
---@param name any
---@return boolean
local function inList(key, name)
	local list = cfg.lists[key]

	for i = 1, #(list and list.items or {}) do
		if list.items[i] == name then return true end
	end

	return false
end

---Steht dieses Item in einer Liste, die es in diesem Laden gibt?
---@param store table
---@param name string
local function isListed(store, name)
	for key in pairs(Stores.listsOf(store)) do
		if inList(key, name) then return true end
	end

	return false
end

---@param model number
---@return table? rack
local function rackOfModel(model)
	for name, rack in pairs(cfg.racks) do
		if DropRules.hash(name) == model then return rack end
	end
end

---@param list string[]
---@param name string
---@return boolean removed
local function removeFirst(list, name)
	for i = 1, #list do
		if list[i] == name then
			table.remove(list, i)
			return true
		end
	end

	return false
end

---@param source number
---@param storeId string
---@param data { kind: 'prop' | 'placed' | 'list' | 'display', light?: boolean, item?: string, model?: number, coords?: vector3, index?: number, bulk?: boolean, id?: number }
lib.callback.register('ox_inventory:storeTake', function(source, storeId, data)
	local cart, store, inventory = cartFor(source, storeId)

	if not cart or type(data) ~= 'table' then return false end

	local name, key, record

	if data.kind == 'prop' then
		local coords = DropRules.vector(data.coords)

		if type(data.model) ~= 'number' or not coords or #(coords - GetEntityCoords(GetPlayerPed(source))) > 6.0 then return false end

		local model = DropRules.hash(data.model)

		local rack = rackOfModel(model)

		if rack then
			-- Welches Getraenk in welchem Fach steht, rechnet der Client aus. Hier zaehlt, dass es in den Kuehlschrank gehoert.
			if store.type == 'waffen' or data.index == nil or data.bulk or not inList(rack.list, data.item) then return false end

			name = data.item
		else
			name = itemOfModel(model)
		end

		-- Aus einem ganzen Staender oder Regal genommen: Der bleibt stehen, es fehlt also nichts
		if data.bulk ~= true then
			local index = data.index

			if index ~= nil and (math.type(index) ~= 'integer' or index < 1 or index > (rack and cfg.rack.maxItems or cfg.goods.maxPerRow)) then return false end

			key = ('%s:%s:%.1f:%.1f:%.1f:%d'):format(storeId, model, coords.x, coords.y, coords.z, index or 0)
			record = { store = storeId, model = model, coords = coords, index = index }
		end
	elseif data.kind == 'placed' then
		local entry = entries[data.id]

		if entry?.kind ~= 'product' then return false end

		local coords = vec3(entry.data.x, entry.data.y, entry.data.z)

		if #(coords - GetEntityCoords(GetPlayerPed(source))) > 6.0 then return false end

		name = entry.data.item
		key = ('placed:%d'):format(entry.id)
		record = { store = storeId, id = entry.id, coords = coords }
	elseif (data.kind == 'list' or data.kind == 'display') and type(data.item) == 'string' and isListed(store, data.item) then
		name = data.item

		if data.kind == 'display' and store.type == 'waffen' then
			key = ('display:%s:%s'):format(storeId, name)

			-- Liegt das Ausstellungsstueck gerade nicht da, kommt die Waffe aus dem Lager
			if taken[key] then key = nil else record = { store = storeId, item = name, display = true } end
		end
	end

	local product = Stores.product(name)
	local item = name and Items(name)

	if not product or not item then return false, 'Das gibt es hier nicht zu kaufen.' end
	if key and taken[key] then return false, 'Das hat gerade jemand genommen.' end

	local allowed, message = Stores.canTake(cart, name)

	if not allowed then return false, message end

	local light = data.light == true and Stores.isWeapon(name) and Items(cfg.showcase.light) and Stores.product(cfg.showcase.light) and cfg.showcase.light or nil

	if product.license and server.hasLicense and not server.hasLicense(inventory, product.license) then
		return false, locale('item_unlicensed')
	end

	-- Waehrend der Datenbankabfrage kann sich etwas geaendert haben
	if carts[source] and carts[source] ~= cart or key and taken[key] or not Stores.canTake(cart, name) then return false end

	if key then
		local count = 0

		for _ in pairs(taken) do count += 1 end

		if count >= MAX_TAKEN then return false end

		taken[key] = record
		TriggerClientEvent('ox_inventory:storeProp', -1, key, record)
	end

	Stores.add(cart, name, key)

	if light then
		Stores.add(cart, light)
		cart.mounts = cart.mounts or {}
		cart.mounts[#cart.mounts + 1] = name
	end

	carts[source] = cart
	syncCart(source)

	return true
end)

---@param source number
---@param name string
lib.callback.register('ox_inventory:storeReturn', function(source, name)
	local cart = carts[source]

	if not cart or cart.busy or type(name) ~= 'string' then return false end

	local removed, key = Stores.remove(cart, name)

	if not removed then return false end
	if key then restore(key) end

	if cart.mounts then
		if name == cfg.showcase.light then
			local left = 0

			for i = 1, #cart.items do
				if cart.items[i].name == name then left = cart.items[i].count end
			end

			while #cart.mounts > left do table.remove(cart.mounts) end
		elseif removeFirst(cart.mounts, name) then
			-- Die Taschenlampe war an dieser Waffe, sie geht mit zurueck
			Stores.remove(cart, cfg.showcase.light)
		end
	end
	if #cart.items == 0 and not cart.basket then carts[source] = nil end

	syncCart(source)

	return true
end)

---Korb holen oder abgeben.
lib.callback.register('ox_inventory:storeBasket', function(source, storeId, take)
	local cart = cartFor(source, storeId)

	if not cart then return false end

	if take then
		if cart.basket then return false end

		cart.basket = true
		carts[source] = cart
	else
		if not cart.basket then return false end
		if not Stores.canReturnBasket(cart) then return false, 'Leg die Ware erst zurück ins Regal.' end

		carts[source] = nil
	end

	syncCart(source)

	return true
end)

-- ---------------------------------------------------------------------------
-- Bezahlen
-- ---------------------------------------------------------------------------
---Passt alles ins Inventar? Lieber vor dem Bezahlen merken als danach.
---@param inventory OxInventory
---@param cart table
---@return boolean, string?
local function fits(inventory, cart)
	local weight, needed, free = 0, 0, 0

	for slot = 1, inventory.slots do
		if not inventory.items[slot] then free += 1 end
	end

	for i = 1, #cart.items do
		local entry = cart.items[i]
		local item, product = Items(entry.name), Stores.product(entry.name)
		local count = entry.count * product.pack

		weight += item.weight * count

		if not item.stack then
			needed += count
		else
			local found = false

			for _, slotData in pairs(inventory.items) do
				if slotData.name == item.name then found = true break end
			end

			if not found then needed += 1 end
		end

		if item.weapon then
			local allowed, reason, holster = Inventory.CanCarryWeapon(inventory, item, count)

			if not allowed then return false, require('modules.weaponlimit.shared').message(reason, holster) end
		end
	end

	if inventory.weight + weight > inventory.maxWeight then return false, 'Das ist zu schwer für dein Inventar.' end
	if needed > free then return false, 'Dein Inventar ist zu voll.' end

	return true
end

---@param source number
---@param inventory OxInventory
---@param cart table
local function handOver(source, inventory, cart)
	local mounts = table.clone(cart.mounts or {})
	local mounted = #mounts

	for i = 1, #cart.items do
		local entry = cart.items[i]
		local item, product = Items(entry.name), Stores.product(entry.name)
		local left = entry.count * product.pack

		-- Diese Taschenlampen stecken schon an den Waffen
		if entry.name == cfg.showcase.light then left -= mounted end

		local size = item.stack and left or 1

		while left > 0 do
			local metadata = product.metadata and table.clone(product.metadata) or nil

			if removeFirst(mounts, entry.name) then
				metadata = metadata or {}
				metadata.components = { cfg.showcase.light }
			end

			if not Inventory.AddItem(inventory, entry.name, size, metadata) then
				-- Passt doch nicht mehr hinein: Es faellt vor die Fuesse, weg ist es nicht
				Drops.create(source, entry.name, size, (Items.Metadata(inventory, item, metadata or {}, size)))
			end

			left -= size
		end
	end
end

---@param source number
---@param storeId string
---@return table? cart, OxInventory? inventory, number? total, string? message
local function checkout(source, storeId)
	local cart, store, inventory = cartFor(source, storeId)

	if not cart or not store or cart ~= carts[source] or #cart.items == 0 then return end

	local ok, message = fits(inventory, cart)

	if not ok then return nil, nil, nil, message end

	return cart, inventory, Stores.total(cart)
end

---Vor dem Bezahlen: Betrag, und ob es ueberhaupt geht.
---@param source number
---@param storeId string
---@param method 'cash' | 'card'
lib.callback.register('ox_inventory:storeCheckout', function(source, storeId, method)
	local cart, inventory, total, message = checkout(source, storeId)

	if not cart then return false, message end

	if method == 'card' and cfg.payment.cardItem and Inventory.GetItemCount(inventory, cfg.payment.cardItem) < 1 then
		return false, 'Du hast keine Karte dabei.'
	elseif method == 'cash' and Inventory.GetItemCount(inventory, cfg.payment.cashItem) < total then
		return false, 'Du hast nicht genug Bargeld dabei.'
	end

	return total
end)

---@param inventory OxInventory
---@param method string
---@param total number
---@return boolean
local function charge(inventory, method, total)
	if total <= 0 then return true end

	if method == 'cash' then
		if Inventory.GetItemCount(inventory, cfg.payment.cashItem) < total then return false end

		return Inventory.RemoveItem(inventory, cfg.payment.cashItem, total) and true or false
	end

	if cfg.payment.cardItem and Inventory.GetItemCount(inventory, cfg.payment.cardItem) < 1 then return false end

	local player = server.GetPlayerFromId and server.GetPlayerFromId(inventory.id)
	local account = player and player.getAccount(cfg.payment.account)

	if not account or account.money < total then return false end

	player.removeAccountMoney(cfg.payment.account, total, 'Einkauf')

	return true
end

---@param source number
---@param storeId string
---@param method 'cash' | 'card'
lib.callback.register('ox_inventory:storePay', function(source, storeId, method)
	if method ~= 'cash' and method ~= 'card' then return false end

	local cart, inventory, total, message = checkout(source, storeId)

	if not cart then return false, message end

	cart.busy = true

	local ok, paid = pcall(charge, inventory, method, total)

	if not ok then warn(('Zahlung fehlgeschlagen: %s'):format(paid)) end

	if not ok or not paid then
		cart.busy = nil
		return false, method == 'card' and 'Karte abgelehnt.' or 'Du hast nicht genug Bargeld dabei.'
	end

	-- Erst den Korb leeren, dann uebergeben: So kann nichts doppelt ausgegeben werden
	dropCart(source, false)
	handOver(source, inventory, cart)

	if server.loglevel > 0 then
		lib.logger(inventory.owner, 'buyItem', ('"%s" bought %d items for %d$ (%s)'):format(inventory.label, Stores.count(cart), total, method), ('store:%s'):format(storeId))
	end

	TriggerEvent('ox_inventory:storePaid', source, { store = storeId, total = total, method = method })

	return total
end)

-- ---------------------------------------------------------------------------
-- Diebstahl
-- ---------------------------------------------------------------------------
---@param source number
---@param cart table
---@param store table
local function theft(source, cart, store)
	local count, value = Stores.count(cart), Stores.total(cart)

	dropCart(source, false)

	if count == 0 then return end

	local inventory = Inventory(source)

	if inventory and cfg.theft.keepItems then handOver(source, inventory, cart) end

	local label = store.label or cfg.types[store.type].label
	local payload = { store = store.id, label = label, coords = store.coords, count = count, value = value }

	for _, playerId in ipairs(GetPlayers()) do
		playerId = tonumber(playerId) --[[@as number]]

		local officer = Inventory(playerId)

		if officer?.player then
			for _, job in ipairs(cfg.theft.jobs) do
				if officer.player.groups[job] then
					TriggerClientEvent('ox_inventory:theftAlert', playerId, payload)
					break
				end
			end
		end
	end

	notify(source, 'Der Alarm ist losgegangen!')

	-- Fuer andere Scripts (Dispatch, Logs)
	TriggerEvent('ox_inventory:shopTheft', source, payload)

	if server.loglevel > 0 and inventory then
		lib.logger(inventory.owner, 'theft', ('"%s" stole %d items worth %d$'):format(inventory.label, count, value), ('store:%s'):format(store.id))
	end
end

CreateThread(function()
	while true do
		Wait(500)

		for source, cart in pairs(carts) do
			local store = stores[cart.store]
			local ped = GetPlayerPed(source)

			if not store or ped == 0 then
				dropCart(source, true)
			elseif not cart.busy then
				if inside(source, store, 0.0) then
					cart.outside = nil
				elseif not cart.outside then
					cart.outside = GetGameTimer()

					if #cart.items > 0 then notify(source, 'Du hast noch nicht bezahlt!', 'warning') end
				elseif GetGameTimer() - cart.outside >= cfg.theft.grace then
					theft(source, cart, store)
				end
			end
		end
	end
end)

AddEventHandler('playerDropped', function()
	local cart = carts[source]

	if not cart then return end

	carts[source] = nil

	for i = 1, #cart.items do
		for _, key in ipairs(cart.items[i].keys) do
			if key then restore(key) end
		end
	end
end)

---Wer stirbt, laesst die Ware im Laden.
RegisterNetEvent('ox_inventory:storeAbandon', function()
	local source = source

	if carts[source] and not carts[source].busy then dropCart(source, true) end
end)

-- ---------------------------------------------------------------------------
-- Ladeneditor
-- ---------------------------------------------------------------------------
local KINDS = { product = true, register = true, basket = true, store = true, assign = true, showcase = true, rack = true }

---@return table
local function snapshot()
	local list = {}

	-- Als Liste, denn Luecken in den Nummern ueberleben den Weg zum Client nicht sicher
	for _, entry in pairs(entries) do list[#list + 1] = entry end

	return { stores = stores, entries = list, taken = taken, prices = Stores.customPrices }
end

lib.callback.register('ox_inventory:storeData', function()
	return snapshot()
end)

local function sync()
	rebuild()
	TriggerClientEvent('ox_inventory:storeData', -1, snapshot())
end

---@param source number
---@return boolean
local function isAdmin(source)
	return IsPlayerAceAllowed(source, ('command.%s'):format(COMMAND))
end

---@param value any
---@param min number
---@param max number
---@return number?
local function number(value, min, max)
	value = tonumber(value)

	if not value or value ~= value or value < min or value > max then return end

	return value + 0.0
end

---@param kind string
---@param input table
---@return table? data, string? error
local function validate(kind, input)
	local needsCoords = kind ~= 'assign' and kind ~= 'rack'
	local coords = needsCoords and DropRules.vector(input)

	if needsCoords and not coords then return nil, 'Die Position ist ungültig.' end

	local data = coords and { x = coords.x, y = coords.y, z = coords.z, h = number(input.h, -360, 360) or 0.0 } or {}

	if kind == 'store' then
		data.type = cfg.types[input.type] and input.type
		data.radius = number(input.radius, 3, 100)
		data.label = type(input.label) == 'string' and input.label:gsub('%c', ' '):sub(1, 60) or nil

		if data.label == '' then data.label = nil end
		if not data.type or not data.radius then return nil, 'Typ oder Größe fehlt.' end

		return data
	end

	if kind == 'showcase' then
		data.gap = number(input.gap, 0, 1) or cfg.showcase.gap

		return data
	end

	if kind == 'rack' then
		local model = type(input.model) == 'number' and DropRules.hash(input.model)

		if not model or not rackOfModel(model) then return nil, 'Das ist kein Kühlschrank aus data/stores.lua (racks).' end

		data.model = model
		data.levels = number(input.levels, 1, 10)
		data.bottom = number(input.bottom, 0, 3)
		data.step = number(input.step, 0.05, 2)
		data.front = number(input.front, 0, 1)
		data.side = number(input.side, 0, 1)
		data.flip = input.flip == true

		if not data.levels or not data.bottom or not data.step or not data.front or not data.side then return nil, 'Die Werte sind ungültig.' end

		data.levels = math.floor(data.levels)

		return data
	end

	if kind == 'product' or kind == 'assign' then
		if type(input.item) ~= 'string' or not Items(input.item) then return nil, 'Dieses Item gibt es nicht.' end

		data.item = Items(input.item).name

		if not cfg.products[data.item] then
			data.price = number(input.price, 0, 10000000)
			data.price = data.price and math.floor(data.price) or Stores.customPrices[data.item]

			if not data.price then return nil, 'Der Preis fehlt.' end
		end
	end

	if kind == 'assign' then
		if type(input.model) ~= 'number' then return nil, 'Das Prop ist ungültig.' end

		data.model = DropRules.hash(input.model)
	end

	return data
end

lib.callback.register('ox_inventory:storeEdit', function(source, kind, input)
	if not isAdmin(source) then return false, 'Keine Berechtigung.' end
	if not KINDS[kind] or type(input) ~= 'table' then return false, 'Ungültige Daten.' end

	local data, err = validate(kind, input)

	if not data then return false, err end

	local id = MySQL.insert.await(('INSERT INTO `%s` (`kind`, `data`) VALUES (?, ?)'):format(TABLE), { kind, json.encode(data) })

	if not id then return false, 'Die Datenbank hat den Eintrag nicht gespeichert.' end

	-- Pro Laden eine Vitrine, pro Kuehlschrank-Model eine Einstellung: Die neue ersetzt die alte
	local replaced = {}

	for oldId, entry in pairs(entries) do
		local old = entry.data

		if entry.kind == kind and (kind == 'rack' and old.model == data.model or kind == 'showcase' and #(vec3(old.x, old.y, old.z) - vec3(data.x, data.y, data.z)) < 25.0) then
			replaced[#replaced + 1] = oldId
		end
	end

	for i = 1, #replaced do entries[replaced[i]] = nil end

	entries[id] = { id = id, kind = kind, data = data }
	sync()

	for i = 1, #replaced do MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ?'):format(TABLE), { replaced[i] }) end

	return true
end)

lib.callback.register('ox_inventory:storeDelete', function(source, id)
	if not isAdmin(source) or not entries[id] then return false end

	MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ?'):format(TABLE), { id })

	entries[id] = nil
	taken[('placed:%d'):format(id)] = nil
	sync()

	return true
end)

lib.addCommand(COMMAND, {
	help = 'Läden einrichten: Ware, Kassen, Körbe (Admin)',
	restricted = (function()
		local groups = {}

		for i, group in ipairs(lib.load('data.creator').groups) do groups[i] = ('group.%s'):format(group) end

		return groups
	end)(),
}, function(source)
	if source > 0 then TriggerClientEvent('ox_inventory:storeEditor', source) end
end)

rebuild()

MySQL.ready(function()
	MySQL.query.await(([[CREATE TABLE IF NOT EXISTS `%s` (
		`id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
		`kind` VARCHAR(16) NOT NULL,
		`data` LONGTEXT NOT NULL,
		PRIMARY KEY (`id`)
	)]]):format(TABLE))

	for _, row in ipairs(MySQL.query.await(('SELECT `id`, `kind`, `data` FROM `%s`'):format(TABLE)) or {}) do
		local data = json.decode(row.data)

		if KINDS[row.kind] and data then entries[row.id] = { id = row.id, kind = row.kind, data = data } end
	end

	sync()
end)
