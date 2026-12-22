/* Beispieldaten: rm_railroad (Ansicht 'rail') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const H = 3600;
  const lines = (closed) => [
    { id: 'heartlands', label: 'Heartlands-Linie', depotLabel: 'Bahnhof Valentine', closed: false,
      stops: [{ id: 'valentine', label: 'Valentine' }, { id: 'flatneck', label: 'Flatneck', minutes: 6 }, { id: 'rhodes', label: 'Rhodes', minutes: 8 }, { id: 'saint_denis', label: 'Saint Denis', minutes: 10 }],
      trains: [{ driver: 'Ezra Holloway', station: 'Rhodes' }] },
    { id: 'northern', label: 'Nordlinie', depotLabel: 'Bahnhof Annesburg', closed, closedUntil: now + 40 * 60, closedReason: 'Felssturz bei Emerald, Gleis wird geräumt',
      stops: [{ id: 'saint_denis', label: 'Saint Denis' }, { id: 'emerald', label: 'Emerald Ranch', minutes: 9 }, { id: 'annesburg', label: 'Annesburg', minutes: 8 }], trains: [] },
    { id: 'western', label: 'Westlinie', depotLabel: 'Bahnhof Blackwater', closed: false,
      stops: [{ id: 'valentine', label: 'Valentine' }, { id: 'wallace', label: 'Wallace Station', minutes: 7 }, { id: 'riggs', label: 'Riggs Station', minutes: 6 }, { id: 'blackwater', label: 'Blackwater', minutes: 8 }], trains: [] },
  ];
  const prices = (m) => [{ key: 'third', label: 'Holzklasse', price: Math.max(150, m * 35) }, { key: 'second', label: 'Zweite', price: Math.round(m * 35 * 1.6) }, { key: 'first', label: 'Erste', price: Math.round(m * 35 * 2.5) }];
  const view = (o) => Object.assign({
    station: { id: 'rhodes', label: 'Bahnhof Rhodes', atCounter: true, atPlatform: true, atFreight: true },
    caps: {}, onDuty: false, trainsEnabled: true, myTrain: null, fineDefault: 500, fineMax: 2500, closureMax: 180,
    fares: [
      { id: 'saint_denis', label: 'Saint Denis', via: [], minutes: 10, changes: 0, closed: false, prices: prices(10) },
      { id: 'valentine', label: 'Valentine', via: ['Flatneck'], minutes: 14, changes: 0, closed: false, prices: prices(14) },
      { id: 'annesburg', label: 'Annesburg', via: ['Saint Denis', 'Emerald Ranch'], minutes: 27, changes: 1, closed: true, prices: prices(27) },
      { id: 'blackwater', label: 'Blackwater', via: ['Flatneck', 'Valentine', 'Wallace Station', 'Riggs Station'], minutes: 35, changes: 1, closed: false, prices: prices(35) },
    ],
    tickets: [
      { slot: 7, from: 'rhodes', fromLabel: 'Rhodes', toLabel: 'Saint Denis', classLabel: 'Zweite Klasse', minutes: 10, validUntil: now + 20 * H, status: 'valid', statusLabel: 'gültig' },
      { slot: 8, from: 'valentine', fromLabel: 'Valentine', toLabel: 'Rhodes', classLabel: 'Holzklasse', minutes: 14, validUntil: now + 5 * H, status: 'valid', statusLabel: 'gültig' },
      { slot: 11, from: 'rhodes', fromLabel: 'Rhodes', toLabel: 'Valentine', classLabel: 'Holzklasse', minutes: 14, validUntil: now - H, status: 'redeemed', statusLabel: 'entwertet' },
    ],
    lines: lines(true),
    freight: {
      destinations: [{ id: 'saint_denis', label: 'Saint Denis', minutes: 10 }, { id: 'valentine', label: 'Valentine', minutes: 14 }, { id: 'blackwater', label: 'Blackwater', minutes: 35 }],
      inventory: [{ slot: 3, label: 'Tabakblätter', count: 40, weight: 8000 }, { slot: 5, label: 'Baumwolle', count: 25, weight: 12500 }, { slot: 9, label: 'Eisenbarren', count: 6, weight: 18000 }],
      fee: { base: 300, perKg: 6, perMinute: 20, express: 1.6 }, waitHours: 2, maxStacks: 8, maxWeight: 400000,
      waybills: [
        { id: 412, slot: 14, toLabel: 'Rhodes', summary: '12× Leder', state: 'abholbereit', ready: true, status: 'valid' },
        { id: 418, slot: 15, toLabel: 'Saint Denis', summary: '30× Baumwolle', state: 'im Zug', ready: false, status: 'valid' },
      ],
      mine: [
        { id: 418, fromLabel: 'Rhodes', toLabel: 'Saint Denis', summary: '30× Baumwolle', fee: 1110, status: 'loaded', statusLabel: 'im Zug' },
        { id: 402, fromLabel: 'Valentine', toLabel: 'Blackwater', summary: '8× Fässer', fee: 2240, status: 'robbed', statusLabel: 'geraubt' },
      ],
      crew: null,
    },
    announcements: [
      { at: now - 600, text: 'Nordlinie gesperrt: Felssturz bei Emerald Ranch. Bitte über Saint Denis umsteigen.' },
      { at: now - 3600, text: 'Der Zug nach Valentine fährt heute von Gleis 2.' },
    ],
  }, o || {});
  const crew = () => view({
    caps: { conduct: true, freight: true, dispatch: false }, onDuty: true,
    myTrain: { lineLabel: 'Heartlands-Linie', stationLabel: 'Rhodes', loaded: 2, moving: false },
    freight: Object.assign(view().freight, { crew: {
      train: { here: true },
      ready: [{ id: 421, toLabel: 'Saint Denis', summary: '20× Tabakblätter', weight: 4000 }, { id: 423, toLabel: 'Valentine', summary: '4× Eisenbarren', weight: 12000 }],
      aboard: [{ id: 418, toLabel: 'Saint Denis', summary: '30× Baumwolle' }, { id: 419, toLabel: 'Saint Denis', summary: '6× Werkzeugkisten' }],
    } }),
  });
  let mode = 'passenger';
  const current = () => (mode === 'crew' ? crew() : mode === 'dispatch' ? view({ caps: { dispatch: true }, onDuty: true }) : view());

  P.define({
    title: 'Eisenbahn',
    errors: ['line_closed', 'not_at_counter', 'too_many_tickets', 'insufficient_funds', 'not_on_duty', 'train_moving', 'declined', 'not_enough_rivals', 'too_many_consignments'],
    scenes: [
      { label: 'Fahrgast: Fahrkarten', view: 'rail', data: () => { mode = 'passenger'; return Object.assign(view(), { tab: 'tickets' }); }, hint: 'Preis = Fahrminuten × Klasse; gesperrte Strecken nicht buchbar' },
      { label: 'Fahrgast: Bahnsteig', view: 'rail', data: () => { mode = 'passenger'; return Object.assign(view(), { tab: 'board' }); } },
      { label: 'Fahrgast: Frachtschalter', view: 'rail', data: () => { mode = 'passenger'; return Object.assign(view(), { tab: 'freight' }); }, hint: 'Gebühr in Treuhand; Ware im Zug kann geraubt werden' },
      { label: 'Bahndienst: Zug & Fracht', view: 'rail', data: () => { mode = 'crew'; return Object.assign(crew(), { tab: 'crew' }); }, hint: 'rail.conduct / rail.freight_manage' },
      { label: 'Stellwerk', view: 'rail', data: () => { mode = 'dispatch'; return Object.assign(current(), { tab: 'dispatch' }); }, hint: 'rail.dispatch: Sperren und Ansagen' },
      { label: 'Fahrplan', view: 'rail', data: () => { mode = 'passenger'; return Object.assign(view(), { tab: 'lines' }); } },
    ],
    events: [
      { label: 'Fortschritt: Verladen', run: () => P.progress('Fracht verladen', 6) },
      { label: 'Fortschritt beendet', run: () => P.send('progressEnd') },
      { label: 'Aktualisieren (Sperre aufgehoben)', run: () => P.send('refresh') },
    ],
    posts: {
      'rr:nearest': () => ({ ok: true, target: 7 }),
      'rr:requestTrain': () => ({ ok: true }),
    },
    calls: {
      view() { return P.ok(current()); },
      buyTicket() { return P.ok({ view: view({ tab: 'tickets' }), result: { label: 'Fahrkarte gekauft', amount: 560 } }); },
      async board() { await P.progress('Reise nach Saint Denis', 3); return P.ok({ result: { label: 'Angekommen' } }); },
      book() { return P.ok({ view: view(), result: { label: 'Sendung Nr. 424 aufgegeben', amount: 1469 } }); },
      collect() { return P.ok({ view: view(), result: { label: '12× Leder abgeholt' } }); },
      async load() { await P.progress('Fracht verladen', 3); return P.ok({ view: crew(), result: { label: '2 Sendungen verladen' } }); },
      unload() { return P.ok({ view: crew(), result: { label: '2 Sendungen entladen', amount: 340 } }); },
      returnTrain() { mode = 'passenger'; return P.ok({ view: view({ caps: { conduct: true }, onDuty: true }) }); },
      inspect() {
        return P.ok({ target: 7, name: 'Mabel Thornbury', tickets: [
          { slot: 2, fromLabel: 'Rhodes', toLabel: 'Saint Denis', classLabel: 'Holzklasse', holder: 'Mabel Thornbury', status: 'valid' },
          { slot: 4, fromLabel: 'Valentine', toLabel: 'Rhodes', classLabel: 'Holzklasse', holder: 'Mabel Thornbury', status: 'redeemed', statusLabel: 'entwertet' },
        ] });
      },
      punch() { return P.ok({ target: 7, name: 'Mabel Thornbury', tickets: [{ slot: 4, fromLabel: 'Valentine', toLabel: 'Rhodes', classLabel: 'Holzklasse', holder: 'Mabel Thornbury', status: 'redeemed', statusLabel: 'entwertet' }] }); },
      fine() { return P.fail('declined'); },
      closeLine() { return P.ok({ view: current(), result: { label: 'Strecke gesperrt' } }); },
      openLine() { return P.ok({ view: Object.assign(current(), { lines: lines(false) }), result: { label: 'Strecke freigegeben' } }); },
      announce() { return P.ok({ view: current(), result: { label: 'Durchgesagt' } }); },
    },
  });
})();
