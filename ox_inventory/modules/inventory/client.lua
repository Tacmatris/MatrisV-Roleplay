if not lib then return end

local Inventory = {}

Inventory.Dumpsters = {218085040, 666561306, -58485588, -206690185, 1511880420, 682791951, 1437508529}

function Inventory.OpenDumpster(entity)
	local netId = NetworkGetEntityIsNetworked(entity) and NetworkGetNetworkIdFromEntity(entity)

	if not netId then
		local coords = GetEntityCoords(entity)
		entity = GetClosestObjectOfType(coords.x, coords.y, coords.z, 0.1, GetEntityModel(entity), true, true, true)
		netId = entity ~= 0 and NetworkGetNetworkIdFromEntity(entity)
	end

	if netId then
		client.openInventory('dumpster', 'dumpster'..netId)
	end
end

local Utils = require 'modules.utils.client'
local Spots = require 'modules.spots.client'
local Vehicles = data 'vehicles'
local backDoorIds = { 2, 3 }

function Inventory.CanAccessTrunk(entity)
    if cache.vehicle or not NetworkGetEntityIsNetworked(entity) then return end

	local vehicleHash = GetEntityModel(entity)
    local vehicleClass = GetVehicleClass(entity)
    local checkVehicle = Vehicles.Storage[vehicleHash]

    if (checkVehicle == 0 or checkVehicle == 1) or (not Vehicles.trunk[vehicleClass] and not Vehicles.trunk.models[vehicleHash]) then return end

    ---@type number | number[]
    local doorId = checkVehicle and 4 or 5

    if not Vehicles.trunk.boneIndex?[vehicleHash] and not GetIsDoorValid(entity, doorId --[[@as number]]) then
        if vehicleClass ~= 11 and (doorId ~= 5 or GetEntityBoneIndexByName(entity, 'boot') ~= -1 or not GetIsDoorValid(entity, 2)) then
            return
        end

        if vehicleClass ~= 11 then
            doorId = backDoorIds
        end
    end

    local min, max = GetModelDimensions(vehicleHash)
    local offset = (max - min) * (not checkVehicle and vec3(0.5, 0, 0.5) or vec3(0.5, 1, 0.5)) + min
    offset = GetOffsetFromEntityInWorldCoords(entity, offset.x, offset.y, offset.z)

    if #(GetEntityCoords(cache.ped) - offset) < 1.5 then
        local coords = GetEntityCoords(entity)

        TaskTurnPedToFaceCoord(cache.ped, coords.x, coords.y, coords.z, 0)

        return doorId
    end
end

function Inventory.OpenTrunk(entity)
    ---@type number | number[] | nil
    local door = Inventory.CanAccessTrunk(entity)

    if not door then return end

    if GetVehicleDoorLockStatus(entity) > 1 then
        return lib.notify({ id = 'vehicle_locked', type = 'error', description = locale('vehicle_locked') })
    end

    local plate = GetVehicleNumberPlateText(entity)
    local invId = 'trunk'..plate
    local coords = GetEntityCoords(entity)

    TaskTurnPedToFaceCoord(cache.ped, coords.x, coords.y, coords.z, 0)

    if not client.openInventory('trunk', { id = invId, netid = NetworkGetNetworkIdFromEntity(entity), entityid = entity, door = door }) then return end

    if type(door) == 'table' then
        for i = 1, #door do
            SetVehicleDoorOpen(entity, door[i], false, false)
        end
    else
        SetVehicleDoorOpen(entity, door --[[@as number]], false, false)
    end
end

exports.ox_target:addModel(Inventory.Dumpsters, {
    icon = 'fas fa-dumpster',
    label = locale('search_dumpster'),
    onSelect = function(data) return Inventory.OpenDumpster(data.entity) end,
    distance = 2
})

exports.ox_target:addGlobalVehicle({
    icon = 'fas fa-truck-ramp-box',
    label = locale('open_label', locale('storage')),
    distance = 1.5,
    canInteract = Inventory.CanAccessTrunk,
    onSelect = function(data)
        return Inventory.OpenTrunk(data.entity)
    end
})

