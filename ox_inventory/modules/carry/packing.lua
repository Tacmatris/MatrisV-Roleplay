---Packt Ware in den Einkaufskorb, ohne dass etwas durch den Korb oder durch andere Ware ragt.
---Gerechnet wird mit den echten Massen der Props und dem Innenraum des Korbs (data/stores.lua, basket.models).
local Packing = {}

-- Luft zwischen zwei Teilen (Meter)
local GAP = 0.003

---Rotation fuer AttachEntityToEntity mit Reihenfolge 2, und welche Kante danach wohin zeigt.
---@type { rot: number[], axes: string[], lying?: boolean }[]
local POSES = {
	{ rot = { 0.0, 0.0, 0.0 }, axes = { 'x', 'y', 'z' } },
	{ rot = { 0.0, 0.0, 90.0 }, axes = { 'y', 'x', 'z' } },
	{ rot = { 90.0, 0.0, 0.0 }, axes = { 'x', 'z', 'y' }, lying = true },
	{ rot = { 90.0, 0.0, 90.0 }, axes = { 'z', 'x', 'y' }, lying = true },
	{ rot = { 0.0, 90.0, 0.0 }, axes = { 'z', 'y', 'x' }, lying = true },
	{ rot = { 0.0, 90.0, 90.0 }, axes = { 'y', 'z', 'x' }, lying = true },
}

---@class BasketSpace
---@field floor number Oberseite des Korbbodens
---@field rim number Oberkante
---@field top number so hoch darf Ware reichen (unter dem Henkel)
---@field lower number[] halbe Breite und Tiefe innen am Boden
---@field upper number[] halbe Breite und Tiefe innen an der Oberkante
---@field handle? number[] Henkel: ab dieser Hoehe, halbe Breite, Abstand zur Mitte

---Halbe Breite und Tiefe des Innenraums in dieser Hoehe. Koerbe werden nach oben weiter.
---@param space BasketSpace
---@param z number
local function roomAt(space, z)
	local part = math.max(0.0, math.min(1.0, (z - space.floor) / (space.rim - space.floor)))

	return space.lower[1] + (space.upper[1] - space.lower[1]) * part, space.lower[2] + (space.upper[2] - space.lower[2]) * part
end

---@param space BasketSpace
---@param placed table[]
---@param x number linke Kante
---@param y number vordere Kante
---@param w number
---@param d number
---@param h number
---@return number? z Unterkante
local function drop(space, placed, x, y, w, d, h)
	local z = space.floor

	for i = 1, #placed do
		local box = placed[i]

		if x < box.x + box.w + GAP and x + w + GAP > box.x and y < box.y + box.d + GAP and y + d + GAP > box.y then z = math.max(z, box.z + box.h + 0.001) end
	end

	if z + h > space.top or z > space.rim - 0.03 then return end

	local roomX, roomY = roomAt(space, z)

	if x < -roomX - 1e-6 or x + w > roomX + 1e-6 or y < -roomY - 1e-6 or y + d > roomY + 1e-6 then return end

	local handle = space.handle

	if handle and z + h > handle[1] and x < handle[2] and x + w > -handle[2] and (y < -handle[3] or y + d > handle[3]) then return end

	if z > space.floor then
		-- Mindestens die halbe Flaeche muss aufliegen, sonst schwebt das Teil
		local area = 0.0

		for i = 1, #placed do
			local box = placed[i]

			if math.abs(box.z + box.h + 0.001 - z) < 0.012 then
				local across = math.min(x + w, box.x + box.w) - math.max(x, box.x)
				local along = math.min(y + d, box.y + box.d) - math.max(y, box.y)

				if across > 0 and along > 0 then area += across * along end
			end
		end

		if area < w * d * 0.5 then return end
	end

	return z
end

---Gleiche Stellen nur einmal pruefen.
---@param list number[]
---@param seen table<number, boolean>
---@param value number
local function try(list, seen, value)
	local key = math.floor(value * 1000 + 0.5)

	if seen[key] then return end

	seen[key] = true
	list[#list + 1] = value
end

---@param space BasketSpace
---@param sizes { x: number, y: number, z: number }[]
---@param order number[]
---@param breathe fun()? nach jedem Teil, damit das Spiel nicht ruckelt
---@return table<number, table> boxes, number count
local function run(space, sizes, order, breathe)
	local placed, boxes = {}, {}
	local wallX, wallY = roomAt(space, space.floor)

	for _, index in ipairs(order) do
		local size = sizes[index]
		local best, bestCost

		for p = 1, #POSES do
			local pose = POSES[p]
			local w, d, h = size[pose.axes[1]], size[pose.axes[2]], size[pose.axes[3]]

			if w <= space.upper[1] * 2 and d <= space.upper[2] * 2 and space.floor + h <= space.top then
				-- Sinnvolle Stellen: an der Wand oder direkt neben einem anderen Teil
				local xs, ys, seenX, seenY = {}, {}, {}, {}

				for _, x in ipairs({ -wallX, wallX - w, -w / 2 }) do try(xs, seenX, x) end
				for _, y in ipairs({ -wallY, wallY - d, -d / 2 }) do try(ys, seenY, y) end

				for i = 1, #placed do
					local box = placed[i]

					try(xs, seenX, box.x + box.w + GAP)
					try(xs, seenX, box.x)
					try(ys, seenY, box.y + box.d + GAP)
					try(ys, seenY, box.y)
				end

				for i = 1, #xs do
					for j = 1, #ys do
						local x, y = xs[i], ys[j]
						-- Erst den Boden fuellen, aufrecht vor liegend, von hinten links nach vorn rechts
						local least = (pose.lying and 0.05 or 0.0) + (x + wallX) * 0.02 + (y + wallY) * 0.04

						if not bestCost or least < bestCost then
							local z = drop(space, placed, x, y, w, d, h)
							local cost = z and least + (z - space.floor) * 2.0 + math.max(0.0, z + h - space.rim) * 0.2

							if cost and (not bestCost or cost < bestCost) then
								best, bestCost = { x = x, y = y, z = z, w = w, d = d, h = h, rot = pose.rot }, cost
							end
						end
					end
				end
			end
		end

		if best then
			placed[#placed + 1] = best
			boxes[index] = best
		end

		if breathe then breathe() end
	end

	return boxes, #placed
end

---@param space BasketSpace
---@param sizes { x: number, y: number, z: number }[] Masse der Ware
---@param breathe fun()?
---@return table<number, { x: number, y: number, z: number, rot: number[] }> places Nummer der Ware -> Mitte und Drehung. Was nicht passt, fehlt.
function Packing.pack(space, sizes, breathe)
	local order = {}

	for i = 1, #sizes do order[i] = i end

	-- In der Reihenfolge des Einkaufs bleibt alles liegen, wo es war. Erst wenn das nicht reicht, kommt Grosses zuerst.
	local boxes, count = run(space, sizes, order, breathe)

	if count < #sizes then
		table.sort(order, function(a, b)
			local first, second = sizes[a].x * sizes[a].y * sizes[a].z, sizes[b].x * sizes[b].y * sizes[b].z

			if first == second then return a < b end

			return first > second
		end)

		local other, otherCount = run(space, sizes, order, breathe)

		if otherCount > count then boxes = other end
	end

	local places = {}

	for index, box in pairs(boxes) do places[index] = { x = box.x + box.w / 2, y = box.y + box.d / 2, z = box.z + box.h / 2, rot = box.rot, w = box.w, d = box.d, h = box.h } end

	return places
end

return Packing
