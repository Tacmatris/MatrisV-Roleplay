-- Einsatzberichte und Statistik (/einsatzberichte, /einsatzstatistik, auch im Menü von /einsatz)
Reports = {}
local ICONS = { fire = 'fire', bma = 'bell', hazmat = 'biohazard', tech = 'car-burst', other = 'truck' }

local function fetch(op, ...)
    local ok, data = lib.callback.await('ms_firejob:reports', false, op, ...)
    if not ok and data then FW.notify('error', data) end
    return ok and data or nil
end

local function duration(minutes)
    return minutes >= 60 and ('%d h %d min'):format(minutes // 60, minutes % 60) or ('%d min'):format(minutes)
end

local function show(id, page)
    local r = fetch('get', id)
    if not r then return end
    local crew = {}
    for i, c in ipairs(r.crew) do crew[i] = { label = c.name, value = duration(c.minutes) .. (c.rescued > 0 and (', %d gerettet'):format(c.rescued) or '') } end
    local arrival = r.arrival and (', Ankunft nach %d:%02d min'):format(r.arrival // 60, r.arrival % 60) or ''
    local options = {
        { title = r.date, description = ('%s, Dauer %s%s'):format(r.code, duration(r.minutes), arrival), icon = 'clock', readOnly = true },
        { title = ('%d Einsatzkräfte'):format(#crew), description = 'Mit der Maus darüber gehen', icon = 'people-group', readOnly = true, metadata = crew },
        { title = 'Bericht lesen', description = r.author ~= '' and ('von %s'):format(r.author) or 'Noch nichts geschrieben', icon = 'file-lines', disabled = r.text == '', onSelect = function()
            lib.alertDialog({ header = r.title, content = (r.text:gsub('\n', '  \n')), centered = true, size = 'lg', labels = { confirm = 'Schließen' } })
            show(id, page)
        end },
        { title = 'Einsatzort auf der Karte', icon = 'location-dot', onSelect = function() SetNewWaypoint(r.x + 0.0, r.y + 0.0) end },
    }
    if r.result ~= '' then table.insert(options, 2, { title = 'Ergebnis', description = r.result, icon = 'flag-checkered', readOnly = true }) end
    if r.write then
        options[#options + 1] = { title = 'Bericht schreiben', icon = 'pen', onSelect = function()
            local input = lib.inputDialog('Einsatzbericht', { { type = 'textarea', label = 'Lage, Maßnahmen, Besonderheiten', default = r.text, autosize = true, min = 5, max = 14 } })
            if input then FW.request('reports', 'save', id, input[1] or '') end
            show(id, page)
        end }
    end
    lib.registerContext({ id = 'ms_firejob_report', title = r.place ~= '' and ('%s, %s'):format(r.title, r.place) or r.title, menu = 'ms_firejob_reports', options = options })
    lib.showContext('ms_firejob_report')
end

function Reports.open(page)
    page = page or 0
    local data = fetch('list', page)
    if not data then return end
    local options = {}
    for i, r in ipairs(data.rows) do
        options[i] = {
            title = r.title, icon = ICONS[r.kind] or 'truck', arrow = true, description = ('%s%s%s'):format(r.date, r.place ~= '' and ', ' .. r.place or '', r.author == '' and ', Text fehlt' or ''),
            onSelect = function() show(r.id, page) end,
        }
    end
    if #options == 0 then options[1] = { title = 'Noch keine Berichte', description = 'Sie entstehen nach jedem Einsatz von selbst.', icon = 'mug-hot', readOnly = true } end
    if page > 0 then options[#options + 1] = { title = 'Neuere Berichte', icon = 'arrow-left', onSelect = function() Reports.open(page - 1) end } end
    if data.more then options[#options + 1] = { title = 'Ältere Berichte', icon = 'arrow-right', onSelect = function() Reports.open(page + 1) end } end
    lib.registerContext({ id = 'ms_firejob_reports', title = 'Einsatzberichte', options = options })
    lib.showContext('ms_firejob_reports')
end

local PERIODS = { { 7, 'Letzte 7 Tage' }, { 30, 'Letzte 30 Tage' }, { 0, 'Gesamt' } }

function Reports.stats(days)
    local s = fetch('stats', days or 30)
    if not s then return end
    local options = {
        { title = ('%d Einsätze'):format(s.calls), description = ('%d Brände, %d technische Hilfe, %d Gefahrgut, %d BMA'):format(s.fire, s.tech, s.hazmat, s.bma), icon = 'chart-column', readOnly = true },
        { title = s.hasArrival and ('Ankunft im Schnitt nach %d:%02d min'):format(s.arrival // 60, s.arrival % 60) or 'Noch keine Ankunftszeiten', icon = 'stopwatch', readOnly = true },
    }
    for i, c in ipairs(s.crew) do
        options[#options + 1] = {
            title = ('%d. %s'):format(i, c.name), icon = c.me and 'star' or 'user', iconColor = c.me and '#f08c00' or nil, readOnly = true,
            description = ('%d Einsätze, %s, %d Personen gerettet'):format(c.calls, duration(c.minutes), c.rescued),
        }
    end
    local title
    for _, p in ipairs(PERIODS) do
        if p[1] == s.days then title = p[2] else options[#options + 1] = { title = p[2], icon = 'calendar', onSelect = function() Reports.stats(p[1]) end } end
    end
    lib.registerContext({ id = 'ms_firejob_stats', title = ('Statistik: %s'):format(title), options = options })
    lib.showContext('ms_firejob_stats')
end

RegisterCommand('einsatzberichte', function() Reports.open() end, false)
RegisterCommand('einsatzstatistik', function() Reports.stats() end, false)
TriggerEvent('chat:addSuggestion', '/einsatzberichte', 'Feuerwehr: Berichte lesen und schreiben')
TriggerEvent('chat:addSuggestion', '/einsatzstatistik', 'Feuerwehr: Einsätze, Zeiten und gerettete Personen')
