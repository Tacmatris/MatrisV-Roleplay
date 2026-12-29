-- Nur fuer Berechtigte. Freigabe in der server.cfg:  add_ace group.admin command.s51lack allow
RegisterCommand('s51lack', function(src, args)
    if src == 0 then return print('s51lack geht nur im Spiel.') end
    TriggerClientEvent('simsons51:paint', src, args[1], args[2], args[3])
end, true)
