-- Verbindung zwischen Lua und der Oberfläche in html/

UI = {isOpen = false}

local busy = false
local pendingPrompt = nil
local handlers = {}
local blockControlsUntil = 0

-- Schießen, Schlagen, Handy, Waffenrad, Radio und Pause sind gesperrt, solange das Menü offen ist.
-- Umsehen, Laufen und Fahren gehen weiter.
local blockedControls = {
	12, 13, 14, 15, 16, 17, 18, 24, 25, 27, 37, 68, 69, 70, 81, 82, 85, 91, 92, 99, 100, 106,
	114, 115, 140, 141, 142, 143, 172, 173, 174, 175, 176, 177, 187, 188, 189, 190, 191, 194, 199, 200,
	201, 202, 241, 242, 257, 261, 262, 263, 264, 322, 331
}

local function send(action, payload)
	payload = payload or {}
	payload.action = action
	SendNUIMessage(payload)
end

function UI.Open(menu, menuHandlers)
	handlers = menuHandlers
	UI.isOpen = true

	-- Tastatur ja, Mauszeiger nein: die Kamera bleibt frei
	SetNuiFocus(true, false)
	SetNuiFocusKeepInput(true)
	send('open', {menu = menu})

	Citizen.CreateThread(function()
		-- Kurz nachlaufen lassen, sonst öffnet das ESC zum Schließen direkt das Pausemenü.
		while UI.isOpen or GetGameTimer() < blockControlsUntil do
			for i = 1, #blockedControls do
				DisableControlAction(0, blockedControls[i], true)
			end

			Citizen.Wait(0)
		end
	end)
end

function UI.Update(menu, menuHandlers)
	if not UI.isOpen then return end

	handlers = menuHandlers
	send('update', {menu = menu})
end

function UI.Close()
	if not UI.isOpen then return end

	UI.isOpen = false
	blockControlsUntil = GetGameTimer() + 400

	SetNuiFocusKeepInput(false)
	SetNuiFocus(false, false)
	send('close')

	if pendingPrompt then
		pendingPrompt:resolve(false)
	end
end

-- Fragt eine Eingabe ab. Gibt nil zurück, wenn abgebrochen wurde.
function UI.Prompt(title, options)
	if not UI.isOpen or pendingPrompt then return nil end

	options = options or {}
	pendingPrompt = promise.new()

	SetNuiFocusKeepInput(false)
	send('prompt', {
		title = title,
		hint = _U('ui_prompt_hint'),
		numeric = options.numeric or false,
		placeholder = options.placeholder,
		maxLength = options.maxLength or 50
	})

	local value = Citizen.Await(pendingPrompt)
	pendingPrompt = nil

	if UI.isOpen then
		SetNuiFocusKeepInput(true)
	end

	if not value or value == '' then return nil end
	return value
end

function UI.PromptNumber(title, maxLength)
	local value = UI.Prompt(title, {numeric = true, maxLength = maxLength or 8})
	if value == nil then return nil end

	return tonumber(value)
end

RegisterNUICallback('close', function(data, cb)
	cb('ok')
	UI.Close()
end)

RegisterNUICallback('prompt', function(data, cb)
	cb('ok')

	if pendingPrompt then
		pendingPrompt:resolve(data.value or false)
	end
end)

RegisterNUICallback('action', function(data, cb)
	cb('ok')

	local handler = handlers[data.id]
	if busy or not UI.isOpen or not handler then return end

	busy = true

	Citizen.CreateThread(function()
		local ok, err = pcall(handler, data.value)
		busy = false

		if not ok then
			print(('[Personalmenu] Fehler bei "%s": %s'):format(tostring(data.id), tostring(err)))
		end

		RefreshPersonalMenu()
	end)
end)
