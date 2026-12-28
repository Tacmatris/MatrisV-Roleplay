-- Tests an der nächsten Person: Schmauchspuren und Atemalkohol
local function test(cfg, title, label, info, measure)
    ESX.RegisterUsableItem(cfg.item, function(source)
        if not Police.officer(source) then return Police.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
        local id = Police.nearest(source, cfg.distance)
        if not id then return Police.notify(source, 'error', 'Es steht niemand nah genug bei dir.') end
        Police.notify(id, 'inform', info)
        Police.action(source, { label = label, time = cfg.time, anim = 'hand', finish = function()
            local target = Police.officer(source) and ESX.GetPlayerFromId(id)
            local coords = target and Police.coords(id)
            if not coords or not Police.near(source, coords, cfg.distance + 1.0) then
                return false, 'Die Person ist nicht mehr bei dir.'
            end
            if cfg.consume and not exports.ox_inventory:RemoveItem(source, cfg.item, 1) then
                return false, 'Du hast keinen Test mehr dabei.'
            end
            local text = measure(target.identifier)
            Police.notify(id, 'inform', text, title)
            return true, { text }, title
        end })
    end)
end

test(Config.Residue, 'Schmauchspurentest', 'Hände auf Schmauch prüfen', 'Ein Beamter prüft deine Hände auf Schmauchspuren.', function(identifier)
    local seconds, lifetime = Traces.lastShot(identifier), Config.Residue.lifetime * 60
    if not seconds or seconds > lifetime then return 'Negativ: keine Schmauchspuren' end
    return seconds < lifetime / 3 and 'Positiv: deutliche Schmauchspuren' or 'Positiv: schwache Schmauchspuren'
end)

-- ---------------------------------------------------------------------------
-- Alkohol: ms_police zählt selbst mit, was getrunken wird. [Identifier] = { level = 0.0 bis 1.0, time }
-- ---------------------------------------------------------------------------
local alcohol = Config.Breathalyzer
local drunk = {}

local function level(identifier)
    local entry = drunk[identifier]
    if not entry then return 0.0 end
    return math.max(0.0, entry.level - (os.time() - entry.time) / (alcohol.soberMinutes * 60))
end

-- amount wie "drunk" in der items.lua: 1000000 = voll, negativ macht nüchtern
RegisterNetEvent('ms_police:drank', function(amount)
    local xPlayer = ESX.GetPlayerFromId(source)
    amount = tonumber(amount)
    if not xPlayer or not amount or amount ~= amount or not Police.throttle(source, 'drank', 500) then return end
    local value = math.max(0.0, math.min(1.0, level(xPlayer.identifier) + amount / 1000000))
    drunk[xPlayer.identifier] = value > 0 and { level = value, time = os.time() } or nil
end)

test(alcohol, 'Alkoholtest', 'Atemalkohol messen', 'Ein Beamter lässt dich in das Messgerät pusten.', function(identifier)
    local value = level(identifier) * alcohol.maxPromille
    if value < 0.01 then return '0,00 ‰: nüchtern' end
    local text = ('%.2f'):format(value):gsub('%.', ',')
    return ('%s ‰: %s'):format(text, value >= alcohol.limit and 'über der Grenze' or 'unter der Grenze')
end)
