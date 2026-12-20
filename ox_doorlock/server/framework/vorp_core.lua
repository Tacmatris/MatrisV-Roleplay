-- VORP Core bridge (RedM). Items are always handled through ox_inventory (see server/main.lua).
local Core = exports.vorp_core:GetCore()

---@class VorpDoorlockPlayer
---@field source number
---@field character table

---@param playerId number
---@return VorpDoorlockPlayer?
function GetPlayer(playerId)
    local user = Core.getUser(playerId)
    local character = user and user.getUsedCharacter

    if not character then return end

    return {
        source = playerId,
        character = character,
    }
end

---@param player VorpDoorlockPlayer
---@return number?
function GetCharacterId(player)
    return player.character.charIdentifier
end

---@param player VorpDoorlockPlayer
---@param filter string | string[] | table<string, number>
---@return string?, number?
function IsPlayerInGroup(player, filter)
    local job = player.character.job
    local grade = tonumber(player.character.jobGrade) or 0

    if not job then return end

    local filterType = type(filter)

    if filterType == 'string' then
        if job == filter then
            return job, grade
        end
    elseif filterType == 'table' then
        local tabletype = table.type(filter)

        if tabletype == 'hash' then
            local minGrade = filter[job]

            if minGrade and minGrade <= grade then
                return job, grade
            end
        elseif tabletype == 'array' then
            for i = 1, #filter do
                if job == filter[i] then
                    return job, grade
                end
            end
        end
    end
end
