local Shops = require 'server.shops'
local Bridge = require 'server.bridge'

require 'server.orders'
require 'server.creator'

local cfg = lib.load('config')
local inventory = exports.ox_inventory

local PC_DISTANCE = 5.0

---Aktion eines Spielers in einem Laden anmelden. Geprueft wird immer hier, der Client zeigt nur an.
---@param name string
---@param rule { role?: 'staff' | 'owner', at?: 'pc' | 'door' }
---@param action fun(source: number, shop: PlayerShop, ...): any, string?
local function register(name, rule, action)
	lib.callback.register(('playershops:%s'):format(name), function(source, shopId, ...)
		local shop = Shops.list[shopId]

		if not shop then return false, 'Diesen Laden gibt es nicht mehr.' end

		local role = Shops.role(shop, source)

		if rule.role and not role then return false, 'Das ist nicht dein Laden.' end
		if rule.role == 'owner' and role ~= 'owner' then return false, 'Das darf nur der Besitzer.' end

		local near = Shops.near(source, shop.pc, PC_DISTANCE)

		if rule.at == 'door' then
			for _, door in ipairs(shop.doors) do near = near or Shops.near(source, door, PC_DISTANCE) end
		end

		if rule.at and not near then return false, 'Geh dafür näher heran.' end

		return action(source, shop, ...)
	end)
end

---@param value any
---@param min number
---@param max number
---@return integer?
local function whole(value, min, max)
	if math.type(value) ~= 'integer' then value = type(value) == 'number' and value % 1 == 0 and math.tointeger(value) or nil end

	return value and value >= min and value <= max and value or nil
end

