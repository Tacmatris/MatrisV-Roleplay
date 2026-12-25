if not lib then return end

local CraftingBenches = {}
local Items = require 'modules.items.client'
local createBlip = require 'modules.utils.client'.CreateBlip

---@param id number
---@param data table
local function createCraftingBench(id, data)
	CraftingBenches[id] = {}
	local recipes = data.items

	if recipes then
		data.slots = #recipes

		for i = 1, data.slots do
			local recipe = recipes[i]
			local item = Items[recipe.name]

			if item then
				recipe.weight = item.weight
				recipe.slot = i
			else
				warn(('failed to setup crafting recipe (bench: %s, slot: %s) - item "%s" does not exist'):format(id, i, recipe.name))
			end
		end

		local blip = data.blip

		if blip then
			blip.name = blip.name or ('ox_crafting_%s'):format(data.label and id or 0)
			AddTextEntry(blip.name, data.label or locale('crafting_bench'))
		end

		-- Einfache Koordinaten (points) werden zu ox_target-Zonen
		if not data.zones and data.points then
			data.zones = {}

			for i = 1, #data.points do
				data.zones[i] = { coords = data.points[i], radius = 1.5 }
			end
		end

		data.points = nil

		if data.zones then
			for i = 1, #data.zones do
				local zone = data.zones[i]
				zone.name = ("craftingbench_%s:%s"):format(id, i)
				zone.id = id
				zone.index = i
				zone.options = {
					{
						label = zone.label or locale('open_crafting_bench'),
						canInteract = data.groups and function()
							return client.hasGroup(data.groups) ~= nil
						end or nil,
						onSelect = function()
							client.openInventory('crafting', { id = id, index = i })
						end,
						distance = zone.distance or 2.0,
						icon = zone.icon or 'fas fa-wrench',
					}
				}

				if zone.radius then
					exports.ox_target:addSphereZone(zone)
				else
					exports.ox_target:addBoxZone(zone)
				end

				if blip then
					createBlip(blip, zone.coords)
				end
			end
		end

		CraftingBenches[id] = data
	end
end

for id, data in pairs(data('crafting')) do createCraftingBench(id, data) end

return CraftingBenches
