if not lib then return end

---Was ein Spieler sichtbar in den Haenden hat (Einkaufskorb, Ware, Geldtasche).
---Steht in der Statebag "oxCarry", die Props baut jeder Client selbst (modules/carry/client.lua).
local Carry = {}

---@type table<number, table>
local states = {}

---@param source number
---@param key 'basket' | 'goods' | 'down' | 'bag' | 'open'
---@param value any nil = leer
function Carry.set(source, key, value)
	local state = states[source] or {}

	if state[key] == value and type(value) ~= 'table' then return end

	state[key] = value
	states[source] = next(state) and state or nil

	local player = Player(source)

	if player then player.state:set('oxCarry', states[source] and table.clone(state) or nil, true) end
end

---@param source number
---@param key string
function Carry.get(source, key)
	return states[source]?[key]
end

AddEventHandler('playerDropped', function()
	states[source] = nil
end)

return Carry
