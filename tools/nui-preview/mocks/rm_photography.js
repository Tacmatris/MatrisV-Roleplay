/* Beispieldaten: rm_photography (Ansichten 'studio', 'stand', 'reader', 'album') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const outlet = 'New Hanover Courier';
  const photos = [
    { serial: 'PH-7A21', kind: 'scene', place: 'Valentine', taken: now - 7200, subjects: 'Hiram Oakes und Delia Furrow', weather: 'bewölkt', by: 'Josephine Wilde', caption: 'Viehauktion am Hauptplatz', status: 'valid' },
    { serial: 'PH-7A22', kind: 'portrait', place: 'Saint Denis', taken: now - 86400, subjects: 'Cornelius Pike', weather: 'sonnig', by: 'Josephine Wilde', caption: 'Studio-Portrait', status: 'valid' },
    { serial: 'PH-6F10', kind: 'scene', place: 'Rhodes', taken: now - 3 * 86400, subjects: '', weather: 'Regen', by: 'Elias Thorne', caption: 'Die abgebrannte Scheune', status: 'valid', copy: true },
  ];
  const editions = [
    { id: 23, number: 23, headline: 'Großer Brand in Rhodes', subline: 'Scheune der Familie Gray ein Raub der Flammen – niemand verletzt', price: 25, createdAt: now - 2 * 86400, by: 'Beatrice Lowell', sold: 41,
      teaser: 'Viehpreise steigen', photos: [photos[2]],
      articles: [{ title: 'Feuer in der Nacht', body: 'In der Nacht auf Dienstag brannte die große Scheune am Stadtrand von Rhodes nieder. Nachbarn bildeten eine Eimerkette und verhinderten, dass die Flammen auf das Wohnhaus übergriffen.' },
        { title: 'Viehpreise steigen', body: 'Auf der Auktion in Valentine wurden für Rinder bis zu vier Dollar mehr je Kopf gezahlt als im Vormonat. Händler sprechen von einem harten Winter.' }] },
    { id: 22, number: 22, headline: 'Neuer Sheriff vereidigt', subline: '', price: 25, createdAt: now - 6 * 86400, by: 'Beatrice Lowell', sold: 57, photos: [], articles: [] },
  ];
  const limits = { reprintFee: 50, priceMin: 100, priceMax: 2500,
    paper: { headlineMax: 80, sublineMax: 120, articles: 4, titleMax: 64, bodyMax: 1200, photos: 3, priceMin: 5, priceMax: 100, defaultPrice: 25 } };
  const studio = (o) => Object.assign({
    studio: 'saint_denis', label: `${outlet} – Redaktion Saint Denis`, member: true, can: { photograph: true, publish: false, pass: false },
    exposed: [{ id: 118, slot: 14, label: 'Belichtete Platte' }, { id: 119, slot: 15, label: 'Belichtete Platte' }], photos, chemicals: 3, plates: 4, camera: true,
    customers: [{ id: 51, name: 'Winifred Ames' }], editions, limits, now,
  }, o || {});
  const chief = () => studio({ can: { photograph: true, publish: true, pass: true },
    members: [{ id: 61, name: 'Elias Thorne', role: 'Fotograf' }, { id: 62, name: 'Mabel Prescott', role: 'Volontär' }],
    passes: [{ serial: 'PP-0031', holder: 'Josephine Wilde', role: 'Reporterin', validUntil: now + 20 * 86400, status: 'valid' },
      { serial: 'PP-0027', holder: 'Silas Wren', role: 'Fotograf', validUntil: now - 86400, status: 'revoked' }] });
  const stand = () => ({ stand: 'sd', label: 'Zeitungsstand Saint Denis', outlet, cash: 820, front: editions[0], archive: editions, now });
  const reader = () => ({ outlet, papers: [{ edition: 23, number: 23, headline: editions[0].headline, status: 'valid' }, { edition: 21, number: 21, headline: 'Bahnstrecke gesperrt', status: 'revoked', statusLabel: 'Fälschung' }] });

  P.define({
    title: 'Fotografie & Zeitung',
    errors: ['no_press_pass', 'restricted_area', 'not_photographer', 'no_chemicals', 'plate_spoiled', 'photo_not_valid', 'invalid_headline', 'too_many_photos', 'quota_exhausted'],
    scenes: [
      { label: 'Studio: Fotograf (Dunkelkammer, Portrait)', view: 'studio', data: () => studio({ tab: 'darkroom' }), hint: 'press.photograph; eine Platte entwickelt sich genau einmal' },
      { label: 'Studio: Chefredaktion (Ausgabe, Ausweise)', view: 'studio', data: () => chief(), hint: 'press.publish mit Tagesquote; press.issue_pass' },
      { label: 'Studio als Gast', view: 'studio', data: () => studio({ member: false, can: {}, exposed: [], customers: [] }) },
      { label: 'Zeitungsstand', view: 'stand', data: () => stand(), hint: 'Kauf stellt ein signiertes Zeitungs-Dokument aus' },
      { label: 'Zeitung lesen', view: 'reader', data: () => reader(), hint: 'nur mit gültiger Zeitung dieser Ausgabe' },
      { label: 'Fotoalbum', view: 'album', data: () => ({ photos }) },
    ],
    events: [],
    calls: {
      pDevelop() { return P.ok({ view: studio({ exposed: [{ id: 119, slot: 15, label: 'Belichtete Platte' }], chemicals: 2 }), result: { label: 'Fotografie entwickelt' } }); },
      pReprint() { return P.ok({ view: studio({ chemicals: 2 }), result: { label: 'Abzug erstellt' } }); },
      pPortrait() { return P.ok({ view: studio({ plates: 3, chemicals: 2 }), result: { label: 'Portrait übergeben – 12,00 $ erhalten' } }); },
      pPublish() { return P.ok({ view: chief(), result: { label: 'Ausgabe Nr. 24 erschienen' } }); },
      pIssuePass() { return P.ok({ view: chief(), result: { label: 'Presseausweis ausgestellt' } }); },
      pRevokePass() { return P.ok({ view: chief(), result: { label: 'Ausweis widerrufen' } }); },
      pBuy() { return P.ok({ view: Object.assign(stand(), { cash: 795 }), result: { label: 'Zeitung gekauft' } }); },
      pRead() { return P.ok(Object.assign({ outlet }, editions[0])); },
    },
  });
})();
