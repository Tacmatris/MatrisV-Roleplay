if not lib then return end

---Ingame-Creator: Oberflaeche oeffnen, Standorte in der Welt setzen, Eintraege vom Server uebernehmen.
local Items = require 'modules.items.client'
local Inventory = require 'modules.inventory.client'
local Shops = require 'modules.shops.client'
local Spots = require 'modules.spots.client'

local PICK_DISTANCE = lib.load('data.creator').pickDistance or 15.0

local isOpen = false
local placing = false

-- ---------------------------------------------------------------------------
-- Eintraege vom Server
-- ---------------------------------------------------------------------------
RegisterNetEvent('ox_inventory:creatorSync', function(shops, stashes)
	if source == '' then return end

	local shopList, stashList = {}, {}

	for name, shop in pairs(shops) do
		shopList[name] = {
			name = shop.label,
			label = shop.label,
			groups = shop.groups,
			blip = shop.blip,
			spots = shop.locations,
		}
	end

	for i = 1, #stashes do
		local stash = stashes[i]

		stashList[i] = {
			name = stash.name,
			label = stash.label,
			groups = stash.groups,
			spots = stash.locations,
		}
	end

	Shops.setCreatorShops(shopList)
	Inventory.SetCreatorStashes(stashList)
end)

CreateThread(function()
	TriggerServerEvent('ox_inventory:creatorRequest')
end)

-- ---------------------------------------------------------------------------
-- Oberflaeche
-- ---------------------------------------------------------------------------
---@param name string
---@param item OxClientItem
local function imageFor(name, item)
	local image = item.client and item.client.image

	if type(image) == 'string' then
		return (image:gsub('^url%((.*)%)$', '%1'))
	end

	return ('%s/%s.png'):format(client.imagepath, name)
end

local function itemList()
	local list = {}

	for _, item in pairs(Items --[[@as table<string, OxClientItem>]]) do
		list[#list + 1] = {
			name = item.name,
			label = item.label or item.name,
			image = imageFor(item.name, item),
			kind = item.weapon and 'weapon' or (item.ammo or item.component) and 'ammo' or nil,
		}
	end

	table.sort(list, function(a, b) return a.label:lower() < b.label:lower() end)

	return list
end

local function show(visible)
	isOpen = visible
	SetNuiFocus(visible, visible)
	SetNuiFocusKeepInput(false)
	SendNUIMessage({ action = 'oxCreator', data = { visible = visible } })
end

RegisterNetEvent('ox_inventory:creatorOpen', function()
	if source == '' or isOpen or placing or not PlayerData.loaded then return end

	if LocalPlayer.state.invOpen then
		client.closeInventory()
		Wait(300)
	end

	local data = lib.callback.await('ox_inventory:creatorData', false)

	if not data then
		return lib.notify({ type = 'error', description = 'Der Creator ist gerade nicht verfügbar.' })
	end

	isOpen = true
	SetNuiFocus(true, true)
	SetNuiFocusKeepInput(false)
	SendNUIMessage({
		action = 'oxCreator',
		data = {
			open = true,
			items = itemList(),
			entries = data.entries,
			jobs = data.jobs,
			licenses = data.licenses,
		}
	})
end)

RegisterNUICallback('creatorClose', function(_, cb)
	cb(1)

	if not isOpen then return end

	isOpen = false
	SetNuiFocus(false, false)
end)

RegisterNUICallback('creatorSave', function(payload, cb)
	local result, err = lib.callback.await('ox_inventory:creatorSave', false, payload)

	cb({ result = result or nil, error = not result and (err or 'Speichern fehlgeschlagen.') or nil })
end)

RegisterNUICallback('creatorDelete', function(payload, cb)
	local result, err = lib.callback.await('ox_inventory:creatorDelete', false, payload.id)

	cb({ result = result or nil, error = not result and (err or 'Löschen fehlgeschlagen.') or nil })
end)

RegisterNUICallback('creatorTeleport', function(coords, cb)
	cb(1)

	if not isOpen or not lib.callback.await('ox_inventory:creatorTeleport', false, coords) then return end

	local entity = cache.vehicle or cache.ped

	SetEntityCoords(entity, coords.x + 0.0, coords.y + 0.0, coords.z + 0.5, false, false, false, false)
	RequestCollisionAtCoord(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0)
end)

-- ---------------------------------------------------------------------------
-- Standort in der Welt setzen
-- ---------------------------------------------------------------------------
---@param distance number
---@return boolean hit, vector3 coords, number entity
local function cameraRaycast(distance)
	local origin = GetFinalRenderedCamCoord()
	local rotation = math.rad(1) * GetFinalRenderedCamRot(2)
	local direction = vec3(
		-math.sin(rotation.z) * math.abs(math.cos(rotation.x)),
		math.cos(rotation.z) * math.abs(math.cos(rotation.x)),
		math.sin(rotation.x)
	)
	local target = origin + direction * distance
	local handle = StartExpensiveSynchronousShapeTestLosProbe(origin.x, origin.y, origin.z, target.x, target.y, target.z, 1 | 16, cache.ped, 4)
	local _, hit, coords, _, entity = GetShapeTestResult(handle)

	return hit == true or hit == 1, coords, entity or 0
