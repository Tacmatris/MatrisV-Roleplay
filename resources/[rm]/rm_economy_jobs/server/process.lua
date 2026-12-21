--[[
    rm_economy_jobs :: server/process.lua
    Verarbeitung an Stationen (Saegewerk, Schmelze, Muehle): Zutaten werden VOR der Arbeit entnommen
    (keine Doppelverwendung), bei Abbruch zurueckgegeben; Erzeugnis erst nach Ablauf der Zeit.
]]

local V = Eco
local C = Config
local L = EcoLogic
local P = C.Processing

local function requireStation(src, id)
    local s = V.FindById(P.Stations, id)
    if not s then return nil, 'invalid_input' end
    if not V.Near(src, s.coords, 2.5) then return nil, 'too_far' end
    if not V.Has(src, s.cap, { job = s.job, coords = s.coords }) then return nil, 'no_capability' end
    return s
end

local function stationView(src, s)
    local recipes = {}
    for key, r in pairs(s.recipes) do
        local inputs = {}
        for item, n in pairs(r.inputs) do inputs[#inputs + 1] = { item = item, label = V.ItemLabel(item), need = n, have = V.Count(src, item) } end
        table.sort(inputs, function(a, b) return a.label < b.label end)
        recipes[#recipes + 1] = {
            key = key, label = r.label, seconds = r.seconds, inputs = inputs,
            output = { item = r.output.item, label = V.ItemLabel(r.output.item), count = r.output.count },
            max = L.MaxBatches(r, function(item) return V.Count(src, item) end, P.MaxSeconds),
        }
    end
    table.sort(recipes, function(a, b) return a.label < b.label end)
    return { id = s.id, label = s.label, job = s.job, jobLabel = V.JobLabel(s.job), recipes = recipes, maxSeconds = P.MaxSeconds }
end

V.Callback('stationOpen', function(src, id)
    local s, why = requireStation(src, id)
    if not s then return false, why end
    return true, stationView(src, s)
end, { rate = 6, window = 10000 })

V.Callback('process', function(src, id, recipeKey, batchesArg)
    local s, why = requireStation(src, id)
    if not s then return false, why end
    local r = type(recipeKey) == 'string' and s.recipes[recipeKey]
    if not r then return false, 'invalid_input' end
    local want = L.Count(batchesArg, 1, 100)
    if not want then return false, 'invalid_amount' end
    local n = math.min(want, L.MaxBatches(r, function(item) return V.Count(src, item) end, P.MaxSeconds))
    if n < 1 then return false, 'missing_items' end
    local outCount = r.output.count * n
    if V.Busy[src] then return false, 'busy' end
    local okU, whyU = V.Use(src, s.cap, { job = s.job, coords = s.coords })
    if not okU then return false, whyU end
    local okTake, taken = V.TakeInputs(src, r.inputs, n, 'eco_process:' .. recipeKey)
    if not okTake then return false, taken end
    local okT, whyT = V.Timed(src, { seconds = r.seconds * n, label = ('%s (%dx)'):format(r.label, n), anim = s.anim, radius = 2.0 })
    if not okT then
        V.ReturnItems(src, taken, 'eco_process_abort')
        return false, whyT
    end
    if not V.GiveItem(src, r.output.item, outCount, 'eco_process:' .. recipeKey) then
        V.ReturnItems(src, taken, 'eco_process_full')
        return false, 'cannot_carry'
    end
    local view = stationView(src, s)
    view.result = { label = V.ItemLabel(r.output.item), count = outCount }
    return true, view
end, { rate = 3, window = 5000 })
