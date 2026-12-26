-- Alle Pruefungen und Preise laufen hier auf dem Server, der Client schickt nur Wuensche.

local UNENDLICH = 999999999        -- Stand nach dem Kauf
local UNENDLICH_AB = 900000000     -- ab hier gilt eine SIM als unendlich
local beschaeftigt = {}

local FEHLER = {
    simcard_disabled = 'Das SIM-System ist ausgeschaltet.',
    no_active_sim = 'In deinem Handy ist keine SIM aktiv.',
    no_phone = 'Du hast kein Handy dabei.',
    inventory_full = 'Du brauchst einen freien Platz im Inventar.',
    number_in_use = 'Diese Nummer ist schon vergeben.',
    number_reserved = 'Diese Nummer kann nicht vergeben werden.',
    invalid_number = 'Diese Nummer ist ungültig.',
}

local function fehlertext(ergebnis)
    return FEHLER[ergebnis and ergebnis.error or ''] or 'Das hat nicht geklappt. Du hast nichts bezahlt.'
end

-- Export von RoadPhone aufrufen, ohne dass ein Fehler dort die Rueckzahlung verhindert
local function phone(name, ...)
    local args = table.pack(...)
    local ok, ergebnis = pcall(function()
        return exports.roadphone[name](nil, table.unpack(args, 1, args.n))
    end)
    if not ok then
        print(('^1[ms_simkarten] %s: %s^7'):format(name, tostring(ergebnis)))
        return nil
    end
    return ergebnis
end

-- ---------------------------------------------------------------- Geld

local function bankkonto(src)
    if GetResourceState('es_extended') == 'started' then
        local spieler = exports.es_extended:getSharedObject().GetPlayerFromId(src)
        if not spieler then return end
        return {
            stand = function() return spieler.getAccount('bank').money end,
            weg = function(n) spieler.removeAccountMoney('bank', n, 'SIM-Karte') return true end,
            dazu = function(n) spieler.addAccountMoney('bank', n, 'SIM-Karte') end,
        }
    end

    local spieler
    if GetResourceState('qbx_core') == 'started' then
        spieler = exports.qbx_core:GetPlayer(src)
    elseif GetResourceState('qb-core') == 'started' then
        spieler = exports['qb-core']:GetCoreObject().Functions.GetPlayer(src)
    end
    if not spieler then return end
    return {
        stand = function() return spieler.PlayerData.money.bank end,
        weg = function(n) return spieler.Functions.RemoveMoney('bank', n, 'SIM-Karte') end,
        dazu = function(n) spieler.Functions.AddMoney('bank', n, 'SIM-Karte') end,
    }
end

local function bezahlen(src, preis)
    if preis <= 0 then return true end
    if Config.Zahlung == 'bank' then
        local konto = bankkonto(src)
        return konto ~= nil and konto.stand() >= preis and konto.weg(preis) == true
    end
    if exports.ox_inventory:GetItemCount(src, 'money') < preis then return false end
    return (exports.ox_inventory:RemoveItem(src, 'money', preis)) == true
end

local function erstatten(src, preis)
    if preis <= 0 then return end
    if Config.Zahlung == 'bank' then
        local konto = bankkonto(src)
        if konto then konto.dazu(preis) end
    else
        exports.ox_inventory:AddItem(src, 'money', preis)
    end
end

-- ---------------------------------------------------------------- Aktionen

local function aktiveSim(src)
    local karten = phone('getSimCards', src)
    local sim = karten and karten.activeSim and karten.inserted and karten.inserted[karten.activeSim]
    return sim or nil
end

local function aufladen(src, sim, menge, preis)
    if not bezahlen(src, preis) then return false, ('Du brauchst %d $.'):format(preis) end

    local ergebnis = phone('addSimCredits', src, menge, sim.sim_number)
    if not ergebnis or not ergebnis.ok then
        erstatten(src, preis)
        return false, fehlertext(ergebnis)
    end
    return true
end

local Aktionen = {}

function Aktionen.guthaben(src, menge)
    local c = Config.Guthaben
    menge = math.tointeger(tonumber(menge))
    if not c.aktiv or not menge or menge < 1 or menge > c.maxProKauf then return false, 'Ungültige Menge.' end

    local sim = aktiveSim(src)
    if not sim then return false, FEHLER.no_active_sim end
    if (tonumber(sim.sim_credits) or 0) >= UNENDLICH_AB then return false, 'Diese SIM hat schon unendlich Guthaben.' end

    local ok, text = aufladen(src, sim, menge, math.ceil(menge * c.preisProCredit))
    return ok, text or ('%d Guthaben aufgeladen.'):format(menge)
