-- Kleine Bereiche: Unwetterwarnungen und Bestenliste
--     exports.matrisv_tablet:WeatherWarning({ title = 'Sturm', text = 'Meide die Küste.', level = 2, minutes = 30 })
local warnings = {}
Router.provide('warnings', function()
    for i = #warnings, 1, -1 do if warnings[i].till < Util.now() then table.remove(warnings, i) end end
    return warnings
end)

exports('WeatherWarning', function(w)
    if type(w) ~= 'table' or type(w.title) ~= 'string' then return false end
    table.insert(warnings, 1, { title = Lib.line(w.title, 80), text = Lib.line(w.text, 200), level = Lib.int(w.level, 1, 3) or 2, till = Util.now() + (Lib.int(w.minutes, 1, 1440) or 30) * 60000 })
    warnings[6] = nil
    for _, x in pairs(Lib.players()) do Lib.notify(x.source, { app = 'weather', icon = 'cloud-lightning', color = '#5a57b0', title = warnings[1].title, text = warnings[1].text, critical = warnings[1].level == 3 }) end
    Lib.pushAll('warnings')
    return true
end)

-- 2048: Punkte sind immer durch vier teilbar, mehr lässt sich ohne das Spiel selbst nicht prüfen
Router.provide('scores', function(owner)
    local out = {}
    for _, s in ipairs(MySQL.query.await("SELECT * FROM matrisv_tablet_scores WHERE game = '2048' ORDER BY score DESC LIMIT 10") or {}) do out[#out + 1] = { s.name, s.score, s.owner == owner } end
    return out
end)

Router.register('game:score', { ownerOnly = true }, function(ctx, p)
    local score = Lib.int(p.score, 4, 400000)
    if not score or score % 4 ~= 0 then return Util.fail('Diese Punktzahl ist nicht möglich.') end
    MySQL.query.await("INSERT INTO matrisv_tablet_scores (owner, game, name, score) VALUES (?, '2048', ?, ?) ON DUPLICATE KEY UPDATE name = VALUES(name), score = GREATEST(score, VALUES(score))", { ctx.owner, Lib.name(ctx.owner), score })
    return { data = Router.collect(ctx, { scores = true }) }
end)
