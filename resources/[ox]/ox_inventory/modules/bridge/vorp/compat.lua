-- vorp_inventory compatibility layer (server)
--
-- Re-implements the public vorp_inventory API on top of ox_inventory so existing VORP resources keep
-- working when they call `exports.vorp_inventory:<fn>(...)`, the legacy `vorp_inventoryApi()` table or the
-- legacy `vorpCore:*` events. Only the API surface is mirrored; the implementation is ox_inventory's.
--
-- Differences worth knowing:
--  * item ids (`item.id` / `mainid`) are the slot number of the item in the player's inventory
--  * weapon ids are stable numbers stored in the weapon metadata (`metadata.vorpId`)
--  * weights are returned in kg like VORP (ox stores grams internally)
--  * custom inventories (`registerInventory`) become ox stashes; `limit` becomes the slot count

local Inventory = require 'modules.inventory.server'
local Items = require 'modules.items.server'

local Compat = {}
local usableItems = {}
local customInventories = {}

local function respond(cb, result)
	if cb then
		local ok, err = pcall(cb, result)
		if not ok then warn(('vorp_inventory compat callback errored: %s'):format(err)) end
	end

	return result
end

---@return OxInventory?
local function playerInventory(source)
	local inv = Inventory(tonumber(source) or source)
	return inv and inv.player and inv or nil
end

local function itemKg(item)
	return (item.weight or 0) / 1000
end

---@param durability number?
---@param item OxServerItem
local function getPercentage(durability, item)
	if not durability then return 100 end

	if durability > 100 then
		local degrade = (item.degrade or 1) * 60
		return math.max(0, math.floor(((durability - os.time()) * 100) / degrade))
	end

	return math.floor(durability)
end

local weaponIdCounter = os.time() % 100000 * 1000

local function nextWeaponId()
	weaponIdCounter += 1
	return weaponIdCounter
end

---Ensures a weapon slot has a stable numeric id.
---@param inv OxInventory
---@param slot SlotWithItem
---@return number
local function ensureWeaponId(inv, slot)
	if not slot.metadata.vorpId then
		slot.metadata.vorpId = nextWeaponId()
		inv.changed = true
	end

	return slot.metadata.vorpId
end

---@param inv OxInventory
---@param slot SlotWithItem
---@return table
local function toVorpItem(inv, slot)
	local item = Items(slot.name) or {}
	local metadata = slot.metadata or {}

	return {
		id = slot.slot,
		mainid = slot.slot,
		item = slot.name,
		name = slot.name,
		label = metadata.label or slot.label or item.label,
		desc = metadata.description or item.description or '',
		metadata = metadata,
		type = item.weapon and 'item_weapon' or 'item_standard',
		count = slot.count,
		limit = item.limit or (item.stack and 9999 or 1),
		canUse = true,
		group = item.category or 1,
		weight = (metadata.weight and metadata.weight / 1000) or itemKg(item),
		percentage = getPercentage(metadata.durability, item),
		isDegradable = item.degrade ~= nil,
	}
end

---@param inv OxInventory
---@param slot SlotWithItem
---@return table
local function toVorpWeapon(inv, slot)
	local item = Items(slot.name) or {}
	local metadata = slot.metadata or {}
	local ammo = {}
	local loaded = metadata.specialAmmo or (type(item.ammoname) == 'table' and item.ammoname[1] or item.ammoname)

	if loaded and (metadata.ammo or 0) > 0 then
		ammo[loaded:upper()] = metadata.ammo
	end

	return {
		id = ensureWeaponId(inv, slot),
		name = slot.name,
		label = metadata.label or item.label,
		custom_label = metadata.label,
		desc = metadata.description or item.description,
		custom_desc = metadata.description,
		serial_number = metadata.serial,
		ammo = ammo,
		used = inv.weapon == slot.slot,
		used2 = false,
		comps = metadata.vorpComps or {},
		components = metadata.components or {},
		propietary = inv.owner,
		charId = inv.owner,
		dropped = 0,
		slot = slot.slot,
		weight = itemKg(item),
	}
end

---@param inv OxInventory
---@param weaponId number
---@return SlotWithItem?
local function findWeapon(inv, weaponId)
	weaponId = tonumber(weaponId)

	for _, slot in pairs(inv.items) do
		if slot.metadata?.vorpId == weaponId then return slot end
	end

	-- fallback: slot number
	local slot = inv.items[weaponId]

	if slot and Items(slot.name)?.weapon then return slot end
end

---Weapon lookup for API functions that do not receive a player source.
---@param weaponId number
---@return OxInventory?, SlotWithItem?
local function findWeaponAnywhere(weaponId)
	weaponId = tonumber(weaponId)

	for _, playerId in ipairs(GetPlayers()) do
		local inv = playerInventory(playerId)

		if inv then
			for _, slot in pairs(inv.items) do
				if slot.metadata?.vorpId == weaponId then return inv, slot end
			end
		end
	end
end

