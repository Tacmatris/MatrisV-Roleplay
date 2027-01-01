---Kleine Starrkoerper-Physik fuer Props auf dem Boden: fallen, abprallen, kippen, rollen, rutschen, liegen bleiben.
---Rechnet nur mit Zahlen und kennt keine Natives. Die Welt kommt ueber die Funktion "probe" (Raycast) herein.
---Dadurch verhalten sich alle Props gleich, egal ob GTA fuer das Model eine Kollision hat oder nicht.
local Physics = {}

local sqrt, abs, min, max = math.sqrt, math.abs, math.min, math.max
local sin, cos, rad, deg = math.sin, math.cos, math.rad, math.deg

local GRAVITY = 9.81
local STEP = 1 / 120          -- feste Schrittweite, damit das Ergebnis nicht von den FPS abhaengt
local SLOP = 0.002            -- so tief (Meter) darf ein Prop im Boden stecken, bevor es herausgeschoben wird

---@class DropBody
---@field x number Mitte des Props in der Welt
---@field y number
---@field z number
---@field resting boolean

-- ---------------------------------------------------------------------------
-- Drehungen
-- ---------------------------------------------------------------------------
---GTA-Rotation (Reihenfolge 2, Grad) in ein Quaternion. GTA dreht erst um Y, dann um X, dann um Z.
---@return number w, number x, number y, number z
function Physics.fromEuler(rx, ry, rz)
	local a, b, c = rad(rx) / 2, rad(ry) / 2, rad(rz) / 2
	local cx, sx, cy, sy, cz, sz = cos(a), sin(a), cos(b), sin(b), cos(c), sin(c)

	return cz * cx * cy - sz * sx * sy,
		cz * sx * cy - sz * cx * sy,
		cz * cx * sy + sz * sx * cy,
		cz * sx * sy + sz * cx * cy
end

local function matrix(w, x, y, z)
	return 1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y),
		2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x),
		2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)
end

---@return number rx, number ry, number rz Grad, Reihenfolge 2
function Physics.toEuler(w, x, y, z)
	local m11, m12, m13, m21, m22, m23, m31, m32, m33 = matrix(w, x, y, z)

	if abs(m32) > 0.99999 then
		-- Nase genau nach oben/unten: Drehung um Z und Y fallen zusammen
		return m32 > 0 and 90.0 or -90.0, 0.0, deg(math.atan(m21, m11))
	end

	return deg(math.asin(m32)), deg(math.atan(-m31, m33)), deg(math.atan(-m12, m22))
end

---Kuerzeste Drehung von a nach b, t von 0 bis 1.
function Physics.slerp(aw, ax, ay, az, bw, bx, by, bz, t)
	if aw * bw + ax * bx + ay * by + az * bz < 0 then bw, bx, by, bz = -bw, -bx, -by, -bz end

	local w, x, y, z = aw + (bw - aw) * t, ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t
	local l = sqrt(w * w + x * x + y * y + z * z)

	return w / l, x / l, y / l, z / l
end

-- ---------------------------------------------------------------------------
-- Koerper
-- ---------------------------------------------------------------------------
---Welche Achse ist die Laengsachse einer Rolle? (die, deren andere beiden Seiten gleich lang sind)
local function rollAxis(hx, hy, hz)
	local best, axis = math.huge, 3

	for i, pair in ipairs({ { hy, hz }, { hx, hz }, { hx, hy } }) do
		local diff = abs(pair[1] - pair[2]) / max(pair[1], pair[2])

		if diff < best then best, axis = diff, i end
	end

	return axis, best
end

