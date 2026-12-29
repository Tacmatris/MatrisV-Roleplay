-- Übernimmt Jobs, Garagen und Labore vom Server (server/setup.lua), beim Start und nach jeder Änderung im /policecreator
local WHERE = { jobs = Config.Jobs, garages = Config.Garages, labs = Config.Lab.locations }

local function apply(data)
    for name, values in pairs(data) do
        local where = WHERE[name]
        if values ~= where then
            for key in pairs(where) do where[key] = nil end
            for key, value in pairs(values) do where[key] = value end
        end
    end
    for name in pairs(data) do TriggerEvent('ms_police:setupChanged', name) end
    if data.jobs then TriggerEvent('ms_police:jobChanged') end
end

RegisterNetEvent('ms_police:setup', apply)

CreateThread(function()
    apply(lib.callback.await('ms_police:setup', false) or WHERE)
end)
