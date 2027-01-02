if not lib then return end

---Zeigt bei allen Spielern, was sie tragen: Korb (rechts, mit sichtbarer Ware), einzelne Ware (rechts), Geldtasche (links).
---Die Props sind nur lokal und haengen an der Hand, deshalb laufen alle Emotes normal weiter.
local Carry = {}

local Drops = require 'modules.drops.client'
local DropRules = require 'modules.drops.shared'
local Packing = require 'modules.carry.packing'
local Geometry = require 'modules.stores.geometry'

local stores = lib.load('data.stores')
local bags = lib.load('data.moneybags').bags

local LEFT_HAND, RIGHT_HAND = 18905, 57005
local GRIP_RIGHT = 28422

local DEFAULT_ANIM = { dict = 'move_weapon@jerrycan@generic', clip = 'idle' }

---@type table<number, { model: string, grip?: table, anim?: table, space?: BasketSpace }>
local baskets = {}

for _, entry in ipairs(stores.basket.models) do
	if type(entry) == 'string' then entry = { model = entry } end

	baskets[DropRules.hash(entry.model)] = entry
end

---emote = Korb aus dem Emote-Script, unsere Ware liegt darin
---@type table<number, { signature: string, entities: number[], basket?: number, emote?: number, since?: number }> Server-ID -> Props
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

---Innenraum des Korbs. Ist er nicht nachgemessen, bleibt reichlich Abstand zum Rand.
---@param model number
---@return BasketSpace space, vector3 origin Mitte des Bodens
local function spaceOf(model)
	local min, max = GetModelDimensions(model)
	local space = baskets[model]?.space

	if space then return space, vec3(0.0, 0.0, 0.0) end

	local size = max - min

	return {
		floor = size.z * 0.06, rim = size.z * 0.8, top = size.z * 1.15,
		lower = { size.x * 0.34, size.y * 0.34 }, upper = { size.x * 0.4, size.y * 0.4 },
	}, vec3((min.x + max.x) / 2, (min.y + max.y) / 2, min.z)
end

