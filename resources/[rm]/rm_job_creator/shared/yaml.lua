--[[
    rm_job_creator :: shared/yaml.lua
    Kleiner YAML-Emitter + Parser fuer die Job-Import/Export-Funktion.
    Unterstuetzte Teilmenge: Block-Maps, Block-Sequenzen (auch "- key: value"), Skalare
    (Strings "..."/'...'/plain, Zahlen, true/false, null/~), leere {} / [], einfache Flow-Listen [a, b].
    Kommentare (#) werden ignoriert. Tabs zur Einrueckung sind nicht erlaubt.
]]

YAML = {}

local function isArray(t)
    if type(t) ~= 'table' then return false end
    local n = #t
    if n == 0 then return false end
    for k in pairs(t) do
        if math.type(k) ~= 'integer' or k < 1 or k > n then return false end
    end
    return true
end

local function quote(s)
    s = s:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n'):gsub('\r', '\\r'):gsub('\t', '\\t')
    return '"' .. s .. '"'
end

local function scalar(v)
    local t = type(v)
    if t == 'string' then return quote(v) end
    if t == 'boolean' then return v and 'true' or 'false' end
    if t == 'number' then
        if math.type(v) == 'integer' then return tostring(v) end
        if v == math.floor(v) and math.abs(v) < 1e15 then return ('%.1f'):format(v) end
        return ('%.10g'):format(v)
    end
    if t == 'table' then return '{}' end
    return 'null'
end

local function keyStr(k)
    if math.type(k) == 'integer' then return tostring(k) end
    k = tostring(k)
    if k:match('^[%a_][%w_%.%-]*$') and k ~= 'true' and k ~= 'false' and k ~= 'null' then return k end
    return quote(k)
end

local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        local ta, tb = type(a), type(b)
        if ta ~= tb then return ta == 'number' end
        return a < b
    end)
    return keys
end

