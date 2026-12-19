local Items = require 'modules.items.server'
local started

local function Print(arg)
	print(('^3=================================================================\n^0%s\n^3=================================================================^0'):format(arg))
end

local function Upgrade()
	if started then
		return warn('Data is already being converted, please wait..')
	end

	started = true

	local trunk = MySQL.query.await('SELECT owner, name, data FROM ox_inventory WHERE name LIKE ?', {'trunk-%'})
	local glovebox = MySQL.query.await('SELECT owner, name, data FROM ox_inventory WHERE name LIKE ?', {'glovebox-%'})

	if trunk and glovebox then
		local vehicles = {}

		for _, v in pairs(trunk) do
			vehicles[v.owner] = vehicles[v.owner] or {}
			local subbedName = v.name:sub(7, #v.name)
			vehicles[v.owner][subbedName] = vehicles[v.owner][subbedName] or {trunk=v.data or '[]', glovebox='[]'}
		end

		for _, v in pairs(glovebox) do
			vehicles[v.owner] = vehicles[v.owner] or {}
			local subbedName = v.name:sub(10, #v.name)
			vehicles[v.owner][subbedName] = {trunk=vehicles[v.owner][subbedName].trunk ~= '[]' and vehicles[v.owner][subbedName].trunk or '[]', glovebox=vehicles[v.owner][subbedName].glovebox ~= '[]' and vehicles[v.owner][subbedName].glovebox or v.data or '[]'}
		end

		Print(('Moving ^3%s^0 trunks and ^3%s^0 gloveboxes to owned_vehicles table'):format(#trunk, #glovebox))
		local parameters = {}
		local count = 0

		for owner, v in pairs(vehicles) do
			for plate, v2 in pairs(v) do
				count += 1
				parameters[count] = {
					v2.trunk,
					v2.glovebox,
					plate,
					owner
				}
			end
		end

		MySQL.prepare.await('UPDATE owned_vehicles SET trunk = ?, glovebox = ? WHERE plate = ? AND owner = ?', parameters)
		MySQL.prepare.await('DELETE FROM ox_inventory WHERE name LIKE ? OR name LIKE ?', {'trunk-%', 'glovebox-%'})

		Print('Successfully converted trunks and gloveboxes')
	else
		Print('No inventories need to be converted')
	end

	started = false
end

local function GenerateText(num)
	local str
	repeat str = {}
		for i = 1, num do str[i] = string.char(math.random(65, 90)) end
		str = table.concat(str)
	until str ~= 'POL' and str ~= 'EMS'
	return str
end

local function GenerateSerial(text)
	if text and text:len() > 3 then
		return text
	end

	return ('%s%s%s'):format(math.random(100000,999999), text == nil and GenerateText(3) or text, math.random(100000,999999))
end

local function ConvertESX()
	if started then
		return warn('Data is already being converted, please wait..')
	end

	local users = MySQL.query.await('SELECT identifier, inventory, loadout, accounts FROM users')

	if not users then return end

	started = true
	local total = #users
	local count = 0
	local parameters = {}

	Print(('Converting %s user inventories to new data format'):format(total))

	for i = 1, total do
		count += 1
		local inventory, slot = {}, 0
		local items = users[i].inventory and json.decode(users[i].inventory) or {}
		local accounts = users[i].accounts and json.decode(users[i].accounts) or {}
		local loadout = users[i].loadout and json.decode(users[i].loadout) or {}

		for k, v in pairs(accounts) do
			if type(v) == 'table' then break end
			if server.accounts[k] and Items(k) and v > 0 then
				slot += 1
				inventory[slot] = {slot=slot, name=k, count=v}
			end
		end

		for k in pairs(loadout) do
			local item = Items(k)
			if item then
				slot += 1
				inventory[slot] = {slot=slot, name=k, count=1, metadata = {durability=100}}
				if item.ammoname then
					inventory[slot].metadata.ammo = 0
					inventory[slot].metadata.components = {}
					inventory[slot].metadata.serial = GenerateSerial()
				end
			end
		end

		for k, v in pairs(items) do
			if type(v) == 'table' then break end
			if Items(k) and v > 0 then
				slot += 1
				inventory[slot] = {slot=slot, name=k, count=v}
			end
		end

		parameters[count] = {json.encode(inventory), users[i].identifier}
	end

	MySQL.prepare.await('UPDATE users SET inventory = ? WHERE identifier = ?', parameters)
	Print('Successfully converted user inventories')
	started = false
end

local function Convert_Old_ESX_Property()
	if started then
		return warn('Data is already being converted, please wait..')
	end

	local inventories = MySQL.query.await('select distinct owner from ( select owner from addon_inventory_items WHERE inventory_name = "property" union all select owner from datastore_data WHERE NAME = "property" union all select owner from addon_account_data WHERE account_name = "property_black_money") a ')

	if not inventories then return end

	started = true
	local total = #inventories
	local count = 0
	local parameters = {}

	Print(('Converting %s user property inventories to new data format'):format(total))

	for i = 1, #inventories do
		count += 1
		local inventory, slot = {}, 0

		local addoninventory = MySQL.query.await('SELECT name,count FROM addon_inventory_items WHERE owner = ? AND inventory_name = "property"', {inventories[i].owner})

		for k,v in pairs(addoninventory) do
			if Items(v.name) and v.count > 0 then
				slot += 1
				inventory[slot] = {slot=slot, name=v.name, count=v.count}
			end
		end

		local addonaccount = MySQL.query.await('SELECT money FROM addon_account_data WHERE owner = ? AND account_name = "property_black_money"', {inventories[i].owner})

		for k,v in pairs(addonaccount) do
			if v.money > 0 then
				slot += 1
				inventory[slot] = {slot=slot, name="black_money", count=v.money}
			end
		end

		local datastore = MySQL.query.await('SELECT data FROM datastore_data WHERE owner = ? AND name = "property"', {inventories[i].owner})

		for k,v in pairs(datastore) do
			local obj = json.decode(v['data'])
			if obj then
				for b = 1, #obj['weapons'] do
					local item = Items(obj['weapons'][b].name)
					if item then
						slot += 1
						inventory[slot] = {slot=slot, name=obj['weapons'][b].name, count=1, metadata = {durability=100}}
						if item.ammoname then
							inventory[slot].metadata.ammo = obj['weapons'][b].ammo
							inventory[slot].metadata.components = {}
							inventory[slot].metadata.serial = GenerateSerial()
						end
					end
				end
			end
		end
		parameters[count] = {inventories[i].owner,"property"..inventories[i].owner,json.encode(inventory,{indent=false})}
	end
	MySQL.prepare.await('INSERT INTO ox_inventory (owner,name,data) VALUES (?,?,?)', parameters)
	Print('Successfully converted user property inventories')
	started = false
end

-----------------------------------------------------------------------------------------------
-- VORP -> ox_inventory (RedM)
-- Reads vorp_inventory's tables (character_inventories, items_crafted, items, loadout and
-- characters.ammo) and writes one ox_inventory JSON per character into the column set by
-- `inventory:vorpcolumn` (default `characters.ox_inventory`).
-- Only characters whose ox_inventory column is still empty are converted, so the command
-- can be run again safely. VORP's own tables are left untouched.
-----------------------------------------------------------------------------------------------

-- VORP keeps thrown weapons as ammo; in ox_inventory they are stackable weapon items
local vorpThrownAmmo = {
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

local function decodeJson(value)
	if type(value) == 'table' then return value end
	if type(value) ~= 'string' or value == '' then return {} end

	local ok, result = pcall(json.decode, value)
	return ok and type(result) == 'table' and result or {}
end

local function sameMetadata(a, b)
	if a == b then return true end
	if type(a) ~= 'table' or type(b) ~= 'table' then return false end

	for k, v in pairs(a) do
		if not sameMetadata(v, b[k]) then return false end
	end

	for k in pairs(b) do
		if a[k] == nil then return false end
	end

	return true
end

---VORP metadata uses a few keys that mean something else in ox_inventory.
local function cleanMetadata(metadata)
	metadata = decodeJson(metadata)
	metadata.weight = nil
	metadata.degradation = nil
	metadata.percentage = nil

	return next(metadata) and metadata or nil
end

local function newCharacterInventory()
	return { slots = {}, used = 0, skipped = {} }
end

local function addConverted(inv, name, count, metadata)
	count = math.floor(tonumber(count) or 0)
	if count < 1 then return end

	local item = Items(name)

	if not item then
		inv.skipped[name] = (inv.skipped[name] or 0) + count
		return
	end

	if item.stack then
		for i = 1, inv.used do
			local slot = inv.slots[i]

			if slot.name == name and sameMetadata(slot.metadata, metadata) then
				slot.count += count
				return
			end
		end
	end

	local copies = item.stack and 1 or count

	for _ = 1, copies do
		if inv.used >= shared.playerslots then
			inv.skipped[name] = (inv.skipped[name] or 0) + (item.stack and count or 1)
		else
			inv.used += 1
			inv.slots[inv.used] = {
				slot = inv.used,
				name = name,
				count = item.stack and count or 1,
				metadata = metadata and table.clone(metadata) or nil,
			}
		end
	end
end

local function addVorpAmmo(inv, ammo)
	for ammoType, amount in pairs(decodeJson(ammo)) do
		local upper = tostring(ammoType):upper()
		addConverted(inv, vorpThrownAmmo[upper] or upper:lower(), amount)
	end
end

local function queryVorpItems()
	-- current vorp_inventory: items_crafted.item_id -> items.id
	local ok, result = pcall(MySQL.query.await, [[
		SELECT ci.character_id, ci.amount, ic.metadata, i.item AS name
		FROM character_inventories ci
		JOIN items_crafted ic ON ic.id = ci.item_crafted_id
		LEFT JOIN items i ON i.id = ic.item_id
		WHERE ci.inventory_type = 'default']])

	if ok and result then return result end

	-- older vorp_inventory: item name stored on character_inventories
	ok, result = pcall(MySQL.query.await, [[
		SELECT ci.character_id, ci.amount, ic.metadata, ci.item_name AS name
		FROM character_inventories ci
		JOIN items_crafted ic ON ic.id = ci.item_crafted_id
		WHERE ci.inventory_type = 'default']])

	return ok and result or nil
end

local function ConvertVORP()
	if started then
		return warn('Data is already being converted, please wait..')
	end

	if GetNumPlayerIndices() > 0 then
		return warn('Please make sure no players are online before converting VORP inventories.')
	end

	local column = GetConvar('inventory:vorpcolumn', 'ox_inventory')
	local characters = MySQL.query.await(('SELECT charidentifier, ammo, `%s` AS oxinv FROM characters'):format(column))

	if not characters then
		return warn(('Could not read characters.%s - start ox_inventory once with inventory:framework "vorp" first.'):format(column))
	end

	started = true

	local inventories = {}
	local pending = 0

	for i = 1, #characters do
		local row = characters[i]
		local existing = row.oxinv

		if not existing or existing == '' or existing == '[]' then
			inventories[row.charidentifier] = newCharacterInventory()
			pending += 1
		end
	end

	Print(('Converting ^3%s^0 VORP character inventories (characters that already have ox_inventory data are skipped)'):format(pending))

	local items = queryVorpItems()

	if not items then
		started = false
		return warn('Could not read vorp_inventory tables (character_inventories / items_crafted / items).')
	end

	for i = 1, #items do
		local row = items[i]
		local inv = inventories[row.character_id]

		if inv and row.name then
			addConverted(inv, row.name, row.amount, cleanMetadata(row.metadata))
		end
	end

	local weapons = MySQL.query.await('SELECT * FROM loadout') or {}

	for i = 1, #weapons do
		local row = weapons[i]
		local inv = inventories[row.charidentifier]
		local inDefault = (row.curr_inv == nil or row.curr_inv == 'default') and (tonumber(row.dropped) or 0) == 0

		if inv and inDefault and row.name then
			local name = tostring(row.name):upper()
			local item = Items(name)

			if item and item.weapon and item.throwable then
				local amount = 0

				for _, count in pairs(decodeJson(row.ammo)) do
					amount += tonumber(count) or 0
				end

				addConverted(inv, name, math.max(1, amount))
			elseif item and item.weapon then
				local metadata = { durability = 100 }

				if item.ammoname then
					metadata.ammo = 0
					metadata.components = {}
					metadata.serial = GenerateSerial(row.serial_number ~= '' and row.serial_number or nil)
				end

				if row.custom_label and row.custom_label ~= '' then
					metadata.label = row.custom_label
				end

				if row.custom_desc and row.custom_desc ~= '' then
					metadata.description = row.custom_desc
				end

				addConverted(inv, name, 1, metadata)
				-- ammo that was loaded / carried with the weapon goes back into the pockets
				addVorpAmmo(inv, row.ammo)
			else
				inv.skipped[name] = (inv.skipped[name] or 0) + 1
			end
		end
	end

	for i = 1, #characters do
		local inv = inventories[characters[i].charidentifier]

		if inv then
			addVorpAmmo(inv, characters[i].ammo)
		end
	end

	local parameters = {}
	local skippedTotal = {}

	for charId, inv in pairs(inventories) do
		parameters[#parameters + 1] = { json.encode(inv.slots), charId }

		for name, count in pairs(inv.skipped) do
			skippedTotal[name] = (skippedTotal[name] or 0) + count
		end
	end

	if #parameters > 0 then
		MySQL.prepare.await(('UPDATE characters SET `%s` = ? WHERE charidentifier = ?'):format(column), parameters)
	end

	if next(skippedTotal) then
		local list = {}

		for name, count in pairs(skippedTotal) do
			list[#list + 1] = ('%s x%s'):format(name, count)
		end

		table.sort(list)
		Print(('Skipped (unknown item or no free slot):\n%s'):format(table.concat(list, '\n')))
	end

	Print(('Successfully converted ^3%s^0 VORP character inventories'):format(#parameters))
	started = false
end

return {
	linden = Upgrade,
	esx = ConvertESX,
	esxproperty = Convert_Old_ESX_Property,
	vorp = ConvertVORP,
}
