if not lib then return end

---Waffenvitrine: Die Waffen des Ladens liegen unter der Glasplatte. In der 3D-Ansicht kann man sie drehen.
local Showcase = {}

local Stores = require 'modules.stores.shared'
local Drops = require 'modules.drops.client'
local Items = require 'modules.items.client'
local Utils = require 'modules.utils.client'
local Geometry = require 'modules.stores.geometry'

local cfg = Stores.cfg.showcase

---@class ShowcaseSpot
---@field coords vector3 Mitte, auf der Hoehe, auf der die Waffen liegen
---@field heading number Blickrichtung des Kunden
---@field gap number
---@field width? number

---@class ShowcasePiece
---@field entity number
---@field item string
---@field id? number einzeln platziert (Nummer des Eintrags)

---@type table<string, ShowcasePiece>
local pieces = {}
---@type string? So liegt es gerade da
local arranged

-- ---------------------------------------------------------------------------
-- Waffen und Zubehoer als Prop
-- ---------------------------------------------------------------------------
---@type table? Der Laden, in dem der Spieler steht
local store

---@param current table?
function Showcase.use(current)
	store = current
end

---@param name string
local function isSold(name)
	return Items[name] ~= nil and Stores.product(name, store) ~= nil and (not store or Stores.sells(store, name))
end

