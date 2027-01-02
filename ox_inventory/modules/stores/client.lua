if not lib then return end

---Laeden: Ware im Regal anschauen, nehmen, in den Korb legen, an der Kasse bezahlen.
local Stores = require 'modules.stores.shared'
local Drops = require 'modules.drops.client'
local DropRules = require 'modules.drops.shared'
local Utils = require 'modules.utils.client'
local Items = require 'modules.items.client'
local Racks = require 'modules.stores.racks'
local Showcase = require 'modules.stores.showcase'

local cfg = Stores.cfg

---@type table<string, table>
local stores = {}
---@type table<number, table> Eintraege aus dem Ladeneditor
local entries = {}
---@type table<string, table> genommene Ware
local taken = {}

local Carry = require 'modules.carry.client'

---@type table? Laden, in dem der Spieler gerade ist
local current
---@type { store: string, basket: boolean, items: { name: string, count: number }[] }?
local cart
local selected = 1
local busy = false
---true = der Ladeneditor ist offen, 'weapons' / 'props' = jemand verschiebt gerade Waffen oder Props
---@type boolean | 'weapons' | 'props'
local editing = false
---@type string? diese Waffe haengt gerade am Blick des Admins
local movingPiece

---@type { entity?: number, kind: string, item?: string, list?: string, coords: vector3, model?: number, origin?: vector3, index?: number, id?: number, radius: number }[]
local spots = {}
---Warenreihen, die in einzelne Produkte zerlegt sind: Reihe -> ihre Props
---@type table<number, table<number, number>>
local rows = {}
---@type table<number, number> Editor-Ware -> Prop
local placed = {}
---@type table<number, boolean> Props, die gerade unsichtbar sind, weil sie jemand genommen hat
local hidden = {}

---@type table<number, RackPlace[]> gefuellter Kuehlschrank -> was wo steht
local rackPlaces = {}

local propItems, shelfLists, registers, basketStands = {}, {}, {}, {}

for model, item in pairs(cfg.props) do propItems[DropRules.hash(model)] = item end
for model, list in pairs(cfg.shelves) do shelfLists[DropRules.hash(model)] = list end

local racks = {}

for model, rack in pairs(cfg.racks) do racks[DropRules.hash(model)] = rack end
for i = 1, #cfg.registers do registers[DropRules.hash(cfg.registers[i])] = true end
for i = 1, #cfg.basketStands do basketStands[DropRules.hash(cfg.basketStands[i])] = true end

local assigned = {}

local function notify(kind, text)
	lib.notify({ id = 'store', type = kind, description = text })
end

---@param name string
---@param store table?
---@return string
local function labelOf(name, store)
	local item = Items[name]
	local product = Stores.product(name, store or current)
	local label = item and item.label or name

	return product and product.pack > 1 and ('%s (%d Stück)'):format(label, product.pack) or label
end

---@param name string
---@return string
local function imageOf(name)
	local image = Items[name]?.client?.image

	if image and image:find('://') then return image end

	return ('%s/%s'):format(client.imagepath, image or name .. '.png')
end

---@param price number
local function money(price)
	return ('%s $'):format(math.groupdigits(price))
end

---@param height number Hoehe der Ware ueber den Fuessen
---@param coords vector3? genau dorthin
local function grabAnim(height, coords)
	local ped = cache.ped

	if cart?.basket then
		-- Rechts haengt der Korb: Mit der freien linken Hand greifen. Eine Animation wuerde das Korb-Emote beenden.
		CreateThread(function()
			local stop = GetGameTimer() + 850

			while GetGameTimer() < stop do
				local target = coords or GetOffsetFromEntityInWorldCoords(ped, -0.2, 0.55, height - 1.0)

				SetIkTarget(ped, 3, 0, 0, target.x, target.y, target.z, 0, 250, 250)
				Wait(0)
			end
		end)

		return
	end

	local clip = height > 1.35 and 'shoplift_high' or height > 0.75 and 'shoplift_mid' or 'shoplift_low'

	Utils.PlayAnim(0, 'anim@am_hold_up@male', clip, 4.0, 4.0, 1200, 48, 0.0, false, false, false)
end

