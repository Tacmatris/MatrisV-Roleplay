/* Beispieldaten: rm_convoys (Ansicht 'convoy') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const routes = [
    { id: 'heartland_west', label: 'Valentine → Strawberry', to: 'Treckbüro Strawberry', minMinutes: 8, perCrate: 320, waypoints: 5 },
    { id: 'rhodes_valentine', label: 'Rhodes → Valentine', to: 'Treckbüro Valentine', minMinutes: 10, perCrate: 300, waypoints: 4 },
  ];
  const members = (moving) => [
    { name: 'Ezra Holloway', role: 'wagon', label: 'Planwagen', crates: 6, cap: 6, wp: moving ? 3 : 1, arrived: false, broken: false, stray: false, ticks: 40 },
    { name: 'Mabel Thornbury', role: 'wagon', label: 'Kastenwagen', crates: 4, cap: 4, wp: moving ? 2 : 1, arrived: false, broken: moving, stray: false, ticks: 40 },
    { name: 'Silas Crane', role: 'wagon', label: 'Planwagen', crates: 0, cap: 6, wp: 2, arrived: false, broken: false, stray: false, dropped: moving ? 'stray' : undefined, ticks: 18 },
    { name: 'Ada Quill', role: 'rider', ticks: 36 },
    { name: 'Hettie Larkspur', role: 'rider', ticks: 12, stray: moving },
  ];
  const convoy = (moving) => ({
    id: 14, label: 'Valentine → Strawberry', routeId: 'heartland_west', from: 'Treckbüro Valentine', to: 'Treckbüro Strawberry',
    status: moving ? 'moving' : 'forming', statusLabel: moving ? 'unterwegs' : 'sammelt sich', leader: 'Ezra Holloway',
    departAt: moving ? now - 900 : now + 180, startedAt: moving ? now - 840 : 0, minMinutes: 8, perCrate: 320, waypoints: 5,
    members: members(moving), totalTicks: 40,
    events: moving ? [
      { at: now - 60, kind: 'axle', text: 'Achsbruch am Wagen von Mabel Thornbury' },
      { at: now - 240, kind: 'drop', text: 'Silas Crane ist zurueckgefallen' },
      { at: now - 420, kind: 'ford', text: 'Furt am Dakota River: Begleitreiter an die Wagen!' },
      { at: now - 840, kind: 'start', text: 'Der Treck ist aufgebrochen' },
    ] : [],
  });
  const other = { id: 15, label: 'Rhodes → Valentine', from: 'Treckbüro Rhodes', to: 'Treckbüro Valentine', status: 'forming', statusLabel: 'sammelt sich', leader: 'Cornelius Pike',
    departAt: now + 420, minMinutes: 10, perCrate: 300, waypoints: 4, members: [{ name: 'Cornelius Pike', role: 'wagon', crates: 6, cap: 6, wp: 1 }] };
  const view = (o) => Object.assign({
    caps: { lead: false }, onDuty: false, now, dailyCap: 50000, earnedToday: 7350,
    office: { id: 'valentine', label: 'Treckbüro Valentine', atDesk: true, atMuster: true },
    routes, wagon: { label: 'Planwagen', model: 'wagon02x', crates: 6, busy: false },
    convoys: [Object.assign(convoy(false), { events: undefined }), other],
    mine: null, isLeader: false, forming: { min: 2, max: 20, default: 5 },
  }, o || {});
  const leader = (moving) => view({ caps: { lead: true }, onDuty: true, mine: convoy(moving), isLeader: true, now: moving ? now : now + 200,
    convoys: [Object.assign(convoy(moving), { events: undefined }), other] });
  const fence = () => view({ office: null, routes: null, wagon: null, convoys: [], fence: { label: 'Hehler am Fluss', price: 200, have: 2, left: 7, daily: 10 } });
  let mode = 'guest';
  const current = () => (mode === 'leader' ? leader(true) : mode === 'fence' ? fence() : view());

  P.define({
    title: 'Trecks & Wagenzüge',
    errors: ['not_at_muster', 'not_driver', 'not_own_wagon', 'convoy_full', 'too_early', 'not_enough_wagons', 'not_enough_rivals', 'wagon_moving', 'need_wheel', 'daily_cap'],
    scenes: [
      { label: 'Treckbüro: Trecks & Beitreten', view: 'convoy', data: () => { mode = 'guest'; return Object.assign(view(), { tab: 'board' }); }, hint: 'Beitritt am Sammelplatz mit eigenem Wagen oder als Begleitreiter' },
      { label: 'Treckführer: Treck planen', view: 'convoy', data: () => { mode = 'leader'; return Object.assign(view({ caps: { lead: true }, onDuty: true }), { tab: 'board' }); }, hint: 'convoy.lead, im Dienst' },
      { label: 'Treckführer: Sammeln', view: 'convoy', data: () => { mode = 'leader'; return Object.assign(leader(false), { tab: 'trek' }); } },
      { label: 'Unterwegs: Achsbruch & Zurückgefallen', view: 'convoy', data: () => { mode = 'leader'; return Object.assign(leader(true), { tab: 'trek' }); }, hint: 'Lohn nur am Ziel nach Mindestfahrzeit' },
      { label: 'Hehler', view: 'convoy', data: () => { mode = 'fence'; return Object.assign(fence(), { tab: 'fence' }); }, hint: 'Preis unter dem Kistenlohn; Tagesgrenze' },
      { label: 'Treckbuch', view: 'convoy', data: () => { mode = 'guest'; return Object.assign(view(), { tab: 'history' }); } },
    ],
    events: [
      { label: 'Fortschritt: Rad wechseln', run: () => P.progress('Rad wechseln', 6) },
      { label: 'Fortschritt beendet', run: () => P.send('progressEnd') },
      { label: 'Aktualisieren', run: () => P.send('refresh') },
    ],
    calls: {
      view() { return P.ok(current()); },
      plan() { mode = 'leader'; return P.ok({ view: leader(false), result: { label: 'Treck ausgeschrieben' } }); },
      join() { return P.ok({ view: view({ mine: convoy(false) }), result: { label: 'Mit dem Wagen eingetragen' } }); },
      start() { return P.ok({ view: leader(true), result: { label: 'Der Treck bricht auf' } }); },
      leave() { mode = 'guest'; return P.ok({ view: view(), result: { label: 'Ausgetragen' } }); },
      fenceSell() { return P.ok({ view: fence(), result: { label: '2 Kisten verkauft', amount: 400 } }); },
      history() {
        return P.ok([
          { id: 13, label: 'Rhodes → Valentine', leader: 'Cornelius Pike', status: 'finished', statusLabel: 'angekommen', wagons: 4, arrived: 3, crates: 16, paid: 7900, finished: now - 5400 },
          { id: 12, label: 'Blackwater → Armadillo', leader: 'Ezra Holloway', status: 'aborted', statusLabel: 'abgebrochen', wagons: 2, arrived: 0, crates: 0, paid: 0, finished: now - 86400 },
          { id: 11, label: 'Valentine → Strawberry', leader: 'Ada Quill', status: 'finished', statusLabel: 'angekommen', wagons: 6, arrived: 6, crates: 34, paid: 18450, finished: now - 2 * 86400 },
        ]);
      },
    },
  });
})();
