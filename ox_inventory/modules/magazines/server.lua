if not lib then return end

---Magazine fuellen, leeren und in die Waffe stecken.
local Magazines = require 'modules.magazines.shared'
local Items = require 'modules.items.server'
local Inventory = require 'modules.inventory.server'
local Drops = require 'modules.drops.server'

local cfg = Magazines.cfg
local activeSlots = Inventory.ActiveSlots

---@param inventory OxInventory
---@param slots number[]
local function sync(inventory, slots)
	local items = {}

	for i = 1, #slots do
		items[i] = { item = inventory.items[slots[i]] or { slot = slots[i] }, inventory = inventory.id }
	end

	inventory.changed = true
	inventory:syncSlotsWithClients(items, true)

	if server.syncInventory then server.syncInventory(inventory) end
end

---Nimmt Stueck aus einem Slot, ohne auf gleiche Metadaten angewiesen zu sein.
---@param inventory OxInventory
---@param slot number
---@param count number
local function take(inventory, slot, count)
	local slotData = inventory.items[slot]
	local item = Items(slotData.name)

	inventory.weight -= slotData.weight

	if slotData.count > count then
		slotData.count -= count
		slotData.weight = Inventory.SlotWeight(item, slotData)
		inventory.weight += slotData.weight
	else
		inventory.items[slot] = nil
	end
end

---@param inventory OxInventory
---@param name string
---@param metadata table
---@return number? slot
local function findSlot(inventory, name, metadata)
	local empty

	for i = 1, inventory.slots do
		local slotData = inventory.items[i]

		if not slotData then
			empty = empty or i
		elseif slotData.name == name and table.matches(slotData.metadata, metadata) then
			return i
		end
	end

	return empty
end

---@param inventory OxInventory
---@param name string
---@param count number
---@param metadata table
---@param slot number
local function put(inventory, name, count, metadata, slot)
	local item = Items(name)
	local slotData = inventory.items[slot]

	if slotData then
		inventory.weight -= slotData.weight
		slotData.count += count
	else
		slotData = {
			name = name, label = item.label, slot = slot, count = count, description = item.description,
			metadata = metadata, stack = item.stack, close = item.close,
		}
		inventory.items[slot] = slotData
	end

	slotData.weight = Inventory.SlotWeight(item, slotData)
	inventory.weight += slotData.weight
end

