/* Beispieldaten: rm_blacksmith (Ansicht 'forge') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const DAY = 86400;
  let heat = 14 * 60;
  const recipes = (smith) => [
    { key: 'horseshoe', label: 'Hufeisen', count: 4, output: 'Hufeisen', seconds: 12, quality: true, allowed: smith, price: 600,
      inputs: [{ label: 'Eisenbarren', count: 1, have: smith ? 6 : null }, { label: 'Kohle', count: 1, have: smith ? 3 : null }] },
    { key: 'nails', label: 'Nägel', count: 20, output: 'Nägel', seconds: 8, allowed: smith, price: 150,
      inputs: [{ label: 'Eisenbarren', count: 1, have: smith ? 6 : null }] },
    { key: 'skinning_knife', label: 'Häutemesser', count: 1, output: 'Häutemesser', seconds: 20, quality: true, allowed: smith, price: 2400,
      inputs: [{ label: 'Stahl', count: 1, have: smith ? 0 : null }, { label: 'Leder', count: 1, have: smith ? 4 : null }] },
    { key: 'steel', label: 'Stahl schmelzen', count: 1, output: 'Stahl', seconds: 25, allowed: smith, price: 0,
      inputs: [{ label: 'Eisenbarren', count: 2, have: smith ? 6 : null }, { label: 'Kohle', count: 2, have: smith ? 3 : null }] },
    { key: 'bear_trap', label: 'Bärenfalle', count: 1, output: 'Bärenfalle', seconds: 30, allowed: false, price: 4800,
      inputs: [{ label: 'Stahl', count: 2, have: smith ? 0 : null }, { label: 'Nägel', count: 10, have: smith ? 32 : null }] },
  ];
  const orders = (smith) => ({
    maxQty: 10, deadlineDays: 5,
    mine: [
      { id: 31, qty: 2, label: 'Häutemesser', price: 4800, stationLabel: 'Schmiede Valentine', status: 'open', statusLabel: 'offen', deadline: now + 3 * DAY },
      { id: 28, qty: 1, label: 'Hufeisen', price: 600, stationLabel: 'Schmiede Valentine', status: 'ready', statusLabel: 'abholbereit', deadline: now + DAY, here: true },
    ],
    queue: smith ? [
      { id: 33, qty: 3, label: 'Hufeisen', buyer: 'Ada Quill', total: 12, output: 'Hufeisen', price: 1800, deadline: now + 4 * DAY, note: 'für die Kutschpferde', canMake: true, have: 8 },
      { id: 34, qty: 1, label: 'Bärenfalle', buyer: 'Fremde Person', total: 1, output: 'Bärenfalle', price: 4800, deadline: now + 2 * DAY, canMake: false, have: 0 },
    ] : null,
  });
  const view = (smith, extra) => Object.assign({
    station: { label: 'Schmiede Valentine' }, isSmith: smith, caps: smith ? { Repair: true, Prices: true } : {},
    shoeing: smith ? { shoes: 4, nails: 8 } : null, ordersEnabled: true, bills: smith, billMax: 50000,
    heat: smith ? heat : 0, heatMax: 60 * 60,
    fuel: smith ? [{ item: 'provision_coal', label: 'Kohle', minutes: 20, have: 3 }, { item: 'provision_charcoal', label: 'Holzkohle', minutes: 12, have: 0 }] : [],
    recipes: recipes(smith), maxBatch: 10,
    level: { name: smith ? 'Geselle' : '', level: 3, xp: 1240, next: 2000 },
    repair: smith ? [
      { slot: 4, label: 'Jagdmesser', quality: 'ordentlich', durability: 38, max: 85, material: 2 },
      { slot: 9, label: 'Spitzhacke', durability: 12, max: 70, material: 3 },
    ] : [],
    repairMaterial: 'Eisenbarren', orders: orders(smith),
    buyback: smith ? { left: 18400, cap: 30000, list: [
      { item: 'provision_horseshoe', label: 'Hufeisen', base: 140, have: 8, value: 1176 },
      { item: 'provision_nails', label: 'Nägel', base: 6, have: 32, value: 192 },
      { item: 'kit_pickaxe', label: 'Spitzhacke', base: 900, have: 0, value: 0 },
    ] } : null,
  }, extra || {});
  let smith = true;

  P.define({
    title: 'Schmiede',
    errors: ['forge_cold', 'missing_materials', 'no_capability', 'no_horse', 'declined', 'insufficient_funds', 'daily_cap', 'order_not_open', 'not_at_forge'],
    scenes: [
      { label: 'Schmied: Esse & Rezepte', view: 'forge', data: () => { smith = true; return view(true); }, hint: 'smith.* je Rezept; Esse muss glühen' },
      { label: 'Schmied: Esse kalt', view: 'forge', data: () => { smith = true; heat = 0; const v = view(true); heat = 14 * 60; return v; } },
      { label: 'Kundschaft: Bestellungen', view: 'forge', data: () => { smith = false; return view(false); }, hint: 'Bezahlung in Treuhand bis zur Auslieferung' },
    ],
    events: [
      { label: 'Fortschritt: Schmieden', run: () => P.progress('Hufeisen schmieden', 6) },
      { label: 'Fortschritt beendet', run: () => P.send('progressEnd') },
    ],
    posts: {
      'bs:horse': () => ({ ok: true, netId: 4711 }),
    },
    calls: {
      view() { return P.ok(view(smith)); },
      stoke() { heat = Math.min(3600, heat + 20 * 60); return P.ok({ view: view(true) }); },
      async craft(key, n) {
        await P.progress('Am Amboss', 3);
        return P.ok({ view: view(true), result: { label: `${4 * n}× Hufeisen`, quality: 'fein' } });
      },
      async repair() { await P.progress('Ausbessern', 3); return P.ok({ view: view(true) }); },
      shoeInfo() {
        return P.ok({ horse: { name: 'Hafer', breed: 'Morgan', own: false }, owner: 'Ada Quill', shoes: { qualityLabel: 'ordentlich', wear: 18, shodAt: now - 8 * DAY },
          have: { shoes: 8, nails: 32 }, need: { shoes: 4, nails: 8 }, maxPrice: 20000 });
      },
      async shoe() { await P.progress('Hufe beschlagen', 4); return P.ok({ view: view(true), result: { label: 'Beschlagen', quality: 'fein', amount: 1500 } }); },
      nearby() { return P.ok([{ id: 4, name: 'Ada Quill' }, { id: 7, name: 'Fremde Person' }]); },
      bill() { return P.ok({ result: { label: 'Rechnung bezahlt', amount: 2500 } }); },
      order() { return P.ok({ view: view(smith) }); },
      cancelOrder() { return P.ok({ view: view(smith) }); },
      fulfil() { return P.fail('missing_materials'); },
      collect() { return P.ok({ view: view(smith), result: { label: '4× Hufeisen abgeholt' } }); },
      setPrice() { return P.ok({ view: view(true) }); },
      sell() { return P.ok({ view: view(true), result: { label: '8× Hufeisen verkauft', amount: 1176 } }); },
    },
  });
})();
