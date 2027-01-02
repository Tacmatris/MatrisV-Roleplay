---/playershops: Der Admin richtet Laeden ein und gibt sie frei. Jede Aktion wird hier geprueft.
local Creator = {}

local cfg = lib.load('config')
local Shops = require 'server.shops'
local Orders = require 'server.orders'
local Bridge = require 'server.bridge'
local inventory = exports.ox_inventory

---@param source number
---@return boolean
local function isAdmin(source)
	return IsPlayerAceAllowed(source, ('command.%s'):format(cfg.command))
end

---@param value any
---@param min number
---@param max number
---@return number?
local function number(value, min, max)
	value = tonumber(value)

	return value and value == value and value >= min and value <= max and value + 0.0 or nil
end

---@param value any
---@return { x: number, y: number, z: number, h?: number, rx?: number, ry?: number, rz?: number, model?: number, name?: string }?
local function point(value)
	if type(value) ~= 'table' then return end

	local x, y, z = number(value.x, -20000, 20000), number(value.y, -20000, 20000), number(value.z, -2000, 5000)

	if not x or not y or not z then return end

	return {
		x = x, y = y, z = z, h = number(value.h, -360, 360), rx = number(value.rx, -360, 360), ry = number(value.ry, -360, 360), rz = number(value.rz, -360, 360),
		model = math.type(value.model) == 'integer' and value.model or nil,
		name = type(value.name) == 'string' and #value.name <= 64 and value.name or nil,
	}
end

