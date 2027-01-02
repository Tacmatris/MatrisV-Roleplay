if not lib then return end

---Props im Laden aussuchen, tauschen, verschieben und entfernen (/ladeneditor).
local PropEditor = {}

local Stores = require 'modules.stores.shared'
local Drops = require 'modules.drops.client'
local DropRules = require 'modules.drops.shared'
local Items = require 'modules.items.client'
local Utils = require 'modules.utils.client'

local cfg = Stores.cfg

---@class StoreTarget
---@field entity number
---@field id? number Nummer des Eintrags, wenn es ein Admin hingestellt hat
---@field product? boolean einzelne Ware aus dem Editor
---@field whole? StoreTarget Reihe oder Kuehlschrank, zu dem dieses Teil gehoert
---@field index? number Platz darin
---@field parts? number[] einzelne Props einer Reihe
---@field model number
---@field origin vector3
---@field item? string
---@field role? string Kasse, Korbstaender oder Abteilung
---@field bulk? boolean ganzer Staender: bleibt stehen, auch wenn jemand etwas nimmt
---@field name? string
---@field coords vector3
---@field radius number

---@type { label: string, goods?: boolean, props: string[] }[]
local groups = lib.load('data.shopprops')

---@type table<number, string> Model -> Name
local names = {}

for _, group in ipairs(groups) do
	for _, name in ipairs(group.props) do names[DropRules.hash(name)] = name end
end

---@param model number
---@return string
local function nameOf(model)
	return names[model] or ('Model %d'):format(model)
end

