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

function Police.progress(label, duration, anim, disable, prop)
    return lib.progressCircle({
        duration = duration,
        label = label,
        position = 'bottom',
        canCancel = true,
        anim = anim,
        disable = disable or { move = true, car = true, combat = true },
        prop = prop,
    })
end

-- Modell laden, ohne dass ein Fehler das ganze Script anhält. nil, wenn es das Modell nicht gibt.
-- name darf eine Liste sein: Es zählt das erste Modell, das es auf dem Server gibt.
local missing = {}
function Police.model(name)
    if type(name) == 'table' then
        local list = name
        name = list[#list]
        for _, entry in ipairs(list) do
            if IsModelInCdimage(joaat(entry)) then name = entry break end
        end
    end
    local ok, model = pcall(lib.requestModel, name, 10000)
    if ok then return model end
    if not missing[name] then print(('[ms_police] Modell %s konnte nicht geladen werden.'):format(name)) end
    missing[name] = true
end

function Police.result(title, lines)
    lib.alertDialog({
        header = title,
        content = table.concat(lines, '  \n'),
        centered = true,
        size = 'md',
        labels = { confirm = 'Schließen' },
    })
end

-- ---------------------------------------------------------------------------
-- Handlungen, die der Server startet (Police.action in server/main.lua)
-- ---------------------------------------------------------------------------
local ANIMS = {
    hand = { dict = 'mp_common', clip = 'givetake1_a', flag = 49 },
    putdown = { dict = 'pickup_object', clip = 'putdown_low', flag = 1 },
    wipe = { dict = 'amb@world_human_bum_wash@male@low@idle_a', clip = 'idle_a', flag = 1 },
    whistle = { dict = 'rcmnigel1c', clip = 'hailing_whistle_waive_a', flag = 48 },
    kneel = { dict = 'amb@medic@standing@kneel@base', clip = 'base', flag = 1 },
    call = { dict = 'cellphone@', clip = 'cellphone_call_listen_base', flag = 49 },
    ram = { dict = 'melee@large_wpn@streamed_core', clip = 'ground_attack_on_spot', flag = 1 },
}
local PROPS = { -- 57005 = rechte Hand, 28422 = Griff der rechten Hand
    phone = { model = 'prop_npc_phone_02', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
    rag = { model = 'prop_rag_01', bone = 57005, pos = vec3(0.12, 0.03, -0.03), rot = vec3(0.0, 0.0, 0.0) },
    bleach = { model = 'prop_detergent_01a', bone = 57005, pos = vec3(0.12, 0.03, -0.03), rot = vec3(-90.0, 0.0, 0.0) },
    ram = { model = 'prop_tool_mallet', bone = 57005, pos = vec3(0.12, 0.02, -0.02), rot = vec3(-90.0, 0.0, 0.0) },
}

RegisterNetEvent('ms_police:action', function(id, label, time, anim, prop)
    if lib.progressActive() or IsEntityDead(cache.ped) or IsPedSwimming(cache.ped) then
        return TriggerServerEvent('ms_police:action:cancel', id)
    end
    exports.ox_inventory:closeInventory() -- nicht jedes Item schließt das Inventar selbst

    -- Im Auto nur der Fortschritt, die Bewegungen passen dort nicht
    local onFoot = not cache.vehicle
    if anim == 'whistle' then PlaySoundFromEntity(-1, 'Franklin_Whistle_For_Chop', cache.ped, 'SPEECH_RELATED_SOUNDS', false, 0) end
    if not Police.progress(label, time, onFoot and ANIMS[anim] or nil, nil, onFoot and PROPS[prop] or nil) then
        return TriggerServerEvent('ms_police:action:cancel', id)
    end
    local ok, message, title = lib.callback.await('ms_police:action:finish', false, id)
    if type(message) == 'table' then
        Police.result(title, message)
    elseif message then
        Police.notify(ok and 'success' or 'error', message, title)
    end
end)

RegisterNetEvent('ms_police:clipboard', function(text)
    lib.setClipboard(text)
    Police.notify('success', text, 'In der Zwischenablage')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and textUi then lib.hideTextUI() end
end)
