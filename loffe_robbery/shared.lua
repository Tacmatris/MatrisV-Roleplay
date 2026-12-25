-- Unterstützt neues ESX (Export) und altes ESX (Event)
function GetESX()
    local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
    if ok and obj then return obj end

    obj = nil
    TriggerEvent('esx:getSharedObject', function(shared) obj = shared end)
    return obj
end

function T(key, ...)
    local text = (Translation[Config.Locale] or {})[key] or Translation['en'][key] or key
    if select('#', ...) > 0 then return text:format(...) end
    return text
end

function IsPoliceJob(name)
    for _, job in ipairs(Config.PoliceJobs) do
        if job == name then return true end
    end
    return false
end
