/* Beispieldaten: rm_government (Ansichten 'office' und 'gazette') */
(() => {
  const P = window.Preview;
  const now = P.now();
  const D = 86400;
  const gazette = [
    { title: 'Viehsteuer Valentine angepasst', kind: 'tax', city: 'valentine', cityLabel: 'Valentine', at: now - 2 * 3600, author: 'Bürgermeister H. Cole',
      body: 'Die Viehsteuer steigt von 4,00 % auf 4,50 %. Die Einnahmen fließen in die Ausbesserung der Hauptstraße.' },
    { title: 'Preisdeckel für Brot', kind: 'price_cap', city: 'rhodes', cityLabel: 'Rhodes', at: now - D, author: 'Stadtschreiber Rhodes',
      body: 'Laib Brot höchstens 0,45 $ bis auf Widerruf.' },
    { title: 'Gewerbeschein entzogen: Bills Schnapsbude', kind: 'license', city: 'valentine', cityLabel: 'Valentine', at: now - 2 * D, author: 'Stadtschreiber Valentine',
      body: 'Grund: Ausschank ohne Genehmigung, wiederholt nach Verwarnung.' },
    { title: 'Haushalt: Zuweisung an das Sheriffbüro', kind: 'budget', city: 'state', cityLabel: 'Staat', at: now - 4 * D, author: 'Gouverneur',
      body: '250,00 $ für neue Zellen und Laternen.' },
  ];
  const st = {
    office: { id: 'valentine_hall', label: 'Rathaus Valentine' },
    cities: [{ key: 'valentine', label: 'Valentine' }, { key: 'state', label: 'Staat' }],
    me: { cid: 'char:2001', name: 'Hosea Cole' }, cash: 6420, banking: true,
    flags: { setTax: true, priceCap: true, issueLicense: true, revokeLicense: true, collectTax: true, taxDebt: true, treasuryView: true, treasuryWithdraw: true, subsidy: true, mayor: true },
    gazette,
    taxes: [
      { city: 'valentine', cityLabel: 'Valentine', kind: 'sales', label: 'Umsatzsteuer', bp: 500, min: 0, max: 1500, maxStep: 200, cooldown: 0 },
      { city: 'valentine', cityLabel: 'Valentine', kind: 'livestock', label: 'Viehsteuer', bp: 450, min: 0, max: 1000, maxStep: 100, cooldown: 20 * 3600 },
      { city: 'state', cityLabel: 'Staat', kind: 'income', label: 'Lohnsteuer', bp: 300, min: 0, max: 1000, maxStep: 100, cooldown: 0 },
    ],
    caps: [
      { item: 'bread', label: 'Brot', ref: 40, cities: [{ city: 'valentine', price: 45, cooldown: 0 }] },
      { item: 'water', label: 'Wasserflasche', ref: 15, cities: [{ city: 'valentine' }] },
      { item: 'horse_feed', label: 'Pferdefutter', ref: 120, cities: [{ city: 'valentine', price: 130, cooldown: 5 * 3600 }] },
    ],
    capRules: { below: 20, above: 25 },
    licenses: {
      validDays: 28, clerkOnDuty: true,
      types: [
        { key: 'general_store', label: 'Gemischtwarenladen', fee: 5000, weekly: 800 },
        { key: 'saloon', label: 'Saloon', fee: 12000, weekly: 2000 },
        { key: 'stand', label: 'Marktstand', fee: 1000, weekly: 150, npc: true },
      ],
      mine: [
        { id: 14, name: 'Coles Kurzwaren', typeLabel: 'Gemischtwarenladen', cityLabel: 'Valentine', status: 'active', validUntil: now + 11 * D, weekly: 800, fee: 5000 },
        { id: 19, name: 'Honigstand am Fluss', typeLabel: 'Marktstand', cityLabel: 'Valentine', status: 'pending', weekly: 150, fee: 1000 },
      ],
    },
    debts: {
      total: 2450, lateFeeBp: 1000, maxDefer: 14,
      list: [
        { id: 51, kindLabel: 'Gewerbesteuer', reason: 'Coles Kurzwaren, Woche 11', cityLabel: 'Valentine', amount: 800, lateFees: 80, rest: 880, overdue: true, status: 'open', dueAt: now - 2 * D },
        { id: 55, kindLabel: 'Viehsteuer', reason: '14 Rinder', cityLabel: 'Valentine', amount: 1570, rest: 1570, status: 'open', dueAt: now + 4 * D },
        { id: 33, kindLabel: 'Gewerbesteuer', reason: 'Woche 10', cityLabel: 'Valentine', amount: 800, rest: 0, status: 'paid', dueAt: now - 9 * D },
      ],
    },
    budget: {
      min: 500,
      cities: [{ city: 'valentine', label: 'Stadtkasse Valentine', balance: 1284000 }, { city: 'state', label: 'Staatskasse', balance: 6150000 }],
      jobs: [{ key: 'sheriff_valentine', label: 'Sheriffbüro Valentine' }, { key: 'doctor_valentine', label: 'Arztpraxis Valentine' }],
    },
  };
  const citizen = () => Object.assign({}, st, {
    flags: {}, budget: undefined, debts: { total: 0, list: [], lateFeeBp: 1000 },
    licenses: Object.assign({}, st.licenses, { clerkOnDuty: false, mine: [] }),
  });
  const ov = () => P.ok(st);
  let lookupList = [
    { id: 61, kindLabel: 'Gewerbesteuer', reason: 'Schmiede Hollow, Woche 11', cityLabel: 'Valentine', amount: 1200, lateFees: 240, rest: 1440, overdue: true, status: 'open', dueAt: now - 5 * D },
  ];
  const queue = [
    { id: 19, name: 'Honigstand am Fluss', holder: 'Hosea Cole', online: true, typeLabel: 'Marktstand', cityLabel: 'Valentine', status: 'pending' },
    { id: 21, name: 'Strauss & Söhne Pfandleihe', holder: 'Leopold Strauss', online: false, typeLabel: 'Gemischtwarenladen', cityLabel: 'Valentine', status: 'pending' },
    { id: 9, name: 'Smithfield’s Saloon', holder: 'Bartholomew Smithfield', online: true, typeLabel: 'Saloon', cityLabel: 'Valentine', status: 'active' },
  ];

  P.define({
    title: 'Stadtverwaltung',
    errors: ['not_at_office', 'step_too_large', 'cooldown', 'signoff_requested', 'treasury_insufficient', 'tax_debt_open', 'no_capability'],
    scenes: [
      { label: 'Bürgermeister (alle Rechte)', view: 'office', data: () => st },
      { label: 'Bürger am Schalter', view: 'office', data: citizen },
      { label: 'Amtsblatt (öffentlich)', view: 'gazette', data: () => ({ list: gazette }) },
    ],
    calls: {
      gazettePost(title, body) {
        if (!title || !body) return P.fail('text_required');
        gazette.unshift({ title, body, kind: 'notice', city: 'valentine', cityLabel: 'Valentine', at: P.now(), author: 'Bürgermeister H. Cole' });
        return ov();
      },
      setTax(city, kind, bp) {
        const t = st.taxes.find((x) => x.city === city && x.kind === kind);
        if (bp < t.min || bp > t.max) return P.fail('rate_out_of_range');
        if (bp === t.bp) return P.fail('no_change');
        if (Math.abs(bp - t.bp) > t.maxStep) return P.fail('step_too_large');
        if (city === 'state') return P.fail('signoff_requested');
        t.bp = bp; t.cooldown = 24 * 3600;
        return ov();
      },
      setCap(city, item, cents) {
        const c = st.caps.find((x) => x.item === item);
        const cell = c.cities.find((x) => x.city === city);
        if (cents === false) { delete cell.price; cell.cooldown = 24 * 3600; return ov(); }
        if (cents < c.ref * (100 - st.capRules.below) / 100) return P.fail('cap_too_low');
        if (cents > c.ref * (100 + st.capRules.above) / 100) return P.fail('cap_too_high');
        cell.price = cents; cell.cooldown = 24 * 3600;
        return ov();
      },
      licenseApply(type, city, name) {
        if (!name || name.trim().length < 3) return P.fail('invalid_name');
        const t = st.licenses.types.find((x) => x.key === type);
        const granted = t.npc && !st.licenses.clerkOnDuty;
        st.licenses.mine.push({ id: 30 + st.licenses.mine.length, name: name.trim(), typeLabel: t.label, cityLabel: 'Valentine',
          status: granted ? 'active' : 'pending', validUntil: P.now() + 28 * D, weekly: t.weekly, fee: t.fee });
        return { ok: true, data: st, extra: granted ? 'granted' : 'pending' };
      },
      licenseCancel(id) { st.licenses.mine.find((l) => l.id === id).status = 'cancelled'; return ov(); },
      licenseRenew() { return P.fail('renew_too_early'); },
      licenseQueue() { return P.ok({ list: queue, canIssue: true, canRevoke: true }); },
      licenseDecide(id, approve) {
        const l = queue.find((x) => x.id === id);
        if (l.holder === st.me.name) return P.fail('self_approval');
        l.status = approve ? 'active' : 'rejected';
        return P.ok(true);
      },
      licenseRevoke(id, why) {
        if (!why) return P.fail('reason_required');
        queue.find((x) => x.id === id).status = 'revoked';
        return P.ok(true);
      },
      debtPay(id) {
        const d = st.debts.list.find((x) => x.id === id);
        st.debts.total -= d.rest; d.rest = 0; d.status = 'paid'; d.overdue = false;
        return ov();
      },
      debtLookup(target) {
        return P.ok({ target, name: 'Silas Hollow', list: lookupList, canCollect: true, canManage: true });
      },
      async debtCollect(target, id) {
        await P.sleep(1500);
        lookupList = lookupList.map((d) => d.id === id ? Object.assign({}, d, { rest: 0, status: 'paid', overdue: false }) : d);
        return P.ok(true);
      },
      debtManage(id, action, days) {
        if (action === 'defer' && (days < 1 || days > 14)) return P.fail('invalid_days');
        lookupList = lookupList.map((d) => d.id === id ? Object.assign({}, d, action === 'waive' ? { status: 'waived', rest: 0, overdue: false } : { dueAt: P.now() + days * D, overdue: false }) : d);
        return P.ok(true);
      },
      ledger(city) {
        return P.ok({ city, income7: 184500, spend7: 25000, rows: [
          { at: now - 3600, reason: 'Umsatzsteuer Gemischtwaren', delta: 412, balance: city === 'state' ? 6150000 : 1284000 },
          { at: now - 4 * D, reason: 'Zuweisung Sheriffbüro', delta: -25000, balance: city === 'state' ? 6149588 : 1283588 },
          { at: now - 5 * D, reason: 'Gewerbesteuer Smithfield’s Saloon', delta: 2000, balance: city === 'state' ? 6174588 : 1308588 },
        ] });
      },
      budgetMove(what, city, tkind, target, amount) {
        const c = st.budget.cities.find((x) => x.city === city);
        if (amount < st.budget.min) return P.fail('invalid_amount');
        if (amount > c.balance) return P.fail('treasury_insufficient');
        if (amount > 100000) return P.fail('signoff_requested');
        if (tkind === 'account' && !/^MV-\d{8}$/.test(target)) return P.fail('account_not_found');
        c.balance -= amount;
        return ov();
      },
    },
    posts: {
      'gov:closest': () => ({ ok: true, data: 9 }),
    },
  });
})();
