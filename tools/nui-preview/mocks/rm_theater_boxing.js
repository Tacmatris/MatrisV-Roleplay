/* Beispieldaten: rm_theater_boxing (Ansichten 'theater' und 'boxing') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const shows = () => [
    { id: 31, title: 'Der Goldene Hahn', text: 'Ein Lustspiel in drei Akten mit Gesang und Tanz.', startsAt: now + 900, duration: 3600, price: 300, capacity: 60, sold: 41, phase: 'doors', status: 'planned',
      ensemble: [{ cid: 101, name: 'Lavinia Ashcombe' }, { cid: 102, name: 'Theodore Quimby' }], audience: { count: 0, guests: 0 }, revenue: 12300 },
    { id: 32, title: 'Varieté am Abend', text: 'Zauberei, Jongleure und die singende Schwester Merriweather.', startsAt: now + 86400, duration: 2700, price: 200, capacity: 80, sold: 12,
      phase: 'planned', status: 'planned', ensemble: [], audience: { count: 0, guests: 0 }, revenue: 2400 },
    { id: 30, title: 'Die Witwe vom Bayou', text: '', startsAt: now - 5400, duration: 3600, price: 300, capacity: 60, sold: 58, phase: 'ended', status: 'ended',
      ensemble: [{ cid: 101, name: 'Lavinia Ashcombe' }], audience: { count: 55, guests: 52, avg: 4.4 }, revenue: 17400, gagePaid: false, canRate: true },
  ];
  const venueT = { id: 'theater_sd', label: 'Theater & Varieté Saint Denis', seats: 80, hasJob: true };
  const limitsT = { maxTickets: 4, tipMax: 2000, gageMax: 2500, minAudience: 3, minutesMin: 10, minutesMax: 2880, durationMin: 15, durationMax: 120, priceMin: 50, priceMax: 5000 };
  const theater = (o) => Object.assign({ venue: venueT, cash: 3850, at: { office: true, entrance: false }, shows: shows(), current: shows()[0], limits: limitsT, now,
    tickets: [{ slot: 7, title: 'Der Goldene Hahn', startsAt: now + 900, seat: 23, status: 'valid', statusLabel: 'gültig' }, { slot: 8, title: 'Der Goldene Hahn', startsAt: now + 900, seat: 24, status: 'valid', statusLabel: 'gültig' }],
    performers: [{ id: 14, name: 'Lavinia Ashcombe' }, { id: 15, name: 'Theodore Quimby' }], isManager: false }, o || {});
  const manager = () => theater({ isManager: true, funds: 96500, staff: [{ id: 103, name: 'Ophelia Strand' }, { id: 104, name: 'Barnaby Kettle' }] });

  const bouts = () => [
    { id: 7, a: 'Ike „Hammer“ Dunmore', b: 'Rufus Calloway', rounds: 3, purseWin: 1500, purseLose: 400, status: 'open', pot: { total: 9200, a: 6000, b: 2700, draw: 500 },
      myBets: [{ pick: 'b', amount: 500 }], canBet: true },
    { id: 6, a: 'Josiah Bellamy', b: 'Mortimer Vance', rounds: 4, purseWin: 2000, purseLose: 500, status: 'fighting', round: 2, phase: 'round', endsAt: now + 74,
      referee: 'Augustus Pell', scores: [{ round: 1, a: 10, b: 9 }], pot: { total: 0 }, isRef: true },
    { id: 5, a: 'Rufus Calloway', b: 'Josiah Bellamy', rounds: 3, purseWin: 1000, purseLose: 300, status: 'done', winner: 'b', methodLabel: 'K.o. in Runde 2',
      scores: [{ round: 1, a: 9, b: 10 }], pot: { total: 4100 } },
  ];
  const venueB = { id: 'boxing_sd', label: 'Boxclub Saint Denis', hasJob: true };
  const limitsB = { roundSeconds: 90, breakSeconds: 30, cutBp: 1000, betMin: 50, betMax: 5000, betMaxPerCid: 10000, roundsMin: 1, roundsMax: 6, purseMax: 20000 };
  const ladder = [
    { rank: 1, name: 'Josiah Bellamy', wins: 7, losses: 1, draws: 0, kos: 4, rating: 1132 },
    { rank: 2, name: 'Ike „Hammer“ Dunmore', wins: 5, losses: 2, draws: 1, kos: 3, rating: 1061 },
    { rank: 3, name: 'Rufus Calloway', wins: 3, losses: 4, draws: 0, kos: 1, rating: 978 },
    { rank: 4, name: 'Mortimer Vance', wins: 1, losses: 3, draws: 1, kos: 0, rating: 941 },
  ];
  const boxing = (o) => Object.assign({ venue: venueB, cash: 3850, at: { bets: true, ring: true, office: true }, bouts: bouts(), limits: limitsB, ladder, now,
    me: { wins: 0, losses: 0, draws: 0, kos: 0, rating: 1000 }, isReferee: false, isPromoter: false }, o || {});
  const official = () => boxing({ isReferee: true, isPromoter: true, funds: 48200, nearby: [{ id: 31, name: 'Ike „Hammer“ Dunmore' }, { id: 32, name: 'Mortimer Vance' }, { id: 33, name: 'Rufus Calloway' }] });

  P.define({
    title: 'Theater & Boxclub',
    errors: ['sold_out', 'not_at_office', 'not_doors', 'audience_too_small', 'boxer_cannot_bet', 'staff_cannot_bet', 'bets_closed', 'invalid_score', 'boxers_not_in_ring'],
    scenes: [
      { label: 'Theater: Spielplan & Kasse', view: 'theater', data: () => theater(), hint: 'Kartenverkauf ohne Überbuchung (bedingtes UPDATE)' },
      { label: 'Theater: am Einlass', view: 'theater', data: () => theater({ at: { office: false, entrance: true } }), hint: 'Reiter „Meine Karten“: Einlass locht die Karte' },
      { label: 'Theater: Intendanz', view: 'theater', data: () => manager(), hint: 'theater.manage; Gage erst ab Mindestpublikum, genau einmal' },
      { label: 'Boxclub: Kampfkarte, Wetten, Rangliste', view: 'boxing', data: () => boxing(), hint: 'Totalisator; Boxer und Clubmitglieder wetten nicht' },
      { label: 'Ringrichter & Promoter', view: 'boxing', data: () => official(), hint: 'boxing.referee (Ringrichter) / theater.manage (Promoter)' },
    ],
    events: [
      { label: 'Kampfanzeige (HUD) einblenden', run: () => P.send('hud', { a: 'Josiah Bellamy', b: 'Mortimer Vance', venue: 'Boxclub Saint Denis', round: 2, rounds: 4, phase: 'round', endsAt: P.now() + 90, now: P.now() }) },
      { label: 'Kampfanzeige ausblenden', run: () => P.send('hud', null) },
    ],
    calls: {
      thBuy(v, id, qty) { return P.ok({ view: theater(), result: { label: `${qty} Karte(n) gekauft` } }); },
      thEnter() { return P.ok({ view: theater({ at: { office: false, entrance: true }, tickets: [] }), result: { label: 'Eingelassen – Platz 23' } }); },
      thTip() { return P.ok({ view: theater(), result: { label: 'Trinkgeld gegeben' } }); },
      thRate() { const d = theater(); d.shows[2].myRating = 5; d.shows[2].canRate = false; return P.ok({ view: d, result: { label: 'Danke für die Bewertung' } }); },
      thPlan() { return P.ok({ view: manager(), result: { label: 'Vorstellung eingeplant' } }); },
      thEnsemble() { return P.ok({ view: manager(), result: { label: 'Besetzung geändert' } }); },
      thStart() { return P.ok({ view: manager(), result: { label: 'Vorhang auf!' } }); },
      thFinish() { return P.ok({ view: manager(), result: { label: 'Vorhang zu' } }); },
      thCancel() { return P.ok({ view: manager(), result: { label: 'Abgesagt, 12 Karten erstattet' } }); },
      thGage() { const d = manager(); d.shows[2].gagePaid = true; return P.ok({ view: d, result: { label: 'Gage ausgezahlt' } }); },
      bxBet() { return P.ok({ view: boxing(), result: { label: 'Wette angenommen' } }); },
      bxCreate() { return P.ok({ view: official(), result: { label: 'Kampf angesetzt' } }); },
      bxCancel() { return P.ok({ view: official(), result: { label: 'Ansetzung zurückgenommen, Wetten erstattet' } }); },
      bxStart() { return P.ok({ view: official(), result: { label: 'Ring frei!' } }); },
      bxScore() { return P.ok({ view: official(), result: { label: 'Runde gewertet' } }); },
      bxCall() { return P.ok({ view: official(), result: { label: 'Kampf entschieden' } }); },
    },
  });
})();
