local uiReady = promise.new()
function sendUIMessage(message)
	Citizen.Await(uiReady)
	SendNUIMessage(message)
end

--- waits until the ui is loaded, needed if a message has to contain the newest values
function awaitUI()
	Citizen.Await(uiReady)
end

RegisterNUICallback("uiReady", function(_, cb)
	uiReady:resolve(true)

	cb('ok')
end)
