--[[
---------------------------------------------------
LUXART VEHICLE CONTROL V3 (FOR FIVEM)
---------------------------------------------------
FILE: cl_controls.lua
PURPOSE: Keys of all LVC functions, every player can
		 change them in Settings > Key Bindings > FiveM.
		 Sirens 1-9 are registered in cl_lvc.lua.
---------------------------------------------------
]]
LVC_KEYS = { }

--	pad: GTA control which is used while the player is using a controller, RegisterKeyMapping only covers the keyboard.
local functions = {
	{ id = 'lights',	desc = 'LVC: Blaulicht an/aus',						key = 'Q',		pad = 85 },
	{ id = 'siren',		desc = 'LVC: Sirene an/aus',						key = 'LMENU',	pad = 19 },
	{ id = 'cycle',		desc = 'LVC: Sirene wechseln / manueller Ton',		key = 'R',		pad = 80 },
	{ id = 'horn',		desc = 'LVC: Horn',									key = 'E',		pad = 86 },
	{ id = 'aux',		desc = 'LVC: Zusatzsirene an/aus',					key = 'UP',		pad = 172 },
	{ id = 'left',		desc = 'LVC: Blinker links',						key = 'MINUS' },
	{ id = 'right',		desc = 'LVC: Blinker rechts',						key = 'EQUALS' },
	{ id = 'hazard',	desc = 'LVC: Warnblinker (halten)',					key = 'BACK' },
}
local keys = { }
local was_nui_focused = false

for _, func in ipairs(functions) do
	local state = { pad = func.pad, down = false, pressed = false, released = false, queue_pressed = false, queue_released = false }
	keys[func.id] = state

	RegisterCommand('+lvc_' .. func.id, function()
		if not state.down then
			state.down = true
			state.queue_pressed = true
		end
	end)
	RegisterCommand('-lvc_' .. func.id, function()
		if state.down then
			state.down = false
			state.queue_released = true
		end
	end)
	local default_key = default_keys ~= nil and default_keys[func.id] or func.key
	RegisterKeyMapping('+lvc_' .. func.id, func.desc, 'keyboard', default_key)
end

--[[Has to be called once per frame by the main thread, before keys are checked.]]
function LVC_KEYS:Update()
	--Releasing a key is not detected while a UI has focus, otherwise e.g. the horn would get stuck.
	local nui_focused = IsNuiFocused()
	local reset = IsPauseMenuActive() or UpdateOnscreenKeyboard() == 0 or (nui_focused and not was_nui_focused)
	was_nui_focused = nui_focused

	for _, state in pairs(keys) do
		if reset then
			state.down = false
			state.queue_pressed = false
			state.queue_released = false
		end
		state.pressed = state.queue_pressed
		state.released = state.queue_released
		state.queue_pressed = false
		state.queue_released = false
	end
end

local function UsesPad(state)
	return state.pad ~= nil and not IsUsingKeyboard(0)
end

function LVC_KEYS:IsPressed(id)
	local state = keys[id]
	return state.down or (UsesPad(state) and IsDisabledControlPressed(0, state.pad))
end

function LVC_KEYS:JustPressed(id)
	local state = keys[id]
	return state.pressed or (UsesPad(state) and IsDisabledControlJustPressed(0, state.pad))
end

function LVC_KEYS:JustReleased(id)
	local state = keys[id]
	return state.released or (UsesPad(state) and IsDisabledControlJustReleased(0, state.pad))
end
