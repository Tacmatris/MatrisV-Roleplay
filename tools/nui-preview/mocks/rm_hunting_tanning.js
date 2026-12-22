/* Beispieldaten: rm_hunting_tanning (Ansicht 'hunt') - alle Namen erfunden, keine Koordinaten */
(() => {
  const P = window.Preview;
  const now = P.now();
  const journal = (licensed) => ({
    seasonLabel: 'Winter', licensed, knife: true, maxTraps: 4,
    level: { name: 'Fährtenleser', level: 3, xp: 860, next: 1500 },
    animals: [
      { label: 'Weißwedelhirsch', taken: 2, quota: 4 }, { label: 'Wapiti', taken: 0, quota: 2 }, { label: 'Wildschwein', taken: 6, quota: 6 },
      { label: 'Schwarzbär', closed: true, taken: 0, quota: 1 }, { label: 'Kojote', taken: 1, quota: 8 }, { label: 'Biber', taken: 3, quota: 6 },
      { label: 'Bison', protected: true, taken: 0, quota: 0 },
    ],
    trapKinds: [{ key: 'small', label: 'Kleintierfalle', have: 2, hours: 2 }, { key: 'large', label: 'Bärenfalle', have: 0, hours: 5 }],
    baits: [{ item: 'consumable_bait_meat', label: 'Fleischköder', have: 3 }, { item: 'consumable_bait_herb', label: 'Kräuterköder', have: 0 }],
    traps: [
      { id: 5, label: 'Kleintierfalle', bait: 'Fleischköder', dist: 2, ready: true },
      { id: 6, label: 'Kleintierfalle', dist: 140, ready: false, readyAt: now + 50 * 60 },
    ],
  });
  const tannery = () => ({
    station: { label: 'Gerberei Valentine' }, queue: 7, maxQueue: 20, saltPer: 1, saltLabel: 'Salz', salt: 6, minutes: 45, maxBatch: 10,
    batches: [
      { id: 12, count: 3, pelt: 'Hirschfell (gut)', leather: 6, quality: 'good', ready: true },
      { id: 13, count: 1, pelt: 'Wolfsfell (perfekt)', leather: 3, quality: 'fine', readyAt: now + 20 * 60, poached: true },
    ],
    pelts: [
      { item: 'pelt_deer_good', label: 'Hirschfell', tier: 'good', have: 2, leatherEach: 2 },
      { item: 'pelt_coyote_poor', label: 'Kojotenfell', tier: 'poor', have: 4, leatherEach: 1 },
      { item: 'pelt_wolf_perfect', label: 'Wolfsfell', tier: 'perfect', have: 1, leatherEach: 3, poached: true },
    ],
  });
  const butcher = () => ({ max: 10, list: [
    { item: 'carcass_rabbit', label: 'Kaninchen', have: 3, yields: 'Wildfleisch, Kaninchenfell' },
    { item: 'carcass_pheasant', label: 'Fasan', have: 2, yields: 'Geflügel, Federn', poached: true },
  ] });
  const trade = (fence) => ({
    trader: { label: fence ? 'Ein Mann im Schatten' : 'Pelzhändler in Valentine' }, fence, left: fence ? 9000 : 42000, cap: fence ? 25000 : 60000,
    list: fence ? [
      { item: 'pelt_wolf_perfect', label: 'Wolfsfell (perfekt)', unit: 312, have: 1, accepted: true },
      { item: 'pelt_deer_good', label: 'Hirschfell (gut)', unit: 0, have: 2, accepted: false },
    ] : [
      { item: 'pelt_deer_good', label: 'Hirschfell (gut)', unit: 403, have: 2, accepted: true },
      { item: 'pelt_coyote_poor', label: 'Kojotenfell (mangelhaft)', unit: 88, have: 4, accepted: true },
      { item: 'meat_venison_raw', label: 'Wildbret', unit: 45, have: 6, accepted: true },
      { item: 'pelt_wolf_perfect', label: 'Wolfsfell (perfekt)', unit: 0, have: 1, accepted: false },
    ],
  });
  let base = {};
  const view = (o) => Object.assign({ journal: journal(true) }, base, o || {});

  P.define({
    title: 'Jagd & Gerberei',
    errors: ['already_skinned', 'too_far', 'no_knife', 'trap_limit', 'trap_too_close', 'in_town', 'not_ready', 'tannery_full', 'missing_salt',
      'fence_only_poached', 'daily_cap', 'not_poached', 'no_capability'],
    scenes: [
      { label: 'Jagdbuch', view: 'hunt', data: () => { base = {}; return view(); }, hint: 'Legalität: Schein, Schonzeit, Tagesquote, geschützte Arten' },
      { label: 'Jagdbuch ohne Jagdschein', view: 'hunt', data: () => { base = {}; return view({ journal: journal(false) }); } },
      { label: 'Gerberei', view: 'hunt', data: () => { base = { place: { label: 'Gerberei Valentine' }, tannery: tannery(), butcher: butcher() }; return view(); } },
      { label: 'Pelzhändler', view: 'hunt', data: () => { base = { place: { label: 'Pelzhändler in Valentine' }, trade: trade(false) }; return view(); },
        hint: 'Marktsättigung und Tagesdeckel; Gewildertes nimmt er nicht' },
      { label: 'Hehler', view: 'hunt', data: () => { base = { place: { label: 'Ein Mann im Schatten' }, trade: trade(true) }; return view(); } },
      { label: 'Wildhut (Sheriff)', view: 'hunt', data: () => { base = { warden: true }; return view({ tab: 'warden' }); }, hint: 'hunt.warden mit Immunität gegen Durchsuchung' },
    ],
    events: [
      { label: 'Fortschritt: Häuten', run: () => P.progress('Häuten', 5) },
    ],
    posts: {
      'ht:place': async () => { await P.progress('Falle aufstellen', 3); return { ok: true, data: {} }; },
      'ht:trap': async (b) => {
        if (b.action === 'pickup') return { ok: true, data: {} };
        await P.progress('Falle leeren', 3);
        return { ok: true, data: { label: 'Kaninchen', items: ['1× Kaninchen'] } };
      },
      'ht:wardenTraps': () => ({ ok: true, data: [{ id: 41, label: 'Bärenfalle', dist: 3, inTown: false }, { id: 42, label: 'Kleintierfalle', dist: 27, inTown: true }] }),
    },
    calls: {
      view() { return P.ok(view()); },
      async tanStart() { await P.progress('Felle einlegen', 3); return P.ok({ view: view(), result: { label: 'Felle eingelegt' } }); },
      tanCollect() { return P.ok({ view: view(), result: { label: '6× Leder (ordentlich)' } }); },
      async butcher() { await P.progress('Ausnehmen', 3); return P.ok({ view: view(), result: { label: '3× Wildfleisch, 3× Kaninchenfell' }, legal: true }); },
      sell(item, all) { return P.ok({ view: view(), result: { label: all ? '2× Hirschfell' : '1× Hirschfell', amount: all ? 806 : 403 } }); },
      wardenNearby() { return P.ok([{ id: 3, name: 'Silas Crowe' }, { id: 8, name: 'Maskierte Person' }]); },
      inspect(id) {
        return P.ok({ target: { id, name: id === 3 ? 'Silas Crowe' : 'Maskierte Person' }, licensed: id === 3, fine: 5000,
          goods: [{ slot: 2, count: 2, label: 'Hirschfell (gut)' }, { slot: 5, count: 1, label: 'Bisonfell (perfekt)', poached: true }] });
      },
      confiscate() { return P.ok({ result: { label: 'Eingezogen und vermerkt' } }); },
      wardenRemoveTrap() { return P.ok({ result: { label: 'Falle eingezogen' } }); },
    },
  });
})();
