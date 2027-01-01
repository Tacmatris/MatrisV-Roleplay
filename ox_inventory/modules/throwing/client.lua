if not lib then return end

---Zielen vor dem Wurf: Flugbahn zeigen, Weite und Kraft einstellen.
local Aim = {}

local Throwing = require 'modules.throwing.shared'

-- Waehrend des Zielens gesperrt: Schiessen, Nahkampf, Deckung, Springen, Waffenrad, Einsteigen
local DISABLED = { 14, 15, 16, 17, 21, 22, 23, 24, 25, 37, 38, 44, 45, 47, 58, 99, 100, 140, 141, 142, 143, 200, 241, 242, 257, 261, 262, 263, 264 }

---@class AimOptions
---@field label string
---@field range number
---@field drag number
---@field stance { dict: string, clip: string }
---@field ground fun(coords: vector3, ignore?: number, depth?: number): vector3?
---@field hand fun(): vector3

---@param start vector3
---@param direction vector3
---@param points number[][]
local function drawPath(start, direction, points)
	local previous = start

	for i = 1, #points do
		local point = points[i]
		local coords = vec3(start.x + direction.x * point[1], start.y + direction.y * point[1], start.z + point[2])

		DrawLine(previous.x, previous.y, previous.z, coords.x, coords.y, coords.z, 255, 150, 60, 200)
		previous = coords
	end
end

---@param options AimOptions
---@return { distance: number, hardness: number, target: vector3 }? nil = abgebrochen
function Aim.run(options)
	local distance = math.min(options.range, math.max(3.0, options.range * 0.4))
	local hardness = 0.4
	local points, target = {}, nil
	local updated, dirty = 0, true
	local result

	local function send()
		SendNUIMessage({
			action = 'oxsAim',
			data = { label = options.label, distance = distance, range = options.range, hardness = hardness },
		})
	end

	send()

	while true do
		Wait(0)

		local ped = cache.ped

		if PlayerData.dead or PlayerData.cuffed or cache.vehicle or LocalPlayer.state.invOpen or LocalPlayer.state.invBusy
			or IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedSwimming(ped) then
			break
		end

		for i = 1, #DISABLED do DisableControlAction(0, DISABLED[i], true) end

		if not IsEntityPlayingAnim(ped, options.stance.dict, options.stance.clip, 3) then
			TaskPlayAnim(ped, options.stance.dict, options.stance.clip, 4.0, 4.0, -1, 49, 0.0, false, false, false)
		end

		-- Der Charakter schaut dorthin, wo die Kamera hinschaut
		local heading = GetGameplayCamRot(2).z
		local radians = math.rad(heading)
		local direction = vec3(-math.sin(radians), math.cos(radians), 0.0)

		SetEntityHeading(ped, heading)

		-- Weite: je weiter, desto groessere Schritte
		local step = math.max(0.5, distance * 0.06)

		if IsDisabledControlJustPressed(0, 241) or IsDisabledControlJustPressed(0, 15) then
			distance, dirty = math.min(options.range, distance + step), true
		elseif IsDisabledControlJustPressed(0, 242) or IsDisabledControlJustPressed(0, 14) then
			distance, dirty = math.max(1.5, distance - step), true
		end

		if IsDisabledControlPressed(0, 38) then
			hardness, dirty = math.min(1.0, hardness + GetFrameTime() * 0.8), true
		elseif IsDisabledControlPressed(0, 44) then
			hardness, dirty = math.max(0.0, hardness - GetFrameTime() * 0.8), true
		end

		local start = options.hand()

		if dirty or GetGameTimer() - updated > 120 then
			local feet = GetEntityCoords(ped).z - 1.0
			local flat = vec3(start.x + direction.x * distance, start.y + direction.y * distance, start.z + 1.5)
			local ground = options.ground(flat, ped, 40.0)

			target = ground or vec3(flat.x, flat.y, feet)

			local fall = start.z - target.z
			local speed, angle = Throwing.solve(distance, hardness, options.drag, fall)

			points = Throwing.path(speed, angle, options.drag, fall)
			updated = GetGameTimer()

			if dirty then send() end

			dirty = false
		end

		target = vec3(start.x + direction.x * distance, start.y + direction.y * distance, target.z)
		drawPath(start, direction, points)
		DrawMarker(25, target.x, target.y, target.z + 0.03, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.6, 0.6, 0.6, 255, 150, 60, 200, false, false, 2, false, nil, nil, false)

		if IsDisabledControlJustPressed(0, 24) then
			result = { distance = distance, hardness = hardness, target = target }
			break
		elseif IsDisabledControlJustPressed(0, 25) or IsDisabledControlJustPressed(0, 200) then
			break
		end
	end

	SendNUIMessage({ action = 'oxsAim' })

	-- Derselbe Klick soll nicht noch schlagen oder das Pausenmenue oeffnen
	CreateThread(function()
		local stop = GetGameTimer() + 500

		while GetGameTimer() < stop do
			for i = 1, #DISABLED do DisableControlAction(0, DISABLED[i], true) end

			Wait(0)
		end
	end)

	return result
end

return Aim
