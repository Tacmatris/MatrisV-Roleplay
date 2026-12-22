/* Beispieldaten: rm_ballistics (Ansicht 'office') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const W = (o) => Object.assign({ registered: false, status: '', statusLabel: '', filed: false }, o);
  const base = {
    office: { label: 'Sheriff-Büro Valentine' }, fee: 500, seconds: { analyze: 20, compare: 15, testFire: 25 },
    weapons: [
      W({ slot: 3, label: 'Cattleman-Revolver', serial: '481516CAT230842', registered: true, status: 'registered', statusLabel: 'eingetragen', owner: 'Ezra Holloway' }),
      W({ slot: 5, label: 'Springfield-Gewehr', serial: '902211SPR118734' }),
    ],
    registered: [
      { label: 'Cattleman-Revolver', serial: '481516CAT230842', status: 'registered', statusLabel: 'eingetragen' },
      { label: 'Doppelflinte', serial: '770031DBL442019', status: 'stolen', statusLabel: 'gestohlen gemeldet' },
    ],
    evidence: [],
  };
  const lab = {
    weapons: [
      W({ slot: 7, label: 'Schofield-Revolver (sichergestellt)', serial: 'ENTFERNT', filed: true }),
      W({ slot: 8, label: 'Lancaster-Repetierer (sichergestellt)', serial: '331907LAN665120', registered: true, status: 'registered', statusLabel: 'eingetragen' }),
    ],
    evidence: [
      { slot: 11, kind: 'casing', eid: 1042, analyzed: false, found: 'gesichert vor 25 Min.', city: 'Valentine', shots: 3 },
      { slot: 12, kind: 'bullet', eid: 1043, analyzed: true, found: 'aus Opfer, Arztpraxis', city: 'Valentine', result: 'Riefenbild 7C2-91A-E04-3BD' },
      { slot: 13, kind: 'casing', eid: 997, analyzed: true, found: 'gesichert gestern', city: 'Rhodes', shots: 1, result: 'Riefenbild 7C2-91A-E04-3BD' },
    ],
  };
  let st = {};
  let role = 'citizen';
  const ov = () => Object.assign({}, P.clone(st), role === 'officer' ? { canRegister: true, canLookup: true, canLab: false }
    : role === 'lab' ? { canRegister: true, canLookup: true, canLab: true } : { canRegister: false, canLookup: false, canLab: false });
  const reset = () => { st = P.clone(base); };
  reset();
  const people = [{ id: 14, name: 'Mae Whitlock' }, { id: 22, name: 'Silas Crane' }];
  const targets = {
    14: { target: 14, name: 'Mae Whitlock', weapons: [W({ slot: 2, label: 'Volcanic-Pistole', serial: '120044VOL889311' })] },
    22: { target: 22, name: 'Silas Crane', weapons: [
      W({ slot: 1, label: 'Repetierschrotflinte', serial: '550190PMP227004', registered: true, status: 'registered', statusLabel: 'eingetragen', owner: 'Abel Doyle' }),
      W({ slot: 4, label: 'Cattleman-Revolver', serial: 'ENTFERNT', filed: true }),
    ] },
  };
  const records = {
    '481516CAT230842': { found: true, serial: '481516CAT230842', label: 'Cattleman-Revolver', owner: 'Ezra Holloway', status: 'registered', statusLabel: 'eingetragen',
      since: now - 86400 * 12, city: 'Valentine', history: [
        { action: 'Eingetragen', note: 'Gebühr bezahlt', created_at: now - 86400 * 12 },
        { action: 'Abfrage', note: 'Deputy Harlan Price', created_at: now - 3600 * 5 },
      ] },
  };

  P.define({
    title: 'Waffenregister & Ballistik',
    errors: ['no_capability', 'serial_removed', 'too_far', 'insufficient_funds', 'declined', 'not_firearm', 'quota_exhausted'],
    scenes: [
      { label: 'Bürger: meine Waffen', view: 'office', data: () => { reset(); role = 'citizen'; return ov(); } },
      { label: 'Deputy: eintragen und abfragen', view: 'office', data: () => { reset(); role = 'officer'; return ov(); }, hint: 'Recht ballistics.register' },
      { label: 'Marshal: Labor', view: 'office', data: () => { reset(); Object.assign(st, P.clone(lab)); role = 'lab'; return ov(); }, hint: 'Recht ballistics.analyze; Reiter „Labor“' },
    ],
    events: [
      { label: 'Fortschritt: Spur sichern (ohne Fenster)', run: () => P.work('Hülse sichern', 5) },
    ],
    calls: {
      nearby() { return P.ok(people); },
      targetWeapons(id) { return targets[id] ? P.ok(P.clone(targets[id])) : P.fail('too_far'); },
      async register(target, slot) {
        await P.sleep(1600);
        const w = targets[target].weapons.find((x) => x.slot === slot);
        if (w.filed) return P.fail('serial_removed');
        Object.assign(w, { registered: true, status: 'registered', statusLabel: 'eingetragen', owner: targets[target].name });
        return P.ok(true);
      },
      lookup(s) {
        const r = records[String(s).toUpperCase()];
        return P.ok(r ? P.clone(r) : { found: false, serial: String(s).toUpperCase() });
      },
      stolen(serial, recovered) {
        const r = st.registered.find((x) => x.serial === serial);
        if (r) Object.assign(r, recovered ? { status: 'registered', statusLabel: 'eingetragen' } : { status: 'stolen', statusLabel: 'gestohlen gemeldet' });
        return P.ok(ov());
      },
      async analyze(slot) {
        await P.sleep(2200);
        const e = st.evidence.find((x) => x.slot === slot);
        e.analyzed = true;
        e.result = 'Riefenbild 7C2-91A-E04-3BD';
        return P.ok({ result: { kind: 'analyze', text: `Riefenbild 7C2-91A-E04-3BD. Treffer im Register: Lancaster-Repetierer Nr. 331907LAN665120, Halter Abel Doyle.`, match: true }, data: ov() });
      },
      async compare(a, b) {
        await P.sleep(1800);
        const ea = st.evidence.find((x) => x.slot === a);
        const eb = st.evidence.find((x) => x.slot === b);
        const same = ea && eb && ea.result && ea.result === eb.result;
        return P.ok({ result: { kind: 'compare', text: same ? 'Übereinstimmung: beide Spuren stammen aus derselben Waffe.' : 'Keine Übereinstimmung (oder noch nicht ausgewertet).' }, data: ov() });
      },
      async testFire(slot) {
        await P.sleep(2500);
        const w = st.weapons.find((x) => x.slot === slot);
        return P.ok({ result: { kind: 'testFire', filed: w.filed, text: w.filed ? 'Nummer weggefeilt – Riefenbild 7C2-91A-E04-3BD bestimmt. 2 Spuren passen:' : 'Riefenbild E19-04B-77C-210. Keine passenden Spuren.',
          matches: w.filed ? [{ kind: 'bullet', id: 1043, city: 'Valentine', at: 'vor 40 Min.', secured: true }, { kind: 'casing', id: 997, city: 'Rhodes', at: 'gestern', secured: true }] : [] }, data: ov() });
      },
      cancel() { return P.ok(true); },
    },
  });
})();
