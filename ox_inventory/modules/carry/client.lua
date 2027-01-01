if not lib then return end

---Zeigt bei allen Spielern, was sie tragen: Korb (rechts, mit sichtbarer Ware), einzelne Ware (rechts), Geldtasche (links).
---Die Props sind nur lokal und haengen an der Hand, deshalb laufen alle Emotes normal weiter.
local Carry = {}

local Drops = require 'modules.drops.client'
local DropRules = require 'modules.drops.shared'

local stores = lib.load('data.stores')
local bags = lib.load('data.moneybags').bags

local LEFT_HAND, RIGHT_HAND = 18905, 57005
local GRIP_RIGHT = 28422

local BASKET_ANIM = { dict = 'move_weapon@jerrycan@generic', clip = 'idle' }

---@type table<number, { signature: string, entities: number[] }> Server-ID -> Props
local shown = {}

---@param models (string | number)[]
---@return number?
local function firstModel(models)
	for i = 1, #models do
		local hash = DropRules.hash(models[i])

		if IsModelInCdimage(hash) and IsModelValid(hash) then return hash end
	end
end

---@param model number
---@param coords vector3
---@return number?
local function create(model, coords)
	if not pcall(lib.requestModel, model, 3000) then return end

	local entity = CreateObjectNoOffset(model, coords.x, coords.y, coords.z, false, true, false)

	SetModelAsNoLongerNeeded(model)

	if not entity or entity == 0 then return end

	SetEntityAsMissionEntity(entity, true, true)
	SetEntityCollision(entity, false, false)
	SetEntityInvincible(entity, true)

	return entity
end

local function attach(entity, target, bone, pos, rot, order)
	AttachEntityToEntity(entity, target, bone, pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, true, true, false, true, order, true)
end

---Haengt etwas an seinem Griff in die Hand: oben in der Hand, der Rest baumelt nach unten.
---In Richtung der Finger zeigt beim Handknochen die X-Achse, deshalb wird das Prop um 90 Grad gekippt.
---@param entity number
---@param ped number
---@param bone number
---@param grip { pos: vector3, rot: vector3 }?
local function hang(entity, ped, bone, grip)
	local index = GetPedBoneIndex(ped, bone)

	if grip then return attach(entity, ped, index, grip.pos, grip.rot, 1) end

	local min, max = GetModelDimensions(GetEntityModel(entity))
	local centre, half = (min + max) / 2, (max - min) / 2
	-- Die lange Seite zeigt in Laufrichtung
	local yaw = half.x >= half.y and 90.0 or 0.0
	local sin, cos = math.sin(math.rad(yaw)), math.cos(math.rad(yaw))
	-- Erst um die eigene Achse drehen, dann kippen: oben zeigt zum Handgelenk
	local x, y = centre.x * cos - centre.y * sin, centre.x * sin + centre.y * cos
	local offset = vec3(half.z + 0.07 + centre.z, -y, -x)

	attach(entity, ped, index, offset, vec3(0.0, -90.0, yaw), 1)
end

