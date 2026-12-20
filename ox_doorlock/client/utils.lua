local Entity = Entity
local RedM = require 'client.redm'

local function getDoorFromEntity(data)
	local entity = type(data) == 'table' and data.entity or data

	if not entity then return end

	local state = Entity(entity)?.state
	local doorId = state?.doorId

	if not doorId then return end

	local door = doors[doorId]

	if not door then
		state.doorId = nil
	end

	return door
end

exports('getClosestDoorId', function() return ClosestDoor?.id end)
exports('getDoorIdFromEntity', function(entityId) return getDoorFromEntity(entityId)?.id end) -- same as Entity(entityId).state.doorId

local function entityIsNotDoor(data)
	local entity = type(data) == 'number' and data or data.entity
	return not getDoorFromEntity(entity)
end

PickingLock = false

local function canPickLock(entity)
	if PickingLock then return false end

	local door = getDoorFromEntity(entity)

	return door and door.lockpick and (Config.CanPickUnlockedDoors or door.state == 1)
end

---@param entity number
local function pickLock(entity)
	local door = getDoorFromEntity(entity)

	if not door or PickingLock or not door.lockpick or (not Config.CanPickUnlockedDoors and door.state == 0) then return end

	PickingLock = true

	TaskTurnPedToFaceCoord(cache.ped, door.coords.x, door.coords.y, door.coords.z, 4000)
	Wait(500)

	-- RDR3 lockpicking animation (TaskPlayAnim uses the RDR3 signature)
	-- an invalid dictionary must not prevent lockpicking, so loading is guarded
	local animClip = Config.LockpickAnim?.clip or 'idle_01_smhthug_01'
	local loaded, animDict = pcall(lib.requestAnimDict, Config.LockpickAnim?.dict or 'script_ca@carust@02@ig@ig1_rustlerslockpickingconv01')

	if loaded and animDict then
		TaskPlayAnim(cache.ped, animDict, animClip, 1.0, -1.0, -1, 1, 0.0, false, 0, false, '', false)
	else
		animDict = nil
	end

	local success = lib.skillCheck(door.lockpickDifficulty or Config.LockDifficulty)
	local rand = math.random(1, success and 100 or 5)

	if success then
		TriggerServerEvent('ox_doorlock:setState', door.id, door.state == 1 and 0 or 1, true)
	end

	if rand == 1 then
		TriggerServerEvent('ox_doorlock:breakLockpick')
		lib.notify({ type = 'error', description = locale('lockpick_broke') })
	end

	if animDict then
		StopAnimTask(cache.ped, animDict, animClip, 1.0)
		RemoveAnimDict(animDict)
	end

	PickingLock = false
end

exports('pickClosestDoor', function()
	if not ClosestDoor or not ClosestDoor.lockpick then
		return lib.notify({ type = 'error', description = locale('no_door_nearby') })
	end

	pickLock(ClosestDoor.entity or ClosestDoor.doors?[1]?.entity)
end)

local tempData = {}

local function addDoorlock(data, manualHash)
	local entity = type(data) == 'number' and data or data.entity
	local model = GetEntityModel(entity)
	local coords = GetEntityCoords(entity)
	local doorHash = manualHash or RedM.findDoorHash(model, coords)

	if doorHash then
		lib.notify({ type = 'success', icon = 'door-closed', description = locale('door_hash_found', doorHash) })
	else
		lib.notify({ type = 'warning', icon = 'door-open', description = locale('door_hash_missing'), duration = 8000 })
	end

	tempData[#tempData + 1] = {
		entity = entity,
		model = model,
		coords = coords,
		heading = math.floor(GetEntityHeading(entity) + 0.5),
		doorHash = doorHash,
	}
end

local isAddingDoorlock = false

RegisterNUICallback('notify', function(data, cb)
	cb(1)
	lib.notify({ title = data })
end)

