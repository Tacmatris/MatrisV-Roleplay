-- Tests: rm_shops/shared/logic.lua (Warenkorb, Preise, Steuer, Ankauf) + Konfigurations-Pruefungen
SetTestResource('rm_shops')
dofile('resources/[rm]/rm_core_bridge/lib/shared.lua')
dofile('resources/[rm]/rm_shops/config.lua')
dofile('resources/[rm]/rm_shops/shared/logic.lua')
local SL = ShopLogic

-- Prozent / Steuer
Check('Prozent: 5 % von 1999', SL.Percent(1999, 5) == 99)
Check('Prozent: Basispunkte', SL.Percent(10000, 2.55) == 255)
Check('Prozent: negativ -> 0', SL.Percent(-100, 5) == 0 and SL.Percent(100, -5) == 0)
local tax, net = SL.SplitTax(1001, 5)
Check('Steuer: Summe exakt', tax + net == 1001 and tax == 50)
local tax2, net2 = SL.SplitTax(100, 150)
Check('Steuer: nie ueber Betrag', tax2 == 100 and net2 == 0)

-- Preisspanne
local minP, maxP = SL.PriceBounds(200, { MaxDiscount = 50, MaxMarkup = 100 })
Check('Spanne: min/max', minP == 100 and maxP == 400)
local m1 = SL.PriceBounds(1, { MaxDiscount = 99, MaxMarkup = 0 })
Check('Spanne: nie unter 1 Cent', m1 == 1)
Check('Spanne: Abweichung %', math.abs(SL.PercentChange(200, 250) - 25) < 1e-9)

-- Stueckpreis
Check('Stueckpreis: Aufschlag', SL.UnitPrice({ price = 100 }, { markup = 15 }) == 115)
Check('Stueckpreis: Deckel', SL.UnitPrice({ price = 100 }, { markup = 15, cap = 105 }) == 105)
Check('Stueckpreis: min 1', SL.UnitPrice({ price = 0 }, nil) == 1)

-- Warenkorb (Money-Spoofing: Preis kommt NUR aus dem Katalog)
local catalog = {
    bread = { price = 50, stock = 10, enabled = true },
    water = { price = 25, enabled = true },                     -- unbegrenzt
    tonic = { price = 300, stock = 5, enabled = true, prescription = true },
    gone = { price = 10, stock = 5, enabled = false },
}
local opts = { maxLines = 3, maxCount = 20, maxTotal = 5000 }
local lines, total = SL.BuildCart({ { item = 'bread', count = 2, price = 1 }, { item = 'water', count = 3 } }, catalog, opts)
Check('Korb: Summe aus Katalog (Client-Preis ignoriert)', lines and total == 175, tostring(total))
Check('Korb: Zeilen', lines and #lines == 2 and lines[1].unit == 50)
local _, r1 = SL.BuildCart({ { item = 'bread', count = -2 } }, catalog, opts)
Check('Korb: negative Menge', r1 == 'invalid_count')
local _, r2 = SL.BuildCart({ { item = 'bread', count = 1.5 } }, catalog, opts)
Check('Korb: Kommazahl', r2 == 'invalid_count')
local _, r3 = SL.BuildCart({ { item = 'gone', count = 1 } }, catalog, opts)
Check('Korb: deaktiviert', r3 == 'item_unavailable')
local _, r4 = SL.BuildCart({ { item = 'ghost', count = 1 } }, catalog, opts)
Check('Korb: unbekannt', r4 == 'item_unavailable')
local _, r5 = SL.BuildCart({ { item = 'bread', count = 6 }, { item = 'bread', count = 6 } }, catalog, opts)
Check('Korb: zusammengefuehrt gegen Bestand', r5 == 'out_of_stock')
local _, r6 = SL.BuildCart({ { item = 'water', count = 15 }, { item = 'water', count = 15 } }, catalog, opts)
Check('Korb: zusammengefuehrt gegen Max-Menge', r6 == 'invalid_count')
local _, r7 = SL.BuildCart({ { item = 'water', count = 1 }, { item = 'water', count = 1 }, { item = 'water', count = 1 }, { item = 'water', count = 1 } }, catalog, opts)
Check('Korb: zu viele Zeilen', r7 == 'cart_too_large')
local _, r8 = SL.BuildCart({}, catalog, opts)
Check('Korb: leer', r8 == 'empty_cart')
local _, r9 = SL.BuildCart('x', catalog, opts)
Check('Korb: kein Table', r9 == 'invalid_cart')
local _, r10 = SL.BuildCart({ { item = 'tonic', count = 5 }, { item = 'bread', count = 10 }, { item = 'water', count = 20 } }, catalog, { maxLines = 3, maxCount = 20, maxTotal = 1500 })
Check('Korb: Hoechstbetrag', r10 == 'amount_too_high')
local rx = SL.BuildCart({ { item = 'tonic', count = 1 } }, catalog, opts)
Check('Korb: Rezeptpflicht markiert', rx and rx[1].prescription == true)
local capped = SL.BuildCart({ { item = 'bread', count = 2 } }, catalog, { maxLines = 3, maxCount = 20, maxTotal = 5000, markup = 50, caps = { bread = 60 } })
Check('Korb: Preisdeckel der Regierung', capped and capped[1].unit == 60)

-- Ankauf
Check('Ankauf: Hoechstpreis 80 %', SL.MaxBuyPrice({ price = 199 }, 0.8) == 159)
local okB, rest = SL.BuybackAllowed(15000, 5000, 20000)
Check('Ankauf: genau Limit', okB == true and rest == 0)
local okB2, rest2 = SL.BuybackAllowed(15000, 5001, 20000)
Check('Ankauf: ueber Limit', okB2 == false and rest2 == 5000)
Check('Nachschub', SL.Restock(3, 10, 6) == 9 and SL.Restock(8, 10, 6) == 10 and SL.Restock(12, 10, 6) == 12)

-- Konfiguration: keine Arbitrage zwischen Ankauf und Verkauf
local arbitrage = {}
for id, shop in pairs(Config.Shops) do
    for name, e in pairs(shop.items or {}) do
        if e.buy and e.buy > SL.MaxBuyPrice({ price = e.price }, Config.Buyback.MaxFactorOfPrice) then
            arbitrage[#arbitrage + 1] = id .. ':' .. (e.name or name)
        end
        if e.price and e.price < 1 then arbitrage[#arbitrage + 1] = id .. ':' .. (e.name or name) .. ' (Preis < 1)' end
    end
end
Check('Konfig: Ankaufpreis <= 80 % Verkaufspreis', #arbitrage == 0, table.concat(arbitrage, ', '))
Check('Konfig: Grosshandel unter Verkaufspreis', Config.Wholesale.Factor < 1 and Config.Buyback.MaxFactorOfPrice < 1)
