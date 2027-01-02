---Tueren: Ist der Laden zu, sind sie abgeschlossen.
local Doors = {}

local State = require 'client.state'

---@type table<number, { hash: number, own: boolean }[]>
local registered = {}

---@param hash number
---@param locked boolean
local function setLocked(hash, locked)
	-- Erst zufallen lassen, sonst bleibt eine offene Tuer offen stehen
	if locked then DoorSystemSetOpenRatio(hash, 0.0, false, false) end

	DoorSystemSetDoorState(hash, locked and 1 or 0, false, false)
end

---@param id number
local function forget(id)
	for _, door in ipairs(registered[id] or {}) do
		setLocked(door.hash, false)

		if door.own then RemoveDoorFromSystem(door.hash) end
	end

	registered[id] = nil
end

---@param id number
function Doors.sync(id)
	local shop = State.shops[id]
	local doors = shop and shop.doors or {}
	local key = json.encode(doors, { sort_keys = true })
	local list = registered[id]

	if list and list.key ~= key then
		forget(id)
		list = nil
	end

	if not shop or not doors[1] then return end

	if not list then
		list = { key = key }
		registered[id] = list

		for i, door in ipairs(doors) do
			local known, existing = DoorSystemFindExistingDoor(door.x, door.y, door.z, door.model)

			-- Ein anderes Script kennt die Tuer schon
			if (known == true or known == 1) and existing and existing ~= 0 then
				list[i] = { hash = existing, own = false }
			else
				local hash = joaat(('playershops_%d_%d'):format(id, i))

				AddDoorToSystem(hash, door.model, door.x, door.y, door.z, false, false, false)
				list[i] = { hash = hash, own = true }
			end
		end
	end

	for _, door in ipairs(list) do setLocked(door.hash, shop.locked == true) end
end

function Doors.clear()
	for id in pairs(registered) do forget(id) end
end

---@param id number
---@param name string
---@param value boolean
---@param text string
local function change(id, name, value, text)
	local success, message = lib.callback.await(('playershops:%s'):format(name), false, id, value)

	lib.notify({ id = 'playershops', type = success and 'success' or 'error', description = success and text or message or 'Das hat nicht geklappt.' })
end

---@param id number
---@return table[]
function Doors.options(id)
	local function shop() return State.shops[id] end
	local function option(name, label, icon, allowed, action)
		return { name = ('playershops_%s_%d'):format(name, id), label = label, icon = ('fas fa-%s'):format(icon), distance = 2.0, canInteract = allowed, onSelect = action }
	end

	local function inside() return GetInteriorFromEntity(cache.ped) ~= 0 end

	return {
		option('open', 'Laden öffnen', 'door-open', function() return State.role(id) and not shop().open end, function() change(id, 'open', true, 'Der Laden ist offen.') end),
		option('close', 'Laden schließen', 'door-closed', function() return State.role(id) and shop().open end, function() change(id, 'open', false, 'Der Laden ist zu.') end),
		option('unlock', 'Tür aufschließen', 'lock-open', function() return State.role(id) and shop().locked end, function() change(id, 'lock', false, 'Aufgeschlossen. Der Laden bleibt zu.') end),
		option('lock', 'Tür abschließen', 'lock', function() return State.role(id) and not shop().open and not shop().locked end, function() change(id, 'lock', true, 'Abgeschlossen.') end),
		-- Niemand soll eingesperrt sein, wenn der Besitzer abschliesst
		option('exit', 'Von innen öffnen', 'person-walking-arrow-right', function() return shop() and shop().locked and not State.role(id) and inside() end, function()
			for _, door in ipairs(registered[id] or {}) do setLocked(door.hash, false) end

			Wait(6000)
			Doors.sync(id)
		end),
		option('closed', 'Geschlossen', 'lock', function() return shop() and shop().locked and not State.role(id) and not inside() end, function()
			lib.notify({ id = 'playershops', type = 'inform', description = 'Der Laden hat geschlossen.' })
		end),
	}
end

return Doors
