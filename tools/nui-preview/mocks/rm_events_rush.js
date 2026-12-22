/* Beispieldaten: rm_events_rush (Ansichten 'rush' und 'assay') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const rush = (o) => Object.assign({
    id: 9, label: 'Goldrausch', siteLabel: 'Biegung am Dakota River', method: 'pan', stage: 7, endsAt: now + 4 * 3600 + 1200, claims: 3,
    here: null, yields: [{ label: 'Goldstaub' }, { label: 'Goldnugget' }], mine: false, claimRadius: 10, fee: 1500, bonusBp: 2500,
    licensed: true, stakes: 1, canStake: true, stakeWhy: null, tool: true, dailyUsed: 34, dailyCap: 120, now,
  }, o || {});
  let sold = 18450;
  const prices = () => [
    { item: 'provision_gold_dust', label: 'Goldstaub', unit: 172, base: 180, saturation: 9, have: 23 },
    { item: 'provision_gold_nugget', label: 'Goldnugget', unit: 690, base: 900, saturation: 31, have: 2 },
    { item: 'provision_silver_ore', label: 'Silbererz', unit: 95, base: 120, saturation: 26, have: 0 },
    { item: 'valuable_amethyst', label: 'Amethyst', unit: 600, base: 600, saturation: 0, have: 1 },
    { item: 'valuable_diamond', label: 'Diamant', unit: 4100, base: 6000, saturation: 54, have: 0 },
  ];
  const assay = () => ({ office: 'valentine', label: 'Probieramt Valentine', prices: prices(), sold, cap: 60000, maxPerSale: 50, floorBp: 2500, halfLife: 18, now });

  P.define({
    title: 'Rausch-Ereignisse & Probieramt',
    errors: ['no_license', 'no_stakes', 'outside_rush', 'too_close_to_claim', 'foreign_claim', 'spot_cooldown', 'daily_limit', 'rush_over', 'daily_cap'],
    scenes: [
      { label: 'Goldrausch: Claim abstecken', view: 'rush', data: () => rush(), hint: 'Schürfschein, Pflöcke, Gebühr an die Stadt; Abstand zu anderen Claims' },
      { label: 'Goldrausch: zu nah an fremdem Claim', view: 'rush', data: () => rush({ here: { owner: 'Claim von Obadiah Finch' }, canStake: false, stakeWhy: 'too_close_to_claim' }) },
      { label: 'Silberader: eigener Claim', view: 'rush', data: () => rush({ label: 'Silberfund', siteLabel: 'Grizzly-Kamm', method: 'mine', stage: 3, mine: true, here: { owner: 'Euer Claim' },
        yields: [{ label: 'Silbererz' }, { label: 'Kupfererz' }], dailyUsed: 96 }), hint: 'Vorrat fast erschöpft; eigener Claim mit Fundbonus' },
      { label: 'Ohne Schürfschein', view: 'rush', data: () => rush({ licensed: false, stakes: 0 }) },
      { label: 'Probieramt: Ankauf mit Sättigung', view: 'assay', data: () => assay(), hint: 'Preis sinkt mit verkaufter Menge; Tagesgrenze je Person' },
    ],
    events: [],
    calls: {
      rStake() { return P.ok({ view: rush({ mine: true, here: { owner: 'Euer Claim' }, stakes: 0, claims: 4 }), result: { label: 'Claim abgesteckt (15,00 $ an die Stadtkasse)' } }); },
      rAbandon() { return P.ok({ view: rush({ stakes: 0 }), result: { label: 'Claim aufgegeben' } }); },
      aSell(office, item, count) {
        const p = prices().find((x) => x.item === item) || { unit: 100, label: item };
        sold += p.unit * count;
        return P.ok({ view: assay(), result: { label: `${count}x ${p.label} verkauft` } });
      },
    },
  });
})();
