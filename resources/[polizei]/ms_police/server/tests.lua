-- Tests an der nächsten Person: Schmauchspuren und Atemalkohol. Jeder Test landet als Protokoll bei den Beweisen.
local function test(cfg, kind, label, info, measure)
    ESX.RegisterUsableItem(cfg.item, function(source)
        if not Police.officer(source) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
        local id = Police.nearest(source, cfg.distance)
        if not id then return Police.notify(source, 'error', 'Es steht niemand nah genug bei dir.') end
        Police.notify(id, 'inform', info)
        Police.action(source, { label = label, time = cfg.time, anim = 'hand', finish = function()
            local officer, target = Police.officer(source), ESX.GetPlayerFromId(id)
            local coords = target and Police.coords(id)
            if not officer or not coords or not Police.near(source, coords, cfg.distance + 1.0) then
                return false, 'Die Person ist nicht mehr bei dir.'
            end
            local text = measure(id, target.identifier)
            if not text then return false, 'Das Gerät zeigt keinen Wert an.' end
            if cfg.consume and not exports.ox_inventory:RemoveItem(source, cfg.item, 1) then
                return false, 'Du hast keinen Test mehr dabei.'
            end
            local number = Evidence.protocol(kind, target.identifier, text, officer.getName())
            Police.notify(id, 'inform', text, Evidence.names[kind])
            return true, { text, ('Protokoll %s'):format(number) }, Evidence.names[kind]
        end })
    end)
end

test(Config.Residue, 'gsr', 'Hände auf Schmauch prüfen', 'Ein Beamter prüft deine Hände auf Schmauchspuren.', function(_, identifier)
    local seconds, lifetime = Traces.lastShot(identifier), Config.Residue.lifetime * 60
    if not seconds or seconds > lifetime then return 'Negativ: keine Schmauchspuren' end
    return seconds < lifetime / 3 and 'Positiv: deutliche Schmauchspuren' or 'Positiv: schwache Schmauchspuren'
end)

local alcohol = Config.Breathalyzer
test(alcohol, 'alcohol', 'Atemalkohol messen', 'Ein Beamter lässt dich in das Messgerät pusten.', function(id)
    local ok, share = pcall(alcohol.level, id)
    share = ok and tonumber(share)
    if not share then
        print('^3[ms_police] Kein Alkoholwert. Läuft esx_status mit dem Status "drunk"? Sonst Config.Breathalyzer.level anpassen.^0')
        return nil
    end
    local value = math.max(0, math.min(1, share)) * alcohol.maxPromille
    local text = ('%.2f'):format(value):gsub('%.', ',')
    if value < 0.01 then return '0,00 ‰: nüchtern' end
    return ('%s ‰: %s'):format(text, value >= alcohol.limit and 'über der Grenze' or 'unter der Grenze')
end)