-- ---------------------------------------------------------------------------
-- Laden
-- ---------------------------------------------------------------------------
lib.callback.register('playershops:load', function(source)
	local list = {}

	for _, shop in pairs(Shops.list) do list[#list + 1] = Shops.view(shop, source) end

	return list
end)

-- Erst nach der Auswahl des Charakters steht fest, wem was gehoert
AddEventHandler('esx:playerLoaded', function(playerId)
	for _, shop in pairs(Shops.list) do Shops.sync(shop, playerId) end
end)

register('buy', { at = 'pc' }, function(source, shop)
	local identifier = Bridge.identifier(source)

	if shop.status ~= 'sale' or not identifier then return false, 'Dieser Laden steht nicht zum Verkauf.' end
	if Shops.countOwned(identifier) >= cfg.maxShops then return false, ('Mehr als %d Laden geht nicht.'):format(cfg.maxShops) end
	if not Bridge.pay(source, shop.price, 'Laden gekauft') then return false, 'Du hast nicht genug Geld auf der Bank.' end

	Shops.reset(shop)
	shop.status = 'owned'
	shop.owner, shop.ownerName = identifier, Bridge.name(source)
	Shops.update(shop)

	return true
end)

---@param shop PlayerShop
---@param open boolean
local function setOpen(shop, open)
	shop.open, shop.locked = open, not open
	Shops.update(shop)
	Shops.refresh(shop)
end

register('open', { role = 'staff', at = 'door' }, function(_, shop, open)
	setOpen(shop, open == true)

	return true
end)

register('lock', { role = 'staff', at = 'door' }, function(_, shop, locked)
	if shop.open and locked then return false, 'Schließ erst den Laden.' end

	shop.locked = locked == true
	Shops.save(shop)
	Shops.sync(shop)

	return true
end)

register('rename', { role = 'owner', at = 'pc' }, function(_, shop, label)
	if type(label) ~= 'string' then return false end

	label = label:gsub('[%c<>~^]', ''):gsub('^%s+', ''):gsub('%s+$', '')

	if #label < 3 or #label > 40 then return false, 'Der Name braucht 3 bis 40 Zeichen.' end

	shop.label = label
	Shops.update(shop)
	Shops.refresh(shop)

	return true
end)

-- ---------------------------------------------------------------------------
-- PC
-- ---------------------------------------------------------------------------
register('pc', { role = 'staff', at = 'pc' }, function(source, shop)
	local role = Shops.role(shop, source)
	local goods, catalog, orders, staff = {}, {}, {}, {}

	for name, count in pairs(shop.stock) do
		local carton = Shops.carton(shop, name)

		goods[#goods + 1] = {
			item = name, label = Shops.labelOf(name), count = count, price = shop.prices[name] or Shops.usualPrice(name) or 1, usual = Shops.usualPrice(name),
			max = Shops.maxPrice(name), pack = Shops.packOf(name), off = shop.off[name] or nil, cost = carton and math.ceil(carton.price / carton.size) or nil,
		}
	end

	for _, group in ipairs(Shops.catalog()) do
		local items = {}

		for _, item in ipairs(group.items) do
			local carton = Shops.carton(shop, item.name)

			if carton then
				items[#items + 1] = { item = item.name, label = item.label, size = carton.size, price = carton.price, usual = item.price, license = item.license, stock = shop.stock[item.name] }
			end
		end

		if items[1] then catalog[#catalog + 1] = { key = group.key, label = group.label, items = items } end
	end

	for _, order in ipairs(shop.orders) do
		local cartons = 0

		for _, line in ipairs(order.items) do cartons += line.cartons end

		orders[#orders + 1] = { id = order.id, seconds = math.max(0, order.at - os.time()), cartons = cartons, total = order.total }
	end

	for identifier, name in pairs(shop.staff) do staff[#staff + 1] = { id = identifier, name = name } end

	local today = shop.day and shop.day.date == os.date('%Y-%m-%d') and shop.day

	return {
		id = shop.id, title = Shops.titleOf(shop), owner = shop.ownerName, role = role, open = shop.open, balance = shop.balance, goods = goods, catalog = catalog,
		orders = orders, crates = #shop.crates, staff = staff, stockTotal = Shops.stockTotal(shop), stockMax = cfg.stock.max,
		log = role == 'owner' and shop.log or nil, today = today and { total = today.total, count = today.count } or { total = 0, count = 0 }, now = os.time(),
		sellBack = math.floor(shop.price * cfg.sellBack), maxCartons = cfg.order.maxCartons, maxOpen = cfg.order.maxOpen, minutes = cfg.order.minutes, maxStaff = cfg.maxStaff,
	}
end)

register('price', { role = 'staff', at = 'pc' }, function(_, shop, name, price)
	price = whole(price, 1, type(name) == 'string' and Shops.maxPrice(name) or 1)

	if type(name) ~= 'string' or not shop.stock[name] then return false, 'Diese Ware gibt es hier nicht.' end
	if not price then return false, ('Der Preis muss zwischen 1 und %d $ liegen.'):format(Shops.maxPrice(name)) end

	shop.prices[name] = price
	Shops.pushStore(shop)
	Shops.refresh(shop)

	return true
end)

register('sellable', { role = 'staff', at = 'pc' }, function(_, shop, name, sell)
	if type(name) ~= 'string' or not shop.stock[name] then return false end

	shop.off[name] = not sell or nil
	Shops.pushStore(shop)
	Shops.refresh(shop)

	return true
end)

register('forget', { role = 'staff', at = 'pc' }, function(_, shop, name)
	if type(name) ~= 'string' or shop.stock[name] ~= 0 then return false, 'Das geht erst, wenn nichts mehr davon da ist.' end

	shop.stock[name], shop.prices[name], shop.off[name] = nil, nil, nil
	Shops.pushStore(shop)
	Shops.refresh(shop)

	return true
end)

register('money', { role = 'owner', at = 'pc' }, function(source, shop, kind, amount)
	amount = whole(amount, 1, 100000000)

	if not amount then return false, 'Der Betrag ist ungültig.' end

	if kind == 'deposit' then
		if not Bridge.pay(source, amount, 'Ladenkasse') then return false, 'Du hast nicht genug Geld auf der Bank.' end

		Shops.book(shop, amount, 'Einzahlung')
	elseif kind == 'withdraw' then
		if shop.balance < amount then return false, 'So viel ist nicht in der Ladenkasse.' end

		Shops.book(shop, -amount, 'Auszahlung')
		Bridge.give(source, amount, 'Ladenkasse')
	else
		return false
	end

	Shops.refresh(shop)

	return true
end)

-- ---------------------------------------------------------------------------
-- Personal
-- ---------------------------------------------------------------------------
---@param source number
---@param target any
---@return string? identifier
local function personNextTo(source, target)
	target = whole(target, 1, 65535)

	if not target or target == source or GetPlayerPed(target) == 0 then return end
	if #(GetEntityCoords(GetPlayerPed(target)) - GetEntityCoords(GetPlayerPed(source))) > 8.0 then return end

	return Bridge.identifier(target)
end

register('nearby', { role = 'owner', at = 'pc' }, function(source)
	local list = {}

	for _, playerId in ipairs(GetPlayers()) do
		playerId = tonumber(playerId) --[[@as number]]

		if personNextTo(source, playerId) then list[#list + 1] = { id = playerId, name = Bridge.name(playerId) } end
	end

	return list
end)

register('hire', { role = 'owner', at = 'pc' }, function(source, shop, target)
	local identifier = personNextTo(source, target)
	local count = 0

	for _ in pairs(shop.staff) do count += 1 end

	if not identifier or identifier == shop.owner then return false, 'Diese Person steht nicht bei dir.' end
	if count >= cfg.maxStaff then return false, ('Mehr als %d Angestellte gehen nicht.'):format(cfg.maxStaff) end

	shop.staff[identifier] = Bridge.name(target)
	Shops.save(shop)
	Shops.sync(shop, target)
	Shops.refresh(shop)
	Bridge.notify(target, ('Du arbeitest jetzt bei „%s“.'):format(Shops.titleOf(shop)), 'success')

	return true
end)

register('fire', { role = 'owner', at = 'pc' }, function(_, shop, identifier)
	if type(identifier) ~= 'string' or not shop.staff[identifier] then return false end

	shop.staff[identifier] = nil

	local target = Bridge.sourceOf(identifier)

	if target then
		require('server.orders').putDown(target)
		inventory:closeStoreEditor(target, Shops.storeId(shop))
		Shops.sync(shop, target)
		Bridge.notify(target, ('Du arbeitest nicht mehr bei „%s“.'):format(Shops.titleOf(shop)))
	end

	Shops.refresh(shop)

	return true
end)

-- ---------------------------------------------------------------------------
-- Verkaufen und uebergeben
-- ---------------------------------------------------------------------------
register('sell', { role = 'owner', at = 'pc' }, function(source, shop)
	local amount = math.floor(shop.price * cfg.sellBack) + shop.balance

	require('server.creator').release(shop)
	Bridge.give(source, amount, 'Laden verkauft')
	Bridge.notify(source, ('Verkauft. Auf dein Konto gehen %s $.'):format(math.groupdigits(amount)), 'success')

	return true
end)

---@type table<number, boolean> Laeden, fuer die gerade ein Angebot offen ist
local offers = {}

register('transfer', { role = 'owner', at = 'pc' }, function(source, shop, target, price)
	price = whole(price, 0, 1000000000)

	local owner, buyer = shop.owner, personNextTo(source, target)

	if not price then return false, 'Der Preis ist ungültig.' end
	if not buyer then return false, 'Diese Person steht nicht bei dir.' end
	if offers[shop.id] then return false, 'Es ist schon ein Angebot offen.' end
	if Shops.countOwned(buyer) >= cfg.maxShops then return false, 'Diese Person hat schon einen Laden.' end

	offers[shop.id] = true

	local ok, answer = pcall(lib.callback.await, 'playershops:offer', target, Shops.titleOf(shop), price)

	offers[shop.id] = nil

	if not ok or answer ~= true then return false, 'Das Angebot wurde abgelehnt.' end

	-- Inzwischen kann sich alles geaendert haben
	if Shops.list[shop.id] ~= shop or shop.owner ~= owner or Bridge.identifier(target) ~= buyer or Shops.countOwned(buyer) >= cfg.maxShops then return false, 'Das geht gerade nicht.' end
	if Bridge.identifier(source) ~= owner then return false end
	if not Bridge.pay(target, price, 'Laden gekauft') then return false, 'Die Person hat nicht genug Geld auf der Bank.' end

	Bridge.give(source, price, 'Laden verkauft')
	require('server.orders').putDown(source)
	inventory:closeStoreEditor(source, Shops.storeId(shop))

	shop.owner, shop.ownerName = buyer, Bridge.name(target)
	shop.staff[buyer] = nil
	Shops.update(shop)
	Bridge.notify(target, ('„%s“ gehört jetzt dir.'):format(Shops.titleOf(shop)), 'success')

	return true
end)

-- ---------------------------------------------------------------------------
-- Einraeumen
-- ---------------------------------------------------------------------------
register('arrange', { role = 'staff' }, function(source, shop)
	if not inventory:openStoreEditor(source, Shops.storeId(shop), cfg.furniture) then return false, 'Geh dafür in deinen Laden.' end

	return true
end)

-- ---------------------------------------------------------------------------
-- Verkauft und geklaut (ox_inventory)
-- ---------------------------------------------------------------------------
---@param storeId string
---@return PlayerShop?
local function shopOf(storeId)
	local id = type(storeId) == 'string' and storeId:match('^player(%d+)$')

	return id and Shops.list[tonumber(id)]
end

---@param shop PlayerShop
---@param items { name: string, count: number }[]
---@return string text
local function takeOff(shop, items)
	local parts = {}

	for i, entry in ipairs(items) do
		shop.stock[entry.name] = math.max(0, (shop.stock[entry.name] or 0) - entry.count)

		if i <= 3 then parts[#parts + 1] = ('%d× %s'):format(entry.count, Shops.labelOf(entry.name)) end
		if i == 4 then parts[#parts + 1] = '…' end
	end

	return table.concat(parts, ', ')
end

AddEventHandler('ox_inventory:storePaid', function(_, sale)
	local shop = shopOf(sale.store)

	if not shop then return end

	local text = takeOff(shop, sale.items)
	local tax = math.floor(sale.total * cfg.price.tax)
	local date = os.date('%Y-%m-%d') --[[@as string]]

	if not shop.day or shop.day.date ~= date then shop.day = { date = date, total = 0, count = 0 } end

	shop.day.total += sale.total - tax
	shop.day.count += 1
	Shops.book(shop, sale.total - tax, ('Verkauf: %s'):format(text))
	Shops.refresh(shop)
end)

AddEventHandler('ox_inventory:shopTheft', function(_, theft)
	local shop = shopOf(theft.store)

	if not shop then return end

	local text = takeOff(shop, theft.items)

	Shops.book(shop, 0, ('Geklaut: %s'):format(text))
	Shops.refresh(shop)
	Shops.tell(shop, ('Diebstahl bei „%s“: %s'):format(Shops.titleOf(shop), text), 'error')
end)
