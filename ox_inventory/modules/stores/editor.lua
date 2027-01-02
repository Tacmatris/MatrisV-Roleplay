if not lib then return end

---/ladeneditor: Ware in Regale stellen, Kassen und Koerbe setzen, Props zuordnen, neue Laeden anlegen.
---Der Server prueft bei jeder Aktion die Rechte.
local Editor = {}

local Stores = require 'modules.stores.shared'
local Drops = require 'modules.drops.client'
local Carry = require 'modules.carry.client'
local Utils = require 'modules.utils.client'
local Items = require 'modules.items.client'
local Racks = require 'modules.stores.racks'
local Showcase = require 'modules.stores.showcase'
local DropRules = require 'modules.drops.shared'
local Geometry = require 'modules.stores.geometry'
local PropEditor = require 'modules.stores.propeditor'
local Search = require 'modules.stores.search'

local cfg = Stores.cfg

---@type { stores: table, entries: table, setEditing: fun(state: boolean), cameraRay: fun(): vector3, vector3; labelOf: fun(name: string): string }
local context
---@type fun()? dahin geht es nach dem Setzen zurueck
local back

local function notify(kind, text)
	lib.notify({ id = 'store_editor', type = kind, description = text })
end

---@param distance number
---@param ignore number?
---@return boolean hit, vector3 coords, number entity, vector3 normal
local function aim(distance, ignore)
	local from, direction = context.cameraRay()
	local to = from + direction * distance
	local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1 | 16, ignore or cache.ped, 4)
	local _, hit, coords, normal, entity = GetShapeTestResult(handle)

	hit = hit == true or hit == 1

	return hit, hit and coords or to, entity, normal
end

---@param kind string
---@param data table
local function save(kind, data)
	local success, message = lib.callback.await('ox_inventory:storeEdit', false, kind, data)

	notify(success and 'success' or 'error', success and 'Gespeichert.' or message or 'Das hat nicht geklappt.')

	return success
end

---Ohne Preis in data/stores.lua wird er abgefragt.
---@param name string
---@return boolean ok, number? price
function Editor.askPrice(name)
	if context.owner or Stores.product(name) then return true end

	local input = lib.inputDialog(('Preis für %s'):format(Items[name].label), {
		{ type = 'number', label = 'Preis in $', min = 0, default = 5, required = true },
	})

	if not input then return false end

	return true, tonumber(input[1])
end

---Item nach Namen suchen und auswaehlen.
---@param title string
---@return string? item, number? price
local function pickItem(title)
	local name = Search.item(title, context.owner and context.stores[context.owner.store])

	if not name then return end

	local ok, price = Editor.askPrice(name)

	if ok then return name, price end
end

---Prop an die Stelle setzen, auf die man schaut.
---@param model number?
---@param text string
---@param onPlace fun(coords: vector3, heading: number): boolean? true = weiter setzen, false = fertig ohne Menue
local function placement(model, text, onPlace)
	local ghost = model and Carry.create(model, GetEntityCoords(cache.ped))
	local heading = 0.0
	local quiet = false

	if ghost then SetEntityAlpha(ghost, 190, false) end

	lib.showTextUI(text, { position = 'bottom-center' })
	context.setEditing(true)

	while true do
		Wait(0)
		DisableControlAction(0, 14, true)
		DisableControlAction(0, 15, true)
		DisableControlAction(0, 24, true)
		DisableControlAction(0, 38, true)
		DisableControlAction(0, 177, true)
		DisableControlAction(0, 200, true)

		local _, coords = aim(6.0, ghost)

		if IsDisabledControlJustPressed(0, 15) then heading += 7.5 elseif IsDisabledControlJustPressed(0, 14) then heading -= 7.5 end

		if ghost then
			local min = GetModelDimensions(model)

			SetEntityHeading(ghost, heading)
			SetEntityCoordsNoOffset(ghost, coords.x, coords.y, coords.z - min.z + 0.002, false, false, false)
			coords = GetEntityCoords(ghost)
		else
			DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.08, 0.08, 0.08, 255, 150, 60, 200, false, false, 2, false, nil, nil, false)
		end

		if IsDisabledControlJustPressed(0, 38) then
			local again = onPlace(coords, heading % 360)

			quiet = again == false

			if not again then break end
		elseif IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then
			break
		end
	end

	if ghost then Utils.DeleteEntity(ghost) end

	lib.hideTextUI()
	context.setEditing(false)

	if not quiet then Editor.show() end