-- ---------------------------------------------------------------------------
-- Einkaufszettel
-- ---------------------------------------------------------------------------
local function sendCart()
	if not cart or #cart.items == 0 and not cart.basket then
		return SendNUIMessage({ action = 'oxsCart' })
	end

	local items = {}
	local store = stores[cart.store]

	selected = math.max(1, math.min(selected, #cart.items))

	for i = 1, #cart.items do
		local entry = cart.items[i]

		items[i] = { label = labelOf(entry.name, store), count = entry.count, price = Stores.product(entry.name, store)?.price or 0, image = imageOf(entry.name) }
	end

	SendNUIMessage({
		action = 'oxsCart',
		data = { items = items, selected = selected - 1, basket = cart.basket, count = Stores.carried(cart), limit = Stores.limit(cart, nil, store), total = Stores.total(cart, store) },
	})
end

---@param step number
local function moveSelection(step)
	if not cart or #cart.items == 0 or busy or IsNuiFocused() then return end

	selected = (selected - 1 + step) % #cart.items + 1
	sendCart()
end

lib.addKeybind({ name = 'ox_inventory_cart_up', description = 'Einkaufszettel: nach oben', defaultKey = 'UP', onPressed = function() moveSelection(-1) end })
lib.addKeybind({ name = 'ox_inventory_cart_down', description = 'Einkaufszettel: nach unten', defaultKey = 'DOWN', onPressed = function() moveSelection(1) end })

lib.addKeybind({
	name = 'ox_inventory_cart_remove',
	description = 'Einkaufszettel: Ware zurücklegen',
	defaultKey = 'BACK',
	onPressed = function()
		if not cart or #cart.items == 0 or busy or IsNuiFocused() then return end

		busy = true

		local entry = cart.items[selected]

		if entry then
			grabAnim(0.9)
			lib.callback.await('ox_inventory:storeReturn', false, entry.name)
		end

		busy = false
	end,
})

RegisterNetEvent('ox_inventory:storeCart', function(data)
	if source == '' then return end

	cart = data
	sendCart()
end)

-- ---------------------------------------------------------------------------
-- Ware finden
-- ---------------------------------------------------------------------------
---@param entity number
---@return vector3 centre, number radius
local function boundsOf(entity)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local centre = (min + max) / 2

	return GetOffsetFromEntityInWorldCoords(entity, centre.x, centre.y, centre.z), #(max - min) / 2
end

---Hat jemand genau dieses Prop genommen?
---@param model number
---@param coords vector3
---@param index number? Platz in einer Warenreihe
local function isTaken(model, coords, index)
	for _, entry in pairs(taken) do
		if entry.model == model and entry.index == index and #(coords - vec3(entry.coords.x, entry.coords.y, entry.coords.z)) < 0.09 then return true end
	end

	return false
end

---@param entity number
---@param state boolean
local function setHidden(entity, state)
	if state == (hidden[entity] or false) then return end

	hidden[entity] = state or nil

	if DoesEntityExist(entity) then
		SetEntityVisible(entity, not state, false)
		SetEntityCollision(entity, not state, true)
	end
end

---Vom Admin entfernte Props: Model -> Stellen
---@type table<number, { coords: vector3, index?: number }[]>
local removedProps = {}
---Props, die das Spiel gerade fuer uns ausblendet
---@type table<number, { model: number, coords: vector3 }>
local modelHides = {}
---@type table<number, boolean> ausgeblendet, weil ein Admin sie entfernt hat
local erased = {}

local function indexRemoved()
	table.wipe(removedProps)

	for _, entry in pairs(entries) do
		if entry.kind == 'hide' then
			local data = entry.data
			local model = DropRules.hash(data.model)
			local list = removedProps[model] or {}

			list[#list + 1] = { coords = vec3(data.x, data.y, data.z), index = data.index }
			removedProps[model] = list
		end
	end
end

---Hat ein Admin dieses Prop entfernt?
---@param model number
---@param coords vector3
---@param index number?
---@return boolean
local function isRemoved(model, coords, index)
	local list = removedProps[model]

	for i = 1, list and #list or 0 do
		if list[i].index == index and #(coords - list[i].coords) < 0.05 then return true end
	end

	return false
end

---Props aus der Map blendet das Spiel selbst aus, auch wenn sie neu geladen werden.
---@param store table? nil = alles wieder zeigen
local function syncHides(store)
	for id, hide in pairs(modelHides) do
		if not store or not entries[id] then
			RemoveModelHide(hide.coords.x, hide.coords.y, hide.coords.z, 0.05, hide.model, false)
			modelHides[id] = nil
		end
	end

	if not store then return end

	for id, entry in pairs(entries) do
		if entry.kind == 'hide' and not entry.data.index and not modelHides[id] then
			local coords = vec3(entry.data.x, entry.data.y, entry.data.z)

			if #(coords - store.coords) <= store.radius + 3.0 then
				local model = DropRules.hash(entry.data.model)

				modelHides[id] = { model = model, coords = coords }
				CreateModelHideExcludingScriptObjects(coords.x, coords.y, coords.z, 0.05, model, false)
			end
		end
	end
end

---Was fuer ein Prop ist das?
---  single  ein einzelnes Produkt: verschwindet, wenn es jemand nimmt
---  row     eine Reihe gleicher Produkte: wird durch einzelne Props ersetzt
---  bulk    alles Groessere (Regal, Staender, Stapel): bleibt immer stehen
---@class StoreLayout
---@field kind 'single' | 'row' | 'bulk'
---@field product? number
---@field yaw? number
---@field places? vector3[]

---@type table<number, StoreLayout>
local layouts = {}

---@type StoreLayout
local BULK = { kind = 'bulk' }

---@param model number
---@param item string
---@return StoreLayout
local function layoutOf(model, item)
	local layout = layouts[model]

	if layout then return layout end

	layout = { kind = 'bulk' }

	local min, max = GetModelDimensions(model)
	local size = max - min
	local largest = math.max(size.x, size.y, size.z)
	local product = Drops.getModel(item)

	if not product or not pcall(lib.requestModel, product, 3000) then
		if largest <= cfg.goods.maxSingle then layout.kind = 'single' end

		-- Nicht merken: Vielleicht laedt das Prop beim naechsten Mal
		return layout
	end

	local low, high = GetModelDimensions(product)
	local unit = high - low
	local volume, unitVolume = size.x * size.y * size.z, math.max(unit.x * unit.y * unit.z, 1e-7)

	SetModelAsNoLongerNeeded(product)

	if largest <= cfg.goods.maxSingle and (product == model or volume <= unitVolume * 2.5) then
		layout.kind = 'single'
	elseif cfg.goods.splitRows and product ~= model and math.abs(size.z / unit.z - 1) <= 0.2 then
		-- Genau ein Produkt hoch: Wie viele stehen neben- und hintereinander? Quer nur, wenn das deutlich besser passt.
		local best

		for _, yaw in ipairs({ 0.0, 90.0 }) do
			local width, depth = yaw == 0.0 and unit.x or unit.y, yaw == 0.0 and unit.y or unit.x
			local columns, lines = math.floor(size.x / (width * 1.03) + 0.15), math.floor(size.y / (depth * 1.03) + 0.15)
			local covered = columns * width / size.x * (lines * depth / size.y)

			if columns * lines >= 2 and columns * lines <= cfg.goods.maxPerRow and covered >= 0.5 and (not best or covered > best.covered + 0.2) then
				best = { yaw = yaw, columns = columns, lines = lines, covered = covered }
			end
		end

		if best then
			local centre = (low + high) / 2
			local x = best.yaw == 0.0 and centre.x or -centre.y
			local y = best.yaw == 0.0 and centre.y or centre.x
			local places = {}

			for line = 1, best.lines do
				for column = 1, best.columns do
					places[#places + 1] = vec3(
						min.x + size.x * (column - 0.5) / best.columns - x,
						min.y + size.y * (line - 0.5) / best.lines - y,
						min.z - low.z
					)
				end
			end

			layout = { kind = 'row', product = product, yaw = best.yaw, places = places }
		end
	end

	layouts[model] = layout

	return layout
end

---@param entity number die Reihe
local function removeRow(entity)
	local row = rows[entity]

	if not row then return end

	rows[entity] = nil
	rackPlaces[entity] = nil
	setHidden(entity, false)

	for _, prop in pairs(row) do
		if DoesEntityExist(prop) then Utils.DeleteEntity(prop) end
	end
end

---Ersetzt eine Warenreihe durch einzelne Props. Erst wenn alle stehen, wird die Reihe selbst unsichtbar.
---@param entity number
---@param model number
---@param position vector3
---@param layout StoreLayout
---@return table<number, number>? props Platz -> Prop
local function buildRow(entity, model, position, layout)
	local row = rows[entity]

	if not row then
		local used = 0

		for _, other in pairs(rows) do
			for _ in pairs(other) do used += 1 end
		end

		if used + #layout.places > cfg.goods.maxProps then return end
		if not pcall(lib.requestModel, layout.product, 3000) or not current or not DoesEntityExist(entity) then return end

		row = {}
		rows[entity] = row
	elseif not HasModelLoaded(layout.product) and not pcall(lib.requestModel, layout.product, 3000) then
		return row
	end

	local rotation = GetEntityRotation(entity, 2)

	for index = 1, #layout.places do
		local prop = row[index]
		local exists = prop and DoesEntityExist(prop)

		if isTaken(model, position, index) or isRemoved(model, position, index) then
			if exists then Utils.DeleteEntity(prop) end

			row[index] = nil
		elseif not exists then
			local place = layout.places[index]
			local coords = GetOffsetFromEntityInWorldCoords(entity, place.x, place.y, place.z)

			prop = CreateObjectNoOffset(layout.product, coords.x, coords.y, coords.z, false, true, false)
			row[index] = prop and prop ~= 0 and prop or nil

			if row[index] then
				SetEntityAsMissionEntity(prop, true, true)
				SetEntityRotation(prop, rotation.x, rotation.y, rotation.z + layout.yaw, 2, false)
				SetEntityCollision(prop, false, false)
				FreezeEntityPosition(prop, true)
			end
		end
	end

	SetModelAsNoLongerNeeded(layout.product)
	setHidden(entity, true)

	return row
end

---Stellt Ware in die Faecher eines Kuehlschranks. Der Kuehlschrank selbst bleibt, wie er ist.
---@param entity number
---@param model number
---@param position vector3
---@return table<number, number>? props Platz -> Prop
local function buildRack(entity, model, position)
	local places = rackPlaces[entity]

	if not places then
		places = Racks.places(entity, model, racks[model])

		if not places or not places[1] then return end

		local used = 0

		for _, other in pairs(rows) do
			for _ in pairs(other) do used += 1 end
		end

		if used + #places > cfg.goods.maxProps or not current or not DoesEntityExist(entity) then return end

		rackPlaces[entity] = places
		rows[entity] = {}
	end

	local row = rows[entity]
	local heading = GetEntityHeading(entity)

	for index = 1, #places do
		local prop = row[index]
		local exists = prop and DoesEntityExist(prop)

		if isTaken(model, position, index) or isRemoved(model, position, index) then
			if exists then Utils.DeleteEntity(prop) end

			row[index] = nil
		elseif not exists then
			local place = places[index]

			row[index] = nil

			if HasModelLoaded(place.model) or pcall(lib.requestModel, place.model, 3000) then
				-- Waehrend des Ladens hat der Spieler den Laden verlassen
				if rows[entity] ~= row or not DoesEntityExist(entity) then return end

				local coords = GetOffsetFromEntityInWorldCoords(entity, place.offset.x, place.offset.y, place.offset.z)

				prop = CreateObjectNoOffset(place.model, coords.x, coords.y, coords.z, false, true, false)

				if prop and prop ~= 0 then
					row[index] = prop
					SetEntityAsMissionEntity(prop, true, true)
					SetEntityHeading(prop, heading + place.yaw)
					SetEntityCollision(prop, false, false)
					FreezeEntityPosition(prop, true)
				end
			end
		end
	end

	for index = 1, #places do SetModelAsNoLongerNeeded(places[index].model) end

	return row
end

---Platz der Waffenvitrine: vom Admin gesetzt, sonst sucht das Script den Tresen.
---@param store table
---@return ShowcaseSpot?
local function showcaseSpot(store)
	for _, entry in pairs(entries) do
		local data = entry.data

		if entry.kind == 'showcase' and #(vec3(data.x, data.y, data.z) - store.coords) <= store.radius + 3.0 then
			return { coords = vec3(data.x, data.y, data.z), heading = data.h, gap = data.gap }
		end
	end

	-- Nur ein richtiger Waffenladen hat von sich aus eine Vitrine
	if store.type ~= 'waffen' then return end
	if not store.showcase and #(GetEntityCoords(cache.ped) - store.coords) < 12.0 then store.showcase = Showcase.find(store) end

	return store.showcase
end

---Einzeln platzierte und ausgeblendete Waffen dieses Ladens.
---@param store table
---@return table<number, table>
local function weaponEntries(store)
	local list = {}

	for id, entry in pairs(entries) do
		if entry.kind == 'weapon' and entry.data.store == store.id then list[id] = entry end
	end

	return list
end

---@param entry table
local function spawnPlaced(entry)
	local model = entry.data.model and DropRules.hash(entry.data.model)

	-- Das gewaehlte Prop gibt es hier nicht: dann wenigstens das uebliche fuer diese Ware
	if (not model or not IsModelInCdimage(model)) and entry.kind == 'product' then model = Drops.getModel(entry.data.item) end
	if not model or not IsModelInCdimage(model) or not pcall(lib.requestModel, model, 3000) then return end
	if placed[entry.id] or not current or not entries[entry.id] then return end

	local data = entry.data
	local entity = CreateObjectNoOffset(model, data.x, data.y, data.z, false, true, false)

	SetModelAsNoLongerNeeded(model)

	if not entity or entity == 0 then return end

	placed[entry.id] = entity
	SetEntityAsMissionEntity(entity, true, true)
	SetEntityRotation(entity, data.rx or 0.0, data.ry or 0.0, data.rz or data.h or 0.0, 2, false)
	FreezeEntityPosition(entity, true)
	SetEntityInvincible(entity, true)
end

local function removePlaced(id)
	local entity = placed[id]

	placed[id] = nil

	if entity and DoesEntityExist(entity) then Utils.DeleteEntity(entity) end
end

---Alles, was man in diesem Laden gerade anfassen kann.
---@param store table
local function collect(store)
	local found, hasGoods, hasRegister = {}, false, false
	local own, mixed = {}, {}
	---@type table<number, table> vom Admin hingestellte Props, sie zaehlen wie welche aus der Map
	local deco = {}
	local lists = Stores.listsOf(store)
	local only = cfg.types[store.type].only
	local hasBasket = Stores.hasBasket(store)

	for _, entry in pairs(entries) do
		local data = entry.data

		if entry.kind == 'prop' and #(vec3(data.x, data.y, data.z) - store.coords) <= store.radius + 3.0 then
			if not placed[entry.id] or not DoesEntityExist(placed[entry.id]) then
				placed[entry.id] = nil
				spawnPlaced(entry)
			end

			if placed[entry.id] then deco[placed[entry.id]] = entry end
		elseif entry.kind == 'product' and #(vec3(data.x, data.y, data.z) - store.coords) <= store.radius + 3.0 then
			hasGoods = true

			if taken[('placed:%d'):format(entry.id)] then
				removePlaced(entry.id)
			else
				if not placed[entry.id] or not DoesEntityExist(placed[entry.id]) then
					placed[entry.id] = nil
					spawnPlaced(entry)
				end

				local entity = placed[entry.id]

				if entity then
					local centre, radius = boundsOf(entity)

					own[entity] = true
					found[#found + 1] = { entity = entity, kind = 'placed', id = entry.id, item = data.item, coords = centre, radius = radius }
				end
			end
		elseif (entry.kind == 'register' or entry.kind == 'basket' and hasBasket) and #(vec3(data.x, data.y, data.z) - store.coords) <= store.radius + 3.0 then
			if entry.kind == 'register' then hasRegister = true end

			found[#found + 1] = { kind = entry.kind, coords = vec3(data.x, data.y, data.z), radius = 0.45, id = entry.id }
		end
	end

	for id in pairs(placed) do
		if not entries[id] then removePlaced(id) end
	end

	syncHides(store)

	for entity in pairs(rows) do
		if not DoesEntityExist(entity) then removeRow(entity) end
	end

	local objects = {}

	for _, entity in ipairs(GetGamePool('CObject')) do
		if not own[entity] and not deco[entity] and DoesEntityExist(entity) then
			local model = DropRules.hash(GetEntityModel(entity))
			local gone = removedProps[model] and not IsEntityAMissionEntity(entity) and isRemoved(model, GetEntityCoords(entity))

			if gone then
				removeRow(entity)
				erased[entity] = true
				setHidden(entity, true)
			else
				if erased[entity] then
					erased[entity] = nil
					setHidden(entity, false)
				end

				objects[#objects + 1] = entity
			end
		end
	end

	for entity in pairs(deco) do objects[#objects + 1] = entity end

	for _, entity in ipairs(objects) do
		local extra = deco[entity]

		-- Was Scripts hinstellen (z.B. weggeworfene Items), ist keine Ware
		if DoesEntityExist(entity) and (extra or not IsEntityAMissionEntity(entity) or racks[DropRules.hash(GetEntityModel(entity))]) then
			local model = DropRules.hash(GetEntityModel(entity))
			local item = assigned[model] or propItems[model]
			local list = shelfLists[model]
			local rack = racks[model]
			local isRegister, isBasket = registers[model], basketStands[model]
			local stand = false

			if extra and not (item or list or rack or isRegister or isBasket) then
				-- Ersatz fuer etwas aus der Map: Es hat noch dieselbe Aufgabe
				local role = extra.data.role

				if role == 'register' then isRegister = true elseif role == 'basket' then isBasket = true else list = role end

				item = extra.data.item
				stand = item ~= nil
			end

			if only then
				-- Eigener Laden: Was nicht eingetragen ist, gibt es nicht. Die Regale zeigen dafuer die eigenen Abteilungen.
				if item and not Stores.sells(store, item) then item = nil end

				if rack and not lists[rack.list] then
					rack, list = nil, 'sortiment'
				elseif list and not lists[list] then
					list = 'sortiment'
				end
			end

			if (item or list or rack or isRegister or isBasket and hasBasket) and not IsEntityAttached(entity) then
				local position = GetEntityCoords(entity)

				if #(position - store.coords) <= store.radius then
					local centre, radius = boundsOf(entity)

					if item then
						local layout = stand and BULK or layoutOf(model, item)
						local row = layout.kind == 'row' and buildRow(entity, model, position, layout)

						hasGoods = true

						if row then
							for index, prop in pairs(row) do
								local middle, size = boundsOf(prop)

								found[#found + 1] = { entity = prop, kind = 'prop', item = item, model = model, coords = middle, origin = position, index = index, radius = size }
							end
						elseif layout.kind == 'single' then
							local gone = isTaken(model, position)

							setHidden(entity, gone)

							if not gone then found[#found + 1] = { entity = entity, kind = 'prop', item = item, model = model, coords = centre, origin = position, radius = radius } end
						else
							found[#found + 1] = { entity = entity, kind = 'bulk', item = item, id = extra?.id, model = model, coords = centre, origin = position, radius = radius }
						end
					elseif rack then
						local row = buildRack(entity, model, position)

						hasGoods = true

						if row then
							local places = rackPlaces[entity] or {}

							for index, prop in pairs(row) do
								if places[index] then
									local middle, size = boundsOf(prop)

									found[#found + 1] = { entity = prop, kind = 'prop', item = places[index].item, model = model, coords = middle, origin = position, index = index, radius = size }
								end
							end
						else
							found[#found + 1] = { entity = entity, kind = 'shelf', list = rack.list, coords = centre, radius = radius }
						end
					elseif list then
						local spot = { entity = entity, kind = 'shelf', list = list, coords = centre, radius = radius }

						if list == 'sortiment' then
							mixed[#mixed + 1] = spot
						else
							hasGoods = true
							found[#found + 1] = spot
						end
					elseif isRegister then
						hasRegister = true
						found[#found + 1] = { entity = entity, kind = 'register', coords = centre, radius = radius }
					else
						found[#found + 1] = { entity = entity, kind = 'basket', coords = centre, radius = radius }
					end
				end
			end
		end
	end

	-- Jedes Regal bekommt ein anderes Sortiment. Nach der Position sortiert sieht das jeder Spieler gleich.
	local assortment = Stores.assortment(store)

	table.sort(mixed, function(a, b)
		if math.abs(a.coords.x - b.coords.x) > 0.05 then return a.coords.x < b.coords.x end
		if math.abs(a.coords.y - b.coords.y) > 0.05 then return a.coords.y < b.coords.y end

		return a.coords.z < b.coords.z
	end)

	store.shown = {}

	for i = 1, #assortment > 0 and #mixed or 0 do
		local key = assortment[(i - 1) % #assortment + 1]

		hasGoods = true
		store.shown[key] = true
		mixed[i].list = key
		found[#found + 1] = mixed[i]
	end

	-- Im Ladeneditor zeigt die Vitrine gerade eine Vorschau
	if editing ~= true and Stores.sellsWeapons(store) then
		local pieces = Showcase.sync(showcaseSpot(store), weaponEntries(store), function(key)
			return key == movingPiece or taken[('display:%s:%s'):format(store.id, key)] ~= nil
		end, function() return current == store and editing ~= true end)

		for key, piece in pairs(pieces) do
			if not taken[('display:%s:%s'):format(store.id, key)] then
				local centre, radius = boundsOf(piece.entity)

				found[#found + 1] = { entity = piece.entity, kind = 'display', item = piece.item, id = piece.id, coords = centre, radius = radius }
			end
		end
	end

	-- Keine Kasse gefunden: dann gilt die Stelle aus data/stores.lua
	if not hasRegister then found[#found + 1] = { kind = 'register', coords = store.coords, radius = 0.6, fallback = true } end

	-- Waehrend des Ladens hat der Spieler den Laden verlassen
	if current ~= store then return end

	store.hasGoods = hasGoods
	spots = found
end

local scanning, again = false, false

local function scan()
	if scanning then
		again = true
		return
	end

	scanning = true

	repeat
		again = false

		if current then
			local ok, err = pcall(collect, current)

			if not ok then warn(('Ladenregale: %s'):format(err)) end
		end
	until not again

	scanning = false
end

-- ---------------------------------------------------------------------------
-- Anschauen
-- ---------------------------------------------------------------------------
---@return vector3 position, vector3 direction
local function cameraRay()
	local rotation = GetGameplayCamRot(2)
	local pitch, yaw = math.rad(rotation.x), math.rad(rotation.z)
	local flat = math.cos(pitch)

	return GetGameplayCamCoord(), vec3(-math.sin(yaw) * flat, math.cos(yaw) * flat, math.sin(pitch))
end

---Wo trifft der Blick dieses Prop? Gerechnet wird mit seiner Groesse, viele Regal-Props haben keine eigene Kollision.
---@param entity number
---@param position vector3
---@param direction vector3
---@return number? along Meter bis zum Treffer
local function hitBox(entity, position, direction)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local far = position + direction
	local from = GetOffsetFromEntityGivenWorldCoords(entity, position.x, position.y, position.z)
	local step = GetOffsetFromEntityGivenWorldCoords(entity, far.x, far.y, far.z) - from
	local near, limit = 0.0, 10.0

	for _, axis in ipairs({ 'x', 'y', 'z' }) do
		local origin, slope = from[axis], step[axis]

		if math.abs(slope) < 1e-6 then
			if origin < min[axis] or origin > max[axis] then return end
		else
			local first, second = (min[axis] - origin) / slope, (max[axis] - origin) / slope

			if first > second then first, second = second, first end

			near, limit = math.max(near, first), math.min(limit, second)

			if near > limit then return end
		end
	end

	return near
end

---Was der Spieler gerade anschaut und mit der Hand erreicht.
---@return table? spot, vector3? point genau diese Stelle
local function lookAt()
	local position, direction = cameraRay()
	local ped = GetEntityCoords(cache.ped)
	local best, bestScore, bestPoint

	for i = 1, #spots do
		local spot = spots[i]
		local goods = spot.kind == 'prop' or spot.kind == 'placed' or spot.kind == 'display'
		local score, point

		if (spot.kind == 'bulk' or spot.kind == 'shelf') and spot.entity then
			local along = #(ped - spot.coords) <= cfg.reach + spot.radius and DoesEntityExist(spot.entity) and hitBox(spot.entity, position, direction)

			if along then
				point = position + direction * along

				-- Einzelne Ware geht vor Reihen, Reihen gehen vor dem Regal dahinter
				if #(ped - point) <= cfg.reach then score = (spot.kind == 'bulk' and 1.0 or 2.0) + along * 0.01 end
			end
		elseif #(ped - spot.coords) <= (spot.kind == 'display' and cfg.showcase.reach or cfg.reach) + (goods and 0.0 or spot.radius * 0.6) then
			local offset = spot.coords - position
			local along = offset.x * direction.x + offset.y * direction.y + offset.z * direction.z

			if along > 0 then
				-- Abstand der Mitte zur Blickrichtung, gemessen an der Groesse des Props
				local distance = #(offset - direction * along) / math.max(0.1, math.min(spot.radius, goods and 0.3 or 1.1))

				-- Steht etwas hintereinander, zaehlt das vordere
				if distance < 1.0 then score, point = goods and distance * 0.7 + along * 0.1 or distance, spot.coords end
			end
		end

		if score and (not bestScore or score < bestScore) then best, bestScore, bestPoint = spot, score, point end
	end

	return best, bestPoint
end

---Wird weiter unten festgelegt
---@type fun(spot?: table, point?: vector3)
local setFocus

local outlined

---@param entity number?
local function outline(entity)
	if outlined == entity then return end

	if outlined and DoesEntityExist(outlined) then SetEntityDrawOutline(outlined, false) end

	outlined = entity

	if entity and DoesEntityExist(entity) then
		SetEntityDrawOutlineColor(255, 150, 60, 255)
		SetEntityDrawOutlineShader(1)
		SetEntityDrawOutline(entity, true)
	end
end

-- ---------------------------------------------------------------------------
-- Nehmen
-- ---------------------------------------------------------------------------
---Das Produkt loest sich vom Regal und wandert in die Hand.
---@param item string
---@param from vector3
local function pullOut(item, from)
	local model = Drops.getModel(item)

	if not model or not pcall(lib.requestModel, model, 1500) then return end

	local entity = CreateObjectNoOffset(model, from.x, from.y, from.z, false, true, false)

	SetModelAsNoLongerNeeded(model)

	if not entity or entity == 0 then return end

	SetEntityAsMissionEntity(entity, true, true)
	SetEntityCollision(entity, false, false)
	FreezeEntityPosition(entity, true)
	SetEntityHeading(entity, GetEntityHeading(cache.ped))

	local started = GetGameTimer()

	while true do
		local part = (GetGameTimer() - started) / 380

		if part >= 1 then break end

		local basketEntity = cart?.basket and Carry.basket()
		-- Mit Korb geht es gleich hinein
		local hand = basketEntity and GetOffsetFromEntityInWorldCoords(basketEntity, 0.0, 0.0, 0.2) or GetPedBoneCoords(cache.ped, 57005, 0.1, 0.02, 0.0)
		local coords = from + (hand - from) * (part * part * (3 - 2 * part))

		SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z, false, false, false)
		Wait(0)
	end

	Utils.DeleteEntity(entity)
end

---@param data table
---@param coords vector3
local function take(data, coords)
	if busy or not current then return end

	local allowed, message = Stores.canTake(cart or { basket = false, items = {} }, data.item, current)

	if not allowed then return notify('error', message) end

	busy = true

	TaskTurnPedToFaceCoord(cache.ped, coords.x, coords.y, coords.z, 400)
	grabAnim(coords.z - (GetEntityCoords(cache.ped).z - 1.0), coords)
	Wait(450)

	local success, err = lib.callback.await('ox_inventory:storeTake', false, current?.id, data)

	if success then
		PlaySoundFrontend(-1, 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
		pullOut(data.item, coords)
	else
		notify('error', err or 'Das geht gerade nicht.')
	end

	Wait(100)
	busy = false
end

---Ware, die fest im Regal-Modell steckt, oder Ware hinter der Theke.
---@param key string Liste aus data/stores.lua
---@param coords vector3
local function openList(key, coords)
	local list = Stores.list(current, key)

	if not list then return end

	local id = ('ox_inventory_store_%s'):format(key)
	local options = {}

	for i = 1, #list.items do
		local name = list.items[i]
		local product = Stores.product(name, current)

		if product and Items[name] then
			local license = product.license or current and current.license
			options[#options + 1] = {
				title = labelOf(name),
				description = license and ('%s, %s nötig'):format(money(product.price), Stores.licenseLabel(license)) or money(product.price),
				icon = imageOf(name),
				onSelect = function()
					take({ kind = 'list', item = name }, coords)

					-- Mit Korb nimmt man meistens mehr
					if cart?.basket and current then lib.showContext(id) end
				end,
			}
		end
	end

	lib.registerContext({ id = id, title = list.label, options = options })
	lib.showContext(id)
end

---Mehrere Listen auf einmal: erst die Abteilung, dann die Ware.
---@param keys string[]
---@param coords vector3
local function openCatalog(keys, coords)
	local options = {}

	for i = 1, #keys do
		local list = Stores.list(current, keys[i])

		if list and list.items[1] then
			options[#options + 1] = { title = list.label, icon = imageOf(list.items[1]), arrow = true, onSelect = function() openList(keys[i], coords) end }
		end
	end

	lib.registerContext({ id = 'ox_inventory_store_catalog', title = 'Sortiment', options = options })
	lib.showContext('ox_inventory_store_catalog')
end

---Waffe in 3D ansehen und drehen, danach vielleicht nehmen.
---@param coords vector3
---@param weapon string?
---@param light boolean?
---@param id number? einzeln platzierte Waffe
local function inspect(coords, weapon, light, id)
	if busy or not current then return end

	busy = true
	setFocus()

	local ok, name, withLight = pcall(Showcase.view, coords, weapon, light)

	if not ok then
		warn(('Waffenansicht: %s'):format(name))
		SendNUIMessage({ action = 'oxsWeapon' })
		RenderScriptCams(false, false, 0, true, true)
	end

	busy = false

	if ok and name then take({ kind = 'display', item = name, light = withLight or nil, id = name == weapon and id or nil }, coords) end
end

-- ---------------------------------------------------------------------------
-- Kasse
-- ---------------------------------------------------------------------------
---@param spot table
---@param method 'cash' | 'card'
local function pay(spot, method)
	if busy or not current then return end

	busy = true
	outline()

	local storeId = current.id
	local total, message = lib.callback.await('ox_inventory:storeCheckout', false, storeId, method)

	if not total then
		notify('error', message or 'Das geht gerade nicht.')
		busy = false
		return
	end

	local hasBasket = cart?.basket

	if hasBasket then TriggerServerEvent('ox_inventory:storeBasketDown', true) end

	local ok, err = pcall(function()
		local Checkout = require 'modules.stores.checkout'

		Checkout[method]({
			coords = spot.coords,
			entity = spot.entity,
			total = total,
			text = money(total),
			pay = function() return lib.callback.await('ox_inventory:storePay', false, storeId, method) end,
		})
	end)

	if hasBasket then TriggerServerEvent('ox_inventory:storeBasketDown', false) end
	if not ok then warn(('Bezahlen fehlgeschlagen: %s'):format(err)) end

	busy = false
end

---@param take boolean
local function basket(take)
	if busy or not current then return end

	busy = true
	grabAnim(0.9)
	Wait(400)

	local success, message = lib.callback.await('ox_inventory:storeBasket', false, current?.id, take)

	if not success and message then notify('error', message) end

	busy = false
end

---@param label string
---@param icon string
---@param action fun()
---@return table
local function option(label, icon, action)
	return {
		name = ('ox_inventory_store_%s'):format(label),
		label = label,
		icon = ('fas fa-%s'):format(icon),
		-- Ob es nah genug ist, entscheidet lookAt
		distance = 25.0,
		onSelect = function() CreateThread(action) end,
	}
end

---@type { spot: table, point: vector3 }?
local focus

---@param spot table
---@return table[]
local function registerOptions(spot)
	local kind = cfg.types[current.type]
	local options = {}
	local count = cart and Stores.count(cart) or 0

	if count > 0 then
		local total = money(Stores.total(cart, current))

		options[1] = option(('Bar bezahlen (%s)'):format(total), 'money-bill-wave', function() pay(spot, 'cash') end)
		options[2] = option(('Mit Karte bezahlen (%s)'):format(total), 'credit-card', function() pay(spot, 'card') end)
	end

	if not cart?.basket and Stores.hasBasket(current) then
		options[#options + 1] = option('Einkaufskorb nehmen', 'basket-shopping', function() basket(true) end)
	elseif cart?.basket and count == 0 then
		options[#options + 1] = option('Einkaufskorb zurückgeben', 'basket-shopping', function() basket(false) end)
	end

	local function addLists(keys)
		for i = 1, #keys do
			local key = keys[i]

			if key == cfg.showcase.list then
				options[#options + 1] = option('Waffen ansehen', 'gun', function() inspect(spot.coords) end)
			elseif Stores.list(current, key) then
				options[#options + 1] = option(Stores.list(current, key).label, 'store', function() openList(key, spot.coords) end)
			end
		end
	end

	addLists(kind.counter)

	if Stores.sellsWeapons(current) and not lib.table.contains(kind.counter, cfg.showcase.list) then addLists({ cfg.showcase.list }) end

	local keys = {}

	-- Kein einziges Produkt im Laden gefunden (fremdes MLO): dann gibt es alles an der Kasse
	if not current.hasGoods then
		for _, key in ipairs(kind.fallback) do keys[#keys + 1] = key end
		for _, key in ipairs(Stores.assortment(current)) do keys[#keys + 1] = key end
	else
		-- Was ein Admin fuer diesen Laden ausgesucht hat, muss es auch geben, wenn die Regale nicht reichen
		for _, key in ipairs(current.ownLists or {}) do
			if not current.shown?[key] then keys[#keys + 1] = key end
		end

		for _, key in ipairs(current.sortiment or {}) do
			if not current.shown?[key] then keys[#keys + 1] = key end
		end
	end

	if #keys == 1 then
		addLists(keys)
	elseif #keys > 1 then
		options[#options + 1] = option('Sortiment ansehen', 'store', function() openCatalog(keys, spot.coords) end)
	end

	return options
end

---Was ox_target an dieser Stelle anbietet.
---@param spot table
---@return table[]
local function optionsFor(spot)
	if spot.kind == 'display' then
		local weapon = Stores.isWeapon(spot.item)
		local price = money(Stores.product(spot.item, current)?.price or 0)

		return {
			option(weapon and ('%s ansehen (%s)'):format(labelOf(spot.item), price) or 'An einer Waffe ansehen', 'eye', function()
				inspect(spot.coords, weapon and spot.item or nil, not weapon, spot.id)
			end),
			option(('%s nehmen (%s)'):format(labelOf(spot.item), price), 'hand', function() take({ kind = 'display', item = spot.item, id = spot.id }, spot.coords) end),
		}
	elseif spot.item then
		local label = ('%s nehmen (%s)'):format(labelOf(spot.item), money(Stores.product(spot.item, current)?.price or 0))

		return {
			option(label, 'hand', function()
				local point = focus and focus.spot == spot and focus.point or spot.coords

				if spot.kind == 'placed' then return take({ kind = 'placed', item = spot.item, id = spot.id }, spot.coords) end

				take({ kind = 'prop', item = spot.item, model = spot.model, coords = spot.origin, index = spot.index, id = spot.id, bulk = spot.kind == 'bulk' }, point)
			end),
		}
	elseif spot.kind == 'shelf' then
		return {
			option(('%s: Ware aussuchen'):format(Stores.list(current, spot.list).label), 'hand', function()
				openList(spot.list, focus and focus.spot == spot and focus.point or spot.coords)
			end),
		}
	elseif spot.kind == 'register' then
		return registerOptions(spot)
	elseif not cart?.basket then
		return { option('Einkaufskorb nehmen', 'basket-shopping', function() basket(true) end) }
	elseif Stores.count(cart) == 0 then
		return { option('Einkaufskorb zurückgeben', 'basket-shopping', function() basket(false) end) }
	end

	return {}
end

local zone, zoneKey

---Zeigt die Auswahl fuer das angeschaute Prop in ox_target. Dafuer reicht eine einzige Zone, die mit dem Blick wandert:
---So funktioniert es auch bei Props ohne Kollision, und es steht immer nur ein Produkt zur Wahl.
---@param spot table?
---@param point vector3?
function setFocus(spot, point)
	focus = spot and { spot = spot, point = point } or nil

	local key = spot and ('%s|%s|%s|%s|%s|%s|%s'):format(spot.kind, spot.entity or '', spot.id or '', spot.item or '', cart and cart.basket and 1 or 0,
		cart and Stores.total(cart, current) or 0, cart and Stores.count(cart) or 0) or nil

	if key == zoneKey then return end

	zoneKey = key

	if zone then
		exports.ox_target:removeZone(zone)
		zone = nil
	end

	-- Ganze Regale bekommen keinen Rahmen, nur das Produkt, das man auch bekommt
	outline(spot and (spot.kind == 'prop' or spot.kind == 'placed' or spot.kind == 'display') and spot.entity or nil)

	local options = spot and optionsFor(spot)

	if options and #options > 0 then
		zone = exports.ox_target:addSphereZone({ coords = point, radius = 15.0, options = options })
	end
end

---Haelt der Spieler gerade das Auge offen?
---@return boolean
local function isTargeting()
	local ok, active = pcall(function() return exports.ox_target:isActive() end)

	-- Alte Versionen von ox_target koennen das nicht beantworten
	return not ok or active == true
end

-- ---------------------------------------------------------------------------
-- Im Laden
-- ---------------------------------------------------------------------------
local function leave()
	current = nil
	spots = {}
	setFocus()
	outline()

	Showcase.use()

	for id in pairs(placed) do removePlaced(id) end
	for entity in pairs(rows) do removeRow(entity) end
	Showcase.clear()
	for entity in pairs(hidden) do setHidden(entity, false) end
	table.wipe(erased)
	syncHides()
end

---@param store table
local function enter(store)
	if current == store then return end
	if current then leave() end

	current = store
	Showcase.use(store)

	CreateThread(function()
		while current == store do
			scan()
			Wait(1200)
		end
	end)

	CreateThread(function()
		while current == store do
			local blocked = busy or editing or cache.vehicle or PlayerData.dead or not PlayerData.loaded or LocalPlayer.state.invOpen
				or LocalPlayer.state.invBusy or IsPauseMenuActive() or lib.progressActive()

			if blocked or not isTargeting() then
				setFocus()
				Wait(120)
			elseif IsNuiFocused() then
				-- Maus ist frei, um etwas anzuklicken: Die Auswahl bleibt stehen
				Wait(50)
			else
				local spot, point = lookAt()

				-- Gerade vom Server weggenommen oder aus der Welt verschwunden
				if spot and spot.entity and (hidden[spot.entity] or not DoesEntityExist(spot.entity)) then spot = nil end

				setFocus(spot, point)
				Wait(30)
			end
		end
	end)
end

local blips = {}

local function createBlips()
	for i = 1, #blips do RemoveBlip(blips[i]) end

	table.wipe(blips)

	for id, store in pairs(stores) do
		local blip = store.blip

		if blip == nil then blip = cfg.types[store.type].blip end

		if blip then
			local handle = AddBlipForCoord(store.coords.x, store.coords.y, store.coords.z)

			SetBlipSprite(handle, blip.id)
			SetBlipDisplay(handle, 4)
			SetBlipScale(handle, blip.scale)
			SetBlipColour(handle, blip.colour)
			SetBlipAsShortRange(handle, true)
			BeginTextCommandSetBlipName('STRING')
			AddTextComponentSubstringPlayerName(store.label or cfg.types[store.type].label)
			EndTextCommandSetBlipName(handle)
			blips[#blips + 1] = handle
		end
	end
end

---@param data table
local function load(data)
	if not data then return end

	local active = current?.id

	leave()
	table.wipe(stores)
	table.wipe(entries)
	table.wipe(assigned)
	table.wipe(Stores.customPrices)

	local rackSettings = {}

	for id, store in pairs(data.stores) do stores[id] = store end
	for name, price in pairs(data.prices or {}) do Stores.customPrices[name] = price end

	for _, entry in pairs(data.entries) do
		entries[entry.id] = entry

		if entry.kind == 'assign' then assigned[DropRules.hash(entry.data.model)] = entry.data.item end
		if entry.kind == 'rack' then rackSettings[DropRules.hash(entry.data.model)] = entry.data end
	end

	indexRemoved()
	Racks.configure(rackSettings)
	Stores.licenses = data.licenses or {}

	taken = data.taken or {}
	createBlips()

	if active and stores[active] then enter(stores[active]) end
end

RegisterNetEvent('ox_inventory:storeData', function(data)
	if source ~= '' then load(data) end
end)

---Ein Prop oder eine Waffe wurde platziert, verschoben, getauscht oder entfernt.
---@param removed number[]
---@param added table[]
---@param prices table<string, number>
RegisterNetEvent('ox_inventory:storeEntries', function(removed, added, prices)
	if source == '' then return end

	for i = 1, #removed do
		entries[removed[i]] = nil
		taken[('placed:%d'):format(removed[i])] = nil
	end

	for i = 1, #added do entries[added[i].id] = added[i] end

	table.wipe(Stores.customPrices)

	for name, price in pairs(prices or {}) do Stores.customPrices[name] = price end

	indexRemoved()

	if current then CreateThread(scan) end
end)

RegisterNetEvent('ox_inventory:storeProp', function(key, record)
	if source == '' then return end

	taken[key] = record

	if not current then return end

	-- Sofort reagieren, nicht erst beim naechsten Durchlauf
	if record and record.model then
		for i = 1, #spots do
			local spot = spots[i]

			if spot.entity and spot.kind == 'prop' and spot.model == record.model and isTaken(spot.model, spot.origin, spot.index) then setHidden(spot.entity, true) end
		end
	end

	CreateThread(scan)
end)

CreateThread(function()
	while not PlayerData.loaded do Wait(500) end

	load(lib.callback.await('ox_inventory:storeData', false))

	while true do
		Wait(700)

		local coords = GetEntityCoords(cache.ped)
		local nearest, distance

		for _, store in pairs(stores) do
			local away = #(coords - store.coords)

			if away <= store.radius + 2.0 and (not distance or away < distance) then nearest, distance = store, away end
		end

		-- Wer einkauft, bleibt in seinem Laden, auch wenn ein anderer naeher ist
		if cart and current and stores[cart.store] == current and #(coords - current.coords) <= current.radius + 2.0 then nearest = current end

		if nearest then
			enter(nearest)
		elseif current then
			leave()
		end

		if cart and PlayerData.dead then TriggerServerEvent('ox_inventory:storeAbandon') end
	end
end)

-- ---------------------------------------------------------------------------
-- Diebstahl-Alarm fuer Polizei, LSSD und USMS
-- ---------------------------------------------------------------------------
RegisterNetEvent('ox_inventory:theftAlert', function(data)
	if source == '' then return end

	local coords = data.coords
	local street = GetStreetNameFromHashKey(GetStreetNameAtCoord(coords.x, coords.y, coords.z))

	lib.notify({
		id = ('theft_%s'):format(data.store),
		title = 'Ladendiebstahl',
		description = ('%s, %s\n%d Teile im Wert von %s'):format(data.label, street, data.count, money(data.value)),
		type = 'error',
		icon = 'bell',
		duration = 12000,
		position = 'top-right',
	})

	SendNUIMessage({ action = 'oxsSound', name = 'alarm', volume = 0.7 })

	local blip = AddBlipForCoord(coords.x, coords.y, coords.z)

	SetBlipSprite(blip, 161)
	SetBlipScale(blip, 1.2)
	SetBlipColour(blip, 1)
	PulseBlip(blip)
	BeginTextCommandSetBlipName('STRING')
	AddTextComponentSubstringPlayerName(('Ladendiebstahl: %s'):format(data.label))
	EndTextCommandSetBlipName(blip)

	SetTimeout(cfg.theft.blipSeconds * 1000, function() RemoveBlip(blip) end)
end)

---Alles, was ein Admin in diesem Laden anfassen kann: Props aus der Map, einzelne Ware in Reihen und Selbstgestelltes.
---@return StoreTarget[]
local function editTargets()
	local targets, known = {}, {}
	local ped = GetEntityCoords(cache.ped)

	if not current then return targets end

	---@param entity number
	---@param entry table?
	---@return StoreTarget
	local function describe(entity, entry)
		local model = DropRules.hash(GetEntityModel(entity))
		local rack = racks[model]
		local item = assigned[model] or propItems[model]
		local role = registers[model] and 'register' or basketStands[model] and 'basket' or shelfLists[model] or rack and rack.list or nil
		local centre, radius = boundsOf(entity)
		local bulk = false

		if entry then
			if entry.kind == 'product' then
				item, role = entry.data.item, nil
			elseif not item and not role then
				item, role, bulk = entry.data.item, entry.data.role, entry.data.item ~= nil
			end
		end

		if item and entry?.kind ~= 'product' and not bulk then bulk = layoutOf(model, item).kind ~= 'single' end

		return {
			entity = entity, id = entry?.id, product = entry?.kind == 'product', model = model, origin = GetEntityCoords(entity), item = item, role = role, bulk = bulk,
			name = entry?.data.name or GetEntityArchetypeName(entity), coords = centre, radius = radius,
		}
	end

	for id, entity in pairs(placed) do
		if entries[id] and DoesEntityExist(entity) then known[entity] = describe(entity, entries[id]) end
	end

	for _, entity in ipairs(GetGamePool('CObject')) do
		if not known[entity] and DoesEntityExist(entity) and not erased[entity] and (not hidden[entity] or rows[entity]) and not IsEntityAMissionEntity(entity)
			and not IsEntityAttached(entity) and #(GetEntityCoords(entity) - current.coords) <= current.radius + 3.0 then
			known[entity] = describe(entity)
		end
	end

	for entity, target in pairs(known) do
		local row = rows[entity]

		if row then
			local places = rackPlaces[entity]

			target.parts = {}

			for index, prop in pairs(row) do
				if DoesEntityExist(prop) then
					local centre, radius = boundsOf(prop)

					target.parts[#target.parts + 1] = prop
					targets[#targets + 1] = {
						entity = prop, whole = target, index = index, model = target.model, origin = target.origin, coords = centre, radius = radius,
						item = places and places[index]?.item or not places and target.item or nil, name = GetEntityArchetypeName(prop),
					}
				end
			end
		end

		-- Eine zerlegte Reihe ist selbst unsichtbar, man trifft nur ihre Teile
		if not hidden[entity] then targets[#targets + 1] = target end
	end

	for i = #targets, 1, -1 do
		if #(targets[i].coords - ped) > 8.0 + targets[i].radius then table.remove(targets, i) end
	end

	return targets
end

---Blendet ein Prop aus, solange seine Kopie am Blick haengt.
---@param target StoreTarget
---@param state boolean
local function showTarget(target, state)
	local list = { target.entity }

	for i = 1, target.parts and #target.parts or 0 do list[#list + 1] = target.parts[i] end

	for i = 1, #list do
		if DoesEntityExist(list[i]) and not hidden[list[i]] then
			SetEntityVisible(list[i], state, false)

			-- Einzelne Ware in Reihen hat nie eine Kollision
			if i == 1 and not target.index then SetEntityCollision(list[i], state, true) end
		end
	end
end

---@param creator boolean? /shopscreator statt /ladeneditor
RegisterNetEvent('ox_inventory:storeEditor', function(creator)
	if source == '' or editing then return end

	local Editor = require(creator and 'modules.stores.creator' or 'modules.stores.editor')

	Editor.open({
		stores = stores,
		entries = entries,
		setEditing = function(state)
			editing = state

			if state then setFocus() end
		end,
		setMoving = function(key)
			movingPiece = key
			scan()
		end,
		getStore = function() return current end,
		weaponEntries = weaponEntries,
		editTargets = editTargets,
		showTarget = showTarget,
		hitBox = hitBox,
		cameraRay = cameraRay,
		labelOf = labelOf,
	})
end)

AddEventHandler('onResourceStop', function(resource)
	if resource ~= cache.resource then return end

	leave()
end)
