if not lib then return end

---Bezahlen an der Kasse: bar oder mit der Karte am Lesegeraet.
local Checkout = {}

local cfg = require 'modules.stores.shared'.cfg
local Carry = require 'modules.carry.client'
local Utils = require 'modules.utils.client'

local function notify(kind, text)
	lib.notify({ id = 'store', type = kind, description = text })
end

---@class CheckoutData
---@field coords vector3 Kasse
---@field entity? number Kassen-Prop
---@field total number
---@field text string
---@field pay fun(): number | false, string?

---Bar: Geld hinhalten, Korb ist weg, Ware im Inventar.
---@param data CheckoutData
function Checkout.cash(data)
	local ped = cache.ped

	TaskTurnPedToFaceCoord(ped, data.coords.x, data.coords.y, data.coords.z, 700)
	Wait(600)

	local cash = Carry.create(joaat('prop_anim_cash_note'), GetEntityCoords(ped))

	if cash then AttachEntityToEntity(cash, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true) end

	Utils.PlayAnim(0, 'mp_common', 'givetake1_a', 6.0, 4.0, 1800, 50, 0.0, false, false, false)
	Wait(1300)

	local success, message = data.pay()

	if cash then Utils.DeleteEntity(cash) end

	if success then
		SendNUIMessage({ action = 'oxsSound', name = 'till', volume = 0.6 })
		notify('success', ('Bezahlt: %s'):format(data.text))
	else
		notify('error', message or 'Das hat nicht geklappt.')
	end
end

---@class StoreTerminal
---@field model string
---@field lies? boolean Tasten zeigen beim unbewegten Model nach oben. Ohne diese Angabe ist es ein Wandgeraet und wird hingelegt.
---@field turn? number Grad, falls es seitlich oder verkehrt herum liegt

---@return number? model, StoreTerminal? entry
local function terminalModel()
	for i = 1, #cfg.terminal do
		local entry = cfg.terminal[i]
		local hash = joaat(entry.model)

		if IsModelInCdimage(hash) and IsModelValid(hash) then return hash, entry end
	end
end

---Setzt ein Prop mit seiner Mitte an einen Punkt.
---@param entity number
---@param point vector3
---@param rotation vector3
local function place(entity, point, rotation)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local centre = (min + max) / 2

	SetEntityRotation(entity, rotation.x, rotation.y, rotation.z, 2, false)
	SetEntityCoordsNoOffset(entity, point.x, point.y, point.z, false, false, false)

	local offset = GetOffsetFromEntityInWorldCoords(entity, centre.x, centre.y, centre.z) - point

	SetEntityCoordsNoOffset(entity, point.x - offset.x, point.y - offset.y, point.z - offset.z, false, false, false)
end

---Stellt ein Prop mit seinem tiefsten Punkt auf eine Hoehe.
---@param entity number
---@param height number
local function rest(entity, height)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local lowest

	for i = 0, 7 do
		local corner = GetOffsetFromEntityInWorldCoords(entity, i & 1 == 0 and min.x or max.x, i & 2 == 0 and min.y or max.y, i & 4 == 0 and min.z or max.z)

		if not lowest or corner.z < lowest then lowest = corner.z end
	end

	local coords = GetEntityCoords(entity)

	SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z + height - lowest, false, false, false)
end

---Hoehe der Theke an dieser Stelle.
---@param point vector3
---@param above number
---@param below number
---@param ignore number?
---@return number?
local function surfaceAt(point, above, below, ignore)
	local handle = StartExpensiveSynchronousShapeTestLosProbe(point.x, point.y, point.z + above, point.x, point.y, point.z - below, 1 | 16, ignore or cache.ped, 4)
	local _, hit, coords = GetShapeTestResult(handle)

	if hit and hit ~= 0 and type(coords) == 'vector3' then return coords.z end
end

