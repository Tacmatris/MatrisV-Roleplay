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
local CREATOR = 'shopscreator'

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

		stores[store.id] = {
			id = store.id, type = store.type, label = store.label, coords = store.coords, radius = store.radius, sortiment = store.sortiment,
			license = store.license, blip = store.blip, goods = store.goods, basket = store.basket, file = true,
		}
	end

	for id, entry in pairs(entries) do
		local data = entry.data

		if entry.kind == 'store' then
			-- base = ein Laden aus data/stores.lua, der im Spiel geaendert wurde
			local storeId = data.base or ('db%d'):format(id)

			if cfg.types[data.type] and (not data.base or stores[data.base]) then
				stores[storeId] = {
					id = storeId, type = data.type, label = data.label, coords = vec3(data.x, data.y, data.z), radius = data.radius, sortiment = data.sortiment,
					license = data.license, blip = data.blip, goods = data.goods, basket = data.basket, file = data.base ~= nil, entry = id,
				}
			end
		elseif data.price and data.item then
			Stores.customPrices[data.item] = data.price
		end
	end

	for _, store in pairs(stores) do Stores.prepare(store) end
end

---@type table<string, string> Lizenz -> Name
local licenses = {}

local function loadLicenses()
	table.wipe(licenses)

	if shared.framework == 'esx' then
		local ok, rows = pcall(MySQL.query.await, 'SELECT `type`, `label` FROM `licenses`')

		for _, row in ipairs(ok and rows or {}) do licenses[row.type] = row.label or row.type end
	end

	for name, label in pairs(cfg.licenses) do licenses[name] = label end
end

---Welche Lizenz fehlt dem Spieler fuer diese Ware?
---@param inventory OxInventory
---@param store table
---@param names (string | false | nil)[]
---@return string? label
local function missingLicense(inventory, store, names)
	if not server.hasLicense then return end

	local needed = {}

	if store.license then needed[store.license] = true end

	for _, name in pairs(names) do
		local license = name and Stores.product(name, store)?.license

		if license then needed[license] = true end
	end

	for license in pairs(needed) do
		if not server.hasLicense(inventory, license) then return licenses[license] or license end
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
		Carry.set(source, 'down', nil)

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
	Carry.set(source, 'down', cart.basket and cart.down or nil)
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
			if store.type == 'waffen' or data.index == nil or data.bulk or not Stores.inList(nil, rack.list, data.item) then return false end

			name = data.item
		else
			name = itemOfModel(model)

			-- Ein Admin hat den Staender gegen ein anderes Prop getauscht
			if not name and data.bulk and entries[data.id]?.kind == 'prop' and entries[data.id].data.model == model then name = entries[data.id].data.item end
		end

		-- Im eigenen Laden gibt es nur, was eingetragen ist
		if cfg.types[store.type].only and (not name or not Stores.sells(store, name)) then return false end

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
	elseif (data.kind == 'list' or data.kind == 'display') and type(data.item) == 'string' and Stores.sells(store, data.item) then
		name = data.item

		if data.kind == 'display' and Stores.sellsWeapons(store) then
			key = ('display:%s:%s'):format(storeId, name)

			-- Diese Waffe hat ein Admin einzeln hingestellt
			if data.id ~= nil then
				local entry = entries[data.id]

				if entry?.kind ~= 'weapon' or entry.data.store ~= storeId or entry.data.item ~= name or entry.data.hidden then return false end

				key = ('%s:%d'):format(key, entry.id)
			end

			-- Liegt das Ausstellungsstueck gerade nicht da, kommt die Waffe aus dem Lager
			if taken[key] then key = nil else record = { store = storeId, item = name, display = true } end
		end
	end

	local product = Stores.product(name, store)
	local item = name and Items(name)

	if not product or not item then return false, 'Das gibt es hier nicht zu kaufen.' end
	if key and taken[key] then return false, 'Das hat gerade jemand genommen.' end

	local allowed, message = Stores.canTake(cart, name, store)

	if not allowed then return false, message end

	local light = data.light == true and Stores.isWeapon(name) and Items(cfg.showcase.light) and Stores.product(cfg.showcase.light, store)
		and Stores.sells(store, cfg.showcase.light) and cfg.showcase.light or nil
	local missing = missingLicense(inventory, store, { name, light })

	if missing then return false, ('Dafür brauchst du: %s.'):format(missing) end

	-- Waehrend der Datenbankabfrage kann sich etwas geaendert haben
	if carts[source] and carts[source] ~= cart or key and taken[key] or not Stores.canTake(cart, name, store) then return false end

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
	local cart, store = cartFor(source, storeId)

	if not cart or not store then return false end

	if take then
		if not Stores.hasBasket(store) then return false, 'Hier gibt es keine Körbe.' end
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
	local store = stores[cart.store]
	local weight, needed, free = 0, 0, 0

	for slot = 1, inventory.slots do
		if not inventory.items[slot] then free += 1 end
	end

	for i = 1, #cart.items do
		local entry = cart.items[i]
		local item, product = Items(entry.name), Stores.product(entry.name, store)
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
	local store = stores[cart.store]
	local mounts = table.clone(cart.mounts or {})
	local mounted = #mounts

	for i = 1, #cart.items do
		local entry = cart.items[i]
		local item, product = Items(entry.name), Stores.product(entry.name, store) or { pack = 1 }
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

	return cart, inventory, Stores.total(cart, store)
