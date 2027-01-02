---Alle Spielerlaeden: laden, speichern, an ox_inventory und die Spieler weitergeben.
local Shops = {}

local cfg = lib.load('config')
local Bridge = require 'server.bridge'

local TABLE = 'playershops'
local inventory = exports.ox_inventory

---@class PlayerShop
---@field id number
---@field name string Name vom Admin
---@field label? string Name vom Besitzer
---@field price number
---@field x number
---@field y number
---@field z number
---@field radius number
---@field replaces? string Laden aus ox_inventory, der dafuer verschwindet
---@field groups? string[] bestellbare Abteilungen, nil = alle normalen
---@field pc? table
---@field storage? table
---@field delivery? table
---@field doors table[]
---@field starter? { groups: string[], count: number }
---@field status 'draft' | 'sale' | 'owned'
---@field owner? string
---@field ownerName? string
---@field staff table<string, string>
---@field open boolean
---@field locked boolean
---@field stock table<string, number>
---@field prices table<string, number>
---@field off table<string, boolean> gerade nicht im Verkauf
---@field balance number
---@field log { at: number, text: string, amount: number }[]
---@field day? { date: string, total: number, count: number }
---@field orders { id: number, at: number, total: number, items: { item: string, cartons: number, size: number }[] }[]
---@field crates { id: number, item: string, count: number, slot: number }[]
---@field counter number

---@type table<number, PlayerShop>
Shops.list = {}

---@type { key: string, label: string, items: table[] }[]
local catalog = {}
---@type table<string, { item: table, group: table }>
local products = {}

Shops.ready = false

-- ---------------------------------------------------------------------------
-- Waren
-- ---------------------------------------------------------------------------
local function loadCatalog()
	catalog = inventory:getStoreCatalog()
	products = {}

	for _, group in ipairs(catalog) do
		for _, item in ipairs(group.items) do products[item.name] = { item = item, group = group } end
	end
end

---@return table[]
function Shops.catalog() return catalog end

---@param name string
---@return string
function Shops.labelOf(name)
	local entry = products[name]

	if entry then return entry.item.label end

	local item = inventory:Items(name)

	return item and item.label or name
end

---Normaler Ladenpreis.
---@param name string
---@return number?
function Shops.usualPrice(name)
	return products[name] and products[name].item.price
end

---So viele Stueck stecken in einem verkauften Teil, zum Beispiel 20 Patronen in einer Schachtel.
---@param name string
---@return number
function Shops.packOf(name)
	return products[name] and products[name].item.pack or 1
end

---@param shop PlayerShop
---@param key string
---@return boolean
local function hasGroup(shop, key)
	if shop.groups then return lib.table.contains(shop.groups, key) end

	return not lib.table.contains(cfg.order.restricted, key)
end

---Was kostet ein Karton im Grosshandel, und wie viel ist drin? nil = gibt es fuer diesen Laden nicht.
---@param shop PlayerShop
---@param name any
---@return { size: number, price: number }?
function Shops.carton(shop, name)
	local entry = type(name) == 'string' and products[name]

	if not entry or not hasGroup(shop, entry.group.key) then return end

	local size = cfg.order.cartonSize[name]

	for _, step in ipairs(cfg.order.cartonSizes) do
		if not size and entry.item.price >= step.price then size = step.size end
	end

	size = size or 1

	return { size = size, price = math.max(1, math.ceil(entry.item.price * cfg.order.priceFactor * size)) }
end

---@param name string
---@return number
function Shops.maxPrice(name)
	local usual = Shops.usualPrice(name)

	return usual and math.max(1, math.floor(usual * cfg.price.maxFactor)) or cfg.price.max
end

---@param shop PlayerShop
---@return number
function Shops.stockTotal(shop)
	local total = 0

	for _, count in pairs(shop.stock) do total += count end

	return total
end

-- ---------------------------------------------------------------------------
-- Speichern
-- ---------------------------------------------------------------------------
---@type table<number, boolean>
local dirty = {}

---@param shop PlayerShop
local function write(shop)
	local data = table.clone(shop)

	data.id = nil
	data.crates = {}

	-- Wer traegt, wird nicht gespeichert: Nach einem Neustart steht der Karton wieder am Lieferplatz
	for i, crate in ipairs(shop.crates) do data.crates[i] = { id = crate.id, item = crate.item, count = crate.count, slot = crate.slot } end

	MySQL.update(('UPDATE `%s` SET `data` = ? WHERE `id` = ?'):format(TABLE), { json.encode(data), shop.id })
end

---@param shop PlayerShop
function Shops.save(shop)
	dirty[shop.id] = true
end

function Shops.flush()
	for id in pairs(dirty) do
		if Shops.list[id] then write(Shops.list[id]) end
	end

	table.wipe(dirty)
end

CreateThread(function()
	while true do
		Wait(1000)
		Shops.flush()
	end
end)

