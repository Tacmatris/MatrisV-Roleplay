-- Tatort reinigen: Lappen oder Bleiche benutzen. Das kann jeder, der Beamte sieht danach nichts mehr.
CreateThread(function()
    -- Nur beim ersten Start prüfen, danach stammen die Einträge von ms_police selbst
    local used = not GlobalState.ms_police_clean and ESX.GetUsableItems and ESX.GetUsableItems() or {}
    for item, cfg in pairs(Config.Clean) do
        if used[item] then
            print(('^3[ms_police] Das Item "%s" benutzt schon ein anderes Script. Es gilt, was zuletzt startet. Ändern in Config.Clean.^0'):format(item))
        end

        ESX.RegisterUsableItem(item, function(source)
            Police.action(source, { label = cfg.label, time = cfg.time, anim = 'wipe', prop = cfg.prop, finish = function()
                if cfg.consume and not exports.ox_inventory:RemoveItem(source, item, 1) then
                    return false, 'Du hast nichts mehr zum Putzen dabei.'
                end
                Traces.clean(source, cfg.radius, cfg.removes)
                if cfg.washesHands then Traces.washHands(source) end
                -- Kein Hinweis, ob überhaupt etwas da war
                return true, cfg.done
            end })
        end)
    end
    GlobalState.ms_police_clean = true
end)
