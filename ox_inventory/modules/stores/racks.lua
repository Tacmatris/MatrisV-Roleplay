if not lib then return end

---Leere Kuehlschraenke fuellen: Welches Teil steht in welchem Fach? (data/stores.lua, "racks")
---Alles wird im Koordinatensystem des Kuehlschranks gerechnet, damit es bei jedem Spieler gleich aussieht.
local Racks = {}

local Stores = require 'modules.stores.shared'
local Drops = require 'modules.drops.client'
local Geometry = require 'modules.stores.geometry'

local cfg = Stores.cfg

---@type table<number, table> Einstellungen aus dem Ladeneditor
local settings = {}
---@type table<number, table> gemessene Werte je Model
local measured = {}

---@param list table<number, table>
function Racks.configure(list)
	settings = list
	table.wipe(measured)
end

---@param model number
---@return table
local function frameOf(model)
	local min, max = GetModelDimensions(model)
	local size = max - min
	-- Vorn ist bei Ladenmoebeln die Seite -Y. Ist das Moebel viel laenger als breit, steht es quer.
	local across = size.y > size.x * 1.4

	return {
		min = min,
		centre = (min + max) / 2,
		height = size.z,
		width = across and size.y or size.x,
		depth = across and size.x or size.y,
		front = across and vec3(-1.0, 0.0, 0.0) or vec3(0.0, -1.0, 0.0),
	}
end

---@param frame table
local function turnAround(frame)
	frame.front = -frame.front
end

---Nach rechts, gesehen von jemandem, der davor steht.
local function rightOf(frame)
	return vec3(-frame.front.y, frame.front.x, 0.0)
end

---Steht der Kuehlschrank mit der Vorderseite an der Wand? Dann ist vorn hinten.
---@param entity number
---@param frame table
local function isBackwards(entity, frame)
	local function blocked(direction)
		local from = frame.centre + direction * (frame.depth / 2 + 0.03)
		local to = from + direction * 0.6

		return Geometry.probe(GetOffsetFromEntityInWorldCoords(entity, from.x, from.y, from.z), GetOffsetFromEntityInWorldCoords(entity, to.x, to.y, to.z), 1 | 16, entity) ~= nil
	end

	return blocked(frame.front) and not blocked(-frame.front)
end

