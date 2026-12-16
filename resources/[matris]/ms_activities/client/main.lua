-- Client-Kern: Initialisierung & globale NUI-Callbacks
Freizeit = { ready = false }

local function onReady()
    if Freizeit.ready then return end
    Freizeit.ready = true
    Utils.emit('server:playerReady')
    Placeables.loadAll()
    TriggerEvent(Shared.ev('client:ready'))
end

-- Framework-Login-Events
RegisterNetEvent('esx:playerLoaded', function() SetTimeout(1500, onReady) end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(1500, onReady) end)
RegisterNetEvent('ox:playerLoaded', function() SetTimeout(1500, onReady) end)

-- Ressourcen-(Neu)start, während Spieler bereits verbunden ist
CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do Wait(500) end
    Wait(3000)
    onReady()
end)

-- Hilfsereignisse
Utils.on('client:disarm', function() CBridge.disarm() end)

Utils.on('client:copyCoords', function()
    local c, h = GetEntityCoords(cache.ped), GetEntityHeading(cache.ped)
    local str = ('vector4(%.2f, %.2f, %.2f, %.1f)'):format(c.x, c.y, c.z, h)
    lib.setClipboard(str)
    Utils.notify(_L('coords_copied', str), 'success')
end)

-- NUI schließt sich selbst (ESC)
RegisterNUICallback('close', function(_, cb)
    Utils.focus(false)
    TriggerEvent(Shared.ev('client:nuiClosed'))
    cb('ok')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    Utils.focus(false)
    lib.hideTextUI()
    LocalPlayer.state:set('invBusy', false, false)
end)
