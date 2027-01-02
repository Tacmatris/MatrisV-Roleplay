if not lib then return end

---Props genau hinstellen: Kartenleser, Waffenvitrine, Ware in den Faechern.
local Geometry = {}

---Setzt ein Prop mit seiner Mitte an einen Punkt.
---@param entity number
---@param point vector3
---@param rotation vector3
function Geometry.place(entity, point, rotation)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local centre = (min + max) / 2

	SetEntityRotation(entity, rotation.x, rotation.y, rotation.z, 2, false)
	SetEntityCoordsNoOffset(entity, point.x, point.y, point.z, false, false, false)

	local offset = GetOffsetFromEntityInWorldCoords(entity, centre.x, centre.y, centre.z) - point

	SetEntityCoordsNoOffset(entity, point.x - offset.x, point.y - offset.y, point.z - offset.z, false, false, false)
end

---Stellt ein Prop mit seinem tiefsten Punkt auf eine Hoehe.
---@param entity number
---@param height number
function Geometry.rest(entity, height)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local lowest

	for i = 0, 7 do
		local corner = GetOffsetFromEntityInWorldCoords(entity, i & 1 == 0 and min.x or max.x, i & 2 == 0 and min.y or max.y, i & 4 == 0 and min.z or max.z)

		if not lowest or corner.z < lowest then lowest = corner.z end
	end

	local coords = GetEntityCoords(entity)

	SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z + height - lowest, false, false, false)
end

---@param from vector3
---@param to vector3
---@param flags number 1 = Map, 16 = Props
---@param ignore number?
---@return vector3? coords, vector3? normal, number? entity
function Geometry.probe(from, to, flags, ignore)
	local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, ignore or cache.ped, 4)
	local _, hit, coords, normal, entity = GetShapeTestResult(handle)

	if hit and hit ~= 0 and type(coords) == 'vector3' then return coords, normal, entity end
end

---Hoehe der Theke an dieser Stelle.
---@param point vector3
---@param above number
---@param below number
---@param ignore number?
---@param flags number?
---@return number?
function Geometry.surfaceAt(point, above, below, ignore, flags)
	local coords = Geometry.probe(point + vec3(0.0, 0.0, above), point - vec3(0.0, 0.0, below), flags or 1 | 16, ignore)

	return coords and coords.z
end

---Waagerechte Richtung zu einem Kompasswinkel.
---@param heading number
---@return vector3 forward, vector3 right
function Geometry.axes(heading)
	local yaw = math.rad(heading)
	local sin, cos = math.sin(yaw), math.cos(yaw)

	return vec3(-sin, cos, 0.0), vec3(cos, sin, 0.0)
end

---@param direction vector3
---@return number
function Geometry.headingOf(direction)
	return math.deg(math.atan(-direction.x, direction.y))
end

---Erst um die eigene Hochachse drehen, dann zum Betrachter kippen.
---@param view number Blickrichtung des Betrachters
---@param yaw number
---@param tilt number
---@return vector3 rotation fuer SetEntityRotation mit Reihenfolge 2
function Geometry.turntable(view, yaw, tilt)
	local sinT, cosT = math.sin(math.rad(tilt)), math.cos(math.rad(tilt))
	local sinY, cosY = math.sin(math.rad(yaw)), math.cos(math.rad(yaw))
	-- Spalten von Kippen * Drehen, daraus die drei Winkel
	local pitch = math.asin(math.max(-1.0, math.min(1.0, sinT * cosY)))
	local roll = math.atan(-sinT * sinY, cosT)
	local turn = math.atan(sinY, cosT * cosY)

	return vec3(math.deg(pitch), math.deg(roll), view + math.deg(turn))
end

---Dreht einen Punkt wie SetEntityRotation mit Reihenfolge 2.
---@param point vector3
---@param rotation vector3
---@return vector3
function Geometry.rotate(point, rotation)
	local sx, cx = math.sin(math.rad(rotation.x)), math.cos(math.rad(rotation.x))
	local sy, cy = math.sin(math.rad(rotation.y)), math.cos(math.rad(rotation.y))
	local sz, cz = math.sin(math.rad(rotation.z)), math.cos(math.rad(rotation.z))
	local x, y, z = point.x * cy + point.z * sy, point.y, -point.x * sy + point.z * cy

	y, z = y * cx - z * sx, y * sx + z * cx

	return vec3(x * cz - y * sz, x * sz + y * cz, z)
end

---Die drei Achsen eines gedrehten Props. Damit laesst es sich frei in jede Richtung weiterdrehen.
---@param rotation vector3
---@return vector3[] basis
function Geometry.basis(rotation)
	return { Geometry.rotate(vec3(1.0, 0.0, 0.0), rotation), Geometry.rotate(vec3(0.0, 1.0, 0.0), rotation), Geometry.rotate(vec3(0.0, 0.0, 1.0), rotation) }
end

---@param basis vector3[]
---@param axis vector3 Laenge 1
---@param angle number Grad
---@return vector3[] basis
function Geometry.spin(basis, axis, angle)
	local sin, cos = math.sin(math.rad(angle)), math.cos(math.rad(angle))
	local turned = {}

	for i = 1, 3 do
		local v = basis[i]
		local along = axis.x * v.x + axis.y * v.y + axis.z * v.z
		local cross = vec3(axis.y * v.z - axis.z * v.y, axis.z * v.x - axis.x * v.z, axis.x * v.y - axis.y * v.x)
		local turn = v * cos + cross * sin + axis * (along * (1 - cos))

		-- Sonst waechst oder schrumpft die Achse nach vielen kleinen Drehungen
		turned[i] = turn / #turn
	end

	return turned
end

---@param basis vector3[]
---@return vector3 rotation fuer SetEntityRotation mit Reihenfolge 2
function Geometry.euler(basis)
	local x, y, z = basis[1], basis[2], basis[3]
	local pitch = math.deg(math.asin(math.max(-1.0, math.min(1.0, y.z))))

	-- Zeigt die Y-Achse genau nach oben oder unten, sind Rollen und Drehen dasselbe
	if math.abs(y.z) > 0.99999 then return vec3(pitch, 0.0, math.deg(math.atan(x.y, x.x))) end

	return vec3(pitch, math.deg(math.atan(-x.z, z.z)), math.deg(math.atan(-y.x, y.y)))
end

return Geometry
