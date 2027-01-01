if not lib then return end

---Items auf dem Boden: ablegen, aus dem Auto werfen, aufheben, leere Becher.
---Der Server entscheidet ueber Items und Besitz, die Props fallen lokal bei jedem Client.
local Drops = {}

local Shared = require 'modules.drops.shared'
local Items = require 'modules.items.server'
local Inventory = require 'modules.inventory.server'
local Backpack = require 'modules.backpack.server'
local TriggerEventHooks = require 'modules.hooks.server'
local Throwing = require 'modules.throwing.shared'
local MoneyBags = require 'modules.moneybags.shared'

local cfg = Shared.cfg
local activeSlots = Inventory.ActiveSlots

---Leere Becher und anderer Abfall (kein Inventar dahinter)
---@type table<string, table>
local Litter = {}

---Wer darf fuer welches Prop noch die Endposition melden? Ohne source (oder nach Ablauf) jeder in der Naehe.
---@type table<string, { source?: number, start: vector3, expires: number, thrown: boolean, rejected?: number }>
local settling = {}

local cooldowns = {}

local MAX_SPEED = 95.0     -- m/s, schneller faehrt kein Auto
local MAX_TRAVEL = 350.0   -- Meter zwischen Wurf und Endposition
local SETTLE_TIME = 30000

---@param source number
---@param key string
---@param ms number
local function onCooldown(source, key, ms)
	local now = GetGameTimer()
	local list = cooldowns[source]

	if not list then
		list = {}
		cooldowns[source] = list
	end

	if list[key] and now - list[key] < ms then return true end

	list[key] = now
	return false
end

AddEventHandler('playerDropped', function()
	cooldowns[source] = nil

	-- Verbindung weg, bevor das Prop lag: Dann meldet ein anderer die Endposition
	for _, pending in pairs(settling) do
		if pending.source == source then pending.source = nil end
	end
end)

---@param name string?
---@param prop any Eintrag aus data/itemprops.lua laut Client
---@return number? prop nil bei Unsinn und bei allem ohne Eintrag (Waffen, Taschen)
local function checkProp(name, prop)
	local candidates = name and Shared.candidates(name)

	return candidates and type(prop) == 'number' and candidates[prop] and prop or nil
end

---Prueft die Wurfdaten vom Client und ersetzt Unsinn durch die Position des Spielers.
---@param source number
---@param motion table?
---@return table motion
local function checkMotion(source, motion)
	motion = type(motion) == 'table' and motion or {}

	local ped = GetPlayerPed(source)
	local pedCoords = GetEntityCoords(ped)
	local vehicle = GetVehiclePedIsIn(ped, false)
	local coords = Shared.vector(motion.coords)

	-- Im Auto hinkt die Position auf dem Server hinterher
	if not coords or #(coords - pedCoords) > (vehicle ~= 0 and 45.0 or 6.0) then
		coords = pedCoords
	end

	local seat, window = tonumber(motion.seat), tonumber(motion.window)

	return {
		owner = source,
		coords = coords,
		rotation = Shared.vector(motion.rotation) or vec3(0.0, 0.0, 0.0),
		velocity = Shared.clamp(Shared.vector(motion.velocity) or vec3(0.0, 0.0, 0.0), MAX_SPEED),
		vehicle = vehicle ~= 0 and motion.vehicle and NetworkGetNetworkIdFromEntity(vehicle) or nil,
		side = motion.side == 1 and 1 or -1,
		seat = seat and math.floor(seat) or nil,
		window = window and window >= 0 and window <= 5 and math.floor(window) or nil,
		-- Aus welcher Hand es fliegt und wie es sich dreht, damit es bei allen Spielern gleich aussieht
		hand = (motion.hand == 18905 or motion.hand == 57005) and motion.hand or nil,
		spin = Shared.clamp(Shared.vector(motion.spin) or vec3(0.0, 0.0, 0.0), 30.0),
	}
