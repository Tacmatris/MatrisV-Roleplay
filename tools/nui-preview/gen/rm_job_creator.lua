--[[
    NUI-Vorschau :: Daten fuer den Job-Creator aus den echten Vorlagen erzeugen
    Aufruf (im Repo-Wurzelverzeichnis):
        lua5.4 tools/nui-preview/gen/rm_job_creator.lua > tools/nui-preview/mocks/rm_job_creator.data.js
    Liest den Capability-Katalog, die Presets, Abteilungen, Standardzonen, Regionen und Staedte
    und schreibt sie als window.PV_JC fuer mocks/rm_job_creator.js.
]]

dofile('tests/cfx_stub.lua')

local JC_DIR = 'resources/[rm]/rm_job_creator/'
local BRIDGE_DIR = 'resources/[rm]/rm_core_bridge/'

Config = {}
dofile(JC_DIR .. 'config.lua')
local jcConfig = Config
Config = {}
dofile(BRIDGE_DIR .. 'config.lua')
local bridgeConfig = Config

dofile(JC_DIR .. 'shared/capabilities.lua')
dofile(JC_DIR .. 'shared/presets.lua')

local function sortedKeys(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    table.sort(out)
    return out
end

-- Presets ohne interne Felder (_template, _label) als Job-Definitionen
local jobs = {}
local presets = {}
for _, key in ipairs(sortedKeys(Presets)) do
    local p = Presets[key]
    presets[#presets + 1] = { key = key, label = p._label or p.label, template = p._template == true }
    if not p._template then
        local def = {}
        for k, v in pairs(p) do
            if type(k) ~= 'string' or k:sub(1, 1) ~= '_' then def[k] = v end
        end
        def.version = 1
        jobs[key] = def
    end
end

local cities = {}
for k, label in pairs((bridgeConfig.Treasury or {}).Cities or {}) do cities[k] = { label = label } end

local regions = {}
for _, r in ipairs(bridgeConfig.Regions or {}) do regions[#regions + 1] = { key = 'region:' .. r.key, label = r.label } end

local departments = {}
for _, d in ipairs(PresetDepartments) do
    departments[#departments + 1] = { key = d.key, label = d.label, description = d.description }
end

local matrix = {}
for _, m in ipairs(PresetMatrix or {}) do matrix[#matrix + 1] = { a = m[1] or m.a, b = m[2] or m.b, rule = m[3] or m.rule } end

local out = {
    capabilities = Capabilities,
    commonParams = CapabilityCommonParams,
    factions = Factions,
    immunity = ImmunityTypes,
    searchLevels = SearchLevels,
    skillDifficulties = sortedKeys(jcConfig.SkillCheck.Difficulty),
    zones = jcConfig.DefaultZones,
    regions = regions,
    departments = departments,
    cities = cities,
    presets = presets,
    jobs = jobs,
    activity = PresetActivityRules or {},
    matrix = matrix,
}

io.write('/* Erzeugt von tools/nui-preview/gen/rm_job_creator.lua aus den echten Vorlagen. Nicht von Hand bearbeiten. */\n')
io.write('window.PV_JC = ', json.encode(out), ';\n')
