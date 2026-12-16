-- DOJ: Waffenscheine ausstellen / entziehen (nur Job aus Config.DOJ.Jobs).
local L = Config.Locale
local ox = exports.ox_inventory
local lastAction = {}

local function isDoj(src)
    local job = Bridge.GetJob(src)
    if not job then return false end
    local minGrade = Config.DOJ.Jobs[job.name]
    if not minGrade or job.grade < minGrade then return false end
    if Config.DOJ.RequireDuty and not job.onduty then return false end
    return true
end
exports('IsDOJ', isDoj)

local function inRange(src, target)
    target = tonumber(target)
    if not target or target == src or not GetPlayerName(target) then return false end
    local a, b = GetPlayerPed(src), GetPlayerPed(target)
    if a == 0 or b == 0 then return false end
    return #(GetEntityCoords(a) - GetEntityCoords(b)) <= Config.DOJ.Distance + 2.0
end

local function charName(src)
    local c = Bridge.GetCharacter(src)
    return c and (('%s %s'):format(c.firstname or '', c.lastname or ''):gsub('^%s+', ''):gsub('%s+$', '')) or GetPlayerName(src)
end

local function dojItem(licType)
    local itemName = MS.resolveItem(licType)
    return itemName and Config.Licenses[itemName].dojOnly and itemName or nil
end

local permits = {}
for item, cfg in pairs(Config.Licenses) do
    if cfg.dojOnly then permits[#permits + 1] = item end
end
table.sort(permits)

local function esxLicense(target, licType, add)
    if not licType or not Bridge.IsESX() or GetResourceState('esx_license') ~= 'started' then return end
    TriggerEvent('esx_license:checkLicense', target, licType, function(has)
        if add and not has then
            TriggerEvent('esx_license:addLicense', target, licType, function() end)
        elseif not add and has then
            TriggerEvent('esx_license:removeLicense', target, licType, function() end)
        end
    end)
end

local function rateLimited(src)
    local now = GetGameTimer()
    if lastAction[src] and now - lastAction[src] < 1000 then return true end
    lastAction[src] = now
    return false
end

-- Liste der Bürger in der Nähe + welche Waffenscheine sie (eigene) haben
lib.callback.register('ms_license:doj:nearby', function(src, ids)
    if not isDoj(src) then return false end
    local list = {}
    if type(ids) ~= 'table' then return list end

    for i = 1, math.min(#ids, 15) do
        local id = tonumber(ids[i])
        if id and inRange(src, id) then
            local entry = { id = id, name = charName(id), permits = {} }
            for _, item in ipairs(permits) do
                local cfg = Config.Licenses[item]
                entry.permits[#entry.permits + 1] = { type = cfg.type, label = cfg.label, has = #MS.GetOwnCards(id, item) > 0 }
            end
            list[#list + 1] = entry
        end
    end
    return list
end)

lib.callback.register('ms_license:doj:issue', function(src, target, licType)
    if not isDoj(src) then return false, 'no_permission' end
    if rateLimited(src) then return false end
    local itemName = dojItem(licType)
    if not itemName then return false, 'not_available' end
    target = tonumber(target)
    if not inRange(src, target) then return false, 'too_far' end
    if #MS.GetOwnCards(target, itemName) > 0 then return false, 'already_have' end

    local cfg = Config.Licenses[itemName]
    -- Foto des Empfängers wird in GiveLicense automatisch gemacht
    local ok, err = MS.GiveLicense(target, itemName, { issuedBy = 'DOJ · ' .. charName(src) })
    if not ok then return false, err end

    esxLicense(target, cfg.esxLicense, true)
    MS.notify(target, 'success', L.doj_got:format(cfg.label))
    print(('[ms_license] DOJ %s (%d) hat %s an %s (%d) ausgestellt'):format(GetPlayerName(src), src, cfg.label, GetPlayerName(target), target))
    return true, L.doj_issued:format(cfg.label, charName(target))
end)

lib.callback.register('ms_license:doj:revoke', function(src, target, licType)
    if not isDoj(src) then return false, 'no_permission' end
    if rateLimited(src) then return false end
    local itemName = dojItem(licType)
    if not itemName then return false, 'not_available' end
    target = tonumber(target)
    if not inRange(src, target) then return false, 'too_far' end

    local cfg = Config.Licenses[itemName]
    for _, card in ipairs(MS.GetOwnCards(target, itemName)) do
        ox:RemoveItem(target, itemName, 1, nil, card.slot)
    end
    esxLicense(target, cfg.esxLicense, false)
    MS.notify(target, 'error', L.doj_lost:format(cfg.label))
    print(('[ms_license] DOJ %s (%d) hat %s von %s (%d) entzogen'):format(GetPlayerName(src), src, cfg.label, GetPlayerName(target), target))
    return true, L.doj_revoked:format(cfg.label, charName(target))
end)

AddEventHandler('playerDropped', function() lastAction[source] = nil end)