end

local function placeProduct()
	local name, price = pickItem('Ware ins Regal stellen')

	if not name then return Editor.show() end

	PropEditor.place(context, name, price)
end

---Ein Prop aus der Map anschauen und sagen, welches Item es ist.
local function assignProp()
	placement(nil, 'Prop anschauen  \n[E] Auswählen, [Rücktaste] Abbrechen', function()
		local _, _, entity = aim(6.0)

		if not entity or entity == 0 or GetEntityType(entity) ~= 3 then
			notify('error', 'Das ist fest in der Map, das lässt sich nicht auswählen. Stell dort stattdessen eigene Ware hin.')
			return true
		end

		local model = GetEntityModel(entity)

		CreateThread(function()
			Wait(100)

			local name, price = pickItem('Welches Item ist das?')

			if name then save('assign', { model = model, item = name, price = price }) end

			Editor.show()
		end)

		return false
	end)
end

---@param kind 'register' | 'basket'
---@param text string
local function placePoint(kind, text)
	placement(nil, ('%s  \n[E] Setzen, [Rücktaste] Abbrechen'):format(text), function(coords)
		save(kind, { x = coords.x, y = coords.y, z = coords.z })
	end)
end

---Die Waffen liegen dort, wo man hinschaut. Hoehe und Abstand lassen sich verschieben.
local function placeShowcase()
	local turn, height, gap = 0.0, -cfg.showcase.below, cfg.showcase.gap
	local saved = false

	Showcase.clear()
	context.setEditing(true)
	lib.showTextUI('Auf die Mitte der Vitrine schauen  \n[E] Speichern, [Mausrad] Drehen, [↑ ↓] Höhe, [← →] Abstand, [Rücktaste] Abbrechen', { position = 'bottom-center' })

	while true do
		Wait(0)

		for _, control in ipairs({ 14, 15, 24, 27, 38, 172, 173, 174, 175, 177, 200 }) do DisableControlAction(0, control, true) end

		if IsDisabledControlJustPressed(0, 15) then turn += 5.0 elseif IsDisabledControlJustPressed(0, 14) then turn -= 5.0 end
		if IsDisabledControlJustPressed(0, 172) then height += 0.01 elseif IsDisabledControlJustPressed(0, 173) then height -= 0.01 end
		if IsDisabledControlJustPressed(0, 175) then gap = math.min(0.5, gap + 0.01) elseif IsDisabledControlJustPressed(0, 174) then gap = math.max(0.0, gap - 0.01) end

		local _, coords = aim(6.0)
		-- In 15-Grad-Schritten, sonst liegt die Reihe nie gerade
		local heading = (math.floor(GetGameplayCamRot(2).z / 15.0 + 0.5) * 15.0 + turn) % 360
		local spot = { coords = coords + vec3(0.0, 0.0, height), heading = heading, gap = gap }

		local store = context.getStore()

		Showcase.sync(spot, store and context.weaponEntries(store) or {}, function() return false end, function() return true end)

		if IsDisabledControlJustPressed(0, 38) then
			saved = save('showcase', { x = spot.coords.x, y = spot.coords.y, z = spot.coords.z, h = heading, gap = gap })

			if saved then break end
		elseif IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then
			break
		end
	end

	lib.hideTextUI()
	Showcase.clear()
	context.setEditing(false)
	Editor.show()
end

