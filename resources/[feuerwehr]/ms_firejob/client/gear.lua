-- Kleidung, Atemschutz und Verseuchung auf der Seite des Trägers
Gear = {}
local state = {}
local zone = false      -- steht gerade in einer Gefahrgutzone (client/missions.lua)

function Gear.suit() return state.suit end
function Gear.hasAir() return state.pa ~= nil and state.pa.bar > 0 end
function Gear.setZone(value) zone = value end

local function sex()
    return GetEntityModel(cache.ped) == joaat('mp_f_freemode_01') and 'female' or 'male'
end

local function isFreemode()
    local model = GetEntityModel(cache.ped)
    return model == joaat('mp_m_freemode_01') or model == joaat('mp_f_freemode_01')
end

-- Eigene Kleidung merken und zurückgeben. mask getrennt, damit Atemschutz und Kleidung unabhängig bleiben.
local civil, mask

local function wear(outfit)
    civil = civil or { components = {}, props = {} }
    for id, v in pairs(outfit.components or {}) do
        civil.components[id] = civil.components[id] or { GetPedDrawableVariation(cache.ped, id), GetPedTextureVariation(cache.ped, id) }
        SetPedComponentVariation(cache.ped, id, v[1], v[2], 0)
    end
    for id, v in pairs(outfit.props or {}) do
        civil.props[id] = civil.props[id] or { GetPedPropIndex(cache.ped, id), GetPedPropTextureIndex(cache.ped, id) }
        SetPedPropIndex(cache.ped, id, v[1], v[2], true)
    end
end

local function undress()
    if not civil then return end
    for id, v in pairs(civil.components) do SetPedComponentVariation(cache.ped, id, v[1], v[2], 0) end
    for id, v in pairs(civil.props) do
        if v[1] == -1 then ClearPedProp(cache.ped, id) else SetPedPropIndex(cache.ped, id, v[1], v[2], true) end
    end
    civil = nil
end

RegisterNetEvent('ms_firejob:outfit', function(name)
    if Config.OnOutfit(name or 'civil', name ~= nil) or not isFreemode() then return end
    undress()
    if name and Config.Outfits[name] then wear(Config.Outfits[name][sex()]) end
end)

local function setMask(on)
    local cfg = Config.ScbaMask and Config.ScbaMask[sex()]
    if not cfg or not isFreemode() then return end
    if on and not mask then
        mask = { GetPedDrawableVariation(cache.ped, 1), GetPedTextureVariation(cache.ped, 1) }
        SetPedComponentVariation(cache.ped, 1, cfg[1], cfg[2], 0)
    elseif not on and mask then
        SetPedComponentVariation(cache.ped, 1, mask[1], mask[2], 0)
        mask = nil
    end
end

RegisterNetEvent('ms_firejob:gear', function(new)
    local had = state.pa ~= nil
    state = new
    if (new.pa ~= nil) ~= had then setMask(new.pa ~= nil) end
    if new.pa then Hud.air(new.pa.bar, new.pa.full) else Hud.air(nil) end
end)

RegisterNetEvent('ms_firejob:air', function(bar)
    if not state.pa then return end
    state.pa.bar = bar
    Hud.air(bar, state.pa.full)
end)

-- Leere Flasche und Gefahrstoff
CreateThread(function()
    local warned = 0
    while true do
        Wait(1000)
        if (state.pa or state.contaminated or zone) and not IsEntityDead(cache.ped) then
            local health, damage = GetEntityHealth(cache.ped), 0
            if state.pa and state.pa.bar <= 0 then damage = damage + Config.PA.emptyDamage end
            if zone and (state.suit ~= 'abc' or not Gear.hasAir()) then
                damage = damage + Config.Scenarios.contaminationDamage * 2
            elseif state.contaminated and state.suit ~= 'abc' and health > 120 then
                damage = damage + Config.Scenarios.contaminationDamage      -- außerhalb der Zone nicht tödlich
            end
            if damage > 0 then
                ApplyDamageToPed(cache.ped, damage, false)
                if GetGameTimer() - warned > 15000 then
                    warned = GetGameTimer()
                    Hud.sound('cough')
                    if state.contaminated then FW.notify('error', 'Du bist verseucht! Geh zum Dekontaminations-Zelt.') end
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    setMask(false)
    undress()
end)
