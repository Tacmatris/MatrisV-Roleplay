---Welches Magazin passt in welche Waffe? (data/magazines.lua)
local Magazines = {}

local cfg = lib.load('data.magazines')

Magazines.cfg = cfg

---@type table<string, string[]> Waffe -> Magazine, kleinstes zuerst
local byWeapon = {}

---@type table<string, string[]> Munition -> Magazine
local byAmmo = {}

for name, magazine in pairs(cfg.magazines) do
	for i = 1, #magazine.weapons do
		local weapon = magazine.weapons[i]
		local list = byWeapon[weapon] or {}

		list[#list + 1] = name
		byWeapon[weapon] = list
	end

	local list = byAmmo[magazine.ammo] or {}

	list[#list + 1] = name
	byAmmo[magazine.ammo] = list
end

for _, list in pairs(byWeapon) do
	table.sort(list, function(a, b)
		local sizeA, sizeB = cfg.magazines[a].size, cfg.magazines[b].size

		if sizeA ~= sizeB then return sizeA < sizeB end

		return a < b
	end)
end

---@param name string?
function Magazines.get(name)
	return name and cfg.magazines[name]
end

---@param weapon string?
---@return string[]? nil = die Waffe laedt ihr Geschoss direkt
function Magazines.forWeapon(weapon)
	return weapon and byWeapon[weapon]
end

---@param ammo string
---@return string[]?
function Magazines.forAmmo(ammo)
	return byAmmo[ammo]
end

---@param weapon string?
---@param magazine string?
---@return boolean
function Magazines.fits(weapon, magazine)
	local list = byWeapon[weapon]

	for i = 1, list and #list or 0 do
		if list[i] == magazine then return true end
	end

	return false
end

---Gleicher Fuellstand = gleiche Metadaten, deshalb stapeln sich die Magazine.
---@param name string
---@param ammo any
---@return { ammo: number, label: string }
function Magazines.metadata(name, ammo)
	local magazine = cfg.magazines[name]

	ammo = math.floor(tonumber(ammo) or 0)
	ammo = math.max(0, math.min(magazine.size, ammo))

	return { ammo = ammo, label = ('%s (%d/%d)'):format(magazine.label, ammo, magazine.size) }
end

---Das Magazin, das gerade in der Waffe steckt.
---Waffen aus der Zeit vor den Magazinen haben Munition, aber noch kein Magazin: Dort steckt das normale drin.
---@param weapon string
---@param metadata table
---@return string?
function Magazines.inserted(weapon, metadata)
	local list = byWeapon[weapon]

	if not list then return end

	if metadata.magazine and cfg.magazines[metadata.magazine] then return metadata.magazine end

	local ammo = metadata.ammo or 0

	if ammo <= 0 then return end

	for i = 1, #list do
		if cfg.magazines[list[i]].size >= ammo then return list[i] end
	end

	return list[#list]
end

return Magazines
