-- Personen für Oberflächen anderer Spieler. Statt des Identifiers (enthält die Rockstar-Lizenz) reist ein Kürzel.
Persons = {}
local byToken, byId = {}, {}

function Persons.token(identifier)
    if byId[identifier] then return byId[identifier] end
    local h = 5381
    for i = 1, #identifier do h = (h * 33 + identifier:byte(i)) & 0xFFFFFFFF end
    local t = ('p%08x'):format(h)
    while byToken[t] do t = t .. 'x' end
    byToken[t], byId[identifier] = identifier, t
    return t
end

function Persons.find(token) return type(token) == 'string' and byToken[token] or nil end

-- Sichtbare Ausweisnummer: ssn aus der Datenbank oder die Seriennummer des Tablets
function Persons.number(u, serial)
    if u.ssn then return tostring(u.ssn) end
    serial = serial or MySQL.scalar.await('SELECT serial FROM matrisv_tablets WHERE owner = ?', { u.identifier })
    return serial and 'SA-' .. serial:sub(4):gsub('%-', '') or 'Ohne Nummer'
end