---@param size { [1]: number, [2]: number, [3]: number } halbe Kantenlaengen
---@param material table Klasse aus data/drops.lua
---@return DropBody
function Physics.new(size, material, x, y, z, rx, ry, rz, vx, vy, vz, wx, wy, wz)
	local hx, hy, hz = max(size[1], 0.003), max(size[2], 0.003), max(size[3], 0.003)
	local shape, axis = material.shape or 'box', nil

	if shape == 'roll' then
		local diff

		axis, diff = rollAxis(hx, hy, hz)

		-- Nicht rund (z.B. eine kantige Flasche oder ein Ersatz-Prop): als Kiste rechnen
		if diff > 0.2 then shape = 'box' end
	end

	local xx, yy, zz = hx * hx, hy * hy, hz * hz
	local k = shape == 'ball' and 5 or 3
	-- Sehr duenne Sachen bekommen etwas mehr Traegheit, sonst zittern sie
	local floorI = (max(hx, hy, hz) * 0.35) ^ 2 / 3
	local w0, w1, w2, w3 = Physics.fromEuler(rx or 0, ry or 0, rz or 0)

	return {
		x = x, y = y, z = z,
		qw = w0, qx = w1, qy = w2, qz = w3,
		vx = vx or 0, vy = vy or 0, vz = vz or 0,
		wx = wx or 0, wy = wy or 0, wz = wz or 0,
		h = { hx, hy, hz },
		ii = { 1 / max((yy + zz) / k, floorI), 1 / max((xx + zz) / k, floorI), 1 / max((xx + yy) / k, floorI) },
		reach = sqrt(xx + yy + zz),
		thin = min(hx, hy, hz),
		-- Hebel fuer den Rollwiderstand. Kisten duerfen nie so stark gebremst werden, dass sie schraeg stehen bleiben
		lever = max(shape == 'box' and sqrt(xx + yy + zz) or min(hx, hy, hz), 0.02),
		shape = shape,
		axis = axis,
		bounce = material.bounce or 0.2,
		friction = material.friction or 0.6,
		drag = material.drag or 0.005,
		rolling = material.rolling or 0.05,
		spinDrag = material.spinDrag or 0.4,
		time = 0, calm = 0, resting = false, impact = 0,
	}
end

---Punkte, die den Boden beruehren koennen (Welt, relativ zur Mitte).
local function contacts(b, out, nx, ny, nz, m11, m12, m13, m21, m22, m23, m31, m32, m33)
	local hx, hy, hz = b.h[1], b.h[2], b.h[3]

	if b.shape == 'ball' then
		-- Tiefster Punkt eines Ellipsoids
		local lx, ly, lz = m11 * nx + m21 * ny + m31 * nz, m12 * nx + m22 * ny + m32 * nz, m13 * nx + m23 * ny + m33 * nz
		local l = sqrt((hx * lx) ^ 2 + (hy * ly) ^ 2 + (hz * lz) ^ 2)
		local px, py, pz = -hx * hx * lx / l, -hy * hy * ly / l, -hz * hz * lz / l

		out[1], out[2], out[3] = m11 * px + m12 * py + m13 * pz, m21 * px + m22 * py + m23 * pz, m31 * px + m32 * py + m33 * pz
		return 1
	end

	if b.shape == 'roll' then
		local axis = b.axis
		local ax, ay, az, half, radius

		if axis == 1 then ax, ay, az, half, radius = m11, m21, m31, hx, (hy + hz) / 2
		elseif axis == 2 then ax, ay, az, half, radius = m12, m22, m32, hy, (hx + hz) / 2
		else ax, ay, az, half, radius = m13, m23, m33, hz, (hx + hy) / 2 end

		-- Richtung vom Mantel zum Boden, senkrecht zur Laengsachse
		local d = nx * ax + ny * ay + nz * az
		local tx, ty, tz = d * ax - nx, d * ay - ny, d * az - nz
		local l = sqrt(tx * tx + ty * ty + tz * tz)

		if l < 0.02 then
			-- Steht genau auf dem Ende: irgendeine Richtung quer zur Achse
			if abs(ax) < 0.8 then tx, ty, tz = 1 - ax * ax, -ax * ay, -ax * az else tx, ty, tz = -ay * ax, 1 - ay * ay, -ay * az end

			l = sqrt(tx * tx + ty * ty + tz * tz)
		end

		tx, ty, tz = tx / l * radius, ty / l * radius, tz / l * radius

		local sx, sy, sz = ay * tz - az * ty, az * tx - ax * tz, ax * ty - ay * tx
		local n = 0

		for e = -1, 1, 2 do
			local ex, ey, ez = ax * half * e, ay * half * e, az * half * e

			-- drei Punkte pro Ende: einer unten, zwei daneben (damit Dosen stehen bleiben koennen)
			out[n + 1], out[n + 2], out[n + 3] = ex + tx, ey + ty, ez + tz
			out[n + 4], out[n + 5], out[n + 6] = ex - tx * 0.5 + sx * 0.866, ey - ty * 0.5 + sy * 0.866, ez - tz * 0.5 + sz * 0.866
			out[n + 7], out[n + 8], out[n + 9] = ex - tx * 0.5 - sx * 0.866, ey - ty * 0.5 - sy * 0.866, ez - tz * 0.5 - sz * 0.866
			n = n + 9
		end

		return 6
	end

	local n = 0

	for i = 0, 7 do
		local px = i % 2 == 0 and -hx or hx
		local py = i % 4 < 2 and -hy or hy
		local pz = i < 4 and -hz or hz

		out[n + 1], out[n + 2], out[n + 3] = m11 * px + m12 * py + m13 * pz, m21 * px + m22 * py + m23 * pz, m31 * px + m32 * py + m33 * pz
		n = n + 3
	end

	return 8
