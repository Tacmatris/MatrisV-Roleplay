if not Config.EnableArcade then return end
-- ARCADE (Client): Automaten-Props, NUI-Retro-Spiele, Highscores
local cfg = Config.Arcade
local playing

local function play(m)
    if playing then return end
    local ok, token, top = Utils.call('arcade:start', m.id)
    if not ok then return token and Utils.notify(token, 'error') end
    playing = { machine = m, token = token }
    TaskStartScenarioInPlace(cache.ped, 'PROP_HUMAN_STAND_IMPATIENT', 0, true)
    Utils.nui('arcade', { game = m.game, title = m.label, highscores = top or {} })
    Utils.focus(true, false)
end

RegisterNUICallback('arcadeEnd', function(data, cb)
    cb('ok')
    Utils.focus(false)
    ClearPedTasks(cache.ped)
    if not playing then return end
    local p = playing
    playing = nil
    local ok, top = Utils.call('arcade:finish', p.token, math.floor(tonumber(data.score) or 0))
    if ok then
        Utils.notify(_L('arcade_score', math.floor(tonumber(data.score) or 0)), 'success')
        Utils.nui('arcadeHighscores', top or {})
    end
end)

for _, m in ipairs(cfg.Machines) do
    Utils.propPoint(m.model, vector3(m.coords.x, m.coords.y, m.coords.z), m.coords.w, {
        { name = 'fz_arcade_play', label = _L('arcade_play', m.label, Shared.formatMoney(cfg.Price)), icon = 'gamepad', onSelect = function() play(m) end },
        { name = 'fz_arcade_hs', label = _L('highscores'), icon = 'trophy', onSelect = function() Utils.showHighscores('arcade:' .. m.id, m.label) end },
    }, 40.0)
end
