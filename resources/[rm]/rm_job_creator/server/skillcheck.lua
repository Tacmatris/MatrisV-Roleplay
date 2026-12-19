--[[
    rm_job_creator :: server/skillcheck.lua
    Server-ausgegebene Skill-Checks: Der Server erzeugt die Tastenfolge, misst die Zeit selbst und
    validiert die Antwort. Zu schnelle (Bot) oder falsche Antworten scheitern.
]]

JC.SkillCheck = { Active = {} }

--- Rueckgabe: true/false (yieldet bis zur Antwort oder Timeout)
function JC.SkillCheck.Run(src, difficulty)
    local cfg = Config.SkillCheck.Difficulty[difficulty] or Config.SkillCheck.Difficulty.medium
    if JC.SkillCheck.Active[src] then return false end
    JC.SkillCheck.Active[src] = true
    local seq = {}
    for i = 1, cfg.keys do seq[i] = Config.SkillCheck.Keys[math.random(1, #Config.SkillCheck.Keys)] end
    local started = GetGameTimer()
    local timeout = cfg.keys * cfg.windowMs + 4000
    local result = RM.AskClient(src, 'rm_job_creator:skillCheck', timeout, { sequence = seq, windowMs = cfg.windowMs })
    local elapsed = GetGameTimer() - started
    JC.SkillCheck.Active[src] = nil

    if type(result) ~= 'table' or type(result.keys) ~= 'table' then return false end
    if #result.keys ~= #seq then return false end
    for i = 1, #seq do
        if result.keys[i] ~= seq[i] then return false end
    end
    if elapsed < cfg.keys * Config.SkillCheck.MinHumanMsPerKey then
        RM.Audit(src, 'security', 'skillcheck_too_fast', { elapsed = elapsed, keys = cfg.keys }, 2)
        return false
    end
    if elapsed > timeout then return false end
    return true
end

AddEventHandler('playerDropped', function()
    JC.SkillCheck.Active[source] = nil
end)