---@param search 'slots' | 1 | 'count' | 2
---@param item table | string
---@param metadata? table | string
function Inventory.Search(search, item, metadata)
	if not PlayerData.loaded then
		if not coroutine.running() then
			error('player inventory has not yet loaded.')
		end

		repeat Wait(100) until PlayerData.loaded
	end

	if item then
		if search == 'slots' then search = 1 elseif search == 'count' then search = 2 end
		if type(item) == 'string' then item = {item} end
		if type(metadata) == 'string' then metadata = {type=metadata} end

		local items = #item
		local returnData = {}
		for i = 1, items do
			local item = string.lower(item[i])
			if item:sub(0, 7) == 'weapon_' then item = string.upper(item) end
			if search == 1 then returnData[item] = {}
			elseif search == 2 then returnData[item] = 0 end
			for _, v in pairs(PlayerData.inventory) do
				if v.name == item then
					if not v.metadata then v.metadata = {} end
					if not metadata or table.contains(v.metadata, metadata) then
						if search == 1 then returnData[item][#returnData[item]+1] = PlayerData.inventory[v.slot]
						elseif search == 2 then
							returnData[item] += v.count
						end
					end
				end
			end
		end
		if next(returnData) then return items == 1 and returnData[item[1]] or returnData end
	end
	return false
end
exports('Search', Inventory.Search)

exports('GetPlayerItems', function()
	return PlayerData.inventory
end)

exports('GetPlayerWeight', function()
	return PlayerData.weight
end)

exports('GetPlayerMaxWeight', function()
	return PlayerData.maxWeight
end)

local Items = require 'modules.items.client'

local function assertMetadata(metadata)
	if metadata and type(metadata) ~= 'table' then
		metadata = metadata and { type = metadata or nil }
	end

	return metadata
end

---@param itemName string
---@param metadata? any
---@param strict? boolean Strictly match metadata properties, otherwise use partial matching.
---@return SlotWithItem?
function Inventory.GetSlotWithItem(itemName, metadata, strict)
	local inventory = PlayerData.inventory
	local item = Items(itemName) --[[@as OxClientItem?]]

	if not inventory or not item then return end

	metadata = assertMetadata(metadata)
	local tablematch = strict and table.matches or table.contains

	for _, slotData in pairs(inventory) do
		if slotData and slotData.name == item.name and (not metadata or tablematch(slotData.metadata, metadata)) then
			return slotData
		end
	end
end

exports('GetSlotWithItem', Inventory.GetSlotWithItem)

---@param itemName string
---@param metadata? any
---@param strict? boolean Strictly match metadata properties, otherwise use partial matching.
---@return number?
function Inventory.GetSlotIdWithItem(itemName, metadata, strict)
	return Inventory.GetSlotWithItem(itemName, metadata, strict)?.slot
end

exports('GetSlotIdWithItem', Inventory.GetSlotIdWithItem)

---@param itemName string
---@param metadata? any
---@param strict? boolean Strictly match metadata properties, otherwise use partial matching.
---@return SlotWithItem[]?
function Inventory.GetSlotsWithItem(itemName, metadata, strict)
	local inventory = PlayerData.inventory
	local item = Items(itemName) --[[@as OxClientItem?]]

	if not inventory or not item then return end


	metadata = assertMetadata(metadata)
	local response = {}
	local n = 0
	local tablematch = strict and table.matches or table.contains

	for _, slotData in pairs(inventory) do
		if slotData and slotData.name == item.name and (not metadata or tablematch(slotData.metadata, metadata)) then
			n += 1
			response[n] = slotData
		end
	end

	return response
end

exports('GetSlotsWithItem', Inventory.GetSlotsWithItem)

---@param itemName string
---@param metadata? any
---@param strict? boolean Strictly match metadata properties, otherwise use partial matching.
---@return number[]?
function Inventory.GetSlotIdsWithItem(itemName, metadata, strict)
	local items = Inventory.GetSlotsWithItem(itemName, metadata, strict)

	if items then
		---@cast items +number[]
		for i = 1, #items do
			items[i] = items[i].slot
		end

		return items
	end
end

---@param itemName string
---@param metadata? any
---@param strict? boolean Strictly match metadata properties, otherwise use partial matching.
---@return number
function Inventory.GetItemCount(itemName, metadata, strict)
	local inventory = PlayerData.inventory
	local item = Items(itemName) --[[@as OxClientItem?]]

	if not inventory or not item then return 0 end

	if not metadata then
		return item.count
	end


	metadata = assertMetadata(metadata)
	local count = 0
	local tablematch = strict and table.matches or table.contains

	for _, slotData in pairs(inventory) do
		if slotData and slotData.name == item.name and (not metadata or tablematch(slotData.metadata, metadata)) then
			count += slotData.count
		end
	end

	return count
end

exports('GetItemCount', Inventory.GetItemCount)


local function openEvidence()
	client.openInventory('policeevidence')
end

Inventory.Evidence = setmetatable(data('evidence'), {
	__call = function(self)
		for _, evidence in pairs(self) do
			if evidence.zoneId then
				exports.ox_target:removeZone(evidence.zoneId, true)
				evidence.zoneId = nil
			end

			local coords = evidence.coords or evidence.target?.loc

			if coords and client.hasGroup(shared.police) then
				evidence.zoneId = Utils.CreateSphereZone(coords, {
					icon = 'fas fa-warehouse',
					label = locale('open_police_evidence'),
					canInteract = function() return client.hasGroup(shared.police) ~= nil end,
					onSelect = openEvidence,
				})
			end
		end
	end
})

---Lager koennen eine oder mehrere Koordinaten haben.
---@param stash OxStash
---@return vector3[]
local function getStashCoords(stash)
	local coords = stash.coords or stash.target?.loc

	if not coords then return {} end

	return type(coords) == 'table' and coords[1] and type(coords[1]) ~= 'number' and coords or { coords }
end

---@param stash OxStash
local function removeStashZones(stash)
	if stash.handles then
		for i = 1, #stash.handles do stash.handles[i].remove() end

		stash.handles = nil
	end

	if not stash.zones then return end

	for i = 1, #stash.zones do
		exports.ox_target:removeZone(stash.zones[i], true)
	end

	stash.zones = nil
end

Inventory.Stashes = setmetatable(data('stashes'), {
	__call = function(self)
		for _, stash in pairs(self) do
			if stash.jobs then stash.groups = stash.jobs end

			removeStashZones(stash)

			local access = not stash.groups or client.hasGroup(stash.groups) ~= nil

			if stash.spots then
				-- Standorte aus dem Creator, siehe modules/spots/client.lua
				stash.handles = {}

				for i = 1, #stash.spots do
					stash.handles[i] = Spots.create(stash.spots[i], {
						icon = 'fas fa-box-open',
						label = stash.label,
						canInteract = stash.groups and function()
							return client.hasGroup(stash.groups) ~= nil
						end or nil,
						onSelect = function()
							client.openInventory('stash', stash.name)
						end,
					}, access)
				end
			elseif access then
				local coords = getStashCoords(stash)

				stash.zones = {}

				for i = 1, #coords do
					stash.zones[i] = Utils.CreateSphereZone(coords[i], {
						icon = stash.icon or 'fas fa-box-open',
						label = stash.target?.label or stash.label or locale('open_stash'),
						canInteract = stash.groups and function()
							return client.hasGroup(stash.groups) ~= nil
						end or nil,
						onSelect = function()
							client.openInventory('stash', stash.name)
						end,
					}, stash.radius)
				end
			end
		end
	end
})

---Lager aus dem Creator austauschen, ohne Neustart.
---@param stashes OxStash[]
function Inventory.SetCreatorStashes(stashes)
	for i = #Inventory.Stashes, 1, -1 do
		local stash = Inventory.Stashes[i]

		if stash.creator then
			removeStashZones(stash)
			table.remove(Inventory.Stashes, i)
		end
	end

	for i = 1, #stashes do
		stashes[i].creator = true
		Inventory.Stashes[#Inventory.Stashes + 1] = stashes[i]
	end

	if PlayerData.loaded then Inventory.Stashes() end
end

local licenseZones = {}

---Lizenzen aus data/licenses.lua
function Inventory.Licenses()
	for i = 1, #licenseZones do
		exports.ox_target:removeZone(licenseZones[i], true)
	end

	table.wipe(licenseZones)

	for id, license in pairs(data('licenses')) do
		licenseZones[#licenseZones + 1] = Utils.CreateSphereZone(license.coords, {
			icon = 'fas fa-id-card',
			label = ('%s (%s%s)'):format(locale('purchase_license', license.name), locale('$'), license.price),
			onSelect = function()
				lib.callback('ox_inventory:buyLicense', 1000, function(success, message)
					if success ~= nil then
						lib.notify({
							id = message,
							type = success == false and 'error' or 'success',
							description = locale(message, locale('license', license.name:gsub("^%l", string.upper)))
						})
					end
				end, id)
			end,
		})
	end
end

RegisterNetEvent('ox_inventory:refreshMaxWeight', function(data)
    if data.inventoryId == cache.serverId then
        PlayerData.maxWeight = data.maxWeight
    end

	SendNUIMessage({
		action = 'refreshSlots',
		data = {
			weightData = {
				inventoryId = data.inventoryId,
				maxWeight = data.maxWeight
			}
		}
	})
end)

RegisterNetEvent('ox_inventory:refreshSlotCount', function(data)
    if data.inventoryId == cache.serverId and PlayerData then
        PlayerData.slots = data.slots
    end

	SendNUIMessage({
		action = 'refreshSlots',
		data = {
			slotData = {
				inventoryId = data.inventoryId,
				slots = data.slots
			}
		}
	})
end)

return Inventory
