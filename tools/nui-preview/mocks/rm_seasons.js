/* Beispieldaten: rm_seasons (Ansicht 'almanac') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const trends = (f) => [
    { label: 'Felle & Häute', factor: 1.25 * f, trend: 'up' }, { label: 'Leder', factor: 1.1 * f, trend: 'up' },
    { label: 'Fleisch', factor: 1.05, trend: 'up' }, { label: 'Fisch', factor: 0.85, trend: 'down' },
    { label: 'Feldfrüchte & Mehl', factor: 1.3, trend: 'up' }, { label: 'Kräuter', factor: 0.7, trend: 'down' },
    { label: 'Honig & Wachs', factor: 1.0, trend: 'flat' }, { label: 'Brennstoff', factor: 1.4, trend: 'up' },
    { label: 'Bauholz', factor: 0.95, trend: 'down' }, { label: 'Erz & Metall', factor: 1.0, trend: 'flat' },
  ];
  const yields = [
    { label: 'Jagd', factor: 0.8, trend: 'down' }, { label: 'Fallenstellerei', factor: 1.2, trend: 'up' }, { label: 'Angeln', factor: 0.5, trend: 'down' },
    { label: 'Ackerbau', factor: 0, trend: 'down' }, { label: 'Kräutersammeln', factor: 0.4, trend: 'down' }, { label: 'Imkerei', factor: 0.25, trend: 'down' },
    { label: 'Holzschlag', factor: 1.1, trend: 'up' }, { label: 'Bergbau', factor: 1.0, trend: 'flat' },
  ];
  const demand = () => [
    { id: 11, city: 'valentine', cityLabel: 'Valentine', label: 'Brennholz', qty: 400, left: 260, unit: 38 },
    { id: 12, city: 'valentine', cityLabel: 'Valentine', label: 'Mehl', qty: 120, left: 0, unit: 95 },
    { id: 13, city: 'valentine', cityLabel: 'Valentine', label: 'Pökelfleisch', qty: 80, left: 44, unit: 140 },
    { id: 21, city: 'saint_denis', cityLabel: 'Saint Denis', label: 'Kohle', qty: 600, left: 410, unit: 52 },
    { id: 22, city: 'saint_denis', cityLabel: 'Saint Denis', label: 'Felle (gut)', qty: 60, left: 18, unit: 610 },
    { id: 31, city: 'strawberry', cityLabel: 'Strawberry', label: 'Bauholz-Stämme', qty: 150, left: 150, unit: 85 },
  ];
  let rows = demand();
  let left = 42000;
  const base = (extra) => Object.assign({
    calendar: { label: '14. Dezember 1889', seasonLabel: 'Winter', seasonDay: 3, seasonDays: 7, nextLabel: 'Frühling', progress: 38 },
    seasonText: 'Schnee in den Bergen, die Flüsse frieren an den Rändern. Felle und Brennstoff sind gefragt; auf den Feldern wächst nichts.',
    regionLabel: 'New Hanover',
    weather: [
      { label: 'Ambarino', type: 'SNOW', temp: -9, here: false }, { label: 'New Hanover', type: 'OVERCAST', temp: 2, here: true },
      { label: 'Lemoyne', type: 'DRIZZLE', temp: 8 }, { label: 'West Elizabeth', type: 'SUNNY', temp: 5 }, { label: 'New Austin', type: 'HIGHPRESSURE', temp: 14 },
    ],
    events: [
      { label: 'Kälteeinbruch', regionLabel: 'Ambarino', endsAt: now + 20 * 3600, text: 'Strenger Frost: Fallen fangen besser, Fische beißen kaum.' },
      { label: 'Holzmangel', regionLabel: 'landesweit', endsAt: now + 30 * 3600, text: 'Die Städte zahlen mehr für Brennholz und Kohle.' },
    ],
    trends: trends(1), yields,
    demandEnabled: true, demand: P.clone(rows), dailyLeft: left, maxPerDelivery: 50, depot: null,
  }, extra || {});

  P.define({
    title: 'Almanach',
    errors: ['not_at_depot', 'demand_full', 'daily_cap', 'missing_items', 'treasury_empty', 'rate_limited'],
    scenes: [
      { label: 'Almanach (Kalender)', view: 'almanac', data: () => { rows = demand(); left = 42000; return base(); } },
      { label: 'Almanach: ruhige Zeiten', view: 'almanac', data: () => base({ events: [], seasonText: '', regionLabel: null, demandEnabled: false }) },
      { label: 'Stadtlager Valentine (Liefern)', view: 'almanac', data: () => base({ depot: { city: 'valentine', cityLabel: 'Valentine', label: 'Stadtlager Valentine' } }),
        hint: 'Lieferung bedingt gebucht: nie mehr als offen, Tagesdeckel je Charakter' },
    ],
    events: [
      { label: 'Server: Almanach neu laden', run: () => P.send('refresh') },
    ],
    calls: {
      almanac() { return P.ok(base()); },
      deliver(id, n) {
        const r = rows.find((x) => x.id === id);
        if (!r || r.left <= 0) return P.fail('demand_full');
        const qty = Math.min(n, r.left, 50, Math.floor(left / r.unit));
        if (qty < 1) return P.fail('daily_cap');
        r.left -= qty;
        left -= qty * r.unit;
        return P.ok(base({ depot: { city: 'valentine', cityLabel: 'Valentine', label: 'Stadtlager Valentine' }, demand: P.clone(rows), dailyLeft: left,
          result: { qty, label: r.label, amount: qty * r.unit } }));
      },
    },
  });
})();