end

---Dreht einen Punkt aus dem Model in die Welt (relativ).
function Physics.rotate(b, x, y, z)
	local m11, m12, m13, m21, m22, m23, m31, m32, m33 = matrix(b.qw, b.qx, b.qy, b.qz)

	return m11 * x + m12 * y + m13 * z, m21 * x + m22 * y + m23 * z, m31 * x + m32 * y + m33 * z
end

local points, normalSum = {}, {}

---@param b DropBody
---@param planes table[] { nx, ny, nz, abstand }
local function substep(b, planes, count, dt)
	-- Schwerkraft und Luftwiderstand
	b.vz = b.vz - GRAVITY * (1 - (b.lift or 0)) * dt

	local speed = sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)
	local slow = 1 / (1 + (b.drag * speed + (b.fluid or 0)) * dt)

	b.vx, b.vy, b.vz = b.vx * slow, b.vy * slow, b.vz * slow

	local turn = 1 / (1 + b.spinDrag * dt)

	b.wx, b.wy, b.wz = b.wx * turn, b.wy * turn, b.wz * turn

	-- Bewegen
	b.x, b.y, b.z = b.x + b.vx * dt, b.y + b.vy * dt, b.z + b.vz * dt

	local w, x, y, z, h = b.qw, b.qx, b.qy, b.qz, dt / 2
	local wx, wy, wz = b.wx, b.wy, b.wz

	w, x, y, z = w - h * (wx * x + wy * y + wz * z), x + h * (wx * w + wy * z - wz * y), y + h * (wy * w + wz * x - wx * z), z + h * (wz * w + wx * y - wy * x)

	local l = sqrt(w * w + x * x + y * y + z * z)

	w, x, y, z = w / l, x / l, y / l, z / l
	b.qw, b.qx, b.qy, b.qz = w, x, y, z
	b.contact = false

	if count == 0 then return end

	local m11, m12, m13, m21, m22, m23, m31, m32, m33 = matrix(w, x, y, z)
	-- Inverser Traegheitstensor in Weltkoordinaten
	local a, bb, c = b.ii[1], b.ii[2], b.ii[3]
	local i11 = m11 * m11 * a + m12 * m12 * bb + m13 * m13 * c
	local i12 = m11 * m21 * a + m12 * m22 * bb + m13 * m23 * c
	local i13 = m11 * m31 * a + m12 * m32 * bb + m13 * m33 * c
	local i22 = m21 * m21 * a + m22 * m22 * bb + m23 * m23 * c
	local i23 = m21 * m31 * a + m22 * m32 * bb + m23 * m33 * c
	local i33 = m31 * m31 * a + m32 * m32 * bb + m33 * m33 * c

	---Wie schwer laesst sich dieser Punkt in Richtung d bewegen?
	local function response(rx, ry, rz, dx, dy, dz)
		local cx, cy, cz = ry * dz - rz * dy, rz * dx - rx * dz, rx * dy - ry * dx
		local ex, ey, ez = i11 * cx + i12 * cy + i13 * cz, i12 * cx + i22 * cy + i23 * cz, i13 * cx + i23 * cy + i33 * cz

		return 1 + cx * ex + cy * ey + cz * ez, ex, ey, ez
	end

	for p = 1, count do
		local plane = planes[p]
		local nx, ny, nz = plane[1], plane[2], plane[3]
		local n = contacts(b, points, nx, ny, nz, m11, m12, m13, m21, m22, m23, m31, m32, m33)
		local height = b.x * nx + b.y * ny + b.z * nz - plane[4]
		local deepest = 0

		for i = 1, n do normalSum[i] = 0 end

		for round = 1, 4 do
			for i = 1, n do
				local o = i * 3 - 2
				local rx, ry, rz = points[o], points[o + 1], points[o + 2]
				local depth = -(height + rx * nx + ry * ny + rz * nz)

				if depth > 0 then
					if depth > deepest then deepest = depth end

					b.contact, b.touching = true, true

					local ux, uy, uz = b.vx + b.wy * rz - b.wz * ry, b.vy + b.wz * rx - b.wx * rz, b.vz + b.wx * ry - b.wy * rx
					local vn = ux * nx + uy * ny + uz * nz

					-- Haertester Aufprall bisher (fuer Glas und andere zerbrechliche Sachen)
					if round == 1 and -vn > b.impact then b.impact = -vn end

					local k, ex, ey, ez = response(rx, ry, rz, nx, ny, nz)
					local e = round == 1 and vn < -0.6 and b.bounce or 0
					local j = -(1 + e) * vn / k
					local sum = max(normalSum[i] + j, 0)

					j, normalSum[i] = sum - normalSum[i], sum

					b.vx, b.vy, b.vz = b.vx + nx * j, b.vy + ny * j, b.vz + nz * j
					b.wx, b.wy, b.wz = b.wx + ex * j, b.wy + ey * j, b.wz + ez * j

					-- Reibung quer dazu
					ux, uy, uz = b.vx + b.wy * rz - b.wz * ry, b.vy + b.wz * rx - b.wx * rz, b.vz + b.wx * ry - b.wy * rx
					vn = ux * nx + uy * ny + uz * nz

					local tx, ty, tz = ux - vn * nx, uy - vn * ny, uz - vn * nz
					local slip = sqrt(tx * tx + ty * ty + tz * tz)

					if slip > 1e-5 and sum > 0 then
						tx, ty, tz = tx / slip, ty / slip, tz / slip

						local kt, fx, fy, fz = response(rx, ry, rz, tx, ty, tz)
						local jt = -min(slip / kt, b.friction * max(sum, j) / (round == 1 and 1 or 2))

						b.vx, b.vy, b.vz = b.vx + tx * jt, b.vy + ty * jt, b.vz + tz * jt
						b.wx, b.wy, b.wz = b.wx + fx * jt, b.wy + fy * jt, b.wz + fz * jt
					end
				end
			end
		end

		if deepest > SLOP then
			-- Mitte schon hinter der Flaeche: sofort heraus, sonst weich
			local push = (deepest - SLOP) * (height < 0 and 1 or 0.35)

			b.x, b.y, b.z = b.x + nx * push, b.y + ny * push, b.z + nz * push
		end
	end

	if b.contact then
		-- Rollwiderstand: bremst Drehung und nach und nach auch das Rutschen, mit der Zeit immer staerker
		local tired = 1 + max(b.time - 3, 0) * 2.5
		local spin = sqrt(b.wx * b.wx + b.wy * b.wy + b.wz * b.wz)
		local brake = b.rolling * GRAVITY / b.lever * (b.shape == 'box' and min(tired, 3) or tired) * dt
		local keep = spin > brake and 1 - brake / spin or 0

		b.wx, b.wy, b.wz = b.wx * keep, b.wy * keep, b.wz * keep

		local drift = 1 / (1 + (0.6 * tired) * dt)

		b.vx, b.vy = b.vx * drift, b.vy * drift
	end
