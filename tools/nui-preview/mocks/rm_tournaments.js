/* Beispieldaten: rm_tournaments (Ansicht 'tournament') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const entries = (meId) => [
    { id: 41, name: 'Cora Whitlock', me: meId === 41 }, { id: 42, name: 'Abner Sloane', me: meId === 42 }, { id: 43, name: 'Ivy Marchbanks', me: meId === 43 },
    { id: 44, name: 'Lemuel Grant', me: meId === 44 },
  ];
  const tours = (o) => {
    o = o || {};
    return [
      { id: 12, title: 'Großes Herbstrennen', discipline: 'race', course: 'val_ride', courseLabel: 'Ritt um Valentine', startsAt: now + 1500, fee: 500, maxEntrants: 8, minEntrants: 2,
        splitLabel: 'Treppchen 60/30/10', sponsor: 5000, pot: 7000, status: 'open', entries: entries(o.me), mine: !!o.me, canBet: !o.me && !o.member,
        bets: { total: 14500, picks: { e41: 6000, e42: 2500, e43: 4000, e44: 2000 } }, myBets: o.me || o.member ? [] : [{ label: 'Ivy Marchbanks', amount: 1000 }] },
      { id: 11, title: 'Pokal der Scharfschützen', discipline: 'shooting', course: 'val_range', courseLabel: 'Schießstand Valentine', startsAt: now - 600, fee: 300, maxEntrants: 6, minEntrants: 2,
        splitLabel: 'Sieger erhält alles', sponsor: 0, pot: 1200, status: 'running', entries: entries(0).slice(0, 4),
        live: { kind: 'shooting', current: 'Abner Sloane', standings: [{ name: 'Cora Whitlock', points: 62, hits: 7 }, { name: 'Abner Sloane', points: 35, hits: 4, rejected: 1 },
          { name: 'Ivy Marchbanks', points: 0, hits: 0 }, { name: 'Lemuel Grant', state: 'dq' }] } },
      { id: 10, title: 'Sprint am Bayou', discipline: 'race', course: 'sd_run', courseLabel: 'Hafenlauf Saint Denis', startsAt: now - 7200, fee: 200, maxEntrants: 6, minEntrants: 2,
        splitLabel: 'Erster und Zweiter 70/30', sponsor: 1000, pot: 1720, status: 'done',
        entries: [{ id: 31, name: 'Ivy Marchbanks', rank: 1, detail: '3:41.27', payout: 1204 }, { id: 32, name: 'Cora Whitlock', rank: 2, detail: '3:44.90', payout: 516 },
          { id: 33, name: 'Lemuel Grant', rank: 3, detail: '3:58.12' }, { id: 34, name: 'Abner Sloane', rank: 0, detail: 'Frühstart' }] },
    ];
  };
  const limits = { cutBp: 1000, betCutBp: 1000, betMin: 50, betMax: 5000, minutesMin: 5, minutesMax: 1440, feeMax: 10000, entrantsMin: 2, entrantsMax: 12, sponsorMax: 50000 };
  const ladders = {
    race: [{ rank: 1, name: 'Ivy Marchbanks', rating: 1064, events: 6, wins: 3, best: 221270 }, { rank: 2, name: 'Cora Whitlock', rating: 1031, events: 5, wins: 1, best: 224900 },
      { rank: 3, name: 'Lemuel Grant', rating: 987, events: 4, wins: 0, best: 238120 }],
    shooting: [{ rank: 1, name: 'Cora Whitlock', rating: 1048, events: 3, wins: 2, best: 74 }, { rank: 2, name: 'Abner Sloane', rating: 1002, events: 3, wins: 1, best: 61 }],
  };
  const view = (o) => Object.assign({ tournaments: tours(o), atBoard: true, isMember: false, isReferee: false, cash: 3420, limits, ladders, now,
    courses: { race: [{ id: 'val_ride', label: 'Ritt um Valentine' }, { id: 'sd_run', label: 'Hafenlauf Saint Denis' }], shooting: [{ id: 'val_range', label: 'Schießstand Valentine' }] },
    splits: [{ id: 'winner', label: 'Sieger erhält alles' }, { id: 'podium', label: 'Treppchen 60/30/10' }, { id: 'top2', label: 'Erster und Zweiter 70/30' }] }, o || {});
  const referee = () => {
    const d = view({ isMember: true, isReferee: true, funds: 82000, member: true });
    d.tournaments[0].canBet = false;
    const rev = d.tournaments[1];
    rev.status = 'review';
    rev.entries = [{ id: 41, name: 'Cora Whitlock', rank: 1, detail: '74 Punkte · 8 Treffer', payout: 1080 }, { id: 42, name: 'Abner Sloane', rank: 2, detail: '61 Punkte · 7 Treffer' },
      { id: 43, name: 'Ivy Marchbanks', rank: 3, detail: '40 Punkte · 5 Treffer' }, { id: 44, name: 'Lemuel Grant', rank: 0, detail: 'Stand verlassen' }];
    return d;
  };

  P.define({
    title: 'Turniere & Wettkämpfe',
    errors: ['not_at_board', 'already_joined', 'entrant_cannot_bet', 'staff_cannot_bet', 'has_bets', 'bets_closed', 'too_early', 'course_busy', 'too_few_present'],
    scenes: [
      { label: 'Aushänge: Anmeldung, Wetten, Live, Ergebnis', view: 'tournament', data: () => view(), hint: 'Totalisator nur auf Sieg; Wettschluss mit dem Start' },
      { label: 'Als Starter gemeldet', view: 'tournament', data: () => view({ me: 43 }), hint: 'Starter wetten nicht; Abmelden erstattet das Startgeld' },
      { label: 'Zuschauer an der Strecke', view: 'tournament', data: () => view({ atBoard: false }) },
      { label: 'Verbandsbüro (Kampfrichter)', view: 'tournament', data: () => referee(), hint: 'tournament.referee; Schießergebnis prüfen und bestätigen' },
    ],
    events: [],
    calls: {
      tJoin() { return P.ok({ view: view({ me: 43 }), result: { label: 'Angemeldet – Startgeld hinterlegt' } }); },
      tLeave() { return P.ok({ view: view(), result: { label: 'Abgemeldet, Startgeld erstattet' } }); },
      tBet() { return P.ok({ view: view(), result: { label: 'Wette angenommen' } }); },
      tCreate() { return P.ok({ view: referee(), result: { label: 'Turnier ausgeschrieben' } }); },
      tCancel() { return P.ok({ view: referee(), result: { label: 'Abgesagt, alles erstattet' } }); },
      tStart() { return P.ok({ view: referee(), result: { label: 'Countdown läuft' } }); },
      tConfirm() { return P.ok({ view: referee(), result: { label: 'Ergebnis bestätigt, Preise ausgezahlt' } }); },
      tDisqualify() { return P.ok({ view: referee(), result: { label: 'Disqualifiziert' } }); },
    },
  });
})();
