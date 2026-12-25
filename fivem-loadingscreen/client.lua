-- Beendet den Loadingscreen erst, wenn der Spieler vollständig geladen ist.
-- Das eigentliche Ausblenden (inkl. Abwarten von Video + Sicherheitshinweis)
-- übernimmt script.js und meldet sich danach über "loadScreenReady" zurück.

local shutdown = false

local function closeLoadingScreen()
    if shutdown then return end
    shutdown = true
    ShutdownLoadingScreenNui()
end

RegisterNUICallback('loadScreenReady', function(_, cb)
    closeLoadingScreen()
    cb({})
end)

CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do
        Wait(100)
    end

    -- Spiel ist geladen: script.js informieren
    SendLoadingScreenMessage(json.encode({ eventName = 'shutdownLoadingScreen' }))

    -- Sicherheitsnetz: falls die Rückmeldung ausbleibt, trotzdem schließen
    -- (Video max. 25 s + Hinweis 2 s + Diashow 12 s + Überblendungen = ca. 41 s)
    SetTimeout(60000, closeLoadingScreen)
end)