end

---Ein gezielter Wurf: Weiter als erlaubt fliegt nichts, egal was der Client behauptet.
---@param motion table
---@param name string
---@param grams number
local function limitThrow(motion, name, grams)
	motion.throw = true
	motion.drag = Throwing.drag(name)
	motion.velocity = Shared.clamp(motion.velocity, Throwing.maxSpeed(name, grams))
end

---@param id string
---@param motion table
local function awaitSettle(id, motion)
	settling[id] = {
		source = motion.owner,
		start = motion.coords,
		expires = GetGameTimer() + SETTLE_TIME,
		thrown = motion.vehicle ~= nil or motion.throw ~= nil,
	}
end

---Darf dieser Spieler die Endposition festlegen, obwohl er nicht der Werfer ist?
---@param source number
---@param record table
---@param pending table?
---@param coords vector3
local function canSettle(source, record, pending, coords)
	if record.instance and record.instance ~= Player(source).state.instance then return false end
	if #(GetEntityCoords(GetPlayerPed(source)) - coords) > cfg.renderDistance + 30.0 then return false end

	-- Ohne Wurf faellt es nur nach unten
	local start = pending and pending.start or record.coords
	local reach = pending and pending.thrown and MAX_TRAVEL or 15.0
	local rise = pending and pending.thrown and 60.0 or 5.0 -- ein Wurf kann auf einem Dach landen

	return #(coords.xy - start.xy) <= reach and coords.z - start.z < rise and start.z - coords.z < MAX_TRAVEL
end

---Ein Client meldet, wo das Prop liegen geblieben ist. Danach sehen es alle an derselben Stelle, gleich gedreht
---und mit demselben Modell.
RegisterNetEvent('ox_inventory:settleDrop', function(id, coords, rotation, prop)
	local source = source
	local record = type(id) == 'string' and (Inventory.Drops[id] or Litter[id])

	if not record or record.settled then return end

	coords, rotation = Shared.vector(coords), Shared.vector(rotation)

	if not coords or not rotation then return end

	local pending = settling[id]

	if pending and pending.source and GetGameTimer() <= pending.expires then
		if pending.source ~= source or #(coords - pending.start) > MAX_TRAVEL then return end
	elseif not canSettle(source, record, pending, coords) then
		return
	end

	if not record.model then
		prop = checkProp(record.item, prop)

		if record.prop and prop and prop ~= record.prop then
			-- Er sieht gerade nur ein Ersatz-Prop, dessen Lage passt nicht zum richtigen. Ein anderer darf melden.
			-- Kommt niemand mit dem richtigen Prop, gilt nach ein paar Versuchen der Ersatz fuer alle.
			pending = pending or { start = record.coords, expires = 0, thrown = false }
			pending.source = nil
			pending.rejected = (pending.rejected or 0) + 1
			settling[id] = pending

			if pending.rejected < 4 then return end

			record.prop = prop
		elseif prop and not record.prop then
			record.prop = prop
		end
	end

	settling[id] = nil

	record.coords = coords
	record.rotation = rotation
	record.settled = true

	local inventory = Inventory.Drops[id] and Inventory(id)

	if inventory then inventory.coords = coords end

	TriggerClientEvent('ox_inventory:dropSettled', -1, id, coords, rotation, record.prop)
end)

---Alles, was gerade auf dem Boden liegt (fuer Spieler, die neu dazukommen).
function Drops.GetAll()
	local all = {}

	for id, record in pairs(Inventory.Drops) do all[id] = record end
	for id, record in pairs(Litter) do all[id] = record end

	return all
end

