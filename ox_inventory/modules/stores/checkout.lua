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

---@return number? model, vector3? rotation
local function terminalModel()
	for i = 1, #cfg.terminal do
		local entry = cfg.terminal[i]
		local hash = joaat(entry.model)

		if IsModelInCdimage(hash) and IsModelValid(hash) then return hash, entry.rot end
	end
end

---@param rotation vector3
---@return vector3 forward, vector3 right, vector3 up
local function axes(rotation)
	local pitch, yaw = math.rad(rotation.x), math.rad(rotation.z)
	local forward = vec3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
	local right = vec3(math.cos(yaw), math.sin(yaw), 0.0)
	local up = vec3(math.sin(yaw) * math.sin(pitch), -math.cos(yaw) * math.sin(pitch), math.cos(pitch))

	return forward, right, up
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

---Karte: eigene Kamera, die Karte mit der Maus ans Lesegeraet halten, es piept, bezahlt.
---@param data CheckoutData
function Checkout.card(data)
	local ped = cache.ped
	local model, tilt = terminalModel()
	local reader = model and Carry.create(model, data.coords)
	local card = Carry.create(joaat(cfg.card), data.coords)

	if not reader or not card then
		if reader then Utils.DeleteEntity(reader) end
		if card then Utils.DeleteEntity(card) end

		-- Ohne Props keine Ansicht, bezahlen soll trotzdem gehen
		local success, message = data.pay()

		return notify(success and 'success' or 'error', success and ('Bezahlt: %s'):format(data.text) or message or 'Karte abgelehnt.')
	end

	-- Kamera vor dem Gesicht, schraeg nach unten zur Kasse
	local eyes = GetEntityCoords(ped) + vec3(0.0, 0.0, 0.62)
	local direction = vec3(data.coords.x - eyes.x, data.coords.y - eyes.y, 0.0)

	direction = #direction > 0.05 and direction / #direction or GetEntityForwardVector(ped)

	local position = eyes + direction * 0.3
	local rotation = vec3(-38.0, 0.0, math.deg(math.atan(-direction.x, direction.y)))
	local forward, right, up = axes(rotation)

	TaskTurnPedToFaceCoord(ped, data.coords.x, data.coords.y, data.coords.z, 500)

	local camera = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', position.x, position.y, position.z, rotation.x, rotation.y, rotation.z, 45.0, false, 2)
	local min, max = GetModelDimensions(model)
	local size = math.max(max.x - min.x, max.z - min.z, max.y - min.y)
	-- So weit weg, dass das Lesegeraet knapp die halbe Bildhoehe fuellt
	local depth = math.max(0.28, size * 2.6)
	local unit = depth * 0.41
	local readerPoint = position + forward * depth + up * (unit * 0.12)

	tilt = tilt or vec3(0.0, 0.0, 0.0)

	local readerRotation = vec3(rotation.x + tilt.x, tilt.y, rotation.z + tilt.z)

	place(reader, readerPoint, readerRotation)
	FreezeEntityPosition(reader, true)
	FreezeEntityPosition(card, true)

	SetCamNearClip(camera, 0.02)
	SetCamActive(camera, true)
	RenderScriptCams(true, true, 450, true, true)
	SetEntityLocallyInvisible(ped)
	SendNUIMessage({ action = 'oxsTerminal', data = { text = data.text, state = 'ready' } })

	-- Die Karte startet unten rechts
	local x, y = unit * 1.05, -unit * 0.75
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

		x = math.max(-unit * 1.5, math.min(unit * 1.5, x + GetDisabledControlNormal(0, 1) * unit * 0.28))
		y = math.max(-unit * 0.9, math.min(unit * 0.9, y - GetDisabledControlNormal(0, 2) * unit * 0.28))
		sway += GetFrameTime()

		local near = math.sqrt(x * x + (y - unit * 0.12) ^ 2)
		local close = near < unit * 0.38
		-- Am Lesegeraet kommt die Karte von selbst etwas naeher heran
		local lift = close and depth * 0.06 or depth * 0.16
		local point = position + forward * (depth - lift) + right * (x + math.sin(sway * 1.7) * unit * 0.006) + up * (y + math.cos(sway * 1.3) * unit * 0.006)

		place(card, point, vec3(rotation.x + 90.0, 0.0, rotation.z))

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
