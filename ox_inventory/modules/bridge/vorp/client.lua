-- VORP bridge (client) + client-side vorp_inventory compatibility

local Weapon = require 'modules.weapon.client'
local Items = require 'modules.items.client'

RegisterNetEvent('ox_inventory:vorpGroups', function(groups)
	if source == '' then return end
	client.setPlayerData('groups', groups)
end)

RegisterNetEvent('ox_inventory:vorpLogout', function()
	if source == '' then return end
	client.onLogout()
end)

-- death / respawn (vorp_core)
AddEventHandler('vorp_core:Client:OnPlayerDeath', function()
	PlayerData.dead = true
	OnPlayerData('dead', true)
end)

RegisterNetEvent('vorp_core:Client:OnPlayerRespawn', function()
	PlayerData.dead = false
	OnPlayerData('dead', false)
end)

AddEventHandler('vorp:PlayerForceRespawn', function()
	PlayerData.dead = false
	OnPlayerData('dead', false)
end)

---Hunger / thirst for vorp_metabolism and compatible metabolism resources.
---Values use the metabolism scale (1000 = full), e.g. status = { hunger = 250, thirst = 100 }.
---@diagnostic disable-next-line: duplicate-set-field
function client.setPlayerStatus(values)
	for name, value in pairs(values) do
		-- ESX style values (e.g. 200000 out of 1000000) are converted to the 0-1000 scale
		if value > 1000 or value < -1000 then
			value = math.floor(value / 1000)
		end

		local metabolismName = name:sub(1, 1):upper() .. name:sub(2)

		TriggerEvent('vorpmetabolism:changeValue', metabolismName, value)
		TriggerEvent('ox_inventory:status', name, value)
	end
end

-----------------------------------------------------------------------------------------------
-- exports.vorp_inventory (client)
-----------------------------------------------------------------------------------------------

local function export(name, fn)
	AddEventHandler(('__cfx_export_vorp_inventory_%s'):format(name), function(setCB)
		setCB(fn)
	end)
end

local function weaponByHash(hash)
	if type(hash) == 'string' then
		return Items[hash:upper()]
	end

	for _, item in pairs(Items) do
		if item.weapon and item.hash == hash then return item end
	end
end

local function toVorpItem(slot)
	local item = Items[slot.name] or {}
	local metadata = slot.metadata or {}

	return {
		id = slot.slot,
		name = slot.name,
		label = metadata.label or slot.label or item.label,
		desc = metadata.description or item.description,
		metadata = metadata,
		count = slot.count,
		type = item.weapon and 'item_weapon' or 'item_standard',
		weight = (slot.weight or 0) / 1000,
	}
end

export('closeInventory', function() client.closeInventory() end)
export('openInventory', function() client.openInventory() end)

export('getInventoryItems', function()
	local items = {}

	for _, slot in pairs(PlayerData.inventory or {}) do
		if not Items[slot.name]?.weapon then items[#items + 1] = toVorpItem(slot) end
	end

	return items
end)

export('getInventoryItem', function(name)
	for _, slot in pairs(PlayerData.inventory or {}) do
		if slot.name == name then return toVorpItem(slot) end
	end
end)

export('getServerItem', function(data)
	local name = type(data) == 'table' and (data.item or data.name) or data
	local item = Items[name]

	return item and { item = item.name, label = item.label, desc = item.description, weight = (item.weight or 0) / 1000 }
end)

export('getWeaponDefaultWeight', function(hash)
	local item = weaponByHash(hash)
	return item and (item.weight or 0) / 1000 or 0
end)

export('getWeaponDefaultDesc', function(hash)
	local item = weaponByHash(hash)
	return item and item.description or ''
end)

export('getWeaponDefaultLabel', function(hash)
	local item = weaponByHash(hash)
	return item and item.label or ''
end)

export('getWeaponName', function(hash)
	local item = weaponByHash(hash)
	return item and item.name
end)

export('getWeaponsDefaultData', function(request)
	local item = weaponByHash(request)
	return item and { Name = item.label, HashName = item.name, Desc = item.description, Weight = (item.weight or 0) / 1000 }
end)

export('getWeaponAmmoTypes', function(group)
	local result = {}

	for _, item in pairs(Items) do
		if item.weapon and item.ammoname and (not group or GetWeapontypeGroup(item.hash) == (type(group) == 'string' and joaat(group) or group)) then
			for _, ammo in ipairs(type(item.ammoname) == 'table' and item.ammoname or { item.ammoname }) do
				result[ammo:upper()] = Items[ammo]?.label or ammo
			end
		end
	end

	return result
end)

export('getAmmoLabel', function(ammo)
	local item = Items[tostring(ammo):lower()]
	return item and item.label or ammo
end)

export('useItem', function(name)
	for slotId, slot in pairs(PlayerData.inventory or {}) do
		if slot.name == name then return exports[shared.resource]:useSlot(slotId) end
	end
end)

export('useWeapon', function(name)
	name = type(name) == 'string' and name:upper() or (weaponByHash(name) or {}).name

	for slotId, slot in pairs(PlayerData.inventory or {}) do
		if slot.name == name then return exports[shared.resource]:useSlot(slotId) end
	end
end)

-- vorp_inventory client events used by other resources
local function closeInv() client.closeInventory() end

AddEventHandler('vorp_inventory:CloseInv', closeInv)
RegisterNetEvent('vorp_inventory:CloseCustomInv', closeInv)
RegisterNetEvent('vorp_inventory:OpenInv', function() client.openInventory() end)

local function blockInventory(state)
	client.player:set('invBusy', state and true or false)

	if state then client.closeInventory() end
end

AddEventHandler('vorp_inventory:Client:DisableInventory', blockInventory)
AddEventHandler('vorp_inventory:blockInventory', blockInventory)

-- remove ammo from the ped / disarm when other VORP scripts ask for it
AddEventHandler('vorp_inventory:Client:Disarm', function()
	TriggerEvent('ox_inventory:disarm', true)
end)

Weapon.vorp = true
