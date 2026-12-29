-- oxmysql für die Tests, mit einer echten Datenbank dahinter. MS_FIREJOB_DB = Befehl, der SQL von stdin ausführt, zum Beispiel
--   export MS_FIREJOB_DB="mariadb -uroot test"
-- Die Tabellen ms_firejob_* werden dort gelöscht und neu angelegt: nur eine Wegwerf-Datenbank angeben!
local M = { command = os.getenv('MS_FIREJOB_DB'), log = {} }
local TEXT = { plate = true, name = true, text = true, title = true, author = true, result = true, identifier = true, label = true, props = true, place = true, code = true }

local function quote(v)
    if v == nil then return 'NULL' end
    if type(v) == 'boolean' then return v and '1' or '0' end
    if type(v) == 'number' then return tostring(v) end
    assert(type(v) == 'string', 'Wert vom Typ ' .. type(v))
    return "'" .. v:gsub("[\\']", '\\%0') .. "'"
end

local ESC = { n = '\n', t = '\t', ['0'] = '\0', ['\\'] = '\\' }
function M.run(kind, sql, values)
    local n = select(2, sql:gsub('%?', ''))
    -- Eine Lücke in der Liste käme in FiveM nicht als Liste an
    assert(#values == n, ('%d Platzhalter, %d Werte: %s'):format(n, #values, sql))
    local i = 0
    local full = sql:gsub('%?', function() i = i + 1 return (quote(values[i])) end)
    local input, output = os.tmpname(), os.tmpname()
    local f = assert(io.open(input, 'w'))
    f:write('SET NAMES utf8mb4;\n', full, ';\n')
    if kind == 'insert' then f:write('SELECT LAST_INSERT_ID() AS v;\n') elseif kind == 'update' then f:write('SELECT ROW_COUNT() AS v;\n') end
    f:close()
    local ok = os.execute(('%s --batch < %s > %s 2>&1'):format(M.command, input, output))
    local text = assert(io.open(output)):read('a')
    os.remove(input) os.remove(output)
    if not ok then return nil, text end
    local rows, head = {}, nil
    for line in text:gmatch('([^\n]*)\n') do
        local cells = {}
        for cell in (line .. '\t'):gmatch('([^\t]*)\t') do cells[#cells + 1] = cell end
        if not head then head = cells else
            local row = {}
            for c, key in ipairs(head) do
                local v = cells[c]
                if v ~= 'NULL' then
                    v = v:gsub('\\(.)', function(x) return ESC[x] or x end)
                    row[key] = not TEXT[key] and tonumber(v) or v
                end
            end
            rows[#rows + 1] = row
        end
    end
    if kind == 'query' then return rows end
    return rows[1].v
end

for _, kind in ipairs({ 'query', 'insert', 'update' }) do
    M[kind] = function(_, sql, values, cb)
        M.log[#M.log + 1] = sql
        if M.broken and sql:find(M.broken, 1, true) then return cb and cb(nil, 'Testfehler') end
        local result, err = M.run(kind, sql, values or {})
        if err then error('SQL: ' .. err .. sql) end
        if cb then cb(result) end
    end
end

return M