---Legt die Ware sichtbar in den Korb, jedes Teil mit seinen echten Massen.
---@param basket number
---@param goods string[]
---@param entities number[]
---@param isCurrent fun(): boolean
local function fillBasket(basket, goods, entities, isCurrent)
	local space, origin = spaceOf(DropRules.hash(GetEntityModel(basket)))
	local models, sizes, centres = {}, {}, {}

	for i = 1, #goods do
		local model = #models < stores.basket.visible and Drops.getModel(goods[i])

		-- Die Groesse kennt das Spiel erst sicher, wenn das Model geladen ist
		if model and pcall(lib.requestModel, model, 3000) then
			local low, high = GetModelDimensions(model)
			local index = #models + 1

			models[index], centres[index] = model, (low + high) / 2
			sizes[index] = { x = high.x - low.x, y = high.y - low.y, z = high.z - low.z }
		end
	end

	local places = Packing.pack(space, sizes, function() Wait(0) end)

	for i = 1, #models do
		local place = places[i]

		if place and isCurrent() and DoesEntityExist(basket) then
			local entity = create(models[i], GetEntityCoords(basket))

			if entity then
				local rotation = vec3(place.rot[1], place.rot[2], place.rot[3])

				entities[#entities + 1] = entity

				if DoesEntityExist(basket) then
					attach(entity, basket, 0, origin + vec3(place.x, place.y, place.z) - Geometry.rotate(centres[i], rotation), rotation, 2)
				end
			end
		end

		SetModelAsNoLongerNeeded(models[i])
	end
end

---Stellt den Korb links neben die Fuesse.
---@param basket number
---@param ped number
local function standDown(basket, ped)
	local spot = GetOffsetFromEntityInWorldCoords(ped, -0.48, 0.1, 0.0)
	local found, ground = GetGroundZFor_3dCoord(spot.x, spot.y, spot.z, false)
	local min = GetModelDimensions(GetEntityModel(basket))

	if not found or spot.z - ground > 1.6 then ground = spot.z - 0.98 end

	SetEntityCoordsNoOffset(basket, spot.x, spot.y, ground - min.z, false, false, false)
	SetEntityRotation(basket, 0.0, 0.0, GetEntityHeading(ped) + 90.0, 2, false)
	FreezeEntityPosition(basket, true)
end

---Hat das Emote-Script diesem Spieler einen Korb in die Hand gegeben?
---@param ped number
---@param own number? unser eigener Korb
---@return number? entity
local function emoteBasket(ped, own)
	for _, entity in ipairs(GetGamePool('CObject')) do
		if entity ~= own and baskets[DropRules.hash(GetEntityModel(entity))] and IsEntityAttachedToEntity(entity, ped) then return entity end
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
---@param emote number?
local function signatureOf(state, ped, emote)
	if not state or IsPedInAnyVehicle(ped, true) then return '' end

	return ('%s|%s|%s|%s|%s|%s|%s'):format(ped, state.basket and 1 or 0, state.down and 1 or 0, state.goods and table.concat(state.goods, ',') or '', state.bag or '', state.open and 1 or 0, emote or '')
end

---@type table<string, boolean>
local known = {}
---@type number?
local knownAt

---Der erste eingetragene Befehl, den es auf diesem Server gibt.
---@param list string[]
---@return string?
local function firstCommand(list)
	local now = GetGameTimer()

	if not knownAt or now - knownAt > 15000 then
		knownAt = now
		table.wipe(known)

		for _, command in ipairs(GetRegisteredCommands()) do known[command.name:lower()] = true end
	end

	for _, command in ipairs(list or {}) do
		if known[command:match('^%S+'):lower()] then return command end
	end
end

---@type { command?: string, startedAt?: number, failed: number, worked?: boolean }
local emote = { failed = 0 }

---@param serverId number
---@param ped number
---@param state table?
local function update(serverId, ped, state)
	local entry = shown[serverId]
	local held

	if state?.basket and not state.down then
		held = entry?.emote

		if not held or not DoesEntityExist(held) or not IsEntityAttachedToEntity(held, ped) then held = emoteBasket(ped, entry and entry.basket) end
	end

	local signature = signatureOf(state, ped, held)

	if entry and entry.signature == signature then
		if entry.emote or #entry.entities == 0 or DoesEntityExist(entry.entities[1]) then return end
	elseif not entry and signature == '' then
		return
	end

	-- Das Emote braucht einen Moment, bis sein Korb da ist. So lange nicht schon einen eigenen zeigen.
	if state?.basket and not state.down and not held and signature ~= '' and emote.failed < 2 and not entry?.basket and not entry?.emote and firstCommand(stores.basket.commands) then
		if not entry or not entry.since then
			clear(entry and entry.entities or {})
			shown[serverId] = { signature = 'wait', entities = {}, since = GetGameTimer() }
			return
		elseif GetGameTimer() - entry.since < 1500 then
			return
		end
	end

	local old = entry?.entities or {}

	entry = { signature = signature, entities = {}, emote = held }
	shown[serverId] = entry

	if signature ~= '' then
		local coords = GetEntityCoords(ped)
		local entities = entry.entities
		local function isCurrent() return shown[serverId] == entry end

		if state.basket then
			local basket = held

			if not basket then
				local models = {}

				for i, option in ipairs(stores.basket.models) do models[i] = type(option) == 'string' and option or option.model end

				local model = firstModel(models)

				basket = model and create(model, coords)

				if basket then
					entities[1] = basket
					entry.basket = basket

					if state.down then
						standDown(basket, ped)
					else
						hang(basket, ped, RIGHT_HAND, baskets[model].grip)
					end
				end
			end

			if basket then fillBasket(basket, state.goods or {}, entities, isCurrent) end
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

---Korb, den der eigene Spieler gerade traegt.
---@return number?
function Carry.basket()
	local entry = shown[cache.serverId]
	local entity = entry and (entry.emote or entry.basket)

	return entity and DoesEntityExist(entity) and entity or nil
end

---Armhaltung zum Korb: dieselbe wie im Emote, damit sich beide nicht stoeren.
---@return { dict: string, clip: string }
local function basketAnim()
	local entity = Carry.basket()

	return entity and baskets[DropRules.hash(GetEntityModel(entity))]?.anim or DEFAULT_ANIM
end

---Startet und beendet den Befehl fuer den Korb (data/stores.lua, basket.commands).
---@param wanted boolean
local function runEmote(wanted)
	local entry = shown[cache.serverId]
	local held = entry?.emote and DoesEntityExist(entry.emote)

	if not wanted then
		if emote.command then
			-- Nur beenden, wenn der Korb noch in der Hand ist. Ein anderes Emote bleibt an.
			local basket = emoteBasket(cache.ped)
			local stop = basket and firstCommand(stores.basket.stopCommands)

			if stop then ExecuteCommand(stop) end
		end

		emote.command, emote.startedAt = nil, nil
		return
	end

	if held then
		emote.worked, emote.failed = true, 0
		return
	end

	local now = GetGameTimer()

	if emote.startedAt then
		if now - emote.startedAt < 2500 then return end

		-- Kein Korb gekommen: nicht endlos weiter probieren, das Script zeigt dann seinen eigenen
		if not emote.worked then emote.failed += 1 end
	end

	-- Ein anderes Emote oder eine andere Animation hat Vorrang
	local own = Carry.posing and IsEntityPlayingAnim(cache.ped, Carry.posing.dict, Carry.posing.clip, 3)

	if emote.failed >= 2 or emote.command and not own and GetScriptTaskStatus(cache.ped, 0x87B9A382) ~= 7 then return end
	if IsPedRagdoll(cache.ped) or LocalPlayer.state.invBusy then return end

	local command = firstCommand(stores.basket.commands)

	if not command then return end

	emote.command, emote.startedAt, emote.worked = command, now, false
	ExecuteCommand(command)
end

-- Beendet jemand das Emote, darf die Ware nicht in der Luft stehen bleiben
CreateThread(function()
	while true do
		local waiting = 250

		for _, entry in pairs(shown) do
			if entry.emote then
				waiting = 0

				if not DoesEntityExist(entry.emote) then
					clear(entry.entities)
					entry.entities, entry.emote, entry.signature = {}, nil, 'lost'
				end
			end
		end

		Wait(waiting)
	end
end)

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
		local carrying = state?.basket and not state.down and not cache.vehicle or false

		runEmote(carrying)

		if carrying and not shown[cache.serverId]?.emote and Carry.basket() then
			local anim = basketAnim()

			if not IsEntityPlayingAnim(cache.ped, anim.dict, anim.clip, 3) and GetScriptTaskStatus(cache.ped, 0x87B9A382) == 7 and not IsPedRagdoll(cache.ped) then
				lib.requestAnimDict(anim.dict)
				TaskPlayAnim(cache.ped, anim.dict, anim.clip, 4.0, 4.0, -1, 49, 0.0, false, false, false)
			end

			Carry.posing = anim
		elseif Carry.posing and not carrying then
			local anim = Carry.posing

			Carry.posing = nil

			if IsEntityPlayingAnim(cache.ped, anim.dict, anim.clip, 3) then StopAnimTask(cache.ped, anim.dict, anim.clip, 4.0) end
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
