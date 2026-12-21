/* Beispieldaten: rm_doctor (Krankenblatt, eigene Verletzungen, Rechnungen, Schalter, Bericht, Praxisbuch, Menue) */
(() => {
  const P = window.Preview;
  const now = P.now();
  const D = 86400;
  const chart = {
    target: 9, name: 'Bill Williamson', dead: false, inClinic: true, health: 38, maxHealth: 100,
    flags: { revive: true, autopsy: false, deathCertificate: true, prescribe: true, certificate: true, bill: true, quarantine: true, release: true },
    maxQuarantine: 60, bills: { min: 100, max: 20000 },
    rxItems: [{ value: 'tonic_laudanum', label: 'Laudanum', max: 3 }, { value: 'tonic_morphine', label: 'Morphium', max: 2 }],
    injuries: [
      { id: 1, label: 'Schusswunde', severity: 3, bone: 'torso', created: now - 900, surgery: true, seconds: 25, items: ['Verband ×2', 'Antiseptikum'],
        tools: ['Skalpell', 'Pinzette'], clinic: true },
      { id: 2, label: 'Platzwunde', severity: 1, bone: 'head', created: now - 600, seconds: 8, items: ['Verband'] },
      { id: 3, label: 'Knochenbruch', severity: 2, bone: 'leg', created: now - 1200, seconds: 15, items: ['Schiene', 'Verband'], missing: ['Schiene'], blocked: 'missing_items' },
    ],
    prescriptions: [
      { item: 'Laudanum', qty: 2, status: 'valid', valid_until: now + 3 * D },
      { item: 'Morphium', qty: 1, status: 'redeemed', valid_until: now - D },
    ],
    records: [
      { created: now - 10 * D, kind: 'treatment', summary: 'Prellung am Arm versorgt', doctor_name: 'Dr. Ruth Calder' },
      { created: now - 4 * D, kind: 'bill_paid', summary: 'Rechnung #212 über $18,00 bezahlt', doctor_name: 'Dr. Ruth Calder' },
      { created: now - 900, kind: 'death', summary: 'Kurz bewusstlos nach Schusswechsel', doctor_name: '–' },
    ],
  };
  const desk = {
    job: 'Arztpraxis Valentine',
    flags: { deathCertificate: true, release: true, bill: true },
    deaths: [
      { id: 71, created: now - 3600, name: 'Unbekannter Mann', causeLabel: 'Schussverletzung', certified: false, examined: true },
      { id: 69, created: now - D, name: 'Eliza Doyle', causeLabel: 'Sturz', certified: true },
    ],
    quarantine: [{ cid: 'char:1010', name: 'Thomas Reed', clinicLabel: 'Arztpraxis Valentine', remaining_sec: 22 * 60, online: true, reason: 'Verdacht auf Cholera' }],
    bills: [
      { id: 221, name: 'Bill Williamson', amount: 3500, reason: 'Schusswunde versorgt', doctor_name: 'Dr. Ruth Calder' },
      { id: 224, name: 'Sadie Adler', amount: 1200, reason: 'Attest', doctor_name: 'Dr. Ruth Calder' },
    ],
  };
  const myBills = { atDesk: true, bills: [{ id: 221, amount: 3500, reason: 'Schusswunde versorgt', doctor_name: 'Dr. Ruth Calder', created: now - 1800 }] };

  P.define({
    title: 'Arzt',
    errors: ['no_capability', 'not_on_duty', 'missing_items', 'clinic_required', 'target_too_far', 'signoff_required'],
    scenes: [
      { label: 'Krankenblatt (Patient wach)', view: 'chart', data: () => chart },
      { label: 'Krankenblatt (bewusstlos)', view: 'chart', data: () => Object.assign({}, chart, { dead: true, inClinic: false, health: 0, name: 'Unbekannter Mann' }) },
      { label: 'Eigene Verletzungen', view: 'self', data: { injuries: chart.injuries.slice(1) } },
      { label: 'Meine Arztrechnungen', view: 'bills', data: () => myBills },
      { label: 'Schalter (NPC-Arzt)', view: 'npc', data: { clinic: 'Arztpraxis Valentine', injuries: 2, fee: 2500 } },
      { label: 'Obduktionsbericht', view: 'report', data: { name: 'Unbekannter Mann', died: '21.12.1889, 14:20', cause: 'Schussverletzung (Rumpf)', weapon: 'Revolver, Kaliber .45', killer: 'Fremdeinwirkung' } },
      { label: 'Praxisbuch', view: 'desk', data: () => desk },
      { label: 'Auswahlmenü', view: 'menu', data: { title: 'Patient: Bill Williamson', items: ['Krankenblatt öffnen', 'Tragen', 'Auf die Liege legen', 'Wiederbeleben'] } },
    ],
    events: [
      { label: 'Fortschritt: Behandlung', run: () => P.work('Schusswunde operieren', 6) },
      { label: 'Quarantäne-Anzeige an', run: () => P.send('quarantine', { seconds: 22 * 60, clinic: 'Arztpraxis Valentine', reason: 'Verdacht auf Cholera' }) },
      { label: 'Quarantäne-Anzeige aus', run: () => P.send('quarantineEnd') },
    ],
    calls: {
      prescribe(target, item, qty) {
        const rx = chart.rxItems.find((x) => x.value === item);
        if (qty > rx.max) return P.fail('invalid_count');
        chart.prescriptions.unshift({ item: rx.label, qty, status: 'valid', valid_until: P.now() + 3 * D });
        return P.ok(chart);
      },
      certificate() { chart.records.unshift({ created: P.now(), kind: 'certificate', summary: 'Gesundheitsattest ausgestellt', doctor_name: 'Dr. Ruth Calder' }); return P.ok(chart); },
      async billIssue(target, amount) { await P.sleep(1300); return P.ok({ id: 230, paid: amount <= 2500 }); },
      quarantine() { return P.fail('signoff_required'); },
      myBills() { return P.ok(myBills); },
      billPay(id) { myBills.bills = myBills.bills.filter((b) => b.id !== id); return P.ok(true); },
      desk() { return P.ok(desk); },
      deathCertificate(net, id) { desk.deaths.find((x) => x.id === id).certified = true; return P.ok(true); },
      quarantineRelease(cid) { desk.quarantine = desk.quarantine.filter((x) => x.cid !== cid); return P.ok(true); },
      billCancel(id) { desk.bills = desk.bills.filter((b) => b.id !== id); return P.ok(true); },
    },
    posts: {
      // Lange Handlung: Lua uebernimmt (Fokus frei, Fortschritt), danach oeffnet der Client das Krankenblatt neu
      async 'doctor:action'(body) {
        setTimeout(async () => {
          P.setStatus('hidden');
          if (body.kind === 'npc') { await P.progress('Der Arzt behandelt dich', 4); return; }
          const inj = chart.injuries.find((i) => i.id === body.id);
          await P.progress(body.kind === 'revive' ? 'Wiederbeleben' : (inj ? (inj.surgery ? 'Operation: ' : 'Behandlung: ') + inj.label : 'Behandlung'), 4);
          if (inj) chart.injuries = chart.injuries.filter((i) => i.id !== body.id);
          if (body.kind === 'treat') { chart.health = Math.min(100, chart.health + 25); P.openView('chart', chart); }
        }, 50);
        return { ok: true };
      },
      'doctor:menu': () => ({ ok: true }),
    },
  });
})();
