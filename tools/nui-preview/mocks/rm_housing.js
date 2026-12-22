/* Beispieldaten: rm_housing (Ansicht 'housing') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const DAY = 86400;
  const mats = (a, b) => [{ count: a[0], label: a[1] }, { count: b[0], label: b[1] }];
  const upgrades = (built) => [
    { key: 'storage2', label: 'Vorratskammer', price: 25000, slots: 40, weight: 450000, materials: mats([20, 'Holzbrett'], [40, 'Nägel']),
      built: built.includes('storage2'), possible: true },
    { key: 'storage3', label: 'Kellerlager', price: 60000, slots: 60, weight: 750000, materials: mats([30, 'Holzbrett'], [20, 'Stein']),
      built: built.includes('storage3'), possible: built.includes('storage2'), why: 'requires_storage2' },
    { key: 'stove', label: 'Kochherd', price: 18000, materials: mats([4, 'Eisenbarren'], [6, 'Stein']), built: built.includes('stove'), possible: true },
    { key: 'tub', label: 'Badezuber', price: 12000, materials: mats([10, 'Holzbrett'], [20, 'Nägel']), built: built.includes('tub'), possible: true },
  ];
  const mine = () => [
    { id: 'val_hill_1', label: 'Haus am Hügel', kind: 'Haus', city: 'valentine', cityLabel: 'Valentine', role: 'owner', roleLabel: 'Eigentum',
      slots: 40, weight: 450000, purchasePrice: 450000, sellBack: 315000, keys: 2, maxKeys: 4,
      tax: { enabled: true, weekly: 1800, nextAt: now + 3 * DAY }, upgrades: upgrades(['storage2', 'stove']) },
    { id: 'sd_room_3', label: 'Zimmer über der Schneiderei', kind: 'Zimmer', city: 'saint_denis', cityLabel: 'Saint Denis', role: 'lessee', roleLabel: 'Pacht',
      slots: 15, weight: 150000, keys: 1, maxKeys: 4, tenancy: { rent: 1200, paidUntil: now + 2 * DAY, state: 'paid', room: 2, landlord: 'Stadt Saint Denis' } },
    { id: 'rho_cabin_2', label: 'Hütte am Bach', kind: 'Hütte', city: 'rhodes', cityLabel: 'Rhodes', role: 'landlord', roleLabel: 'Vermietet',
      slots: 25, weight: 250000, purchasePrice: 210000, sellBack: 147000, keys: 1, maxKeys: 4, tax: { enabled: true, weekly: 900, nextAt: now + 5 * DAY },
      tenancy: { rent: 2500, paidUntil: now - DAY, state: 'arrears', room: 4, tenant: 'Ada Quill' }, upgrades: upgrades([]) },
  ];
  const office = (caps) => ({
    city: 'valentine', cityLabel: 'Valentine', label: 'Grundbuchamt Valentine', selfService: true, commission: 5, transferBp: 300, sellBackPercent: 70,
    forecloseOverdue: 50000, limits: { Owned: 3, Leased: 2 }, caps: caps || {},
    list: [
      { id: 'val_hill_1', label: 'Haus am Hügel', kind: 'Haus', tier: 2, upgrades: 2, status: 'owned', price: 450000, rent: 4500, owner: 'Jonas Fairweather', mine: true },
      { id: 'val_main_4', label: 'Wohnung an der Hauptstraße', kind: 'Wohnung', tier: 1, status: 'free', price: 260000, rent: 2600 },
      { id: 'val_farm_1', label: 'Gehöft am Fluss', kind: 'Gehöft', tier: 3, status: 'free', price: 890000, rent: 8900 },
      { id: 'val_room_2', label: 'Zimmer über dem Saloon', kind: 'Zimmer', tier: 1, status: 'leased', price: 120000, rent: 1200, tenant: 'Mabel Thorne',
        rentState: 'evict' },
      { id: 'val_cabin_5', label: 'Blockhaus am Waldrand', kind: 'Hütte', tier: 2, upgrades: 1, status: 'owned', price: 230000, rent: 2300, owner: 'Silas Crowe',
        overdueTax: 62000 },
    ],
  });
  const at = (o) => Object.assign({ property: 'val_hill_1', propertyLabel: 'Haus am Hügel', access: true, locked: true, inhabited: true, burglary: false, law: false,
    keyFee: 500, lockFee: 2500 }, o || {});
  const view = (o) => Object.assign({ mine: mine(), claims: [], periodDays: 7, maxPrepay: 4, at: { keyFee: 500, lockFee: 2500 }, office: null }, o || {});
  const claims = [{ id: 7, property: 'Zimmer am Bahnhof', city: 'valentine', cityLabel: 'Valentine', expiresAt: now + 9 * DAY }];

  P.define({
    title: 'Haus & Hof',
    errors: ['not_at_office', 'not_available', 'owned_limit', 'prepay_limit', 'storage_not_empty', 'key_limit', 'missing_materials', 'not_enough_rivals',
      'no_warrant', 'signoff_requested', 'declined', 'state_changed'],
    scenes: [
      { label: 'Haustür: eigenes Haus', view: 'housing', data: () => view({ at: at() }) },
      { label: 'Haustür: fremdes Haus (Einbruch)', view: 'housing',
        data: () => view({ at: at({ property: 'val_cabin_5', propertyLabel: 'Blockhaus am Waldrand', access: false, burglary: true }) }),
        hint: 'Aktivitätsregel burglary: genug Gesetzeshüter im Dienst' },
      { label: 'Haustür: Sheriff', view: 'housing',
        data: () => view({ at: at({ property: 'val_cabin_5', propertyLabel: 'Blockhaus am Waldrand', access: false, law: true }) }),
        hint: 'Mit Beschluss oder gegengezeichnet (law.search_warrantless)' },
      { label: 'Meine Immobilien', view: 'housing', data: () => view({ claims }) },
      { label: 'Grundbuchamt (Bürger)', view: 'housing', data: () => view({ office: office(), claims }) },
      { label: 'Grundbuchamt (Beamter)', view: 'housing', data: () => view({ office: office({ registry: true, broker: true, evict: true, foreclose: true }) }),
        hint: 'housing.evict mit Gegenzeichnung, housing.foreclose nur mit Bürgermeisteramt' },
    ],
    events: [
      { label: 'Fortschritt: Schloss knacken', run: () => P.work('Schloss knacken', 5) },
    ],
    calls: {
      door() { return P.ok({ locked: false }); },
      knock() { return P.ok(true); },
      burgle() { return P.fail('not_enough_rivals'); },
      lawSearch() { return P.fail('signoff_requested'); },
      nearby() { return P.ok([{ id: 4, name: 'Ada Quill' }, { id: 9, name: 'Fremde Person' }]); },
      payRent() { return P.ok(view()); },
      issueKey() { return P.ok(view({ at: at() })); },
      changeLocks() { return P.ok(view({ at: at() })); },
      moveOut() { return P.fail('storage_not_empty'); },
      sublet() { return P.fail('declined'); },
      endSublet() { return P.ok(view()); },
      sellPlayer() { return P.fail('declined'); },
      sellCity() { return P.fail('storage_not_empty'); },
      upgrade() { return P.fail('missing_materials'); },
      buy() { return P.ok(view({ office: office() })); },
      lease() { return P.ok(view({ office: office() })); },
      brokerDeal() { return P.fail('declined'); },
      official(kind) { return kind === 'evict' ? P.fail('signoff_requested') : P.fail('signoff_requested'); },
      claimOpen() { return P.ok(true); },
      claimDone() { return P.fail('claim_not_empty'); },
    },
  });
})();