---@param shop PlayerShop
---@return string[] missing
local function missing(shop)
	local list = {}

	if not shop.pc then list[#list + 1] = 'PC' end
	if not shop.delivery then list[#list + 1] = 'Lieferplatz' end

	return list
end

---@param shop PlayerShop
---@return table
local function describe(shop)
	return {
		id = shop.id, name = shop.name, label = shop.label, price = shop.price, x = shop.x, y = shop.y, z = shop.z, radius = shop.radius, status = shop.status,
		ownerName = shop.ownerName, groups = shop.groups, pc = shop.pc, storage = shop.storage, delivery = shop.delivery, doors = shop.doors, starter = shop.starter,
		replaces = shop.replaces, missing = missing(shop),
	}
end

---Laden wieder zum Verkauf stellen: Ware, Kasse und alles, was der Besitzer hingestellt hat, ist weg.
---@param shop PlayerShop
function Creator.release(shop)
	Orders.clearCarriers(shop)

	for _, playerId in ipairs(GetPlayers()) do inventory:closeStoreEditor(tonumber(playerId), Shops.storeId(shop)) end

	inventory:clearStoreEntries(Shops.storeId(shop), true)
	shop.status = #missing(shop) == 0 and 'sale' or 'draft'
	Shops.reset(shop)
	Shops.update(shop)
end

---@param name string
---@param action fun(source: number, ...): any, string?
local function register(name, action)
	lib.callback.register(('playershops:admin:%s'):format(name), function(source, ...)
		if not isAdmin(source) then return false, 'Keine Berechtigung.' end

		return action(source, ...)
	end)
end

register('list', function()
	local list, groups = {}, {}

	for _, shop in pairs(Shops.list) do list[#list + 1] = describe(shop) end
	for _, group in ipairs(Shops.catalog()) do groups[#groups + 1] = { key = group.key, label = group.label, count = #group.items } end

	return { shops = list, groups = groups, stores = inventory:getStoreList() }
end)

---@param value any
---@return string[]?
local function groupKeys(value)
	if type(value) ~= 'table' then return end

	local keys = {}

	for _, group in ipairs(Shops.catalog()) do
		if lib.table.contains(value, group.key) then keys[#keys + 1] = group.key end
	end

	return keys
end

---@param value any
---@return string?
local function title(value)
	if type(value) ~= 'string' then return end

	value = value:gsub('[%c<>~^]', ''):gsub('^%s+', ''):gsub('%s+$', '')

	return #value >= 2 and #value <= 40 and value or nil
end

register('create', function(_, input)
	local place = type(input) == 'table' and point(input)
	local name, price = place and title(input.name), place and number(input.price, 0, 1000000000)
	local radius = place and number(input.radius, 3, 80)

	if not place or not name or not price or not radius then return false, 'Name, Preis oder Größe fehlt.' end

	local replaces

	if input.replaces ~= nil then
		for _, store in ipairs(inventory:getStoreList()) do
			if store.id == input.replaces then replaces = store.id end
		end

		if not replaces then return false, 'Diesen Laden gibt es nicht mehr.' end
	end

	local shop = Shops.create({ name = name, price = math.floor(price), x = place.x, y = place.y, z = place.z, radius = radius, replaces = replaces })

	if not shop then return false, 'Die Datenbank hat den Laden nicht gespeichert.' end

	return describe(shop)
end)

---Einzelne Angaben aendern. Erlaubt ist nur, was hier steht.
local FIELDS = {
	name = title,
	price = function(value) value = number(value, 0, 1000000000) return value and math.floor(value) end,
	radius = function(value) return number(value, 3, 80) end,
	groups = groupKeys,
	pc = point, storage = point, delivery = point,
	position = point,
	doors = function(value)
		if type(value) ~= 'table' or #value > 8 then return end

		local doors = {}

		for i, entry in ipairs(value) do
			doors[i] = point(entry)

			if not doors[i] or not doors[i].model then return end
		end

		return doors
	end,
	starter = function(value)
		local groups, count = type(value) == 'table' and groupKeys(value.groups), type(value) == 'table' and number(value.count, 1, 200)

		return groups and count and { groups = groups, count = math.floor(count) } or nil
	end,
}

register('save', function(_, shopId, changes)
	local shop = Shops.list[shopId]

	if not shop or type(changes) ~= 'table' then return false, 'Diesen Laden gibt es nicht mehr.' end

	local clean = {}

	for key, value in pairs(changes) do
		if not FIELDS[key] then return false, 'Ungültige Daten.' end

		clean[key] = FIELDS[key](value)

		if clean[key] == nil then return false, 'Ungültige Daten.' end
	end

	for key, value in pairs(clean) do
		if key == 'position' then shop.x, shop.y, shop.z = value.x, value.y, value.z else shop[key] = value end
	end

	-- Solange er niemandem gehoert, steht gleich die neue Startware drin
	if clean.starter and shop.status ~= 'owned' then Shops.reset(shop) end

	Shops.update(shop)

	return describe(shop)
end)

register('publish', function(_, shopId, state)
	local shop = Shops.list[shopId]

	if not shop or shop.status == 'owned' then return false, 'Der Laden gehört schon jemandem.' end

	local open = missing(shop)

	if state and open[1] then return false, ('Es fehlt noch: %s.'):format(table.concat(open, ', ')) end

	shop.status = state and 'sale' or 'draft'
	Shops.update(shop)

	return describe(shop)
end)

register('owner', function(_, shopId, target)
	local shop = Shops.list[shopId]

	if not shop then return false, 'Diesen Laden gibt es nicht mehr.' end

	if not target then
		if shop.status ~= 'owned' then return false end

		Creator.release(shop)

		return describe(shop)
	end

	target = math.tointeger(tonumber(target))

	local identifier = target and GetPlayerPed(target) ~= 0 and Bridge.identifier(target)

	if not identifier then return false, 'Diesen Spieler gibt es nicht.' end
	if missing(shop)[1] then return false, ('Es fehlt noch: %s.'):format(table.concat(missing(shop), ', ')) end
	if shop.status == 'owned' then Creator.release(shop) else Shops.reset(shop) end

	shop.status, shop.owner, shop.ownerName = 'owned', identifier, Bridge.name(target)
	Shops.update(shop)
	Bridge.notify(target, ('„%s“ gehört jetzt dir.'):format(shop.name), 'success')

	return describe(shop)
end)

register('remove', function(_, shopId)
	local shop = Shops.list[shopId]

	if not shop then return false end

	Orders.clearCarriers(shop)
	Shops.remove(shop)

	return true
end)

---Regale, Kassen und Props stellt der Admin mit dem Ladeneditor von ox_inventory hin.
register('furnish', function(source)
	TriggerClientEvent('ox_inventory:storeEditor', source)

	return true
end)

local groups = {}

for i, group in ipairs(cfg.adminGroups) do groups[i] = ('group.%s'):format(group) end

lib.addCommand(cfg.command, { help = 'Spielerläden einrichten (Admin)', restricted = groups }, function(source)
	if source > 0 then TriggerClientEvent('playershops:creator', source) end
end)

return Creator