---@return string[] weapons
function Showcase.weapons()
	local list, seen = {}, {}

	local function add(name)
		if seen[name] or not Stores.isWeapon(name) or not isSold(name) then return end

		seen[name] = true
		list[#list + 1] = name
	end

	for _, name in ipairs(Stores.cfg.lists[cfg.list].items) do add(name) end
	for _, entry in ipairs(store and store.goods or {}) do add(entry.item) end

	return list
end

---Die Taschenlampe, die an diese Waffe passt.
---@param weapon string
---@return number? component
function Showcase.lightFor(weapon)
	local components = isSold(cfg.light) and Items[cfg.light]?.client?.component

	if not components then return end

	for i = 1, #components do
		if DoesWeaponTakeWeaponComponent(joaat(weapon), components[i]) then return components[i] end
	end
end

---@param name string
---@param coords vector3
---@param light boolean?
---@return number?
local function createPiece(name, coords, light)
	local entity

	if Stores.isWeapon(name) then
		local hash = joaat(name)

		if not pcall(lib.requestWeaponAsset, hash, 5000, 31, 0) then return end

		entity = CreateWeaponObject(hash, 0, coords.x, coords.y, coords.z, true, 1.0, 0)

		local component = light and entity and entity ~= 0 and Showcase.lightFor(name)

		if component then
			local model = GetWeaponComponentTypeModel(component)

			if model ~= 0 and pcall(lib.requestModel, model, 3000) then
				GiveWeaponComponentToWeaponObject(entity, component)
				SetModelAsNoLongerNeeded(model)
			end
		end

		RemoveWeaponAsset(hash)
	else
		local model = Drops.getModel(name)

		if not model or not pcall(lib.requestModel, model, 3000) then return end

		entity = CreateObjectNoOffset(model, coords.x, coords.y, coords.z, false, true, false)
		SetModelAsNoLongerNeeded(model)
	end

	if not entity or entity == 0 then return end

	SetEntityAsMissionEntity(entity, true, true)
	SetEntityCollision(entity, false, false)
	FreezeEntityPosition(entity, true)
	SetEntityInvincible(entity, true)

	return entity
end

-- ---------------------------------------------------------------------------
-- Vitrine
-- ---------------------------------------------------------------------------
---Sucht den Tresen vor der Stelle, an der man im Waffenladen einkauft.
---@param store table
---@return ShowcaseSpot?
function Showcase.find(store)
	local from = store.coords - vec3(0.0, 0.0, 0.45)
	local best, bestDistance

	for i = 0, 15 do
		local direction = Geometry.axes(i * 22.5)
		local coords, normal = Geometry.probe(from, from + direction * 2.5, 1)

		if coords and normal and math.abs(normal.z) < 0.3 then
			local inward = vec3(-normal.x, -normal.y, 0.0)

			inward = inward / #inward

			local top = Geometry.surfaceAt(vec3(coords.x, coords.y, store.coords.z) + inward * 0.25, 0.7, 0.45, nil, 1)
			local distance = #(coords - from)

			-- Ein Tresen ist etwa huefthoch, eine Wand nicht
			if top and top - store.coords.z > -0.35 and top - store.coords.z < 0.35 and (not bestDistance or distance < bestDistance) then
				best, bestDistance = { face = coords, inward = inward, top = top }, distance
			end
		end
	end

	if not best then return end

	local heading = Geometry.headingOf(best.inward)
	local _, right = Geometry.axes(heading)
	local row = vec3(best.face.x, best.face.y, best.top) + best.inward * 0.26
	local reach = {}

	for _, side in ipairs({ -1, 1 }) do
		local length = 0.0

		for step = 1, 12 do
			local height = Geometry.surfaceAt(row + right * (side * step * 0.1), 0.3, 0.3, nil, 1)

			if not height or math.abs(height - best.top) > 0.03 then break end

			length = step * 0.1
		end

		reach[side] = length
	end

	local centre = row + right * ((reach[1] - reach[-1]) / 2)

	return {
		coords = vec3(centre.x, centre.y, best.top - cfg.below),
		heading = heading,
		gap = cfg.gap,
		width = math.max(0.4, reach[1] + reach[-1] - 0.1),
	}
end

function Showcase.clear()
	for name, piece in pairs(pieces) do
		pieces[name] = nil

		if DoesEntityExist(piece.entity) then Utils.DeleteEntity(piece.entity) end
	end

	arranged = nil
end

---Legt die Waffen nebeneinander, Lauf nach rechts, auf der Seite liegend.
---@param spot ShowcaseSpot
local function arrange(spot)
	local forward, right = Geometry.axes(spot.heading)
	local order = Showcase.names()
	local rows, row = {}, nil
	local width = spot.width or 1.8

	for _, name in ipairs(order) do
		local piece = pieces[name]

		if piece then
			local min, max = GetModelDimensions(GetEntityModel(piece.entity))
			local length = max.x - min.x

			if not row or row.length + length > width then
				row = { length = 0.0, items = {} }
				rows[#rows + 1] = row
			end

			row.items[#row.items + 1] = { piece = piece, length = length }
			row.length += length + spot.gap
		end
	end

	for i = 1, #rows do
		local along = -(rows[i].length - spot.gap) / 2

		for _, entry in ipairs(rows[i].items) do
			local point = spot.coords + right * (along + entry.length / 2) + forward * ((i - 1) * 0.22)

			Geometry.place(entry.piece.entity, point, vec3(-90.0, 0.0, spot.heading))
			Geometry.rest(entry.piece.entity, spot.coords.z)
			along += entry.length + spot.gap
		end
	end
end

---@param name string
---@return boolean
function Showcase.isSold(name)
	return isSold(name)
end

---Alles, was man in diesem Laden ausstellen kann: Waffen und die Taschenlampe.
---@return string[]
function Showcase.names()
	local names = Showcase.weapons()

	if isSold(cfg.light) then names[#names + 1] = cfg.light end

	return names
end

---@return table<string, ShowcasePiece>
function Showcase.pieces()
	return pieces
end

---@type table<string, boolean> zu lang fuer die Vitrine
local tooLong = {}

---Bringt die ausgestellten Waffen auf den aktuellen Stand.
---@param spot ShowcaseSpot? Vitrine fuer alles, was niemand selbst platziert hat
---@param placed table<number, table> Eintraege "weapon" dieses Ladens: einzeln platziert oder ausgeblendet
---@param isGone fun(key: string): boolean hat das gerade jemand in der Hand?
---@param isActive fun(): boolean
---@return table<string, ShowcasePiece>
function Showcase.sync(spot, placed, isGone, isActive)
	local wanted, order, own = {}, {}, {}

	for id, entry in pairs(placed) do
		local data = entry.data

		own[data.item] = true

		if not data.hidden and isSold(data.item) then
			local key = ('%s:%d'):format(data.item, id)

			order[#order + 1] = key
			wanted[key] = { item = data.item, id = id, data = data }
		end
	end

	if spot then
		local count = 0

		for _, name in ipairs(Showcase.names()) do
			if not own[name] and not tooLong[name] and (count < cfg.maxItems or name == cfg.light) then
				count += 1
				order[#order + 1] = name
				wanted[name] = { item = name }
			end
		end
	end

	local changed = false

	for key, piece in pairs(pieces) do
		if not wanted[key] or not DoesEntityExist(piece.entity) then
			pieces[key] = nil
			changed = changed or not piece.id

			if DoesEntityExist(piece.entity) then Utils.DeleteEntity(piece.entity) end
		end
	end

	for _, key in ipairs(order) do
		local want = wanted[key]
		local data = want.data

		if not pieces[key] then
			local entity = createPiece(want.item, data and vec3(data.x, data.y, data.z) or spot.coords)

			-- Waehrend des Ladens hat der Spieler den Laden verlassen
			if not isActive() then
				if entity then Utils.DeleteEntity(entity) end

				return pieces
			end

			if entity then
				local min, max = GetModelDimensions(GetEntityModel(entity))

				if data then
					Geometry.place(entity, vec3(data.x, data.y, data.z), vec3(data.rx, data.ry, data.rz))
					pieces[key] = { entity = entity, item = want.item, id = want.id }
				elseif max.x - min.x > cfg.maxLength then
					tooLong[want.item] = true
					Utils.DeleteEntity(entity)
				else
					pieces[key] = { entity = entity, item = want.item }
					changed = true
				end
			end
		end
	end

	if spot then
		local key = ('%.3f|%.3f|%.3f|%.1f|%.3f'):format(spot.coords.x, spot.coords.y, spot.coords.z, spot.heading, spot.gap)

		if changed or key ~= arranged then
			arranged = key
			arrange(spot)
		end
	end

	for key, piece in pairs(pieces) do SetEntityVisible(piece.entity, not isGone(key), false) end

	return pieces
end

-- ---------------------------------------------------------------------------
-- 3D-Ansicht
-- ---------------------------------------------------------------------------
---@param name string
---@param light boolean
---@param fits boolean
local function show(name, light, fits)
	local item, product = Items[name], Stores.product(name, store)
	local lamp = Stores.product(cfg.light, store)
	local license = product.license or store and store.license

	SendNUIMessage({
		action = 'oxsWeapon',
		data = {
			label = item.label,
			price = product.price + (light and lamp and lamp.price or 0),
			ammo = item.ammoname and Items[item.ammoname]?.label or nil,
			light = fits and (light and 'on' or 'off') or 'none',
			lightPrice = lamp?.price or 0,
			license = license and Stores.licenseLabel(license) or nil,
		},
	})
end

---Waffe ansehen: Maus dreht, Mausrad zoomt, Pfeile wechseln, F baut die Taschenlampe an, E nimmt.
---@param coords vector3 dort liegt sie
---@param start string?
---@param light boolean? gleich mit Taschenlampe
---@return string? weapon, boolean? light was der Spieler nehmen moechte
function Showcase.view(coords, start, light)
	local weapons = Showcase.weapons()
	local index = 1

	if #weapons == 0 then return end

	for i = 1, #weapons do
		if start == weapons[i] or not start and light and Showcase.lightFor(weapons[i]) then
			index = i
			break
		end
	end

	light = light or false

	local ped = cache.ped
	local eyes = GetEntityCoords(ped) + vec3(0.0, 0.0, 0.62)
	local direction = vec3(coords.x - eyes.x, coords.y - eyes.y, 0.0)

	direction = #direction > 0.05 and direction / #direction or GetEntityForwardVector(ped)

	local view = Geometry.headingOf(direction)
	local forward, right = Geometry.axes(view)
	local position = eyes + forward * 0.2
	local pitch = -12.0
	local look = forward * math.cos(math.rad(pitch)) + vec3(0.0, 0.0, math.sin(math.rad(pitch)))

	TaskTurnPedToFaceCoord(ped, coords.x, coords.y, coords.z, 500)

	local camera = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', position.x, position.y, position.z, pitch, 0.0, view, 45.0, false, 2)

	SetCamNearClip(camera, 0.02)
	SetCamActive(camera, true)
	RenderScriptCams(true, true, 350, true, true)

	local entity, length, wanted, loading
	local yaw, tilt, zoom = 0.0, 10.0, 1.0
	local touched, result = false, nil

	local function build()
		loading = true
		wanted = ('%s|%s'):format(weapons[index], light)

		local target = wanted
		local name = weapons[index]
		local fits = Showcase.lightFor(name) ~= nil

		show(name, light and fits, fits)

		CreateThread(function()
			local piece = createPiece(name, position + look * 0.8, light)

			-- Schon weitergeblaettert oder geschlossen
			if wanted ~= target then
				if piece then Utils.DeleteEntity(piece) end

				return
			end

			local old = entity

			entity, loading = piece, false

			if piece then
				local min, max = GetModelDimensions(GetEntityModel(piece))

				length = math.max(0.15, max.x - min.x)
			end

			if old and DoesEntityExist(old) then Utils.DeleteEntity(old) end
		end)
	end

	build()

	while true do
		Wait(0)
		DisableAllControlActions(0)
		-- Sprechen geht weiter
		EnableControlAction(0, 249, true)
		SetEntityLocallyInvisible(ped)
		HideHudAndRadarThisFrame()

		if PlayerData.dead or IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 25) then break end

		local step = IsDisabledControlJustPressed(0, 175) and 1 or IsDisabledControlJustPressed(0, 174) and -1 or 0

		if step ~= 0 and #weapons > 1 then
			index = (index - 1 + step) % #weapons + 1
			yaw, tilt, touched = 0.0, 10.0, false
			build()
		elseif IsDisabledControlJustPressed(0, 23) then
			if Showcase.lightFor(weapons[index]) then
				light = not light
				PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
				build()
			end
		elseif IsDisabledControlJustPressed(0, 38) and not loading then
			result = weapons[index]
			break
		end

		if IsDisabledControlJustPressed(0, 15) then zoom = math.max(0.6, zoom - 0.1) elseif IsDisabledControlJustPressed(0, 14) then zoom = math.min(1.6, zoom + 0.1) end

		local x, y = GetDisabledControlNormal(0, 1), GetDisabledControlNormal(0, 2)

		if math.abs(x) + math.abs(y) > 0.01 then touched = true end

		if touched then
			yaw = (yaw + x * 9.0) % 360
			tilt = math.max(-85.0, math.min(85.0, tilt + y * 9.0))
		else
			-- Bis man die Maus bewegt, dreht sie sich langsam von selbst
			yaw = (yaw + GetFrameTime() * 25.0) % 360
		end

		if entity and DoesEntityExist(entity) then
			local distance = math.max(0.45, length * 1.35 + 0.12) * zoom

			Geometry.place(entity, position + look * distance, Geometry.turntable(view, yaw, tilt))
		end

		local lamp = position + right * 0.35 + vec3(0.0, 0.0, 0.3)

		DrawLightWithRange(lamp.x, lamp.y, lamp.z, 255, 246, 232, 2.2, 2.0)
	end

	-- Was jetzt noch laedt, raeumt sich selbst weg
	wanted = nil

	SendNUIMessage({ action = 'oxsWeapon' })
	RenderScriptCams(false, true, 300, true, true)
	DestroyCam(camera, false)

	if entity and DoesEntityExist(entity) then Utils.DeleteEntity(entity) end

	if result then return result, light and Showcase.lightFor(result) ~= nil end
end

Showcase.create = createPiece

return Showcase