-- ---------------------------------------------------------------------------
-- Waffen einzeln platzieren
-- ---------------------------------------------------------------------------
local BLOCKED = { 10, 11, 14, 15, 16, 17, 19, 21, 23, 24, 25, 27, 36, 37, 38, 44, 45, 47, 74, 80, 99, 140, 141, 142, 172, 173, 174, 175, 177, 178, 200, 257, 261, 262, 263 }

---@param text string
local function hint(text)
	lib.showTextUI(text, { position = 'left-center' })
end

---@class PropChoice
---@field label string
---@field model number
---@field models number[] zum Blaettern mit Q und R
---@field rotation? vector3 so zuerst hinhalten
---@field canRemove? boolean
---@field item? string
---@field price? number
---@field pick fun(): table? Suche nach Namen: geaenderte Felder dieser Auswahl
---@field nameOf fun(model: number): string

---Haengt eine Waffe oder ein Prop an den Blick und laesst sie frei drehen, kippen und verschieben.
---@param item string?
---@param from { coords: vector3, rotation: vector3 }? so liegt sie gerade
---@param choice PropChoice? ein Prop statt einer Waffe, mit Auswahl
---@return { coords: vector3, rotation: vector3, origin: vector3, model: number, item?: string, price?: number } | 'remove' | nil result nil = abgebrochen
---@return number? entity
local function movePiece(item, from, choice)
	local start = from and from.coords or GetEntityCoords(cache.ped)
	local entity = choice and Carry.create(choice.model, start) or not choice and Showcase.create(item, start)

	if not entity then
		notify('error', 'Das Modell lässt sich nicht laden.')
		return
	end

	local min, max = GetModelDimensions(GetEntityModel(entity))
	local half = (max - min) / 2
	-- Wer eine liegende Waffe anfasst, will meistens nur ein Stueck schieben
	local follow = from == nil
	local anchor = from and from.coords or GetEntityCoords(cache.ped)
	local basis = from and Geometry.basis(from.rotation) or choice?.rotation and Geometry.basis(choice.rotation) or nil
	local offset = vec3(0.0, 0.0, 0.0)
	local pose, surface = 1, nil
	local result
	-- Sobald jemand selbst dreht, bleibt es genau so, egal welche Flaeche man danach anschaut
	local turned = basis ~= nil
	local model = choice and DropRules.hash(choice.model)
	local text

	---@param next number?
	---@return boolean
	local function swap(next)
		local other = next and IsModelInCdimage(next) and Carry.create(next, start)

		if not other then return false end

		local low, high = GetModelDimensions(next)
		local size = (high - low) / 2

		-- Groesser oder kleiner: Die Unterkante bleibt, wo sie ist
		if basis then
			local grow = 0.0

			for i, axis in ipairs({ 'x', 'y', 'z' }) do grow += (size[axis] - half[axis]) * math.abs(basis[i].z) end

			anchor += vec3(0.0, 0.0, grow)
		end

		Utils.DeleteEntity(entity)
		entity, half, model = other, size, DropRules.hash(next)

		return true
	end

	local function describe()
		local number

		for i = 1, #choice.models do
			if choice.models[i] == model then number = i end
		end

		hint(('%s  \n%s%s  \n[E] Ablegen  \n[Q] [R] Anderes Prop  \n[H] Nach Namen suchen  \n[F] Am Blick / festhalten  \n[Mausrad] Drehen  \n[Shift + Mausrad] Kippen  \n[Strg + Mausrad] Rollen  \n[Pfeile] Schieben  \n[Bild ↑ ↓] Höhe  \n[Alt] Feiner  \n[G] Aufrecht oder liegend%s  \n[Rücktaste] %s'):format(
			choice.label, choice.nameOf(model), number and (' (%d von %d)'):format(number, #choice.models) or '', choice.canRemove and '  \n[Entf] Entfernen' or '', choice.canRemove and 'Abbrechen' or 'Fertig'))
	end

	text = choice and '' or ('%s  \n[E] Ablegen  \n[F] Am Blick / festhalten  \n[Mausrad] Drehen  \n[Shift + Mausrad] Kippen  \n[Strg + Mausrad] Rollen  \n[Pfeile] Schieben  \n[Bild ↑ ↓] Höhe  \n[Alt] Feiner  \n[G] Liegend, stehend, hochkant  \n[Entf] Wegnehmen  \n[Rücktaste] Abbrechen'):format(context.labelOf(item))

	if choice then describe() else hint(text) end

	while true do
		Wait(0)

		for i = 1, #BLOCKED do DisableControlAction(0, BLOCKED[i], true) end

		local view = GetGameplayCamRot(2).z
		local forward, right = Geometry.axes(view)
		local fine = IsDisabledControlPressed(0, 19)
		local hit, coords, _, normal = false, nil, nil, nil

		if choice then
			local way = IsDisabledControlJustPressed(0, 45) and 1 or IsDisabledControlJustPressed(0, 44) and -1 or 0

			if way ~= 0 and #choice.models > 0 then
				local index = way > 0 and 0 or 1

				for i = 1, #choice.models do
					if choice.models[i] == model then index = i end
				end

				-- Was sich nicht laden laesst, wird uebersprungen
				for _ = 1, #choice.models do
					index = (index - 1 + way) % #choice.models + 1

					if choice.models[index] ~= model and swap(choice.models[index]) then break end
				end

				describe()
			elseif IsDisabledControlJustPressed(0, 74) then
				local picked = choice.pick()

				if picked then
					if swap(picked.model) then
						for key, value in pairs(picked) do choice[key] = value end
					else
						notify('error', 'Dieses Prop lässt sich nicht laden.')
					end
				end

				describe()
			end
		end

		if IsDisabledControlJustPressed(0, 23) then
			follow = not follow

			-- Beim Festhalten bleibt sie genau da, wo sie gerade ist
			if not follow then
				local low, high = GetModelDimensions(GetEntityModel(entity))
				local centre = (low + high) / 2

				anchor, offset = GetOffsetFromEntityInWorldCoords(entity, centre.x, centre.y, centre.z), vec3(0.0, 0.0, 0.0)
			else
				offset = vec3(0.0, 0.0, 0.0)
			end
		end

		if follow then
			hit, coords, _, normal = aim(8.0, entity)
			normal = hit and normal or vec3(0.0, 0.0, 1.0)
		end

		local wall = normal and math.abs(normal.z) < 0.5

		if IsDisabledControlJustPressed(0, 47) then
			pose = pose % 3 + 1
			basis, turned = nil, true
		elseif not turned and follow and surface ~= nil and surface ~= wall then
			-- Von der Theke an die Wand oder zurueck: wieder passend zur Flaeche
			basis = nil
		end

		if normal then surface = wall end

		if not basis then
			-- An der Wand flach davor, sonst mit dem Lauf nach rechts
			local heading = wall and Geometry.headingOf(-normal) or view
			local flat = not surface

			if pose == 3 then
				basis = Geometry.basis(vec3(0.0, -90.0, heading))
			elseif choice then
				basis = Geometry.basis(vec3(pose == 2 and -90.0 or 0.0, 0.0, heading))
			elseif pose == 1 and flat then
				basis = Geometry.basis(vec3(-90.0, 0.0, heading))
			else
				basis = Geometry.basis(vec3(0.0, 0.0, heading))
			end
		end

		local step = IsDisabledControlJustPressed(0, 15) and 1 or IsDisabledControlJustPressed(0, 14) and -1 or 0

		if step ~= 0 then
			local axis = vec3(0.0, 0.0, 1.0)

			if IsDisabledControlPressed(0, 21) then axis = right elseif IsDisabledControlPressed(0, 36) then axis = forward end

			basis, turned = Geometry.spin(basis, axis, step * (fine and 1.0 or 7.5)), true
		end

		local speed = GetFrameTime() * (fine and 0.02 or 0.15)

		if IsDisabledControlPressed(0, 172) then offset += forward * speed elseif IsDisabledControlPressed(0, 173) then offset -= forward * speed end
		if IsDisabledControlPressed(0, 175) then offset += right * speed elseif IsDisabledControlPressed(0, 174) then offset -= right * speed end
		if IsDisabledControlPressed(0, 10) then offset += vec3(0.0, 0.0, speed) elseif IsDisabledControlPressed(0, 11) then offset -= vec3(0.0, 0.0, speed) end

		if follow then
			-- So weit von der Flaeche weg, dass nichts darin steckt
			local depth = 0.002

			for i, size in ipairs({ half.x, half.y, half.z }) do
				depth += size * math.abs(basis[i].x * normal.x + basis[i].y * normal.y + basis[i].z * normal.z)
			end

			anchor = hit and coords + normal * depth or coords
		end

		local point, rotation = anchor + offset, Geometry.euler(basis)

		Geometry.place(entity, point, rotation)

		if IsDisabledControlJustPressed(0, 38) then
			result = { coords = point, rotation = rotation, origin = GetEntityCoords(entity), model = model, item = choice?.item, price = choice?.price }
			break
		elseif IsDisabledControlJustPressed(0, 178) and (not choice or choice.canRemove) then
			result = 'remove'
			break
		elseif IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then
			break
		end
	end

	lib.hideTextUI()

	return result, entity
end

---@param store table
---@param item string
---@param id number? vorhandener Eintrag
---@param result table | string | nil
---@return boolean success
local function savePiece(store, item, id, result)
	if result == 'remove' then
		if id then
			local success = lib.callback.await('ox_inventory:storeDelete', false, id)
			local left = false

			for _, entry in pairs(context.weaponEntries(store)) do
				if entry.id ~= id and entry.data.item == item then left = true end
			end

			-- Sonst legt das Script sie gleich wieder in die Vitrine
			return left and success or save('weapon', { store = store.id, item = item, hidden = true })
		end

		return save('weapon', { store = store.id, item = item, hidden = true })
	end

	if type(result) ~= 'table' then return false end

	local point, rotation = result.coords, result.rotation

	return save('weapon', { store = store.id, item = item, id = id, x = point.x, y = point.y, z = point.z, rx = rotation.x, ry = rotation.y, rz = rotation.z })
end

---@param store table
---@param action fun()
local function withWeapons(store, action)
	Editor.run('weapons', action)
end

---Die Ware im Laden bleibt dabei sichtbar.
---@param mode 'weapons' | 'props'
---@param action fun()
function Editor.run(mode, action)
	context.setEditing(mode)

	local ok, err = pcall(action)

	context.setEditing(false)
	context.setMoving()
	lib.hideTextUI()

	if not ok then warn(('Ladeneditor: %s'):format(err)) end

	Editor.show()
end

---Eine bestimmte Waffe neu hinstellen.
---@param store table
---@param item string
local function addWeapon(store, item)
	withWeapons(store, function()
		local result, entity = movePiece(item)

		if result ~= 'remove' then savePiece(store, item, nil, result) end
		if entity then Utils.DeleteEntity(entity) end
	end)
end

---@return fun(entity: number?, more: number[]?) outline
function Editor.outliner()
	local current, outlined = nil, {}

	return function(entity, more)
		if current == entity then return end

		for i = 1, #outlined do
			if DoesEntityExist(outlined[i]) then SetEntityDrawOutline(outlined[i], false) end
		end

		current, outlined = entity, {}

		if not entity then return end

		SetEntityDrawOutlineColor(255, 150, 60, 255)
		SetEntityDrawOutlineShader(1)

		outlined[1] = entity

		for i = 1, more and #more or 0 do outlined[#outlined + 1] = more[i] end
		for i = 1, #outlined do SetEntityDrawOutline(outlined[i], true) end
	end
end

---Ausgestellte Waffen anschauen, anfassen und woanders ablegen, so lange man will.
---@param store table
local function moveWeapons(store)
	withWeapons(store, function()
		local outline, shownHint = Editor.outliner(), nil

		while true do
			Wait(0)

			for _, control in ipairs({ 24, 25, 38, 140, 141, 142, 177, 178, 200, 257 }) do DisableControlAction(0, control, true) end

			local position, direction = context.cameraRay()
			local key, piece, nearest

			for name, entry in pairs(Showcase.pieces()) do
				if DoesEntityExist(entry.entity) then
					local along = context.hitBox(entry.entity, position, direction)

					if along and (not nearest or along < nearest) then key, piece, nearest = name, entry, along end
				end
			end

			outline(piece and piece.entity)

			local text = piece and ('%s  \n[E] Anfassen  \n[Entf] Wegnehmen  \n[Rücktaste] Fertig'):format(context.labelOf(piece.item)) or 'Eine Waffe anschauen  \n[Rücktaste] Fertig'

			if text ~= shownHint then
				shownHint = text
				hint(text)
			end

			if piece and IsDisabledControlJustPressed(0, 38) then
				local item, id = piece.item, piece.id
				local low, high = GetModelDimensions(GetEntityModel(piece.entity))
				local centre = (low + high) / 2
				local from = { coords = GetOffsetFromEntityInWorldCoords(piece.entity, centre.x, centre.y, centre.z), rotation = GetEntityRotation(piece.entity, 2) }

				outline()
				context.setMoving(key)

				local result, entity = movePiece(item, from)

				shownHint = nil
				savePiece(store, item, id, result)
				context.setMoving()

				if entity then Utils.DeleteEntity(entity) end
			elseif piece and IsDisabledControlJustPressed(0, 178) then
				outline()
				savePiece(store, piece.item, piece.id, 'remove')
			elseif IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then
				break
			end
		end

		outline()
	end)
end

---Hoehe und Anzahl der Faecher fuer das Kuehlschrank-Model einstellen, vor dem man steht.
local function adjustRack()
	local models = {}
	local coords = GetEntityCoords(cache.ped)
	local nearest, nearestDistance, nearestModel

	for name in pairs(cfg.racks) do models[DropRules.hash(name)] = name end

	for _, entity in ipairs(GetGamePool('CObject')) do
		local model = DropRules.hash(GetEntityModel(entity))
		local distance = models[model] and #(GetEntityCoords(entity) - coords)

		if distance and distance < 5.0 and (not nearestDistance or distance < nearestDistance) then nearest, nearestDistance, nearestModel = entity, distance, model end
	end

	local values = nearest and Racks.measure(nearest, nearestModel)

	if not values then
		notify('error', 'Stell dich direkt vor den Kühlschrank.')
		return Editor.show()
	end

	local heights = values.heights
	local step = #heights > 1 and (heights[#heights] - heights[1]) / (#heights - 1) or 0.3
	local function cm(value) return math.floor(value * 1000 + 0.5) / 10 end

	local input = lib.inputDialog(('Fächer: %s'):format(models[nearestModel]), {
		{ type = 'number', label = 'Anzahl Fächer', default = #heights, min = 1, max = 10, required = true },
		{ type = 'number', label = 'Unterstes Fach über dem Boden (cm)', default = cm(heights[1]), min = 0, max = 300, precision = 1, step = 0.5, required = true },
		{ type = 'number', label = 'Abstand von Fach zu Fach (cm)', default = cm(step), min = 5, max = 200, precision = 1, step = 0.5, required = true },
		{ type = 'number', label = 'Abstand von vorn (cm)', default = cm(values.front), min = 0, max = 100, precision = 1, step = 0.5, required = true },
		{ type = 'number', label = 'Rand links und rechts (cm)', default = cm(values.side), min = 0, max = 100, precision = 1, step = 0.5, required = true },
		{ type = 'checkbox', label = 'Ware steht auf der falschen Seite: umdrehen' },
	})

	if input then
		local flip = values.flip == true

		if input[6] then flip = not flip end

		save('rack', {
			model = nearestModel,
			levels = input[1],
			bottom = input[2] / 100,
			step = input[3] / 100,
			front = input[4] / 100,
			side = input[5] / 100,
			flip = flip,
		})
	end

	Editor.show()
end

local function listEntries()
	local names = { product = 'Ware', register = 'Kasse', basket = 'Korbständer', store = 'Laden', assign = 'Prop-Zuordnung', showcase = 'Waffenvitrine', rack = 'Kühlschrank-Fächer', weapon = 'Waffe', prop = 'Prop' }
	local coords = GetEntityCoords(cache.ped)
	local options = {}

	for id, entry in pairs(context.entries) do
		local data = entry.data
		local distance = data.x and #(coords - vec3(data.x, data.y, data.z))

		if names[entry.kind] and not data.hidden and (not distance or distance < 60.0) then
			options[#options + 1] = {
				title = ('%s: %s'):format(names[entry.kind], data.item and context.labelOf(data.item) or data.label or data.name or ('Nr. %d'):format(id)),
				description = distance and ('%.1f m entfernt. Anklicken zum Löschen.'):format(distance) or 'Anklicken zum Löschen.',
				icon = 'trash',
				distance = distance or 0.0,
				onSelect = function()
					if lib.alertDialog({ header = 'Löschen?', content = 'Der Eintrag wird für alle entfernt.', centered = true, cancel = true }) == 'confirm' then
						lib.callback.await('ox_inventory:storeDelete', false, id)
					end

					Wait(200)
					listEntries()
				end,
			}
		end
	end

	table.sort(options, function(a, b) return a.distance < b.distance end)

	if #options == 0 then options[1] = { title = 'Hier ist noch nichts angelegt.', readOnly = true } end

	lib.registerContext({ id = 'ox_inventory_store_entries', title = 'Angelegt (60 m)', menu = 'ox_inventory_store_editor', options = options })
	lib.showContext('ox_inventory_store_entries')
end

---Der Besitzer eines Spielerladens raeumt selbst ein.
local function showOwner()
	local options = {
		{ title = 'Ware ins Regal stellen', icon = 'jar', description = 'Jedes Teil ist ein Platz. Er füllt sich aus dem Lager.', onSelect = placeProduct },
		{ title = 'Umräumen und wegnehmen', icon = 'up-down-left-right', description = 'Ware oder eigenes Prop anschauen', onSelect = function() PropEditor.edit(context) end },
	}

	if context.owner.furniture then
		table.insert(options, 2, { title = 'Regal, Kasse oder Deko hinstellen', icon = 'plus', onSelect = function() PropEditor.place(context) end })
	end

	lib.registerContext({ id = 'ox_inventory_store_owner', title = 'Laden einräumen', options = options })
	lib.showContext('ox_inventory_store_owner')
end

function Editor.show()
	if back then
		local action = back

		back = nil

		return action()
	end

	if context.owner then return showOwner() end

	lib.registerContext({
		id = 'ox_inventory_store_editor',
		title = 'Ladeneditor',
		options = {
			{ title = 'Ware ins Regal stellen', icon = 'jar', onSelect = placeProduct },
			{
				title = 'Props tauschen, verschieben, entfernen', icon = 'up-down-left-right', description = 'Regal, Kasse oder Ware anschauen und ein anderes Prop auswählen.',
				onSelect = function() PropEditor.edit(context) end,
			},
			{ title = 'Neues Prop hinstellen', icon = 'plus', description = 'Regale, Kühlschränke, Kassen, Deko', onSelect = function() PropEditor.place(context) end },
			{ title = 'Entfernte Props zurückholen', icon = 'rotate-left', onSelect = function() PropEditor.restore(context) end },
			{ title = 'Vorhandenes Prop als Ware', icon = 'hand-pointer', description = 'Alle gleichen Props in allen Läden werden zu dieser Ware.', onSelect = assignProp },
			{ title = 'Kasse setzen', icon = 'cash-register', onSelect = function() placePoint('register', 'Auf die Kasse schauen') end },
			{ title = 'Korbständer setzen', icon = 'basket-shopping', onSelect = function() placePoint('basket', 'Dahin schauen, wo man den Korb bekommt') end },
			{
				title = 'Waffen einzeln platzieren', icon = 'gun', description = 'Im Waffenladen: jede Waffe hinlegen, wo und wie du willst.',
				onSelect = function()
					local store = context.getStore()

					if not store or not Stores.sellsWeapons(store) then
						notify('error', 'Geh dafür in einen Laden, der Waffen verkauft.')
						return Editor.show()
					end

					require('modules.stores.creator').weapons(context, store, Editor.show)
				end,
			},
			{ title = 'Waffenvitrine einrichten', icon = 'gun', description = 'Wo liegen die Waffen? Pro Waffenladen ein Platz.', onSelect = placeShowcase },
			{ title = 'Fächer einstellen', icon = 'snowflake', description = 'Ware im Kühlschrank schwebt oder steht falsch? Gilt für alle gleichen Kühlschränke.', onSelect = adjustRack },
			{ title = 'Läden erstellen und bearbeiten', icon = 'store', description = 'Ware, Preise und Lizenzen, auch mit /shopscreator', onSelect = function() require('modules.stores.creator').open(context) end },
			{ title = 'Angelegtes löschen', icon = 'trash', onSelect = listEntries },
		},
	})

	lib.showContext('ox_inventory_store_editor')
end

---@param data table
function Editor.open(data)
	context, back = data, nil
	Editor.show()
end

---Ein Prop hinstellen und nur sagen, wo es steht.
---@param data table
---@param label string
---@param models string[]
---@return table?
function Editor.placeObject(data, label, models)
	local hashes, names, first = {}, {}, nil

	for i = 1, #models do
		local model = DropRules.hash(models[i])

		if IsModelInCdimage(model) then
			hashes[#hashes + 1] = model
			names[model] = models[i]
			first = first or model
		end
	end

	if not first then
		notify('error', 'Dieses Prop gibt es hier nicht.')
		return
	end

	context = data
	context.setEditing('props')

	local ok, result, entity = pcall(movePiece, nil, nil, {
		label = label, model = first, models = hashes, pick = PropEditor.pick, nameOf = function(model) return names[model] or PropEditor.nameOf(model) end,
	})

	context.setEditing(false)
	lib.hideTextUI()

	if entity then Utils.DeleteEntity(entity) end
	if not ok then warn(('Prop hinstellen: %s'):format(result)) end
	if not ok or type(result) ~= 'table' then return end

	return {
		model = result.model, name = names[result.model] or PropEditor.knownName(result.model),
		x = result.origin.x, y = result.origin.y, z = result.origin.z, rx = result.rotation.x, ry = result.rotation.y, rz = result.rotation.z,
	}
end

---Ein einzelnes Werkzeug aus /shopscreator heraus benutzen.
---@param data table
---@param tool 'register' | 'basket' | 'product' | 'showcase' | 'weapon' | 'weapons' | 'props'
---@param onDone fun()
---@param item string? bei 'weapon'
function Editor.use(data, tool, onDone, item)
	context, back = data, onDone

	if tool == 'product' then
		placeProduct()
	elseif tool == 'props' then
		PropEditor.edit(data)
	elseif tool == 'weapon' then
		addWeapon(data.getStore(), item)
	elseif tool == 'weapons' then
		moveWeapons(data.getStore())
	elseif tool == 'showcase' then
		placeShowcase()
	elseif tool == 'basket' then
		placePoint('basket', 'Dahin schauen, wo man den Korb bekommt')
	else
		placePoint('register', 'Auf die Kasse schauen')
	end
end

Editor.movePiece = movePiece
Editor.save = save
Editor.hint = hint
Editor.aim = aim
Editor.notify = notify

return Editor
