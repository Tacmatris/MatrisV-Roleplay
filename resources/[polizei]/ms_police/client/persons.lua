-- Alkoholtester, Fingerabdruckscanner und Schmauchspurentest direkt an einer Person, mit ox_target.
-- Der Eintrag erscheint nur, wenn man das Gerät dabei hat.
local OPTIONS = {
    { cfg = Config.Breathalyzer, icon = 'fa-solid fa-wine-bottle', label = 'Alkoholtest' },
    { cfg = Config.Scanner, icon = 'fa-solid fa-fingerprint', label = 'Fingerabdruck scannen' },
    { cfg = Config.Residue, icon = 'fa-solid fa-hand-dots', label = 'Schmauchspurentest' },
}

local options = {}
for i, entry in ipairs(OPTIONS) do
    options[i] = {
        name = 'ms_police_' .. entry.cfg.item,
        icon = entry.icon,
        label = entry.label,
        items = entry.cfg.item,
        distance = entry.cfg.distance,
        canInteract = function() return not cache.vehicle and Police.isOfficer() end,
        onSelect = function(data)
            local player = NetworkGetPlayerIndexFromPed(data.entity)
            if player ~= -1 then TriggerServerEvent('ms_police:person', entry.cfg.item, GetPlayerServerId(player)) end
        end,
    }
end
exports.ox_target:addGlobalPlayer(options)
