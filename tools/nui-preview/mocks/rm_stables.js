/* Beispieldaten: rm_stables (Ansichten 'stable' und 'brand') */
(() => {
  const P = window.Preview;
  const now = P.now();
  const H = 3600;
  const stats = (h, s, sp, a) => ({ health: h, stamina: s, speed: sp, accel: a });
  const st = {
    stable: { key: 'valentine', label: 'Mietstall Valentine', city: 'valentine', cityLabel: 'Valentine', wagons: true },
    cash: 48250,
    limits: { horses: 4, wagons: 2 },
    fees: { papers: 500, transferMinutes: 20, recoveryHours: 2 },
    horses: [
      { id: 1042, name: 'Black Bess', breedLabel: 'Kentucky Saddler', coat: 'Rappe', gender: 'mare', genderLabel: 'Stute', stage: 'adult', ageDays: 41,
        status: 'stabled', here: true, stableLabel: 'Mietstall Valentine', ridable: true, origin: 'catalog', stats: stats(52, 55, 54, 51),
        bond: 64, hunger: 72, clean: 58, ailments: [], value: 5230, buyback: 2615 },
      { id: 1107, name: 'Graufell', breedLabel: 'Mustang', coat: '', gender: 'stallion', genderLabel: 'Hengst', stage: 'adult', ageDays: 33,
        status: 'stabled', here: false, stableLabel: 'Mietstall Strawberry', ridable: true, origin: 'wild', stats: stats(66, 70, 63, 61),
        bond: 22, hunger: 40, clean: 35, ailments: [], value: 9640, buyback: 4820, transferFee: 1150 },
      { id: 1188, name: 'Rotfuchs', breedLabel: 'Tennessee Walker', coat: 'Fuchs', gender: 'mare', genderLabel: 'Stute', stage: 'adult', ageDays: 58,
        status: 'injured', here: true, stableLabel: 'Mietstall Valentine', ridable: true, origin: 'catalog', stats: stats(48, 50, 51, 49),
        bond: 81, hunger: 12, clean: 18, ailments: [{ key: 'lame', label: 'Lahmt' }, { key: 'colic', label: 'Kolik' }], value: 4800, buyback: 2400, recoverFee: 1500 },
      { id: 1203, name: 'Fohlen von Black Bess', breedLabel: 'Kentucky Saddler', coat: 'Rappe', gender: 'stallion', genderLabel: 'Hengst', stage: 'foal', ageDays: 1,
        status: 'stabled', here: true, stableLabel: 'Mietstall Valentine', ridable: false, origin: 'bred', generation: 2, stats: stats(53, 57, 55, 52),
        bond: 10, hunger: 90, clean: 95, ailments: [], value: 1830, buyback: 549 },
    ],
    wagons: [
      { id: 311, name: 'Alte Martha', label: 'Farmwagen', status: 'stabled', here: true, stableLabel: 'Mietstall Valentine', buyback: 6000 },
      { id: 318, name: 'Postkutsche', label: 'Planwagen', status: 'transfer', here: false, stableLabel: 'Mietstall Rhodes', license: 'coach', transferAt: now + 14 * 60 },
    ],
    catalog: [
      { idx: 1, breedLabel: 'Kentucky Saddler', coat: 'Rappe', tier: 'basic', stats: stats(45, 50, 50, 50), price: 5000, tax: 250 },
      { idx: 3, breedLabel: 'Morgan', coat: 'Brauner', tier: 'basic', stats: stats(45, 45, 45, 50), price: 5500, tax: 275 },
      { idx: 5, breedLabel: 'Tennessee Walker', coat: 'Fuchs', tier: 'basic', stats: stats(50, 50, 50, 50), price: 6000, tax: 300 },
      { idx: 7, breedLabel: 'American Standardbred', coat: 'Falbe', tier: 'mid', stats: stats(50, 60, 65, 55), price: 13000, tax: 650 },
      { idx: 8, breedLabel: 'Nokota', coat: 'Apfelschimmel', tier: 'mid', stats: stats(60, 60, 55, 60), price: 13000, tax: 650 },
      { idx: 10, breedLabel: 'American Paint', coat: 'Tobiano', tier: 'mid', stats: stats(50, 55, 55, 60), price: 14000, tax: 700 },
    ],
    stock: [
      { id: 990, name: 'Salbei', breedLabel: 'Appaloosa', coat: 'Tigerschecke', genderLabel: 'Stute', stage: 'adult', ageDays: 30, status: 'stabled', here: true,
        stableLabel: 'Mietstall Valentine', origin: 'wild', stats: stats(58, 57, 56, 55), ailments: [], value: 13300, price: 15900, tax: 795 },
    ],
    wagonShop: [
      { idx: 1, label: 'Handwagen', price: 3500, tax: 175 }, { idx: 3, label: 'Einspänner (Buggy)', price: 9000, tax: 450 },
      { idx: 5, label: 'Planwagen', price: 18000, tax: 900, license: 'coach' }, { idx: 7, label: 'Kutsche', price: 40000, tax: 2000, license: 'coach' },
    ],
    nearby: [{ id: 7, name: 'Abigail Hayes' }, { id: 12, name: 'Jeb Whitaker' }],
    job: {
      funds: 182400, onDuty: true, stockMax: 12, manage: true, trade: true, care: true,
      stock: [
        { id: 990, name: 'Salbei', breedLabel: 'Appaloosa', coat: 'Tigerschecke', genderLabel: 'Stute', stage: 'adult', ageDays: 30, status: 'stabled', here: true,
          stableLabel: 'Mietstall Valentine', origin: 'wild', stats: stats(58, 57, 56, 55), ailments: [], value: 13300, salePrice: 15900, bandMin: 9310, bandMax: 21280 },
        { id: 995, name: 'Kiesel', breedLabel: 'Mustang', coat: '', genderLabel: 'Hengst', stage: 'adult', ageDays: 30, status: 'stabled', here: true,
          stableLabel: 'Mietstall Valentine', origin: 'wild', stats: stats(61, 66, 58, 60), ailments: [], value: 9200, salePrice: 0, bandMin: 6440, bandMax: 14720 },
      ],
      recovering: [{ id: 877, name: 'Donner', breedLabel: 'Shire', recoverAt: now + 70 * 60 }],
    },
    pool: {
      entries: [
        { label: 'Dienstpferd (Morgan)', job: 'sheriff', type: 'animal', model: 'A_C_Horse_Morgan_Bay', out: 1, maxOut: 1 },
        { label: 'Dienstpferd (Kentucky)', job: 'sheriff', type: 'animal', model: 'A_C_Horse_KentuckySaddle_Black', out: 0, maxOut: 1 },
        { label: 'Gefangenenwagen', job: 'sheriff', type: 'vehicle', model: 'wagonPrison01x', out: 0, maxOut: 1 },
      ],
      mine: [],
    },
  };
  let nextId = 1300;
  const ov = () => P.ok(st);
  const horse = (id) => st.horses.find((x) => x.id === id);
  const validName = (n) => typeof n === 'string' && n.trim().length >= 2 && n.trim().length <= 24 && /^[\p{L}\d .'-]+$/u.test(n.trim()) && /\p{L}/u.test(n);

  P.define({
    title: 'Stall',
    errors: ['not_at_stable', 'horse_limit', 'insufficient_funds', 'no_capability', 'rate_limited'],
    scenes: [
      { label: 'Stall Valentine', view: 'stable', data: () => st },
      { label: 'Stall ohne Job', view: 'stable', data: () => Object.assign({}, st, { job: null, pool: null, stock: [] }) },
      { label: 'Brandzeichen (eigenes)', view: 'brand', data: { name: 'Black Bess', id: 1042, ownerName: 'Arthur Callahan', breedLabel: 'Kentucky Saddler',
        genderLabel: 'Stute', stage: 'adult', stableLabel: 'Mietstall Valentine', papers: true, serial: 'HP-1889-04417', ailments: [] } },
      { label: 'Brandzeichen (gestohlen)', view: 'brand', data: { name: 'Sturmlauf', id: 877, stolen: true, ownerName: 'Martha Greene', breedLabel: 'Nokota',
        genderLabel: 'Hengst', stage: 'adult', stableLabel: 'Mietstall Rhodes', papers: false, ailments: [{ label: 'Entzündung' }] } },
      { label: 'Brandzeichen (fremd)', view: 'brand', data: { foreign: true, id: 1107, breedLabel: 'Mustang', genderLabel: 'Hengst', stage: 'adult' } },
      { label: 'Kein Brandzeichen', view: 'brand', data: { unbranded: true } },
      { label: 'Dienstpferd', view: 'brand', data: { pool: true, jobLabel: 'Sheriff-Büro New Hanover' } },
    ],
    calls: {
      retrieve(id) { const x = horse(id); if (!x) return P.fail('not_found'); if (!x.ridable) return P.fail('too_young'); x.status = 'out'; return P.ok(true); },
      store(id) { const x = horse(id); x.status = 'stabled'; x.here = true; x.stableLabel = st.stable.label; return ov(); },
      dismiss(id) { const x = horse(id); x.status = 'stabled'; return ov(); },
      transfer(id) {
        const x = horse(id);
        if (st.cash < x.transferFee) return P.fail('insufficient_funds');
        st.cash -= x.transferFee; x.status = 'transfer'; x.transferAt = P.now() + 20 * 60; return ov();
      },
      recover(id) { const x = horse(id); st.cash -= x.recoverFee; x.recoverAt = P.now() + 2 * H; delete x.recoverFee; return ov(); },
      rename(id, n) { if (!validName(n)) return P.fail('invalid_name'); horse(id).name = n.trim(); return ov(); },
      papers() { if (st.cash < st.fees.papers) return P.fail('insufficient_funds'); st.cash -= st.fees.papers; return ov(); },
      reportStolen(id, flag) { horse(id).stolen = !!flag; return ov(); },
      sellNpc(id) {
        const x = horse(id);
        if (x.origin === 'wild' && x.ageDays < 1) return P.fail('too_new');
        st.cash += x.buyback; st.horses = st.horses.filter((h) => h.id !== id); return ov();
      },
      async sellPlayer(id, target, price) {
        await P.sleep(1400);
        if (target === 12) return P.fail('declined');
        st.cash += price - Math.floor(price * 0.05); st.horses = st.horses.filter((h) => h.id !== id); return ov();
      },
      buyHorse(idx, gender, name) {
        const c = st.catalog.find((x) => x.idx === idx);
        if (!validName(name)) return P.fail('invalid_name');
        if (st.horses.length >= st.limits.horses) return P.fail('horse_limit');
        if (st.cash < c.price + c.tax) return P.fail('insufficient_funds');
        st.cash -= c.price + c.tax;
        st.horses.push({ id: nextId++, name: name.trim(), breedLabel: c.breedLabel, coat: c.coat, gender, genderLabel: gender === 'mare' ? 'Stute' : 'Hengst',
          stage: 'adult', ageDays: 30, status: 'stabled', here: true, stableLabel: st.stable.label, ridable: true, origin: 'catalog', stats: c.stats,
          bond: 0, hunger: 100, clean: 100, ailments: [], value: c.price, buyback: Math.floor(c.price / 2) });
        return ov();
      },
      buyStock(id, price) {
        const x = st.stock.find((s) => s.id === id);
        if (!x || x.price !== price) return P.fail('price_changed');
        if (st.horses.length >= st.limits.horses) return P.fail('horse_limit');
        if (st.cash < x.price + x.tax) return P.fail('insufficient_funds');
        st.cash -= x.price + x.tax;
        st.stock = st.stock.filter((s) => s.id !== id);
        st.job.stock = st.job.stock.filter((s) => s.id !== id);
        st.horses.push(Object.assign({}, x, { ridable: true, bond: 0, hunger: 100, clean: 100, buyback: Math.floor(x.value / 2), gender: 'mare' }));
        return ov();
      },
      buyWagon(idx, name) {
        const w = st.wagonShop.find((x) => x.idx === idx);
        if (st.wagons.length >= st.limits.wagons) return P.fail('wagon_limit');
        if (st.cash < w.price + w.tax) return P.fail('insufficient_funds');
        st.cash -= w.price + w.tax;
        st.wagons.push({ id: nextId++, name, label: w.label, status: 'stabled', here: true, stableLabel: st.stable.label, license: w.license, buyback: Math.floor(w.price / 2) });
        return ov();
      },
      wagonRetrieve(id) { st.wagons.find((w) => w.id === id).status = 'out'; return P.ok(true); },
      wagonStore(id) { st.wagons.find((w) => w.id === id).status = 'stabled'; return ov(); },
      wagonTransfer(id) { const w = st.wagons.find((x) => x.id === id); w.status = 'transfer'; w.transferAt = P.now() + 20 * 60; return ov(); },
      sellWagonNpc(id) { const w = st.wagons.find((x) => x.id === id); st.cash += w.buyback; st.wagons = st.wagons.filter((x) => x.id !== id); return ov(); },
      stockPrice(id, p) {
        const x = st.job.stock.find((s) => s.id === id);
        if (p !== 0 && (p < x.bandMin || p > x.bandMax)) return P.fail('price_out_of_band');
        x.salePrice = p;
        st.stock = st.job.stock.filter((s) => s.salePrice > 0).map((s) => Object.assign({}, s, { price: s.salePrice, tax: Math.floor(s.salePrice * 0.05) }));
        return ov();
      },
      stockRename(id, n) { if (!validName(n)) return P.fail('invalid_name'); st.job.stock.find((s) => s.id === id).name = n; return ov(); },
      jobOffers(target) {
        const name = (st.nearby.find((p) => p.id === target) || {}).name || '?';
        return P.ok({ target, name, horses: [
          { id: 640, name: 'Mesa', breedLabel: 'Morgan', coat: 'Palomino', genderLabel: 'Stute', stage: 'adult', ageDays: 90, status: 'stabled', here: true,
            stableLabel: st.stable.label, stats: stats(47, 46, 46, 52), ailments: [], value: 5600, maxPrice: 5040 },
          { id: 655, name: 'Coyote', breedLabel: 'Mustang', coat: '', genderLabel: 'Hengst', stage: 'adult', ageDays: 31, status: 'stabled', here: true,
            stableLabel: st.stable.label, origin: 'wild', stats: stats(60, 64, 61, 59), ailments: [], value: 9100, maxPrice: 8190, tooNew: true },
        ] });
      },
      async jobBuy(target, id, price) {
        await P.sleep(1200);
        st.job.funds -= price;
        st.job.stock.push({ id, name: 'Mesa', breedLabel: 'Morgan', coat: 'Palomino', genderLabel: 'Stute', stage: 'adult', ageDays: 90, status: 'stabled', here: true,
          stableLabel: st.stable.label, stats: stats(47, 46, 46, 52), ailments: [], value: 5600, salePrice: 0, bandMin: 3920, bandMax: 8960 });
        return ov();
      },
      careRecover(id) { st.job.recovering = st.job.recovering.filter((x) => x.id !== id); return ov(); },
      poolOut(job, model) { const e = st.pool.entries.find((x) => x.model === model); e.out += 1; st.pool.mine = [model]; return P.ok(true); },
      poolReturn() { st.pool.entries.forEach((e) => { if (st.pool.mine.includes(e.model)) e.out -= 1; }); st.pool.mine = []; return ov(); },
    },
  });
})();