---@param list number[]
---@param seen table<number, boolean>
---@param name string | number
local function add(list, seen, name)
	local model = DropRules.hash(name)

	if type(name) == 'string' then names[model] = name end
	if seen[model] or not IsModelInCdimage(model) then return end

	seen[model] = true
	list[#list + 1] = model
end

---Was beim Blaettern mit Q und R kommt: erst die Props dieses Items, dann die passende Gruppe.
---@param model number? so sieht es gerade aus
---@param item string? einzelne Ware
---@return number[]
local function choicesFor(model, item)
	local list, seen = {}, {}

	if item then
		for _, name in ipairs(DropRules.candidates(item) or {}) do add(list, seen, name) end
	end

	local found = false

	for _, group in ipairs(groups) do
		local fits = false

		for _, name in ipairs(group.props) do
			if model and DropRules.hash(name) == model then fits = true end
		end

		if fits or item and group.goods then
			found = true

			for _, name in ipairs(group.props) do add(list, seen, name) end
		end
	end

	-- Unbekanntes Prop aus einem MLO: dann alles anbieten
	if not found then
		for _, group in ipairs(groups) do
			for _, name in ipairs(group.props) do add(list, seen, name) end
		end
	end

	return list
end

---@type { value: string, label: string }[]?
local options

---Alle Props zum Suchen, dazu ein Feld fuer eigene Model-Namen.
---@return number? model
local function pick()
	if not options then
		options = {}

		local used = {}

		for _, group in ipairs(groups) do
			for _, name in ipairs(group.props) do
				if not used[name] and IsModelInCdimage(DropRules.hash(name)) then
					used[name] = true
					options[#options + 1] = { value = name, label = ('%s: %s'):format(group.label, name) }
				end
			end
		end

		local goods = {}

		for name, item in pairs(Items) do
			if type(item) == 'table' and item.label then
				for _, prop in ipairs(DropRules.candidates(name) or {}) do
					if type(prop) == 'string' and not used[prop] and IsModelInCdimage(DropRules.hash(prop)) then
						used[prop] = true
						goods[#goods + 1] = { value = prop, label = ('%s: %s'):format(item.label, prop) }
					end
				end
			end
		end

		table.sort(goods, function(a, b) return a.label < b.label end)

		for i = 1, #goods do options[#options + 1] = goods[i] end
	end

	local input = lib.inputDialog('Prop auswählen', {
		{ type = 'select', label = 'Aus der Liste', options = options, searchable = true, clearable = true },
		{ type = 'input', label = 'Oder Model-Name', description = 'Auch von Props, die du selbst streamst' },
	})

	if not input then return end

	local name = input[2] and input[2]:gsub('%s', '') or ''

	if name == '' then name = input[1] end
	if not name or name == '' then return end

	name = name:lower()

	local model = DropRules.hash(name)

	if not IsModelInCdimage(model) then return 0 end

	names[model] = name

	return model
end

---@param context table
---@return table? store
local function storeHere(context)
	local store = context.getStore()

	if not store then require('modules.stores.editor').notify('error', 'Geh dafür in einen Laden.') end

	return store
end

---@param result table
---@return table data
local function position(result)
	return {
		x = result.origin.x, y = result.origin.y, z = result.origin.z, rx = result.rotation.x, ry = result.rotation.y, rz = result.rotation.z,
		model = result.model, name = names[result.model],
	}
end

---Neue Props hinstellen, eins nach dem anderen. Mit Item ist es Ware, die man nehmen kann.
---@param context table
---@param item string?
---@param price number?
function PropEditor.place(context, item, price)
	local Editor = require 'modules.stores.editor'

	if not storeHere(context) then return Editor.show() end

	local model

	if item then
		local models = choicesFor(nil, item)

		model = Drops.getModel(item) or models[1]
	else
		model = pick()
	end

	if not model or model == 0 then
		if model == 0 then Editor.notify('error', 'Dieses Prop gibt es nicht.') end

		return Editor.show()
	end

	Editor.run('props', function()
		local rotation

		while true do
			local result, entity = Editor.movePiece(nil, nil, {
				label = item and context.labelOf(item) or 'Neues Prop', model = model, models = choicesFor(model, item), rotation = rotation, pick = pick, nameOf = nameOf,
			})

			if type(result) == 'table' then
				local data = position(result)

				data.item, data.price = item, price
				Editor.save(item and 'product' or 'prop', data)

				-- Das naechste gleich wieder so halten
				model, rotation = result.model, result.rotation
			end

			if entity then Utils.DeleteEntity(entity) end
			if type(result) ~= 'table' then break end
		end
	end)
end

---@param target StoreTarget
---@return table
local function hideOf(target)
	return { model = target.model, name = not target.index and target.name or nil, x = target.origin.x, y = target.origin.y, z = target.origin.z, index = target.index }
end

---@param target StoreTarget
---@return boolean success
local function remove(target)
	local Editor = require 'modules.stores.editor'

	if not target.id then return Editor.save('hide', hideOf(target)) end

	local success = lib.callback.await('ox_inventory:storeDelete', false, target.id)

	Editor.notify(success and 'success' or 'error', success and 'Entfernt.' or 'Das hat nicht geklappt.')

	return success
end

---@param target StoreTarget
---@param result table
---@return boolean success
local function replace(target, result)
	local data = position(result)

	data.id = target.id

	if not target.id then data.hide = hideOf(target) end

	-- Ein einzelnes Teil bleibt dieselbe Ware, auch mit einem anderen Prop
	if target.product or target.item and not target.bulk then
		data.item = target.item

		return require('modules.stores.editor').save('product', data)
	end

	data.role, data.item = target.role, target.item

	return require('modules.stores.editor').save('prop', data)
end

---Was schaut der Admin an? Kleine Ware geht vor dem Regal, in dem sie steht.
---@param context table
---@param targets StoreTarget[]
---@return StoreTarget? target, boolean fixed fixed = dort ist nur die feste Map
local function lookedAt(context, targets)
	local origin, direction = context.cameraRay()
	local hit, coords, entity = require('modules.stores.editor').aim(9.0)
	local limit = (hit and #(coords - origin) or 9.0) + 0.5
	local best, bestScore

	for i = 1, #targets do
		local target = targets[i]
		local along = DoesEntityExist(target.entity) and context.hitBox(target.entity, origin, direction)

		-- Steht die Kamera mitten in dem Prop, ist es nicht gemeint
		if along and along > 0.02 and along <= limit then
			local score = along + (target.radius > 0.45 and 20.0 or 0.0)

			if target.radius > 0.45 and target.entity == entity then score -= 10.0 end
			if not bestScore or score < bestScore then best, bestScore = target, score end
		end
	end

	return best, hit and not best
end

---Props im Laden anschauen und tauschen, verschieben oder entfernen, so lange man will.
---@param context table
function PropEditor.edit(context)
	local Editor = require 'modules.stores.editor'

	if not storeHere(context) then return Editor.show() end

	Editor.run('props', function()
		local outline, shownHint = Editor.outliner(), nil
		local targets, refreshed = {}, 0
		local whole = false

		while context.getStore() do
			Wait(0)

			for _, control in ipairs({ 24, 25, 38, 47, 140, 141, 142, 177, 178, 200, 257 }) do DisableControlAction(0, control, true) end

			if GetGameTimer() - refreshed > 300 then
				targets, refreshed = context.editTargets(), GetGameTimer()
			end

			local looked, fixed = lookedAt(context, targets)

			if looked?.whole and IsDisabledControlJustPressed(0, 47) then whole = not whole end

			local target = whole and looked?.whole or looked

			outline(target and target.entity, target and target.parts)

			local text

			if target then
				local label = target.item and not target.parts and context.labelOf(target.item) or target.role == 'register' and 'Kasse' or target.parts and 'Ganzes Regal' or 'Prop'

				text = ('%s  \n%s  \n[E] Tauschen oder verschieben  \n[Entf] Entfernen%s  \n[Rücktaste] Fertig'):format(
					label, target.name or nameOf(target.model), looked.whole and (whole and '  \n[G] Nur ein Teil davon' or '  \n[G] Ganzes Regal auswählen') or '')
			else
				text = (fixed and 'Das ist fest in der Map  \nund lässt sich nicht ändern.' or 'Ein Prop anschauen') .. '  \n[Rücktaste] Fertig'
			end

			if text ~= shownHint then
				shownHint = text
				Editor.hint(text)
			end

			if target and IsDisabledControlJustPressed(0, 38) then
				local entity = target.entity
				local model = DropRules.hash(GetEntityModel(entity))
				local low, high = GetModelDimensions(model)
				local centre = (low + high) / 2
				local from = { coords = GetOffsetFromEntityInWorldCoords(entity, centre.x, centre.y, centre.z), rotation = GetEntityRotation(entity, 2) }

				if target.name and target.name ~= '' then names[model] = target.name end

				outline()
				context.showTarget(target, false)

				local ok, result, ghost = pcall(Editor.movePiece, nil, from, {
					label = target.item and context.labelOf(target.item) or 'Prop', model = model, pick = pick, nameOf = nameOf, canRemove = true,
					models = choicesFor(model, not target.bulk and target.item or nil),
				})
				local done = false

				if ok and result == 'remove' then done = remove(target) elseif ok and type(result) == 'table' then done = replace(target, result) end
				-- Nicht gespeichert: alles wieder wie vorher
				if not done then context.showTarget(target, true) end
				if not ok then warn(('Ladeneditor: %s'):format(result)) end

				-- Kurz warten, bis das neue Prop steht, sonst blinkt die Stelle
				if done then Wait(150) end
				if ghost then Utils.DeleteEntity(ghost) end

				shownHint, refreshed = nil, 0
			elseif target and IsDisabledControlJustPressed(0, 178) then
				outline()
				remove(target)
				Wait(150)

				refreshed = 0
			elseif IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then
				break
			end
		end

		outline()
	end)
end

---Entfernte Props aus der Map wieder hinstellen.
---@param context table
function PropEditor.restore(context)
	local Editor = require 'modules.stores.editor'
	local coords = GetEntityCoords(cache.ped)
	local list = {}

	for id, entry in pairs(context.entries) do
		local data = entry.data
		local distance = entry.kind == 'hide' and #(coords - vec3(data.x, data.y, data.z))

		if distance and distance < 60.0 then
			list[#list + 1] = {
				id = id, distance = distance,
				title = data.index and 'Ein Teil aus einem Regal' or data.name or nameOf(DropRules.hash(data.model)),
				description = ('%.1f m entfernt. Anklicken zum Zurückholen.'):format(distance), icon = 'rotate-left',
				onSelect = function()
					lib.callback.await('ox_inventory:storeDelete', false, id)
					Wait(200)
					PropEditor.restore(context)
				end,
			}
		end
	end

	table.sort(list, function(a, b) return a.distance < b.distance end)

	if #list > 1 then
		table.insert(list, 1, {
			title = ('Alle %d zurückholen'):format(#list), icon = 'rotate-left',
			onSelect = function()
				if lib.alertDialog({ header = 'Alle zurückholen?', content = 'Selbst hingestellte Props bleiben stehen.', centered = true, cancel = true }) == 'confirm' then
					for i = 1, #list do
						if list[i].id then lib.callback.await('ox_inventory:storeDelete', false, list[i].id) end
					end
				end

				Wait(200)
				PropEditor.restore(context)
			end,
		})
	elseif #list == 0 then
		list[1] = { title = 'Hier wurde nichts entfernt.', readOnly = true }
	end

	list[#list + 1] = { title = 'Zurück', icon = 'arrow-left', onSelect = Editor.show }

	lib.registerContext({ id = 'ox_inventory_store_removed', title = 'Entfernte Props (60 m)', options = list })
	lib.showContext('ox_inventory_store_removed')
end

return PropEditor
