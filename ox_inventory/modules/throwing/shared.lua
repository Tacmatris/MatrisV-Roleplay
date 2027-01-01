---Wie weit, wie schnell, was geht kaputt? (data/throwing.lua)
---Reine Logik fuer Client und Server, damit der Server jeden Wurf nachrechnen kann.
local Throwing = {}

local cfg = lib.load('data.throwing')
local DropRules = require 'modules.drops.shared'

Throwing.cfg = cfg

local GRAVITY = 9.81
local STEP = 1 / 60

local heavy = {}

for i = 1, #cfg.heavy do heavy[cfg.heavy[i]] = true end

---@param name string
---@return string class Physik-Klasse aus data/itemphysics.lua
function Throwing.class(name)
	return DropRules.materialNames[name] or (DropRules.isWeapon(name) and 'heavy' or 'small')
end

---@param name string
---@return number drag Luftwiderstand im Flug
function Throwing.drag(name)
	local class = cfg.classes[Throwing.class(name)]

	return class and class.drag or cfg.classes.default.drag
end

---@param name string
---@param grams number Gewicht von allem, was in einem Wurf fliegt
---@return number metres 0 = zu schwer
function Throwing.range(name, grams)
	if heavy[name] then return 0 end

	local range = cfg.items[name]

	if not range then
		local list = cfg.range

		range = list[#list][2]

		for i = 2, #list do
			if grams <= list[i][1] then
				local from, to = list[i - 1], list[i]

				range = from[2] + (to[2] - from[2]) * (math.max(grams, from[1]) - from[1]) / (to[1] - from[1])
				break
			end
		end

		local class = cfg.classes[Throwing.class(name)]

		if class and class.range then range = math.min(range, class.range) end
	end

	if DropRules.isWeapon(name) then range = math.min(range, cfg.weaponRange) end

	return range < 1 and 0 or range
end

---Wie weit kommt das Item bei diesem Winkel?
---@param speed number
---@param angle number Bogenmass
---@param drag number
---@param fall number so viele Meter liegt das Ziel unter der Hand (negativ = darueber)
---@return number distance
local function travel(speed, angle, drag, fall)
	local vx, vz = math.cos(angle) * speed, math.sin(angle) * speed
	local x, z = 0.0, 0.0

	for _ = 1, 900 do
		vz = vz - GRAVITY * STEP

		local slow = 1 / (1 + drag * math.sqrt(vx * vx + vz * vz) * STEP)

		vx, vz = vx * slow, vz * slow

		local nx, nz = x + vx * STEP, z + vz * STEP

		if vz < 0 and nz <= -fall then
			local part = (z + fall) / math.max(z - nz, 1e-6)

			return x + (nx - x) * math.max(0, math.min(1, part))
		end

		x, z = nx, nz
	end

	return x
end

---Der Winkel: locker = hoher Bogen, fest = flach und schnell.
---@param hardness number 0 bis 1
local function throwAngle(hardness)
	return math.rad(52 - 40 * math.max(0, math.min(1, hardness)))
end

---Abwurf berechnen. Reicht die Kraft bei diesem Winkel nicht, wird hoeher geworfen.
---@param distance number
---@param hardness number
---@param drag number
---@param fall number
---@return number speed, number angle, number reached
function Throwing.solve(distance, hardness, drag, fall)
	local angle = throwAngle(hardness)
	local best = math.rad(41)
	local limit = cfg.maxSpeed

	-- Zu flach fuer diese Weite: in Schritten steiler, bis es reicht
	while angle < best and travel(limit, angle, drag, fall) < distance do
		angle = math.min(best, angle + math.rad(1.5))
	end

	if angle > best and travel(limit, angle, drag, fall) < distance then angle = best end

	local low, high = 0.5, limit

	for _ = 1, 18 do
		local middle = (low + high) / 2

		if travel(middle, angle, drag, fall) < distance then low = middle else high = middle end
	end

	return high, angle, travel(high, angle, drag, fall)
end

---Flugbahn fuer die Vorschau.
---@param speed number
---@param angle number
---@param drag number
---@param fall number
---@return number[][] points { Weite, Hoehe }
function Throwing.path(speed, angle, drag, fall)
	local vx, vz = math.cos(angle) * speed, math.sin(angle) * speed
	local x, z = 0.0, 0.0
	local points = {}

	for i = 1, 900 do
		vz = vz - GRAVITY * STEP

		local slow = 1 / (1 + drag * math.sqrt(vx * vx + vz * vz) * STEP)

		vx, vz = vx * slow, vz * slow
		x, z = x + vx * STEP, z + vz * STEP

		local landed = vz < 0 and z <= -fall

		if landed or i % 4 == 0 then points[#points + 1] = { x, math.max(z, -fall) } end
		if landed then break end
	end

	return points
end

---Schneller kann dieses Item nicht geworfen werden (fuer die Pruefung auf dem Server).
---@param name string
---@param grams number
---@return number
function Throwing.maxSpeed(name, grams)
	local range = Throwing.range(name, grams)

	if range <= 0 then return 2.0 end

	local speed = Throwing.solve(range, 1, Throwing.drag(name), 0)

	return math.min(cfg.maxSpeed, speed + 1.0)
end

---@param name string
---@return { speed: number, mode: string, shards?: boolean }?
function Throwing.breaking(name)
	local entry = cfg.breaking.items[name]

	if entry ~= nil then return entry or nil end

	return cfg.breaking.classes[Throwing.class(name)]
end

return Throwing
