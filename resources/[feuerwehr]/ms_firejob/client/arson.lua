-- Brandorte: Wer ermitteln darf, sieht die Stelle und kann sie mit dem Forensik-Koffer untersuchen
local scenes = {}      -- [id] = { zone, coords, solved }

Stream.on('scene', {
    enter = function(id, d)
        local coords = vec3(d.x, d.y, d.z)
        scenes[id] = { coords = coords, solved = d.solved }
        scenes[id].zone = exports.ox_target:addSphereZone({
            coords = coords + vec3(0.0, 0.0, 0.3), radius = 1.6,
            options = {
                {
                    name = 'ms_firejob:scene:' .. id, label = 'Brandort untersuchen', icon = 'fa-solid fa-magnifying-glass', distance = 3.0, items = Config.Items.forensics,
                    canInteract = function() return Bridge.isForensic() and not cache.vehicle end,
                    onSelect = function()
                        local street = GetStreetNameFromHashKey((GetStreetNameAtCoord(coords.x, coords.y, coords.z)))
                        FW.request('arson', 'investigate', id, street)
                    end,
                },
            },
        })
    end,
    update = function(id, d)
        if scenes[id] then scenes[id].solved = d.solved end
    end,
    leave = function(id)
        if scenes[id] then exports.ox_target:removeZone(scenes[id].zone) end
        scenes[id] = nil
    end,
})

CreateThread(function()
    while true do
        local show = next(scenes) ~= nil and Bridge.isForensic() and Inv.has(Config.Items.forensics)
        local stop = GetGameTimer() + 1500
        while show and GetGameTimer() < stop do
            for _, s in pairs(scenes) do
                DrawMarker(2, s.coords.x, s.coords.y, s.coords.z + 1.3, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.25, 0.25, 0.25, s.solved and 90 or 250, s.solved and 200 or 160, 60, 180,
                    true, true, 2, false, nil, nil, false)
            end
            Wait(0)
        end
        if not show then Wait(1500) end
    end
end)
