/* Beispieldaten: rm_steamboats (Ansicht 'boats') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const H = 3600;
  const fare = (m) => [{ key: 'deck', label: 'Deck', price: Math.max(120, m * 30) }, { key: 'cabin', label: 'Kajüte', price: Math.round(Math.max(120, m * 30) * 2.2) }];
  const ports = () => [
    { label: 'Hafen Saint Denis', ship: 'Schoner "Esperanza"', origin: 'Guarma', departsAt: now + 32 * 60, duty: 8 },
    { label: 'Hafen Van Horn', nextAt: now + 50 * 60, duty: 12 },
  ];
  const harbor = (ship) => ({
    duty: 8, dutyMin: 0, dutyMax: 25, dutyChangeAt: now + 2 * H, exportFactor: 0.5, perChar: 20, dailyLeft: 41800, dailyCap: 60000, nextAt: now + 50 * 60,
    ship: ship ? { label: 'Schoner "Esperanza"', origin: 'Guarma', departsAt: now + 32 * 60 } : null,
    imports: ship ? [
      { item: 'import_coffee_sack', label: 'Kaffeesack', price: 912, left: 31, total: 40, mine: 20 },
      { item: 'import_spices', label: 'Gewürze', price: 744, left: 0, total: 25, mine: 20 },
    ] : [],
    exports: ship ? [
      { item: 'provision_tobacco_leaf', label: 'Tabakblätter', price: 146, left: 44, total: 60, mine: 20, have: 32 },
      { item: 'provision_cotton', label: 'Baumwolle', price: 104, left: 60, total: 60, mine: 20, have: 0 },
    ] : [],
  });
  const view = (o) => Object.assign({
    pier: { id: 'saint_denis', label: 'Anleger Saint Denis', atCounter: true, atDock: true, atDesk: true },
    caps: {}, onDuty: false, now, boatsEnabled: true, atMooring: false, myBoat: null,
    boatModels: ['boatsteam02x', 'keelboat', 'turbineboat'],
    classes: [{ key: 'deck', label: 'Deck' }, { key: 'cabin', label: 'Kajüte' }],
    piers: [{ id: 'saint_denis', label: 'Saint Denis' }, { id: 'lagras', label: 'Lagras' }, { id: 'van_horn', label: 'Van Horn' }, { id: 'annesburg', label: 'Annesburg' }],
    fares: [
      { id: 'lagras', label: 'Anleger Lagras', via: [], minutes: 8, prices: fare(8) },
      { id: 'van_horn', label: 'Anleger Van Horn', via: [], minutes: 12, prices: fare(12) },
      { id: 'annesburg', label: 'Anleger Annesburg', via: ['Van Horn'], minutes: 19, prices: fare(19) },
      { id: 'blackwater', label: 'Anleger Blackwater', via: ['Lagras', 'Thieves Landing'], minutes: 31, prices: fare(31) },
    ],
    tickets: [
      { slot: 5, from: 'saint_denis', fromLabel: 'Saint Denis', toLabel: 'Van Horn', classLabel: 'Kajüte', minutes: 12, validUntil: now + 18 * H, status: 'valid', statusLabel: 'gültig' },
      { slot: 6, from: 'lagras', fromLabel: 'Lagras', toLabel: 'Saint Denis', classLabel: 'Deck', minutes: 8, validUntil: now - H, status: 'expired', statusLabel: 'abgelaufen' },
    ],
    ports: ports(),
    harbor: harbor(true),
    lines: [
      { label: 'Küstenlinie', stops: [{ label: 'Saint Denis' }, { label: 'Van Horn', minutes: 12 }, { label: 'Annesburg', minutes: 7 }] },
      { label: 'Bayou-Linie', stops: [{ label: 'Saint Denis' }, { label: 'Lagras', minutes: 8 }] },
      { label: 'Flusslinie', stops: [{ label: 'Lagras' }, { label: 'Thieves Landing', minutes: 13 }, { label: 'Blackwater', minutes: 10 }] },
    ],
  }, o || {});
  const captain = (boat) => view({ caps: { captain: true }, onDuty: true, atMooring: true,
    myBoat: boat ? { model: 'boatsteam02x', pierLabel: 'Saint Denis', nearLabel: 'Van Horn', since: now - 25 * 60 } : null });
  const port = () => view({ caps: { port: true }, onDuty: true });
  let mode = 'passenger';
  const current = () => (mode === 'captain' ? captain(true) : mode === 'port' ? port() : view());

  P.define({
    title: 'Flussdampfer & Hafen',
    errors: ['not_at_counter', 'too_many_tickets', 'insufficient_funds', 'limit_reached', 'daily_cap', 'cooldown', 'declined', 'too_many_boats', 'not_on_duty'],
    scenes: [
      { label: 'Fahrgast: Dampferkarten', view: 'boats', data: () => { mode = 'passenger'; return Object.assign(view(), { tab: 'tickets' }); } },
      { label: 'Fahrgast: Anleger', view: 'boats', data: () => { mode = 'passenger'; return Object.assign(view(), { tab: 'board' }); } },
      { label: 'Hafenkontor: Schiff im Hafen', view: 'boats', data: () => { mode = 'passenger'; return Object.assign(view(), { tab: 'harbor' }); }, hint: 'Grenze je Charakter und Schiff; Zoll an die Stadtkasse' },
      { label: 'Hafenkontor: kein Schiff', view: 'boats', data: () => { mode = 'passenger'; return Object.assign(view({ harbor: harbor(false) }), { tab: 'harbor' }); } },
      { label: 'Kapitän: Dampfer anfordern', view: 'boats', data: () => { mode = 'captain'; return Object.assign(captain(false), { tab: 'captain' }); }, hint: 'steamboat.captain' },
      { label: 'Kapitän: unterwegs', view: 'boats', data: () => { mode = 'captain'; return Object.assign(captain(true), { tab: 'captain' }); } },
      { label: 'Hafenamt: Zoll & Hafenbuch', view: 'boats', data: () => { mode = 'port'; return Object.assign(port(), { tab: 'port' }); }, hint: 'port.manage; Änderung sperrt den Satz' },
      { label: 'Fahrplan', view: 'boats', data: () => { mode = 'passenger'; return Object.assign(view(), { tab: 'lines' }); } },
    ],
    events: [
      { label: 'Aktualisieren (Schiff legt an)', run: () => P.send('refresh') },
    ],
    posts: {
      'sb:nearest': () => ({ ok: true, target: 5 }),
      'sb:requestBoat': () => ({ ok: true }),
    },
    calls: {
      view() { return P.ok(current()); },
      buyTicket() { return P.ok({ view: view(), result: { label: 'Dampferkarte gekauft', amount: 792 } }); },
      async board() { await P.progress('Überfahrt nach Van Horn', 3); return P.ok({ result: { label: 'Angelegt' } }); },
      buyImport() { return P.ok({ view: view(), result: { label: '3× Kaffeesack gekauft', amount: 2955 } }); },
      sellExport() { return P.ok({ view: view(), result: { label: '20× Tabakblätter verkauft', amount: 2804 } }); },
      setDuty() { return P.fail('cooldown'); },
      book() {
        return P.ok({ list: [
          { at: now - 600, name: 'Ada Quill', direction: 'import', label: 'Kaffeesack', qty: 3, amount: 2736, duty: 219 },
          { at: now - 1800, name: 'Ezra Holloway', direction: 'export', label: 'Tabakblätter', qty: 16, amount: 2336, duty: 93 },
        ], week: { imports: 48200, exports: 61300, duty: 6420 } });
      },
      returnBoat() { mode = 'captain'; return P.ok({ view: captain(false) }); },
      inspect() {
        return P.ok({ target: 5, name: 'Hettie Larkspur', tickets: [{ slot: 2, fromLabel: 'Saint Denis', toLabel: 'Van Horn', classLabel: 'Deck', holder: 'Hettie Larkspur', status: 'valid' }] });
      },
      punch() { return P.ok({ target: 5, name: 'Hettie Larkspur', tickets: [{ slot: 2, fromLabel: 'Saint Denis', toLabel: 'Van Horn', classLabel: 'Deck', holder: 'Hettie Larkspur', status: 'redeemed', statusLabel: 'entwertet' }],
        result: { label: 'Gelocht', amount: 144 } }); },
      collectFare() { return P.ok({ result: { label: 'Fahrgeld erhalten', amount: 360 } }); },
    },
  });
})();