local function normaliseWeaponName(name)
	if type(name) == 'number' then
		for itemName, item in pairs(Items()) do
			if item.weapon and item.hash == name then return itemName end
		end

		return
	end

	return name and tostring(name):upper()
end

-- VORP keeps thrown weapons as "ammo" of the weapon; in ox_inventory they are stackable weapon items
local thrownAmmo = {
	AMMO_DYNAMITE = 'WEAPON_THROWN_DYNAMITE',
	AMMO_DYNAMITE_VOLATILE = 'WEAPON_THROWN_DYNAMITE',
	AMMO_MOLOTOV = 'WEAPON_THROWN_MOLOTOV',
	AMMO_MOLOTOV_VOLATILE = 'WEAPON_THROWN_MOLOTOV',
	AMMO_THROWING_KNIVES = 'WEAPON_THROWN_THROWING_KNIVES',
	AMMO_TOMAHAWK = 'WEAPON_THROWN_TOMAHAWK',
	AMMO_POISONBOTTLE = 'WEAPON_THROWN_POISONBOTTLE',
	AMMO_BOLAS = 'WEAPON_THROWN_BOLAS',
	AMMO_BOLAS_HAWKMOTH = 'WEAPON_THROWN_BOLAS_HAWKMOTH',
	AMMO_BOLAS_INTERTWINED = 'WEAPON_THROWN_BOLAS_INTERTWINED',
	AMMO_BOLAS_IRONSPIKED = 'WEAPON_THROWN_BOLAS_IRONSPIKED',
	AMMO_MOONSHINEJUG_MP = 'WEAPON_MOONSHINEJUG_MP',
}

local function ammoItemName(bulletType)
	if not bulletType then return end

	local upper = tostring(bulletType):upper()

	return thrownAmmo[upper] or upper:lower()
end

-----------------------------------------------------------------------------------------------
-- Exports
-----------------------------------------------------------------------------------------------

local API = {}

---Registers `fn` as `exports.vorp_inventory:<name>`.
local function export(name, fn)
	API[name] = fn

	AddEventHandler(('__cfx_export_vorp_inventory_%s'):format(name), function(setCB)
		setCB(fn)
	end)
end

-- Items --------------------------------------------------------------------------------------

export('canCarryItem', function(source, itemName, amount, cb)
	local inv = playerInventory(source)
	return respond(cb, inv and Inventory.CanCarryItem(inv, itemName, tonumber(amount) or 1) or false)
end)

export('canCarryItems', function(source, amount, cb)
	local inv = playerInventory(source)
	if not inv then return respond(cb, false) end

	local hasSlot = Inventory.GetEmptySlot(inv) ~= nil
	return respond(cb, hasSlot and inv.weight < inv.maxWeight)
end)

