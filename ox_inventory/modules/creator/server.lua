if not lib then return end

---Ingame-Creator: Shops und Lager anlegen, aendern, loeschen. Alles gilt sofort und bleibt in der Datenbank.
---Jede Aktion wird hier auf Rechte und gueltige Werte geprueft, die Oberflaeche ist nur Eingabehilfe.
local Items = require 'modules.items.server'
local Inventory = require 'modules.inventory.server'

local COMMAND = 'invcreator'
local ADMIN_GROUPS = {}

for i, group in ipairs(lib.load('data.creator').groups) do ADMIN_GROUPS[i] = ('group.%s'):format(group) end

local TABLE = 'ox_inventory_creator'

local MAX_LOCATIONS = 100
local MAX_ITEMS = 300

local SPOT_TYPES = { point = true, ped = true, prop = true, world = true }

---@type table<number, { id: number, kind: 'shop' | 'stash', data: table }>
local entries = {}
local loaded = false

---Das Recht bekommen beim Start nur die Gruppen aus data/creator.lua.
---@param source number
---@param action? string Abgelehnte Versuche stehen in der Konsole, normal kommt niemand ohne Recht hierher
---@return boolean
local function isAllowed(source, action)
	if IsPlayerAceAllowed(source, ('command.%s'):format(COMMAND)) then return true end

	warn(('%s (ID %s) hat ohne Adminrechte den Creator angesprochen: %s'):format(GetPlayerName(source), source, action or '?'))

	return false
end

-- ---------------------------------------------------------------------------
-- Werte pruefen
-- ---------------------------------------------------------------------------
---@param value any
---@param max number
---@return string?
local function text(value, max)
	if type(value) ~= 'string' then return end

	value = value:gsub('%c', ' '):gsub('^%s+', ''):gsub('%s+$', '')

	if value == '' or #value > max then return end

	return value
end

---@param value any
---@param min number
---@param max number
---@return number?
local function integer(value, min, max)
	value = tonumber(value)

	if not value or value ~= value or value < min or value > max then return end

	return math.floor(value)
end

---@param value any
---@param min number
---@param max number
---@return number?
local function number(value, min, max)
	value = tonumber(value)

	if not value or value ~= value or value < min or value > max then return end

	return value + 0.0
end

---Jeder Standort sagt selbst, was dort steht (siehe modules/spots/client.lua).
---@param list any
---@param ped? string Aeltere Eintraege haben einen Verkaeufer fuer alle Standorte
---@param scenario? string
---@return table[]?, string?
local function checkLocations(list, ped, scenario)
	if type(list) ~= 'table' or #list == 0 then return nil, 'Es fehlt mindestens ein Standort.' end
	if #list > MAX_LOCATIONS then return nil, ('Höchstens %s Standorte pro Eintrag.'):format(MAX_LOCATIONS) end

	local result = {}

	for i = 1, #list do
		local v = list[i]
		local x, y, z = number(v.x, -10000, 10000), number(v.y, -10000, 10000), number(v.z, -500, 3000)

		if not x or not y or not z then return nil, ('Standort %s ist ungültig.'):format(i) end

		local kind = v.type or (ped and 'ped' or 'point')
		local model = kind ~= 'point' and text(v.model or ped, 80) or nil

		if not SPOT_TYPES[kind] or (kind ~= 'point' and not (model and model:match('^[%w_%-]+$'))) then
			return nil, ('Das Model von Standort %s ist ungültig.'):format(i)
		end

		result[i] = {
			type = kind,
			model = model,
			x = x, y = y, z = z,
			h = number(v.h, -360, 360) or 0.0,
			r = kind == 'world' and (number(v.r, 0.3, 3.0) or 1.5) or nil,
			scenario = kind == 'ped' and text(v.scenario or scenario, 80) or nil,
		}
	end

	return result
end