end

local CONTROLS = { 14, 15, 16, 17, 21, 24, 25, 27, 37, 38, 47, 140, 141, 142, 172, 173, 174, 175, 177, 200, 257 }
local MAX_MODELS = 500
local ghost

local function cancelled()
	for i = 1, #CONTROLS do DisableControlAction(0, CONTROLS[i], true) end

	return PlayerData.dead or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200)
end

---NPC, Prop oder Punkt hinstellen. Bei NPCs und Props laesst sich hier durch die Models blaettern.
---@param kind 'ped' | 'prop' | 'point'
---@param models string[]
---@param index number
---@param heading number?
---@return table? location
local function place(kind, models, index, heading)
	local model
	local lift = 0.0

	heading = heading or (GetEntityHeading(cache.ped) + 180.0) % 360.0

	local function setModel(step)
		Spots.delete(ghost)
		ghost, model = nil, nil

		for _ = 1, #models do
			local name = models[index]

			ghost = Spots.spawn(kind, name, GetEntityCoords(cache.ped), heading)

			if ghost then
				model = name
				SetEntityAlpha(ghost, 200, false)
				SetEntityCollision(ghost, false, false)
				break
			end

			index = (index - 1 + step) % #models + 1
		end

		local browse = #models > 1 and ('  \n[←] [→] Anderes Model (%s/%s)'):format(index, #models) or ''

		lib.showTextUI(('**%s**  \n[E] Hier hinstellen  \n[G] Auf meine Position  \n[Mausrad] Drehen, mit [Shift] fein  \n[↑] [↓] Höhe%s  \n[Rücktaste] Abbrechen'):format(model or '', browse), { position = 'right-center' })
	end

	if kind == 'point' then
		lib.showTextUI('**Standort setzen**  \n[E] Hier setzen  \n[G] Meine Position nehmen  \n[Rücktaste] Abbrechen', { position = 'right-center' })
	else
		setModel(1)

		if not ghost then
			lib.notify({ type = 'error', description = ('Das Model "%s" gibt es nicht.'):format(models[1] or '?') })
			return
		end
	end

	local function finish(coords, h)
		Spots.delete(ghost)
		ghost = nil

		return { type = kind, model = model, x = coords.x, y = coords.y, z = coords.z, h = h }
	end

	while true do
		Wait(0)

		if cancelled() then break end

		local step = IsDisabledControlPressed(0, 21) and 1.0 or 10.0

		if IsDisabledControlJustPressed(0, 14) or IsDisabledControlJustPressed(0, 16) then heading = (heading + step) % 360.0 end
		if IsDisabledControlJustPressed(0, 15) or IsDisabledControlJustPressed(0, 17) then heading = (heading - step) % 360.0 end

		if ghost then
			if IsDisabledControlPressed(0, 172) then lift = math.min(lift + 0.01, 3.0) end
			if IsDisabledControlPressed(0, 173) then lift = math.max(lift - 0.01, -3.0) end

			if #models > 1 then
				local direction = IsDisabledControlJustPressed(0, 175) and 1 or IsDisabledControlJustPressed(0, 174) and -1

				if direction then
					index = (index - 1 + direction) % #models + 1
					setModel(direction)

					if not ghost then return end
				end
			end
		end

		if IsDisabledControlJustPressed(0, 47) then
			local coords = GetEntityCoords(cache.ped)

			return finish(vec3(coords.x, coords.y, coords.z - 1.0 + lift), GetEntityHeading(cache.ped))
		end

		local hit, coords = cameraRaycast(25.0)

		if hit then
			coords = vec3(coords.x, coords.y, coords.z + lift)

			if ghost then
				Spots.move(ghost, kind, coords, heading)
			else
				-- Nur eine Hilfe beim Setzen, spaeter ist hier nichts zu sehen
				DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.12, 0.12, 0.12, 248, 106, 102, 160, false, false, 0, false, false, false, false)
			end

			if IsDisabledControlJustPressed(0, 38) then return finish(coords, heading) end
		end
	end

	Spots.delete(ghost)
	ghost = nil
end

---Nur Objekte der Map, nichts was ein Spieler in der Hand hat oder der Creator selbst hingestellt hat.
---@param entity number
local function isWorldProp(entity)
	return entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) == 3 and not IsEntityAttached(entity) and not Spots.isOwn(entity)
end

---@param entity number
---@return vector3 center, number radius
local function getBounds(entity)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local center = GetOffsetFromEntityInWorldCoords(entity, (min.x + max.x) / 2, (min.y + max.y) / 2, (min.z + max.z) / 2)

	return center, #(max - min) / 2
end

---@param entity number
---@return string
local function getModelName(entity)
	local ok, name = pcall(GetEntityArchetypeName, entity)

	return ok and type(name) == 'string' and name ~= '' and name or tostring(GetEntityModel(entity))
end