---Legt die Ware sichtbar in den Korb.
---@param basket number
---@param goods string[]
---@param entities number[]
local function fillBasket(basket, goods, entities)
	local min, max = GetModelDimensions(GetEntityModel(basket))
	local size = max - min
	local coords = GetEntityCoords(basket)
	local columns, rows = 3, 2
	local count = math.min(#goods, stores.basket.visible)

	for i = 1, count do
		local model = Drops.getModel(goods[i])
		local entity = model and create(model, coords)

		if entity then
			local low, high = GetModelDimensions(model)
			local centre, half = (low + high) / 2, (high - low) / 2
			local cell = i - 1
			local column, row, layer = cell % columns, math.floor(cell / columns) % rows, math.floor(cell / (columns * rows))
			local x = min.x + size.x * (0.24 + 0.26 * column)
			local y = min.y + size.y * (0.32 + 0.36 * row)
			local z = min.z + 0.02 + layer * size.z * 0.35
			-- Hohe Sachen schauen oben heraus, sehr grosse werden hingelegt
			local flat = half.z * 2 > size.z * 1.8

			if flat then
				attach(entity, basket, 0, vec3(x - centre.x, y + centre.z, z + half.y - centre.y), vec3(90.0, 0.0, 0.0), 2)
			else
				attach(entity, basket, 0, vec3(x - centre.x, y - centre.y, z + half.z - centre.z), vec3(0.0, 0.0, 0.0), 2)
			end

			entities[#entities + 1] = entity
		end
	end
end

---@param list number[]
local function clear(list)
	for i = #list, 1, -1 do
		if DoesEntityExist(list[i]) then
			DetachEntity(list[i], false, false)
			DeleteEntity(list[i])
		end
	end
end

---@param serverId number
local function remove(serverId)
	local entry = shown[serverId]

	if not entry then return end

	shown[serverId] = nil
	clear(entry.entities)
end

---@param state table?
---@param ped number
local function signatureOf(state, ped)
	if not state or IsPedInAnyVehicle(ped, true) then return '' end

	return ('%s|%s|%s|%s|%s'):format(ped, state.basket and 1 or 0, state.goods and table.concat(state.goods, ',') or '', state.bag or '', state.open and 1 or 0)
end

---@param serverId number
---@param ped number
---@param state table?
local function update(serverId, ped, state)
	local signature = signatureOf(state, ped)
	local entry = shown[serverId]

	if entry and entry.signature == signature then
		if #entry.entities == 0 or DoesEntityExist(entry.entities[1]) then return end
	elseif not entry and signature == '' then
		return
	end

	local old = entry?.entities or {}

	entry = { signature = signature, entities = {} }
	shown[serverId] = entry

	if signature ~= '' then
		local coords = GetEntityCoords(ped)
		local entities = entry.entities

		if state.basket then
			local model = firstModel(stores.basket.models)
			local basket = model and create(model, coords)

			if basket then
				entities[1] = basket
				hang(basket, ped, RIGHT_HAND, stores.basket.grip)
				fillBasket(basket, state.goods or {}, entities)
			end
		elseif state.goods and state.goods[1] then
			local model = Drops.getModel(state.goods[1])
			local entity = model and create(model, coords)

			if entity then
				local x, y, z, pitch = Drops.gripOffset(model)

				entities[#entities + 1] = entity
				attach(entity, ped, GetPedBoneIndex(ped, GRIP_RIGHT), vec3(x, y, z), vec3(pitch, 0.0, 0.0), 1)
			end
		end

		local bag = state.bag and bags[state.bag]
		local model = bag and firstModel(state.open and bag.open or bag.model)
		local entity = model and create(model, coords)

		if entity then
			entities[#entities + 1] = entity
			hang(entity, ped, LEFT_HAND, bag.grip)
		end
	end

	-- Erst jetzt weg mit den alten Props, dann flackert nichts
	clear(old)

	-- Waehrend des Ladens hat sich schon wieder etwas geaendert
	if shown[serverId] ~= entry then clear(entry.entities) end
end

CreateThread(function()
	while true do
		Wait(250)

		local present = {}

		for _, player in ipairs(GetActivePlayers()) do
			local serverId = GetPlayerServerId(player)
			local ped = GetPlayerPed(player)

			if serverId > 0 and ped ~= 0 then
				present[serverId] = true
				update(serverId, ped, Player(serverId).state.oxCarry)
			end
		end

		for serverId in pairs(shown) do
			if not present[serverId] then remove(serverId) end
		end

		-- Arm beim Korbtragen. Jedes andere Emote hat Vorrang, danach geht es von selbst weiter.
		local state = LocalPlayer.state.oxCarry
		local playing = IsEntityPlayingAnim(cache.ped, BASKET_ANIM.dict, BASKET_ANIM.clip, 3)

		if state?.basket and not cache.vehicle then
			if not playing and GetScriptTaskStatus(cache.ped, 0x87B9A382) == 7 and not IsPedRagdoll(cache.ped) then
				lib.requestAnimDict(BASKET_ANIM.dict)
				TaskPlayAnim(cache.ped, BASKET_ANIM.dict, BASKET_ANIM.clip, 4.0, 4.0, -1, 49, 0.0, false, false, false)
			end

			Carry.posing = true
		elseif Carry.posing then
			Carry.posing = nil

			if playing then StopAnimTask(cache.ped, BASKET_ANIM.dict, BASKET_ANIM.clip, 4.0) end
		end
	end
end)

AddEventHandler('onResourceStop', function(resource)
	if resource ~= cache.resource then return end

	for serverId in pairs(shown) do remove(serverId) end
end)

Carry.create = create
Carry.firstModel = firstModel

return Carry
