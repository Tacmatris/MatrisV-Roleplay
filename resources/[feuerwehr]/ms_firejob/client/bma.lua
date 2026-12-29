-- Brandmeldeanlagen: Anlage auslesen, zurückstellen, Druckknopfmelder. Bei Alarm heult im Gebäude die Sirene.
local systems = {}     -- [id] = { label, x, y, z, alarm, zone }

Stream.on('bma', {
    enter = function(id, d)
        systems[id] = d
        d.coords = vec3(d.x, d.y, d.z)
        local function option(name, label, icon, check)
            return {
                name = ('ms_firejob:bma:%s:%s'):format(name, id), label = label, icon = 'fa-solid fa-' .. icon, distance = 2.5,
                canInteract = function() return not cache.vehicle and systems[id] ~= nil and check(systems[id]) end,
                onSelect = function() FW.request('bma', name, id) end,
            }
        end
        d.zone = exports.ox_target:addSphereZone({
            coords = d.coords, radius = d.r or 0.7,
            options = {
                option('read', 'Brandmeldeanlage auslesen', 'tablet-screen-button', function() return Bridge.isFire() end),
                option('reset', 'Anlage zurückstellen', 'rotate-left', function(b) return Bridge.isFire() and b.alarm end),
                option('press', 'Druckknopfmelder drücken', 'bell', function(b) return not b.alarm end),
            },
        })
    end,
    update = function(id, d)
        if systems[id] then systems[id].alarm = d.alarm end
    end,
    leave = function(id)
        if systems[id] then exports.ox_target:removeZone(systems[id].zone) end
        systems[id] = nil
    end,
})

CreateThread(function()
    while true do
        local volume, flash = 0.0, nil
        local me = GetEntityCoords(cache.ped)
        for _, b in pairs(systems) do
            local d = #(b.coords - me)
            if b.alarm and d < Config.BMA.sirenRadius then
                volume = math.max(volume, Util.round((1.0 - d / Config.BMA.sirenRadius) * 0.6, 2))
                flash = b.coords
            end
        end
        Hud.loop('siren', volume)
        local stop = GetGameTimer() + 500
        while flash and GetGameTimer() < stop do
            if GetGameTimer() % 1000 < 120 then DrawLightWithRange(flash.x, flash.y, flash.z + 0.8, 255, 255, 255, 9.0, 6.0) end
            Wait(0)
        end
        if not flash then Wait(next(systems) and 500 or 1500) end
    end
end)
