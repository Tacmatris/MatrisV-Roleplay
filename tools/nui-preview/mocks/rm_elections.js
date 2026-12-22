/* Beispieldaten: rm_elections (Ansichten 'station', 'board', 'overview') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const H = 3600;
  const cands = (status) => [
    { id: 11, name: 'Margaret Ashby', status: status === 'nomination' ? 'nominated' : 'qualified', slogan: 'Ordnung, Wasser, Schule', supporters: 3,
      platform: 'Eine zweite Pumpe am Brunnenplatz, eine Lehrerin für die Schule und feste Marktzeiten. Die Stadtkasse wird jeden Monat öffentlich ausgehängt.',
      fund: 6400, fundSpent: 1500, posters: 3, donations: [{ name: 'Hiram Oakes', amount: 2000 }, { name: 'Delia Furrow', amount: 1500 }] },
    { id: 12, name: 'Jedediah Crane', status: status === 'nomination' ? 'nominated' : 'qualified', slogan: 'Weniger Abgaben, mehr Sheriffs', supporters: 1,
      platform: 'Die Marktabgabe halbieren und zwei weitere Deputies einstellen. Der Bahnhof soll nachts bewacht werden.', fund: 2500, fundSpent: 500, posters: 1, donations: [] },
    { id: 13, name: 'Rufus Pell', status: 'withdrawn', slogan: '', supporters: 0, platform: '', fund: 0, fundSpent: 0, posters: 0, donations: [] },
  ];
  const election = (status, o) => Object.assign({
    id: 7, kind: 'regular', status, statusLabel: { nomination: 'Aufstellung', campaign: 'Wahlkampf', voting: 'Abstimmung', counting: 'Auszählung' }[status],
    nominationEnds: now + (status === 'nomination' ? 20 * H : -30 * H), campaignEnds: now + (status === 'nomination' ? 68 * H : status === 'campaign' ? 30 * H : -6 * H),
    votingEnds: now + (status === 'voting' ? 18 * H : status === 'counting' ? -H : 54 * H), candidates: cands(status), voted: false, supported: null, donated: 0, myCandidacy: null,
  }, o || {});
  const last = { id: 4, kind: 'regular', outcome: 'winner', winner: 'Silas Whitcombe', total: 37, countedAt: now - 60 * 86400, statusLabel: 'Ausgezählt',
    candidates: [{ id: 1, name: 'Silas Whitcombe', status: 'qualified', votes: 21 }, { id: 2, name: 'Ada Lockridge', status: 'qualified', votes: 14 }, { id: 3, name: 'Otis Barlow', status: 'qualified', votes: 2 }] };
  const limits = { deposit: 5000, refundPct: 10, supporters: 3, sloganMax: 60, platformMax: 600, minDonation: 100, maxDonation: 20000, maxFund: 200000, posterCost: 500 };
  const station = (status, o) => Object.assign({
    station: 'valentine_hall', stationLabel: 'Wahllokal Valentine (Rathaus)', office: 'mayor_valentine', title: 'Bürgermeister von Valentine', now,
    holder: { name: 'Silas Whitcombe', termEnds: now + 3 * 86400 }, election: status ? election(status) : null, last, limits,
    me: { canVote: true, voteWhy: null, canRun: true, runWhy: null, cash: 3200, certificate: false }, can: { supervise: false, count: false, board: false },
  }, o || {});
  const board = (o) => station('counting', Object.assign({ can: { supervise: true, count: true, board: true }, me: { canVote: false, voteWhy: 'board_member', canRun: false, runWhy: 'board_member', cash: 900 } }, o || {}));
  const posters = () => ({ board: 'valentine_board_1', label: 'Anschlagtafel Valentine', title: 'Bürgermeisterwahl Valentine', statusLabel: 'Wahlkampf', votingEnds: now + 54 * H, now,
    posters: [{ name: 'Margaret Ashby', slogan: 'Ordnung, Wasser, Schule', platform: 'Eine zweite Pumpe am Brunnenplatz und eine Lehrerin für die Schule.' },
      { name: 'Jedediah Crane', slogan: 'Weniger Abgaben, mehr Sheriffs' }, { name: 'Rufus Pell', slogan: 'Für Valentine', withdrawn: true }],
    mine: { available: 4900, placed: false, canPlace: true }, posterCost: 500 });
  const overview = () => ({ now, offices: [
    { title: 'Bürgermeister von Valentine', holder: { name: 'Silas Whitcombe', termEnds: now + 3 * 86400 }, stations: ['Rathaus Valentine'], election: election('campaign') },
    { title: 'Bürgermeister von Saint Denis', holder: { name: 'Lucinda Fairweather', termEnds: now + 40 * 86400 }, stations: ['Rathaus Saint Denis', 'Postamt Saint Denis'], election: null,
      last: { outcome: 'lot', winner: 'Lucinda Fairweather', statusLabel: 'Ausgezählt' } },
    { title: 'Sheriff von Rhodes', holder: null, stations: ['Rathaus Rhodes'], election: null, last: { outcome: 'no_quorum', statusLabel: 'Ausgezählt' } },
  ] });

  P.define({
    title: 'Wahlen',
    errors: ['jailed', 'too_new', 'no_id', 'already_voted', 'board_member', 'donor_cap', 'fund_cap', 'too_many_candidates', 'signoff_requested', 'not_voting'],
    scenes: [
      { label: 'Wahllokal: Aufstellung', view: 'station', data: () => station('nomination'), hint: 'Kaution, Unterstützer, eine Unterschrift je Bürger' },
      { label: 'Wahllokal: Wahlkampf', view: 'station', data: () => station('campaign', { election: election('campaign', { donated: 1000 }) }), hint: 'Spenden öffentlich mit Obergrenzen' },
      { label: 'Wahllokal: Abstimmung', view: 'station', data: () => station('voting'), hint: 'Geheim: Stimmzettel ohne Charakter-Bezug und ohne Zeitstempel' },
      { label: 'Wahllokal: nicht wahlberechtigt', view: 'station', data: () => station('voting', { me: { canVote: false, voteWhy: 'jailed', canRun: false, runWhy: 'jailed', cash: 0 } }) },
      { label: 'Eigene Kandidatur', view: 'station', data: () => station('campaign', { election: election('campaign', { myCandidacy: { id: 11, status: 'qualified' } }) }) },
      { label: 'Wahlausschuss: Auszählung', view: 'station', data: () => board(), hint: 'election.count nur mit Gegenzeichnung; Ausschuss und Bürgermeisteramt schließen sich aus' },
      { label: 'Kein Wahlgang (Ausschreiben)', view: 'station', data: () => board({ election: null }) },
      { label: 'Anschlagtafel', view: 'board', data: () => posters() },
      { label: 'Übersicht (/wahlen)', view: 'overview', data: () => overview() },
    ],
    events: [],
    calls: {
      eVote() { return P.ok({ view: station('voting', { election: election('voting', { voted: true }) }), result: { label: 'Stimme abgegeben' } }); },
      eSupport() { return P.ok({ view: station('nomination', { election: election('nomination', { supported: 12 }) }), result: { label: 'Unterschrift geleistet' } }); },
      eDonate() { return P.ok({ view: station('campaign', { election: election('campaign', { donated: 1500 }) }), result: { label: 'Spende eingegangen' } }); },
      eNominate() { return P.ok({ view: station('nomination', { election: election('nomination', { myCandidacy: { id: 14, status: 'nominated' } }) }), result: { label: 'Kandidatur eingereicht' } }); },
      eWithdraw() { return P.ok({ view: station('campaign'), result: { label: 'Kandidatur zurückgezogen' } }); },
      eCertificate() { return P.ok({ view: station(null), result: { label: 'Urkunde erhalten' } }); },
      eAnnounce() { return P.ok({ view: board({ election: election('nomination') }), result: { label: 'Wahl ausgeschrieben' } }); },
      eCancel() { return P.ok({ view: board({ election: null }), result: { label: 'Wahl abgesagt' } }); },
      eCount() { return P.fail('signoff_requested'); },
      eAppoint() { return P.ok({ view: board({ election: null }), result: { label: 'Amtsantritt eingetragen' } }); },
      ePoster() { return P.ok({ view: Object.assign(posters(), { mine: { available: 4400, placed: true, canPlace: false } }), result: { label: 'Plakat angeschlagen' } }); },
    },
  });
})();
