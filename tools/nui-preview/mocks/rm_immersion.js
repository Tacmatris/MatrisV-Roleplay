/* Beispieldaten: rm_immersion (Ansichten 'immersion' und 'look') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const DAY = 86400;
  const emotes = [
    { key: 'lean', label: 'Anlehnen', cat: 'Haltung' }, { key: 'sit', label: 'Hinsetzen', cat: 'Haltung' }, { key: 'crossarms', label: 'Arme verschränken', cat: 'Haltung' },
    { key: 'smoke', label: 'Rauchen', cat: 'Haltung' }, { key: 'wave', label: 'Winken', cat: 'Gesten' }, { key: 'tiphat', label: 'Hut ziehen', cat: 'Gesten' },
    { key: 'point', label: 'Zeigen', cat: 'Gesten' }, { key: 'shrug', label: 'Schulterzucken', cat: 'Gesten' }, { key: 'clap', label: 'Klatschen', cat: 'Gesten' },
    { key: 'notebook', label: 'Notizen', cat: 'Arbeit' }, { key: 'crouch', label: 'Spuren lesen', cat: 'Arbeit' }, { key: 'guitar', label: 'Gitarre', cat: 'Unterhaltung' },
  ];
  const pairs = [{ key: 'handshake', label: 'Händedruck' }, { key: 'hug', label: 'Umarmung' }, { key: 'toast', label: 'Anstoßen' }];
  let desc = 'Hager, wettergegerbtes Gesicht, ein ausgefranster grauer Staubmantel. Am linken Handrücken eine helle Narbe.';
  let hygiene = 41;
  const place = (o) => Object.assign({ kits: 1, soap: 2 }, o || {});
  const level = (v) => (v >= 60 ? ['clean', 'gepflegt'] : v >= 35 ? ['dusty', 'staubig'] : v >= 15 ? ['dirty', 'schmutzig'] : ['filthy', 'verdreckt']);
  const view = (o) => Object.assign({
    name: 'Jonas Fairweather', hygiene, hygieneLabel: level(hygiene)[1], masked: false, description: desc, maxDescription: 300,
    cold: 6, coldWarn: 10, coldSick: 30, place: place(),
  }, o || {});
  let cur = {};
  const cook = { herbs: 2, max: 10, list: [
    { item: 'meat_venison_raw', label: 'Wildbret (roh)', out: 'Wildbret (gebraten)', have: 4, kind: 'cook' },
    { item: 'meat_pork_cooked', label: 'Schweinefleisch (gebraten)', out: 'Schweinefleisch (gewürzt)', have: 1, kind: 'season' },
  ] };

  P.define({
    title: 'Rollenspiel',
    errors: ['masked', 'cooldown', 'no_fire', 'fire_limit', 'too_many_fires', 'fire_too_close', 'in_town', 'insufficient_funds', 'declined', 'missing_soap'],
    scenes: [
      { label: 'Rollenspiel-Menü', view: 'immersion', data: () => { cur = {}; return view({ emotes, pairs }); } },
      { label: 'Im Badehaus', view: 'immersion', data: () => { cur = { place: place({ bath: { label: 'Badehaus Valentine', fee: 150 } }) }; return view(Object.assign({ emotes, pairs, tab: 'care' }, cur)); } },
      { label: 'Am Lagerfeuer', view: 'immersion', data: () => { cur = { cold: 14, place: place({ fire: true, cook }) }; return view(Object.assign({ emotes, pairs, tab: 'fire' }, cur)); } },
      { label: 'Zu Hause (Herd & Wanne)', view: 'immersion', data: () => { cur = { place: place({ stove: true, tub: true, cook }) }; return view(Object.assign({ emotes, pairs, tab: 'fire' }, cur)); },
        hint: 'rm_housing HasFeature stove/tub' },
      { label: '/ansehen: Bekannte', view: 'look', data: () => ({ name: 'Ada Quill', description: 'Schmale Gestalt in einem dunkelgrünen Reitkleid, Tinte an den Fingern, ein wacher Blick.', hygieneKey: 'clean' }) },
      { label: '/ansehen: Maskierte Person', view: 'look', data: () => ({ name: 'Maskierte Person', masked: true, hygieneKey: 'filthy', hygiene: 'verdreckt', cold: true, injured: true }),
        hint: 'Mit Maske kein Name und keine Beschreibung' },
    ],
    events: [
      { label: 'Fortschritt: Baden', run: () => P.progress('Baden', 5) },
    ],
    posts: {
      'im:emote': () => ({ ok: true }),
      'im:pair': () => ({ ok: true }),
      'im:placeFire': () => { P.closeView(); return { ok: true }; },
      'im:putOut': () => { cur = { place: place() }; return { ok: true, data: {} }; },
    },
    calls: {
      view() { return P.ok(view(cur)); },
      nearby() { return P.ok([{ id: 4, name: 'Ada Quill' }, { id: 9, name: 'Fremde Person' }]); },
      acquaintances() {
        return P.ok([{ id: 1, name: 'Ada Quill', since: now - 12 * DAY, online: true }, { id: 2, name: '„Doc“ Harlan', since: now - 3 * DAY, online: false },
          { id: 3, name: 'Mabel Thorne', since: now - 40 * DAY, online: false }]);
      },
      forget() { return P.ok(true); },
      setDescription(t) { desc = t || ''; return P.ok(true); },
      async bathe() { await P.progress('Baden', 4); hygiene = 100; return P.ok({ result: { label: 'Frisch gebadet', amount: 150 } }); },
      async homeBath() { await P.progress('Baden', 4); hygiene = 100; return P.ok({ result: { label: 'Frisch gebadet' } }); },
      async cook() { await P.progress('Braten', 3); return P.ok({ result: { label: '4× Wildbret (gebraten)' } }); },
    },
  });
})();
