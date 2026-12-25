if not lib then return end

---Ingame-Creator: Oberflaeche oeffnen, Standorte in der Welt setzen, Eintraege vom Server uebernehmen.
local Items = require 'modules.items.client'
local Inventory = require 'modules.inventory.client'
local Shops = require 'modules.shops.client'
local Utils = require 'modules.utils.client'

local isOpen = false
local placing = false

-- ---------------------------------------------------------------------------
-- Eintraege vom Server
-- ---------------------------------------------------------------------------
RegisterNetEvent('ox_inventory:creatorSync', function(shops, stashes)
	if source == '' then return end

	local shopList, stashList = {}, {}

	for name, shop in pairs(shops) do
		local peds

		if shop.ped then
			peds = {}

			for i = 1, #shop.locations do
				local v = shop.locations[i]

				peds[i] = {
					loc = vec3(v.x, v.y, v.z),
					heading = v.h,
					ped = shop.ped,
					scenario = shop.scenario,
					distance = 2.5,
				}
			end
		end

		shopList[name] = {
			name = shop.label,
			label = shop.label,
			groups = shop.groups,
			blip = shop.blip,
			locations = shop.locations,
			peds = peds,
		}
	end

	for i = 1, #stashes do
		local stash = stashes[i]
		local coords = {}

		for j = 1, #stash.locations do
			local v = stash.locations[j]
			coords[j] = vec3(v.x, v.y, v.z)
		end

		stashList[i] = {
			name = stash.name,
			label = stash.label,
			groups = stash.groups,
			coords = coords,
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
---@return boolean hit, vector3 coords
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
	local _, hit, coords = GetShapeTestResult(handle)

	return hit == true or hit == 1, coords
end

local CONTROLS = { 14, 15, 16, 17, 24, 25, 37, 38, 47, 140, 141, 142, 177, 200, 257 }

---@param pedModel string?
---@return table? location
local function place(pedModel)
	local ghost
	local heading = (GetEntityHeading(cache.ped) + 180.0) % 360.0

	if pedModel then
		local hash = joaat(pedModel)

		if IsModelInCdimage(hash) and IsModelAPed(hash) and pcall(lib.requestModel, hash, 5000) then
			local coords = GetEntityCoords(cache.ped)

			ghost = CreatePed(0, hash, coords.x, coords.y, coords.z, heading, false, true)
			SetModelAsNoLongerNeeded(hash)
			SetEntityAlpha(ghost, 170, false)
			SetEntityCollision(ghost, false, false)
			FreezeEntityPosition(ghost, true)
			SetEntityInvincible(ghost, true)
			SetBlockingOfNonTemporaryEvents(ghost, true)
		else
			lib.notify({ type = 'error', description = ('Ped "%s" gibt es nicht.'):format(pedModel) })
		end
	end

	lib.showTextUI(('**Standort setzen**  \n[E] Hier setzen  \n[G] Meine Position nehmen%s  \n[Rücktaste] Abbrechen'):format(ghost and '  \n[Mausrad] Drehen' or ''), { position = 'right-center' })

	local result

	while true do
		Wait(0)

		for i = 1, #CONTROLS do DisableControlAction(0, CONTROLS[i], true) end

		if PlayerData.dead or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then break end

		if IsDisabledControlJustPressed(0, 14) or IsDisabledControlJustPressed(0, 16) then heading = (heading + 10.0) % 360.0 end
		if IsDisabledControlJustPressed(0, 15) or IsDisabledControlJustPressed(0, 17) then heading = (heading - 10.0) % 360.0 end

		if IsDisabledControlJustPressed(0, 47) then
			local coords = GetEntityCoords(cache.ped)

			result = { x = coords.x, y = coords.y, z = coords.z - 1.0, h = GetEntityHeading(cache.ped) }
			break
		end

		local hit, coords = cameraRaycast(25.0)

		if hit then
			if ghost then
				SetEntityCoordsNoOffset(ghost, coords.x, coords.y, coords.z + 1.0, false, false, false)
				SetEntityHeading(ghost, heading)
			else
				-- Nur eine Hilfe beim Setzen, spaeter ist hier nichts zu sehen
				DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.12, 0.12, 0.12, 248, 106, 102, 160, false, false, 0, false, false, false, false)
			end

			if IsDisabledControlJustPressed(0, 38) then
				result = { x = coords.x, y = coords.y, z = coords.z, h = heading }
				break
			end
		end
	end

	lib.hideTextUI()

	if ghost then Utils.DeleteEntity(ghost) end

	if result then
		for key, value in pairs(result) do result[key] = math.floor(value * 1000 + 0.5) / 1000 end
	end

	return result
end

RegisterNUICallback('creatorPlace', function(payload, cb)
	cb(1)

	if not isOpen or placing then return end

	placing = true
	show(false)

	local ok, location = pcall(place, type(payload.ped) == 'string' and payload.ped ~= '' and payload.ped or nil)

	if not ok then
		warn(location)
		location = nil
		lib.hideTextUI()
	end

	-- Sonst oeffnet die Ruecktaste direkt das Pausenmenue
	Wait(150)

	placing = false
	show(true)
	SendNUIMessage({ action = 'oxCreator', data = { placed = location or false } })
end)

AddEventHandler('onResourceStop', function(resource)
	if resource == cache.resource and isOpen then SetNuiFocus(false, false) end
end)