---Legt ein Item aus dem Spieler-Inventar auf den Boden.
---@param source number
---@param data { slot: number, count: number, motion: table }
lib.callback.register('ox_inventory:dropItem', function(source, data)
	if type(data) ~= 'table' or onCooldown(source, 'drop', 250) then return false, 'zu schnell hintereinander' end

	local slot, count = data.slot, data.count

	if type(slot) ~= 'number' or type(count) ~= 'number' or count < 1 or count % 1 ~= 0 then return false end

	local playerInventory = Inventory(source) --[[@as OxInventory?]]

	if not playerInventory?.player then return false end

	local fromData = playerInventory.items[slot]

	if not fromData then return false end

	local item = Items(fromData.name)

	if not item then return false end

	-- Werfen kann man alles, hinlegen nur, was ein eigenes Prop hat
	local isThrow = type(data.motion) == 'table' and data.motion.throw == true

	if not isThrow and not Shared.canDrop(fromData.name) then
		return false, 'no_prop'
	end

	if not Backpack.canLeave(playerInventory, fromData) then return false, 'angelegter Rucksack' end

	local fromRef = ('%s:%s'):format(playerInventory.id, slot)

	if activeSlots[fromRef] then return false end

	activeSlots[fromRef] = true

	local _ <close> = defer(function()
		activeSlots[fromRef] = nil
	end)

	if count > fromData.count then count = fromData.count end

	-- Eine geoeffnete Tasche schliessen, bevor sie auf dem Boden landet
	if fromData.metadata.container and playerInventory.open == fromData.metadata.container then
		playerInventory:closeInventory()
	end

	local toData = table.clone(fromData)
	toData.slot = 1
	toData.count = count
	toData.weight = Inventory.SlotWeight(item, toData)

	local dropId = Inventory.GenerateId('drop')

	if not TriggerEventHooks('swapItems', {
		source = source,
		fromInventory = playerInventory.id,
		fromSlot = fromData,
		fromType = playerInventory.type,
		toInventory = 'newdrop',
		toSlot = 1,
		toType = 'drop',
		count = count,
		action = 'move',
		dropId = dropId,
	}) then return false, 'von einem anderen Script verboten (swapItems-Hook)' end

	-- Ein Hook kann das Inventar veraendert haben
	if playerInventory.items[slot] ~= fromData or fromData.count < count then return false end

	local motion = checkMotion(source, data.motion)

	if isThrow and not motion.vehicle then limitThrow(motion, toData.name, toData.weight) end

	local inventory = Inventory.Create(dropId, ('Drop %s'):format(dropId:gsub('%D', '')), 'drop', shared.dropslots, toData.weight, math.max(shared.dropweight, toData.weight), false, { toData })

	if not inventory then return false end

	inventory.coords = motion.coords

	fromData.count -= count

	if fromData.count > 0 then
		toData.metadata = table.clone(toData.metadata)
		fromData.weight = Inventory.SlotWeight(item, fromData)
	else
		fromData = nil
	end

	playerInventory.weight -= toData.weight
	playerInventory.items[slot] = fromData
	playerInventory.changed = true

	if not fromData and slot == playerInventory.weapon then
		playerInventory.weapon = nil
	end

	local record = {
		coords = motion.coords,
		instance = Player(source).state.instance,
		item = toData.name,
		prop = checkProp(toData.name, data.prop),
		count = count,
		label = toData.metadata.label or toData.label,
		bag = MoneyBags.get(toData.name) and true or nil,
		items = Inventory.DropContents(inventory),
	}

	Inventory.Drops[dropId] = record

	awaitSettle(dropId, motion)
	TriggerClientEvent('ox_inventory:createDrop', -1, dropId, record, source, slot, motion)

	if server.loglevel > 0 then
		lib.logger(playerInventory.owner, 'swapSlots', ('%sx %s transferred from "%s" to "%s"'):format(count, toData.name, playerInventory.label, dropId))
	end

	if server.syncInventory then server.syncInventory(playerInventory) end

	Backpack.refresh(playerInventory)

	return true, {
		weight = playerInventory.weight,
		items = {
			{
				item = fromData or { slot = slot },
				inventory = playerInventory.id
			}
		}
	}
end)

