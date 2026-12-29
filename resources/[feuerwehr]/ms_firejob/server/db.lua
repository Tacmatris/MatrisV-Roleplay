-- Zugriff auf oxmysql, ohne es vorauszusetzen. DB.run wartet auf das Ergebnis und gibt nil zurück, wenn etwas schiefging.
DB = {}

function DB.available() return GetResourceState('oxmysql') == 'started' end

-- kind: 'query' = Zeilen, 'insert' = neue ID, 'update' = Anzahl geänderter Zeilen
function DB.run(kind, sql, values)
    if not DB.available() then return nil end
    local p = promise.new()
    local ok, err = pcall(function()
        exports.oxmysql[kind](nil, sql, values or {}, function(result, failure) p:resolve({ result = result, failure = failure }) end, RESOURCE, true)
    end)
    if not ok then p:resolve({ failure = err }) end
    SetTimeout(15000, function() p:resolve({ failure = 'keine Antwort' }) end)
    local answer = Citizen.Await(p)
    if answer.failure then
        print(('^1[ms_firejob] Datenbank: %s^0'):format(answer.failure))
        return nil
    end
    return answer.result
end
