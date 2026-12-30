-- Admin-Befehle, alle für group.admin
local function here(source)
    local coords = source > 0 and FW.coords(source)
    return coords and coords - vec3(0.0, 0.0, 0.95) or nil
end

lib.addCommand('feuer', {
    help = 'Brand legen oder löschen', restricted = 'group.admin',
    params = {
        { name = 'aktion', type = 'string', help = 'start, stop (nächster Brand) oder alle (alles aus)' },
        { name = 'art', type = 'string', help = 'normal, oil, chemical, electrical', optional = true },
        { name = 'groesse', type = 'number', help = 'höchstens so viele Flammen', optional = true },
    },
}, function(source, args)
    if args.aktion == 'alle' then
        Fires.stopAll()
        return FW.notify(source, 'success', 'Alle Brände sind aus.')
    end
    local coords = here(source)
    if not coords then return end
    if args.aktion == 'start' then
        local id = Fires.start({ coords = coords, type = args.art, max = args.groesse, size = args.groesse and math.ceil(args.groesse / 2), bucket = GetPlayerRoutingBucket(source), cause = { kind = 'technical' } }, source)
        FW.notify(source, id and 'success' or 'error', id and ('Brand %d gelegt.'):format(id) or 'Es brennt schon an zu vielen Stellen.')
    elseif args.aktion == 'stop' then
        local id = Fires.nearest(coords, 60.0)
        if id then Fires.stop(id, 'stopped') end
        FW.notify(source, id and 'success' or 'error', id and ('Brand %d ist aus.'):format(id) or 'Hier brennt nichts.')
    end
end)

lib.addCommand('feuereinsatz', {
    help = 'Einsatz an der eigenen Position starten', restricted = 'group.admin',
    params = { { name = 'art', type = 'string', help = table.concat(Missions.types(), ', ') .. ', zufall oder stop' } },
}, function(source, args)
    if args.art == 'stop' then
        Missions.stopAll()
        return FW.notify(source, 'success', 'Alle Einsätze beendet.')
    end
    local id
    if args.art == 'zufall' then
        id = Missions.random()
    else
        local coords = here(source)
        if not coords then return end
        id = Missions.start(args.art, { coords = coords, heading = GetEntityHeading(GetPlayerPed(source)), label = 'Übung', exact = true }, GetPlayerRoutingBucket(source))
    end
    FW.notify(source, id and 'success' or 'error', id and 'Einsatz gestartet.' or 'Das hat nicht geklappt.')
end)

lib.addCommand('fwcheck', { help = 'Prüft, ob alle Modelle und Effekte der Feuerwehr auf dem Server vorhanden sind', restricted = 'group.admin' }, function(source)
    if source > 0 then TriggerClientEvent('ms_firejob:check', source, Stations.vehicles()) end
end)