---Laesst ein Item fallen, das in keinem Inventar mehr liegt (z.B. das alte Magazin beim Nachladen).
---@param source number
---@param name string
---@param count number
---@param metadata table
---@param motion table? vom Client
---@return string? dropId
function Drops.create(source, name, count, metadata, motion)
	local item = Items(name)

	if not item then return end

	local slotData = {
		name = item.name, label = item.label, slot = 1, count = count, description = item.description,
		metadata = metadata or {}, stack = item.stack, close = item.close,
	}

	slotData.weight = Inventory.SlotWeight(item, slotData)
	motion = checkMotion(source, motion)
	motion.velocity = Shared.clamp(motion.velocity, 12.0)

	local dropId = Inventory.GenerateId('drop')
	local inventory = Inventory.Create(dropId, ('Drop %s'):format(dropId:gsub('%D', '')), 'drop', shared.dropslots, slotData.weight, math.max(shared.dropweight, slotData.weight), false, { slotData })

	if not inventory then return end

	inventory.coords = motion.coords

	local record = {
		coords = motion.coords,
		instance = Player(source).state.instance,
		item = item.name,
		count = count,
		label = slotData.metadata.label or item.label,
		bag = MoneyBags.get(item.name) and true or nil,
		items = Inventory.DropContents(inventory),
	}

	Inventory.Drops[dropId] = record

	awaitSettle(dropId, motion)
	TriggerClientEvent('ox_inventory:createDrop', -1, dropId, record, source, nil, motion)

	return dropId
end

---Darf dieser Spieler in die Tasche auf dem Boden schauen? Fuer server.lua.
---@param source number
---@param dropId any
---@return OxInventory? container, table? record
function Drops.openBag(source, dropId)
	local record = type(dropId) == 'string' and Inventory.Drops[dropId]
	local drop = record and Inventory(dropId)
	local slotData = drop and drop.items[1]

	if not slotData or drop.busy or not MoneyBags.get(slotData.name) or not slotData.metadata.container then return end
	if not record.settled or #(GetEntityCoords(GetPlayerPed(source)) - record.coords) > 5.0 then return end
	if record.instance and record.instance ~= Player(source).state.instance then return end

	return Inventory.GetContainerFromSlot(drop, 1), record
end

