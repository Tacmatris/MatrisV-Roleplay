/* Beispieldaten: rm_postal_stagecoach (Ansicht 'post') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const H = 3600;
  const prices = { postage: 50, courier: 150, courierEnabled: true, needPaper: true, maxSubject: 60, maxText: 1200, perWord: 15, telegramMin: 100, maxWords: 40,
    moveFee: 500, maxStacks: 6, maxWeight: 60000, parcel: { base: 200, perKg: 10, perMinute: 5 } };
  const base = (o) => Object.assign({
    office: { id: 'valentine', label: 'Postamt Valentine', atCounter: true, atCoach: false },
    box: { code: 'VAL-104', office: 'valentine', officeLabel: 'Valentine' },
    caps: {}, prices, paper: 3, now,
    inbox: [
      { kindLabel: 'Brief', from: 'Cornelius Pike', fromOffice: 'Saint Denis', subject: 'Zur Pacht am Fluss', status: 'ready', statusLabel: 'im Fach' },
      { kindLabel: 'Telegramm', from: 'Ada Quill', fromOffice: 'Rhodes', subject: '', status: 'ready', statusLabel: 'im Fach' },
      { kindLabel: 'Paket', from: 'Hettie Larkspur', fromOffice: 'Blackwater', subject: '3 Posten', status: 'waiting', statusLabel: 'mit der Kutsche unterwegs', eta: now + 14 * 60 },
    ],
    sent: [
      { kindLabel: 'Brief', to: 'STD-311', toOffice: 'Saint Denis', subject: 'Glückwunsch', status: 'collected', statusLabel: 'abgeholt', fee: 50 },
      { kindLabel: 'Telegramm', to: 'RHO-122', toOffice: 'Rhodes', subject: '', status: 'queued', statusLabel: 'beim Telegrafisten', eta: now + 120, fee: 135 },
    ],
    inventory: [{ slot: 3, label: 'Kaffeebohnen', count: 4, weight: 2000 }, { slot: 6, label: 'Fotografie', count: 1, weight: 100 }, { slot: 8, label: 'Hufeisen', count: 8, weight: 4000 }],
    letters: [
      { slot: 12, label: 'Brief von Cornelius Pike', description: 'Zur Pacht am Fluss' },
      { slot: 13, label: 'Telegramm von Ada Quill', description: 'Rhodes' },
      { slot: 14, label: 'Brief (ohne Stempel)', description: 'Ein gefalteter Zettel' },
    ],
    fares: [{ id: 'strawberry', label: 'Strawberry', minutes: 9, price: 225 }, { id: 'rhodes', label: 'Rhodes', minutes: 14, price: 350 }, { id: 'blackwater', label: 'Blackwater', minutes: 18, price: 450 }],
    tickets: [
      { slot: 20, from: 'valentine', fromLabel: 'Valentine', toLabel: 'Rhodes', minutes: 14, validUntil: now + 20 * H, status: 'valid', statusLabel: 'gültig' },
      { slot: 21, from: 'strawberry', fromLabel: 'Strawberry', toLabel: 'Valentine', minutes: 9, validUntil: now - H, status: 'expired', statusLabel: 'abgelaufen' },
    ],
  }, o || {});
  const staff = () => base({
    caps: { operate: true, deliver: true, drive: true, intercept: true },
    queue: [
      { id: 88, text: 'ANKOMME DIENSTAG STOP BITTE PFERD BEREITHALTEN STOP', from: 'Ezra Holloway', to: 'VAL-210', toOffice: 'Valentine', words: 7, created: now - 90 },
      { id: 89, text: 'WARE ERHALTEN STOP DANKE', from: 'Ada Quill', to: 'STD-118', toOffice: 'Saint Denis', words: 4, created: now - 40, own: true },
    ],
    bag: [
      { id: 71, kindLabel: 'Brief', to: 'VAL-210', recipient: 'Mabel Thornbury', online: true },
      { id: 72, kindLabel: 'Telegramm', to: 'VAL-305', online: false },
    ],
    bagMax: 10,
    intercept: { box: 'VAL-305', untilAt: now + 25 * 60 },
    sack: [{ kindLabel: 'Brief', toOffice: 'Strawberry', readyAt: now + 300 }, { kindLabel: 'Paket', toOffice: 'Rhodes', readyAt: now - 60 }],
    sackMax: 30, inCoach: true, waitingHere: 4,
    office: { id: 'valentine', label: 'Postamt Valentine', atCounter: true, atCoach: true },
  });
  let mode = 'citizen';
  const current = () => (mode === 'staff' ? staff() : base());

  P.define({
    title: 'Post & Postkutsche',
    errors: ['unknown_box', 'need_paper', 'insufficient_funds', 'rate_limited', 'too_many_words', 'need_coach', 'nothing_for_here', 'no_intercept', 'invalid_mail', 'own_telegram'],
    scenes: [
      { label: 'Bürger: Postfach', view: 'post', data: () => { mode = 'citizen'; return Object.assign(base(), { tab: 'box' }); }, hint: 'Postfachnummer = Anschrift; Laufzeit nach Kutschroute' },
      { label: 'Bürger: Schreiben', view: 'post', data: () => { mode = 'citizen'; return Object.assign(base(), { tab: 'write' }); }, hint: 'Brief, Telegramm (je Wort), Paket (Gewicht + Strecke)' },
      { label: 'Bürger: Lesen', view: 'post', data: () => { mode = 'citizen'; return Object.assign(base(), { tab: 'read' }); }, hint: 'Poststempel nur mit passendem Schlüssel' },
      { label: 'Bürger: Kutsche', view: 'post', data: () => { mode = 'citizen'; return Object.assign(base({ office: { id: 'valentine', label: 'Postamt Valentine', atCounter: true, atCoach: true } }), { tab: 'coach' }); } },
      { label: 'Postdienst: Telegraf, Zustellung, Abschrift', view: 'post', data: () => { mode = 'staff'; return Object.assign(staff(), { tab: 'service' }); }, hint: 'telegraph.operate / post.deliver / telegraph.intercept (Gegenzeichnung)' },
      { label: 'Kutscher: Postsack', view: 'post', data: () => { mode = 'staff'; return Object.assign(staff(), { tab: 'coach' }); }, hint: 'post.stagecoach_drive; Abgabe frühestens nach Fahrzeit' },
    ],
    events: [
      { label: 'Fortschritt: Morsen', run: () => P.progress('Telegramm morsen', 6) },
      { label: 'Fortschritt beendet', run: () => P.send('progressEnd') },
    ],
    posts: { 'po:nearest': () => ({ ok: true, target: 9 }) },
    calls: {
      view() { return P.ok(current()); },
      collect() { return P.ok({ view: base({ inbox: [base().inbox[2]] }), result: { label: '2 Sendungen entnommen' } }); },
      moveBox() { return P.ok({ view: base(), result: { label: 'Postfach verlegt', amount: 500 } }); },
      sendLetter() { return P.ok({ view: base({ paper: 2 }), result: { label: 'Brief an VAL-210 aufgegeben', amount: 50 } }); },
      sendTelegram() { return P.ok({ view: base(), result: { label: 'Telegramm aufgegeben', amount: 105 } }); },
      sendParcel() { return P.ok({ view: base(), result: { label: 'Paket aufgegeben', amount: 330 } }); },
      read(slot) {
        if (slot === 14) return P.ok({ stamped: false, label: 'Brief (ohne Stempel)', text: 'Treffpunkt heute Nacht an der alten Mühle. Komm allein.' });
        if (slot === 13) return P.ok({ stamped: true, kind: 'telegram', kindLabel: 'Telegramm', from: 'Ada Quill', fromBox: 'RHO-122', to: 'VAL-104', office: 'RHODES', date: now - 3 * H, text: 'LIEFERUNG VERSPAETET STOP ANKUNFT FREITAG STOP' });
        return P.ok({ stamped: true, kind: 'letter', kindLabel: 'Brief', from: 'Cornelius Pike', fromBox: 'STD-311', to: 'VAL-104', subject: 'Zur Pacht am Fluss', office: 'SAINT DENIS', date: now - 26 * H,
          text: 'Werte Nachbarin,\n\ndie Pacht für das Flussufer läuft zum Monatsende aus. Ich biete Euch an, sie zu den alten Bedingungen zu übernehmen.\n\nMit Gruß\nC. Pike' });
      },
      buyTicket() { return P.ok({ view: base(), result: { label: 'Fahrschein gekauft', amount: 350 } }); },
      async board() { await P.progress('Fahrt nach Rhodes', 3); return P.ok({ result: { label: 'Angekommen' } }); },
      async transmit() { await P.progress('Telegramm morsen', 3); return P.ok({ view: staff(), result: { label: 'Telegramm gemorst', amount: 20 } }); },
      fillBag() { return P.ok({ view: staff(), result: { label: '2 Sendungen in der Tasche' } }); },
      returnBag() { return P.ok({ view: staff(), result: { label: 'Tasche zurückgegeben' } }); },
      handDeliver() { return P.ok({ view: staff(), result: { label: 'Zugestellt', amount: 40 } }); },
      intercept() { return P.ok({ view: staff(), result: { label: 'Gegenzeichnung angefragt' } }); },
      interceptRead() { return P.ok({ list: [{ text: 'GELD LIEGT BEREIT STOP SELBER ORT STOP', from: 'Unbekannt', fromBox: 'BLW-090', office: 'Blackwater', date: now - 2 * H }] }); },
      loadMail() { return P.ok({ view: staff(), result: { label: '4 Sendungen geladen' } }); },
      unloadMail() { return P.fail('nothing_for_here'); },
    },
  });
})();