---Tastet von oben nach unten ab, wo Boeden sind.
---@param entity number
---@param frame table
---@return number[]? heights ueber der Unterkante, boolean touched
local function findShelves(entity, frame)
	local right = rightOf(frame)
	local hits, touched = {}, false
	local columns = 0

	for _, along in ipairs({ -0.25, 0.0, 0.25 }) do
		for _, inset in ipairs({ 0.3, 0.55 }) do
			local base = frame.centre + right * (along * frame.width) + frame.front * (frame.depth * (0.5 - inset))
			local top = frame.height - 0.04

			columns += 1

			for _ = 1, 14 do
				local from = GetOffsetFromEntityInWorldCoords(entity, base.x, base.y, frame.min.z + top)
				local to = GetOffsetFromEntityInWorldCoords(entity, base.x, base.y, frame.min.z + 0.01)
				local coords, _, hitEntity = Geometry.probe(from, to, 1 | 16)

				if not coords then break end

				if hitEntity == entity then touched = true end

				local height = top - (from.z - coords.z)

				if hitEntity == entity and height > 0.03 and height < frame.height - 0.16 then hits[#hits + 1] = height end

				top = height - 0.03

				if top < 0.06 then break end
			end
		end
	end

	table.sort(hits)

	local heights = {}
	local i = 1

	while i <= #hits do
		local sum, count, last = 0.0, 0, hits[i]

		while i <= #hits and hits[i] - last < 0.03 do
			last = hits[i]
			sum += last
			count += 1
			i += 1
		end

		-- Mindestens die Haelfte der Stellen muss diesen Boden treffen
		if count >= columns / 2 then
			local height = sum / count

			if not heights[1] or height - heights[#heights] >= 0.12 then heights[#heights + 1] = height end
		end
	end

	return #heights >= 2 and heights or nil, touched
end

---Faecher dieses Models: eingestellt, gemessen oder geschaetzt.
---@param entity number
---@param model number
---@return table? values nil = noch nicht messbar
function Racks.measure(entity, model)
	local values = measured[model]

	if values then return values end

	local frame = frameOf(model)
	local own = settings[model]

	if own then
		local heights = {}

		if own.flip then turnAround(frame) end

		for i = 1, own.levels do heights[i] = own.bottom + (i - 1) * own.step end

		values = { frame = frame, heights = heights, front = own.front, side = own.side, flip = own.flip }
	else
		local heights, touched = findShelves(entity, frame)

		-- Die Kollision ist noch nicht geladen. Aus der Naehe klappt es, sonst wird geschaetzt.
		if not touched and #(GetEntityCoords(cache.ped) - GetEntityCoords(entity)) > 6.0 then return end

		local flip = isBackwards(entity, frame)

		if flip then
			turnAround(frame)
			heights = findShelves(entity, frame)
		end

		if not heights then
			local levels = math.max(1, math.min(6, math.floor((frame.height - 0.26) / 0.34 + 0.5)))
			local step = (frame.height - 0.26) / levels

			heights = {}

			for i = 1, levels do heights[i] = 0.14 + (i - 1) * step end
		end

		values = { frame = frame, heights = heights, front = math.min(0.1, frame.depth * 0.2), side = math.min(0.07, frame.width * 0.08), flip = flip }
	end

	measured[model] = values

	return values
end

---@class RackPlace
---@field item string
---@field model number
---@field offset vector3
---@field yaw number

---@param entity number
---@param model number
---@param rack { list: string }
---@param filter (fun(name: string): boolean)?
---@return RackPlace[]?
function Racks.places(entity, model, rack, filter)
	local values = Racks.measure(entity, model)

	if not values then return end

	local frame, heights = values.frame, values.heights
	local right = rightOf(frame)
	local yaw = math.deg(math.atan(frame.front.x, -frame.front.y))
	local sin, cos = math.sin(math.rad(yaw)), math.cos(math.rad(yaw))
	local goods = {}

	for _, name in ipairs(cfg.lists[rack.list].items) do
		local product = (not filter or filter(name)) and Stores.product(name) and Drops.getModel(name)

		if product and pcall(lib.requestModel, product, 3000) then
			local low, high = GetModelDimensions(product)

			goods[#goods + 1] = { item = name, model = product, size = high - low, centre = (low + high) / 2, low = low.z }
			SetModelAsNoLongerNeeded(product)
		end
	end

	if #goods == 0 then return end

	local sections = math.ceil(#goods / #heights)
	local usable = frame.width - values.side * 2
	local wide = usable / sections
	local maxColumns = math.max(1, math.floor(cfg.rack.maxItems / (sections * #heights * cfg.rack.depth)))
	local coords = GetEntityCoords(entity)
	-- Zwei Kuehlschraenke nebeneinander sollen nicht gleich aussehen
	local running = math.floor(math.abs(coords.x) * 2 + 0.5) + math.floor(math.abs(coords.y) * 2 + 0.5)
	local places = {}

	-- Von oben nach unten
	for level = #heights, 1, -1 do
		local height = heights[level]
		local space = (heights[level + 1] or frame.height - 0.03) - height - 0.01

		for section = 1, sections do
			local product

			for _ = 1, #goods do
				local candidate = goods[running % #goods + 1]

				running += 1

				if candidate.size.z <= space and candidate.size.x <= wide then
					product = candidate
					break
				end
			end

			if product then
				local pitch = product.size.x + 0.015
				local columns = math.max(1, math.min(maxColumns, math.floor(wide / pitch)))
				local lines = math.max(1, math.min(cfg.rack.depth, math.floor((frame.depth - values.front - 0.05) / (product.size.y + 0.015))))
				local middle = -usable / 2 + (section - 0.5) * wide
				local offset = vec3(product.centre.x * cos - product.centre.y * sin, product.centre.x * sin + product.centre.y * cos, 0.0)

				for line = 1, lines do
					for column = 1, columns do
						local point = frame.centre + right * (middle + (column - (columns + 1) / 2) * pitch)
							+ frame.front * (frame.depth / 2 - values.front - product.size.y / 2 - (line - 1) * (product.size.y + 0.015)) - offset

						places[#places + 1] = {
							item = product.item,
							model = product.model,
							offset = vec3(point.x, point.y, frame.min.z + height - product.low + 0.002),
							yaw = yaw,
						}

						if #places >= cfg.rack.maxItems then return places end
					end
				end
			end
		end
	end

	return places
end

return Racks
