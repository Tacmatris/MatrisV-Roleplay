---Bestellen, liefern, Kartons tragen, Lager.
local Orders = {}

local cfg = lib.load('config')
local Shops = require 'server.shops'
local Bridge = require 'server.bridge'
local inventory = exports.ox_inventory

local CELLS = cfg.delivery.columns * cfg.delivery.rows
local SLOTS = CELLS * cfg.delivery.levels

---@type table<number, { shop: number, crate: number }> wer traegt gerade welchen Karton
local carrying = {}

---@param shop PlayerShop
---@return number? slot von unten nach oben
local function freeSlot(shop)
	local used = {}

	for _, crate in ipairs(shop.crates) do
		if crate.slot then used[crate.slot] = true end
	end

	for slot = 0, SLOTS - 1 do
		if not used[slot] then return slot end
	end
end

---@param shop PlayerShop
---@param id any
---@return table? crate, number? index
local function findCrate(shop, id)
	for index, crate in ipairs(shop.crates) do
		if crate.id == id then return crate, index end
	end
end

---@param source number
---@param state table?
local function setCarry(source, state)
	Player(source).state:set('playershopsCrate', state, true)
end

---Karton zurueck an den Lieferplatz.
---@param source number
function Orders.putDown(source)
	local carried = carrying[source]

	if not carried then return end

	carrying[source] = nil

	if GetPlayerPed(source) ~= 0 then setCarry(source, nil) end

	local shop = Shops.list[carried.shop]
	local crate = shop and findCrate(shop, carried.crate)

	if not shop or not crate then return end

	-- Der alte Platz kann inzwischen in der Luft haengen
	crate.carrier, crate.slot = nil, nil
	crate.slot = freeSlot(shop) or 0
	Shops.save(shop)
	Shops.syncCrates(shop)
end

---Der Laden wird geleert: Niemand traegt noch etwas davon.
---@param shop PlayerShop
function Orders.clearCarriers(shop)
	for source, carried in pairs(carrying) do
		if carried.shop == shop.id then
			carrying[source] = nil
			setCarry(source, nil)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Bestellen
-- ---------------------------------------------------------------------------
---@param source number
---@param shopId number
---@param role 'staff' | 'owner'
---@param point 'pc' | 'storage' | 'delivery'
---@param distance number
---@return PlayerShop? shop, string? error
local function shopAt(source, shopId, role, point, distance)
	local shop = Shops.list[shopId]
	local own = shop and Shops.role(shop, source)

	if not shop or not own then return nil, 'Das ist nicht dein Laden.' end
	if role == 'owner' and own ~= 'owner' then return nil, 'Das darf nur der Besitzer.' end
	if not Shops.near(source, point == 'storage' and (shop.storage or shop.pc) or shop[point], distance) then return nil, 'Geh dafür näher heran.' end

	return shop
end

