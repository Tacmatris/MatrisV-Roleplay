--[[
    rm_core_bridge :: lib/shared.lua
    Gemeinsame Bibliothek fuer ALLE rm_* Ressourcen (Server + Client).
    Einbinden per:  shared_scripts { '@rm_core_bridge/lib/shared.lua' }

    Enthaelt: Utilities, Validierung, kanonisches JSON, Geometrie, SHA-256/HMAC.
    Konvention: Geldbetraege sind IMMER Integer in Cent.
]]

RM = RM or {}
RM.Resource = GetCurrentResourceName()
RM.IsServer = IsDuplicityVersion()
RM.Version = '1.0.0'

---------------------------------------------------------------------------
-- Allgemeine Utilities
---------------------------------------------------------------------------

function RM.Round(n, decimals)
    local m = 10 ^ (decimals or 0)
    return math.floor(n * m + 0.5) / m
end

function RM.Clamp(v, mn, mx)
    if v < mn then return mn end
    if v > mx then return mx end
    return v
end

function RM.DeepCopy(t, seen)
    if type(t) ~= 'table' then return t end
    seen = seen or {}
    if seen[t] then return seen[t] end
    local out = {}
    seen[t] = out
    for k, v in pairs(t) do
        out[RM.DeepCopy(k, seen)] = RM.DeepCopy(v, seen)
    end
    return out
end