---Lose Patronen ohne Sonderart.
---@param inventory OxInventory
---@param ammo string
---@return number total, number[] slots
local function looseAmmo(inventory, ammo)
	local total, slots = 0, {}

	for slot, slotData in pairs(inventory.items) do
		if slotData.name == ammo and not slotData.metadata.type then
			total += slotData.count
			slots[#slots + 1] = slot
		end
	end

	table.sort(slots)

	return total, slots
end

---Sperrt Slots, solange sie veraendert werden.
---@param inventory OxInventory
---@param slots number[]
---@return boolean
local function locked(inventory, slots)
	for i = 1, #slots do
		if activeSlots[('%s:%s'):format(inventory.id, slots[i])] then return true end
	end

	return false
end

local function isCount(value)
	return type(value) == 'number' and value >= 1 and value % 1 == 0
end

---@param source number
---@param slot number Slot mit dem Magazin
---@param bullets number Patronen pro Magazin
---@param amount number so viele Magazine aus dem Stapel
lib.callback.register('ox_inventory:fillMagazine', function(source, slot, bullets, amount)
	local inventory = Inventory(source)

	if not inventory?.player or not isCount(bullets) or not isCount(amount) then return false end

	local slotData = inventory.items[slot]
	local magazine = Magazines.get(slotData?.name)

	if not magazine or slotData.count < amount then return false, 'Das Magazin ist nicht mehr da.' end

	local filled = (slotData.metadata.ammo or 0) + bullets

	if filled > magazine.size then return false, 'So viele Patronen passen nicht hinein.' end

	local available, ammoSlots = looseAmmo(inventory, magazine.ammo)
	local needed = bullets * amount

	if available < needed then return false, 'Du hast nicht genug Patronen.' end
	if locked(inventory, { slot }) or locked(inventory, ammoSlots) then return false end

	local name = slotData.name
	local metadata = Magazines.metadata(name, filled)
	local changed = { slot }

	-- Erst die Patronen heraus: Dadurch kann ein Slot frei werden
	local removed = {}

	for i = 1, #ammoSlots do
		if needed <= 0 then break end

		local ammoSlot = ammoSlots[i]
		local count = math.min(inventory.items[ammoSlot].count, needed)

		removed[i] = { slot = ammoSlot, count = count }
		take(inventory, ammoSlot, count)
		changed[#changed + 1] = ammoSlot
		needed -= count
	end

	take(inventory, slot, amount)

	local target = findSlot(inventory, name, metadata)

	if not target then
		-- Kein Platz fuer einen zweiten Stapel: alles zuruecklegen
		put(inventory, name, amount, Magazines.metadata(name, filled - bullets), slot)

		for i = 1, #removed do put(inventory, magazine.ammo, removed[i].count, {}, removed[i].slot) end

		sync(inventory, changed)
		return false, 'Du brauchst einen freien Slot.'
	end

	put(inventory, name, amount, metadata, target)
	changed[#changed + 1] = target
	sync(inventory, changed)

	return true, metadata.label
end)

---Patronen wieder herausnehmen.
---@param source number
---@param slot number
---@param amount number
local function unload(source, slot, amount)
	local inventory = Inventory(source)

	if not inventory?.player or not isCount(amount) then return false end

	local slotData = inventory.items[slot]
	local magazine = Magazines.get(slotData?.name)
	local ammo = slotData and slotData.metadata.ammo or 0

	if not magazine or ammo < 1 or slotData.count < amount or locked(inventory, { slot }) then return false end

	local name = slotData.name
	local metadata = Magazines.metadata(name, 0)

	take(inventory, slot, amount)

	local target = findSlot(inventory, name, metadata)

	if target then put(inventory, name, amount, metadata, target) end

	local ammoSlot = target and findSlot(inventory, magazine.ammo, {})

	if not ammoSlot or locked(inventory, { target, ammoSlot }) then
		if target then take(inventory, target, amount) end

		put(inventory, name, amount, Magazines.metadata(name, ammo), slot)
		return false, 'Du brauchst einen freien Slot.'
	end

	put(inventory, magazine.ammo, ammo * amount, {}, ammoSlot)
	sync(inventory, { slot, target, ammoSlot })

	return true
end

lib.callback.register('ox_inventory:emptyMagazine', unload)

---Das vollste passende Magazin.
---@param inventory OxInventory
---@param weapon string
---@return number? slot
local function bestMagazine(inventory, weapon)
	local best, bestAmmo = nil, 0

	for slot, slotData in pairs(inventory.items) do
		if Magazines.get(slotData.name) and Magazines.fits(weapon, slotData.name) then
			local ammo = slotData.metadata.ammo or 0

			if ammo > bestAmmo or best and ammo == bestAmmo and slot < best then best, bestAmmo = slot, ammo end
		end
	end

	return best
end

---Magazin wechseln. Das alte faellt auf den Boden (oder zurueck ins Inventar).
---@param source number
---@param slot number? bestimmtes Magazin, sonst das vollste
---@param motion table? wo das alte Magazin herunterfaellt
---@param current number? Schuss, die laut Client noch in der Waffe sind
lib.callback.register('ox_inventory:reloadMagazine', function(source, slot, motion, current)
	local inventory = Inventory(source)

	if not inventory?.player or not inventory.weapon then return false end

	local weapon = inventory.items[inventory.weapon]
	local weaponItem = weapon and Items(weapon.name)

	if not weaponItem?.weapon or not Magazines.forWeapon(weapon.name) then return false end
	if (weapon.metadata.durability or 0) <= 0 then return false end

	local explicit = slot ~= nil

	slot = slot or bestMagazine(inventory, weapon.name)

	local slotData = slot and inventory.items[slot]

	if not slotData or not Magazines.fits(weapon.name, slotData.name) then
		return false, 'Du hast kein passendes Magazin.'
	end

	local ammo = slotData.metadata.ammo or 0

	if ammo < 1 then return false, 'Deine Magazine sind leer.' end
	if locked(inventory, { slot, inventory.weapon }) then return false end

	-- Der letzte Schuss kann noch unterwegs sein. Es duerfen nie mehr Patronen werden.
	local left = weapon.metadata.ammo or 0

	if type(current) == 'number' and current >= 0 and current < left then left = math.floor(current) end

	local oldName = Magazines.inserted(weapon.name, weapon.metadata)

	-- R-Taste: nur wechseln, wenn das neue Magazin voller ist
	if not explicit and ammo <= left then return false, 'Du hast kein volleres Magazin.' end

	local newName = slotData.name

	take(inventory, slot, 1)

	local changed = { slot, inventory.weapon }
	local eject

	if oldName and (left > 0 or cfg.dropEmpty or not cfg.dropOnReload) then
		local metadata = Magazines.metadata(oldName, left)
		local onGround = cfg.dropOnReload and motion and GetVehiclePedIsIn(GetPlayerPed(source), false) == 0

		if not onGround then
			local target = findSlot(inventory, oldName, metadata)

			if target then
				put(inventory, oldName, 1, metadata, target)
				changed[#changed + 1] = target
			else
				onGround = true
			end
		end

		if onGround then eject = { name = oldName, metadata = metadata } end
	end

	inventory.weight -= weapon.weight
	weapon.metadata.magazine = newName
	weapon.metadata.ammo = ammo
	weapon.metadata.specialAmmo = nil
	weapon.weight = Inventory.SlotWeight(weaponItem, weapon)
	inventory.weight += weapon.weight

	sync(inventory, changed)

	if eject then Drops.create(source, eject.name, 1, eject.metadata, motion) end

	return ammo
end)

---Magazin aus der Waffe ins Inventar.
---@param inventory OxInventory
---@param slot number
---@return boolean
function Magazines.eject(inventory, slot)
	local weapon = inventory.items[slot]
	local name = Magazines.inserted(weapon.name, weapon.metadata)

	if not name or locked(inventory, { slot }) then return false end

	local metadata = Magazines.metadata(name, weapon.metadata.ammo)
	local target = findSlot(inventory, name, metadata)

	if not target or locked(inventory, { target }) then return false end

	inventory.weight -= weapon.weight
	weapon.metadata.ammo = 0
	weapon.metadata.magazine = nil
	weapon.weight = Inventory.SlotWeight(Items(weapon.name), weapon)
	inventory.weight += weapon.weight

	put(inventory, name, 1, metadata, target)
	sync(inventory, { slot, target })

	return true
end

Magazines.unload = unload

return Magazines
