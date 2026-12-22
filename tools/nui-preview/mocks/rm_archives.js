/* Beispieldaten: rm_archives (Ansichten 'archive', 'journal', 'book') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const D = 86400;
  const categories = [{ key: 'chronicle', label: 'Stadtchronik' }, { key: 'protocol', label: 'Protokoll' }, { key: 'record', label: 'Personenstand' }, { key: 'sealed', label: 'Versiegelt' }];
  const records = [
    { id: 214, category: 'record', categoryLabel: 'Personenstand', title: 'Trauung Hollis – Reese', city: 'Valentine', createdAt: now - 2 * D, sealed: false },
    { id: 213, category: 'protocol', categoryLabel: 'Protokoll', title: 'Wahl Nr. 7: Ergebnis Bürgermeister Valentine', city: 'Valentine', createdAt: now - 5 * D, sealed: false },
    { id: 209, category: 'sealed', categoryLabel: 'Versiegelt', title: 'Ermittlungsakte Brand Rhodes', city: 'Rhodes', createdAt: now - 9 * D, sealed: true, granted: false },
    { id: 201, category: 'chronicle', categoryLabel: 'Stadtchronik', title: 'Eröffnung der neuen Brücke über den Dakota', city: 'Bundesstaat', createdAt: now - 20 * D, sealed: false },
  ];
  const inventory = [
    { slot: 3, label: 'Tagebuch „Reisen am Flint“', journal: true, depositable: true },
    { slot: 5, label: 'Besitzurkunde Haus am Fluss', serial: 'DE-19A2-44C1', document: true, depositable: true },
    { slot: 7, label: 'Gewerbeschein Hollis Kurzwaren', serial: 'GS-0F11-7B20', document: true, depositable: true },
    { slot: 9, label: 'Zettel', document: false, depositable: false },
  ];
  const archive = (o) => Object.assign({
    archive: 'saint_denis', label: 'Staatsarchiv Saint Denis', now, cash: 2100, categories, inventory,
    can: { write: false, certify: false, sealed: false },
    limits: { titleMax: 80, bodyMax: 4000, maxDeposits: 12, depositFee: 200, minPages: 3, pricePerCopy: 1500, maxCopies: 10, copyFee: 400 },
    deposits: [{ id: 31, label: 'Testament (Abschrift)', serial: 'TS-4F21-88A0', here: true }, { id: 33, label: 'Tagebuch „Winter 1898“', here: false, archive: 'Archiv Valentine' }],
    books: [{ title: 'Reisen am Flint', copies: 3, createdAt: now - 12 * D }],
    shop: [{ item: 'document_journal', label: 'Leeres Tagebuch', price: 300 }],
  }, o || {});
  const clerk = () => archive({ can: { write: true, certify: true, sealed: false } });
  const journalPages = [
    'Heute früh in Strawberry aufgebrochen. Der Weg hinunter zum Flint ist schlammig, die Stute hat zweimal gescheut.',
    'Am Abend ein Lager am Ufer. Ein alter Fallensteller teilte sein Feuer und erzählte von einem Bären, der seit drei Wintern um die Hütten zieht.',
    'Fische gefangen, Hosen geflickt. Morgen weiter nach Süden, wenn der Regen nachlässt.',
  ];
  const journal = (o) => Object.assign({ slot: 3, title: 'Reisen am Flint', owner: 'Clara Hollis', isOwner: true, sealed: false,
    pages: journalPages.map((text, i) => ({ page: i + 1, text })), limits: { titleMax: 48, pageMax: 1500, maxPages: 40 } }, o || {});
  const book = () => ({ title: 'Reisen am Flint', author: 'Clara Hollis', createdAt: now - 12 * D, pages: journalPages });

  P.define({
    title: 'Archiv & Tagebücher',
    errors: ['journal_sealed', 'not_author', 'skip_page', 'too_few_pages', 'print_cooldown', 'not_depositable', 'deposit_limit', 'record_sealed', 'document_not_valid', 'signoff_requested'],
    scenes: [
      { label: 'Archiv: Besucher', view: 'archive', data: () => archive(), hint: 'Register (Suche entschärft), Lesesaal, Hinterlegung, Echtheitsprüfung, Druck' },
      { label: 'Archiv: Archivar', view: 'archive', data: () => clerk(), hint: 'archive.write_official; archive.certify mit Tagesquote; versiegelt nur mit Gegenzeichnung' },
      { label: 'Eigenes Tagebuch', view: 'journal', data: () => journal(), hint: 'nur der Verfasser schreibt; Seiten nur der Reihe nach' },
      { label: 'Fremdes, versiegeltes Tagebuch', view: 'journal', data: () => journal({ isOwner: false, sealed: true, owner: 'Walter Reese', title: 'Notizen' }) },
      { label: 'Gedrucktes Buch (Memoiren)', view: 'book', data: () => book() },
    ],
    events: [],
    calls: {
      rList(archiveId, q) {
        const cat = q && q.category;
        const list = records.filter((r) => !cat || r.category === cat);
        return P.ok({ records: list, page: (q && q.page) || 1, more: false });
      },
      rRead(archiveId, id) {
        const r = records.find((x) => x.id === id);
        if (r && r.sealed) return P.fail('signoff_requested');
        return P.ok(Object.assign({}, r, { body: 'Vor dem Pfarrer Ezekiel Moore und zwei Zeugen schlossen Clara Hollis und Walter Reese den Bund der Ehe. Die Gebühr wurde entrichtet.',
          author: 'Pfarrer Ezekiel Moore', source: 'rm_church_legacy' }));
      },
      rWrite() { return P.ok({ view: clerk(), result: { label: 'Eintrag Nr. 215 angelegt' } }); },
      lList() { return P.ok({ books: [{ id: 3, title: 'Reisen am Flint', author: 'Clara Hollis' }, { id: 2, title: 'Vierzig Jahre am Amboss', author: 'Gideon Hale' },
        { id: 1, title: 'Briefe aus Blackwater', author: 'Ophelia Strand' }], page: 1, more: false }); },
      lRead() { return P.ok(book()); },
      dStore() { return P.ok({ view: archive(), result: { label: 'Hinterlegt' } }); },
      dTake() { return P.ok({ view: archive({ deposits: archive().deposits.slice(1) }), result: { label: 'Abgeholt' } }); },
      vCheck(archiveId, slot) {
        if (slot === 7) return P.ok({ check: { status: 'forged', label: 'Fälschung', item: 'Gewerbeschein', serial: 'GS-0F11-7B20', type: 'Gewerbeschein', holder: 'Clara Hollis', registered: false } });
        return P.ok({ check: { status: 'valid', label: 'Echt und gültig', item: 'Besitzurkunde', serial: 'DE-19A2-44C1', type: 'Besitzurkunde', holder: 'Clara Hollis',
          issuer: 'Grundbuchamt Valentine', issuerJob: 'Grundbuchamt', issuedAt: now - 90 * D, validUntil: 0, registered: true, registerStatus: 'gültig' } });
      },
      bPrint() { return P.ok({ view: archive(), result: { label: '3 Exemplare gedruckt – auch im Lesesaal' } }); },
      cCopy() { return P.ok({ view: clerk(), result: { label: 'Beglaubigte Abschrift ausgestellt' } }); },
      aNearby() { return P.ok([{ id: 21, name: 'Hannah Brandt' }, { id: 22, name: 'Walter Reese' }]); },
      sBuy() { return P.ok({ view: archive({ cash: 1800 }), result: { label: 'Gekauft' } }); },
      jWrite() { return P.ok({ view: journal({ pages: journalPages.concat(['Neue Seite.']).map((text, i) => ({ page: i + 1, text })) }), result: { label: 'Gespeichert' } }); },
      jTitle() { return P.ok({ view: journal({ title: 'Reisen am Flint und weiter' }), result: { label: 'Titel geändert' } }); },
      jSeal() { return P.ok({ view: journal({ sealed: true }), result: { label: 'Tagebuch versiegelt' } }); },
    },
  });
})();