end

local planes = { {}, {}, {} }

---@return number count
local function addPlane(count, nx, ny, nz, d)
	for i = 1, count do
		local plane = planes[i]

		-- Dieselbe Flaeche nicht doppelt rechnen
		if plane[1] * nx + plane[2] * ny + plane[3] * nz > 0.995 and abs(plane[4] - d) < 0.02 then return count end
	end

	local plane = planes[count + 1]
	plane[1], plane[2], plane[3], plane[4] = nx, ny, nz, d

	return count + 1
end

---Rechnet ein Bild weiter.
---@param b DropBody
---@param dt number Sekunden
---@param probe fun(x1: number, y1: number, z1: number, x2: number, y2: number, z2: number): boolean, number, number, number, number, number, number
---@return boolean resting liegt das Prop jetzt still?
function Physics.step(b, dt, probe)
	if b.resting then return true end

	dt = min(max(dt, 0.001), 0.05)
	b.time = b.time + dt

	local count = 0
	local speed = sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)

	-- 1. In Flugrichtung: Waende, Boden bei hohem Tempo
	if speed > 0.3 then
		local dx, dy, dz = b.vx / speed, b.vy / speed, b.vz / speed
		local far = speed * dt + b.reach
		local hit, hx, hy, hz, nx, ny, nz = probe(b.x, b.y, b.z, b.x + dx * far, b.y + dy * far, b.z + dz * far)

		if hit and nx * dx + ny * dy + nz * dz < -0.01 then
			local d = nx * hx + ny * hy + nz * hz

			count = addPlane(count, nx, ny, nz, d)

			if nz < 0.5 then b.wall = { nx, ny, nz, d, b.time + 0.5 } end
		end
	end

	-- Eine getroffene Wand bleibt kurz im Gedaechtnis, sonst rollt das Prop an ihr entlang hinein
	local wall = b.wall

	if wall then
		if b.time > wall[5] and b.x * wall[1] + b.y * wall[2] + b.z * wall[3] - wall[4] > b.reach + 0.05 then
			b.wall = nil
		else
			count = addPlane(count, wall[1], wall[2], wall[3], wall[4])
		end
	end

	-- 2. Boden unter dem Prop
	do
		local x, y = b.x + b.vx * dt, b.y + b.vy * dt

		if wall then x, y = b.x, b.y end

		local hit, hx, hy, hz, nx, ny, nz = probe(x, y, b.z + min(b.reach, 0.3), x, y, b.z - b.reach - max(-b.vz, 0) * dt - 0.25)

		if hit and nz > 0.05 then
			local d = nx * hx + ny * hy + nz * hz

			b.ground = { nx, ny, nz, d }
			count = addPlane(count, nx, ny, nz, d)
		elseif b.touching and b.ground and b.x * b.ground[1] + b.y * b.ground[2] + b.z * b.ground[3] < b.ground[4] + b.thin then
			-- Steckt schon in der Kante: am letzten Boden festhalten statt durchzufallen
			count = addPlane(count, b.ground[1], b.ground[2], b.ground[3], b.ground[4])
		else
			b.ground = nil
		end
	end

	local steps = math.ceil(dt / STEP - 0.001)

	local energy = math.huge

	b.touching = false

	for _ = 1, steps do
		substep(b, planes, count, dt / steps)

		if b.contact then
			energy = min(energy, b.vx * b.vx + b.vy * b.vy + b.vz * b.vz + (b.wx * b.wx + b.wy * b.wy + b.wz * b.wz) * b.reach * b.reach)
		end
	end

	if energy < 0.012 then
		b.calm = b.calm + dt

		if b.calm > 0.3 then b.resting = true end
	else
		b.calm = max(b.calm - dt * 2, 0)
	end

	return b.resting
end

return Physics
