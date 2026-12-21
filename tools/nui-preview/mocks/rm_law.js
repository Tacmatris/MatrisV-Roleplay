/* Beispieldaten: rm_law (Dienstbuch, Papiere, Bussgeld, Haft, eigene Bussgelder, Menue, Haft-Anzeige) */
(() => {
  const P = window.Preview;
  const now = P.now();
  const D = 86400;
  const people = {
    'char:1001': { cid: 'char:1001', name: 'Micah Bellweather', online: true, wanted: 3, warrant: true, seen: now - 300 },
    'char:1002': { cid: 'char:1002', name: 'Josiah Trelawny', online: false, wanted: 0, warrant: false, seen: now - 2 * D },
    'char:1003': { cid: 'char:1003', name: 'Sadie Adler', online: true, wanted: 0, warrant: false, seen: now - 60 },
    'char:1004': { cid: 'char:1004', name: 'Bill Williamson', online: true, wanted: 1, warrant: false, seen: now - 900 },
  };
  const dash = {
    me: 'Deputy Hosea Matthews', officer: true, maxWanted: 5, minBounty: 1000,
    caps: { wanted: true, bounty: true, warrant: true, fine: true, jail: true, armory: true },
    wanted: [
      { id: 1, cid: 'char:1001', name: 'Micah Bellweather', level: 3, reason: 'Postkutschenüberfall bei Riggs Station', created: now - 2 * 3600 },
      { id: 2, cid: 'char:1004', name: 'Bill Williamson', level: 1, reason: 'Schlägerei im Saloon', created: now - 40 * 60 },
    ],
    bounties: [{ id: 7, cid: 'char:1001', name: 'Micah Bellweather', amount: 25000, reason: 'Postkutschenüberfall', created: now - 3600 }],
    warrants: [{ id: 3, cid: 'char:1001', name: 'Micah Bellweather', wtype: 'arrest', reason: 'Raub, Widerstand', expires: now + 2 * D, serial: 'HB-1889-0042' }],
    fines: [
      { id: 55, cid: 'char:1004', name: 'Bill Williamson', amount: 2500, reason: 'Ruhestörung', status: 'open', due_at: now + D, officer_name: 'Deputy Matthews' },
      { id: 49, cid: 'char:1002', name: 'Josiah Trelawny', amount: 6000, reason: 'Betrug am Spieltisch', status: 'overdue', due_at: now - D, officer_name: 'Sheriff Malloy' },
    ],
    jail: [{ cid: 'char:1004', name: 'Bill Williamson', stationLabel: 'Sheriff Valentine', remaining_sec: 14 * 60, reason: 'Trunkenheit', online: true }],
    equipment: [
      { id: 1, label: 'Dienstrevolver (Cattleman)', serial: 'SV-CAT-1187', issued: now - 5 * D },
      { id: 2, label: 'Repetiergewehr', serial: 'SV-CAR-0412', issued: now - 5 * D },
    ],
  };
  const file = (cid) => {
    const p = people[cid];
    return {
      person: p, caps: { wanted: true, warrant: true, bounty: true },
      jail: cid === 'char:1004' ? { remaining_sec: 14 * 60 } : null,
      wanted: dash.wanted.filter((w) => w.cid === cid),
      warrants: dash.warrants.filter((w) => w.cid === cid).map((w) => Object.assign({ status: 'gültig' }, w)),
      fines: dash.fines.filter((f) => f.cid === cid).map((f) => Object.assign({ created: f.due_at - 3 * D }, f)),
      bounties: dash.bounties.filter((b) => b.cid === cid).map((b) => Object.assign({ status: 'offen' }, b)),
      documents: [
        { doc_type: 'Waffenschein', serial: 'WS-1889-1201', status: 'valid', statusLabel: 'gültig', issued_at: now - 30 * D, valid_until: now + 60 * D },
        { doc_type: 'Jagdschein', serial: 'JS-1889-0877', status: 'revoked', statusLabel: 'widerrufen', issued_at: now - 90 * D, valid_until: now - D },
      ],
      records: [
        { created: now - 3 * D, kind: 'fine', summary: 'Bußgeld $25,00 – Ruhestörung', officer_name: 'Deputy Matthews' },
        { created: now - 2 * 3600, kind: 'wanted', summary: 'Fahndung Stufe 3 – Postkutschenüberfall', officer_name: 'Sheriff Malloy' },
        { created: now - 3600, kind: 'forgery', summary: 'Gefälschten Waffenschein vorgelegt (eingezogen)', officer_name: 'Deputy Matthews' },
      ],
    };
  };
  const docs = {
    name: 'Micah Bellweather', target: 5, canConfiscate: true, docs: [
      { label: 'Waffenschein', status: 'valid', holder: 'Micah Bellweather', holderMatches: true, issuer: 'Sheriff Valentine', issuedAt: now - 30 * D,
        validUntil: now + 60 * D, serial: 'WS-1889-1201', data: { Waffen: 'Faustfeuerwaffen, Gewehre' }, slot: 4, item: 'document_weapon_license' },
      { label: 'Pferdepapiere', status: 'forged', holder: 'Arthur Callahan', holderMatches: false, issuer: 'Mietstall Valentine', issuedAt: now - 10 * D,
        serial: 'HP-1889-04417', data: { Pferd: 'Black Bess', Brand: 'Nr. 1042' }, slot: 7, item: 'document_horse_papers' },
      { label: 'Jagdschein', status: 'expired', holder: 'Micah Bellweather', holderMatches: true, issuer: 'Bürgeramt Rhodes', issuedAt: now - 90 * D,
        validUntil: now - D, serial: 'JS-1889-0877', slot: 9, item: 'document_hunting_license' },
      { label: 'Empfehlungsschreiben', status: 'no_seal', holder: 'Micah Bellweather', holderMatches: true, slot: 11, item: 'document_letter' },
    ],
  };
  const myFines = { atDesk: true, station: 'Sheriff Valentine', fines: [
    { id: 55, amount: 2500, reason: 'Ruhestörung', status: 'open', due_at: now + D },
    { id: 41, amount: 1500, reason: 'Reiten auf dem Gehweg', status: 'paid', due_at: now - 5 * D },
  ] };

  P.define({
    title: 'Gesetz',
    errors: ['no_capability', 'not_on_duty', 'outside_jurisdiction', 'target_too_far', 'signoff_requested', 'amount_exceeds_limit'],
    scenes: [
      { label: 'Dienstbuch (Deputy)', view: 'records', data: () => dash },
      { label: 'Dienstbuch (Kopfgeldjäger)', view: 'records', data: () => Object.assign({}, dash, { officer: false, me: 'Sadie Adler', caps: {} }) },
      { label: 'Papiere prüfen', view: 'documents', data: () => docs },
      { label: 'Bußgeld ausstellen', view: 'fine', data: { name: 'Bill Williamson', target: 9 } },
      { label: 'Einsperren', view: 'sentence', data: { name: 'Bill Williamson', target: 9, max: 30 } },
      { label: 'Meine Bußgelder', view: 'myfines', data: () => myFines },
      { label: 'Auswahlmenü', view: 'menu', data: { title: 'Gefangener: Bill Williamson', items: ['Durchsuchen', 'Papiere prüfen', 'Bußgeld ausstellen', 'In die Zelle bringen', 'Fesseln lösen'] } },
    ],
    events: [
      { label: 'Haft-Anzeige an', run: () => P.send('jail', { seconds: 14 * 60 + 32, station: 'Sheriff Valentine', reason: 'Trunkenheit und Ruhestörung' }) },
      { label: 'Haft-Anzeige aus', run: () => P.send('jailEnd') },
    ],
    calls: {
      dashboard() { return P.ok(dash); },
      personSearch(q) {
        const s = String(q || '').toLowerCase().trim();
        if (s.length < 2) return P.fail('query_too_short');
        return P.ok(Object.values(people).filter((p) => p.name.toLowerCase().includes(s) || p.cid.includes(s)));
      },
      personFile(cid) { return people[cid] ? P.ok(file(cid)) : P.fail('not_found'); },
      addNote() { return P.ok(true); },
      wantedSet(o) {
        if (!o.reason || o.reason.length < 3) return P.fail('invalid_input');
        dash.wanted.unshift({ id: Date.now(), cid: o.cid, name: people[o.cid].name, level: o.level, reason: o.reason, created: P.now() });
        people[o.cid].wanted = Math.max(people[o.cid].wanted, o.level);
        return P.ok(true);
      },
      wantedClear(id) { dash.wanted = dash.wanted.filter((w) => w.id !== id); return P.ok(true); },
      warrantRequest() { return P.fail('signoff_requested'); },
      warrantRevoke(id) { dash.warrants = dash.warrants.filter((w) => w.id !== id); return P.ok(true); },
      bountyPost(o) {
        if (!o.amount || o.amount < dash.minBounty) return P.fail('invalid_amount');
        dash.bounties.unshift({ id: Date.now(), cid: o.cid, name: people[o.cid].name, amount: o.amount, reason: o.reason, created: P.now() });
        return P.ok(true);
      },
      bountyCancel(id) { dash.bounties = dash.bounties.filter((b) => b.id !== id); return P.ok(true); },
      fineCancel(id) { dash.fines = dash.fines.filter((f) => f.id !== id); return P.ok(true); },
      jailRelease(cid) { dash.jail = dash.jail.filter((j) => j.cid !== cid); return P.ok(true); },
      equipmentLost(id) { dash.equipment = dash.equipment.filter((e) => e.id !== id); return P.ok(true); },
      confiscateDocument(target, slot) { docs.docs = docs.docs.filter((d) => d.slot !== slot); return P.ok(docs.docs); },
      async fineIssue(o) { if (o.amount > 10000) return P.fail('amount_exceeds_limit'); await P.sleep(900); return P.ok(true); },
      async jail(target, minutes) { if (minutes > 30) return P.fail('minutes_exceeds_limit'); await P.sleep(900); return P.ok(true); },
      myFines() { return P.ok(myFines); },
      finePay(id) { const f = myFines.fines.find((x) => x.id === id); f.status = 'paid'; return P.ok(true); },
    },
  });
})();
