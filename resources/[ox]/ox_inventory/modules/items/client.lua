if not lib then return end

local Items = require 'modules.items.shared' --[[@as table<string, OxClientItem>]]

local function sendDisplayMetadata(data)
    SendNUIMessage({
		action = 'displayMetadata',
		data = data
	})
end

--- use array of single key value pairs to dictate order
---@param metadata string | table<string, string> | table<string, string>[]
---@param value? string
local function displayMetadata(metadata, value)
	local data = {}

	if type(metadata) == 'string' then
        if not value then return end

        data = { { metadata = metadata, value = value } }
	elseif table.type(metadata) == 'array' then
		for i = 1, #metadata do
			for k, v in pairs(metadata[i]) do
				data[i] = {
					metadata = k,
					value = v,
				}
			end
		end
	else
		for k, v in pairs(metadata) do
			data[#data + 1] = {
				metadata = k,
				value = v,
			}
		end
	end

    if client.uiLoaded then
        return sendDisplayMetadata(data)
    end

    CreateThread(function()
        repeat Wait(100) until client.uiLoaded

        sendDisplayMetadata(data)
    end)
end

exports('displayMetadata', displayMetadata)

---@param _ table?
---@param name string?
---@return table?
local function getItem(_, name)
    if not name then return Items end

	if type(name) ~= 'string' then return end

    name = name:lower()

    if name:sub(0, 7) == 'weapon_' then
        name = name:upper()
    end

    return Items[name]
end

setmetatable(Items --[[@as table]], {
	__call = getItem
})

---@cast Items +fun(itemName: string): OxClientItem
---@cast Items +fun(): table<string, OxClientItem>

local function Item(name, cb)
	local item = Items[name]
	if item then
		if not item.client?.export and not item.client?.event then
			item.effect = cb
		end
	end
end

local ox_inventory = exports[shared.resource]
-----------------------------------------------------------------------------------------------
-- RedM item effects
-- Items may define `client.effects` (applied after a successful use), e.g.
--   effects = { health = 25, stamina = 20, healthcore = 30, staminacore = 30, deadeyecore = 30,
--               fortifyhealth = 60, fortifystamina = 60, fortifydeadeye = 60, drunk = 30, clean = true }
-----------------------------------------------------------------------------------------------

local CORE_HEALTH, CORE_STAMINA, CORE_DEADEYE = 0, 1, 2

local function getCore(ped, core)
	return Citizen.InvokeNative(0x36731AC041289BB1, ped, core, Citizen.ResultAsInteger()) -- _GET_ATTRIBUTE_CORE_VALUE
end

local function setCore(ped, core, value)
	Citizen.InvokeNative(0xC6258F41D86676E0, ped, core, math.floor(math.max(0, math.min(100, value)))) -- _SET_ATTRIBUTE_CORE_VALUE
end

local function fortify(ped, core, value)
	-- _ENABLE_ATTRIBUTE_CORE_OVERPOWER (gold core); value is the overpower amount in seconds-ish units
	Citizen.InvokeNative(0x4AF5A4C7B9157D14, ped, core, value + 0.0, true)
end

---@param effects table<string, number | boolean>
function client.applyItemEffects(effects)
	local ped = cache.ped

	for effect, value in pairs(effects) do
		if effect == 'health' then
			local maxHealth = GetEntityMaxHealth(ped, false)
			SetEntityHealth(ped, math.min(maxHealth, GetEntityHealth(ped) + math.floor(value)), 0)
		elseif effect == 'stamina' then
			Citizen.InvokeNative(0xC3D4B754C0E86B9E, ped, value + 0.0) -- _CHANGE_PED_STAMINA
		elseif effect == 'healthcore' then
			setCore(ped, CORE_HEALTH, getCore(ped, CORE_HEALTH) + value)
		elseif effect == 'staminacore' then
			setCore(ped, CORE_STAMINA, getCore(ped, CORE_STAMINA) + value)
		elseif effect == 'deadeyecore' then
			setCore(ped, CORE_DEADEYE, getCore(ped, CORE_DEADEYE) + value)
		elseif effect == 'fortifyhealth' then
			fortify(ped, CORE_HEALTH, value)
		elseif effect == 'fortifystamina' then
			fortify(ped, CORE_STAMINA, value)
		elseif effect == 'fortifydeadeye' then
			fortify(ped, CORE_DEADEYE, value)
		elseif effect == 'drunk' then
			AnimpostfxPlay('PlayerDrunk01')
			SetTimeout(math.floor(value) * 1000, function() AnimpostfxStop('PlayerDrunk01') end)
		elseif effect == 'clean' and value then
			ClearPedEnvDirt(ped)
			ClearPedDamageDecalByZone(ped, 10, 'ALL')
			ClearPedBloodDamage(ped)
		elseif effect == 'horsehealth' or effect == 'horsestamina' then
			local mount = cache.mount or GetLastMount(ped)

			if mount and mount ~= 0 and DoesEntityExist(mount) then
				if effect == 'horsehealth' then
					setCore(mount, CORE_HEALTH, getCore(mount, CORE_HEALTH) + value)
					SetEntityHealth(mount, math.min(GetEntityMaxHealth(mount, false), GetEntityHealth(mount) + math.floor(value)), 0)
				else
					setCore(mount, CORE_STAMINA, getCore(mount, CORE_STAMINA) + value)
					Citizen.InvokeNative(0xC3D4B754C0E86B9E, mount, value + 0.0) -- _CHANGE_PED_STAMINA
				end
			end
		end
	end
end

-----------------------------------------------------------------------------------------------
-- Clientside item use functions
-----------------------------------------------------------------------------------------------

-- Horse items need a horse nearby (or the player's mount)
local function nearbyHorse()
	if cache.mount then return cache.mount end

	local lastMount = GetLastMount(cache.ped)

	if lastMount and lastMount ~= 0 and DoesEntityExist(lastMount) and #(GetEntityCoords(cache.ped) - GetEntityCoords(lastMount)) < 3.0 then
		return lastMount
	end
end

for name, item in pairs(Items) do
	if item.client?.horse then
		Item(name, function(data, slot)
			if not nearbyHorse() then
				return lib.notify({ type = 'error', description = locale('horse_required') })
			end

			ox_inventory:useItem(data)
		end)
	end
end

-- Horse brush: cleans the horse
Item('kit_horse_brush', function(data, slot)
	local horse = nearbyHorse()

	if not horse then
		return lib.notify({ type = 'error', description = locale('horse_required') })
	end

	ox_inventory:useItem(data, function(result)
		if result then
			ClearPedEnvDirt(horse)
			ClearPedDamageDecalByZone(horse, 10, 'ALL')
			ClearPedBloodDamage(horse)
		end
	end)
end)

-- Campfire kit: opens the portable "campfire" crafting bench (data/crafting.lua); the kit is not used up
Item('kit_campfire', function(data, slot)
	if cache.mount or IsPedSwimming(cache.ped) then
		return lib.notify({ type = 'error', description = locale('cannot_perform') })
	end

	client.openInventory('crafting', { id = 'campfire', index = 1 })
end)

-- Pocket watch: show the in-game time
Item('kit_pocket_watch', function(data, slot)
	lib.notify({ description = locale('pocket_watch', ('%02d:%02d'):format(GetClockHours(), GetClockMinutes())) })
end)

-----------------------------------------------------------------------------------------------

exports('Items', function(item) return getItem(nil, item) end)
exports('ItemList', function(item) return getItem(nil, item) end)

return Items
