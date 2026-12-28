-- Tatort reinigen: Putzlappen oder Bleiche benutzen. Das kann jeder, der Beamte sieht danach nichts mehr.
for item, cfg in pairs(Config.Clean) do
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