export('getUserInventoryItems', function(source, cb)
	local inv = playerInventory(source)
	if not inv then return respond(cb, nil) end

	local items = {}

	for _, slot in pairs(inv.items) do
		if not Items(slot.name)?.weapon then
			items[#items + 1] = toVorpItem(inv, slot)
		end
	end

	return respond(cb, items)
end)

export('getItemCount', function(source, cb, itemName, metadata, percentage)
	local inv = playerInventory(source)
	return respond(cb, inv and Inventory.GetItemCount(inv, itemName, metadata) or 0)
end)

export('getItemDB', function(itemName, cb)
	local item = Items(itemName)
	if not item then return respond(cb, nil) end

	return respond(cb, {
		item = item.name,
		label = item.label,
		limit = item.limit or (item.stack and 9999 or 1),
		can_remove = item.noremove and 0 or 1,
		type = item.weapon and 'item_weapon' or 'item_standard',
		usable = (item.client or item.server or usableItems[item.name]) and 1 or 0,
		desc = item.description or '',
		metadata = {},
		weight = itemKg(item),
		group = item.category or 1,
	})
end)

local function getSlotItem(source, itemName, metadata, strict)
	local inv = playerInventory(source)
	if not inv then return end

	local slot = Inventory.GetSlotWithItem(inv, itemName, metadata, strict)
	return slot and toVorpItem(inv, slot)
end

export('getItem', function(source, itemName, cb, metadata, percentage)
	return respond(cb, getSlotItem(source, itemName, metadata, false))
end)

export('getItemByName', function(source, itemName, cb)
	return respond(cb, getSlotItem(source, itemName))
end)

export('getItemContainingMetadata', function(source, itemName, metadata, cb)
	return respond(cb, getSlotItem(source, itemName, metadata, false))
end)

export('getItemMatchingMetadata', function(source, itemName, metadata, cb)
	return respond(cb, getSlotItem(source, itemName, metadata, true))
end)

local function getItemByMainId(source, mainid, cb)
	local inv = playerInventory(source)
	local slot = inv and inv.items[tonumber(mainid)]
	return respond(cb, slot and toVorpItem(inv, slot) or nil)
end

export('getItemByMainId', getItemByMainId)
export('getItemById', getItemByMainId)

export('addItem', function(source, name, amount, metadata, cb, allow, degradation, percentage)
	local inv = playerInventory(source)
	if not inv then return respond(cb, false) end

	metadata = type(metadata) == 'table' and next(metadata) and metadata or nil

	if percentage and Items(name)?.durability then
		metadata = metadata or {}
		metadata.durability = percentage
	end

	local success = Inventory.AddItem(inv, name, tonumber(amount) or 1, metadata)
	return respond(cb, success and true or false)
end)

export('subItem', function(source, name, amount, metadata, cb, allow, percentage)
	local inv = playerInventory(source)
	if not inv then return respond(cb, false) end

	metadata = type(metadata) == 'table' and next(metadata) and metadata or nil

	local success = Inventory.RemoveItem(inv, name, tonumber(amount) or 1, metadata)
	return respond(cb, success and true or false)
end)

local function subItemID(source, id, cb, allow, amount)
	local inv = playerInventory(source)
	local slot = inv and inv.items[tonumber(id)]
	if not slot then return respond(cb, false) end

	local success = Inventory.RemoveItem(inv, slot.name, tonumber(amount) or 1, nil, slot.slot)
	return respond(cb, success and true or false)
end

export('subItemID', subItemID)
export('subItemById', subItemID)

export('setItemMetadata', function(source, itemId, metadata, amount, cb)
	local inv = playerInventory(source)
	local slot = inv and inv.items[tonumber(itemId)]
	if not slot or type(metadata) ~= 'table' then return respond(cb, false) end

	amount = tonumber(amount)

	if amount and amount < slot.count then
		-- split the stack: only `amount` items receive the new metadata
		if not Inventory.RemoveItem(inv, slot.name, amount, nil, slot.slot) then return respond(cb, false) end
		return respond(cb, Inventory.AddItem(inv, slot.name, amount, metadata) and true or false)
	end

	Inventory.SetMetadata(inv, slot.slot, metadata)
	return respond(cb, true)
end)

export('registerUsableItem', function(name, cb, resource)
	if not name then return end

	if usableItems[name] then
		warn(('item "%s" was registered as usable more than once (%s)'):format(name, resource or GetInvokingResource() or '?'))
	end

	if not Items(name) then
		warn(('item "%s" was registered as usable but does not exist in ox_inventory/data/items.lua'):format(name))
	end

	usableItems[name] = { cb = cb, resource = GetInvokingResource() }
end)

export('unRegisterUsableItem', function(name)
	if type(name) == 'table' then
		for _, v in pairs(name) do usableItems[v] = nil end
	else
		usableItems[name] = nil
	end
end)

-- remove usable callbacks of stopped resources (their function references are dead)
AddEventHandler('onResourceStop', function(resource)
	for name, data in pairs(usableItems) do
		if data.resource == resource then usableItems[name] = nil end
	end
end)

function Compat.hasUsableCallback(name)
	return usableItems[name] ~= nil
end

---Called by ox_inventory when a player uses an item that a VORP resource registered.
function Compat.useItem(source, itemName, data)
	local usable = usableItems[itemName]
	if not usable then return end

	local inv = playerInventory(source)
	local slot = inv and inv.items[data.slot]
	if not slot then return end

	local item = toVorpItem(inv, slot)

	if item.isDegradable and item.percentage <= 0 then
		return TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = locale('no_durability', item.label) })
	end

	local ok, err = pcall(usable.cb, { source = source, item = item })

	if not ok then
		warn(('usable item "%s" callback errored: %s'):format(itemName, err))
	end

	return ok
end

-- Weapons ------------------------------------------------------------------------------------

export('canCarryWeapons', function(source, amount, cb, weaponName)
	local inv = playerInventory(source)
	if not inv then return respond(cb, false) end

	weaponName = normaliseWeaponName(weaponName)

	if weaponName and Items(weaponName) then
		return respond(cb, Inventory.CanCarryItem(inv, weaponName, tonumber(amount) or 1) and true or false)
	end

	return respond(cb, Inventory.GetEmptySlot(inv) ~= nil)
end)

export('createWeapon', function(source, weaponName, ammo, components, comps, cb, wepId, customSerial, customLabel, customDesc)
	local inv = playerInventory(source)
	weaponName = normaliseWeaponName(weaponName)

	local weaponItem = weaponName and Items(weaponName)

	if not inv or not weaponItem?.weapon then
		return respond(cb, false)
	end

	-- thrown weapons stack; the VORP ammo amount becomes the item count
	if weaponItem.throwable then
		local count = 0

		if type(ammo) == 'table' then
			for _, amount in pairs(ammo) do count += tonumber(amount) or 0 end
		end

		return respond(cb, Inventory.AddItem(inv, weaponName, math.max(1, math.floor(count))) and true or false)
	end

	local metadata = {
		vorpId = tonumber(wepId) or nextWeaponId(),
		serial = customSerial,
		label = customLabel,
		description = customDesc,
		vorpComps = type(comps) == 'table' and comps or nil,
	}

	local success = Inventory.AddItem(inv, weaponName, 1, metadata)

	-- VORP loads ammo into the weapon; here the ammo is handed out as ammo items instead
	if success and type(ammo) == 'table' then
		for ammoType, count in pairs(ammo) do
			local ammoItem = ammoItemName(ammoType)

			if Items(ammoItem) and tonumber(count) and count > 0 then
				Inventory.AddItem(inv, ammoItem, math.floor(count))
			end
		end
	end

	return respond(cb, success and true or false)
end)

