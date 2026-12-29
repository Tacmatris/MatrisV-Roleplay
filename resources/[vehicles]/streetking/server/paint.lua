-- Nur fuer Berechtigte. Freigabe in der server.cfg:  add_ace group.admin command.sklack allow
RegisterCommand('sklack', function(src, args)
    if src == 0 then return print('sklack geht nur im Spiel.') end
    TriggerClientEvent('streetking:paint', src, args[1], args[2], args[3])
end, true)