RegisterNUICallback('createDoor', function(data, cb)
	cb(1)
	SetNuiFocus(false, false)

	data.state = (data.state == true or data.state == 1) and 1 or 0

	if data.items and not next(data.items) then
		data.items = nil
	end

	if data.characters and not next(data.characters) then
		data.characters = nil
	end

	if data.lockpickDifficulty and not next(data.lockpickDifficulty) then
		data.lockpickDifficulty = nil
	end

	if data.groups and not next(data.groups) then
		data.groups = nil
	end

	-- optional RDR3 door hash typed into the editor (single doors only)
	local manualHash = tonumber(data.doorHash)
	data.doorHash = manualHash and math.tointeger(manualHash) or nil

	if not data.id then
		isAddingDoorlock = true
		local doorCount = data.doors and 2 or 1
		local lastEntity = 0

		lib.showTextUI(locale('add_door_textui'))

		-- RDR3 has no entity outlines: hovered doors get a marker instead
		repeat
			DisablePlayerFiring(cache.playerId, true)
			DisableControlAction(0, RedM.controls.aim, true)
			DisableControlAction(0, RedM.controls.attack, true)

			local hit, entity, coords = lib.raycast.cam(1|16)
			local doorA = tempData[1]?.entity

			lastEntity = entity

			if hit then
				RedM.drawMarker(0x50638AB9, coords, 0.15, 190, 60, 40, 160) -- aim point
			end

			if doorA and DoesEntityExist(doorA) then
				RedM.drawMarker(0x50638AB9, GetEntityCoords(doorA), 0.25, 90, 140, 60, 180) -- first leaf (selected)
			end

			if hit and entity > 0 and GetEntityType(entity) == 3 and (doorCount == 1 or doorA ~= entity) and entityIsNotDoor(entity) then
				RedM.drawMarker(0x50638AB9, GetEntityCoords(entity), 0.25, 220, 184, 116, 180) -- selectable door

				if IsDisabledControlJustPressed(0, RedM.controls.attack) then
					addDoorlock(entity, doorCount == 1 and data.doorHash or nil)
				end
			end

			if IsDisabledControlJustPressed(0, RedM.controls.aim) then
				if not doorA then
					isAddingDoorlock = false
					return lib.hideTextUI()
				end

				table.wipe(tempData)
			end
		until tempData[doorCount]

		lib.hideTextUI()

		if data.doors then
			tempData[1].entity = nil
			tempData[2].entity = nil
			data.doors = tempData
			data.doorHash = nil
		else
			data.model = tempData[1].model
			data.coords = tempData[1].coords
			data.heading = tempData[1].heading
			data.doorHash = tempData[1].doorHash
		end
	else
		if data.doors then
			for i = 1, 2 do
				local leaf = data.doors[i]
				local coords = leaf.coords
				leaf.coords = vector3(coords.x, coords.y, coords.z)
				leaf.entity = nil
				-- doors created before the hash list was installed pick up their id on the next save
				leaf.doorHash = leaf.doorHash or RedM.findDoorHash(leaf.model, leaf.coords)
			end
		else
			data.entity = nil
			data.doorHash = data.doorHash or RedM.findDoorHash(data.model, vector3(data.coords.x, data.coords.y, data.coords.z))
		end

		data.coords = vector3(data.coords.x, data.coords.y, data.coords.z)
		data.distance = nil
		data.zone = nil
	end

	isAddingDoorlock = false

	TriggerServerEvent('ox_doorlock:editDoorlock', data.id or false, data)
	table.wipe(tempData)
end)

RegisterNUICallback('deleteDoor', function(id, cb)
	cb(1)
	TriggerServerEvent('ox_doorlock:editDoorlock', id)
end)

RegisterNUICallback('teleportToDoor', function(id, cb)
	cb(1)
	SetNuiFocus(false, false)
	TriggerServerEvent('ox_doorlock:teleportToDoor', id)
end)

RegisterNUICallback('exit', function(_, cb)
	cb(1)
	SetNuiFocus(false, false)
end)

local function openUi(id)
	if source == '' or isAddingDoorlock then return end

	if not NuiHasLoaded then
		NuiHasLoaded = true

		SendNuiMessage(json.encode({
			action = 'updateDoorData',
			data = doors
		}, { with_hole = false }))
		Wait(100)

		SendNUIMessage({
			action = 'setSoundFiles',
			data = lib.callback.await('ox_doorlock:getSounds', false)
		})
	end

	SetNuiFocus(true, true)
	SendNuiMessage(json.encode({
		action = 'setVisible',
		data = id
	}))
end

RegisterNetEvent('ox_doorlock:triggeredCommand', function(closest)
	openUi(closest and ClosestDoor?.id or nil)
end)

CreateThread(function()
	local target

	if GetResourceState('ox_target'):find('start') then
		target = {
			ox = true,
			exp = exports.ox_target
		}
	elseif GetResourceState('qtarget'):find('start') then
		target = {
			qt = true,
			exp = exports.qtarget
		}
	end

	if not target then return end

	if target.ox then
		target.exp:addGlobalObject({
			{
				name = 'pickDoorlock',
				label = locale('pick_lock'),
				icon = 'fas fa-user-lock',
				onSelect = pickLock,
				canInteract = canPickLock,
				items = Config.LockpickItems,
				anyItem = true,
				distance = 1
			}
		})
	else
		local options = {
			{
				label = locale('pick_lock'),
				icon = 'fas fa-user-lock',
				action = pickLock,
				canInteract = canPickLock,
				item = Config.LockpickItems[1],
				distance = 1
			}
		}

		---@cast target table

		if target.qt then
			target.exp:Object({ options = options })
		end

		options = { locale('pick_lock') }

		AddEventHandler('onResourceStop', function(resource)
			if resource == cache.resource then
				if target.qt then
					return target.exp:RemoveObject(options)
				end
			end
		end)
	end
end)
