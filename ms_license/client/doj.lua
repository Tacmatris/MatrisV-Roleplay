-- DOJ-Menü: Waffenscheine an Bürger in der Nähe ausstellen / entziehen
local L = Config.Locale

local function notifyResult(ok, res)
    if ok then
        lib.notify({ type = 'success', description = res })
    elseif res then
        lib.notify({ type = 'error', description = L[res] or tostring(res) })
    end
end

local function confirm(text)
    return lib.alertDialog({ header = L.doj_title, content = text, centered = true, cancel = true }) == 'confirm'
end

local openDojMenu

local function openCitizen(citizen)
    local options = {}
    for _, p in ipairs(citizen.permits) do
        if p.has then
            options[#options + 1] = {
                title = L.doj_revoke:format(p.label), icon = 'ban', iconColor = '#e03131',
                onSelect = function()
                    if confirm(L.doj_revoke_q:format(p.label, citizen.name)) then
                        notifyResult(lib.callback.await('ms_license:doj:revoke', false, citizen.id, p.type))
                    end
                end,
            }
        else
            options[#options + 1] = {
                title = L.doj_issue:format(p.label), icon = 'file-signature', iconColor = '#2f9e44',
                onSelect = function()
                    if confirm(L.doj_issue_q:format(p.label, citizen.name)) then
                        notifyResult(lib.callback.await('ms_license:doj:issue', false, citizen.id, p.type))
                    end
                end,
            }
        end
    end

    lib.registerContext({
        id = 'ms_license_doj_citizen',
        title = ('%s [%d]'):format(citizen.name, citizen.id),
        menu = 'ms_license_doj',
        options = options,
    })
    lib.showContext('ms_license_doj_citizen')
end

openDojMenu = function()
    local ids = {}
    for _, p in ipairs(lib.getNearbyPlayers(GetEntityCoords(cache.ped), Config.DOJ.Distance, false)) do
        ids[#ids + 1] = GetPlayerServerId(p.id)
    end

    local list = lib.callback.await('ms_license:doj:nearby', false, ids)
    if list == false then return lib.notify({ type = 'error', description = L.no_permission }) end
    if not list or #list == 0 then return lib.notify({ type = 'inform', description = L.no_players }) end

    local options = {}
    for _, citizen in ipairs(list) do
        local owned = {}
        for _, p in ipairs(citizen.permits) do
            if p.has then owned[#owned + 1] = p.label end
        end
        options[#options + 1] = {
            title = ('%s [%d]'):format(citizen.name, citizen.id),
            description = #owned > 0 and table.concat(owned, ', ') or 'Keine Waffenscheine',
            icon = 'user',
            arrow = true,
            onSelect = function() openCitizen(citizen) end,
        }
    end

    lib.registerContext({ id = 'ms_license_doj', title = L.doj_title, options = options })
    lib.showContext('ms_license_doj')
end

RegisterCommand(Config.DOJ.Command, openDojMenu, false)
exports('openDojMenu', openDojMenu)
