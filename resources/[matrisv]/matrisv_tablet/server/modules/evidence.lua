-- MDT der Polizei: Beweise und Fälle aus ms_police. Ohne das Script fehlen nur die beiden Reiter.
Proof = {}
local DENIED = 'Dafür hast du keine Berechtigung.'

function Proof.ready() return GetResourceState('ms_police') == 'started' end

local function police(ctx)
    local job = Lib.worker(ctx)
    return job and Lib.kind(job.name) == 'police' and Proof.ready()
end

-- Nummern reisen als Text, wie überall im MDT
local function entry(e)
    e.id = tostring(e.id)
    if e.case then e.case.id = tostring(e.case.id) end
    return e
end
local function entries(list)
    for _, e in ipairs(list or {}) do entry(e) end
    return list or {}
end

local function item(id)
    local e = exports.ms_police:EvidenceGet(id)
    if not e then return nil end
    entry(e)
    entries(e.hits)
    -- Der Identifier bleibt auf dem Server, die Oberfläche bekommt das Kürzel der Akte
    for i, p in ipairs(e.persons) do e.persons[i] = { id = Persons.token(p.identifier), name = p.name } end
    return e
end

local function case(id)
    local c = exports.ms_police:CaseGet(id)
    if not c then return nil end
    c.id = tostring(c.id)
    entries(c.evidence)
    return c
end

-- Beweise zur Personenakte. nil, solange die Person nicht erkennungsdienstlich erfasst ist.
function Proof.person(identifier)
    if not Proof.ready() then return nil end
    local ok, list = pcall(function() return exports.ms_police:PersonEvidence(identifier) end)
    return ok and list and entries(list) or nil
end

local function register(name, fn)
    Router.register(name, { ownerOnly = true }, function(ctx, p)
        if not police(ctx) then return Util.fail(DENIED) end
        return fn(ctx, p)
    end)
end

register('mdt:evidence', function(_, p)
    return { list = entries(exports.ms_police:EvidenceList(Lib.line(p.q, 60))) }
end)

register('mdt:evidenceItem', function(_, p)
    local e = item(Lib.id(p) or 0)
    return e and { item = e } or Util.fail('Diesen Beweis gibt es nicht mehr.')
end)

register('mdt:evidenceCase', function(_, p)
    local id, target = Lib.id(p), p.case and Lib.id({ id = p.case })
    if not id or p.case and not target or not exports.ms_police:CaseAssign(id, target) then return Util.fail('Beweis oder Fall gibt es nicht mehr.') end
    return { item = item(id) }
end)

register('mdt:cases', function()
    local list = exports.ms_police:CaseList()
    for _, c in ipairs(list) do c.id = tostring(c.id) end
    return { list = list }
end)

register('mdt:case', function(_, p)
    local c = case(Lib.id(p) or 0)
    return c and { case = c } or Util.fail('Diesen Fall gibt es nicht mehr.')
end)

register('mdt:caseSave', function(ctx, p)
    local title, id = Lib.line(p.title, 100), nil
    if title == '' then return Util.fail('Der Titel fehlt.') end
    if p.id then
        id = Lib.id(p)
        if not id or not exports.ms_police:CaseGet(id) then return Util.fail('Diesen Fall gibt es nicht mehr.') end
    end
    id = exports.ms_police:CaseSave(id, title, Util.trim(Util.text(p.note, 2000)), p.closed == true, Lib.name(ctx.owner))
    return { case = case(id) }
end)