---Lieber ablehnen als einen fehlerhaften Job weglassen, sonst waere der Eintrag ploetzlich fuer alle offen.
---@param data table
---@return table<string, number>? groups, string? error
local function checkGroups(data)
	local groups = data.groups

	if groups ~= nil and type(groups) ~= 'table' then return nil, 'Die Jobs sind ungültig.' end

	local result = {}

	for name, grade in pairs(groups or {}) do
		if type(name) ~= 'string' or text(name, 50) ~= name then return nil, 'Ein Job ist ungültig.' end

		result[name] = integer(grade, 0, 1000)

		if not result[name] then return nil, ('Der Rang für den Job "%s" ist ungültig.'):format(name) end
	end

	if next(result) then return result end
	if data.restricted then return nil, 'Bitte mindestens einen Job auswählen.' end
end

---@param data table
---@return table? data, string? error
local function checkShop(data)
	local label = text(data.label, 60)

	if not label then return nil, 'Bitte einen Namen eintragen (höchstens 60 Zeichen).' end

	local locations, err = checkLocations(data.locations, text(data.ped, 60), data.scenario)

	if not locations then return nil, err end

	if type(data.items) ~= 'table' or #data.items == 0 then return nil, 'Der Shop hat noch keine Items.' end
	if #data.items > MAX_ITEMS then return nil, ('Höchstens %s Items pro Shop.'):format(MAX_ITEMS) end

	local groups, groupError = checkGroups(data)

	if groupError then return nil, groupError end

	local items = {}

	for i = 1, #data.items do
		local v = data.items[i]
		local item = type(v) == 'table' and type(v.name) == 'string' and Items(v.name)

		if not item then return nil, ('Item "%s" gibt es nicht.'):format(type(v) == 'table' and tostring(v.name) or '?') end

		local price = integer(v.price, 0, 1000000000)

		if not price then return nil, ('Der Preis von "%s" ist ungültig.'):format(item.label) end

		local currency = text(v.currency, 60)

		if currency == 'money' then currency = nil end

		if currency and not Items(currency) then return nil, ('Währung "%s" gibt es nicht.'):format(currency) end

		items[i] = {
			name = item.name,
			price = price,
			count = integer(v.count, 1, 1000000),
			currency = currency,
			license = text(v.license, 60),
			-- Ein Rang ergibt nur Sinn, wenn der Shop einem Job gehoert
			grade = groups and integer(v.grade, 1, 1000) or nil,
		}
	end

	local blip

	if type(data.blip) == 'table' and data.blip.enabled then
		blip = {
			enabled = true,
			id = integer(data.blip.id, 1, 1000) or 59,
			colour = integer(data.blip.colour, 0, 100) or 69,
			scale = number(data.blip.scale, 0.2, 2.0) or 0.6,
		}
	end

	return {
		label = label,
		locations = locations,
		items = items,
		groups = groups,
		blip = blip,
	}
end

---@param data table
---@return table? data, string? error
local function checkStash(data)
	local label = text(data.label, 60)

	if not label then return nil, 'Bitte einen Namen eintragen (höchstens 60 Zeichen).' end

	local locations, err = checkLocations(data.locations)

	if not locations then return nil, err end

	local slots = integer(data.slots, 1, 500)

	if not slots then return nil, 'Slots müssen zwischen 1 und 500 liegen.' end

	-- In Gramm, wie ueberall in ox_inventory
	local weight = integer(data.weight, 1000, 100000000)

	if not weight then return nil, 'Das Gewicht muss mindestens 1 kg betragen.' end

	local groups, groupError = checkGroups(data)

	if groupError then return nil, groupError end

	local personal = data.personal == true

	return {
		label = label,
		locations = locations,
		slots = slots,
		weight = weight,
		personal = personal,
		-- Jeder Job hat am selben Standort seinen eigenen Inhalt
		perJob = groups and not personal and data.perJob == true or false,
		groups = groups,
	}
end

-- ---------------------------------------------------------------------------
-- Anwenden
-- ---------------------------------------------------------------------------
---@param id number
local function nameOf(id)
	return ('creator_%s'):format(id)
end