export('getUserInventoryWeapons', function(source, cb)
	local inv = playerInventory(source)
	if not inv then return respond(cb, {}) end

	local weapons = {}

	for _, slot in pairs(inv.items) do
		if Items(slot.name)?.weapon then
			weapons[#weapons + 1] = toVorpWeapon(inv, slot)
		end
	end

	return respond(cb, weapons)
end)

export('getUserWeapon', function(source, cb, weaponId)
	local inv = playerInventory(source)
	local slot = inv and findWeapon(inv, weaponId)
	return respond(cb, slot and toVorpWeapon(inv, slot) or nil)
end)

export('getWeaponBullets', function(source, weaponId, cb)
	local inv = playerInventory(source)
	local slot = inv and findWeapon(inv, weaponId)
	return respond(cb, slot and slot.metadata.ammo or 0)
end)

export('getWeaponComponents', function(source, weaponId, cb)
	local inv = playerInventory(source)
	local slot = inv and findWeapon(inv, weaponId)
	return respond(cb, slot and (slot.metadata.vorpComps or slot.metadata.components) or {})
end)

local function removeWeapon(source, weaponId, cb)
	local inv = playerInventory(source)
	local slot = inv and findWeapon(inv, weaponId)
	if not slot then return respond(cb, false) end

	return respond(cb, Inventory.RemoveItem(inv, slot.name, 1, nil, slot.slot) and true or false)
end

export('subWeapon', removeWeapon)
export('deleteWeapon', removeWeapon)

export('giveWeapon', function(source, weaponId, target, cb)
	local receiver = playerInventory(source)
	if not receiver then return respond(cb, false) end

	local giver, slot

	if target then
		giver = playerInventory(target)
		slot = giver and findWeapon(giver, weaponId)
	else
		giver, slot = findWeaponAnywhere(weaponId)
	end

	if not giver or not slot then return respond(cb, false) end
	if not Inventory.CanCarryItem(receiver, slot.name, 1, slot.metadata) then return respond(cb, false) end

	local metadata = table.clone(slot.metadata)

	if not Inventory.RemoveItem(giver, slot.name, 1, nil, slot.slot) then return respond(cb, false) end

	return respond(cb, Inventory.AddItem(receiver, slot.name, 1, metadata) and true or false)
end)

export('addBullets', function(source, bulletType, amount, cb)
	local inv = playerInventory(source)
	local name = ammoItemName(bulletType)
	if not inv or not Items(name) then return respond(cb, false) end

	return respond(cb, Inventory.AddItem(inv, name, tonumber(amount) or 1) and true or false)
end)

export('subBullets', function(weaponId, bulletType, amount, cb)
	local inv = findWeaponAnywhere(weaponId)
	local name = ammoItemName(bulletType)
	if not inv or not Items(name) then return respond(cb, false) end

	return respond(cb, Inventory.RemoveItem(inv, name, tonumber(amount) or 1) and true or false)
end)

export('getUserAmmo', function(source, cb)
	local inv = playerInventory(source)
	local ammo = {}

	if inv then
		for _, slot in pairs(inv.items) do
			if Items(slot.name)?.ammo then
				local key = slot.name:upper()
				ammo[key] = (ammo[key] or 0) + slot.count
			end
		end
	end

	return respond(cb, ammo)
end)

export('removeAllUserAmmo', function(source, cb)
	local inv = playerInventory(source)
	if not inv then return respond(cb, false) end

	for _, slot in pairs(inv.items) do
		if Items(slot.name)?.ammo then
			Inventory.RemoveItem(inv, slot.name, slot.count, nil, slot.slot)
		end
	end

	return respond(cb, true)
end)

local function setWeaponField(field)
	return function(weaponId, value, cb)
		local inv, slot = findWeaponAnywhere(weaponId)
		if not inv or not slot then return respond(cb, false) end

		local metadata = table.clone(slot.metadata)
		metadata[field] = value
		Inventory.SetMetadata(inv, slot.slot, metadata)

		return respond(cb, true)
	end
end

export('setWeaponCustomLabel', setWeaponField('label'))
export('setWeaponSerialNumber', setWeaponField('serial'))
export('setWeaponCustomDesc', setWeaponField('description'))

-- Custom inventories -------------------------------------------------------------------------

local function getCustom(id)
	return customInventories[id]
end

---@param id string
---@param owner? string | number
---@return OxInventory?
local function getCustomInventory(id, owner)
	local custom = getCustom(id)
	if not custom then return end

	if custom.shared then owner = nil end

	return Inventory({ id = id, owner = owner }, nil, true) or nil
end

export('registerInventory', function(data)
	if type(data) ~= 'table' or not data.id or customInventories[data.id] then return end

	local limit = tonumber(data.limit) or 50
	local slots = math.max(5, math.min(limit, GetConvarInt('inventory:vorpmaxcustomslots', 100)))
	local maxWeight = math.max(20000, limit * GetConvarInt('inventory:vorpcustomweightperitem', 1000))

	customInventories[data.id] = {
		id = data.id,
		name = data.name or data.id,
		limit = limit,
		acceptWeapons = data.acceptWeapons ~= false,
		shared = data.shared and true or false,
		ignoreItemStackLimit = data.ignoreItemStackLimit,
		whitelistItems = data.whitelistItems,
		whitelistWeapons = data.whitelistWeapons,
		UsePermissions = data.UsePermissions,
		UseBlackList = data.UseBlackList,
		itemLimits = {},
		weaponLimits = {},
		blacklist = {},
		permMove = {},
		permTake = {},
		charMove = {},
		charTake = {},
		webhook = data.webhook,
	}

	exports[shared.resource]:RegisterStash(data.id, data.name or data.id, slots, maxWeight, not data.shared and true or nil)

	return customInventories[data.id]
end)

export('removeInventory', function(id)
	customInventories[id] = nil
end)

export('isCustomInventoryRegistered', function(id, cb)
	return respond(cb, customInventories[id] ~= nil)
end)

export('getCustomInventoryData', function(id, cb)
	return respond(cb, customInventories[id])
end)

export('updateCustomInventoryData', function(id, data, cb)
	local custom = getCustom(id)
	if not custom or type(data) ~= 'table' then return respond(cb, false) end

	for k, v in pairs(data) do custom[k] = v end

	return respond(cb, true)
end)

export('updateCustomInventorySlots', function(id, slots)
	local custom = getCustom(id)
	if not custom then return end

	custom.limit = tonumber(slots) or custom.limit

	for _, inv in pairs(Inventory.GetInventories and Inventory.GetInventories('stash', true) or {}) do
		if type(inv) == 'table' and inv.dbId == id then
			Inventory.SetSlotCount(inv, math.max(5, math.min(custom.limit, GetConvarInt('inventory:vorpmaxcustomslots', 100))))
		end
	end
end)

export('getCustomInventorySlots', function(id, cb)
	local custom = getCustom(id)
	return respond(cb, custom and custom.limit or 0)
end)

export('setCustomInventoryItemLimit', function(id, itemName, limit)
	local custom = getCustom(id)
	if custom and itemName then custom.itemLimits[itemName] = tonumber(limit) end
end)

export('setCustomInventoryWeaponLimit', function(id, weaponName, limit)
	local custom = getCustom(id)
	if custom and weaponName then custom.weaponLimits[normaliseWeaponName(weaponName)] = tonumber(limit) end
end)

export('AddPermissionMoveToCustom', function(id, jobName, grade)
	local custom = getCustom(id)
	if custom and jobName then custom.permMove[jobName] = tonumber(grade) or 0 end
end)

export('AddPermissionTakeFromCustom', function(id, jobName, grade)
	local custom = getCustom(id)
	if custom and jobName then custom.permTake[jobName] = tonumber(grade) or 0 end
end)

export('AddCharIdPermissionMoveToCustom', function(id, charid, state)
	local custom = getCustom(id)
	if custom and charid then custom.charMove[tostring(charid)] = state ~= false or nil end
end)

export('AddCharIdPermissionTakeFromCustom', function(id, charid, state)
	local custom = getCustom(id)
	if custom and charid then custom.charTake[tostring(charid)] = state ~= false or nil end
end)

export('BlackListCustomAny', function(id, name)
	local custom = getCustom(id)
	if custom and name then custom.blacklist[name] = true end
end)

export('openInventory', function(source, id)
	if not id then
		return TriggerClientEvent('ox_inventory:openInventory', source)
	end

	local custom = getCustom(id)
	local inv = playerInventory(source)

	if not inv then return end

	if not custom then
		-- may be a plain ox stash
		return server.forceOpenInventory(source, 'stash', id)
	end

	return server.forceOpenInventory(source, 'stash', { id = id, owner = not custom.shared and inv.owner or nil })
end)

export('closeInventory', function(source, id)
	TriggerClientEvent('ox_inventory:closeInventory', source)
end)

export('openPlayerInventory', function(data, cb)
	if type(data) ~= 'table' or not data.source or not data.target then return respond(cb, false) end

	return respond(cb, server.forceOpenInventory(data.source, 'player', data.target) ~= nil)
end)

export('addItemsToCustomInventory', function(id, items, charid, cb, identifier)
	local inv = getCustomInventory(id, charid)
	if not inv or type(items) ~= 'table' then return respond(cb, false) end

	for _, data in pairs(items) do
		local name = data.name or data.item
		local amount = tonumber(data.amount or data.count) or 1

		if not name or not Inventory.AddItem(inv, name, amount, data.metadata) then
			return respond(cb, false)
		end
	end

	return respond(cb, true)
end)

export('addWeaponsToCustomInventory', function(id, weapons, charid, cb)
	local inv = getCustomInventory(id, charid)
	if not inv or type(weapons) ~= 'table' then return respond(cb, false) end

	for _, data in pairs(weapons) do
		local name = normaliseWeaponName(data.name)

		if not name or not Inventory.AddItem(inv, name, 1, {
				vorpId = nextWeaponId(),
				serial = data.serial_number or data.serial,
				label = data.custom_label or data.label,
				description = data.custom_desc,
			}) then
			return respond(cb, false)
		end
	end

	return respond(cb, true)
end)

export('getCustomInventoryItemCount', function(id, itemName, craftedId, cb, metadata)
	local inv = getCustomInventory(id)
	return respond(cb, inv and Inventory.GetItemCount(inv, itemName, metadata) or 0)
end)

export('getCustomInventoryWeaponCount', function(id, weaponName, cb)
	local inv = getCustomInventory(id)
	return respond(cb, inv and Inventory.GetItemCount(inv, normaliseWeaponName(weaponName)) or 0)
end)

export('removeItemFromCustomInventory', function(id, itemName, amount, craftedId, cb)
	local inv = getCustomInventory(id)
	if not inv then return respond(cb, false) end

	local slot = craftedId and inv.items[tonumber(craftedId)]

	return respond(cb, Inventory.RemoveItem(inv, slot and slot.name or itemName, tonumber(amount) or 1, nil, slot and slot.slot) and true or false)
end)

export('removeWeaponFromCustomInventory', function(id, weaponName, cb)
	local inv = getCustomInventory(id)
	return respond(cb, inv and Inventory.RemoveItem(inv, normaliseWeaponName(weaponName), 1) and true or false)
end)

export('removeCustomInventoryWeaponById', function(id, weaponId, cb)
	local inv = getCustomInventory(id)
	local slot = inv and findWeapon(inv, weaponId)
	return respond(cb, slot and Inventory.RemoveItem(inv, slot.name, 1, nil, slot.slot) and true or false)
end)

export('getCustomInventoryItems', function(id, cb)
	local inv = getCustomInventory(id)
	local items = {}

	if inv then
		for _, slot in pairs(inv.items) do
			if not Items(slot.name)?.weapon then items[#items + 1] = toVorpItem(inv, slot) end
		end
	end

	return respond(cb, items)
end)

export('getCustomInventoryWeapons', function(id, cb)
	local inv = getCustomInventory(id)
	local weapons = {}

	if inv then
		for _, slot in pairs(inv.items) do
			if Items(slot.name)?.weapon then weapons[#weapons + 1] = toVorpWeapon(inv, slot) end
		end
	end

	return respond(cb, weapons)
end)

-----------------------------------------------------------------------------------------------
-- Custom inventory rules (limits, black/whitelists, job & character permissions)
-----------------------------------------------------------------------------------------------

---@param invId string | number
---@return table?, OxInventory?
local function customFromInventoryId(invId)
	local inv = Inventory(invId)
	if not inv or inv.type ~= 'stash' then return end

	return customInventories[inv.dbId], inv
end

---@param player OxInventory
---@param jobs table<string, number>
---@param chars table<string, boolean>
local function hasPermission(player, jobs, chars)
	if chars[tostring(player.owner)] then return true end

	for job, grade in pairs(player.player.groups or {}) do
		if jobs[job] and grade >= jobs[job] then return true end
	end

	return false
end

CreateThread(function()
	exports[shared.resource]:registerHook('swapItems', function(payload)
		if payload.fromInventory == payload.toInventory then return end

		local player = playerInventory(payload.source)
		if not player then return end

		local item = type(payload.fromSlot) == 'table' and payload.fromSlot
		if not item then return end

		local toCustom, toInv = customFromInventoryId(payload.toInventory)
		local fromCustom = customFromInventoryId(payload.fromInventory)

		if toCustom then
			local itemData = Items(item.name)
			local isWeapon = itemData?.weapon

			if isWeapon and not toCustom.acceptWeapons then return false end
			if toCustom.UseBlackList and toCustom.blacklist[item.name] then return false end
			if toCustom.whitelistItems and not isWeapon and not toCustom.itemLimits[item.name] then return false end
			if toCustom.whitelistWeapons and isWeapon and not toCustom.weaponLimits[item.name] then return false end

			local limit = isWeapon and toCustom.weaponLimits[item.name] or toCustom.itemLimits[item.name]

			if limit and toInv and Inventory.GetItemCount(toInv, item.name) + (payload.count or 1) > limit then
				TriggerClientEvent('ox_lib:notify', payload.source, { type = 'error', description = locale('cannot_carry_limit_other', limit, itemData.label) })
				return false
			end

			if toCustom.UsePermissions and not hasPermission(player, toCustom.permMove, toCustom.charMove) then
				TriggerClientEvent('ox_lib:notify', payload.source, { type = 'error', description = locale('inventory_right_access') })
				return false
			end
		end

		if fromCustom and fromCustom.UsePermissions and not hasPermission(player, fromCustom.permTake, fromCustom.charTake) then
			TriggerClientEvent('ox_lib:notify', payload.source, { type = 'error', description = locale('inventory_right_access') })
			return false
		end
	end, {})
end)

-----------------------------------------------------------------------------------------------
-- Legacy API: exports.vorp_inventory:vorp_inventoryApi()
-----------------------------------------------------------------------------------------------

local legacy = {
	addItem = function(source, item, qty, metadata) return API.addItem(source, item, qty, metadata) end,
	subItem = function(source, item, qty, metadata) return API.subItem(source, item, qty, metadata) end,
	getItem = function(source, item, metadata) return API.getItem(source, item, nil, metadata) end,
	getItemByMainId = function(source, id) return API.getItemByMainId(source, id) end,
	getItemByName = function(source, item) return API.getItemByName(source, item) end,
	getItemContainingMetadata = function(source, item, metadata) return API.getItemContainingMetadata(source, item, metadata) end,
	getItemMatchingMetadata = function(source, item, metadata) return API.getItemMatchingMetadata(source, item, metadata) end,
	getItemCount = function(source, item, metadata) return API.getItemCount(source, nil, item, metadata) end,
	getDBItem = function(_, item) return API.getItemDB(item) end,
	setItemMetadata = function(source, id, metadata, amount) return API.setItemMetadata(source, id, metadata, amount) end,
	subItemID = function(source, id) return API.subItemID(source, id) end,
	canCarryItems = function(source, amount) return API.canCarryItems(source, amount) end,
	canCarryItem = function(source, item, amount) return API.canCarryItem(source, item, amount) end,
	RegisterUsableItem = function(item, cb) return API.registerUsableItem(item, cb) end,
	getUserInventory = function(source) return API.getUserInventoryItems(source) end,
	createWeapon = function(source, name, ammo, comps, compTints, serial, label, desc)
		return API.createWeapon(source, name, ammo, comps, compTints, nil, nil, serial, label, desc)
	end,
	subWeapon = function(source, id) return API.subWeapon(source, id) end,
	deletegun = function(source, id) return API.deleteWeapon(source, id) end,
	giveWeapon = function(source, id, target) return API.giveWeapon(source, id, target) end,
	canCarryWeapons = function(source, amount, cb, name) return API.canCarryWeapons(source, amount, cb, name) end,
	getcomps = function(source, id) return API.getWeaponComponents(source, id) end,
	getWeaponComponents = function(source, id) return API.getWeaponComponents(source, id) end,
	getWeaponBullets = function(source, id) return API.getWeaponBullets(source, id) end,
	getUserWeapons = function(source) return API.getUserInventoryWeapons(source) end,
	getUserWeapon = function(source, id) return API.getUserWeapon(source, nil, id) end,
	addBullets = function(source, _, ammoType, qty) return API.addBullets(source, ammoType, qty) end,
	subBullets = function(_, weaponId, ammoType, qty) return API.subBullets(weaponId, ammoType, qty) end,
	removeAllUserAmmo = function(source) return API.removeAllUserAmmo(source) end,
	registerInventory = function(id, name, limit, acceptWeapons, sharedInv, ignoreItemStackLimit, whitelistItems, usePermissions, useBlackList, whitelistWeapons)
		return API.registerInventory({
			id = id, name = name, limit = limit, acceptWeapons = acceptWeapons, shared = sharedInv,
			ignoreItemStackLimit = ignoreItemStackLimit, whitelistItems = whitelistItems,
			UsePermissions = usePermissions, UseBlackList = useBlackList, whitelistWeapons = whitelistWeapons,
		})
	end,
	removeInventory = function(id) return API.removeInventory(id) end,
	BlackListCustomAny = function(id, name) return API.BlackListCustomAny(id, name) end,
	AddPermissionMoveToCustom = function(...) return API.AddPermissionMoveToCustom(...) end,
	AddPermissionTakeFromCustom = function(...) return API.AddPermissionTakeFromCustom(...) end,
	setInventoryItemLimit = function(...) return API.setCustomInventoryItemLimit(...) end,
	setInventoryWeaponLimit = function(...) return API.setCustomInventoryWeaponLimit(...) end,
	updateCustomInventorySlots = function(...) return API.updateCustomInventorySlots(...) end,
	OpenInv = function(source, id) return API.openInventory(source, id) end,
	CloseInv = function(source, id) return API.closeInventory(source, id) end,
}

export('vorp_inventoryApi', function() return legacy end)

-----------------------------------------------------------------------------------------------
-- Legacy server events (TriggerEvent('vorpCore:addItem', source, item, qty, metadata, cb) ...)
-----------------------------------------------------------------------------------------------

local legacyEvents = {
	['vorpCore:addItem'] = function(source, item, qty, metadata, cb) API.addItem(source, item, qty, metadata, cb) end,
	['vorpCore:subItem'] = function(source, item, qty, metadata, cb) API.subItem(source, item, qty, metadata, cb) end,
	['vorpCore:getItem'] = function(source, item, cb, metadata) API.getItem(source, item, cb, metadata) end,
	['vorpCore:getItemCount'] = function(source, cb, item, metadata) API.getItemCount(source, cb, item, metadata) end,
	['vorpCore:getItemByMainId'] = function(source, id, cb) API.getItemByMainId(source, id, cb) end,
	['vorpCore:getItemByName'] = function(source, item, cb) API.getItemByName(source, item, cb) end,
	['vorpCore:getItemContainingMetadata'] = function(source, item, metadata, cb) API.getItemContainingMetadata(source, item, metadata, cb) end,
	['vorpCore:getItemMatchingMetadata'] = function(source, item, metadata, cb) API.getItemMatchingMetadata(source, item, metadata, cb) end,
	['vorpCore:setItemMetadata'] = function(source, id, metadata, amount, cb) API.setItemMetadata(source, id, metadata, amount, cb) end,
	['vorpCore:subItemID'] = function(source, id, cb) API.subItemID(source, id, cb) end,
	['vorpCore:canCarryItems'] = function(source, amount, cb) API.canCarryItems(source, amount, cb) end,
	['vorpCore:canCarryItem'] = function(source, item, amount, cb) API.canCarryItem(source, item, amount, cb) end,
	['vorpCore:getUserInventory'] = function(source, cb) API.getUserInventoryItems(source, cb) end,
	['vorpCore:registerUsableItem'] = function(item, cb) API.registerUsableItem(item, cb) end,
	['vorpCore:registerWeapon'] = function(source, name, ammo, comps, compTints, cb, serial, label, desc)
		API.createWeapon(source, name, ammo, comps, compTints, cb, nil, serial, label, desc)
	end,
	['vorpCore:subWeapon'] = function(source, id, cb) API.subWeapon(source, id, cb) end,
	['vorpCore:deletegun'] = function(source, id, cb) API.deleteWeapon(source, id, cb) end,
	['vorpCore:giveWeapon'] = function(source, id, target, cb) API.giveWeapon(source, id, target, cb) end,
	['vorpCore:canCarryWeapons'] = function(source, amount, cb, name) API.canCarryWeapons(source, amount, cb, name) end,
	['vorpCore:getcomps'] = function(source, id, cb) API.getWeaponComponents(source, id, cb) end,
	['vorpCore:getWeaponComponents'] = function(source, cb, id) API.getWeaponComponents(source, id, cb) end,
	['vorpCore:getWeaponBullets'] = function(source, cb, id) API.getWeaponBullets(source, id, cb) end,
	['vorpCore:getUserWeapons'] = function(source, cb) API.getUserInventoryWeapons(source, cb) end,
	['vorpCore:getUserWeapon'] = function(source, cb, id) API.getUserWeapon(source, cb, id) end,
	['vorpCore:addBullets'] = function(source, _, ammoType, qty) API.addBullets(source, ammoType, qty) end,
	['vorpCore:subBullets'] = function(_, weaponId, ammoType, qty) API.subBullets(weaponId, ammoType, qty) end,
	['vorpinventory:removeammo'] = function(source) API.removeAllUserAmmo(source) end,
	['vorpCore:registerInventory'] = function(data) API.registerInventory(data) end,
	['vorpCore:removeInventory'] = function(id) API.removeInventory(id) end,
	['vorpCore:setInventoryItemLimit'] = function(...) API.setCustomInventoryItemLimit(...) end,
	['vorpCore:setInventoryWeaponLimit'] = function(...) API.setCustomInventoryWeaponLimit(...) end,
	['vorp_inventory:Server:BlackListCustom'] = function(...) API.BlackListCustomAny(...) end,
	['vorp_inventory:Server:AddPermissionMoveToCustom'] = function(...) API.AddPermissionMoveToCustom(...) end,
	['vorp_inventory:Server:AddPermissionTakeFromCustom'] = function(...) API.AddPermissionTakeFromCustom(...) end,
	['vorp_inventory:Server:updateCustomInventorySlots'] = function(...) API.updateCustomInventorySlots(...) end,
	['vorpCore:openCustomInventory'] = function(source, id) API.openInventory(source, id) end,
	['vorpCore:closeCustomInventory'] = function(source, id) API.closeInventory(source, id) end,
}

for event, handler in pairs(legacyEvents) do
	-- server-only events: ignore anything triggered by clients
	AddEventHandler(event, function(...)
		if source and source ~= '' and tonumber(source) and tonumber(source) > 0 then return end
		handler(...)
	end)
end

Compat.API = API

return Compat
