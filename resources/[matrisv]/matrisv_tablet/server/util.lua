Util = {}

function Util.now() return os.time() * 1000 end

-- Text aus der Oberfläche: nur Strings, auf Zeichen (nicht Bytes) gekürzt
function Util.text(v, max)
    if type(v) ~= 'string' then return '' end
    local n = utf8.len(v)
    if not n then return '' end
    if n <= max then return v end
    return v:sub(1, utf8.offset(v, max + 1) - 1)
end

function Util.decode(v)
    if type(v) == 'table' then return v end
    if type(v) ~= 'string' or v == '' then return nil end
    local ok, r = pcall(json.decode, v)
    return ok and type(r) == 'table' and r or nil
end

function Util.trim(v) return (tostring(v or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

-- ESX speichert Geburtstage je nach Version als Text oder Datum
function Util.date(v)
    if type(v) == 'number' then return os.date('%d.%m.%Y', math.floor(v / 1000)) end
    v = tostring(v or '')
    local y, m, d = v:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)')
    if y then return ('%s.%s.%s'):format(d, m, y) end
    return (v:gsub('/', '.'))
end

function Util.fail(message, extra)
    local r = extra or {}
    r.ok, r.message = false, message
    return r
end

-- Zu viele Anfragen in kurzer Zeit abweisen
local hits = {}
function Util.limited(source, key, max, seconds)
    local id, now = source .. key, os.time()
    local h = hits[id]
    if not h or now - h.at >= seconds then hits[id] = { at = now, n = 1 } return false end
    h.n = h.n + 1
    return h.n > max
end
function Util.forget(source)
    for id in pairs(hits) do if id:match('^' .. source .. '%a') then hits[id] = nil end end
end
