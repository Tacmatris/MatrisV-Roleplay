--[[ Alle Anfragen der Oberfläche laufen durch einen ESX-Server-Callback.

     Router.register('modul:aktion', { ownerOnly = true }, function(ctx, payload) return { ... } end)
         ctx.source   Spieler, der das Tablet in der Hand hat
         ctx.xPlayer  sein ESX-Objekt
         ctx.owner    Identifier, dem das Tablet gehört (kann jemand anderes sein)
         Optionen: ownerOnly = nur der Besitzer, locked = auch im Sperrbildschirm erlaubt,
                   limit = eigene Obergrenze je zehn Sekunden statt der gemeinsamen
         Rückgabe nil gilt als Erfolg, Fehler mit Util.fail('Text für den Spieler')

     Router.provide('bereich', function(owner, ctx) return daten end)
         Liefert T.data.<bereich> beim Entsperren. nil heißt: Dieser Spieler sieht den Bereich nicht. ]]
Router = { actions = {}, providers = {} }

function Router.register(name, opts, handler)
    Router.actions[name] = { opts = opts, run = handler }
end

function Router.provide(key, fn) Router.providers[key] = fn end

-- keys = nil liefert alle Bereiche. Ein verborgener Bereich kommt als false an, damit alte Daten verschwinden.
function Router.collect(ctx, keys)
    local data = {}
    for key, fn in pairs(Router.providers) do
        if not keys or keys[key] then
            local ok, r = pcall(fn, ctx.owner, ctx)
            if ok then if r == nil then r = false end data[key] = r else print(('^1[matrisv_tablet] Daten "%s": %s^0'):format(key, r)) end
        end
    end
    return data
end

function Router.handle(source, name, payload)
    local action = type(name) == 'string' and Router.actions[name]
    local own = action and action.opts.limit
    if Util.limited(source, own and name or 'request', own or 60, 10) then return Util.fail('Das ging zu schnell. Warte kurz und versuch es noch einmal.') end
    local ses, xPlayer = Device.sessions[source], ESX.GetPlayerFromId(source)
    if not ses or not xPlayer then return Util.fail('Das Tablet ist nicht geöffnet.') end
    if not action then return { ok = false, code = 'not_connected' } end
    if not action.opts.locked and not ses.unlocked then return Util.fail('Das Tablet ist gesperrt.') end
    if action.opts.ownerOnly and ses.owner ~= xPlayer.identifier then return Util.fail('Das kann nur der Besitzer des Tablets.') end

    local ctx = { source = source, xPlayer = xPlayer, owner = ses.owner, session = ses }
    local ok, r = pcall(action.run, ctx, type(payload) == 'table' and payload or {})
    if not ok then
        print(('^1[matrisv_tablet] Aktion "%s": %s^0'):format(name, r))
        return Util.fail('Da ist etwas schiefgelaufen. Versuch es gleich noch einmal.')
    end
    r = r or {}
    if r.ok == nil then r.ok = true end
    return r
end