-- ---------------------------------------------------------------------------
-- Rechte
-- ---------------------------------------------------------------------------
---@param shop PlayerShop
---@param source number
---@return 'owner' | 'staff' | nil
function Shops.role(shop, source)
	local identifier = shop.status == 'owned' and Bridge.identifier(source)

	if not identifier then return end

	return shop.owner == identifier and 'owner' or shop.staff[identifier] and 'staff' or nil
end

---@param identifier string
---@return number
function Shops.countOwned(identifier)
	local count = 0

	for _, shop in pairs(Shops.list) do
		if shop.status == 'owned' and shop.owner == identifier then count += 1 end
	end

	return count
end

---@param source number
---@param point table?
---@param distance number
---@return boolean
function Shops.near(source, point, distance)
	return point ~= nil and #(GetEntityCoords(GetPlayerPed(source)) - vec3(point.x, point.y, point.z)) <= distance
end

-- ---------------------------------------------------------------------------
-- Weitergeben
-- ---------------------------------------------------------------------------
---@param shop PlayerShop
---@return string
function Shops.storeId(shop)
	return ('player%d'):format(shop.id)
end

---@param shop PlayerShop
---@return string
function Shops.titleOf(shop)
	return shop.label or shop.name
end

---Das, was ox_inventory ueber den Laden wissen muss: Ware, Preise, offen oder zu.
---@param shop PlayerShop
function Shops.pushStore(shop)
	local goods = {}

	for name, count in pairs(shop.stock) do
		if not shop.off[name] and (count > 0 or shop.status == 'owned') then
			goods[#goods + 1] = {
				item = name,
				price = shop.prices[name] or Shops.usualPrice(name) or 1,
				pack = Shops.packOf(name),
				group = products[name] and products[name].group.label or 'Sonstiges',
			}
		end
	end

	table.sort(goods, function(a, b) return a.group == b.group and a.item < b.item or a.group < b.group end)

	local owned = shop.status == 'owned'
	local blip = cfg.blips[owned and (shop.open and 'open' or 'closed') or 'sale'] or false

	inventory:setPlayerStore(Shops.storeId(shop), {
		label = owned and Shops.titleOf(shop) or shop.status == 'sale' and ('Zu verkaufen: %s'):format(shop.name) or shop.name,
		coords = vec3(shop.x, shop.y, shop.z),
		radius = shop.radius,
		goods = goods,
		stock = shop.stock,
		open = owned and shop.open,
		closedText = owned and 'Der Laden hat geschlossen.' or shop.status == 'sale' and 'Dieser Laden steht zum Verkauf.' or 'Dieser Laden ist noch nicht fertig.',
		-- Einen Entwurf sieht nur der Admin
		blip = shop.status ~= 'draft' and blip,
		replaces = shop.replaces,
		refillMinutes = cfg.stock.refillMinutes,
	})
end

