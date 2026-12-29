-- Lackierung der StreetKing. Zonen: tank (Primaerfarbe), blech (Schutzbleche + Seitendeckel, Sekundaerfarbe), rahmen, sitz, felgen, perl (Perlglanz).
-- Aufruf im Spiel:  /sklack <zone> <farbe | #RRGGBB | GTA-Farbnummer> [normal|metallic|perl|matt|metall|chrom]
-- Aus anderen Ressourcen (Client):  exports.streetking:SetPaint(fahrzeug, 'tank', '#1C4C8C', 'metallic')
local MODEL = `streetking`

-- GTA-Farbnummer und der dazugehoerige RGB-Ton fuer freie Farben
local COLORS = {
    schwarz = { 0, 13, 17, 22 }, weiss = { 111, 240, 240, 240 }, silber = { 4, 156, 160, 164 }, grau = { 7, 78, 82, 86 },
    rot = { 28, 176, 18, 14 }, dunkelrot = { 33, 92, 10, 12 }, billardgruen = { 53, 14, 72, 44 }, gruen = { 55, 60, 140, 40 },
    blau = { 64, 20, 66, 140 }, himmelblau = { 70, 22, 128, 190 }, gelb = { 88, 240, 190, 24 }, orange = { 38, 224, 92, 16 },
    braun = { 96, 58, 34, 22 }, beige = { 107, 214, 200, 168 }, rosa = { 135, 230, 96, 152 }, lila = { 145, 92, 40, 130 },
    chrom = { 120, 200, 204, 208 }, gold = { 158, 190, 150, 70 },
}
-- Die Lackart steckt bei GTA in der Farbnummer; der RGB-Ton wird darueber gelegt.
local ALIAS = { deckel = 'blech', seitendeckel = 'blech', schutzblech = 'blech', schutzbleche = 'blech', bank = 'sitz', sitzbank = 'sitz' }
local FINISH = { normal = 15, metallic = 0, perl = 0, matt = 12, metall = 118, chrom = 120 }

local function parse(c)
    c = tostring(c or ''):lower()
    local k = COLORS[c]
    if k then return k[1], k[2], k[3], k[4] end
    local r, g, b = c:match('^#?(%x%x)(%x%x)(%x%x)$')
    if r then return nil, tonumber(r, 16), tonumber(g, 16), tonumber(b, 16) end
    local n = tonumber(c)
    if n and n == math.floor(n) and n >= 0 and n <= 161 then return n end
end

-- naechstliegende Farbnummer fuer Zonen, die GTA nicht frei einfaerben kann
local function closest(r, g, b)
    local best, dist = 0, math.huge
    for _, c in pairs(COLORS) do
        local d = (c[2] - r) ^ 2 + (c[3] - g) ^ 2 + (c[4] - b) ^ 2
        if c[1] ~= 120 and d < dist then best, dist = c[1], d end
    end
    return best
end

local function setPaint(veh, zone, color, finish)
    zone = tostring(zone):lower()
    zone = ALIAS[zone] or zone
    if not DoesEntityExist(veh) or GetEntityModel(veh) ~= MODEL then return false, 'Das ist keine StreetKing.' end
    local idx, r, g, b = parse(color)
    if not idx and not r then return false, 'Unbekannte Farbe: ' .. tostring(color) end
    local base = nil
    if finish then
        finish = tostring(finish):lower()
        base = FINISH[finish]
        if not base then return false, 'Unbekannte Lackart: ' .. finish end
        if not r then return false, 'Eine Lackart braucht einen Farbnamen oder #RRGGBB.' end
    end
    if not NetworkHasControlOfEntity(veh) then
        local till = GetGameTimer() + 1500
        NetworkRequestControlOfEntity(veh)
        while not NetworkHasControlOfEntity(veh) and GetGameTimer() < till do Wait(20) end
        if not NetworkHasControlOfEntity(veh) then return false, 'Keine Kontrolle ueber das Fahrzeug.' end
    end
    SetVehicleModKit(veh, 0)
    local pearl, wheel = GetVehicleExtraColours(veh)
    local c1, c2 = GetVehicleColours(veh)
    if zone == 'tank' or zone == 'blech' then
        local first = zone == 'tank'
        local num = base or idx or (first and c1 or c2)
        if first then
            ClearVehicleCustomPrimaryColour(veh)
            SetVehicleColours(veh, num, c2)
        else
            ClearVehicleCustomSecondaryColour(veh)
            SetVehicleColours(veh, c1, num)
        end
        if base or not idx then
            local set = first and SetVehicleCustomPrimaryColour or SetVehicleCustomSecondaryColour
            set(veh, r, g, b)
        end
        -- Perlglanz folgt der Tankfarbe, sonst schimmert der alte Ton durch
        if first or finish == 'perl' then pearl = idx or closest(r, g, b) end
        SetVehicleExtraColours(veh, pearl, wheel)
    else
        idx = idx or closest(r, g, b)
        if zone == 'rahmen' then SetVehicleDashboardColour(veh, idx)
        elseif zone == 'sitz' then SetVehicleInteriorColour(veh, idx)
        elseif zone == 'felgen' then SetVehicleExtraColours(veh, pearl, idx)
        elseif zone == 'perl' then SetVehicleExtraColours(veh, idx, wheel)
        else return false, 'Unbekannte Zone: ' .. tostring(zone) end
    end
    return true
end
exports('SetPaint', setPaint)

local function say(t)
    TriggerEvent('chat:addMessage', { color = { 200, 60, 50 }, args = { 'StreetKing', t } })
end

RegisterNetEvent('streetking:paint', function(zone, color, finish)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, true)
    if veh == 0 or #(GetEntityCoords(veh) - GetEntityCoords(ped)) > 6.0 then
        return say('Setz dich auf die StreetKing oder stell dich daneben.')
    end
    if not zone or not color then
        local n = {}
        for k in pairs(COLORS) do n[#n + 1] = k end
        table.sort(n)
        say('/sklack <tank|blech|rahmen|sitz|felgen|perl> <farbe|#RRGGBB|0-161> [normal|metallic|perl|matt|metall|chrom]')
        return say('Farben: ' .. table.concat(n, ', '))
    end
    local ok, err = setPaint(veh, zone, color, finish)
    say(ok and ('Lackiert: %s in %s%s'):format(zone, color, finish and ' (' .. finish .. ')' or '') or err)
end)
