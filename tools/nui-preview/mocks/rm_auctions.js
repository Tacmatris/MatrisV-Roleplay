/* Beispieldaten: rm_auctions (Ansichten 'house', 'catalogue', 'merchant') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const lots = [
    { id: 311, house: 'saint_denis', houseLabel: 'Auktionshaus Saint Denis', kind: 'timed', status: 'open', summary: 'Silberne Taschenuhr mit Gravur', seller: 'Hiram Oakes',
      note: 'Gravur „H. O. 1872“', items: [{ count: 1, label: 'Taschenuhr (Silber)' }], start: 2500, high: 4200, bids: 3, minNext: 4410, endsAt: now + 3 * 3600 + 120, hasReserve: true, reserveMet: true, extensions: 0 },
    { id: 312, house: 'saint_denis', houseLabel: 'Auktionshaus Saint Denis', kind: 'timed', status: 'open', summary: '6× Biberfell (vorzüglich)', seller: 'Delia Furrow', items: [{ count: 6, label: 'Biberfell' }],
      start: 6000, high: 0, bids: 0, minNext: 6000, endsAt: now + 250, hasReserve: false, extensions: 2 },
    { id: 315, house: 'valentine', houseLabel: 'Versteigerungshalle Valentine', kind: 'timed', status: 'open', summary: 'Landkarte der Heartlands', seller: 'Auktionshaus', note: 'Nicht abgeholt (Los #288)',
      items: [{ count: 1, label: 'Landkarte' }], start: 800, high: 1250, bids: 2, minNext: 1350, endsAt: now + 26 * 3600, hasReserve: false, leading: true, extensions: 0 },
  ];
  const live = { host: 'Cornelius Pike', lot: { id: 320, summary: 'Ölgemälde „Abend am Lannahechee“', items: [{ count: 1, label: 'Gemälde' }], note: 'aus einem Nachlass',
    start: 10000, high: 18500, bids: 5, minNext: 19425, calls: 1, hasReserve: true, reserveMet: true } };
  const base = (o) => Object.assign({
    house: 'saint_denis', label: 'Auktionshaus Saint Denis', now, staff: false, isHost: false, lots,
    can: { hammer: false, host: false },
    inventory: [{ slot: 3, label: 'Taschenuhr (Gold)', count: 1, allowed: true }, { slot: 5, label: 'Hirschfell', count: 4, allowed: true },
      { slot: 7, label: 'Revolver (Cattleman)', count: 1, allowed: false }, { slot: 9, label: 'Ausweis', count: 1, allowed: false }],
    mine: [{ id: 305, summary: '2× Goldring', status: 'sold', statusLabel: 'Verkauft', bids: 4 }, { id: 318, summary: 'Spieluhr', status: 'queued', statusLabel: 'Warteschlange Saal', bids: 0 }],
    bids: [{ lot: 315, summary: 'Landkarte der Heartlands', amount: 1250, kind: 'timed', endsAt: now + 26 * 3600, funds: 'bank' }],
    pickups: [{ id: 299, summary: 'Jagdmesser mit Hirschhorngriff', house: 'saint_denis', houseLabel: 'Auktionshaus Saint Denis', pickupUntil: now + 18 * 86400, statusLabel: 'Gewonnen' }],
    queue: [{ id: 318, summary: 'Spieluhr', start: 3000, mine: true }, { id: 321, summary: 'Sattel (Kalifornien)', start: 7500 }],
    live: null,
    limits: { startMin: 100, defaultHours: 24, hours: [6, 12, 24, 48, 72], feeBp: 200, feeMin: 50, feeMax: 2500, commissionBp: 1000, maxStacks: 5, pickupDays: 21, live: true },
  }, o || {});
  const host = () => base({ staff: true, isHost: true, can: { hammer: true, host: true }, live, tab: 'live' });
  const merchant = () => ({ merchant: 'kettleworth', label: 'Ezra Kettleworth, fahrender Händler', place: 'Valentine, beim Mietstall', now, endsAt: now + 4 * 3600,
    stock: [{ item: 'provision_coffee', label: 'Kaffee', price: 120, left: 14 }, { item: 'tool_compass', label: 'Kompass', price: 2400, left: 1 }, { item: 'provision_tobacco', label: 'Kautabak', price: 90, left: 0 }],
    buys: [{ item: 'skin_beaver', label: 'Biberfell', price: 700, have: 6 }, { item: 'ore_silver', label: 'Silbererz', price: 450, have: 0 }],
    dailyLeft: 6500, stayLeft: 42000 });

  P.define({
    title: 'Auktionshaus & Händler',
    errors: ['bid_too_low', 'already_leading', 'staff_cannot_bid', 'lot_closed', 'item_not_allowed', 'too_many_lots', 'daily_cap', 'sold_out', 'not_host', 'outbid_race'],
    scenes: [
      { label: 'Auktionshaus (Kunde): Katalog', view: 'house', data: () => base(), hint: 'Gebot = Treuhand; Sniping-Schutz verlängert kurz vor Schluss' },
      { label: 'Einliefern', view: 'house', data: () => base({ tab: 'consign' }), hint: 'Geld, Waffen und Dokumente sind gesperrt' },
      { label: 'Saal: als Bieter', view: 'house', data: () => base({ live, tab: 'live' }) },
      { label: 'Saal: als Auktionator', view: 'house', data: () => host(), hint: 'Zuschlag erst nach „Zum Zweiten“ und Ruhe; auction.hammer mit Quote' },
      { label: 'Katalog (/auktionen)', view: 'catalogue', data: () => base() },
      { label: 'Fahrender Händler', view: 'merchant', data: () => merchant(), hint: 'Angebot deterministisch je Aufenthalt; Ankauf mit Tages- und Kassengrenze' },
    ],
    events: [
      { label: 'Saal: neues Gebot', run: () => P.send('live', { house: 'saint_denis', live: Object.assign({}, live, { lot: Object.assign({}, live.lot, { high: 19425, bids: 6, minNext: 20400, calls: 0 }) }) }) },
      { label: 'Saal geschlossen', run: () => P.send('live', { house: 'saint_denis', live: null }) },
    ],
    calls: {
      aBid() { return P.ok({ view: base({ lots: lots.map((l) => (l.id === 311 ? Object.assign({}, l, { high: 4410, bids: 4, minNext: 4631, leading: true }) : l)) }), result: { label: 'Gebot angenommen – 44,10 $ einbehalten' } }); },
      aConsign() { return P.ok({ view: base({ tab: 'consign' }), result: { label: 'Los #322 eingeliefert' } }); },
      aCancel() { return P.ok({ view: base({ tab: 'mine' }), result: { label: 'Los zurückgezogen' } }); },
      aPickup() { return P.ok({ view: base({ tab: 'mine', pickups: [] }), result: { label: 'Abgeholt' } }); },
      lBid() { return P.ok({ view: base({ live: Object.assign({}, live, { lot: Object.assign({}, live.lot, { high: 19425, bids: 6, minNext: 20400, calls: 0 }) }), tab: 'live' }), result: { label: 'Gebot im Saal' } }); },
      lCall() { return P.ok({ view: Object.assign(host(), { live: Object.assign({}, live, { lot: Object.assign({}, live.lot, { calls: 2 }) }) }), result: { label: 'Zum Zweiten!' } }); },
      lHammer() { return P.ok({ view: Object.assign(host(), { live: { host: 'Cornelius Pike', lot: null } }), result: { label: 'Zuschlag für 185,00 $' } }); },
      lPass() { return P.ok({ view: Object.assign(host(), { live: { host: 'Cornelius Pike', lot: null } }), result: { label: 'Los zurückgestellt' } }); },
      lPresent() { return P.ok({ view: host(), result: { label: 'Los aufgerufen' } }); },
      lOpen() { return P.ok({ view: host(), result: { label: 'Saal eröffnet' } }); },
      lClose() { return P.ok({ view: base({ tab: 'live' }), result: { label: 'Saal geschlossen' } }); },
      mBuy() { return P.ok({ view: merchant(), result: { label: 'Gekauft' } }); },
      mSell() { return P.ok({ view: Object.assign(merchant(), { dailyLeft: 2300, buys: [{ item: 'skin_beaver', label: 'Biberfell', price: 700, have: 0 }] }), result: { label: '6× Biberfell für 42,00 $ verkauft' } }); },
    },
  });
})();
