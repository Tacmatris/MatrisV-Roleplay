if not lib then return end

---Standorte aus dem Creator. Ein Standort ist einer von vier Typen:
---  ped    ein NPC, der hingestellt wird
---  prop   ein Prop, das hingestellt wird
---  world  ein Prop, das schon auf der Map steht
---  point  nur eine Stelle in der Welt
---Angeschaut wird immer das Prop oder der NPC selbst. Alles ist lokal beim Spieler, nichts wird synchronisiert.
local Utils = require 'modules.utils.client'

local Spots = {}

---@type table<number, true>
local entities = {}

local RENDER_DISTANCE = 80
local TARGET_DISTANCE = 2.5

---@param kind 'ped' | 'prop'
---@param model any
---@return boolean
function Spots.isValid(kind, model)
	if type(model) ~= 'string' or model == '' then return false end

	local hash = joaat(model)

	if not IsModelInCdimage(hash) then return false end
	if kind == 'ped' then return IsModelAPed(hash) and true or false end

	return not IsModelAPed(hash) and not IsModelAVehicle(hash)
end

---@param entity number
---@param kind 'ped' | 'prop'
---@param coords { x: number, y: number, z: number } Hoehe des Bodens
---@param heading number
function Spots.move(entity, kind, coords, heading)
	if kind == 'ped' then
		SetEntityCoords(entity, coords.x, coords.y, coords.z, false, false, false, false)
	else
		-- Der Nullpunkt liegt je nach Prop unten oder in der Mitte
		local min = GetModelDimensions(GetEntityModel(entity))

		SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z - min.z, false, false, false)
	end

	SetEntityHeading(entity, heading)
end

---@param kind 'ped' | 'prop'
---@param model string
---@param coords { x: number, y: number, z: number }
---@param heading number
---@return number? entity
function Spots.spawn(kind, model, coords, heading)
	if not Spots.isValid(kind, model) then return end

	local hash = joaat(model)

	if not pcall(lib.requestModel, hash, 10000) then return end

	local entity

	if kind == 'ped' then
		entity = CreatePed(0, hash, coords.x, coords.y, coords.z, heading, false, true)
		SetBlockingOfNonTemporaryEvents(entity, true)
	else
		entity = CreateObjectNoOffset(hash, coords.x, coords.y, coords.z, false, false, false)
	end

	SetModelAsNoLongerNeeded(hash)

	if not DoesEntityExist(entity) then return end

	entities[entity] = true

	Spots.move(entity, kind, coords, heading)
	FreezeEntityPosition(entity, true)
	SetEntityInvincible(entity, true)

	return entity
end

---@param entity number
function Spots.isOwn(entity)
	return entities[entity] == true
end

---@param entity number?
function Spots.delete(entity)
	if not entity then return end

	entities[entity] = nil
	Utils.DeleteEntity(entity)
end

---@param spot table
---@param option OxTargetOption
---@param radius number?
---@return fun() remove
local function addZone(spot, option, radius)
	local zoneId = Utils.CreateSphereZone(spot, option, radius)

	return function() exports.ox_target:removeZone(zoneId, true) end
end

---@param point table
---@param entity number
local function addTarget(point, entity)
	-- Props ohne Kollision kann man nicht anschauen, sie bekommen stattdessen eine Zone
	if point.kind == 'prop' then
		local timeout = 10

		while not DoesEntityHavePhysics(entity) and timeout > 0 do
			timeout -= 1
			Wait(50)

			if point.entity ~= entity then return end
		end

		if timeout == 0 then
			local min, max = GetModelDimensions(GetEntityModel(entity))
			local center = GetOffsetFromEntityInWorldCoords(entity, (min.x + max.x) / 2, (min.y + max.y) / 2, (min.z + max.z) / 2)

			point.removeTarget = addZone(center, point.option, math.min(math.max(#(max - min) / 2, 0.5), 3.0))
			return
		end
	end

	exports.ox_target:addLocalEntity(entity, { point.option })

	point.removeTarget = function() exports.ox_target:removeLocalEntity(entity) end
end

local function despawn(point)
	point.wanted = false

	if point.removeTarget then
		point.removeTarget()
		point.removeTarget = nil
	end

	Spots.delete(point.entity)
	point.entity = nil
end

local function spawn(point)
	if point.wanted then return end

	point.wanted = true

	-- Das Laden dauert, die Schleife von ox_lib soll nicht darauf warten
	CreateThread(function()
		if point.loading then return end

		point.loading = true
		local entity = Spots.spawn(point.kind, point.model, point.coords, point.heading)
		point.loading = false

		if not entity then return end
		if not point.wanted then return Spots.delete(entity) end

		point.entity = entity

		if point.kind == 'ped' and point.scenario then
			TaskStartScenarioInPlace(entity, point.scenario, 0, true)
		end

		addTarget(point, entity)
	end)
end

---@param spot { type: string, x: number, y: number, z: number, h: number, r?: number, model?: string, scenario?: string }
---@param option OxTargetOption
---@param hasAccess boolean NPCs und Props stehen fuer alle da, Zonen nur fuer Spieler mit Zugriff
---@return { remove: fun() }
function Spots.create(spot, option, hasAccess)
	option.distance = TARGET_DISTANCE

	if spot.type ~= 'ped' and spot.type ~= 'prop' then
		local removeZone = hasAccess and addZone(spot, option, spot.r)

		return {
			remove = function()
				if removeZone then removeZone() end
				removeZone = nil
			end
		}
	end

	local point = lib.points.new({
		coords = vec3(spot.x, spot.y, spot.z),
		distance = RENDER_DISTANCE,
		heading = spot.h or 0.0,
		kind = spot.type,
		model = spot.model,
		scenario = spot.scenario,
		option = option,
		onEnter = spawn,
		onExit = despawn,
	})

	return {
		remove = function()
			despawn(point)
			point:remove()
		end
	}
end

AddEventHandler('onResourceStop', function(resource)
	if resource ~= cache.resource then return end

	for entity in pairs(entities) do
		if DoesEntityExist(entity) then DeleteEntity(entity) end
	end
end)

return Spots
