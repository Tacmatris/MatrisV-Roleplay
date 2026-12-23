-- Testlauf:  lua5.4 tests/run_all.lua   (aus dem Repo-Root)
dofile('tests/cfx_stub.lua')
local suites = { 'tests/test_lib.lua' }
for _, extra in ipairs({ 'tests/test_yaml.lua', 'tests/test_jobs.lua', 'tests/test_inventory.lua', 'tests/test_target.lua',
    'tests/test_documents.lua', 'tests/test_shops.lua', 'tests/test_law.lua', 'tests/test_doctor.lua',
    'tests/test_banking.lua', 'tests/test_government.lua', 'tests/test_civil.lua', 'tests/test_economy.lua',
    'tests/test_stables.lua', 'tests/test_vet.lua', 'tests/test_wrangler.lua', 'tests/test_companions.lua',
    'tests/test_teil5.lua', 'tests/test_teil6.lua', 'tests/test_teil7.lua', 'tests/test_teil8.lua', 'tests/test_teil9.lua', 'tests/test_teil10.lua',
    'tests/test_vorp.lua' }) do
    local f = io.open(extra, 'r')
    if f then f:close() suites[#suites + 1] = extra end
end
for _, s in ipairs(suites) do
    RM = nil
    dofile(s)
end
if not Summary() then os.exit(1) end
