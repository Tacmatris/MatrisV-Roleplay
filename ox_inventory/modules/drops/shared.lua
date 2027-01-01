if not lib then return end

---Gemeinsame Regeln fuer Client und Server: Was darf auf den Boden, und mit welchem Prop?
local Shared = {}

Shared.cfg = lib.load('data.drops')

local props = lib.load('data.itemprops') or {}
local materials = lib.load('data.itemphysics') or {}

-- Waren, Geldtaschen und Magazine bringen ihr Prop selbst mit
for name, item in pairs(lib.load('data.items_extra') or {}) do
	if item.ground and not props[name] then props[name] = item.ground end
	if item.fall and not materials[name] then materials[name] = item.fall end
end

do
	local magazines = lib.load('data.magazines') or {}

	for name, magazine in pairs(magazines.magazines or {}) do
		props[name] = props[name] or magazine.prop
		materials[name] = materials[name] or 'small'
	end

	for name, ammo in pairs(magazines.ammo or {}) do
		props[name] = props[name] or ammo.prop
		materials[name] = materials[name] or 'box'
	end
end

---@type table<string, string>
Shared.materialNames = materials

---@param name string
function Shared.isWeapon(name)
	return name:sub(1, 7):upper() == 'WEAPON_'
end

---Alle eingetragenen Props eines Items (das beste zuerst).
---@param name string
---@return (string | number)[]?
function Shared.candidates(name)
	local entry = props[name]

	if not entry then return end

	return type(entry) == 'table' and entry or { entry }
end

---@param name string?
---@return boolean
function Shared.canDrop(name)
	if type(name) ~= 'string' then return false end

	return props[name] ~= nil or Shared.isWeapon(name)
end

---Hashes kommen je nach Native mit oder ohne Vorzeichen an.
---@param model string | number
---@return number
function Shared.hash(model)
	return (type(model) == 'string' and joaat(model) or model) & 0xFFFFFFFF
end

---Physik-Klasse eines Drops (aus data/drops.lua).
---@param data { item?: string, litter?: boolean }
---@return table
function Shared.material(data)
	local classes = Shared.cfg.physics
	local name = data.item

	if not name then return classes[data.litter and 'cup' or 'bag'] end

	return classes[materials[name]] or classes[Shared.isWeapon(name) and 'heavy' or 'small']
end

local litter = {}

for i = 1, #Shared.cfg.litter.models do
	litter[Shared.hash(Shared.cfg.litter.models[i])] = true
end

---@param model string | number
function Shared.isLitter(model)
	return Shared.cfg.litter.enabled and litter[Shared.hash(model)] or false
end

---@param v any
---@return vector3? nil bei allem, was kein sauberer Vektor ist
function Shared.vector(v)
	local t = type(v)

	if t ~= 'vector3' and t ~= 'table' then return end

	local x, y, z = tonumber(v.x), tonumber(v.y), tonumber(v.z)

	if not x or not y or not z then return end

	-- NaN und unendlich aussortieren
	if x ~= x or y ~= y or z ~= z or math.abs(x) > 1e5 or math.abs(y) > 1e5 or math.abs(z) > 1e5 then return end

	return vec3(x, y, z)
end

---@param v vector3
---@param max number
function Shared.clamp(v, max)
	local length = #v

	return length > max and v * (max / length) or v
end

return Shared
