/* Beispieldaten: rm_fair_circus (Ansicht 'fair') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const gallery = { Width: 1000, Height: 400, DurationMs: 20000, Targets: 9, Lanes: [90, 200, 310], LaneValues: [3, 2, 1], Radius: 30, SpeedMin: 0.10, SpeedMax: 0.32,
    LifeMinMs: 4000, LifeMaxMs: 9000, MaxShots: 12, MinShotGapMs: 150 };
  const strength = { WindowMs: 8000, PeriodMinMs: 900, PeriodMaxMs: 1500 };
  let points = 125;
  let earned = 85;
  let lots = [17, 18];
  const view = (o) => Object.assign({
    stay: { label: 'Weide vor Valentine', startedAt: now - 3 * 3600, endsAt: now + 5 * 3600, canMoveAt: now + 3600 },
    pass: true, isMember: false, isManager: false, isPerformer: false, cash: 2875, now,
    at: { gate: true, gallery: true, strength: true, fortune: true, prizes: true, tombola: true, ring: true },
    fees: { pass: 100, gallery: 50, strength: 50, fortune: 100 },
    points: { points, earnedToday: earned }, cap: 300,
    prizes: [{ item: 'collectible_fair_ribbon', label: 'Jahrmarkt-Schleife', cost: 40 }, { item: 'collectible_fair_doll', label: 'Stoffpuppe', cost: 120 }, { item: 'collectible_tin_star', label: 'Blechstern', cost: 250 }],
    tombola: { pot: 18400, sold: 184, max: 500, price: 100, shareBp: 2000, mine: lots.slice(), maxPerCid: 20, maxPerPurchase: 10 },
    draws: [{ site: 'Anger von Rhodes', number: 77, name: 'Wilhelmina Pratt', prize: 14720 }, { site: 'Ufer bei Blackwater', number: 0 }],
    perform: { min: 5, max: 20, perGuest: 150, premiumMax: 1500, minAudience: 2, tipMax: 2000 },
    show: { name: 'Der Große Zamboni', endsAt: now + 540, mine: false },
    sites: [{ id: 'emerald', label: 'Feld bei Emerald Ranch' }, { id: 'rhodes', label: 'Anger von Rhodes' }, { id: 'blackwater', label: 'Ufer bei Blackwater' }],
  }, o || {});
  const director = () => view({ isMember: true, isManager: true, isPerformer: true, show: null, funds: 61250, focus: 'manage' });

  P.define({
    title: 'Jahrmarkt & Zirkus',
    errors: ['no_pass', 'not_at_booth', 'shots_too_fast', 'too_late', 'not_enough_points', 'lot_limit', 'ring_busy', 'too_early_move'],
    scenes: [
      { label: 'Tor: Tagespass kaufen', view: 'fair', data: () => view({ pass: false, show: null }), hint: 'Ohne Pass keine Spiele und Lose' },
      { label: 'Schießbude (spielbar)', view: 'fair', data: () => view({ focus: 'gallery' }), hint: 'Server schickt den Seed; abgegeben werden nur Zeit und Klickpunkte' },
      { label: 'Hau den Lukas (spielbar)', view: 'fair', data: () => view({ focus: 'strength' }), hint: 'Leertaste oder Knopf; Pendel aus dem Seed' },
      { label: 'Tombola', view: 'fair', data: () => view({ focus: 'tombola' }), hint: 'Ziehung beim Weiterzug, genau einmal' },
      { label: 'Manege: Artist tritt auf', view: 'fair', data: () => view({ focus: 'ring' }) },
      { label: 'Direktion: Weiterziehen', view: 'fair', data: () => director(), hint: 'fair.manage; frühestens nach Mindestaufenthalt' },
    ],
    events: [
      { label: 'Schließen vom Spiel aus', run: () => P.closeView() },
    ],
    calls: {
      fPass() { return P.ok({ view: view(), result: { label: 'Tagespass gekauft – viel Vergnügen!' } }); },
      fGameStart(kind) {
        const seed = Math.floor(Math.random() * 4294967295);
        return P.ok({ game: kind, seed, params: kind === 'gallery' ? gallery : strength, view: view() });
      },
      fGameEnd(kind, payload) {
        if (kind === 'gallery') {
          const n = Array.isArray(payload) ? payload.length : 0;
          const got = Math.min(n, 8);
          points += got; earned += got;
          return P.ok({ view: view(), result: { game: 'gallery', label: `${n} Schüsse, ${got} Punkte (vom Server nachgerechnet).`, credited: got } });
        }
        points += 8; earned += 8;
        return P.ok({ view: view(), result: { game: 'strength', label: 'Kräftig.', credited: 8 } });
      },
      fFortune() { return P.ok({ view: view(), result: { label: 'Madame Orlova blickt in die Kugel …', fortune: 'Ein Brief wird kommen. Lest ihn zweimal.' } }); },
      fPrize(item) { points -= 40; return P.ok({ view: view(), result: { label: 'Preis eingetauscht' } }); },
      fLots(n) { const start = 185; for (let i = 0; i < n; i++) lots.push(start + i); return P.ok({ view: view(), result: { label: `${n} Los(e) gekauft` } }); },
      fTip() { return P.ok({ view: view(), result: { label: 'Münzen klimpern in den Hut' } }); },
      fPerformStart() { return P.ok({ view: view({ isPerformer: true, isMember: true, show: { name: 'Ihr', endsAt: P.now() + 600, mine: true } }), result: { label: 'Manege frei!' } }); },
      fPerformStop() { return P.ok({ view: view({ isPerformer: true, isMember: true, show: null }), result: { label: 'Auftritt beendet – Prämie 450 $' } }); },
      fMove() { return P.ok({ view: director(), result: { label: 'Abbau angeordnet, Tombola gezogen' } }); },
    },
  });
})();