---Kleinkram, der auf der Theke schon im Weg steht (Schokolade, Spendendose, Zeitungen).
---@param centre vector3
---@param till number?
---@return { entity: number, low: number, high: number }[]
local function counterProps(centre, till)
	local found = {}

	for _, entity in ipairs(GetGamePool('CObject')) do
		if entity ~= till and #(GetEntityCoords(entity) - centre) < 1.5 and not IsEntityAttached(entity) and IsEntityVisible(entity) then
			local min, max = GetModelDimensions(GetEntityModel(entity))
			local size = max - min
			local low = GetOffsetFromEntityInWorldCoords(entity, 0.0, 0.0, min.z).z
			local high = GetOffsetFromEntityInWorldCoords(entity, 0.0, 0.0, max.z).z

			if low > high then low, high = high, low end

			-- Grosse Moebel und die Theke selbst zaehlen nicht
			if math.max(size.x, size.y, size.z) < 0.9 then found[#found + 1] = { entity = entity, low = low, high = high } end
		end
	end

	return found
end

---Ein freier Platz auf der Theke neben der Kasse.
---@param data CheckoutData
---@param direction vector3 vom Spieler zur Kasse, waagerecht
---@param right vector3
---@param width number so viel Platz braucht das Lesegeraet
---@param card number und die Karte daneben
---@return vector3 point, number side 1 = rechts der Kasse, -1 = links
local function findSpot(data, direction, right, width, card)
	local till = data.entity and DoesEntityExist(data.entity) and data.entity or nil
	local ped = GetEntityCoords(cache.ped)
	local half, front, level = 0.0, 0.0, nil

	if till then
		local min, max = GetModelDimensions(GetEntityModel(till))

		for i = 0, 7 do
			local corner = GetOffsetFromEntityInWorldCoords(till, i & 1 == 0 and min.x or max.x, i & 2 == 0 and min.y or max.y, i & 4 == 0 and min.z or max.z)
			local offset = corner - data.coords

			half = math.max(half, math.abs(offset.x * right.x + offset.y * right.y))
			front = math.max(front, math.abs(offset.x * direction.x + offset.y * direction.y))
			level = math.min(level or corner.z, corner.z)
		end
	end

	local base = vec3(data.coords.x, data.coords.y, level or ped.z + 0.05)
	local above, below = till and 0.3 or 0.5, till and 0.25 or 0.35
	local obstacles = counterProps(base, till)
	local need = width / 2
	local best, bestScore, bestSide
	local options = {}

	for _, side in ipairs({ 1, -1 }) do
		for step = 0, 4 do
			-- Vorn, auf der Seite des Spielers, ist es am besten
			options[#options + 1] = { x = side * (half + need + 0.03), y = -front * 0.6 + step * 0.07, side = side, cost = step * 0.3 + (side == 1 and 0.0 or 0.1) }
		end
	end

	-- Notfalls vor die Kasse
	options[#options + 1] = { x = 0.0, y = -(front + need + 0.03), side = 1, cost = 1.4 }

	for i = 1, #options do
		local option = options[i]
		local point = base + right * option.x + direction * option.y
		local lowest, highest
		local score = option.cost

		for _, corner in ipairs({ vec2(0.0, 0.0), vec2(-need, -need), vec2(need, -need), vec2(-need, need), vec2(need, need) }) do
			local height = surfaceAt(point + right * corner.x + direction * corner.y, above, below, till)

			if height then
				lowest, highest = math.min(lowest or height, height), math.max(highest or height, height)
			else
				-- Neben der Theke
				score += 4.0
			end
		end

		if lowest then
			-- Da steht etwas mit eigener Kollision
			if highest - lowest > 0.02 then score += 3.0 end

			point = vec3(point.x, point.y, highest)
		end

		for j = 1, #obstacles do
			local obstacle = obstacles[j]

			-- Flache Aufkleber und alles, was nicht auf dieser Hoehe steht, stoert nicht
			if obstacle.high > point.z + 0.015 and obstacle.low < point.z + 0.15 then
				local min, max = GetModelDimensions(GetEntityModel(obstacle.entity))
				local offset = GetOffsetFromEntityGivenWorldCoords(obstacle.entity, point.x, point.y, point.z)

				if offset.x > min.x - need and offset.x < max.x + need and offset.y > min.y - need and offset.y < max.y + need then score += 2.0 end

				-- Die Karte braucht auch etwas Platz
				local beside = point + right * (option.side * (need + card))

				offset = GetOffsetFromEntityGivenWorldCoords(obstacle.entity, beside.x, beside.y, beside.z)

				if offset.x > min.x and offset.x < max.x and offset.y > min.y and offset.y < max.y then score += 0.5 end
			end
		end

		if not bestScore or score < bestScore then best, bestScore, bestSide = point, score, option.side end
	end

	return best, bestSide
end

---Karte: eigene Kamera, die Karte mit der Maus ans Lesegeraet halten, es piept, bezahlt.
---@param data CheckoutData
function Checkout.card(data)
	local ped = cache.ped
	local model, entry = terminalModel()
	local reader = model and Carry.create(model, data.coords)
	local card = Carry.create(joaat(cfg.card), data.coords)

	if not reader or not card then
		if reader then Utils.DeleteEntity(reader) end
		if card then Utils.DeleteEntity(card) end

		-- Ohne Props keine Ansicht, bezahlen soll trotzdem gehen
		local success, message = data.pay()

		return notify(success and 'success' or 'error', success and ('Bezahlt: %s'):format(data.text) or message or 'Karte abgelehnt.')
	end

	---@cast entry StoreTerminal
	local eyes = GetEntityCoords(ped)
	local direction = vec3(data.coords.x - eyes.x, data.coords.y - eyes.y, 0.0)

	direction = #direction > 0.05 and direction / #direction or GetEntityForwardVector(ped)
	direction = vec3(direction.x, direction.y, 0.0)

	local right = vec3(direction.y, -direction.x, 0.0)
	local yaw = math.deg(math.atan(-direction.x, direction.y))
	local min, max = GetModelDimensions(model)
	local size = math.max(max.x - min.x, max.y - min.y, max.z - min.z)
	local cardMin, cardMax = GetModelDimensions(joaat(cfg.card))
	local cardHalf = math.max(cardMax.x - cardMin.x, cardMax.y - cardMin.y, cardMax.z - cardMin.z) / 2
	-- Ab hier beruehren sich Karte und Lesegeraet nicht mehr
	local clear = size / 2 + cardHalf

	local lean = cfg.terminalLean
	local base, side = findSpot(data, direction, right, size, cardHalf)

	-- Das Lesegeraet liegt auf der Theke, das obere Ende ist angehoben: So schaut es den Spieler an.
	place(reader, base, vec3(entry.lies and lean or lean - 90.0, 0.0, yaw + (entry.turn or 0.0)))
	rest(reader, base.z + 0.002)
	FreezeEntityPosition(reader, true)
	FreezeEntityPosition(card, true)

	local thickness = math.min(max.x - min.x, max.y - min.y, max.z - min.z)
	local middle = (min + max) / 2
	local slope = math.rad(lean)
	-- Mitte der Tastenflaeche
	local face = GetOffsetFromEntityInWorldCoords(reader, middle.x, middle.y, middle.z) + (vec3(0.0, 0.0, math.cos(slope)) - direction * math.sin(slope)) * (thickness / 2)

	-- Kamera ueber der Theke, auf der Seite des Spielers
	local pitch = math.rad(52.0)
	local distance = math.max(0.35, size * 2.8)
	local target = face - direction * (clear * 0.3) + right * (side * clear * 0.2)
	local position = target - direction * (math.cos(pitch) * distance) + vec3(0.0, 0.0, math.sin(pitch) * distance)

	TaskTurnPedToFaceCoord(ped, data.coords.x, data.coords.y, data.coords.z, 500)

	local camera = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', position.x, position.y, position.z, -52.0, 0.0, yaw, 45.0, false, 2)

	SetCamNearClip(camera, 0.02)
	SetCamActive(camera, true)
	RenderScriptCams(true, true, 450, true, true)
	SetEntityLocallyInvisible(ped)
	SendNUIMessage({ action = 'oxsTerminal', data = { text = data.text, state = 'ready' } })

	-- Die Karte liegt zuerst flach neben dem Lesegeraet, auf der Seite, die von der Kasse weg zeigt.
	-- x = nach rechts, y = vom Spieler weg, beides in Metern auf der Theke
	local x, y = side * (clear + 0.02), -clear * 0.4
	local outer, inner = clear * 1.7, size * 0.4
	local held, sway = 0, 0.0
	local finished, success, message = false, false, nil
	local started = GetGameTimer()

	while not finished do
		Wait(0)
		DisableAllControlActions(0)
		-- Sprechen geht weiter
		EnableControlAction(0, 249, true)
		SetEntityLocallyInvisible(ped)
		HideHudAndRadarThisFrame()

		if PlayerData.dead or GetGameTimer() - started > 45000 then break end

		if IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 25) then break end

		x += GetDisabledControlNormal(0, 1) * clear * 0.35
		y -= GetDisabledControlNormal(0, 2) * clear * 0.35

		-- Nicht in die Kasse hinein
		x = side == 1 and math.max(-inner, math.min(outer, x)) or math.max(-outer, math.min(inner, x))
		y = math.max(-clear * 1.5, math.min(clear * 0.6, y))
		sway += GetFrameTime()

		local near = math.sqrt(x * x + y * y)
		local close = near < size * 0.36
		-- 0 = flach ueber der Theke, 1 = parallel dicht ueber den Tasten
		local part = math.max(0.0, math.min(1.0, (clear * 1.3 - near) / (clear * 0.3)))

		part = part * part * (3 - 2 * part)

		local low = base.z + 0.012
		local high = face.z + y * math.tan(slope) + 0.012 / math.cos(slope)
		local hover = (math.sin(sway * 1.5) + 1.0) * 0.0008
		local spot = face + right * x + direction * y

		-- Die bedruckte Seite zeigt nach oben, die Schrift zum Spieler
		place(card, vec3(spot.x, spot.y, low + (high - low) * part + hover), vec3(90.0 - lean * part, 0.0, yaw + 180.0))

		if close then
			held += GetFrameTime()

			if held > 0.45 then
				SendNUIMessage({ action = 'oxsTerminal', data = { text = data.text, state = 'busy' } })

				success, message = data.pay()
				finished = true

				SendNUIMessage({ action = 'oxsSound', name = success and 'beep' or 'denied', volume = 0.8 })
				SendNUIMessage({ action = 'oxsTerminal', data = { text = data.text, state = success and 'paid' or 'denied' } })

				local stop = GetGameTimer() + 1400

				while GetGameTimer() < stop do
					DisableAllControlActions(0)
					SetEntityLocallyInvisible(ped)
					HideHudAndRadarThisFrame()
					Wait(0)
				end
			end
		else
			held = 0
		end
	end

	SendNUIMessage({ action = 'oxsTerminal' })
	RenderScriptCams(false, true, 400, true, true)
	DestroyCam(camera, false)
	Utils.DeleteEntity(reader)
	Utils.DeleteEntity(card)

	if finished then
		notify(success and 'success' or 'error', success and ('Mit Karte bezahlt: %s'):format(data.text) or message or 'Karte abgelehnt.')
	end
end

return Checkout