---Sichtbare Props in der Umgebung, das naechste zuerst.
---@return number[]
local function getNearbyProps()
	local origin = GetEntityCoords(cache.ped)
	local objects = GetGamePool('CObject')
	local list = {}

	for i = 1, #objects do
		local entity = objects[i]

		if isWorldProp(entity) and IsEntityVisible(entity) then
			local center, radius = getBounds(entity)
			local distance = #(origin - center)

			-- Kleinkram wie Zigarettenstummel ueberspringen
			if distance <= PICK_DISTANCE and radius > 0.12 then
				list[#list + 1] = { entity = entity, distance = distance }
			end
		end
	end

	table.sort(list, function(a, b) return a.distance < b.distance end)

	for i = 1, #list do list[i] = list[i].entity end

	return list
end

local outlined

---@param entity number | false
local function outline(entity)
	if outlined and outlined ~= entity and DoesEntityExist(outlined) then SetEntityDrawOutline(outlined, false) end

	if entity and outlined ~= entity then
		SetEntityDrawOutlineColor(248, 106, 102, 255)
		SetEntityDrawOutline(entity, true)
	end

	outlined = entity
end

---Ein Prop auswaehlen, das schon in der Umgebung steht: anschauen oder mit den Pfeiltasten durchschalten.
---@return table? location
local function pickWorldProp()
	local selected, lastSeen, shown = false, false, nil

	while true do
		Wait(0)

		if cancelled() then return outline(false) end

		local hit, _, seen = cameraRaycast(PICK_DISTANCE)

		if not hit or not isWorldProp(seen) then seen = false end

		-- Die Auswahl per Pfeiltaste bleibt, bis man ein anderes Prop anschaut
		if seen ~= lastSeen then
			lastSeen = seen
			if seen then selected = seen end
		end

		local direction = IsDisabledControlJustPressed(0, 175) and 1 or IsDisabledControlJustPressed(0, 174) and -1

		if direction then
			local nearby = getNearbyProps()
			local index = direction == 1 and 0 or 1

			for i = 1, #nearby do
				if nearby[i] == selected then index = i end
			end

			if #nearby > 0 then
				selected = nearby[(index - 1 + direction) % #nearby + 1]
			else
				lib.notify({ type = 'error', description = 'In deiner Nähe gibt es kein passendes Prop.' })
			end
		end

		if selected and not (isWorldProp(selected) and #(GetEntityCoords(cache.ped) - getBounds(selected)) <= PICK_DISTANCE + 5.0) then
			selected = false
		end

		outline(selected)

		if shown ~= selected then
			shown = selected

			lib.showTextUI(('**%s**%s  \n[←] [→] Props in der Nähe durchschalten  \n[Rücktaste] Abbrechen'):format(
				selected and getModelName(selected) or 'Schau ein Prop an',
				selected and '  \n[E] Dieses Prop nehmen' or ''
			), { position = 'right-center' })
		end

		if selected and IsDisabledControlJustPressed(0, 38) then
			outline(false)

			local center, radius = getBounds(selected)

			return {
				type = 'world',
				model = getModelName(selected),
				x = center.x, y = center.y, z = center.z,
				h = GetEntityHeading(selected),
				r = math.min(math.max(radius, 0.4), 3.0),
			}
		end
	end
end

RegisterNUICallback('creatorPlace', function(payload, cb)
	cb(1)

	if not isOpen or placing then return end

	local models = type(payload.models) == 'table' and payload.models or {}

	if #models > MAX_MODELS then return end

	placing = true

	if not lib.callback.await('ox_inventory:creatorAllowed', false) then
		placing = false

		return lib.notify({ type = 'error', description = 'Dafür brauchst du Adminrechte.' })
	end

	show(false)

	local ok, location

	if payload.type == 'world' then
		ok, location = pcall(pickWorldProp)
	else
		local kind = (payload.type == 'ped' or payload.type == 'prop') and payload.type or 'point'
		local index = math.min(math.max(math.floor(tonumber(payload.index) or 1), 1), math.max(#models, 1))

		ok, location = pcall(place, kind, models, index, tonumber(payload.heading) and payload.heading + 0.0)
	end

	lib.hideTextUI()

	if not ok then
		warn(location)
		Spots.delete(ghost)
		outline(false)
		ghost, location = nil, nil
	end

	if location then
		for key, value in pairs(location) do
			if type(value) == 'number' then location[key] = math.floor(value * 1000 + 0.5) / 1000 end
		end
	end

	-- Sonst oeffnet die Ruecktaste direkt das Pausenmenue
	Wait(150)

	placing = false
	show(true)
	SendNUIMessage({ action = 'oxCreator', data = { placed = location or false } })
end)

---Die Oberflaeche kennt alle Modelnamen, aber nicht jeder Server laeuft auf dem neuesten Game Build.
RegisterNUICallback('creatorModels', function(payload, cb)
	local missing = {}

	for kind, list in pairs({ ped = payload.peds, prop = payload.props }) do
		for i = 1, #list do
			if not Spots.isValid(kind, list[i]) then missing[#missing + 1] = list[i] end
		end
	end

	cb(missing)
end)

AddEventHandler('onResourceStop', function(resource)
	if resource == cache.resource and isOpen then SetNuiFocus(false, false) end
end)
