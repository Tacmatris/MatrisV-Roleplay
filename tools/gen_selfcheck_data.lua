-- Erzeugt rm_core_bridge/server/selfcheck_data.lua neu.
-- Aufruf aus dem Repo-Root:  lua5.4 tools/gen_selfcheck_data.lua
local M = dofile('tools/selfcheck_data.lua')
local text = M.render()
local f = assert(io.open(M.OUTPUT, 'w'))
f:write(text)
f:close()
local n = 0
for _ in text:gmatch("name = '") do n = n + 1 end
print(('selfcheck_data.lua geschrieben: %d Ressourcen, %d Zeilen'):format(n, select(2, text:gsub('\n', '\n'))))