---Das geworfene Item ist beim Aufprall zerbrochen. Nur der Werfer darf das melden.
RegisterNetEvent('ox_inventory:dropBroke', function(dropId, coords)
	local source = source
	local record = type(dropId) == 'string' and Inventory.Drops[dropId]
	local pending = record and settling[dropId]
	local rule = record and Throwing.breaking(record.item or '')

	coords = Shared.vector(coords)

	if not rule or not coords or not pending or pending.source ~= source or not pending.thrown or record.settled then return end
	if #(coords - pending.start) > MAX_TRAVEL then return end

	local drop = Inventory(dropId)

	if drop then
		-- Inhalt ist weg. Das Prop bleibt je nach Art noch liegen, deshalb hier kein removeDrop
		drop.items = {}
		drop.weight = 0
		drop.type = 'broken'
		Inventory.Remove(drop)
	end

	Inventory.Drops[dropId] = nil

	local splitter = rule.mode == 'splitter'
	local id = dropId

	if splitter then
		settling[dropId] = nil

		if rule.shards == false then
			return TriggerClientEvent('ox_inventory:dropBroken', -1, dropId, coords, true)
		end

		-- Uebrig bleiben Scherben
		id = Inventory.GenerateId('litter')

		while Litter[id] do id = Inventory.GenerateId('litter') end

		local shards = Throwing.cfg.breaking.shards

		record = {
			coords = coords,
			instance = record.instance,
			model = Shared.hash(shards[math.random(#shards)]),
		}

		settling[id] = { source = source, start = coords, expires = GetGameTimer() + SETTLE_TIME, thrown = false }
	end

	record.litter = true
	record.broken = true
	record.time = os.time()
	Litter[id] = record

	TriggerClientEvent('ox_inventory:dropBroken', -1, dropId, coords, splitter)

	if splitter then
		TriggerClientEvent('ox_inventory:createLitter', -1, id, record, source, {
			owner = source, coords = coords + vec3(0.0, 0.0, 0.05), velocity = vec3(0.0, 0.0, 0.0),
			rotation = vec3(0.0, 0.0, math.random(0, 359) + 0.0), side = 1,
		})
	end
end)

---Sucht zuerst einen passenden Stapel, dann einen freien Slot.
---@param inventory OxInventory
---@param item OxServerItem
---@param metadata table
---@return number?
local function findSlot(inventory, item, metadata)
	local empty

	for i = 1, inventory.slots do
		local slotData = inventory.items[i]

		if not slotData then
			empty = empty or i
		elseif item.stack and slotData.name == item.name and table.matches(slotData.metadata, metadata) then
			return i
		end
	end

	return empty
end

---@param source number
---@param record table
local function canReach(source, record)
	local ped = GetPlayerPed(source)

	if record.instance and record.instance ~= Player(source).state.instance then return false end
	if GetVehiclePedIsIn(ped, false) ~= 0 then return false end

	-- Solange das Prop noch rollt, kennt der Server nur die Wurfposition
	return #(GetEntityCoords(ped) - record.coords) <= (record.settled and 5.0 or 40.0)
end

---Hebt ein einzelnes Item auf. 'open' heisst: Es liegen mehrere Items darin, der Client oeffnet den Drop.
lib.callback.register('ox_inventory:pickupDrop', function(source, dropId)
	if type(dropId) ~= 'string' or onCooldown(source, 'pickup', 200) then return false end

	local record = Inventory.Drops[dropId]
	local drop = record and Inventory(dropId) --[[@as OxInventory?]]
	local playerInventory = Inventory(source) --[[@as OxInventory?]]

	if not drop or drop.type ~= 'drop' or not playerInventory?.player or not canReach(source, record) then return false end

	-- Jemand anderes hebt es gerade auf oder schaut hinein
	if drop.busy or next(drop.openedBy) then return false end

	local dropSlot, slotData = next(drop.items)

	if not slotData then
		Inventory.Remove(drop)
		return false
	end

	if next(drop.items, dropSlot) then return 'open' end

	-- Jemand durchsucht gerade die Tasche
	local content = slotData.metadata.container and Inventory(slotData.metadata.container)

	if content and next(content.openedBy) then return false, 'Jemand durchsucht die Tasche gerade.' end

	local item = Items(slotData.name)

	if not item then return false end

	if playerInventory.weight + slotData.weight > playerInventory.maxWeight then
		return false, 'cannot_carry'
	end

	if item.weapon then
		local allowed, reason, holster = Inventory.CanCarryWeapon(playerInventory, item, slotData.count)

		if not allowed then
			Inventory.NotifyWeaponLimit(playerInventory, reason, holster)
			return false
		end
	end

	local toSlot = findSlot(playerInventory, item, slotData.metadata)

	if not toSlot then return false, 'cannot_carry' end

	local toRef = ('%s:%s'):format(playerInventory.id, toSlot)

	if activeSlots[toRef] then return false end

	activeSlots[toRef] = true
	drop.busy = true

	local _ <close> = defer(function()
		activeSlots[toRef] = nil
		drop.busy = nil
	end)

	if not TriggerEventHooks('swapItems', {
		source = source,
		fromInventory = drop.id,
		fromSlot = slotData,
		fromType = 'drop',
		toInventory = playerInventory.id,
		toSlot = playerInventory.items[toSlot] or toSlot,
		toType = 'player',
		count = slotData.count,
		action = playerInventory.items[toSlot] and 'stack' or 'move',
	}) then return false end

	-- Nach den Hooks noch einmal pruefen: Drop unveraendert, Slot weiterhin passend
	if Inventory.Drops[dropId] ~= record or drop.items[dropSlot] ~= slotData then return false end
	if findSlot(playerInventory, item, slotData.metadata) ~= toSlot then return false end

	drop.items = {}
	drop.weight = 0
	Inventory.Remove(drop)

	Inventory.SetSlot(playerInventory, item, slotData.count, slotData.metadata, toSlot)
	playerInventory:syncSlotsWithClients({
		{
			item = playerInventory.items[toSlot],
			inventory = playerInventory.id
		}
	}, true)

	if server.syncInventory then server.syncInventory(playerInventory) end

	Backpack.refresh(playerInventory)

	if server.loglevel > 0 then
		lib.logger(playerInventory.owner, 'swapSlots', ('%sx %s transferred from "%s" to "%s"'):format(slotData.count, slotData.name, dropId, playerInventory.label))
	end

	return true
end)

local function removeLitter(id)
	if not Litter[id] then return end

	Litter[id] = nil
	settling[id] = nil
	TriggerClientEvent('ox_inventory:removeDrop', -1, id)
end

---Ein leerer Becher (oder anderer Abfall aus data/drops.lua) faellt zu Boden.
RegisterNetEvent('ox_inventory:dropLitter', function(model, motion)
	local source = source

	if type(model) ~= 'number' and type(model) ~= 'string' then return end
	if type(model) == 'number' and model % 1 ~= 0 then return end
	if not Shared.isLitter(model) or onCooldown(source, 'litter', 1000) then return end

	local count, oldest = 0, nil

	for id, record in pairs(Litter) do
		count += 1

		if not oldest or record.time < Litter[oldest].time then oldest = id end
	end

	if oldest and count >= cfg.litter.max then removeLitter(oldest) end

	motion = checkMotion(source, motion)

	local id = Inventory.GenerateId('litter')

	while Litter[id] do id = Inventory.GenerateId('litter') end

	Litter[id] = {
		coords = motion.coords,
		instance = Player(source).state.instance,
		model = Shared.hash(model),
		litter = true,
		time = os.time(),
	}

	awaitSettle(id, motion)
	TriggerClientEvent('ox_inventory:createLitter', -1, id, Litter[id], source, motion)
end)

RegisterNetEvent('ox_inventory:pickupLitter', function(id)
	local source = source
	local record = Litter[id]

	if not record or record.broken or not cfg.litter.pickup or not canReach(source, record) then return end

	removeLitter(id)
end)

CreateThread(function()
	local lifetime = cfg.litter.despawnMinutes * 60
	local brokenTime = Throwing.cfg.breaking.minutes * 60

	while true do
		Wait(30000)

		local now = os.time()

		for id, record in pairs(Litter) do
			if now - record.time >= (record.broken and brokenTime or lifetime) then removeLitter(id) end
		end

		for id in pairs(settling) do
			if not Inventory.Drops[id] and not Litter[id] then settling[id] = nil end
		end
	end
end)

local adminGroups = {}

for i, group in ipairs((lib.load('data.creator') or {}).groups or { 'admin' }) do adminGroups[i] = 'group.' .. group end

lib.addCommand('dropdebug', {
	help = 'Wurf-Diagnose in der F8-Konsole an/aus',
	restricted = adminGroups,
}, function(source)
	if source > 0 then TriggerClientEvent('ox_inventory:dropDebug', source) end
end)

CreateThread(function()
	if GetResourceState('oxlyn_itemdrops') == 'started' then
		warn('oxlyn_itemdrops laeuft parallel. ox_inventory zeigt abgelegte Items jetzt selbst als Prop an - bitte oxlyn_itemdrops stoppen, sonst siehst du alles doppelt.')
	end
end)

return Drops