---@param source number
---@param shopId number
---@param cart { item: string, cartons: number }[]
---@param from 'shop' | 'bank'
lib.callback.register('playershops:order', function(source, shopId, cart, from)
	local shop, message = shopAt(source, shopId, 'staff', 'pc', 5.0)

	if not shop then return false, message end
	if type(cart) ~= 'table' or not shop.delivery then return false, 'Die Bestellung ist ungültig.' end
	if #shop.orders >= cfg.order.maxOpen then return false, 'Es ist schon genug unterwegs. Warte auf die Lieferung.' end

	local total, cartons, items, seen = 0, 0, {}, {}

	for _, line in ipairs(cart) do
		local carton = type(line) == 'table' and Shops.carton(shop, line.item)
		local count = carton and tonumber(line.cartons)

		count = count and count % 1 == 0 and math.tointeger(count)

		if not carton or not count or count < 1 or count > cfg.order.maxCartons or seen[line.item] then return false, 'Die Bestellung ist ungültig.' end

		seen[line.item] = true
		total += carton.price * count
		cartons += count
		items[#items + 1] = { item = line.item, cartons = count, size = carton.size }
	end

	if cartons < 1 then return false, 'Der Einkaufswagen ist leer.' end
	if cartons > cfg.order.maxCartons then return false, ('Mehr als %d Kartons passen nicht in den Lieferwagen.'):format(cfg.order.maxCartons) end

	local text = ('Bestellung: %d Kartons'):format(cartons)

	if from == 'bank' then
		if not Bridge.pay(source, total, 'Ware bestellt') then return false, 'Du hast nicht genug Geld auf der Bank.' end

		Shops.book(shop, 0, ('%s, bezahlt von %s (%d $)'):format(text, Bridge.name(source), total))
	else
		if shop.balance < total then return false, 'In der Ladenkasse ist nicht genug Geld.' end

		Shops.book(shop, -total, text)
	end

	local minutes = cfg.order.minutes

	shop.counter += 1
	shop.orders[#shop.orders + 1] = { id = shop.counter, at = os.time() + math.random(math.floor(minutes[1] * 60), math.floor(minutes[2] * 60)), total = total, items = items }
	Shops.refresh(shop)

	return true
end)

---Alles auspacken, was an den Lieferplatz passt.
---@param shop PlayerShop
---@param order table
---@return boolean placed, boolean done
local function unload(shop, order)
	local placed = false

	while order.items[1] do
		local line = order.items[1]
		local slot = freeSlot(shop)

		if not slot then return placed, false end

		shop.counter += 1
		shop.crates[#shop.crates + 1] = { id = shop.counter, item = line.item, count = line.size, slot = slot }
		line.cartons -= 1
		placed = true

		if line.cartons < 1 then table.remove(order.items, 1) end
	end

	return placed, true
end

CreateThread(function()
	while true do
		Wait(5000)

		local now = os.time()

		for _, shop in pairs(Shops.list) do
			for i = #shop.orders, 1, -1 do
				local order = shop.orders[i]

				if order.at <= now then
					local placed, done = unload(shop, order)

					if done then table.remove(shop.orders, i) end

					if placed then
						Shops.syncCrates(shop)
						Shops.refresh(shop)
						Shops.tell(shop, done and ('Lieferung für „%s“ ist da.'):format(Shops.titleOf(shop)) or 'Der Lieferplatz ist voll. Der Rest kommt, sobald Platz ist.', done and 'success' or 'warning')
					end
				end
			end
		end
	end
end)

-- ---------------------------------------------------------------------------
-- Kartons tragen
-- ---------------------------------------------------------------------------
lib.callback.register('playershops:takeCrate', function(source, shopId, crateId)
	local shop, message = shopAt(source, shopId, 'staff', 'delivery', 8.0)

	if not shop then return false, message end
	if carrying[source] then return false, 'Du trägst schon einen Karton.' end

	local crate = findCrate(shop, crateId)

	if not crate or crate.carrier then return false, 'Den hat schon jemand.' end

	for _, other in ipairs(shop.crates) do
		if not other.carrier and other.slot > crate.slot and other.slot % CELLS == crate.slot % CELLS then return false, 'Nimm erst den Karton darüber.' end
	end

	crate.carrier = source
	carrying[source] = { shop = shop.id, crate = crate.id }
	setCarry(source, { shop = shop.id, label = Shops.labelOf(crate.item), count = crate.count })
	Shops.syncCrates(shop)

	return true
end)

lib.callback.register('playershops:storeCrate', function(source, shopId)
	local carried = carrying[source]
	local shop, message = shopAt(source, shopId, 'staff', 'storage', 5.0)

	if not shop then return false, message end
	if not carried or carried.shop ~= shop.id then return false, 'Du trägst keinen Karton für diesen Laden.' end

	local crate, index = findCrate(shop, carried.crate)

	if not crate then
		Orders.putDown(source)
		return false
	end

	if Shops.stockTotal(shop) + crate.count > cfg.stock.max then return false, 'Das Lager ist voll.' end
	if not Shops.addStock(shop, crate.item, crate.count) then return false, 'Das Lager nimmt den Karton gerade nicht an.' end

	table.remove(shop.crates, index)
	carrying[source] = nil
	setCarry(source, nil)
	Shops.refresh(shop)

	return true
end)

RegisterNetEvent('playershops:putDown', function() Orders.putDown(source) end)
AddEventHandler('playerDropped', function() Orders.putDown(source) end)

AddEventHandler('onResourceStop', function(resource)
	if resource ~= GetCurrentResourceName() then return end

	for source in pairs(carrying) do setCarry(source, nil) end
end)

-- ---------------------------------------------------------------------------
-- Lager
-- ---------------------------------------------------------------------------
lib.callback.register('playershops:refill', function(source, shopId)
	local shop, message = shopAt(source, shopId, 'staff', 'storage', 5.0)

	if not shop then return false, message end

	return true, inventory:refillStore(Shops.storeId(shop))
end)

---Was der Spieler einlagern koennte: nur Items ohne eigene Daten.
---@param source number
---@return table<string, { count: number, slots: { slot: number, count: number }[] }>
local function ownGoods(source)
	local list = {}

	for _, slot in pairs(inventory:GetInventoryItems(source) or {}) do
		local name = slot.name

		if name and not (slot.metadata and next(slot.metadata)) and name:sub(1, 7):upper() ~= 'WEAPON_' and not lib.table.contains(cfg.ownGoods.blacklist, name) then
			local entry = list[name] or { count = 0, slots = {} }

			entry.count += slot.count
			entry.slots[#entry.slots + 1] = { slot = slot.slot, count = slot.count }
			list[name] = entry
		end
	end

	return list
end

lib.callback.register('playershops:ownGoods', function(source, shopId)
	local shop, message = shopAt(source, shopId, 'staff', 'storage', 5.0)

	if not shop then return false, message end
	if not cfg.ownGoods.enabled then return false, 'Eigene Ware gibt es hier nicht.' end

	local list = {}

	for name, entry in pairs(ownGoods(source)) do
		local pack = Shops.packOf(name)
		local count = entry.count // pack

		if count > 0 then
			list[#list + 1] = { item = name, label = Shops.labelOf(name), count = count, pack = pack, price = shop.prices[name] or Shops.usualPrice(name), known = shop.prices[name] ~= nil, max = Shops.maxPrice(name) }
		end
	end

	table.sort(list, function(a, b) return a.label < b.label end)

	return list
end)

lib.callback.register('playershops:storeOwn', function(source, shopId, name, count, price)
	local shop, message = shopAt(source, shopId, 'staff', 'storage', 5.0)

	if not shop then return false, message end
	if not cfg.ownGoods.enabled or type(name) ~= 'string' then return false end

	local own = ownGoods(source)[name]

	count, price = math.tointeger(tonumber(count)), math.tointeger(tonumber(price))

	if not own or not count or count < 1 or count * Shops.packOf(name) > own.count then return false, 'So viel hast du nicht dabei.' end
	if not shop.prices[name] and (not price or price < 1 or price > Shops.maxPrice(name)) then return false, ('Der Preis muss zwischen 1 und %d $ liegen.'):format(Shops.maxPrice(name)) end
	if Shops.stockTotal(shop) + count > cfg.stock.max then return false, 'Das Lager ist voll.' end

	local left, taken = count * Shops.packOf(name), 0

	for _, entry in ipairs(own.slots) do
		local amount = math.min(left, entry.count)

		if amount > 0 and inventory:RemoveItem(source, name, amount, nil, entry.slot) then
			left -= amount
			taken += amount
		end
	end

	if left > 0 then
		if taken > 0 then inventory:AddItem(source, name, taken) end

		return false, 'Das hat nicht geklappt.'
	end

	shop.prices[name] = shop.prices[name] or price

	if not Shops.addStock(shop, name, count) then
		inventory:AddItem(source, name, taken)
		return false, 'Das hat nicht geklappt.'
	end

	return true
end)

lib.callback.register('playershops:stockList', function(source, shopId)
	local shop, message = shopAt(source, shopId, 'owner', 'storage', 5.0)

	if not shop then return false, message end

	local list = {}

	for name, count in pairs(shop.stock) do
		if count > 0 and name:sub(1, 7):upper() ~= 'WEAPON_' then list[#list + 1] = { item = name, label = Shops.labelOf(name), count = count, pack = Shops.packOf(name) } end
	end

	table.sort(list, function(a, b) return a.label < b.label end)

	return list
end)

lib.callback.register('playershops:takeOut', function(source, shopId, name, count)
	local shop, message = shopAt(source, shopId, 'owner', 'storage', 5.0)

	if not shop then return false, message end

	count = math.tointeger(tonumber(count))

	if not cfg.stock.takeOut or type(name) ~= 'string' or name:sub(1, 7):upper() == 'WEAPON_' then return false, 'Das geht nicht.' end
	if not count or count < 1 or count > (shop.stock[name] or 0) then return false, 'So viel ist nicht im Lager.' end

	local amount = count * Shops.packOf(name)

	if not inventory:CanCarryItem(source, name, amount) then return false, 'Das passt nicht in dein Inventar.' end
	if not Shops.addStock(shop, name, -count) then return false, 'Das hat gerade ein Kunde in der Hand.' end

	if not inventory:AddItem(source, name, amount) then
		Shops.addStock(shop, name, count)
		return false, 'Das passt nicht in dein Inventar.'
	end

	return true
end)

return Orders
