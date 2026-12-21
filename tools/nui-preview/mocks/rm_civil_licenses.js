/* Beispieldaten: rm_civil_licenses (Meldeamt, Papiere, Pacht, Haendler, Waescherei, Fuehrungen, Trinkgeld, Spende) */
(() => {
  const P = window.Preview;
  const now = P.now();
  const D = 86400;
  const licenses = [
    { key: 'id_card', label: 'Personalausweis', state: 'valid', validUntil: now + 80 * D, issuer: 'Meldeamt Valentine', fee: 500, validDays: 90, carried: true },
    { key: 'hunting', label: 'Jagdschein', state: 'none', fee: 2500, validDays: 30, requires: [{ label: 'Personalausweis', ok: true }],
      quiz: 'Jagdkunde (5 Fragen)', quizPassed: false, quizCooldown: 0 },
    { key: 'fishing', label: 'Angelschein', state: 'valid', validUntil: now + 3 * D, issuer: 'Meldeamt Valentine', fee: 800, validDays: 30, renewable: true, renewFee: 600, carried: false },
    { key: 'guide', label: 'Stadtführer-Schein', state: 'expired', fee: 1500, validDays: 30, minPlaytime: 600, record: true,
      requires: [{ label: 'Personalausweis', ok: true }, { label: 'Wohnsitz Valentine', ok: false }] },
    { key: 'weapon', label: 'Waffenschein', state: 'none', fee: 4000, validDays: 60, issuerOnly: true, record: true },
  ];
  const desk = {
    desk: { id: 'valentine', label: 'Meldeamt Valentine', cityLabel: 'Valentine' }, cash: 8140, season: 'autumn',
    office: { clerk: true, weapon: false, inspect: true },
    licenses,
    rentals: {
      grace: 10, forfeitHours: 6, max: 2,
      items: [
        { kind: 'cart', label: 'Handkarren', hourly: 150, deposit: 2000, lateFee: 200, maxHours: 4, vehicle: true },
        { kind: 'pan', label: 'Goldwaschpfanne', hourly: 50, deposit: 500, lateFee: 75, maxHours: 6 },
        { kind: 'rod', label: 'Angelrute', hourly: 40, deposit: 400, lateFee: 60, maxHours: 6 },
      ],
      mine: [{ id: 311, label: 'Goldwaschpfanne', status: 'active', due: now + 5400, deposit: 500, lateFee: 0 }],
    },
    tasks: {
      treasury: 412000, laborRoom: 18000, errandRoom: 6000, laborLeft: 3, errandLeft: 2, current: null,
      labor: [
        { key: 'sacks', label: 'Mehlsäcke zum Bahnhof tragen', steps: 4, pay: 450 },
        { key: 'mail', label: 'Post sortieren', steps: 3, pay: 350, stamps: true },
        { key: 'fence', label: 'Zaun an der Koppel flicken', steps: 5, pay: 600 },
      ],
    },
  };
  const citizen = () => Object.assign(P.clone(desk), { office: {} });
  const ov = () => P.ok(desk);
  const quiz = {
    key: 'hunting', label: 'Prüfung: Jagdkunde', pass: 4, seconds: 180,
    questions: [
      { q: 'Wann darf ein Muttertier mit Jungtier geschossen werden?', a: ['Nie', 'Nur im Winter', 'Wenn es angreift'] },
      { q: 'Welche Munition ist für Hasen gedacht?', a: ['Kleinkaliber', 'Brandmunition', 'Schrot für Bären'] },
      { q: 'Was tust du mit einem beschädigten Fell?', a: ['Zum Händler – es bringt weniger', 'Wegwerfen – es ist wertlos', 'Mit Farbe ausbessern'] },
      { q: 'Wo darfst du im Stadtgebiet jagen?', a: ['Nirgends', 'Im Park', 'Hinter dem Saloon'] },
      { q: 'Wer prüft deinen Jagdschein?', a: ['Sheriff und Wildhüter', 'Der Barbier', 'Niemand'] },
    ],
  };
  const right = [1, 1, 1, 1, 1];
  const plot = (kind) => kind === 'hive'
    ? { id: 4, kind: 'hive', label: 'Bienenstock am Obstgarten', season: 'summer', leased: true, mine: true, leasedUntil: now + 5 * D, rent: 600,
      health: 82, stock: 7, maxStock: 12, rate: 0.8, weather: 'sunny', temp: 27, tendIn: 0 }
    : { id: 9, kind: 'bed', label: 'Kräuterbeet Nr. 3', season: 'autumn', leased: true, mine: true, leasedUntil: now + 2 * D, rent: 300,
      state: 'growing', plantLabel: 'Ginseng', readyAt: now + 2 * 3600, watered: false, hasCan: true,
      plants: [{ key: 'ginseng', label: 'Ginseng', inSeason: true, growHours: 4, have: 2 }, { key: 'sage', label: 'Salbei', inSeason: false, growHours: 3, have: 1 }],
      recipes: [
        { key: 'tonic', label: 'Kräutertonikum', count: 2, output: 'Tonikum', can: true, inputs: [{ label: 'Ginseng', need: 2, have: 3 }, { label: 'Wasserflasche', need: 1, have: 2 }] },
        { key: 'tea', label: 'Salbeitee', count: 1, output: 'Tee', can: false, inputs: [{ label: 'Salbei', need: 3, have: 1 }] },
      ] };
  const dealer = {
    dealer: { id: 'collector_sd', label: 'Sammlerin Madam Nazar' }, room: 14200, cap: 30000, auction: true, auctionMin: 500, auctionMax: 200000,
    items: [
      { item: 'coin_1795_dollar', label: 'Silberdollar 1795', count: 1, price: 2400 },
      { item: 'arrowhead_obsidian', label: 'Obsidian-Pfeilspitze', count: 3, price: 450 },
      { item: 'card_tarot_cups_04', label: 'Tarotkarte: Vier der Kelche', count: 2, price: 180 },
    ],
    sets: [
      { key: 'arrowheads', label: 'Pfeilspitzen', value: 4200, bonus: 1500, complete: false,
        parts: [{ label: 'Obsidian', have: true }, { label: 'Feuerstein', have: true }, { label: 'Quarz', have: false }, { label: 'Achat', have: false }] },
      { key: 'cups', label: 'Tarot: Kelche', value: 2600, bonus: 800, complete: true,
        parts: [{ label: 'Ass', have: true }, { label: 'Zwei', have: true }, { label: 'Drei', have: true }, { label: 'Vier', have: true }] },
    ],
  };

  P.define({
    title: 'Bürgeramt',
    errors: ['not_at_desk', 'missing_requirement', 'active_warrant', 'open_fines', 'insufficient_funds', 'rental_limit', 'daily_cap', 'no_player_near'],
    scenes: [
      { label: 'Meldeamt (Beamter)', view: 'desk', data: () => desk },
      { label: 'Meldeamt (Bürger)', view: 'desk', data: citizen },
      { label: 'Meine Papiere', view: 'papers', data: () => ({ name: 'Abigail Roberts', licenses: licenses.filter((l) => l.state !== 'none') }) },
      { label: 'Amtshandlungen (Sheriff)', view: 'office', data: () => ({ name: 'Deputy Ellis', office: { weapon: true, inspect: true }, issuable: [licenses[4]] }) },
      { label: 'Bienenstock', view: 'plot', data: () => plot('hive') },
      { label: 'Kräuterbeet', view: 'plot', data: () => plot('bed') },
      { label: 'Sammlerhändler', view: 'dealer', data: () => dealer },
      { label: 'Wäscherei', view: 'laundry', data: () => ({ spot: { id: 2, label: 'Wäscherei am Fluss' },
        services: [{ key: 'wash', label: 'Kleidung waschen', min: 50, max: 300 }, { key: 'dye', label: 'Kleidung färben', min: 200, max: 1200 }],
        colors: ['Schwarz', 'Indigo', 'Ochsenblut', 'Olivgrün'] }) },
      { label: 'Stadtführungen', view: 'tours', data: () => ({ licensed: true, active: false, nightFrom: 22, nightTo: 4, tours: [
        { key: 'valentine_history', label: 'Valentine: Vieh und Whiskey', cityLabel: 'Valentine', stops: 6, here: true, nightOk: true },
        { key: 'sd_ghosts', label: 'Geister von Saint Denis', cityLabel: 'Saint Denis', stops: 8, night: true, here: false, nightOk: false }] }) },
      { label: 'Trinkgeld geben', view: 'tip', data: () => ({ guide: 'Charlotte Balfour', label: 'Valentine: Vieh und Whiskey', max: 1000 }) },
      { label: 'In den Hut (Straßenmusik)', view: 'donate', data: () => ({ name: 'Uncle', busker: 14, max: 500 }) },
    ],
    events: [
      { label: 'Auftrag-Anzeige an/aus', run(P) {
        this.on = !this.on;
        P.send('task', this.on ? { kind: 'labor', label: 'Mehlsäcke zum Bahnhof tragen', step: 2, total: 4, pay: 450,
          steps: [{ label: 'Sack am Laden aufnehmen' }, { label: 'Zum Bahnhof bringen' }, { label: 'Quittung holen' }, { label: 'Zurück zum Meldeamt' }] } : null);
      } },
      { label: 'Führung: Station erreicht', run(P) {
        P.send('tourInfo', { label: 'Valentine: Vieh und Whiskey', step: 3, total: 6, role: 'guide', next: 'Der alte Viehhof' });
        P.send('tourText', { label: 'Valentine: Vieh und Whiskey', step: 3, total: 6, title: 'Der Smithfield’s Saloon',
          text: 'Hier wurde 1881 der erste Viehhandel der Stadt per Handschlag besiegelt. Der Tresen ist noch derselbe – die Einschusslöcher auch.' });
      } },
      { label: 'Tätigkeit (Fortschritt)', run: (P) => P.work('Honig wird geerntet …', 4) },
    ],
    calls: {
      open() { return ov(); },
      licenseBuy(key) {
        const l = licenses.find((x) => x.key === key);
        if (l.requires && l.requires.some((r) => !r.ok)) return { ok: false, data: 'missing_requirement', extra: { label: l.requires.find((r) => !r.ok).label } };
        if (l.quiz && !l.quizPassed) return P.fail('quiz_required');
        if (desk.cash < l.fee) return P.fail('insufficient_funds');
        desk.cash -= l.renewable && l.state === 'valid' ? l.renewFee : l.fee;
        Object.assign(l, { state: 'valid', validUntil: P.now() + l.validDays * D, issuer: 'Meldeamt Valentine', carried: true });
        return ov();
      },
      licenseReplace(key) { licenses.find((x) => x.key === key).carried = true; desk.cash -= 200; return ov(); },
      quizStart(key) {
        const l = licenses.find((x) => x.key === key);
        if (l.quizCooldown > 0) return P.fail('quiz_cooldown');
        return P.ok(quiz);
      },
      quizSubmit(answers) {
        const correct = answers.filter((a, i) => a === right[i]).length;
        const passed = correct >= quiz.pass;
        const l = licenses.find((x) => x.key === quiz.key);
        if (passed) l.quizPassed = true; else l.quizCooldown = 30 * 60;
        return P.ok({ passed, correct, total: answers.length, cooldown: 30 });
      },
      rent(kind, hours) {
        const R = desk.rentals;
        if (R.mine.filter((r) => r.status === 'active').length >= R.max) return P.fail('rental_limit');
        const it = R.items.find((x) => x.kind === kind);
        if (R.mine.some((r) => r.label === it.label && r.status === 'active')) return P.fail('already_rented');
        desk.cash -= it.hourly * hours + it.deposit;
        R.mine.push({ id: 312 + R.mine.length, label: it.label, status: 'active', due: P.now() + hours * 3600, deposit: it.deposit, lateFee: 0 });
        return ov();
      },
      rentalReturn(id) {
        const r = desk.rentals.mine.find((x) => x.id === id);
        desk.cash += r.deposit; desk.rentals.mine = desk.rentals.mine.filter((x) => x.id !== id);
        return ov();
      },
      laborTake(key) {
        const t = desk.tasks.labor.find((x) => x.key === key);
        desk.tasks.current = { kind: 'labor', label: t.label, step: 1, total: t.steps, pay: t.pay };
        desk.tasks.laborLeft -= 1;
        P.send('task', Object.assign({ steps: [{ label: 'Am Laden beginnen' }] }, desk.tasks.current));
        return ov();
      },
      errandTake() {
        desk.tasks.current = { kind: 'errand', label: 'Umschlag an Sheriff Malloy', expires: P.now() + 900, pay: 300 };
        P.send('task', desk.tasks.current);
        return ov();
      },
      taskCancel() { desk.tasks.current = null; P.send('task', null); return P.ok(true); },
      async issueTo(sid, key) {
        await P.sleep(1500);
        const l = licenses.find((x) => x.key === key);
        return P.ok({ label: l.label, name: 'Jack Marston' });
      },
      async inspect() {
        await P.sleep(1200);
        return P.ok({ name: 'Micah Bell', docs: [
          { label: 'Personalausweis', serial: 'PA-1889-4471', status: 'valid', holderMatches: true, issuer: 'Meldeamt Strawberry', validUntil: now + 40 * D, registry: 'im Register' },
          { label: 'Jagdschein', serial: 'JS-1889-0932', status: 'forged', holderMatches: true, issuer: 'Meldeamt Valentine', validUntil: now + 9 * D, registry: 'Nummer unbekannt' },
          { label: 'Waffenschein', serial: 'WS-1888-0107', status: 'replaced', holderMatches: false, holder: 'Bill Williamson', issuer: 'Sheriff Rhodes', validUntil: now - 4 * D, registry: 'ersetzt am 02.11.' },
        ] });
      },
      plotLease() { return P.fail('plot_limit'); },
      plotRelease() { return P.ok(true); },
      async hiveTend() { await P.progress('Bienen werden versorgt …', 3); return P.ok(true); },
      async hiveHarvest() { await P.progress('Honig wird geerntet …', 4); return P.ok({ count: 7 }); },
      async bedWater() { await P.progress('Gießen …', 2); return P.ok(true); },
      async bedPlant() { await P.progress('Pflanzen …', 3); return P.ok(true); },
      async bedHarvest() { await P.progress('Ernten …', 3); return P.fail('not_ready_yet'); },
      async craft() { await P.progress('Kräutertonikum wird gekocht …', 4); return P.ok(true); },
      dealerSell(id, item, count) {
        const it = dealer.items.find((x) => x.item === item);
        if (it.price * count > dealer.room) return P.fail('daily_cap');
        dealer.room -= it.price * count; it.count -= count;
        dealer.items = dealer.items.filter((x) => x.count > 0);
        return P.ok(dealer);
      },
      dealerSellSet(id, key) {
        const s = dealer.sets.find((x) => x.key === key);
        if (s.value > dealer.room) return P.fail('daily_cap');
        dealer.room -= s.value; dealer.sets = dealer.sets.filter((x) => x.key !== key);
        return P.ok(dealer);
      },
      consign(id, item, cents) {
        if (cents < dealer.auctionMin || cents > dealer.auctionMax) return P.fail('invalid_price');
        const it = dealer.items.find((x) => x.item === item);
        it.count -= 1; dealer.items = dealer.items.filter((x) => x.count > 0);
        return P.ok(dealer);
      },
      async laundryOffer() { await P.sleep(800); await P.progress('Wäsche wird geschrubbt …', 4); return P.ok(true); },
      async tourStart() { await P.sleep(400); P.send('tourInfo', { label: 'Valentine: Vieh und Whiskey', step: 1, total: 6, next: 'Bahnhof' }); return P.ok(true); },
      tourStop() { P.send('tourInfo', null); return P.ok(true); },
      tourTip() { return P.ok(true); },
      donate() { return P.ok(true); },
    },
    posts: {
      'civ:closest': () => ({ ok: true, data: 21 }),
    },
  });
})();
