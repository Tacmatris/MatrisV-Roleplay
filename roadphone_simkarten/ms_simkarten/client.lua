local function melden(ok, text)
    lib.notify({ title = 'SIM-Karten', description = text, type = ok and 'success' or 'error' })
end

local function absenden(aktion, wert)
    local ok, text = lib.callback.await('ms_simkarten:kaufen', false, aktion, wert)
    melden(ok, text or 'Das hat nicht geklappt.')
end

local function wunschnummer()
    local c = Config.Wunschnummer
    local eingabe = lib.inputDialog('Nummer ändern', {
        {
            type = 'input',
            label = 'Neue Nummer',
            description = ('%d bis %d Ziffern, kostet %d $. Die alte Nummer ist danach weg.')
                :format(c.minStellen, c.maxStellen, c.preis),
            required = true,
            min = c.minStellen,
            max = c.maxStellen,
        },
    })
    if eingabe then absenden('nummer', eingabe[1]) end
end

local function guthaben()
    local c = Config.Guthaben
    local eingabe = lib.inputDialog('Guthaben kaufen', {
        {
            type = 'number',
            label = 'Menge',
            description = ('%s $ pro Guthaben'):format(c.preisProCredit),
            required = true,
            min = 1,
            max = c.maxProKauf,
        },
    })
    if eingabe then absenden('guthaben', eingabe[1]) end
end

local function unendlich()
    local antwort = lib.alertDialog({
        header = 'Unendlich Guthaben',
        content = ('Einmalig %d $. Gilt dauerhaft für die SIM, die gerade aktiv ist.'):format(Config.Unendlich.preis),
        centered = true,
        cancel = true,
        labels = { confirm = 'Kaufen', cancel = 'Abbrechen' },
    })
    if antwort == 'confirm' then absenden('unendlich') end
end

local optionen = {}

if Config.Guthaben.aktiv then
    optionen[#optionen + 1] = {
        name = 'ms_simkarten_guthaben', icon = 'fa-solid fa-coins', distance = Config.Abstand,
        label = 'Beliebiges Guthaben kaufen', onSelect = guthaben,
    }
end

if Config.Unendlich.aktiv then
    optionen[#optionen + 1] = {
        name = 'ms_simkarten_unendlich', icon = 'fa-solid fa-infinity', distance = Config.Abstand,
        label = ('Unendlich Guthaben (%d $)'):format(Config.Unendlich.preis), onSelect = unendlich,
    }
end

if Config.Wunschnummer.aktiv then
    optionen[#optionen + 1] = {
        name = 'ms_simkarten_nummer', icon = 'fa-solid fa-hashtag', distance = Config.Abstand,
        label = ('Nummer ändern (%d $)'):format(Config.Wunschnummer.preis), onSelect = wunschnummer,
    }
end

for _, coords in ipairs(Config.Haendler) do
    exports.ox_target:addSphereZone({ coords = coords, radius = 1.5, options = optionen })
end
