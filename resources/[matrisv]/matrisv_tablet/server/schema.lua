-- Legt alle Tabellen beim Start an. Installation und Updates brauchen dadurch kein SQL von Hand.
Schema = { ready = false, waiting = {} }

-- Module warten hier, bis ihre Tabellen da sind
function Schema.onReady(fn)
    if Schema.ready then CreateThread(fn) else Schema.waiting[#Schema.waiting + 1] = fn end
end

local function run(file)
    local sql = LoadResourceFile(GetCurrentResourceName(), file)
    if not sql then return print(('^1[matrisv_tablet] %s fehlt^0'):format(file)) end
    sql = ('\n' .. sql):gsub('\n%-%-[^\n]*', '\n') .. ';'
    for statement in sql:gmatch('(.-);') do
        if statement:find('%S') then
            local ok, err = pcall(MySQL.query.await, statement)
            -- Die Tabelle items gibt es mit ox_inventory nicht unbedingt, das Item steht dort in data/items.lua
            if not ok and not statement:find('`items`') then print(('^1[matrisv_tablet] %s: %s^0'):format(file, err)) end
        end
    end
end

MySQL.ready(function()
    for _, file in ipairs({ 'sql/install.sql', 'sql/events.sql', 'sql/links.sql', 'sql/apps.sql' }) do run(file) end
    Schema.ready = true
    for _, fn in ipairs(Schema.waiting) do CreateThread(fn) end
end)