end

function Aktionen.unendlich(src)
    if not Config.Unendlich.aktiv then return false, 'Nicht verfügbar.' end

    local sim = aktiveSim(src)
    if not sim then return false, FEHLER.no_active_sim end
    local stand = tonumber(sim.sim_credits) or 0
    if stand >= UNENDLICH_AB then return false, 'Diese SIM hat schon unendlich Guthaben.' end

    local ok, text = aufladen(src, sim, UNENDLICH - stand, Config.Unendlich.preis)
    return ok, text or ('Die SIM %s hat jetzt unendlich Guthaben.'):format(sim.sim_number)
end

local function nummerPruefen(nummer)
    local c = Config.Wunschnummer
    if type(nummer) ~= 'string' or not nummer:match('^%d+$') then return 'Nur Ziffern, ohne Leerzeichen.' end
    if #nummer < c.minStellen or #nummer > c.maxStellen then
        return ('Die Nummer muss %d bis %d Ziffern haben.'):format(c.minStellen, c.maxStellen)
    end
    for _, gesperrt in ipairs(c.gesperrt) do
        if nummer == gesperrt then return FEHLER.number_reserved end
    end
    if phone('isLeitstelleNumber', nummer) then return FEHLER.number_reserved end
    -- nil = Abfrage fehlgeschlagen: lieber ablehnen als eine Nummer doppelt vergeben
    if phone('isSimNumberInUse', nummer) ~= false or phone('isPhoneNumberInUse', nummer) ~= false then
        return FEHLER.number_in_use
    end
end

-- RoadPhone kann eine SIM nicht umbenennen. Deshalb: neue SIM anlegen, erst dann
-- die alte entfernen, neue einsetzen. So steht der Spieler nie ohne Nummer da.
function Aktionen.nummer(src, nummer)
    local c = Config.Wunschnummer
    if not c.aktiv then return false, 'Nicht verfügbar.' end

    local problem = nummerPruefen(nummer)
    if problem then return false, problem end
    if phone('isInPhoneCall', src) then return false, 'Beende zuerst dein Telefonat.' end

    local alt = aktiveSim(src)
    if not alt then return false, FEHLER.no_active_sim end
    if not bezahlen(src, c.preis) then return false, ('Du brauchst %d $.'):format(c.preis) end

    local neu = phone('giveSimCard', src, {
        number = nummer,
        credits = math.max(tonumber(alt.sim_credits) or 0, 0.1), -- 0 ist laut RoadPhone-Doku kein gültiger Betrag
    })
    if not neu or not neu.ok then
        erstatten(src, c.preis)
        return false, fehlertext(neu)
    end

    local weg = phone('removeSimCard', src, alt.sim_number)
    if not weg or not weg.ok then
        local zurueck = phone('removeSimCard', src, nummer)
        if not zurueck or not zurueck.ok then
            print(('^1[ms_simkarten] Neue SIM %s von Spieler %s konnte nicht zurueckgenommen werden.^7'):format(nummer, src))
        end
        erstatten(src, c.preis)
        return false, fehlertext(weg)
    end

    local drin = phone('insertSimCard', src, nummer)
    if not drin or not drin.ok then
        return true, ('Neue Nummer: %s. Die SIM liegt im Inventar, bitte im Handy einsetzen.'):format(nummer)
    end
    phone('setActiveSimCard', src, nummer)
    return true, ('Deine neue Nummer: %s'):format(nummer)
end

-- ---------------------------------------------------------------- Einstieg

local function amHaendler(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pos = GetEntityCoords(ped)
    for _, coords in ipairs(Config.Haendler) do
        if #(pos - coords) <= Config.Abstand + 3.0 then return true end
    end
    return false
end

lib.callback.register('ms_simkarten:kaufen', function(src, aktion, wert)
    local handler = type(aktion) == 'string' and Aktionen[aktion]
    if not handler or not amHaendler(src) then return false, 'Du bist zu weit vom Händler weg.' end
    if beschaeftigt[src] then return false, 'Einen Moment bitte.' end

    beschaeftigt[src] = true
    local lief, ok, text = pcall(handler, src, wert)
    beschaeftigt[src] = nil

    if not lief then
        print(('^1[ms_simkarten] %s: %s^7'):format(aktion, tostring(ok)))
        return false, 'Das hat nicht geklappt. Bitte melde dich beim Support.'
    end
    return ok, text
end)