---@param entry table
local function apply(entry)
	local data = entry.data
	local name = nameOf(entry.id)

	if entry.kind == 'shop' then
		local inventory = {}

		for i = 1, #data.items do inventory[i] = table.clone(data.items[i]) end

		return server.setShop(name, {
			name = data.label,
			groups = data.groups,
			inventory = inventory,
			locations = data.locations,
		})
	end

	local coords = {}

	for i = 1, #data.locations do
		local v = data.locations[i]
		coords[i] = vec3(v.x, v.y, v.z)
	end

	Inventory.SetStash(name, {
		name = name,
		label = data.label,
		owner = data.personal or nil,
		perGroup = data.perJob or nil,
		private = data.personal or nil,
		slots = data.slots,
		maxWeight = data.weight,
		groups = data.groups,
		coords = coords,
		distance = 10,
	})
end

---Nur das, was jeder Spieler wissen muss (keine Preise, keine Itemlisten).
local function publicEntries()
	local shops, stashes = {}, {}

	for id, entry in pairs(entries) do
		local data = entry.data

		if entry.kind == 'shop' then
			shops[nameOf(id)] = {
				label = data.label,
				groups = data.groups,
				blip = data.blip,
				locations = data.locations,
			}
		else
			stashes[#stashes + 1] = {
				name = nameOf(id),
				label = data.label,
				groups = data.groups,
				locations = data.locations,
			}
		end
	end

	return shops, stashes
end

---@param target number
local function sync(target)
	TriggerClientEvent('ox_inventory:creatorSync', target, publicEntries())
end

