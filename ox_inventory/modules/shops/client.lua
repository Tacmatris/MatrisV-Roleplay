if not lib then return end

local shopTypes = {}
local shops = {}
local createBlip = require 'modules.utils.client'.CreateBlip
local Spots = require 'modules.spots.client'

---@param shopType string
---@param shopData OxShop
---@param creator? boolean aus dem Ingame-Creator
local function addShopType(shopType, shopData, creator)
	local shop = {
		name = shopData.name,
		groups = shopData.groups or shopData.jobs,
		blip = shopData.blip,
		label = shopData.label,
		icon = shopData.icon,
		creator = creator,
		spots = shopData.spots,
	}

	-- Muss zur Reihenfolge in modules/shops/server.lua passen (locations vor targets)
	if shop.spots then
		-- Standorte aus dem Creator, siehe modules/spots/client.lua
	elseif shopData.peds then
		shop.targets = shopData.peds
	elseif shopData.locations then
		shop.locations = shopData.locations
	elseif shopData.targets then
		shop.targets = shopData.targets
	else
		shop.model = shopData.model
	end

	shopTypes[shopType] = shop
	local blip = shop.blip

	if blip then
		blip.name = ('ox_shop_%s'):format(shopType)
		AddTextEntry(blip.name, shop.name or shopType)
	end
end

for shopType, shopData in pairs(data('shops') --[[@as table<string, OxShop>]]) do
	addShopType(shopType, shopData)
end

---@param point CPoint
local function onEnterShop(point)
	if not point.entity then
		local model = lib.requestModel(point.ped)

		if not model then return end

		local entity = CreatePed(0, model, point.coords.x, point.coords.y, point.coords.z, point.heading, false, true)

		if point.scenario then TaskStartScenarioInPlace(entity, point.scenario, 0, true) end

		SetModelAsNoLongerNeeded(model)
		FreezeEntityPosition(entity, true)
		SetEntityInvincible(entity, true)
		SetBlockingOfNonTemporaryEvents(entity, true)

		exports.ox_target:addLocalEntity(entity, {
            {
                icon = point.icon or 'fas fa-shopping-basket',
                label = point.label,
                canInteract = point.groups and function()
                    return client.hasGroup(point.groups) ~= nil
                end or nil,
                onSelect = function()
                    client.openInventory('shop', { id = point.invId, type = point.type })
                end,
                iconColor = point.iconColor,
                distance = point.shopDistance or 2.0
            }
		})

		point.entity = entity
	end
end

local Utils = require 'modules.utils.client'

local function onExitShop(point)
	local entity = point.entity

	if not entity then return end

	exports.ox_target:removeLocalEntity(entity)
	Utils.DeleteEntity(entity)

	point.entity = nil
end

local function hasShopAccess(shop)
	return not shop.groups or client.hasGroup(shop.groups)
end

local function wipeShops()
	for i = 1, #shops do
		local shop = shops[i]

		if shop.zoneId then
            exports.ox_target:removeZone(shop.zoneId, true)
            shop.zoneId = nil
		end

		if shop.remove then
			if shop.entity then onExitShop(shop) end

			shop:remove()
		end

		if shop.blip then
			RemoveBlip(shop.blip)
		end
	end

	table.wipe(shops)
end

---Stehen Theke und Verkaeufer nebeneinander, reicht ein Blip.
local function hasBlipNearby(spots, index)
	local spot = spots[index]

	for i = 1, index - 1 do
		if #(vec3(spot.x, spot.y, spot.z) - vec3(spots[i].x, spots[i].y, spots[i].z)) < 15 then return true end
	end

	return false
end

local function refreshShops()
	wipeShops()

	local id = 0

	for type, shop in pairs(shopTypes) do
		local blip = shop.blip
		local label = shop.label or locale('open_label', shop.name)

		if shop.spots then
			local access = hasShopAccess(shop) and true or false

			for i = 1, #shop.spots do
				local spot = shop.spots[i]
				id += 1

				shops[id] = Spots.create(spot, {
					name = ('%s-%s'):format(type, i),
					icon = shop.icon or 'fas fa-shopping-basket',
					label = label,
					canInteract = shop.groups and function()
						return client.hasGroup(shop.groups) ~= nil
					end or nil,
					onSelect = function()
						client.openInventory('shop', { id = i, type = type })
					end,
				}, access)

				shops[id].blip = blip and access and not hasBlipNearby(shop.spots, i) and createBlip(blip, vec3(spot.x, spot.y, spot.z)) or nil
			end
		elseif shop.model then
			if not hasShopAccess(shop) then goto skipLoop end

			exports.ox_target:removeModel(shop.model, shop.name)
			exports.ox_target:addModel(shop.model, {
                    {
                        name = shop.name,
                        icon = shop.icon or 'fas fa-shopping-basket',
                        label = label,
                        onSelect = function()
                            client.openInventory('shop', { type = type })
                        end,
                        distance = 2
                    },
			})
		elseif shop.targets then
			for i = 1, #shop.targets do
				local target = shop.targets[i]
				local shopid = ('%s-%s'):format(type, i)

				if target.ped then
					id += 1

					shops[id] = lib.points.new({
						coords = target.loc,
						heading = target.heading,
						distance = 60,
						inv = 'shop',
						invId = i,
						type = type,
						blip = blip and hasShopAccess(shop) and createBlip(blip, target.loc),
						ped = target.ped,
						scenario = target.scenario,
						label = label,
						groups = shop.groups,
						icon = shop.icon,
						iconColor = target.iconColor,
						onEnter = onEnterShop,
						onExit = onExitShop,
						shopDistance = target.distance,
					})
				else
					if not hasShopAccess(shop) then goto nextShop end

					id += 1

					shops[id] = {
						zoneId = Utils.CreateBoxZone(target, {
                                {
                                    name = shopid,
                                    icon = 'fas fa-shopping-basket',
                                    label = label,
                                    canInteract = shop.groups and function()
                                        return client.hasGroup(shop.groups) ~= nil
                                    end or nil,
                                    onSelect = function()
                                        client.openInventory('shop', { id = i, type = type })
                                    end,
                                    iconColor = target.iconColor,
                                }
                            }),
						blip = blip and createBlip(blip, target.coords or target.loc)
					}
				end

				::nextShop::
			end
		elseif shop.locations then
			if not hasShopAccess(shop) then goto skipLoop end

			for i = 1, #shop.locations do
				local coords = shop.locations[i]
				id += 1

				shops[id] = {
					zoneId = Utils.CreateSphereZone(coords, {
						name = ('%s-%s'):format(type, i),
						icon = shop.icon or 'fas fa-shopping-basket',
						label = label,
						canInteract = shop.groups and function()
							return client.hasGroup(shop.groups) ~= nil
						end or nil,
						onSelect = function()
							client.openInventory('shop', { id = i, type = type })
						end,
					}),
					blip = blip and createBlip(blip, coords)
				}
			end
		end

		::skipLoop::
	end
end

---Shops aus dem Creator austauschen, ohne Neustart.
---@param list table<string, OxShop>
local function setCreatorShops(list)
	wipeShops()

	for shopType, shop in pairs(shopTypes) do
		if shop.creator then shopTypes[shopType] = nil end
	end

	for shopType, shop in pairs(list) do
		addShopType(shopType, shop, true)
	end

	if PlayerData.loaded then refreshShops() end
end

return {
	setCreatorShops = setCreatorShops,
	refreshShops = refreshShops,
	wipeShops = wipeShops,
}