local function emitBlock(t, ind, lines)
    local pad = string.rep(' ', ind)
    if isArray(t) then
        for _, item in ipairs(t) do
            if type(item) == 'table' and next(item) ~= nil then
                local sub = {}
                emitBlock(item, ind + 2, sub)
                sub[1] = pad .. '- ' .. sub[1]:sub(ind + 3)
                for i = 1, #sub do lines[#lines + 1] = sub[i] end
            else
                lines[#lines + 1] = pad .. '- ' .. scalar(item)
            end
        end
    else
        for _, k in ipairs(sortedKeys(t)) do
            local val = t[k]
            if type(val) == 'table' and next(val) ~= nil then
                lines[#lines + 1] = pad .. keyStr(k) .. ':'
                emitBlock(val, ind + 2, lines)
            else
                lines[#lines + 1] = pad .. keyStr(k) .. ': ' .. scalar(val)
            end
        end
    end
end

function YAML.Encode(v, header)
    local lines = {}
    if header then lines[#lines + 1] = '# ' .. header end
    if type(v) ~= 'table' or next(v) == nil then
        lines[#lines + 1] = scalar(v)
    else
        emitBlock(v, 0, lines)
    end
    return table.concat(lines, '\n') .. '\n'
end

---------------------------------------------------------------------------
-- Parser
---------------------------------------------------------------------------

local function stripComment(line)
    local inS, inD = false, false
    for i = 1, #line do
        local c = line:sub(i, i)
        if c == '"' and not inS and line:sub(i - 1, i - 1) ~= '\\' then inD = not inD
        elseif c == "'" and not inD then inS = not inS
        elseif c == '#' and not inS and not inD and (i == 1 or line:sub(i - 1, i - 1):match('%s')) then
            return line:sub(1, i - 1)
        end
    end
    return line
end

local function unquoteDouble(s)
    local out, i = {}, 2
    while i < #s do
        local c = s:sub(i, i)
        if c == '\\' then
            local n = s:sub(i + 1, i + 1)
            out[#out + 1] = ({ n = '\n', r = '\r', t = '\t', ['"'] = '"', ['\\'] = '\\' })[n] or n
            i = i + 2
        else
            out[#out + 1] = c
            i = i + 1
        end
    end
    return table.concat(out)
end

local parseScalar

local function splitFlow(inner)
    local items, buf, inS, inD = {}, {}, false, false
    for i = 1, #inner do
        local c = inner:sub(i, i)
        if c == '"' and not inS then inD = not inD buf[#buf + 1] = c
        elseif c == "'" and not inD then inS = not inS buf[#buf + 1] = c
        elseif c == ',' and not inS and not inD then items[#items + 1] = table.concat(buf) buf = {}
        else buf[#buf + 1] = c end
    end
    if #buf > 0 then items[#items + 1] = table.concat(buf) end
    return items
end

parseScalar = function(s)
    s = s:match('^%s*(.-)%s*$')
    if s == '' or s == 'null' or s == '~' then return nil end
    if s == 'true' then return true end
    if s == 'false' then return false end
    if s == '{}' or s == '[]' then return {} end
    local first, last = s:sub(1, 1), s:sub(-1)
    if first == '"' and last == '"' and #s >= 2 then return unquoteDouble(s) end
    if first == "'" and last == "'" and #s >= 2 then return (s:sub(2, -2):gsub("''", "'")) end
    if first == '[' and last == ']' then
        local out = {}
        for _, part in ipairs(splitFlow(s:sub(2, -2))) do
            local v = parseScalar(part)
            if v ~= nil then out[#out + 1] = v end
        end
        return out
    end
    if s:match('^[-+]?%d+$') then return math.tointeger(tonumber(s)) or tonumber(s) end
    if s:match('^[-+]?%d*%.%d+$') or s:match('^[-+]?%d+%.%d*$') or s:match('^[-+]?%d+%.?%d*[eE][-+]?%d+$') then
        return tonumber(s)
    end
    return s
end

--- Trennt "key: value" -> key, rest  (nil wenn keine Map-Zeile)
local function splitKey(text)
    if text:sub(1, 1) == '"' then
        local i = 2
        while i <= #text do
            local c = text:sub(i, i)
            if c == '\\' then i = i + 2
            elseif c == '"' then break
            else i = i + 1 end
        end
        local key = unquoteDouble(text:sub(1, i))
        local rest = text:sub(i + 1)
        if rest:sub(1, 1) ~= ':' then return nil end
        return key, rest:sub(2):match('^%s*(.-)$'), true
    end
    local key, rest = text:match('^([^:%s][^:]-):%s+(.*)$')
    if not key then key = text:match('^([^:%s][^:]-):$') rest = '' end
    if not key then return nil end
    return key, rest, false
end

local function convertKey(key, quoted)
    if not quoted and key:match('^-?%d+$') then return math.tointeger(tonumber(key)) end
    return key
end

local parseBlock

local function parseSequence(L, idx, ind)
    local out = {}
    while idx <= #L and L[idx].indent == ind and (L[idx].text == '-' or L[idx].text:sub(1, 2) == '- ') do
        local rest = L[idx].text == '-' and '' or L[idx].text:sub(3):match('^%s*(.-)$')
        if rest == '' then
            local nxt = L[idx + 1]
            if nxt and nxt.indent > ind then
                local v, ni = parseBlock(L, idx + 1, nxt.indent)
                if v ~= nil then out[#out + 1] = v end
                idx = ni
            else
                idx = idx + 1
            end
        elseif rest:sub(1, 2) == '- ' or rest == '-' or splitKey(rest) then
            -- Inline-Block: virtuelle Zeile mit tieferer Einrueckung
            L[idx] = { indent = ind + 2, text = rest, line = L[idx].line }
            local v, ni = parseBlock(L, idx, ind + 2)
            if v ~= nil then out[#out + 1] = v end
            idx = ni
        else
            local v = parseScalar(rest)
            if v ~= nil then out[#out + 1] = v end
            idx = idx + 1
        end
    end
    return out, idx
end

local function parseMapping(L, idx, ind)
    local out = {}
    while idx <= #L and L[idx].indent == ind and not (L[idx].text == '-' or L[idx].text:sub(1, 2) == '- ') do
        local key, rest, quoted = splitKey(L[idx].text)
        if not key then error(('Zeile %d: erwartet "schluessel: wert"'):format(L[idx].line), 0) end
        key = convertKey(key, quoted)
        if rest == '' then
            local nxt = L[idx + 1]
            if nxt and nxt.indent > ind then
                local v, ni = parseBlock(L, idx + 1, nxt.indent)
                out[key] = v
                idx = ni
            elseif nxt and nxt.indent == ind and (nxt.text == '-' or nxt.text:sub(1, 2) == '- ') then
                local v, ni = parseSequence(L, idx + 1, ind)
                out[key] = v
                idx = ni
            else
                idx = idx + 1
            end
        else
            out[key] = parseScalar(rest)
            idx = idx + 1
        end
    end
    return out, idx
end

parseBlock = function(L, idx, ind)
    local line = L[idx]
    if not line then return nil, idx end
    if line.indent ~= ind then error(('Zeile %d: unerwartete Einrueckung'):format(line.line), 0) end
    if line.text == '-' or line.text:sub(1, 2) == '- ' then return parseSequence(L, idx, ind) end
    if splitKey(line.text) then return parseMapping(L, idx, ind) end
    return parseScalar(line.text), idx + 1
end

--- Gibt (tabelle) oder (nil, fehlermeldung) zurueck
function YAML.Decode(text)
    if type(text) ~= 'string' then return nil, 'kein Text' end
    local L, n = {}, 0
    for raw in (text .. '\n'):gmatch('(.-)\r?\n') do
        n = n + 1
        if raw:find('\t', 1, true) and raw:match('^%s*\t') then return nil, ('Zeile %d: Tabs sind nicht erlaubt'):format(n) end
        local stripped = stripComment(raw):gsub('%s+$', '')
        if stripped:match('%S') and stripped ~= '---' and stripped ~= '...' then
            local spaces = stripped:match('^( *)')
            L[#L + 1] = { indent = #spaces, text = stripped:sub(#spaces + 1), line = n }
        end
    end
    if #L == 0 then return {} end
    local ok, res, nextIdx = pcall(parseBlock, L, 1, L[1].indent)
    if not ok then return nil, tostring(res) end
    if nextIdx <= #L then return nil, ('Zeile %d: unerwarteter Inhalt'):format(L[nextIdx].line) end
    return res
end
