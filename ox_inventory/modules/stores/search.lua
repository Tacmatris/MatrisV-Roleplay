if not lib then return end

---Suche nach Namen mit Trefferliste: erst tippen, dann mit Bild anklicken.
local Search = {}

local Stores = require 'modules.stores.shared'
local Items = require 'modules.items.client'

local MAX_HITS = 60

---@class SearchEntry
---@field label string
---@field description? string
---@field icon? string
---@field first? boolean steht ohne Suchwort oben
---@field text string normalisiert, darin wird gesucht
---@field name string normalisiert, der Name selbst
---@field value any

local LETTERS = { ['ä'] = 'ae', ['ö'] = 'oe', ['ü'] = 'ue', ['Ä'] = 'ae', ['Ö'] = 'oe', ['Ü'] = 'ue', ['ß'] = 'ss', ['é'] = 'e', ['è'] = 'e' }

---Manche Item-Namen sind nicht als UTF-8 gespeichert, ihre Umlaute waeren sonst kaputt.
---@param text string
---@return string
local function readable(text)
	if utf8.len(text) then return text end

	return (text:gsub('[\128-\255]', function(char) return utf8.char(char:byte()) end))
end

---Gross und klein, Umlaute, Binde- und Unterstriche sind bei der Suche egal.
---@param text string
---@return string
function Search.normalize(text)
	for from, to in pairs(LETTERS) do text = text:gsub(from, to) end

	text = text:lower():gsub('[^%w]+', ' '):gsub('^ +', ''):gsub(' +$', '')

	return text
end

---@param label string
---@param value any
---@param extra string? weitere Suchwoerter
---@return SearchEntry
function Search.entry(label, value, extra)
	label = readable(label)

	local name = Search.normalize(label)

	return { label = label, value = value, name = name, text = extra and ('%s %s'):format(name, Search.normalize(extra)) or name }
end

---@param entries SearchEntry[]
---@param query string
---@return SearchEntry[] hits beste zuerst
function Search.find(entries, query)
	local words, hits, score = {}, {}, {}

	query = Search.normalize(query)

	for word in query:gmatch('%S+') do words[#words + 1] = word end

	for i = 1, #entries do
		local entry = entries[i]
		local fits = true

		for w = 1, #words do
			if not entry.text:find(words[w], 1, true) then
				fits = false
				break
			end
		end

		if fits then
			hits[#hits + 1] = entry

			if #words == 0 then
				score[entry] = entry.first and 0 or 1
			else
				local name, text, word = ' ' .. entry.name, ' ' .. entry.text, words[1]
				local rank = 8

				if entry.name == query then
					rank = 0
				elseif entry.name:sub(1, #query) == query then
					rank = 2
				elseif name:find(' ' .. word, 1, true) then
					rank = 4
				elseif text:find(' ' .. word, 1, true) then
					rank = 5
				elseif name:find(word, 1, true) then
					rank = 6
				end

				-- Was es in den Laeden schon gibt, steht vorn
				score[entry] = rank + (entry.first and 0 or 10)
			end
		end
	end

	table.sort(hits, function(a, b)
		if score[a] ~= score[b] then return score[a] < score[b] end
		if a.label ~= b.label then return a.label < b.label end

		return (a.description or '') < (b.description or '')
	end)

	return hits
end

---Trefferliste zeigen und warten, bis etwas angeklickt wird.
---@param title string
---@param hits SearchEntry[]
---@return SearchEntry | 'again' | nil
local function choose(title, hits)
	local id = 'ox_inventory_store_search'
	local done, result = false, nil
	local options = {
		{
			title = 'Neu suchen', icon = 'magnifying-glass',
			description = #hits == 0 and 'Nichts gefunden.' or #hits > MAX_HITS and ('%d von %d Treffern. Schreib mehr vom Namen.'):format(MAX_HITS, #hits) or nil,
			onSelect = function() done, result = true, 'again' end,
		},
	}

	for i = 1, math.min(#hits, MAX_HITS) do
		local hit = hits[i]

		options[#options + 1] = { title = hit.label, description = hit.description, icon = hit.icon, onSelect = function() done, result = true, hit end }
	end

	lib.registerContext({ id = id, title = title, options = options, onExit = function() done = true end })
	lib.showContext(id)

	while not done do
		Wait(50)

		-- Ein anderes Script hat das Menue ersetzt
		if not done and lib.getOpenContextMenu() ~= id then
			Wait(100)
			break
		end
	end

	return result
end

---@param title string
---@param entries SearchEntry[]
---@param options { label: string, placeholder?: string, direct?: fun(query: string): any }? direct = Eingabe passt genau, zum Beispiel ein Model-Name
---@return any value nil = abgebrochen
function Search.pick(title, entries, options)
	while true do
		local input = lib.inputDialog(title, {
			{ type = 'input', label = options?.label or 'Name', placeholder = options?.placeholder or 'z.B. Cola', description = 'Ein Teil des Namens reicht. Leer lassen zeigt alles.', icon = 'magnifying-glass' },
		})

		if not input then return end

		local query = type(input[1]) == 'string' and input[1] or ''
		local direct = options?.direct and query ~= '' and options.direct(query)

		if direct then return direct end

		local hits = Search.find(entries, query)
		local hit = choose(title, hits)

		if hit ~= 'again' then return hit and hit.value or nil end
	end
end

---@param name string
---@return string
local function imageOf(name)
	local image = Items[name]?.client?.image

	if image and image:find('://') then return image end

	return ('%s/%s'):format(client.imagepath, image or name .. '.png')
end

Search.imageOf = imageOf

---@param name string
---@return string
function Search.wordsFor(name)
	return ('%s %s'):format(name, Stores.cfg.searchWords[name] or '')
end

---Alle Items, die mit Preis zuerst.
---@param value fun(name: string): any
---@param store table? nur die Ware aus diesem Spielerladen
---@return SearchEntry[]
function Search.items(value, store)
	local entries = {}

	for name, item in pairs(Items) do
		if type(item) == 'table' and item.label and (not store or Stores.product(name, store)) then
			local product = Stores.product(name, store)
			local entry = Search.entry(item.label, value(name), Search.wordsFor(name))

			entry.description = store and ('%d $, %d im Lager'):format(product.price, Stores.stock(store, name)) or product and ('%d $'):format(product.price) or 'Noch ohne Preis'
			entry.icon = imageOf(name)
			entry.first = product ~= nil
			entries[#entries + 1] = entry
		end
	end

	return entries
end

---Ware nach Namen aussuchen.
---@param title string
---@param store table?
---@return string? item
function Search.item(title, store)
	return Search.pick(title, Search.items(function(name) return name end, store))
end

return Search