end

---Vor dem Bezahlen: Betrag, und ob es ueberhaupt geht.
---@param source number
---@param storeId string
---@param method 'cash' | 'card'
---Zum Bezahlen steht der Korb neben dem Spieler auf dem Boden, so sind beide Haende frei.
---@param down boolean
RegisterNetEvent('ox_inventory:storeBasketDown', function(down)
	local source = source
	local cart = carts[source]

	if not cart or not cart.basket then return end

	cart.down = down == true or nil
	Carry.set(source, 'down', cart.down)
end)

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
	local count, value = Stores.count(cart), Stores.total(cart, store)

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
local KINDS = { product = true, register = true, basket = true, store = true, assign = true, showcase = true, rack = true, weapon = true, prop = true, hide = true }

---Diese Eintraege aendern nur einzelne Props: Der Rest des Ladens bleibt bei allen Spielern stehen.
local SINGLE = { product = true, register = true, basket = true, showcase = true, weapon = true, prop = true, hide = true }

-- Mehr Props aendert niemand von Hand
local MAX_PROPS = 3000

---@return table
local function snapshot()
	local list = {}

	-- Als Liste, denn Luecken in den Nummern ueberleben den Weg zum Client nicht sicher
	for _, entry in pairs(entries) do list[#list + 1] = entry end

	return { stores = stores, entries = list, taken = taken, prices = Stores.customPrices, licenses = licenses }
end

lib.callback.register('ox_inventory:storeData', function()
	return snapshot()
end)

local function checkCarts()
	-- Wird etwas aus dem Sortiment genommen, das gerade jemand in der Hand hat, kommt der Einkauf zurueck ins Regal
	for source, cart in pairs(table.clone(carts)) do
		for i = 1, cart.busy and 0 or #cart.items do
			if stores[cart.store] and not Stores.product(cart.items[i].name, stores[cart.store]) then
				dropCart(source, true)
				break
			end
		end
	end
end

local function sync()
	rebuild()
	checkCarts()
	TriggerClientEvent('ox_inventory:storeData', -1, snapshot())
end

---@param source number
---@return boolean
local function isAdmin(source)
	return IsPlayerAceAllowed(source, ('command.%s'):format(COMMAND)) or IsPlayerAceAllowed(source, ('command.%s'):format(CREATOR))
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

---@param value any
---@param length number
---@return string?
local function text(value, length)
	if type(value) ~= 'string' then return end

	value = value:gsub('%c', ' '):gsub('^%s+', ''):gsub('%s+$', '')

	-- Nicht mitten in einem Umlaut abschneiden
	if #value > length then value = value:sub(1, (utf8.offset(value, 0, length + 1) or length + 1) - 1) end

	return value ~= '' and value or nil
end

---@param value any
---@return boolean valid keine Angabe ist auch in Ordnung
local function isLicense(value)
	return value == nil or value == false or type(value) == 'string' and #value > 0 and #value <= 60 and not value:find('%c')
end

---@param input table
---@return table? data, string? error
local function validateStore(input)
	local coords = DropRules.vector(input)

	if not coords then return nil, 'Die Position ist ungültig.' end

	local data = {
		x = coords.x, y = coords.y, z = coords.z,
		type = cfg.types[input.type] and input.type,
		radius = number(input.radius, 3, 100),
		label = text(input.label, 60),
		license = input.license or nil,
		basket = type(input.basket) == 'boolean' and input.basket or nil,
	}

	if input.basket == false then data.basket = false end

	-- Lieber ablehnen, als die Ware aus Versehen ohne Lizenz zu verkaufen
	if not isLicense(input.license) then return nil, 'Die Lizenz ist ungültig.' end

	if not data.type or not data.radius then return nil, 'Art oder Größe fehlt.' end

	if input.blip == false then
		data.blip = false
	elseif type(input.blip) == 'table' then
		local id, colour, scale = number(input.blip.id, 0, 2000), number(input.blip.colour, 0, 255), number(input.blip.scale, 0.1, 3)

		if not id or not colour or not scale then return nil, 'Das Kartensymbol ist ungültig.' end

		data.blip = { id = math.floor(id), colour = math.floor(colour), scale = scale }
	end

	if type(input.sortiment) == 'table' then
		data.sortiment = {}

		for _, key in ipairs(input.sortiment) do
			if cfg.lists[key] and not lib.table.contains(data.sortiment, key) then data.sortiment[#data.sortiment + 1] = key end
		end

		-- Nichts ausgewaehlt heisst: Das Script waehlt selbst
		if #data.sortiment == 0 then data.sortiment = nil end
	end

	if type(input.goods) == 'table' then
		local seen = {}

		data.goods = {}

		for _, entry in ipairs(input.goods) do
			local item = type(entry) == 'table' and type(entry.item) == 'string' and Items(entry.item)
			local price = item and number(entry.price, 0, 10000000)

			if item and not price then return nil, ('Der Preis für %s fehlt.'):format(item.label) end
			if item and not isLicense(entry.license) then return nil, ('Die Lizenz für %s ist ungültig.'):format(item.label) end

			-- Items, die es nicht mehr gibt, fallen einfach weg
			if item and not seen[item.name] then
				if #data.goods >= 200 then return nil, 'Mehr als 200 Waren gehen nicht.' end

				local pack = number(entry.pack, 1, 1000)

				seen[item.name] = true
				data.goods[#data.goods + 1] = {
					item = item.name,
					price = math.floor(price),
					pack = pack and math.floor(pack) or nil,
					-- Ohne Angabe gilt, was in data/stores.lua steht
					license = entry.license,
					group = text(entry.group, 30),
				}
			end
		end
	end

	return data
end

---@param kind string
---@param input table
---@return table? data, string? error
---@param model any
---@return number?
local function propModel(model)
	if math.type(model) ~= 'integer' then return end

	model = DropRules.hash(model)

	return model ~= 0 and model or nil
end

---@param name any
---@return string?
local function propName(name)
	return type(name) == 'string' and #name <= 64 and name:match('^[%w_%-%.]+$') or nil
end

---@param coords vector3
---@return boolean
local function insideAny(coords)
	for _, store in pairs(stores) do
		if #(coords - store.coords) <= store.radius + 3.0 then return true end
	end

	return false
end

local function validate(kind, input)
	if kind == 'store' then return validateStore(input) end

	if kind == 'weapon' then
		local store = type(input.store) == 'string' and stores[input.store]
		local item = type(input.item) == 'string' and Items(input.item)

		if not store or not item or not (Stores.isWeapon(item.name) or item.name == cfg.showcase.light) then return nil, 'Ungültige Daten.' end
		if not Stores.sells(store, item.name) then return nil, ('%s gibt es in diesem Laden nicht zu kaufen.'):format(item.label) end
		if input.hidden == true then return { store = store.id, item = item.name, hidden = true } end

		local coords = DropRules.vector(input)
		local rx, ry, rz = number(input.rx, -360, 360), number(input.ry, -360, 360), number(input.rz, -360, 360)

		if not coords or not rx or not ry or not rz then return nil, 'Die Position ist ungültig.' end
		if #(coords - store.coords) > store.radius + 3.0 then return nil, 'Das ist zu weit vom Laden weg.' end

		local count = 0

		for _, entry in pairs(entries) do
			if entry.kind == 'weapon' and entry.data.store == store.id then count += 1 end
		end

		if count >= 100 then return nil, 'Mehr als 100 Waffen gehen in einem Laden nicht.' end

		return { store = store.id, item = item.name, x = coords.x, y = coords.y, z = coords.z, rx = rx, ry = ry, rz = rz }
	end

	if kind == 'prop' or kind == 'hide' then
		local model = propModel(input.model)
		local coords = DropRules.vector(input)

		if not model then return nil, 'Das Prop ist ungültig.' end
		if not coords or not insideAny(coords) then return nil, 'Das ist zu weit vom Laden weg.' end

		local data = { model = model, name = propName(input.name), x = coords.x, y = coords.y, z = coords.z }

		if kind == 'hide' then
			-- Ein einzelnes Teil aus einer Warenreihe oder einem Kuehlschrank
			if input.index ~= nil then
				if math.type(input.index) ~= 'integer' or input.index < 1 or input.index > math.max(cfg.rack.maxItems, cfg.goods.maxPerRow) then return nil, 'Ungültige Daten.' end

				data.index = input.index
			end

			return data
		end

		data.rx, data.ry, data.rz = number(input.rx, -360, 360), number(input.ry, -360, 360), number(input.rz, -360, 360)

		if not data.rx or not data.ry or not data.rz then return nil, 'Die Position ist ungültig.' end

		-- Steht es fuer eine Kasse, einen Korbstaender oder ein Regal, bleibt es das auch mit einem anderen Prop
		if input.role ~= nil then
			local role = input.role

			if type(role) ~= 'string' or role ~= 'register' and role ~= 'basket' and role ~= 'sortiment' and not cfg.lists[role] then return nil, 'Ungültige Daten.' end

			data.role = role
		end

		if input.item ~= nil then
			local item = type(input.item) == 'string' and Items(input.item)

			if not item or not Stores.product(item.name) then return nil, 'Dieses Item gibt es hier nicht zu kaufen.' end

			data.item = item.name
		end

		return data
	end

	local needsCoords = kind ~= 'assign' and kind ~= 'rack'
	local coords = needsCoords and DropRules.vector(input)

	if needsCoords and not coords then return nil, 'Die Position ist ungültig.' end

	local data = coords and { x = coords.x, y = coords.y, z = coords.z, h = number(input.h, -360, 360) or 0.0 } or {}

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

	-- Nicht das uebliche Prop dieser Ware, sondern ein selbst gewaehltes
	if kind == 'product' then
		data.rx, data.ry, data.rz = number(input.rx, -360, 360), number(input.ry, -360, 360), number(input.rz, -360, 360)

		if input.model ~= nil then
			data.model, data.name = propModel(input.model), propName(input.name)

			if not data.model then return nil, 'Das Prop ist ungültig.' end
		end
	end

	if kind == 'assign' then
		if type(input.model) ~= 'number' then return nil, 'Das Prop ist ungültig.' end

		data.model = DropRules.hash(input.model)
	end

	return data
end

---Nur die geaenderten Props verschicken, der Rest des Ladens bleibt bei allen stehen.
---@param removed number[]
---@param added table[]
local function syncSingle(removed, added)
	for i = 1, #removed do
		for key, record in pairs(taken) do
			if record.display and key:match(':(%d+)$') == tostring(removed[i]) then taken[key] = nil end
		end

		taken[('placed:%d'):format(removed[i])] = nil
	end

	table.wipe(Stores.customPrices)

	for _, entry in pairs(entries) do
		if entry.kind ~= 'store' and entry.data.price and entry.data.item then Stores.customPrices[entry.data.item] = entry.data.price end
	end

	checkCarts()
	TriggerClientEvent('ox_inventory:storeEntries', -1, removed, added, Stores.customPrices)
end

lib.callback.register('ox_inventory:storeEdit', function(source, kind, input)
	if not isAdmin(source) then return false, 'Keine Berechtigung.' end
	if not KINDS[kind] or type(input) ~= 'table' then return false, 'Ungültige Daten.' end

	local data, err = validate(kind, input)

	if not data then return false, err end

	-- Ein Prop aus der Map wird ersetzt: Das alte verschwindet im selben Schritt
	local hide
	local placeable = kind == 'product' or kind == 'prop'

	if placeable and input.hide ~= nil then
		hide, err = nil, 'Ungültige Daten.'

		if type(input.hide) == 'table' then hide, err = validate('hide', input.hide) end
		if not hide then return false, err end
	end

	if placeable or kind == 'hide' then
		local count = 0

		for _, entry in pairs(entries) do
			local old = entry.data

			if entry.kind == 'product' or entry.kind == 'prop' or entry.kind == 'hide' then count += 1 end

			-- Schon entfernt, zum Beispiel von einem zweiten Admin
			local gone = kind == 'hide' and data or hide

			if gone and entry.kind == 'hide' and old.model == gone.model and old.index == gone.index and #(vec3(old.x, old.y, old.z) - vec3(gone.x, gone.y, gone.z)) < 0.05 then
				if kind == 'hide' then return true end

				hide = nil
			end
		end

		if count >= MAX_PROPS then return false, ('Mehr als %d geänderte Props gehen nicht.'):format(MAX_PROPS) end
	end

	local id = MySQL.insert.await(('INSERT INTO `%s` (`kind`, `data`) VALUES (?, ?)'):format(TABLE), { kind, json.encode(data) })

	if not id then return false, 'Die Datenbank hat den Eintrag nicht gespeichert.' end

	-- Pro Laden eine Vitrine, pro Kuehlschrank-Model eine Einstellung: Die neue ersetzt die alte
	local replaced = {}

	for oldId, entry in pairs(entries) do
		local old = entry.data

		-- Eine Waffe wird verschoben, ausgeblendet oder nach dem Ausblenden wieder hingestellt
		local weapon = kind == 'weapon' and old.store == data.store and (oldId == input.id or old.item == data.item and (data.hidden or old.hidden))

		-- Ein hingestelltes Prop wird verschoben oder ausgetauscht
		local moved = placeable and oldId == input.id and (entry.kind == 'product' or entry.kind == 'prop')

		if moved or entry.kind == kind and (weapon or kind == 'rack' and old.model == data.model or kind == 'showcase' and #(vec3(old.x, old.y, old.z) - vec3(data.x, data.y, data.z)) < 25.0) then
			replaced[#replaced + 1] = oldId
		end
	end

	for i = 1, #replaced do entries[replaced[i]] = nil end

	entries[id] = { id = id, kind = kind, data = data }

	local added = { entries[id] }

	if hide then
		local hideId = MySQL.insert.await(('INSERT INTO `%s` (`kind`, `data`) VALUES (?, ?)'):format(TABLE), { 'hide', json.encode(hide) })

		if hideId then
			entries[hideId] = { id = hideId, kind = 'hide', data = hide }
			added[2] = entries[hideId]
		end
	end

	if SINGLE[kind] then syncSingle(replaced, added) else sync() end

	for i = 1, #replaced do MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ?'):format(TABLE), { replaced[i] }) end

	return true
end)

---Laden anlegen oder aendern (/shopscreator). Ohne storeId entsteht ein neuer.
---@param source number
---@param storeId string?
---@param input table
lib.callback.register('ox_inventory:shopSave', function(source, storeId, input)
	if not isAdmin(source) then return false, 'Keine Berechtigung.' end
	if type(input) ~= 'table' then return false, 'Ungültige Daten.' end

	local store = storeId and stores[storeId]

	if storeId and not store then return false, 'Diesen Laden gibt es nicht mehr.' end

	local data, err = validateStore(input)

	if not data then return false, err end

	local id = store and store.entry

	if store and store.file then data.base = store.id end

	if id then
		MySQL.update.await(('UPDATE `%s` SET `data` = ? WHERE `id` = ?'):format(TABLE), { json.encode(data), id })

		if not entries[id] then return false, 'Diesen Laden gibt es nicht mehr.' end
	else
		id = MySQL.insert.await(('INSERT INTO `%s` (`kind`, `data`) VALUES (?, ?)'):format(TABLE), { 'store', json.encode(data) })

		if not id then return false, 'Die Datenbank hat den Laden nicht gespeichert.' end
	end

	entries[id] = { id = id, kind = 'store', data = data }
	sync()

	return true, stores[data.base or ('db%d'):format(id)]
end)

---@param source number
---@return table<string, string>? licenses, boolean? canCreate
lib.callback.register('ox_inventory:shopLicenses', function(source)
	if not isAdmin(source) then return end

	loadLicenses()

	return licenses, shared.framework == 'esx'
end)

---Neue Lizenz in die ESX-Tabelle "licenses" eintragen.
---@param source number
---@param label string
---@return string? license, string? message
lib.callback.register('ox_inventory:shopLicenseAdd', function(source, label)
	label = text(label, 60)

	if not isAdmin(source) or shared.framework ~= 'esx' or not label then return end

	local name = label

	for from, to in pairs({ ['ä'] = 'ae', ['ö'] = 'oe', ['ü'] = 'ue', ['Ä'] = 'ae', ['Ö'] = 'oe', ['Ü'] = 'ue', ['ß'] = 'ss' }) do name = name:gsub(from, to) end

	name = name:lower():gsub('[^%w]+', '_'):gsub('^_+', ''):gsub('_+$', ''):sub(1, 40)

	if name == '' then return nil, 'Der Name braucht Buchstaben.' end

	if not licenses[name] then
		MySQL.insert.await('INSERT IGNORE INTO `licenses` (`type`, `label`) VALUES (?, ?)', { name, label })
		licenses[name] = label
	end

	return name
end)

lib.callback.register('ox_inventory:storeDelete', function(source, id)
	if not isAdmin(source) or not entries[id] then return false end

	local entry = entries[id]

	entries[id] = nil
	MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ?'):format(TABLE), { id })

	if SINGLE[entry.kind] then
		syncSingle({ id }, {})
		return true
	end

	-- Mit dem Laden verschwinden auch die Waffen, die dort stehen
	if entry.kind == 'store' and not entry.data.base then
		for weaponId, weapon in pairs(entries) do
			if weapon.kind == 'weapon' and weapon.data.store == ('db%d'):format(id) then
				entries[weaponId] = nil
				MySQL.update(('DELETE FROM `%s` WHERE `id` = ?'):format(TABLE), { weaponId })
			end
		end
	end

	sync()

	return true
end)

local groups = {}

for i, group in ipairs(lib.load('data.creator').groups) do groups[i] = ('group.%s'):format(group) end

lib.addCommand(COMMAND, { help = 'Läden einrichten: Ware, Kassen, Körbe (Admin)', restricted = groups }, function(source)
	if source > 0 then TriggerClientEvent('ox_inventory:storeEditor', source) end
end)

lib.addCommand(CREATOR, { help = 'Shops erstellen und bearbeiten: Ware, Preise, Lizenzen (Admin)', restricted = groups }, function(source)
	if source > 0 then TriggerClientEvent('ox_inventory:storeEditor', source, true) end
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

	loadLicenses()
	sync()
end)
