/* Beispieldaten: rm_economy_jobs (Warenboerse, Betriebsbuero, Station, Feld) */
(() => {
  const P = window.Preview;
  const now = P.now();
  const D = 86400;
  const goods = [
    { item: 'wheat', label: 'Weizen', sell: 32, buy: 44, base: 35, min: 20, max: 60, factor: 92, stock: 640, target: 500, have: 40 },
    { item: 'corn', label: 'Mais', sell: 28, buy: 38, base: 28, min: 18, max: 50, factor: 100, stock: 400, target: 400, have: 0 },
    { item: 'pelt_deer', label: 'Hirschfell', sell: 310, buy: null, base: 300, min: 200, max: 450, factor: 104, stock: 38, target: 50, have: 3 },
    { item: 'coal', label: 'Kohle', sell: 18, buy: 26, base: 20, min: 12, max: 35, factor: 87, stock: 2300, target: 1500, have: 0 },
    { item: 'whiskey_crate', label: 'Kiste Whiskey', sell: 1450, buy: 1900, base: 1500, min: 1000, max: 2200, factor: 112, stock: 6, target: 20, have: 1 },
    { item: 'seed_wheat', label: 'Weizensaat', sell: 6, buy: 9, base: 7, min: 4, max: 12, factor: 100, stock: 900, target: 900, have: 0 },
  ];
  const market = {
    exchange: { id: 'valentine', label: 'Warenbörse Valentine', cityLabel: 'Valentine' }, cash: 3120, taxBp: 300, maxPerTrade: 50, spread: 30,
    room: 18200, cap: 25000, goods,
    businesses: [
      { job: 'emerald_ranch', label: 'Emerald Ranch', onDuty: true, room: 120000, wholesale: true, funds: 486000 },
      { job: 'valentine_saloon', label: 'Saloon Valentine', onDuty: false, room: 40000 },
    ],
    orders: [
      { id: 71, label: 'Weizen', jobLabel: 'Mühle Strawberry', quantity: 200, left: 120, unit: 38, expires: now + 2 * D, have: 40 },
      { id: 74, label: 'Hirschfell', jobLabel: 'Gerberei Rhodes', quantity: 10, left: 10, unit: 340, expires: now + 4 * D, have: 3 },
      { id: 75, label: 'Kiste Whiskey', jobLabel: 'Emerald Ranch', quantity: 5, left: 5, unit: 1600, expires: now + D, have: 1, own: true },
    ],
    contracts: [
      { id: 12, title: 'Winterfutter für Fort Wallace', label: 'Weizen', jobLabel: 'Emerald Ranch', clientLabel: 'US-Armee', quantity: 300, delivered: 180, reward: 150000, due: now + 5 * D, have: 40, onDuty: true },
    ],
    freight: [{ job: 'emerald_ranch', label: 'Emerald Ranch' }],
  };
  const office = {
    business: { job: 'emerald_ranch', label: 'Emerald Ranch', cityLabel: 'Valentine' }, onDuty: true, funds: 486000, room: 120000, canPost: true,
    stations: ['Futtermühle', 'Räucherkammer'],
    contracts: [{ title: 'Winterfutter für Fort Wallace', label: 'Weizen', delivered: 180, quantity: 300, clientLabel: 'US-Armee', reward: 150000, due: now + 5 * D }],
    goods: goods.filter((g) => g.buy),
    limits: { maxQty: 500, minDays: 1, maxDays: 7, maxOpen: 4 },
    orders: [
      { id: 75, label: 'Kiste Whiskey', delivered: 0, quantity: 5, unit: 1600, escrow: 8000, status: 'open', expires: now + D },
      { id: 60, label: 'Kohle', delivered: 400, quantity: 400, unit: 22, escrow: 0, status: 'done' },
      { id: 52, label: 'Mais', delivered: 40, quantity: 100, unit: 30, escrow: 0, status: 'expired' },
    ],
  };
  const station = {
    id: 'emerald_mill', label: 'Futtermühle', jobLabel: 'Emerald Ranch', maxSeconds: 60,
    recipes: [
      { key: 'feed', label: 'Pferdefutter mahlen', seconds: 20, max: 8, output: { count: 2, label: 'Pferdefutter' },
        inputs: [{ label: 'Weizen', need: 5, have: 40 }, { label: 'Mais', need: 2, have: 16 }] },
      { key: 'flour', label: 'Mehl mahlen', seconds: 15, max: 0, output: { count: 1, label: 'Sack Mehl' }, inputs: [{ label: 'Weizen', need: 10, have: 4 }] },
    ],
  };
  const field = (state) => ({
    id: 3, label: 'Weizenfeld Ost', season: 'summer', state, cropLabel: state === 'empty' ? '' : 'Weizen',
    readyAt: now + 5 * 3600, sowTool: true, sowToolLabel: 'Säsack', harvestTool: true, harvestToolLabel: 'Sense',
    crops: [
      { key: 'wheat', label: 'Weizen', inSeason: true, growHours: 6, seeds: 10, seedLabel: 'Weizensaat', have: 24 },
      { key: 'corn', label: 'Mais', inSeason: true, growHours: 8, seeds: 8, seedLabel: 'Maissaat', have: 0 },
      { key: 'pumpkin', label: 'Kürbis', inSeason: false, growHours: 10, seeds: 4, seedLabel: 'Kürbiskerne', have: 6 },
    ],
  });

  const withResult = (base, result) => P.ok(Object.assign(P.clone(base), { result }));
  P.define({
    title: 'Wirtschaft',
    errors: ['not_at_exchange', 'daily_cap', 'missing_items', 'insufficient_job_funds', 'amount_exceeds_limit', 'price_out_of_band', 'not_on_duty'],
    scenes: [
      { label: 'Warenbörse (Rancher im Dienst)', view: 'market', data: () => market },
      { label: 'Warenbörse (Fremder)', view: 'market', data: () => Object.assign(P.clone(market), { businesses: [], contracts: [], freight: [] }) },
      { label: 'Betriebsbüro', view: 'office', data: () => office },
      { label: 'Station: Futtermühle', view: 'station', data: () => station },
      { label: 'Feld: brach', view: 'field', data: () => field('empty') },
      { label: 'Feld: wächst', view: 'field', data: () => field('growing') },
      { label: 'Feld: erntereif', view: 'field', data: () => field('ready') },
    ],
    events: [
      { label: 'Arbeit (Fortschritt)', run: (P) => P.work('Weizen wird gedroschen …', 4) },
    ],
    calls: {
      sell(item, qty, job) {
        const g = goods.find((x) => x.item === item);
        if (qty > g.have) return P.fail('missing_items');
        const sold = job ? qty : Math.min(qty, Math.floor(market.room / g.sell));
        if (sold <= 0) return P.fail('daily_cap');
        const gross = sold * g.sell; const tax = Math.floor(gross * market.taxBp / 10000);
        g.have -= sold; g.stock += sold; g.factor = Math.max(60, g.factor - Math.ceil(sold / 10));
        if (!job) { market.room -= gross; market.cash += gross - tax; }
        return withResult(market, { sold, asked: qty, gross, tax, net: gross - tax, job: !!job });
      },
      orderDeliver(id, qty) {
        const o = market.orders.find((x) => x.id === id);
        const gross = qty * o.unit; const tax = Math.floor(gross * market.taxBp / 10000);
        o.left -= qty; o.have -= qty; market.cash += gross - tax;
        const g = goods.find((x) => x.label === o.label); if (g) g.have -= qty;
        market.orders.forEach((x) => { if (x.label === o.label) x.have = g ? g.have : x.have; });
        return withResult(market, { delivered: qty, net: gross - tax, tax });
      },
      wholesale(job, item, qty) {
        const g = goods.find((x) => x.item === item);
        const cost = g.buy * qty; const tax = Math.floor(cost * market.taxBp / 10000);
        const b = market.businesses.find((x) => x.job === job);
        if (cost + tax > b.funds) return P.fail('insufficient_job_funds');
        if (cost + tax > 200000) return P.fail('amount_exceeds_limit');
        b.funds -= cost + tax; g.stock -= qty;
        return withResult(market, { bought: qty, cost: cost + tax, tax });
      },
      contractDeliver(id, qty) {
        const c = market.contracts.find((x) => x.id === id);
        c.delivered += qty; c.have -= qty;
        return withResult(market, { delivered: qty, contract: id });
      },
      async freightOpen() { await P.sleep(300); return P.ok(true); },
      orderPost(item, qty, unit, days) {
        const g = office.goods.find((x) => x.item === item);
        if (unit < g.min || unit > g.max) return P.fail('price_out_of_band');
        if (office.orders.filter((o) => o.status === 'open').length >= office.limits.maxOpen) return P.fail('too_many_orders');
        if (unit * qty > office.funds) return P.fail('insufficient_job_funds');
        office.funds -= unit * qty;
        office.orders.unshift({ id: 80 + office.orders.length, label: g.label, delivered: 0, quantity: qty, unit, escrow: unit * qty, status: 'open', expires: P.now() + days * D });
        return P.ok(office);
      },
      orderCancel(id) {
        const o = office.orders.find((x) => x.id === id);
        office.funds += o.escrow; o.escrow = 0; o.status = 'cancelled';
        return P.ok(office);
      },
      async process(id, key, n) {
        const r = station.recipes.find((x) => x.key === key);
        await P.progress(r.label + ' …', Math.min(5, Math.ceil(r.seconds * n / 20)));
        return P.ok({ result: { count: r.output.count * n, label: r.output.label } });
      },
      async fieldSow() { await P.progress('Säen …', 3); return P.ok(true); },
      async fieldHarvest() {
        await P.progress('Ernten …', 4);
        return P.ok({ result: { count: 36, label: 'Weizen' } });
      },
    },
  });
})();
