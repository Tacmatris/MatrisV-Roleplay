-- Testlauf:  lua5.4 tests/run_all.lua   (aus dem Repo-Root)
dofile('tests/cfx_stub.lua')
local suites = { 'tests/test_lib.lua' }
for _, extra in ipairs({ 'tests/test_yaml.lua', 'tests/test_jobs.lua', 'tests/test_inventory.lua', 'tests/test_target.lua' }) do
    local f = io.open(extra, 'r')
    if f then f:close() suites[#suites + 1] = extra end
end
for _, s in ipairs(suites) do
    RM = nil
    dofile(s)
end
if not Summary() then os.exit(1) end
