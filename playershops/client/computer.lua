---Der PC im Laden: eine eigene Oberflaeche im Browser (web/).
local Computer = {}

local State = require 'client.state'

---@type number?
local opened

local ANIM = { dict = 'anim@heists@prison_heiststation@cop_reactions', clip = 'cop_b_idle' }

-- Das darf die Oberflaeche aufrufen. Ob es erlaubt ist, prueft der Server.
local CALLS = { pc = true, order = true, price = true, sellable = true, forget = true, money = true, open = true, rename = true, nearby = true, hire = true, fire = true, sell = true, transfer = true }

---@param id number
function Computer.open(id)
	if opened then return end

	local data, message = lib.callback.await('playershops:pc', false, id)

	if not data then return lib.notify({ id = 'playershops', type = 'error', description = message or 'Der PC startet nicht.' }) end

	opened = id

	local pc = State.shops[id].pc

	TaskTurnPedToFaceCoord(cache.ped, pc.x, pc.y, pc.z, 600)

	if pcall(lib.requestAnimDict, ANIM.dict) then
		TaskPlayAnim(cache.ped, ANIM.dict, ANIM.clip, 4.0, -4.0, -1, 49, 0.0, false, false, false)
		RemoveAnimDict(ANIM.dict)
	end

	SetNuiFocus(true, true)
	SendNUIMessage({ action = 'open', data = data, images = GetConvar('inventory:imagepath', 'nui://ox_inventory/web/images') })

	CreateThread(function()
		while opened do
			Wait(500)

			-- Tot, weggezogen oder gefeuert
			if opened and (IsEntityDead(cache.ped) or not State.role(opened) or #(GetEntityCoords(cache.ped) - vec3(pc.x, pc.y, pc.z)) > 4.5) then Computer.close() end
		end
	end)
end

function Computer.close()
	if not opened then return end

	opened = nil
	SetNuiFocus(false, false)
	SendNUIMessage({ action = 'close' })
	StopAnimTask(cache.ped, ANIM.dict, ANIM.clip, 2.0)
end

RegisterNUICallback('close', function(_, cb)
	Computer.close()
	cb(1)
end)

RegisterNUICallback('arrange', function(_, cb)
	local id = opened

	Computer.close()
	cb(1)

	if id then require('client.storage').arrange(id) end
end)

RegisterNUICallback('call', function(data, cb)
	if not opened or type(data) ~= 'table' or not CALLS[data.name] then return cb({ ok = false }) end

	local args = type(data.args) == 'table' and data.args or {}
	local result, message = lib.callback.await(('playershops:%s'):format(data.name), false, opened, table.unpack(args, 1, 4))

	cb({ ok = result and true or false, data = type(result) == 'table' and result or nil, message = message })

	if result and data.name == 'sell' then Computer.close() end
end)

RegisterNetEvent('playershops:refresh', function(id)
	if source ~= '' and opened == id then SendNUIMessage({ action = 'refresh' }) end
end)

return Computer
