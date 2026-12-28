ESX = exports.es_extended:getSharedObject()
Police = {}

local job = ESX.PlayerData and ESX.PlayerData.job
local textUi

RegisterNetEvent('esx:playerLoaded', function(xPlayer)
    job = xPlayer.job
    TriggerEvent('ms_police:jobChanged')
end)

RegisterNetEvent('esx:setJob', function(newJob)
    job = newJob
    TriggerEvent('ms_police:jobChanged')
end)

-- Nur für die Anzeige. Entschieden wird immer auf dem Server.
function Police.isOfficer(jobs)
    if not job or (Config.RequireDuty and job.onDuty == false) then return false end
    return Util.jobAllowed(jobs or Config.Jobs, job)
end

function Police.grade()
    return job and tonumber(job.grade) or 0
end

function Police.notify(kind, text, title)
    lib.notify({ type = kind, title = title, description = text, duration = 6000 })
end

-- Hinweis unten am Bildschirm, nil blendet ihn aus
function Police.hint(text)
    if text == textUi then return end
    textUi = text
    if text then lib.showTextUI(text) else lib.hideTextUI() end
end

function Police.progress(label, duration, anim, disable)
    return lib.progressCircle({
        duration = duration,
        label = label,
        position = 'bottom',
        canCancel = true,
        anim = anim,
        disable = disable or { move = true, car = true, combat = true },
    })
end

RegisterNetEvent('ms_police:clipboard', function(text)
    lib.setClipboard(text)
    Police.notify('success', text, 'In der Zwischenablage')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and textUi then lib.hideTextUI() end
end)
