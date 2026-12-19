-- Tests: rm_job_creator/shared/yaml.lua (Roundtrip aller Presets + Randfaelle)
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
dofile('resources/[rm]/rm_job_creator/shared/yaml.lua')
dofile('resources/[rm]/rm_job_creator/shared/presets.lua')

print('== yaml: Roundtrip Presets')
for key, def in pairs(Presets) do
    local text = YAML.Encode(def, 'test')
    local back, err = YAML.Decode(text)
    Check('decode ' .. key, back ~= nil, err)
    if back then
        Check('roundtrip ' .. key, RM.CanonicalJSON(back) == RM.CanonicalJSON(def),
            RM.CanonicalJSON(back):sub(1, 120))
    end
end

print('== yaml: Randfaelle')
local sample = {
    text = 'Zeile "mit" Zitat: und #Raute',
    list = { 1, 2.5, true, 'a' },
    nested = { { x = 1, y = { 'p', 'q' } }, { x = 2 } },
    deep = { { { 1, 2 }, { 3 } } },
    neg = -42,
}
local back, err = YAML.Decode(YAML.Encode(sample))
Check('edge decode', back ~= nil, err)
Check('edge roundtrip', back and RM.CanonicalJSON(back) == RM.CanonicalJSON(sample), back and RM.CanonicalJSON(back))

local hand = [[
# Handgeschrieben
key: sheriff
label: 'Sheriff''s Office'
flags: [a, "b", 3]
grades:
- grade: 0
  label: Rekrut   # Kommentar
- grade: 1
  label: Deputy
empty: {}
]]
local h, herr = YAML.Decode(hand)
Check('hand decode', h ~= nil, herr)
Check('hand single quote', h and h.label == "Sheriff's Office")
Check('hand flow', h and h.flags and h.flags[2] == 'b' and h.flags[3] == 3)
Check('hand seq same indent', h and h.grades and #h.grades == 2 and h.grades[2].label == 'Deputy')
Check('hand comment', h and h.grades[1].label == 'Rekrut')

local bad, berr = YAML.Decode("a: 1\n\tb: 2\n")
Check('tabs abgelehnt', bad == nil and berr ~= nil)
