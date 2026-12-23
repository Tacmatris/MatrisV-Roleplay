--[[ Fotowettbewerb: Status, Ankündigung und Abstimmung. Die Logik liegt auf dem Server. ]]

local function push(contest) PM.nui({ action = 'contest', contest = contest }) end

AddStateBagChangeHandler('photoContest', 'global', function(_, _, value) push(value or nil) end)

RegisterNetEvent('photomode:client:announce', function(text)
    if PM.active then
        PM.notify(text, 'success')
    else
        ESX.ShowAdvancedNotification(Config.ServerName, 'Fotowettbewerb', text, 'CHAR_LIFEINVADER', 1)
    end
end)

RegisterNetEvent('photomode:client:notify', function(text, kind) PM.notify(text, kind) end)

PM.actions.contest = function(a)
    if not PM.staff then return PM.notify(Config.Text.noPerm) end
    TriggerServerEvent('photomode:server:contest', a.on == true, a.tag)
end

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/photovote', 'Für ein Wettbewerbsfoto stimmen', {
        { name = 'ID', help = ('z. B. %s-042'):format(Config.Contest.IdPrefix) },
    })
    TriggerEvent('chat:addSuggestion', '/photocontest', 'Fotowettbewerb verwalten (Staff)', {
        { name = 'on | off | top', help = 'Starten, beenden oder Rangliste anzeigen' },
        { name = 'Hashtag', help = 'nur bei "on"' },
    })
end)
