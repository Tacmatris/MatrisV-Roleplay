-- Verbindet matris_shirts mit illenium-appearance.
-- Laeuft NICHT in dieser Resource, sondern in illenium-appearance. Dort in der fxmanifest.lua als
-- letzte Zeile in client_scripts eintragen:
--     "@matris_shirts/integration/illenium.lua",

if not Config or GetCurrentResourceName() == 'matris_shirts' then return end

local COLLECTION <const> = 'matris_shirts'
local COMPONENT_TOP <const> = 11

-- Koerper (Komponente 3) je Modell. Falls Haut durchs Hemd schaut, hier aendern.
local ARMS <const> = {
    [0] = 15, -- offen, neue Designs
    [1] = 0,  -- geschlossen, neue Designs
    [2] = 15, -- offen, Originale
    [3] = 0,  -- geschlossen, Originale
}

if not Config.ClothingGroups or not Config.AutoArmsOverrides then
    print('[matris_shirts] Diese illenium-appearance-Version kennt keine Kleidungsgruppen (erst ab 6.0). ' ..
        'Die Hemden stehen am Ende der Jackenliste, der Koerper muss von Hand gewaehlt werden.')
    return
end

-- Eigene Bereiche im Kleidungsmenue. Die Nummern gelten innerhalb der Kollektion und bleiben
-- gueltig, wenn andere Kleidungspakete dazukommen.
local groups = Config.ClothingGroups
groups[#groups + 1] = { label = 'Miami & Hawaii Hemden', component = COMPONENT_TOP, collection = COLLECTION, male = { 0, 1 } }
groups[#groups + 1] = { label = 'Cayo Perico Hemden', component = COMPONENT_TOP, collection = COLLECTION, male = { 2, 3 } }

-- Passender Koerper zum Hemd. Die globale ID steht erst im Spiel fest, deshalb wird sie beim
-- Nachschlagen aufgeloest. Eigene Eintraege in Config.AutoArmsOverrides.male haben Vorrang.
local male = Config.AutoArmsOverrides.male or {}
Config.AutoArmsOverrides.male = setmetatable(male, {
    __index = function(_, drawable)
        if type(drawable) ~= 'number' then return end
        for index, arms in pairs(ARMS) do
            if GetPedDrawableGlobalIndexFromCollection(PlayerPedId(), COMPONENT_TOP, COLLECTION, index) == drawable then
                return arms
            end
        end
    end
})
