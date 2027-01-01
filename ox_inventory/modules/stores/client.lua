if not lib then return end

---Laeden: Ware im Regal anschauen, nehmen, in den Korb legen, an der Kasse bezahlen.
local Stores = require 'modules.stores.shared'
local Drops = require 'modules.drops.client'
local DropRules = require 'modules.drops.shared'
local Utils = require 'modules.utils.client'
local Items = require 'modules.items.client'

local cfg = Stores.cfg

---@type table<string, table>
local stores = {}
---@type table<number, table> Eintraege aus dem Ladeneditor
local entries = {}
---@type table<string, table> genommene Ware
local taken = {}

---@type table? Laden, in dem der Spieler gerade ist
local current
---@type { store: string, basket: boolean, items: { name: string, count: number }[] }?
local cart
local selected = 1
local busy = false
local editing = false

---@type { entity?: number, kind: string, item?: string, list?: string, coords: vector3, model?: number, id?: number, radius: number }[]
local spots = {}
---@type table<number, number> Editor-Ware -> Prop
local placed = {}
---@type table<number, boolean> Props, die gerade unsichtbar sind, weil sie jemand genommen hat
local hidden = {}

local propItems, shelfLists, registers, basketStands = {}, {}, {}, {}

for model, item in pairs(cfg.props) do propItems[DropRules.hash(model)] = item end
for model, list in pairs(cfg.shelves) do shelfLists[DropRules.hash(model)] = list end
for i = 1, #cfg.registers do registers[DropRules.hash(cfg.registers[i])] = true end
for i = 1, #cfg.basketStands do basketStands[DropRules.hash(cfg.basketStands[i])] = true end

local assigned = {}

local function notify(kind, text)
	lib.notify({ id = 'store', type = kind, description = text })
end

---@param name string
---@return string
local function labelOf(name)
	local item = Items[name]
	local product = Stores.product(name)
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

