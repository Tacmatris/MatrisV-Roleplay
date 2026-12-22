/* Beispieldaten: rm_player_markets (Ansichten 'setup', 'stall', 'office') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const stock = [
    { id: 41, label: 'Wildhonig', price: 180, count: 12 },
    { id: 42, label: 'Bienenwachskerze', price: 60, count: 30 },
    { id: 43, label: 'Gedichtband „Prärieabende“', price: 1500, count: 1, special: true },
  ];
  const setup = (o) => Object.assign({
    slot: 6, now, zone: 'Markt Valentine', city: 'Valentine', needsLicense: false, licenseOk: false, outsideAllowed: true, zoneFull: false, forbidden: null,
    limitReached: false, cooldown: 0, rentPerHour: 40, wagePerHour: 150, defaultHours: 4, hours: [2, 4, 8, 12, 24], nameMin: 3, nameMax: 32, cash: 2400,
    modes: [{ value: 'self', label: 'Selbstbedienung (Kasse)', note: 'Kunden bezahlen in die Kasse; Ihr leert sie selbst. Die Kasse fasst höchstens 5.000 $.' },
      { value: 'npc', label: 'Verkäufer anstellen', note: 'Ein Verkäufer steht am Stand und zahlt die Einnahmen direkt auf Euer Konto.' }],
  }, o || {});
  const stall = (o) => Object.assign({
    id: 77, name: 'Honig & Wachs', owner: 'Tobias Merriweather', mode: 'self', modeLabel: 'Selbstbedienung', zone: 'Markt Valentine', endsAt: now + 3 * 3600 + 900, now,
    stock, cash: 860, isOwner: false,
  }, o || {});
  const owner = (o) => stall(Object.assign({
    isOwner: true, till: 1240, tillMax: 500000, salesTotal: 4380,
    sales: [{ count: 2, label: 'Wildhonig', gross: 360, tax: 18, at: now - 1800 }, { count: 5, label: 'Bienenwachskerze', gross: 300, tax: 15, at: now - 5400 }],
    inventory: [{ slot: 4, label: 'Wildhonig', count: 6, allowed: true }, { slot: 8, label: 'Leihgabe: Laterne', count: 1, allowed: false }, { slot: 11, label: 'Marktstand-Kit', count: 1, allowed: false }],
    limits: { maxSlots: 12, priceMin: 1, priceMax: 1000000, hours: [2, 4, 8, 12, 24], maxTotalHours: 72, rentPerHour: 40, wagePerHour: 0, nameMax: 32, renameAt: now - 60 },
  }, o || {}));
  const law = (o) => stall({ zone: null, name: 'Hausierer am Bahnhof', owner: 'Ambrose Tully',
    law: Object.assign({ needsLicense: true, licenseValid: false, forbidden: null, placedAt: now - 7200, removable: true, removeWhy: 'no_license', canRemove: true }, o || {}) });
  const office = () => ({ office: 'valentine', label: 'Marktmeister Valentine', now,
    claims: [{ id: 9, stall: 'Honig & Wachs', reason: 'expired', untilAt: now + 6 * 86400, items: '4× Wildhonig', cash: 220 },
      { id: 12, stall: 'Kurzwaren Tully', reason: 'removed', untilAt: now + 13 * 86400, items: '1× Nähkasten', cash: 0 }],
    mine: [{ name: 'Honig & Wachs', zone: 'Markt Valentine', endsAt: now + 3 * 3600 }],
    zones: [{ label: 'Markt Valentine', rentPerHour: 40, stalls: 5, maxStalls: 8 }, { label: 'Markt Saint Denis', rentPerHour: 60, stalls: 12, maxStalls: 14 },
      { label: 'Markt Rhodes', rentPerHour: 30, stalls: 2, maxStalls: 8 }],
    rules: { outsideAllowed: true, business: false, outsideRent: 25, perCid: 1, cooldownMin: 15, maxHours: 72, wagePerHour: 150, claimDays: 30 } });

  P.define({
    title: 'Marktstände',
    errors: ['forbidden_zone', 'too_close', 'zone_full', 'no_trade_license', 'stall_limit', 'price_changed', 'sold_out', 'till_full', 'item_not_allowed', 'removal_not_allowed'],
    scenes: [
      { label: 'Aufstellen auf dem Marktplatz', view: 'setup', data: () => setup(), hint: 'Item market_stall_kit; Server prüft Sperrzonen, Abstand und Anzahl' },
      { label: 'Aufstellen: Sperrzone', view: 'setup', data: () => setup({ zone: null, city: 'Valentine', forbidden: 'Bahnhof Valentine', needsLicense: true, licenseOk: true, rentPerHour: 25 }) },
      { label: 'Aufstellen ohne Marktschein', view: 'setup', data: () => setup({ zone: null, city: 'Bundesstaat', needsLicense: true, licenseOk: false, rentPerHour: 25 }) },
      { label: 'Stand: Kunde', view: 'stall', data: () => stall(), hint: 'Kauf bedingt auf Menge und Preis (kein Preis-Tausch)' },
      { label: 'Stand: Betreiber', view: 'stall', data: () => owner() },
      { label: 'Stand: Sheriff-Kontrolle', view: 'stall', data: () => law(), hint: 'market.inspect / market.remove_stall; Räumung nur ohne Schein, in Sperrzone oder abgelaufen' },
      { label: 'Stand: Kontrolle ohne Befund', view: 'stall', data: () => law({ needsLicense: false, removable: false, removeWhy: null }) },
      { label: 'Marktmeister', view: 'office', data: () => office() },
    ],
    events: [
      { label: 'Stand wurde geschlossen', run: () => P.send('stalls', { ids: [12, 15] }) },
    ],
    calls: {
      sBuy() { return P.ok({ view: stall({ cash: 680, stock: [Object.assign({}, stock[0], { count: 11 }), stock[1], stock[2]] }), result: { label: 'Gekauft: 1× Wildhonig für 1,80 $' } }); },
      sPrice() { return P.ok({ view: owner(), result: { label: 'Preis geändert' } }); },
      sUnstock() { return P.ok({ view: owner(), result: { label: 'Zurückgenommen' } }); },
      sStock() { return P.ok({ view: owner({ tab: 'stock' }), result: { label: 'Ware ausgelegt' } }); },
      sTill() { return P.ok({ view: owner({ till: 0 }), result: { label: '12,40 $ entnommen' } }); },
      sExtend() { return P.ok({ view: owner({ endsAt: now + 5 * 3600 }), result: { label: 'Stand verlängert' } }); },
      sRename() { return P.ok({ view: owner({ name: 'Honig, Wachs & Kerzen', limits: Object.assign({}, owner().limits, { renameAt: now + 1800 }) }), result: { label: 'Umbenannt' } }); },
      sClose() { return P.ok({ closed: true, result: { label: 'Stand abgebaut' } }); },
      lRemove() { return P.ok({ closed: true, result: { label: 'Stand geräumt – Ware liegt beim Marktmeister' } }); },
      oCollect() { return P.ok({ view: Object.assign(office(), { claims: office().claims.slice(1) }), result: { label: 'Abgeholt' } }); },
    },
    posts: {
      'pm:place': () => P.setStatus('hidden'),
    },
  });
})();