---@param shop PlayerShop
---@return table[]
local function visibleCrates(shop)
	local list = {}

	for _, crate in ipairs(shop.crates) do
		if not crate.carrier then
			list[#list + 1] = { id = crate.id, slot = crate.slot, count = crate.count, label = Shops.labelOf(crate.item) }
		end
	end

	return list
end

---@param shop PlayerShop
---@param source number
---@return table
function Shops.view(shop, source)
	return {
		id = shop.id, title = Shops.titleOf(shop), status = shop.status, price = shop.price, coords = vec3(shop.x, shop.y, shop.z), radius = shop.radius,
		pc = shop.pc, storage = shop.storage, delivery = shop.delivery, doors = shop.doors, open = shop.open, locked = shop.locked,
		role = Shops.role(shop, source), crates = visibleCrates(shop),
	}
end

---@param shop PlayerShop
---@param target number? nil = alle
function Shops.sync(shop, target)
	for _, playerId in ipairs(target and { target } or GetPlayers()) do
		playerId = tonumber(playerId) --[[@as number]]
		TriggerClientEvent('playershops:shop', playerId, shop.id, Shops.view(shop, playerId))
	end
end

---@param shop PlayerShop
function Shops.syncCrates(shop)
	TriggerClientEvent('playershops:crates', -1, shop.id, visibleCrates(shop))
end

---Nach jeder Aenderung: speichern, ox_inventory und alle Spieler informieren.
---@param shop PlayerShop
function Shops.update(shop)
	Shops.save(shop)
	Shops.pushStore(shop)
	Shops.sync(shop)
end

---Wer den PC gerade offen hat, sieht die neuen Zahlen.
---@param shop PlayerShop
function Shops.refresh(shop)
	Shops.save(shop)

	for _, identifier in ipairs(Shops.members(shop)) do
		local source = Bridge.sourceOf(identifier)

		if source then TriggerClientEvent('playershops:refresh', source, shop.id) end
	end
end

---@param shop PlayerShop
---@return string[] identifiers
function Shops.members(shop)
	local list = { shop.owner }

	for identifier in pairs(shop.staff) do list[#list + 1] = identifier end

	return list
end

---@param shop PlayerShop
---@param message string
---@param kind string?
function Shops.tell(shop, message, kind)
	for _, identifier in ipairs(Shops.members(shop)) do
		local source = Bridge.sourceOf(identifier)

		if source then Bridge.notify(source, message, kind) end
	end
end

-- ---------------------------------------------------------------------------
-- Kasse und Bestand
-- ---------------------------------------------------------------------------
---@param shop PlayerShop
---@param amount number
---@param text string
function Shops.book(shop, amount, text)
	shop.balance += amount
	table.insert(shop.log, 1, { at = os.time(), text = text, amount = amount })

	while #shop.log > 40 do table.remove(shop.log) end
end

---@param shop PlayerShop
---@param name string
---@param amount number
---@return boolean success
function Shops.addStock(shop, name, amount)
	if not inventory:addStoreStock(Shops.storeId(shop), name, amount) then return false end

	local new = shop.stock[name] == nil

	shop.stock[name] = (shop.stock[name] or 0) + amount
	shop.prices[name] = shop.prices[name] or Shops.usualPrice(name)

	-- Neue Ware muss ox_inventory erst kennenlernen
	if new then Shops.pushStore(shop) end

	Shops.refresh(shop)

	return true
end

---Den Laden so herrichten, wie ihn der naechste Kaeufer bekommt.
---@param shop PlayerShop
function Shops.reset(shop)
	shop.owner, shop.ownerName, shop.label = nil, nil, nil
	shop.staff, shop.stock, shop.prices, shop.off, shop.log, shop.orders, shop.crates = {}, {}, {}, {}, {}, {}, {}
	shop.balance, shop.day = 0, nil
	shop.open, shop.locked = false, false

	local starter = shop.starter

	for _, key in ipairs(starter and starter.groups or {}) do
		for _, group in ipairs(catalog) do
			if group.key == key then
				for _, item in ipairs(group.items) do
					shop.stock[item.name] = starter.count
					shop.prices[item.name] = item.price
				end
			end
		end
	end

	inventory:setStoreStock(Shops.storeId(shop), shop.stock)
end

-- ---------------------------------------------------------------------------
-- Anlegen und loeschen
-- ---------------------------------------------------------------------------
---@param shop table
---@return PlayerShop
local function complete(shop)
	for key, value in pairs({ doors = {}, staff = {}, stock = {}, prices = {}, off = {}, log = {}, orders = {}, crates = {}, balance = 0, counter = 0, open = false, locked = false, status = 'draft' }) do
		if shop[key] == nil then shop[key] = value end
	end

	return shop
end

---@param data table
---@return PlayerShop?
function Shops.create(data)
	local shop = complete(data)
	local id = MySQL.insert.await(('INSERT INTO `%s` (`data`) VALUES (?)'):format(TABLE), { json.encode(shop) })

	if not id then return end

	shop.id = id
	Shops.list[id] = shop
	Shops.update(shop)

	return shop
end

---@param shop PlayerShop
function Shops.remove(shop)
	Shops.list[shop.id] = nil
	inventory:clearStoreEntries(Shops.storeId(shop), false)
	inventory:removePlayerStore(Shops.storeId(shop))
	MySQL.update(('DELETE FROM `%s` WHERE `id` = ?'):format(TABLE), { shop.id })
	TriggerClientEvent('playershops:shop', -1, shop.id)
end

local function pushAll()
	for _, shop in pairs(Shops.list) do
		Shops.pushStore(shop)
		inventory:setStoreStock(Shops.storeId(shop), shop.stock)
	end
end

---@return boolean
local function inventoryReady()
	return GetResourceState('ox_inventory') == 'started' and (pcall(loadCatalog))
end

MySQL.ready(function()
	MySQL.query.await(([[CREATE TABLE IF NOT EXISTS `%s` (
		`id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
		`data` LONGTEXT NOT NULL,
		PRIMARY KEY (`id`)
	)]]):format(TABLE))

	while not inventoryReady() do Wait(500) end

	for _, row in ipairs(MySQL.query.await(('SELECT `id`, `data` FROM `%s`'):format(TABLE)) or {}) do
		local data = json.decode(row.data)

		if data then
			data.id = row.id
			Shops.list[row.id] = complete(data)
		end
	end

	pushAll()
	Shops.ready = true

	for _, shop in pairs(Shops.list) do Shops.sync(shop) end
end)

-- ox_inventory wurde neu gestartet und kennt die Laeden nicht mehr
AddEventHandler('onResourceStart', function(resource)
	if resource ~= 'ox_inventory' or not Shops.ready then return end

	while not inventoryReady() do Wait(500) end

	pushAll()
end)

AddEventHandler('onResourceStop', function(resource)
	if resource == GetCurrentResourceName() then Shops.flush() end
end)

return Shops