-- ---------------------------------------------------------------------------
-- Einkaufszettel
-- ---------------------------------------------------------------------------
local function sendCart()
	if not cart or #cart.items == 0 and not cart.basket then
		return SendNUIMessage({ action = 'oxsCart' })
	end

	local items = {}

	selected = math.max(1, math.min(selected, #cart.items))

	for i = 1, #cart.items do
		local entry = cart.items[i]

		items[i] = { label = labelOf(entry.name), count = entry.count, price = Stores.product(entry.name)?.price or 0, image = imageOf(entry.name) }
	end

	SendNUIMessage({
		action = 'oxsCart',
		data = { items = items, selected = selected - 1, basket = cart.basket, count = Stores.count(cart), limit = Stores.limit(cart), total = Stores.total(cart) },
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
			Utils.PlayAnim(0, 'anim@am_hold_up@male', 'shoplift_mid', 4.0, 4.0, 900, 48, 0.0, false, false, false)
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
local function isTaken(model, coords)
	for _, entry in pairs(taken) do
		if entry.model == model and #(coords - vec3(entry.coords.x, entry.coords.y, entry.coords.z)) < 0.09 then return true end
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

---@param entry table
local function spawnPlaced(entry)
	local model = Drops.getModel(entry.data.item)

	if not model or not pcall(lib.requestModel, model, 3000) then return end
	if placed[entry.id] or not current or not entries[entry.id] then return end

	local data = entry.data
	local entity = CreateObjectNoOffset(model, data.x, data.y, data.z, false, true, false)

	SetModelAsNoLongerNeeded(model)

	if not entity or entity == 0 then return end

	placed[entry.id] = entity
	SetEntityAsMissionEntity(entity, true, true)
	SetEntityHeading(entity, data.h or 0.0)
	FreezeEntityPosition(entity, true)
	SetEntityInvincible(entity, true)
end

local function removePlaced(id)
	local entity = placed[id]

	placed[id] = nil

	if entity and DoesEntityExist(entity) then Utils.DeleteEntity(entity) end
end

---Alles, was man in diesem Laden gerade anfassen kann.
local function scan()
	local store = current

	if not store then return end

	local found, hasGoods, hasRegister = {}, false, false
	local own = {}

	for _, entry in pairs(entries) do
		local data = entry.data

		if entry.kind == 'product' and #(vec3(data.x, data.y, data.z) - store.coords) <= store.radius + 3.0 then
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
		elseif (entry.kind == 'register' or entry.kind == 'basket') and #(vec3(data.x, data.y, data.z) - store.coords) <= store.radius + 3.0 then
			if entry.kind == 'register' then hasRegister = true end

			found[#found + 1] = { kind = entry.kind, coords = vec3(data.x, data.y, data.z), radius = 0.45, id = entry.id }
		end
	end

	for id in pairs(placed) do
		if not entries[id] then removePlaced(id) end
	end

	for _, entity in ipairs(GetGamePool('CObject')) do
		-- Was Scripts hinstellen (z.B. weggeworfene Items), ist keine Ware
		if not own[entity] and DoesEntityExist(entity) and not IsEntityAMissionEntity(entity) then
			local model = DropRules.hash(GetEntityModel(entity))
			local item = assigned[model] or propItems[model]
			local list = shelfLists[model]

			if (item or list or registers[model] or basketStands[model]) and not IsEntityAttached(entity) then
				local position = GetEntityCoords(entity)

				if #(position - store.coords) <= store.radius then
					local centre, radius = boundsOf(entity)

					if item then
						local gone = isTaken(model, position)

						hasGoods = true
						setHidden(entity, gone)

						if not gone then found[#found + 1] = { entity = entity, kind = 'prop', item = item, model = model, coords = centre, origin = position, radius = radius } end
					elseif list then
						hasGoods = true
						found[#found + 1] = { entity = entity, kind = 'shelf', list = list, coords = centre, radius = radius }
					elseif registers[model] then
						hasRegister = true
						found[#found + 1] = { entity = entity, kind = 'register', coords = centre, radius = radius }
					else
						found[#found + 1] = { entity = entity, kind = 'basket', coords = centre, radius = radius }
					end
				end
			end
		end
	end

	-- Keine Kasse gefunden: dann gilt die Stelle aus data/stores.lua
	if not hasRegister then found[#found + 1] = { kind = 'register', coords = store.coords, radius = 0.6, fallback = true } end

	store.hasGoods = hasGoods
	spots = found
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

---Was der Spieler gerade anschaut und mit der Hand erreicht.
---@return table?
local function lookAt()
	local position, direction = cameraRay()
	local ped = GetEntityCoords(cache.ped)
	local best, bestScore

	for i = 1, #spots do
		local spot = spots[i]
		local goods = spot.kind == 'prop' or spot.kind == 'placed'
		local reach = cfg.reach + (goods and 0.0 or spot.radius * 0.6)

		if #(ped - spot.coords) <= reach then
			local offset = spot.coords - position
			local along = offset.x * direction.x + offset.y * direction.y + offset.z * direction.z

			if along > 0 then
				-- Abstand der Mitte zur Blickrichtung, gemessen an der Groesse des Props
				local distance = #(offset - direction * along)
				local size = math.max(0.1, math.min(spot.radius, goods and 0.3 or 1.1))
				local score = distance / size

				-- Regale liegen hinter der Ware: Einzelne Ware geht immer vor
				if not goods then score += 1.0 end

				if score < (goods and 1.0 or 2.0) and (not bestScore or score < bestScore) then best, bestScore = spot, score end
			end
		end
	end

	return best
end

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

local lastPrompt

---@param data table?
local function prompt(data)
	local key = data and ('%s|%s|%s'):format(data.title, data.text or '', data.key) or nil

	if key == lastPrompt then return end

	lastPrompt = key
	SendNUIMessage({ action = 'oxsPrompt', data = data })
end

-- ---------------------------------------------------------------------------
-- Nehmen
-- ---------------------------------------------------------------------------
---@param height number Hoehe der Ware ueber den Fuessen
local function grabAnim(height)
	local clip = height > 1.35 and 'shoplift_high' or height > 0.75 and 'shoplift_mid' or 'shoplift_low'

	Utils.PlayAnim(0, 'anim@am_hold_up@male', clip, 4.0, 4.0, 1200, 48, 0.0, false, false, false)
end

---@param data table
---@param coords vector3
local function take(data, coords)
	if busy or not current then return end

	local allowed, message = Stores.canTake(cart or { basket = false, items = {} }, data.item)

	if not allowed then return notify('error', message) end

	busy = true

	TaskTurnPedToFaceCoord(cache.ped, coords.x, coords.y, coords.z, 400)
	grabAnim(coords.z - (GetEntityCoords(cache.ped).z - 1.0))
	Wait(450)

	local success, err = lib.callback.await('ox_inventory:storeTake', false, current?.id, data)

	if success then
		PlaySoundFrontend(-1, 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
	else
		notify('error', err or 'Das geht gerade nicht.')
	end

	Wait(350)
	busy = false
end

---Ware, die fest im Regal-Modell steckt, oder Ware hinter der Theke.
---@param key string Liste aus data/stores.lua
---@param coords vector3
---@param back string?
local function openList(key, coords, back)
	local list = cfg.lists[key]

	if not list then return end

	local id = ('ox_inventory_store_%s'):format(key)
	local options = {}

	for i = 1, #list.items do
		local name = list.items[i]
		local product = Stores.product(name)

		if product and Items[name] then
			options[#options + 1] = {
				title = labelOf(name),
				description = money(product.price),
				icon = imageOf(name),
				onSelect = function()
					take({ kind = 'list', item = name }, coords)

					-- Mit Korb nimmt man meistens mehr
					if cart?.basket and current then lib.showContext(id) end
				end,
			}
		end
	end

	lib.registerContext({ id = id, title = list.label, menu = back, options = options })
	lib.showContext(id)
end

-- ---------------------------------------------------------------------------
-- Kasse
-- ---------------------------------------------------------------------------
---@param spot table
---@param method 'cash' | 'card'
local function pay(spot, method)
	if busy or not current then return end

	busy = true
	prompt()
	outline()

	local storeId = current.id
	local total, message = lib.callback.await('ox_inventory:storeCheckout', false, storeId, method)

	if not total then
		notify('error', message or 'Das geht gerade nicht.')
		busy = false
		return
	end

	local ok, err = pcall(function()
		local Checkout = require 'modules.stores.checkout'

		Checkout[method]({
			coords = spot.coords,
			total = total,
			text = money(total),
			pay = function() return lib.callback.await('ox_inventory:storePay', false, storeId, method) end,
		})
	end)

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

---@param spot table
local function openRegister(spot)
	local kind = cfg.types[current.type]
	local options = {}
	local count = cart and Stores.count(cart) or 0

	if count > 0 then
		local total = money(Stores.total(cart))

		options[1] = { title = 'Bar bezahlen', description = total, icon = 'money-bill-wave', onSelect = function() pay(spot, 'cash') end }
		options[2] = { title = 'Mit Karte bezahlen', description = total, icon = 'credit-card', onSelect = function() pay(spot, 'card') end }
	end

	if not cart?.basket then
		options[#options + 1] = { title = 'Einkaufskorb nehmen', description = ('Platz für %d Teile'):format(cfg.maxBasket), icon = 'basket-shopping', onSelect = function() basket(true) end }
	elseif count == 0 then
		options[#options + 1] = { title = 'Einkaufskorb zurückgeben', icon = 'basket-shopping', onSelect = function() basket(false) end }
	end

	local function addLists(keys)
		for i = 1, #keys do
			local key = keys[i]

			if cfg.lists[key] then
				options[#options + 1] = { title = cfg.lists[key].label, icon = 'store', arrow = true, onSelect = function() openList(key, spot.coords, 'ox_inventory_register') end }
			end
		end
	end

	addLists(kind.counter)

	-- Kein einziges Produkt im Laden gefunden (fremdes MLO): dann gibt es alles an der Kasse
	if not current.hasGoods then addLists(kind.fallback) end

	lib.registerContext({ id = 'ox_inventory_register', title = current.label or kind.label, options = options })
	lib.showContext('ox_inventory_register')
end

---@param spot table
local function use(spot)
	if spot.kind == 'prop' then
		take({ kind = 'prop', item = spot.item, model = spot.model, coords = spot.origin }, spot.coords)
	elseif spot.kind == 'placed' then
		take({ kind = 'placed', item = spot.item, id = spot.id }, spot.coords)
	elseif spot.kind == 'shelf' then
		openList(spot.list, spot.coords)
	elseif spot.kind == 'register' then
		openRegister(spot)
	elseif spot.kind == 'basket' then
		if not cart?.basket then basket(true) elseif Stores.count(cart) == 0 then basket(false) end
	end
end

---@param spot table
---@return table?
local function describe(spot)
	if spot.item then
		return { key = 'E', title = labelOf(spot.item), text = money(Stores.product(spot.item)?.price or 0), image = imageOf(spot.item) }
	elseif spot.kind == 'shelf' then
		return { key = 'E', title = cfg.lists[spot.list].label, text = 'Ware aussuchen' }
	elseif spot.kind == 'register' then
		local count = cart and Stores.count(cart) or 0

		return { key = 'E', title = 'Kasse', text = count > 0 and ('Bezahlen: %s'):format(money(Stores.total(cart))) or 'Einkaufskorb und Theke' }
	end

	return { key = 'E', title = 'Einkaufskorb', text = cart?.basket and 'Zurückgeben' or 'Nehmen' }
end

-- ---------------------------------------------------------------------------
-- Im Laden
-- ---------------------------------------------------------------------------
local function leave()
	current = nil
	spots = {}
	outline()
	prompt()

	for id in pairs(placed) do removePlaced(id) end
	for entity in pairs(hidden) do setHidden(entity, false) end
end

---@param store table
local function enter(store)
	if current == store then return end
	if current then leave() end

	current = store

	CreateThread(function()
		while current == store do
			scan()
			Wait(1200)
		end
	end)

	CreateThread(function()
		local spot, checked = nil, 0

		while current == store do
			Wait(0)

			local blocked = busy or editing or cache.vehicle or PlayerData.dead or not PlayerData.loaded or LocalPlayer.state.invOpen
				or LocalPlayer.state.invBusy or IsNuiFocused() or IsPauseMenuActive() or lib.progressActive()

			if blocked then
				spot = nil
				Wait(100)
			elseif GetGameTimer() - checked > 60 then
				checked = GetGameTimer()
				spot = lookAt()
			end

			-- Gerade vom Server weggenommen oder aus der Welt verschwunden
			if spot and spot.entity and (hidden[spot.entity] or not DoesEntityExist(spot.entity)) then spot = nil end

			outline(spot and spot.entity)
			prompt(spot and describe(spot) or nil)

			if spot then
				DisableControlAction(0, 38, true)

				if IsDisabledControlJustPressed(0, 38) then
					local target = spot

					CreateThread(function() use(target) end)
					spot = nil
				end
			end
		end
	end)
end

local blips = {}

local function createBlips()
	for i = 1, #blips do RemoveBlip(blips[i]) end

	table.wipe(blips)

	for id, store in pairs(stores) do
		local blip = cfg.types[store.type].blip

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

	for id, store in pairs(data.stores) do stores[id] = store end
	for name, price in pairs(data.prices or {}) do Stores.customPrices[name] = price end

	for _, entry in pairs(data.entries) do
		entries[entry.id] = entry

		if entry.kind == 'assign' then assigned[DropRules.hash(entry.data.model)] = entry.data.item end
	end

	taken = data.taken or {}
	createBlips()

	if active and stores[active] then enter(stores[active]) end
end

RegisterNetEvent('ox_inventory:storeData', function(data)
	if source ~= '' then load(data) end
end)

RegisterNetEvent('ox_inventory:storeProp', function(key, record)
	if source == '' then return end

	taken[key] = record

	if not current then return end

	-- Sofort reagieren, nicht erst beim naechsten Durchlauf
	if record and record.model then
		for i = 1, #spots do
			local spot = spots[i]

			if spot.entity and spot.model == record.model and isTaken(spot.model, spot.origin) then setHidden(spot.entity, true) end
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

RegisterNetEvent('ox_inventory:storeEditor', function()
	if source == '' or editing then return end

	local Editor = require 'modules.stores.editor'

	Editor.open({
		stores = stores,
		entries = entries,
		setEditing = function(state) editing = state end,
		cameraRay = cameraRay,
		labelOf = labelOf,
	})
end)

AddEventHandler('onResourceStop', function(resource)
	if resource ~= cache.resource then return end

	leave()
end)
