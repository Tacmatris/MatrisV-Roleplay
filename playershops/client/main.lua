local State = require 'client.state'
local Doors = require 'client.doors'
local Crates = require 'client.crates'
local Computer = require 'client.computer'
local Storage = require 'client.storage'

local shops = State.shops

---@param kind string
---@param text string
local function notify(kind, text)
	lib.notify({ id = 'playershops', type = kind, description = text })
end

---@type table<number, { key: string, zones: number[], point?: table, prop?: number }>
local built = {}

---@param id number
local function clear(id)
	local entry = built[id]

	if not entry then return end

	built[id] = nil

	for i = 1, #entry.zones do exports.ox_target:removeZone(entry.zones[i]) end

	if entry.point then entry.point:remove() end
	if entry.prop and DoesEntityExist(entry.prop) then DeleteEntity(entry.prop) end
end

---@param shop table
local function buy(shop)
	local price = ('%s $'):format(math.groupdigits(shop.price))

	if lib.alertDialog({
		header = 'Laden kaufen?', centered = true, cancel = true, labels = { confirm = 'Kaufen', cancel = 'Abbrechen' },
		content = ('**%s** kostet %s. Das Geld geht von deinem Bankkonto ab.'):format(shop.title, price),
	}) ~= 'confirm' then return end

	local success, message = lib.callback.await('playershops:buy', false, shop.id)

	notify(success and 'success' or 'error', success and 'Der Laden gehört dir. Am PC bestellst du Ware und öffnest ihn.' or message or 'Das hat nicht geklappt.')
end

---@param id number
local function build(id)
	local shop = shops[id]
	-- Nur neu aufbauen, wenn sich wirklich etwas an den Plaetzen geaendert hat
	local key = shop and json.encode({ shop.pc or false, shop.storage or false, shop.delivery or false, shop.doors }, { sort_keys = true })
	local entry = built[id]

	if entry and entry.key == key then return end

	clear(id)

	if not shop then return end

	entry = { key = key, zones = {} }
	built[id] = entry

	local function zone(point, radius, options)
		entry.zones[#entry.zones + 1] = exports.ox_target:addSphereZone({ coords = vec3(point.x, point.y, point.z), radius = radius, options = options })
	end

	local pc = shop.pc

	if pc then
		local options = {
			{
				name = ('playershops_buy_%d'):format(id), label = 'Laden kaufen', icon = 'fas fa-key', distance = 2.5,
				canInteract = function() return shops[id] and shops[id].status == 'sale' end,
				onSelect = function() buy(shops[id]) end,
			},
			{
				name = ('playershops_pc_%d'):format(id), label = 'PC benutzen', icon = 'fas fa-desktop', distance = 2.0,
				canInteract = function() return State.role(id) ~= nil and not State.carrying end,
				onSelect = function() Computer.open(id) end,
			},
		}

		if not shop.storage then
			for _, option in ipairs(Storage.options(id)) do options[#options + 1] = option end
		end

		zone(pc, 0.7, options)

		if pc.model and pc.rx then
			entry.point = lib.points.new({
				coords = vec3(pc.x, pc.y, pc.z), distance = 60.0,
				onEnter = function()
					if not IsModelInCdimage(pc.model) or not pcall(lib.requestModel, pc.model, 5000) then return end
					if built[id] ~= entry or entry.prop then return end

					entry.prop = CreateObjectNoOffset(pc.model, pc.x, pc.y, pc.z, false, true, false)
					SetModelAsNoLongerNeeded(pc.model)
					SetEntityAsMissionEntity(entry.prop, true, true)
					SetEntityRotation(entry.prop, pc.rx, pc.ry or 0.0, pc.rz or 0.0, 2, false)
					FreezeEntityPosition(entry.prop, true)
				end,
				onExit = function()
					if entry.prop and DoesEntityExist(entry.prop) then DeleteEntity(entry.prop) end

					entry.prop = nil
				end,
			})
		end
	end

	if shop.storage then zone(shop.storage, 1.0, Storage.options(id)) end

	for _, door in ipairs(shop.doors) do zone(door, 1.3, Doors.options(id)) end
end

---@param id number
---@param shop table?
local function update(id, shop)
	shops[id] = shop
	build(id)
	Doors.sync(id)
	Crates.sync(id)
end

RegisterNetEvent('playershops:shop', function(id, shop)
	if source ~= '' then update(id, shop) end
end)

RegisterNetEvent('playershops:crates', function(id, crates)
	if source == '' or not shops[id] then return end

	shops[id].crates = crates
	Crates.sync(id)
end)

RegisterNetEvent('playershops:creator', function()
	if source ~= '' then require('client.creator').open() end
end)

---Jemand moechte einem seinen Laden verkaufen.
lib.callback.register('playershops:offer', function(title, price)
	return lib.alertDialog({
		header = 'Laden übernehmen?', centered = true, cancel = true, labels = { confirm = 'Annehmen', cancel = 'Ablehnen' },
		content = ('**%s** für %s $ kaufen? Das Geld geht von deinem Bankkonto ab. Ware, Ladenkasse und Angestellte gehören dazu.'):format(title, math.groupdigits(price)),
	}) == 'confirm'
end)

CreateThread(function()
	while not NetworkIsSessionStarted() do Wait(200) end

	for _, shop in ipairs(lib.callback.await('playershops:load', false) or {}) do update(shop.id, shop) end
end)

AddEventHandler('onResourceStop', function(resource)
	if resource ~= cache.resource then return end

	for id in pairs(built) do clear(id) end

	Crates.clear()
	Doors.clear()
	Computer.close()
end)
