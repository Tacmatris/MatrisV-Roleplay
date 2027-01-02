---Kartons: am Lieferplatz hinstellen und tragen.
local Crates = {}

local cfg = lib.load('config')
local State = require 'client.state'

local MODEL = joaat(cfg.delivery.model)
local CELLS = cfg.delivery.columns * cfg.delivery.rows

---@type table<number, { key: string, point: table, near: boolean, props: table<number, { entity: number, slot: number }> }>
local places = {}

---So steht der Karton auf diesem Platz.
---@param delivery { x: number, y: number, z: number, h?: number }
---@param slot number
---@return vector3 coords, number heading
function Crates.spot(delivery, slot)
	local min, max = GetModelDimensions(MODEL)
	local size = max - min
	local cell, level = slot % CELLS, slot // CELLS
	local column, row = cell % cfg.delivery.columns, cell // cfg.delivery.columns
	local heading = delivery.h or 0.0
	local sin, cos = math.sin(math.rad(heading)), math.cos(math.rad(heading))
	local right = (column - (cfg.delivery.columns - 1) / 2) * (size.x + cfg.delivery.gap)
	local back = (row - (cfg.delivery.rows - 1) / 2) * (size.y + cfg.delivery.gap)
	local x, y = delivery.x + right * cos - back * sin, delivery.y + right * sin + back * cos
	local found, ground = GetGroundZFor_3dCoord(x, y, delivery.z + 0.8, false)

	-- Auf Schraegen und Bordsteinen steht jeder Karton fuer sich richtig
	if not found or math.abs(ground - delivery.z) > 0.7 then ground = delivery.z end

	return vec3(x, y, ground - min.z + level * size.z), heading
end

---@param id number
local function removeProps(id)
	local place = places[id]

	for crateId, prop in pairs(place and place.props or {}) do
		if DoesEntityExist(prop.entity) then
			exports.ox_target:removeLocalEntity(prop.entity)
			DeleteEntity(prop.entity)
		end

		place.props[crateId] = nil
	end
end

---@param id number
---@param crate table
local function pickUp(id, crate)
	if State.carrying then return end

	TaskTurnPedToFaceEntity(cache.ped, places[id].props[crate.id].entity, 500)
	Wait(400)

	local success, message = lib.callback.await('playershops:takeCrate', false, id, crate.id)

	if not success then lib.notify({ id = 'playershops', type = 'error', description = message or 'Das geht gerade nicht.' }) end
end

---@param id number
local function draw(id)
	local place, shop = places[id], State.shops[id]

	if not place or not place.near or not shop or not shop.delivery then return end
	if not pcall(lib.requestModel, MODEL, 5000) or places[id] ~= place or not place.near then return end

	local wanted = {}

	for _, crate in ipairs(shop.crates or {}) do wanted[crate.id] = crate end

	for crateId, prop in pairs(place.props) do
		if not wanted[crateId] or wanted[crateId].slot ~= prop.slot then
			exports.ox_target:removeLocalEntity(prop.entity)
			DeleteEntity(prop.entity)
			place.props[crateId] = nil
		end
	end

	for crateId, crate in pairs(wanted) do
		if not place.props[crateId] then
			local coords, heading = Crates.spot(shop.delivery, crate.slot)
			local entity = CreateObjectNoOffset(MODEL, coords.x, coords.y, coords.z, false, true, false)

			if entity and entity ~= 0 then
				SetEntityAsMissionEntity(entity, true, true)
				SetEntityHeading(entity, heading)
				FreezeEntityPosition(entity, true)
				place.props[crateId] = { entity = entity, slot = crate.slot }

				exports.ox_target:addLocalEntity(entity, {
					{
						name = ('playershops_crate_%d'):format(crateId), label = ('Karton nehmen: %s (%d Stück)'):format(crate.label, crate.count), icon = 'fas fa-box', distance = 2.2,
						canInteract = function()
							if not State.role(id) or State.carrying then return false end

							-- Erst den oberen
							for _, other in ipairs(State.shops[id].crates) do
								if other.slot > crate.slot and other.slot % CELLS == crate.slot % CELLS then return false end
							end

							return true
						end,
						onSelect = function() pickUp(id, crate) end,
					},
				})
			end
		end
	end

	SetModelAsNoLongerNeeded(MODEL)
end

