/* Beispieldaten: rm_shops (Ansicht 'shop') */
(() => {
  const P = window.Preview;
  const now = P.now();
  const it = (name, label, category, price, o) => Object.assign({ name, label, category, price, listPrice: price, base: price, enabled: true,
    minPrice: Math.floor(price * 0.8), maxPrice: Math.floor(price * 1.6), buy: 0, maxBuy: 0 }, o || {});
  const items = [
    it('consumable_bread', 'Brot', 'food', 35, { stock: 24, max: 40, buy: 10, maxBuy: 15 }),
    it('consumable_beans', 'Dosenbohnen', 'food', 60, { stock: 18, max: 30 }),
    it('consumable_peach', 'Dosenpfirsiche', 'food', 75, { stock: 0, max: 30 }),
    it('consumable_coffee', 'Kaffee', 'drink', 40, { stock: 30, max: 50 }),
    it('consumable_water', 'Wasserflasche', 'drink', 25, { stock: 40, max: 60 }),
    it('kit_camp', 'Lagerausrüstung', 'tools', 1500, { stock: 3, max: 5, wholesale: 1100 }),
    it('provision_lantern', 'Laterne', 'tools', 450, { stock: 6, max: 10, wholesale: 300 }),
    it('horse_oats', 'Hafer', 'horse', 90, { stock: 20, max: 40, buy: 30, maxBuy: 45 }),
    it('horse_carrot', 'Karotten', 'horse', 20, { stock: 45, max: 60, buy: 6, maxBuy: 10 }),
    it('kit_horse_brush', 'Pferdebürste', 'horse', 250, { stock: 4, max: 8 }),
    it('tonic_health', 'Gesundheitstonikum', 'medicine', 180, { stock: 12, max: 20 }),
    it('tonic_laudanum', 'Laudanum', 'medicine', 650, { stock: 5, max: 10, prescription: true }),
    it('herb_ginseng', 'Ginseng', 'herbs', 50, { stock: 8, max: 30, buy: 15, maxBuy: 25 }),
    it('herb_yarrow', 'Schafgarbe', 'herbs', 40, { stock: 14, max: 30, buy: 12, maxBuy: 20 }),
  ];
  const shop = {
    id: 'valentine_general', label: 'Gemischtwaren Valentine', mode: 'staff', taxPercent: 5, currency: 'cash', receiptMin: 500,
    limits: { maxCount: 50, maxLines: 20 }, buyback: true, open: true, items,
    staff: { funds: 48210, caps: { 'shop.manage': {}, 'shop.restock': {}, 'shop.set_price': {} } },
  };
  const ledger = [
    { ts: now - 600, kind: 'sale', label: 'Kaffee', qty: 3, total: 120, tax: 6 },
    { ts: now - 1500, kind: 'buyback', label: 'Ginseng', qty: 5, total: 75 },
    { ts: now - 3600, kind: 'restock', label: 'Hafer', qty: 10 },
    { ts: now - 5400, kind: 'price', label: 'Laterne', unit_price: 450 },
    { ts: now - 7200, kind: 'open' },
  ];
  const cat = () => shop;
  const find = (n) => items.find((i) => i.name === n);
  const customer = () => Object.assign({}, shop, { staff: null, asStaff: false });

  P.define({
    title: 'Laden',
    errors: ['insufficient_funds', 'cannot_carry', 'price_changed', 'no_prescription', 'daily_limit', 'shop_closed'],
    scenes: [
      { label: 'Kunde (Personal da)', view: 'shop', data: customer },
      { label: 'Kunde (Selbstbedienung)', view: 'shop', data: () => Object.assign(customer(), { mode: 'self', markup: 15 }) },
      { label: 'Kunde (Gold-Laden)', view: 'shop', data: () => Object.assign(customer(), { mode: 'npc', currency: 'gold', label: 'Juwelier Saint Denis', buyback: false }) },
      { label: 'Geschlossen', view: 'shop', data: () => Object.assign(customer(), { mode: null, closedReason: 'shop_closed' }) },
      { label: 'Personal (Verwaltung)', view: 'shop', data: () => Object.assign({}, shop, { asStaff: true }) },
    ],
    calls: {
      buy(id, lines, total, receipt) {
        if (!Array.isArray(lines) || !lines.length) return P.fail('invalid_input');
        for (const l of lines) {
          const x = find(l.item);
          if (x.stock !== undefined && x.stock < l.count) return { ok: false, data: 'out_of_stock', extra: l.item };
        }
        lines.forEach((l) => { const x = find(l.item); if (x.stock !== undefined) x.stock -= l.count; });
        shop.staff.funds += total;
        ledger.unshift({ ts: P.now(), kind: 'sale', label: lines.map((l) => find(l.item).label).join(', '), qty: lines.reduce((a, l) => a + l.count, 0), total, tax: Math.floor(total * 0.05) });
        return P.ok({ catalog: customer(), total, receipt: receipt ? 'Q-' + (1000 + ledger.length) : null });
      },
      sell(id, name, count) {
        const x = find(name);
        if (x.stock + count > x.max) return { ok: false, data: 'stock_full', extra: x.max - x.stock };
        x.stock += count;
        return P.ok({ catalog: customer(), total: x.buy * count });
      },
      setOpen(id, open) { shop.open = open; return P.ok(cat()); },
      setPrice(id, name, price) {
        const x = find(name);
        if (price < x.minPrice || price > x.maxPrice) return { ok: false, data: 'price_out_of_bounds', extra: { min: x.minPrice, max: x.maxPrice } };
        x.price = price; x.listPrice = price; return P.ok(cat());
      },
      setBuyPrice(id, name, price) { const x = find(name); if (price > x.maxBuy) return P.fail('amount_exceeds_limit'); x.buy = price; return P.ok(cat()); },
      setEnabled(id, name, v) { find(name).enabled = !!v; return P.ok(cat()); },
      restock(id, name, n) { const x = find(name); x.stock = Math.min(x.max, x.stock + n); return P.ok(cat()); },
      wholesale(id, name, n) {
        const x = find(name);
        if (shop.staff.funds < x.wholesale * n) return P.fail('insufficient_job_funds');
        shop.staff.funds -= x.wholesale * n; x.stock = Math.min(x.max, x.stock + n); return P.ok(cat());
      },
      ledger() { return P.ok({ funds: shop.staff.funds, rows: ledger }); },
    },
  });
})();
