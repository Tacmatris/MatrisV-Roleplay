---Stellen im Spiel aussuchen: Punkt, Lieferplatz, Tuer.
local Place = {}

local cfg = lib.load('config')
local Crates = require 'client.crates'

---@param ignore number?
---@return boolean hit, vector3 coords, number entity
local function aim(ignore)
	local rotation = GetGameplayCamRot(2)
	local pitch, yaw = math.rad(rotation.x), math.rad(rotation.z)
	local flat = math.cos(pitch)
	local from = GetGameplayCamCoord()
	local to = from + vec3(-math.sin(yaw) * flat, math.cos(yaw) * flat, math.sin(pitch)) * 15.0
	local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1 | 16, ignore or cache.ped, 4)
	local _, hit, coords, _, entity = GetShapeTestResult(handle)

	hit = hit == true or hit == 1

	return hit, hit and coords or to, entity
end

local BLOCKED = { 14, 15, 16, 17, 24, 25, 37, 38, 140, 141, 142, 177, 200, 257 }

---@param text string
---@param step fun(hit: boolean, coords: vector3, entity: number): any
---@return any result nil = abgebrochen
local function run(text, step)
	local result

	lib.showTextUI(text, { position = 'left-center' })

	while true do
		Wait(0)

		for i = 1, #BLOCKED do DisableControlAction(0, BLOCKED[i], true) end

		local hit, coords, entity = aim()

		result = step(hit, coords, entity)

		if result ~= nil or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then break end
	end

	lib.hideTextUI()

	return result
end

---@param text string
---@return { x: number, y: number, z: number }?
function Place.point(text)
	return run(('%s  \n[E] Auswählen  \n[Rücktaste] Abbrechen'):format(text), function(hit, coords)
		DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.1, 0.1, 0.1, 255, 150, 60, 200, false, false, 2, false, nil, nil, false)

		if hit and IsDisabledControlJustPressed(0, 38) then return { x = coords.x, y = coords.y, z = coords.z } end
	end)
end

---Zeigt die Kartons so, wie sie spaeter stehen.
---@return { x: number, y: number, z: number, h: number }?
function Place.delivery()
	local model = joaat(cfg.delivery.model)

	if not pcall(lib.requestModel, model, 5000) then return end

	local ghosts = {}
	local heading = math.floor(GetEntityHeading(cache.ped) / 15 + 0.5) * 15.0

	for slot = 0, cfg.delivery.columns * cfg.delivery.rows - 1 do
		local coords = GetEntityCoords(cache.ped)
		local entity = CreateObjectNoOffset(model, coords.x, coords.y, coords.z, false, true, false)

		SetEntityAlpha(entity, 170, false)
		SetEntityCollision(entity, false, false)
		FreezeEntityPosition(entity, true)
		ghosts[slot] = entity
	end

	SetModelAsNoLongerNeeded(model)

	local result = run('Lieferplatz: auf den Boden schauen  \n[Mausrad] Drehen  \n[E] Hinstellen  \n[Rücktaste] Abbrechen', function(hit, coords)
		if IsDisabledControlJustPressed(0, 15) then heading += 15.0 elseif IsDisabledControlJustPressed(0, 14) then heading -= 15.0 end

		local place = { x = coords.x, y = coords.y, z = coords.z, h = heading % 360 }

		for slot, entity in pairs(ghosts) do
			local spot, turn = Crates.spot(place, slot)

			SetEntityCoordsNoOffset(entity, spot.x, spot.y, spot.z, false, false, false)
			SetEntityHeading(entity, turn)
		end

		if hit and IsDisabledControlJustPressed(0, 38) then return place end
	end)

	for _, entity in pairs(ghosts) do DeleteEntity(entity) end

	return result
end

---@return { x: number, y: number, z: number, model: number }?
function Place.door()
	local outlined

	local function outline(entity)
		if outlined == entity then return end
		if outlined and DoesEntityExist(outlined) then SetEntityDrawOutline(outlined, false) end

		outlined = entity

		if entity then
			SetEntityDrawOutlineColor(255, 150, 60, 255)
			SetEntityDrawOutline(entity, true)
		end
	end

	local result = run('Geschlossene Tür anschauen  \n[E] Auswählen  \n[Rücktaste] Abbrechen', function(hit, _, entity)
		local door = hit and entity ~= 0 and GetEntityType(entity) == 3 and entity or nil

		outline(door)

		if door and IsDisabledControlJustPressed(0, 38) then
			local coords = GetEntityCoords(door)

			return { x = coords.x, y = coords.y, z = coords.z, model = GetEntityModel(door) }
		end
	end)

	outline()

	return result
end

return Place