local function allEntries()
	local list = {}

	for _, entry in pairs(entries) do list[#list + 1] = entry end

	table.sort(list, function(a, b) return a.id < b.id end)

	return list
end

CreateThread(function()
	MySQL.query.await(([[
		CREATE TABLE IF NOT EXISTS `%s` (
			`id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
			`kind` VARCHAR(10) NOT NULL,
			`data` LONGTEXT NOT NULL,
			`created_by` VARCHAR(100) NULL,
			`updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
			PRIMARY KEY (`id`)
		)
	]]):format(TABLE))

	local rows = MySQL.query.await(('SELECT `id`, `kind`, `data` FROM `%s`'):format(TABLE)) or {}

	while not shared.ready do Wait(50) end

	for i = 1, #rows do
		local row = rows[i]
		local ok, decoded = pcall(json.decode, row.data)
		local data, err

		if ok and type(decoded) == 'table' then
			-- Items koennen seit dem letzten Start aus data/items.lua entfernt worden sein
			if row.kind == 'shop' and type(decoded.items) == 'table' then
				for j = #decoded.items, 1, -1 do
					if not Items(decoded.items[j].name) then
						warn(('Creator-Shop "%s": Item "%s" gibt es nicht mehr und wird uebersprungen'):format(decoded.label, decoded.items[j].name))
						table.remove(decoded.items, j)
					end
				end
			end

			data, err = (row.kind == 'shop' and checkShop or checkStash)(decoded)
		end

		if data then
			local entry = { id = row.id, kind = row.kind, data = data }

			entries[row.id] = entry
			apply(entry)
		else
			warn(('Creator-Eintrag %s wurde nicht geladen: %s'):format(row.id, err or 'Daten beschaedigt'))
		end
	end

	loaded = true
	sync(-1)
end)

RegisterNetEvent('ox_inventory:creatorRequest', function()
	if loaded then sync(source) end
end)

-- ---------------------------------------------------------------------------
-- Befehl und Oberflaeche
-- ---------------------------------------------------------------------------
lib.addCommand(COMMAND, {
	help = 'Shops und Lager erstellen und bearbeiten',
	restricted = ADMIN_GROUPS,
}, function(source)
	if source == 0 then return print('Dieser Befehl geht nur im Spiel.') end
	if not isAllowed(source, 'Befehl') then return end

	TriggerClientEvent('ox_inventory:creatorOpen', source)
end)

---@param query string
---@return table[]
local function optionalQuery(query)
	local ok, rows = pcall(MySQL.query.await, query)

	return ok and type(rows) == 'table' and rows or {}
end

---Alle Jobs mit ihren Raengen, aufsteigend sortiert.
local function jobList()
	if shared.framework ~= 'esx' then return {} end

	local jobs = optionalQuery('SELECT `name`, `label` FROM `jobs` ORDER BY `label`')
	local grades = optionalQuery('SELECT `job_name`, `grade`, `label` FROM `job_grades` ORDER BY `grade`')
	local byName = {}

	for i = 1, #jobs do
		jobs[i].grades = {}
		byName[jobs[i].name] = jobs[i].grades
	end

	for i = 1, #grades do
		local list = byName[grades[i].job_name]

		if list then list[#list + 1] = { grade = tonumber(grades[i].grade), label = grades[i].label } end
	end

	return jobs
end

lib.callback.register('ox_inventory:creatorData', function(source)
	if not isAllowed(source, 'Öffnen') or not loaded then return false end

	return {
		entries = allEntries(),
		jobs = jobList(),
		licenses = shared.framework == 'esx' and optionalQuery('SELECT `type` AS `name`, `label` FROM `licenses` ORDER BY `label`') or {},
	}
end)

---@param source number
---@param action string
local function log(source, action)
	local inventory = Inventory(source)

	if server.loglevel > 0 and inventory then
		lib.logger(inventory.owner, 'admin', ('"%s" %s'):format(inventory.label, action))
	end
end

---@param payload { id?: number, kind: string, data: table }
---@return table? entries, string? error
lib.callback.register('ox_inventory:creatorSave', function(source, payload)
	if not isAllowed(source, 'Speichern') then return false, 'Keine Berechtigung.' end
	if not loaded then return false, 'Der Creator lädt noch.' end
	if type(payload) ~= 'table' or type(payload.data) ~= 'table' then return false, 'Ungültige Daten.' end

	local kind = payload.kind

	if kind ~= 'shop' and kind ~= 'stash' then return false, 'Ungültige Daten.' end

	local ok, data, err = pcall(kind == 'shop' and checkShop or checkStash, payload.data)

	if not ok then return false, 'Ungültige Daten.' end
	if not data then return false, err end

	local id = payload.id
	local encoded = json.encode(data)

	if id then
		local entry = entries[id]

		if not entry or entry.kind ~= kind then return false, 'Diesen Eintrag gibt es nicht mehr.' end

		MySQL.update.await(('UPDATE `%s` SET `data` = ? WHERE `id` = ?'):format(TABLE), { encoded, id })

		-- Waehrend des Speicherns geloescht
		if entries[id] ~= entry then return false, 'Diesen Eintrag gibt es nicht mehr.' end

		entry.data = data
	else
		id = MySQL.insert.await(('INSERT INTO `%s` (`kind`, `data`, `created_by`) VALUES (?, ?, ?)'):format(TABLE), {
			kind, encoded, Inventory(source)?.owner
		})

		if not id then return false, 'Die Datenbank hat den Eintrag nicht gespeichert.' end

		entries[id] = { id = id, kind = kind, data = data }
	end

	apply(entries[id])
	sync(-1)
	log(source, ('saved creator %s "%s" (%s)'):format(kind, data.label, id))

	return { id = id, entries = allEntries() }
end)

lib.callback.register('ox_inventory:creatorDelete', function(source, id)
	if not isAllowed(source, 'Löschen') then return false, 'Keine Berechtigung.' end

	local entry = entries[id]

	if not entry then return false, 'Diesen Eintrag gibt es nicht mehr.' end

	MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ?'):format(TABLE), { id })

	entries[id] = nil

	if entry.kind == 'shop' then
		server.setShop(nameOf(id))
	else
		Inventory.SetStash(nameOf(id))
	end

	sync(-1)
	log(source, ('deleted creator %s "%s" (%s)'):format(entry.kind, entry.data.label, id))

	return { entries = allEntries() }
end)

---@param coords table
lib.callback.register('ox_inventory:creatorTeleport', function(source, coords)
	return isAllowed(source, 'Teleportieren') and checkLocations({ coords }) ~= nil
end)

lib.callback.register('ox_inventory:creatorAllowed', function(source)
	return isAllowed(source, 'Hinstellen')
end)