function RM.TableSize(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

function RM.Contains(list, value)
    if type(list) ~= 'table' then return false end
    for i = 1, #list do
        if list[i] == value then return true end
    end
    return false
end

function RM.Keys(t)
    local out = {}
    for k in pairs(t or {}) do out[#out + 1] = k end
    table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
    return out
end

function RM.Trim(s)
    if type(s) ~= 'string' then return s end
    return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

--- Formatiert Cent-Betraege als Dollar-String: 12345 -> "$123.45"
function RM.FormatMoney(cents)
    cents = math.tointeger(cents) or math.floor(tonumber(cents) or 0)
    local neg = cents < 0
    if neg then cents = -cents end
    local s = ('%d.%02d'):format(cents // 100, cents % 100)
    return (neg and '-$' or '$') .. s
end

local uuidCounter = 0
function RM.UUID()
    uuidCounter = (uuidCounter + 1) % 0xFFFF
    local t = RM.IsServer and os.time() or GetGameTimer()
    return ('%08x%04x%04x%04x'):format(t & 0xFFFFFFFF, uuidCounter, math.random(0, 0xFFFF), math.random(0, 0xFFFF))
end

--- Server: Unix-Zeit. Client: Spielzeit-Timer in Sekunden (nur fuer Intervalle).
function RM.Now()
    if RM.IsServer then return os.time() end
    return GetGameTimer() // 1000
end

function RM.Debug(...)
    if Config and Config.Debug then
        print(('[%s][DEBUG] %s'):format(RM.Resource, table.concat((function(...)
            local t = {}
            for i = 1, select('#', ...) do t[#t + 1] = tostring(select(i, ...)) end
            return t
        end)(...), ' ')))
    end
end

function RM.Log(level, msg, ...)
    local text = select('#', ...) > 0 and msg:format(...) or msg
    print(('[%s][%s] %s'):format(RM.Resource, level, text))
end

---------------------------------------------------------------------------
-- Validierung (fuer alle Client-Eingaben auf dem Server zwingend!)
---------------------------------------------------------------------------
RM.V = {}

--- Gibt Integer zurueck oder nil. Akzeptiert ganzzahlige Floats (msgpack).
function RM.V.Int(v, mn, mx)
    if type(v) == 'string' then v = tonumber(v) end
    if type(v) ~= 'number' or v ~= v or v == math.huge or v == -math.huge then return nil end
    local i = math.tointeger(v)
    if not i then return nil end
    if mn and i < mn then return nil end
    if mx and i > mx then return nil end
    return i
end

function RM.V.Num(v, mn, mx)
    if type(v) == 'string' then v = tonumber(v) end
    if type(v) ~= 'number' or v ~= v or v == math.huge or v == -math.huge then return nil end
    if mn and v < mn then return nil end
    if mx and v > mx then return nil end
    return v
end

function RM.V.Str(v, maxLen, pattern)
    if type(v) ~= 'string' then return nil end
    v = RM.Trim(v)
    if #v == 0 then return nil end
    if maxLen and #v > maxLen then return nil end
    if pattern and not v:match(pattern) then return nil end
    return v
end

--- Freitext fuer Anzeigen (Namen, Titel): entfernt Steuerzeichen und HTML-Klammern.
function RM.V.Text(v, maxLen)
    if type(v) ~= 'string' then return nil end
    v = v:gsub('[%c<>]', ''):gsub('%s+', ' ')
    v = RM.Trim(v)
    if #v == 0 then return nil end
    if maxLen and #v > maxLen then v = v:sub(1, maxLen) end
    return v
end

--- Technische Schluessel: a-z, 0-9, _, ., -, :  (max 64)
function RM.V.Key(v, maxLen)
    if type(v) ~= 'string' then return nil end
    if #v == 0 or #v > (maxLen or 64) then return nil end
    if not v:match('^[a-z0-9_%.%-:]+$') then return nil end
    return v
end

function RM.V.Bool(v)
    if v == true or v == false then return v end
    return nil
end

function RM.V.Enum(v, list)
    if RM.Contains(list, v) then return v end
    return nil
end

function RM.V.Vec3(v)
    if type(v) ~= 'table' and type(v) ~= 'vector3' then return nil end
    local x, y, z = RM.V.Num(v.x), RM.V.Num(v.y), RM.V.Num(v.z)
    if not x or not y or not z then return nil end
    return vector3(x, y, z)
end

function RM.V.ServerId(v)
    local id = RM.V.Int(v, 1, 65535)
    if not id then return nil end
    if RM.IsServer and not GetPlayerName(id) then return nil end
    return id
end

---------------------------------------------------------------------------
-- JSON-Helfer
---------------------------------------------------------------------------

function RM.JsonDecode(s, default)
    if type(s) ~= 'string' or s == '' then return default end
    local ok, res = pcall(json.decode, s)
    if ok and res ~= nil then return res end
    return default
end

function RM.JsonEncode(v)
    local ok, res = pcall(json.encode, v)
    if ok then return res end
    return 'null'
end

--- Kanonisches JSON (sortierte Schluessel) -> fuer Vergleiche/Signaturen
function RM.CanonicalJSON(v, ignore)
    local tv = type(v)
    if tv == 'table' then
        local n = #v
        local isArray = n > 0 or next(v) == nil
        if isArray then
            for k in pairs(v) do
                if math.type(k) ~= 'integer' or k < 1 or k > n then isArray = false break end
            end
        end
        if isArray then
            local parts = {}
            for i = 1, n do parts[i] = RM.CanonicalJSON(v[i], ignore) end
            return '[' .. table.concat(parts, ',') .. ']'
        end
        local keys = {}
        for k in pairs(v) do
            if not (ignore and ignore[k]) then keys[#keys + 1] = tostring(k) end
        end
        table.sort(keys)
        local parts = {}
        for _, k in ipairs(keys) do
            local val = v[k]
            if val == nil then val = v[tonumber(k)] end
            parts[#parts + 1] = ('%q'):format(k) .. ':' .. RM.CanonicalJSON(val, ignore)
        end
        return '{' .. table.concat(parts, ',') .. '}'
    elseif tv == 'string' then
        return ('%q'):format(v)
    elseif tv == 'number' then
        if math.type(v) == 'integer' then return tostring(v) end
        return ('%.6g'):format(v)
    elseif tv == 'boolean' then
        return v and 'true' or 'false'
    end
    return 'null'
end

---------------------------------------------------------------------------
-- Geometrie
---------------------------------------------------------------------------

function RM.Dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function RM.Dist2D(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

--- Punkt-in-Polygon (Ray-Casting, 2D). poly = { {x=,y=}, ... }
function RM.PointInPoly(x, y, poly)
    local inside = false
    local n = #poly
    local j = n
    for i = 1, n do
        local xi, yi = poly[i].x or poly[i][1], poly[i].y or poly[i][2]
        local xj, yj = poly[j].x or poly[j][1], poly[j].y or poly[j][2]
        if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / ((yj - yi) ~= 0 and (yj - yi) or 1e-9) + xi) then
            inside = not inside
        end
        j = i
    end
    return inside
end

--- Region (Bundesstaat) anhand grober Boxen bestimmen. regions = Liste aus rm_core_bridge Config.Regions.
--- Andere Ressourcen nutzen den Export exports.rm_core_bridge:GetRegionAt(coords).
function RM.GetRegionAt(coords, regions)
    regions = regions or {}
    if not coords then return 'unknown' end
    for _, r in ipairs(regions) do
        local b = r.bounds
        if b then
            if (not b.minX or coords.x >= b.minX) and (not b.maxX or coords.x <= b.maxX)
                and (not b.minY or coords.y >= b.minY) and (not b.maxY or coords.y <= b.maxY) then
                return r.key
            end
        else
            return r.key -- Fallback-Region ohne Grenzen
        end
    end
    return 'unknown'
end

---------------------------------------------------------------------------
-- Streckennetze (Bahn, Postkutsche, Dampfer): Linien mit Halten und Fahrminuten, kuerzeste Route (Dijkstra)
---------------------------------------------------------------------------
RM.Routes = {}

--- Netz aus Linien: graph[a][b] = { minutes, line }. Bei mehreren Linien zwischen zwei Halten gilt die schnellere.
--- nodeKey: Feld mit der Halteliste je Linie (Standard 'stations')
function RM.Routes.Build(lines, nodeKey)
    local g = {}
    for _, ln in ipairs(lines or {}) do
        local st, mins = ln[nodeKey or 'stations'] or {}, ln.minutes or {}
        for i = 1, #st - 1 do
            local a, b, m = st[i], st[i + 1], math.floor(tonumber(mins[i]) or 0)
            if m > 0 and a ~= b then
                g[a] = g[a] or {}
                g[b] = g[b] or {}
                if not g[a][b] or g[a][b].minutes > m then
                    g[a][b] = { minutes = m, line = ln.id }
                    g[b][a] = { minutes = m, line = ln.id }
                end
            end
        end
    end
    return g
end

--- Kuerzeste Route (Dijkstra). Rueckgabe: { stations = {...}, minutes = n, lines = { line, ... }, legs = { {from,to,line,minutes} } } | nil
function RM.Routes.Find(g, from, to)
    if type(g) ~= 'table' or not g[from] or not g[to] then return nil end
    if from == to then return nil end
    local dist, prev, done = { [from] = 0 }, {}, {}
    while true do
        local u, best = nil, math.huge
        for k, d in pairs(dist) do
            if not done[k] and d < best then u, best = k, d end
        end
        if not u then break end
        if u == to then break end
        done[u] = true
        for v, e in pairs(g[u]) do
            local nd = best + e.minutes
            if not done[v] and (dist[v] == nil or nd < dist[v]) then
                dist[v] = nd
                prev[v] = u
            end
        end
    end
    if dist[to] == nil then return nil end
    local path = { to }
    local cur = to
    while prev[cur] do
        cur = prev[cur]
        table.insert(path, 1, cur)
    end
    local legs, lines, seenLine = {}, {}, {}
    for i = 1, #path - 1 do
        local e = g[path[i]][path[i + 1]]
        legs[#legs + 1] = { from = path[i], to = path[i + 1], line = e.line, minutes = e.minutes }
        if not seenLine[e.line] then
            seenLine[e.line] = true
            lines[#lines + 1] = e.line
        end
    end
    return { stations = path, minutes = dist[to], lines = lines, legs = legs }
end

---------------------------------------------------------------------------
-- Totalisator (Wetten auf Kaempfe, Turniere): Topf minus Hausanteil, anteilig an die richtigen Tipps
---------------------------------------------------------------------------
RM.Pari = {}

--- bets = { { id, pick, amount }, ... }, winners = { [pick] = true }, cutBp = Hausanteil in Basispunkten (0..5000)
--- Rueckgabe: { payouts = { [id] = Cent }, cut = Cent, total = Cent, refund = bool }
--- Summe(payouts) + cut == total. Hat niemand richtig getippt (oder gibt es keinen Sieger), geht jeder Einsatz zurueck (cut 0).
function RM.Pari.Payouts(bets, winners, cutBp)
    local total, winTotal = 0, 0
    local list = {}
    for _, b in ipairs(bets or {}) do
        local amt = math.tointeger(tonumber(b.amount)) or 0
        if amt > 0 and b.id ~= nil then
            list[#list + 1] = { id = b.id, pick = b.pick, amount = amt }
            total = total + amt
            if winners and winners[b.pick] then winTotal = winTotal + amt end
        end
    end
    local out = { payouts = {}, cut = 0, total = total, refund = false }
    if total == 0 then return out end
    if winTotal == 0 then
        out.refund = true
        for _, b in ipairs(list) do out.payouts[b.id] = b.amount end
        return out
    end
    cutBp = math.max(0, math.min(5000, math.tointeger(tonumber(cutBp)) or 0))
    local cut = total * cutBp // 10000
    local net = total - cut
    local paid = 0
    for _, b in ipairs(list) do
        if winners[b.pick] then
            local p = net * b.amount // winTotal
            out.payouts[b.id] = p
            paid = paid + p
        end
    end
    out.cut = total - paid -- Rundungsreste gehen an das Haus
    return out
end

---------------------------------------------------------------------------
-- Kryptografie: SHA-256 + HMAC (pure Lua 5.4) fuer Dokument-Stempel,
-- Seriennummern und Signoff-Tokens.
---------------------------------------------------------------------------
RM.Crypto = {}

local K256 = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function rrot(x, n)
    return ((x >> n) | (x << (32 - n))) & 0xffffffff
end

local function sha256raw(msg)
    local H = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
    local ml = #msg
    msg = msg .. '\128' .. string.rep('\0', (55 - ml) % 64) .. string.pack('>I8', ml * 8)
    local w = {}
    for chunk = 1, #msg, 64 do
        for i = 0, 15 do
            w[i] = string.unpack('>I4', msg, chunk + i * 4)
        end
        for i = 16, 63 do
            local w15, w2 = w[i - 15], w[i - 2]
            local s0 = rrot(w15, 7) ~ rrot(w15, 18) ~ (w15 >> 3)
            local s1 = rrot(w2, 17) ~ rrot(w2, 19) ~ (w2 >> 10)
            w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff
        end
        local a, b, c, d, e, f, g, h = H[1], H[2], H[3], H[4], H[5], H[6], H[7], H[8]
        for i = 0, 63 do
            local S1 = rrot(e, 6) ~ rrot(e, 11) ~ rrot(e, 25)
            local ch = (e & f) ~ ((~e) & g)
            local t1 = (h + S1 + ch + K256[i + 1] + w[i]) & 0xffffffff
            local S0 = rrot(a, 2) ~ rrot(a, 13) ~ rrot(a, 22)
            local maj = (a & b) ~ (a & c) ~ (b & c)
            local t2 = (S0 + maj) & 0xffffffff
            h, g, f, e, d, c, b, a = g, f, e, (d + t1) & 0xffffffff, c, b, a, (t1 + t2) & 0xffffffff
        end
        H[1] = (H[1] + a) & 0xffffffff
        H[2] = (H[2] + b) & 0xffffffff
        H[3] = (H[3] + c) & 0xffffffff
        H[4] = (H[4] + d) & 0xffffffff
        H[5] = (H[5] + e) & 0xffffffff
        H[6] = (H[6] + f) & 0xffffffff
        H[7] = (H[7] + g) & 0xffffffff
        H[8] = (H[8] + h) & 0xffffffff
    end
    return string.pack('>I4I4I4I4I4I4I4I4', H[1], H[2], H[3], H[4], H[5], H[6], H[7], H[8])
end

local function toHex(bin)
    return (bin:gsub('.', function(c) return ('%02x'):format(c:byte()) end))
end

function RM.Crypto.Sha256(msg)
    return toHex(sha256raw(tostring(msg)))
end

function RM.Crypto.Hmac(key, msg)
    key = tostring(key)
    if #key > 64 then key = sha256raw(key) end
    key = key .. string.rep('\0', 64 - #key)
    local okey = key:gsub('.', function(c) return string.char(c:byte() ~ 0x5c) end)
    local ikey = key:gsub('.', function(c) return string.char(c:byte() ~ 0x36) end)
    return toHex(sha256raw(okey .. sha256raw(ikey .. tostring(msg))))
end

local tokenCounter = 0
--- Zufaelliges, nicht vorhersagbares Token (hex, Laenge 32)
function RM.Crypto.Token()
    tokenCounter = tokenCounter + 1
    local seed = table.concat({
        tostring(math.random(0, 0x7fffffff)), tostring(math.random(0, 0x7fffffff)),
        tostring(tokenCounter), tostring(RM.IsServer and os.clock() or GetGameTimer()),
        tostring({}):sub(8)
    }, ':')
    return RM.Crypto.Sha256(seed):sub(1, 32)
end

--- Prueft ein Siegel-Geheimnis (Convar) auf Mindestlaenge, Platzhaltertext und zu wenig Abwechslung.
--- Rueckgabe: true oder false, Grund ('too_short' | 'placeholder' | 'low_entropy')
function RM.Crypto.CheckSecret(s, minLen)
    if type(s) ~= 'string' or #s < (minLen or 32) then return false, 'too_short' end
    -- Spitze Klammern stehen nur in Vorlagen ("<Ausgabe von openssl ...>"), nie in einem Zufallswert
    if s:find('[<>]') then return false, 'placeholder' end
    local up = s:upper()
    for _, p in ipairs({ 'HIER-MINDESTENS', 'ZUFAELLIGE-ZEICHEN', 'CHANGEME', 'CHANGE_ME', 'GEHEIM', 'SECRET', 'PASSWORD', 'PASSWORT',
        'OPENSSL', 'AUSGABE', 'BEISPIEL', 'EXAMPLE' }) do
        if up:find(p, 1, true) then return false, 'placeholder' end
    end
    local seen, distinct = {}, 0
    for i = 1, #s do
        local c = s:sub(i, i)
        if not seen[c] then seen[c] = true distinct = distinct + 1 end
    end
    if distinct < 10 then return false, 'low_entropy' end
    return true
end

--- Zeitkonstanter String-Vergleich fuer Tokens/Signaturen
function RM.Crypto.Equals(a, b)
    if type(a) ~= 'string' or type(b) ~= 'string' or #a ~= #b then return false end
    local diff = 0
    for i = 1, #a do diff = diff | (a:byte(i) ~ b:byte(i)) end
    return diff == 0
end

return RM