---@param id number
function Crates.sync(id)
	local shop = State.shops[id]
	local key = shop and shop.delivery and json.encode(shop.delivery, { sort_keys = true })
	local place = places[id]

	if place and place.key ~= key then
		place.point:remove()
		removeProps(id)
		places[id], place = nil, nil
	end

	if not key then return end

	if not place then
		place = { key = key, near = false, props = {} }
		places[id] = place

		place.point = lib.points.new({
			coords = vec3(shop.delivery.x, shop.delivery.y, shop.delivery.z), distance = 60.0,
			onEnter = function()
				place.near = true
				draw(id)
			end,
			onExit = function()
				place.near = false
				removeProps(id)
			end,
		})
	else
		CreateThread(function() draw(id) end)
	end
end

-- ---------------------------------------------------------------------------
-- Tragen
-- ---------------------------------------------------------------------------
---@type table<number, { entity: number, ped: number }> Spieler -> Karton in seinen Haenden
local held = {}

---@param playerId number
local function letGo(playerId)
	local entry = held[playerId]

	held[playerId] = nil

	if entry and DoesEntityExist(entry.entity) then DeleteEntity(entry.entity) end
end

---@param playerId number
---@param ped number
local function hold(playerId, ped)
	if not pcall(lib.requestModel, MODEL, 5000) then return end

	local coords = GetEntityCoords(ped)
	local entity = CreateObject(MODEL, coords.x, coords.y, coords.z, false, false, false)
	local carry = cfg.carry

	SetModelAsNoLongerNeeded(MODEL)
	SetEntityCollision(entity, false, false)
	AttachEntityToEntity(entity, ped, GetPedBoneIndex(ped, carry.bone), carry.pos.x, carry.pos.y, carry.pos.z, carry.rot.x, carry.rot.y, carry.rot.z, true, true, false, true, 1, true)
	held[playerId] = { entity = entity, ped = ped }
end

local BLOCKED = { 21, 22, 23, 24, 25, 36, 37, 44, 47, 140, 141, 142, 257, 263 }

---Solange man selbst traegt: beide Haende voll, kein Rennen, kein Springen, kein Einsteigen.
local function carryLoop()
	local carry, carried = cfg.carry, State.carrying

	lib.requestAnimDict(carry.dict)
	lib.showTextUI(('Karton: %s (%d Stück)  \n[G] Abstellen'):format(carried.label, carried.count), { position = 'left-center', icon = 'box' })
	LocalPlayer.state:set('invBusy', true, true)
	SetCurrentPedWeapon(cache.ped, `WEAPON_UNARMED`, true)

	while State.carrying do
		Wait(0)

		for i = 1, #BLOCKED do DisableControlAction(0, BLOCKED[i], true) end

		if not IsEntityPlayingAnim(cache.ped, carry.dict, carry.clip, 3) then
			TaskPlayAnim(cache.ped, carry.dict, carry.clip, 8.0, -8.0, -1, 49, 0.0, false, false, false)
		end

		if IsDisabledControlJustPressed(0, 47) and not lib.progressActive() or IsEntityDead(cache.ped) or cache.vehicle then
			TriggerServerEvent('playershops:putDown')
			Wait(600)
		end
	end

	StopAnimTask(cache.ped, carry.dict, carry.clip, 2.0)
	RemoveAnimDict(carry.dict)
	LocalPlayer.state:set('invBusy', false, true)
	lib.hideTextUI()
end

CreateThread(function()
	while true do
		Wait(300)

		local seen = {}
		local own = LocalPlayer.state.playershopsCrate

		if own and not State.carrying then
			State.carrying = own
			CreateThread(carryLoop)
		elseif not own then
			State.carrying = nil
		end

		for _, player in ipairs(GetActivePlayers()) do
			local playerId = GetPlayerServerId(player)
			local ped = GetPlayerPed(player)

			if ped ~= 0 and Player(playerId).state.playershopsCrate then
				seen[playerId] = true

				if held[playerId] and (held[playerId].ped ~= ped or not DoesEntityExist(held[playerId].entity)) then letGo(playerId) end
				if not held[playerId] then hold(playerId, ped) end
			end
		end

		for playerId in pairs(held) do
			if not seen[playerId] then letGo(playerId) end
		end
	end
end)

function Crates.clear()
	for id, place in pairs(places) do
		removeProps(id)
		place.point:remove()
	end

	for playerId in pairs(held) do letGo(playerId) end

	if State.carrying then
		State.carrying = nil
		ClearPedTasks(cache.ped)
		LocalPlayer.state:set('invBusy', false, true)
		lib.hideTextUI()
	end
end

return Crates
