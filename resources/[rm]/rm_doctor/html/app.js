/*
  rm_doctor :: app.js
  Krankenblatt (Behandlung, Rezept, Attest, Rechnung, Quarantaene, Wiederbelebung, Totenschein, Obduktion),
  eigene Verletzungen, Arztrechnungen, Praxisbuch, Schalter-Arzt, Obduktionsbericht, Auswahlmenue,
  Fortschrittsanzeige und Quarantaene-Anzeige (ohne Fokus).
  Alle Daten per textContent; jede Aktion prueft der Server erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, fmtMin, $ } = U;

  U.addReasons({
    not_ready: 'Das Arzt-System startet noch.', self: 'Nicht bei dir selbst.', target_not_loaded: 'Die Person ist nicht bereit.',
    consent_denied: 'Der Patient lehnt ab.', consent_required: 'Zuerst untersuchen (Zustimmung des Patienten).',
    consent_pending: 'Der Patient wird gerade schon gefragt.', invalid_args: 'Angaben unvollständig.', invalid_amount: 'Ungültiger Betrag.',
    not_prescribable: 'Nicht rezeptpflichtig / nicht erlaubt.', invalid_qty: 'Ungültige Menge.', qty_exceeds_limit: 'Menge über der Höchstmenge.',
    too_many_prescriptions: 'Der Patient hat schon zu viele offene Rezepte.', target_cannot_carry: 'Der Patient kann nichts mehr tragen.',
    document_failed: 'Dokument konnte nicht ausgestellt werden.', too_many_open_bills: 'Zu viele offene Rechnungen.',
    bill_not_found: 'Rechnung nicht (mehr) offen.', not_at_desk: 'Nur am Schalter einer Praxis.', wrong_job: 'Gehört zu einer anderen Praxis.',
    insufficient_funds: 'Nicht genug Bargeld.', payment_failed: 'Bezahlung fehlgeschlagen.', already_quarantined: 'Bereits in Quarantäne.',
    not_quarantined: 'Nicht in Quarantäne.', clinic_required: 'Das geht nur in einer Praxis.', signoff_requested: 'Gegenzeichnung angefragt – warte auf Freigabe.',
    signoff_invalid: 'Freigabe ungültig oder abgelaufen.', no_death: 'Kein passender Todesfall.', already_certified: 'Totenschein bereits ausgestellt.',
    was_revived: 'Die Person wurde wiederbelebt.', no_job: 'Kein Dienstverhältnis.', jobs_unavailable: 'Job-System nicht verfügbar.',
  });

  const SEV = { 1: 'leicht', 2: 'mittel', 3: 'schwer' };
  const BONE = { head: 'Kopf', torso: 'Rumpf', arm: 'Arm', leg: 'Bein', body: 'Körper' };
  const BLOCK = {
    clinic_required: 'nur in der Praxis', missing_items: 'Material fehlt', no_capability: 'nicht befugt', not_on_duty: 'nicht im Dienst',
    untreatable: 'nicht behandelbar', mentor_required: 'Ausbilder nötig', outside_jurisdiction: 'außerhalb der Zuständigkeit',
  };
  const KIND = {
    treatment: 'Behandlung', surgery: 'Operation', revive: 'Wiederbelebung', prescription: 'Rezept', certificate: 'Attest', bill: 'Rechnung',
    bill_paid: 'Rechnung bezahlt', bill_cancelled: 'Rechnung storniert', death: 'Todesfall', death_certificate: 'Totenschein', autopsy: 'Obduktion',
    quarantine: 'Quarantäne', quarantine_end: 'Quarantäne beendet', npc_treatment: 'Schalter-Behandlung', self_care: 'Selbstversorgung',
  };
  const RX_STATUS = { valid: ['gültig', 'ok'], redeemed: ['eingelöst', 'warn'], revoked: ['widerrufen', 'err'] };

  const S = { view: null, data: null, tab: 'deaths' };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');

  const setStatus = (msg) => { $('status-line').textContent = msg || ''; };
  const flags = () => (S.data && S.data.flags) || {};
  const table = (heads, rows, empty) => rows.length === 0
    ? h('div', { class: 'rm-empty', text: empty || 'Keine Einträge.' })
    : h('table', { class: 'rm-table' }, h('thead', null, h('tr', null, heads.map((x) => h('th', { text: x })))), h('tbody', null, rows));

  function shell(title, sub, size, hint) {
    frame.className = 'frame rm-leather' + (size ? ' ' + size : '');
    $('doc-title').textContent = title;
    $('doc-sub').replaceChildren(...(sub || []).filter(Boolean));
    $('tabs').replaceChildren();
    $('hint').textContent = hint || 'ESC / Rücktaste = Schließen';
    setStatus('');
    content.replaceChildren();
    app.classList.remove('rm-hidden');
  }
  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() { if (!S.view) return; hide(); U.releaseFocus(); }
  $('btn-close').addEventListener('click', close);

  /** Lange Handlung an Lua uebergeben (Fokus wird dort freigegeben, Akte danach neu geoeffnet). */
  function longAction(kind, extra) {
    const body = Object.assign({ kind }, extra || {});
    hide();
    U.post('doctor:action', body);
  }

  // ---------------------------------------------------------------------------
  // Krankenblatt
  // ---------------------------------------------------------------------------
  function injuryRow(inj) {
    const blocked = inj.blocked;
    const meta = [];
    if (inj.blocked === 'untreatable' || inj.blocked === 'unknown_injury') {
      meta.push(h('span', { text: 'Keine Behandlung bekannt.' }));
    } else {
      meta.push(h('span', { text: (inj.surgery ? 'Operation · ' : '') + `${inj.seconds || '?'} s · ` + U.arr(inj.items).join(', ') }));
      if (U.arr(inj.tools).length) meta.push(h('span', { text: ' · Werkzeug: ' + U.arr(inj.tools).join(', ') }));
      if (U.arr(inj.missing).length) meta.push(h('span', { class: 'miss', text: ' · fehlt: ' + U.arr(inj.missing).join(', ') }));
      if (inj.clinic) meta.push(h('span', { text: ' · nur in der Praxis' }));
    }
    return h('div', { class: 'inj' },
      h('div', null, h('span', { class: 'name', text: inj.label }), h('span', { class: 'sev s' + inj.severity, text: SEV[inj.severity] || '' }),
        h('span', { class: 'small', text: ' · ' + (BONE[inj.bone] || inj.bone) + ' · seit ' + fmtDate(inj.created) })),
      h('div', { class: 'meta' }, ...meta),
      h('div', { class: 'go' }, btn(inj.surgery ? 'Operieren' : 'Behandeln',
        () => longAction('treat', { target: S.data.target, id: inj.id }), inj.surgery ? 'danger' : '',
        blocked ? { disabled: true, title: BLOCK[blocked] || U.reason(blocked) } : {})));
  }

  async function refreshFrom(promise, okMsg) {
    const r = await U.act(promise, okMsg);
    if (r.ok && r.data && typeof r.data === 'object' && r.data.injuries) { S.data = r.data; renderChart(); }
    return r;
  }

  async function dlgPrescription() {
    const items = U.arr(S.data.rxItems);
    if (!items.length) { U.toast('Keine rezeptpflichtigen Mittel konfiguriert.', 'error'); return; }
    let item = items[0].value;
    let qty = 1;
    const maxOf = () => (items.find((x) => x.value === item) || {}).max || 1;
    const q = U.num(qty, (v) => { qty = v; }, { min: '1', max: String(maxOf()) });
    const s = U.sel(items.map((x) => ({ value: x.value, label: `${x.label} (max. ${x.max})` })), item, (v) => { item = v; q.max = String(maxOf()); });
    const note = U.inp('', () => {}, { maxlength: '120', placeholder: 'Dosierung / Hinweis' });
    const res = await U.modal('Rezept ausstellen', h('div', null, U.field('Mittel', s), U.field('Menge', q), U.field('Hinweis', note)), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Ausstellen', value: true, cls: 'rm-btn', primary: true },
    ]);
    if (!res) return;
    await refreshFrom(U.call('prescribe', S.data.target, item, Math.floor(Number(qty) || 1), note.value), 'Rezept ausgestellt.');
  }

  async function dlgCertificate() {
    let result = 'fit';
    const s = U.sel([{ value: 'fit', label: 'gesund und tauglich' }, { value: 'unfit', label: 'nicht tauglich' }], result, (v) => { result = v; });
    const note = U.inp('', () => {}, { maxlength: '120', placeholder: 'Befund (optional)' });
    const res = await U.modal('Gesundheitsattest', h('div', null, U.field('Ergebnis', s), U.field('Befund', note)), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Ausstellen', value: true, cls: 'rm-btn', primary: true },
    ]);
    if (!res) return;
    await refreshFrom(U.call('certificate', S.data.target, result, note.value), 'Attest ausgestellt.');
  }

  async function dlgBill() {
    let amount = null;
    const b = S.data.bills || {};
    const m = U.moneyInp('', (v) => { amount = v; });
    const t = U.inp('', () => {}, { maxlength: '160', placeholder: 'z. B. Schusswunde versorgt' });
    const res = await U.modal('Rechnung ausstellen', h('div', null,
      U.field(`Betrag ($ ${money(b.min).slice(1)} – ${money(b.max).slice(1)})`, m), U.field('Leistung', t),
      h('p', { class: 'small', text: 'Der Patient wird gefragt, ob er sofort bezahlt. Sonst bleibt die Rechnung am Schalter offen.' })), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Ausstellen', value: true, cls: 'rm-btn', primary: true },
    ]);
    if (!res) return;
    if (!amount || amount < (b.min || 1) || amount > (b.max || 1e9)) { U.toast('Ungültiger Betrag.', 'error'); return; }
    setStatus('Warte auf den Patienten …');
    const r = await U.act(U.callT(45000, 'billIssue', S.data.target, amount, t.value));
    setStatus('');
    if (r.ok) U.toast(r.data && r.data.paid ? 'Rechnung sofort bezahlt.' : 'Rechnung offen (zahlbar am Schalter).', 'success');
  }

  async function dlgQuarantine() {
    let minutes = 15;
    const n = U.num(minutes, (v) => { minutes = v; }, { min: '1', max: String(S.data.maxQuarantine || 60) });
    const t = U.inp('', () => {}, { maxlength: '160', placeholder: 'z. B. Verdacht auf Cholera' });
    const res = await U.modal('Quarantäne verhängen', h('div', null,
      U.field(`Dauer (Minuten, max. ${S.data.maxQuarantine})`, n), U.field('Grund', t),
      h('p', { class: 'small', text: 'Je nach Rang ist eine Gegenzeichnung nötig. Nach der Freigabe erneut ausführen.' })), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Verhängen', value: true, cls: 'rm-btn danger', primary: true },
    ]);
    if (!res) return;
    const r = await U.act(U.call('quarantine', S.data.target, Math.floor(Number(minutes) || 1), t.value), 'Quarantäne verhängt.');
    if (r.ok) close();
  }

  function renderChart() {
    const d = S.data;
    const f = flags();
    shell('Krankenblatt: ' + (d.name || ''), [
      d.dead ? badge('bewusstlos', 'err') : badge('bei Bewusstsein', 'ok'),
      d.inClinic ? badge('in der Praxis', 'ok') : badge('im Feld', 'warn'),
      d.quarantine ? badge('Quarantäne ' + fmtMin(d.quarantine.remaining), 'err') : null,
    ].filter(Boolean), null, 'ESC / Rücktaste = Schließen');

    const hpPct = d.maxHealth ? Math.max(0, Math.min(100, Math.round((Number(d.health) || 0) * 100 / d.maxHealth))) : null;
    const injuries = U.arr(d.injuries);
    const left = h('div', { class: 'panel rm-parchment rm-scroll' },
      h('h2', { text: 'Befund' }),
      hpPct === null ? null : h('div', { class: 'vital' }, h('span', { class: 'small', text: 'Verfassung' }),
        h('div', { class: 'hp' }, h('div', { style: `width:${hpPct}%` })), h('span', { class: 'small', text: hpPct + ' %' })),
      injuries.length ? h('div', null, injuries.map(injuryRow)) : h('div', { class: 'rm-empty', text: 'Keine Verletzungen festgestellt.' }));

    const acts = [];
    if (d.dead && f.revive) acts.push(btn('Wiederbeleben', () => longAction('revive', { target: d.target }), 'danger'));
    if (d.dead && f.autopsy) acts.push(btn('Leichenschau', () => longAction('autopsy', { target: d.target }), 'ghost'));
    if (d.dead && f.deathCertificate) acts.push(btn('Totenschein', () => longAction('deathCertificate', { target: d.target }), 'ghost'));
    if (!d.dead && f.prescribe) acts.push(btn('Rezept', dlgPrescription));
    if (!d.dead && f.certificate) acts.push(btn('Attest', dlgCertificate));
    if (f.bill && !d.dead) acts.push(btn('Rechnung', dlgBill));
    if (f.quarantine && !d.dead && !d.quarantine) acts.push(btn('Quarantäne', dlgQuarantine, 'danger'));

    const rx = U.arr(d.prescriptions).map((p) => {
      const st = RX_STATUS[p.status] || [p.status, ''];
      return h('tr', null, h('td', { text: `${p.qty}× ${p.item}` }), h('td', null, badge(st[0], st[1])),
        h('td', { text: p.valid_until ? fmtDate(p.valid_until) : '–' }));
    });
    const rec = U.arr(d.records).map((r) => h('tr', null, h('td', { text: fmtDate(r.created) }),
      h('td', { text: KIND[r.kind] || r.kind }), h('td', { text: r.summary }), h('td', { class: 'small', text: r.doctor_name })));

    const right = h('div', { class: 'panel side rm-parchment rm-scroll' },
      h('h2', { text: 'Maßnahmen' }),
      acts.length ? h('div', { class: 'actions' }, acts) : h('p', { class: 'small', text: 'Keine weiteren Maßnahmen erlaubt.' }),
      h('h3', { text: 'Rezepte' }), table(['Mittel', 'Status', 'Gültig bis'], rx, 'Keine Rezepte.'),
      h('h3', { text: 'Patientenakte' }), table(['Datum', 'Art', 'Eintrag', 'Arzt'], rec, 'Keine Einträge.'));
    content.replaceChildren(left, right);
  }

  // ---------------------------------------------------------------------------
  // Eigene Verletzungen, Rechnungen, Schalter-Arzt, Bericht
  // ---------------------------------------------------------------------------
  function renderSelf() {
    const list = U.arr(S.data.injuries);
    const rows = list.map((i) => h('tr', null, h('td', { text: i.label }), h('td', { text: SEV[i.severity] || '' }),
      h('td', { text: BONE[i.bone] || i.bone }), h('td', { text: fmtDate(i.created) })));
    content.replaceChildren(h('div', { class: 'panel rm-parchment rm-scroll' },
      h('h2', { text: list.length ? `${list.length} Verletzung(en)` : 'Du bist wohlauf' }),
      table(['Verletzung', 'Schwere', 'Stelle', 'Seit'], rows, 'Keine Verletzungen.'),
      h('p', { class: 'small', text: 'Leichte Blutungen und Verbrennungen kannst du mit Verband oder Salbe selbst versorgen. ' +
        'Alles andere gehört zum Arzt (/arzt) – oder an den Schalter einer Praxis.' })));
  }

  async function reloadBills() {
    const r = await U.call('myBills');
    if (r.ok) { S.data = r.data; renderBills(); }
  }

  function renderBills() {
    const d = S.data;
    const bills = U.arr(d.bills);
    const total = bills.reduce((a, b) => a + Number(b.amount || 0), 0);
    const rows = bills.map((b) => h('tr', null, h('td', { text: '#' + b.id }), h('td', { class: 'rm-money', text: money(b.amount) }),
      h('td', { text: b.reason }), h('td', { text: b.doctor_name }), h('td', { text: fmtDate(b.created) }),
      h('td', null, btn('Bezahlen', async () => {
        const r = await U.act(U.call('billPay', b.id), 'Bezahlt – Quittung erhalten.');
        if (r.ok) reloadBills();
      }, '', d.atDesk ? {} : { disabled: true, title: 'Nur am Schalter' }))));
    content.replaceChildren(h('div', { class: 'panel rm-parchment rm-scroll' },
      h('h2', { text: bills.length ? `Offen: ${money(total)}` : 'Keine offenen Arztrechnungen' }),
      h('p', { class: 'small', text: d.atDesk ? 'Du stehst am Schalter.' : 'Bezahlen ist nur am Schalter einer Praxis möglich.' }),
      table(['Nr.', 'Betrag', 'Leistung', 'Arzt', 'Datum', ''], rows, 'Nichts offen.')));
  }

  function renderNpc() {
    const d = S.data;
    content.replaceChildren(h('div', { class: 'form rm-parchment', style: 'flex:1' },
      h('h2', { text: d.clinic || 'Praxis' }),
      h('p', { text: d.injuries ? `Der Arzt versorgt ${d.injuries} Verletzung(en) und stellt dich wieder her.` : 'Der Arzt stellt dich wieder her.' }),
      h('p', null, h('span', { text: 'Gebühr: ' }), h('span', { class: 'rm-money', text: money(d.fee) })),
      h('p', { class: 'small', text: 'Bezahlung in bar. Die Gebühr geht an die Stadtkasse. Während der Behandlung stillhalten.' }),
      h('div', { class: 'row-end' }, btn('Abbrechen', close, 'ghost'),
        btn('Behandeln lassen', () => longAction('npc', { fee: d.fee }), '', { 'data-submit': '1' }))));
    const b = content.querySelector('[data-submit]');
    if (b) setTimeout(() => b.focus(), 0);
  }

  function renderReport() {
    const d = S.data;
    const kv = [['Verstorben', d.name], ['Zeitpunkt', d.died], ['Todesursache', d.cause], ['Tatwerkzeug', d.weapon], ['Einwirkung', d.killer]];
    content.replaceChildren(h('div', { class: 'report rm-parchment' },
      h('h2', { text: 'Obduktionsbericht' }),
      h('div', { class: 'kv' }, ...kv.flatMap(([k, v]) => [h('span', { text: k }), h('span', { text: v || '–' })])),
      h('p', { class: 'small', text: 'Der unterschriebene Bericht liegt als Dokument in deiner Tasche.' })));
  }

  // ---------------------------------------------------------------------------
  // Praxisbuch
  // ---------------------------------------------------------------------------
  const DESK_TABS = [
    { id: 'deaths', label: 'Todesfälle' },
    { id: 'quarantine', label: 'Quarantäne' },
    { id: 'bills', label: 'Offene Rechnungen', flag: 'bill' },
  ];
  const deskTabs = () => DESK_TABS.filter((t) => !t.flag || flags()[t.flag]);

  async function reloadDesk() {
    const r = await U.call('desk');
    if (!r.ok) { U.toast(U.reason(r.data), 'error'); return; }
    S.data = r.data;
    renderDesk();
  }

  async function deskAct(promise, okMsg) {
    const r = await U.act(promise, okMsg);
    if (r.ok) reloadDesk();
  }

  function renderDesk() {
    const tabs = deskTabs();
    if (!tabs.some((t) => t.id === S.tab)) S.tab = tabs[0].id;
    $('tabs').replaceChildren(...tabs.map((t, i) => h('button', {
      class: 'rm-tab' + (t.id === S.tab ? ' active' : ''), role: 'tab', type: 'button', text: `${i + 1} ${t.label}`,
      onclick: () => { S.tab = t.id; renderDesk(); },
    })));
    const d = S.data;
    const f = flags();
    let body;
    if (S.tab === 'deaths') {
      body = table(['Zeit', 'Name', 'Ursache', 'Status', ''], U.arr(d.deaths).map((x) => h('tr', null,
        h('td', { text: fmtDate(x.created) }), h('td', { text: x.name }), h('td', { text: x.causeLabel }),
        h('td', null, x.certified ? badge('beurkundet', 'ok') : badge('offen', 'warn'), x.examined ? badge('obduziert') : null),
        h('td', null, !x.certified && f.deathCertificate
          ? btn('Totenschein', () => deskAct(U.call('deathCertificate', false, x.id), 'Totenschein ausgestellt.'))
          : null))), 'Keine offenen Todesfälle.');
    } else if (S.tab === 'quarantine') {
      body = table(['Name', 'Praxis', 'Rest', 'Grund', ''], U.arr(d.quarantine).map((x) => h('tr', null,
        h('td', { text: x.name }), h('td', { text: x.clinicLabel }),
        h('td', { text: fmtMin(x.remaining_sec) + (x.online ? '' : ' (abwesend)') }), h('td', { text: x.reason }),
        h('td', null, f.release ? btn('Aufheben', async () => {
          if (await U.confirm('Quarantäne aufheben', `Quarantäne für ${x.name} beenden?`, 'Aufheben')) {
            deskAct(U.call('quarantineRelease', x.cid), 'Quarantäne aufgehoben.');
          }
        }, 'ghost') : null))), 'Niemand in Quarantäne.');
    } else {
      body = table(['Nr.', 'Patient', 'Betrag', 'Leistung', 'Arzt', ''], U.arr(d.bills).map((x) => h('tr', null,
        h('td', { text: '#' + x.id }), h('td', { text: x.name }), h('td', { class: 'rm-money', text: money(x.amount) }),
        h('td', { text: x.reason }), h('td', { text: x.doctor_name }),
        h('td', null, btn('Stornieren', async () => {
          if (await U.confirm('Rechnung stornieren', `Rechnung #${x.id} über ${money(x.amount)} stornieren?`, 'Stornieren', true)) {
            deskAct(U.call('billCancel', x.id), 'Storniert.');
          }
        }, 'ghost')))), 'Keine offenen Rechnungen.');
    }
    content.replaceChildren(h('div', { class: 'panel rm-parchment rm-scroll' }, body));
  }

  // ---------------------------------------------------------------------------
  // Auswahlmenue
  // ---------------------------------------------------------------------------
  function renderMenu() {
    const items = U.arr(S.data.items);
    content.replaceChildren(h('div', { class: 'menu rm-parchment', style: 'flex:1' }, items.map((label, i) => h('button', {
      class: 'rm-btn', type: 'button', onclick: () => pick(i),
    }, h('span', { class: 'key', text: String(i + 1) }), label))));
    const first = content.querySelector('button');
    if (first) setTimeout(() => first.focus(), 0);
  }
  function pick(i) {
    hide();
    U.post('doctor:menu', { index: i + 1 });
  }

  // ---------------------------------------------------------------------------
  // Oeffnen
  // ---------------------------------------------------------------------------
  function open(view, data) {
    S.view = view;
    S.data = data || {};
    if (view === 'chart') {
      renderChart();
    } else if (view === 'self') {
      shell('Deine Verletzungen', [], 'medium');
      renderSelf();
    } else if (view === 'bills') {
      shell('Arztrechnungen', [], 'medium');
      renderBills();
    } else if (view === 'npc') {
      shell('Behandlung am Schalter', [], 'compact', 'ESC = Abbrechen · Enter = Behandeln lassen');
      renderNpc();
    } else if (view === 'report') {
      shell('Gerichtsmedizin', [badge(S.data.name || '')], 'compact');
      renderReport();
    } else if (view === 'desk') {
      shell('Praxisbuch', [badge(S.data.job || '')], null, 'ESC / Rücktaste = Schließen · 1-3 = Reiter');
      renderDesk();
    } else if (view === 'menu') {
      shell(S.data.title || 'Auswahl', [], 'compact', 'ESC = Schließen · 1-9 = Auswahl');
      renderMenu();
    } else {
      S.view = null;
    }
  }

  // ---------------------------------------------------------------------------
  // Fortschritt + Quarantaene (ohne Fokus)
  // ---------------------------------------------------------------------------
  let pgTimer = null;
  function progressShow(d) {
    const total = Math.max(1, Number(d.seconds) || 1) * 1000;
    const start = Date.now();
    $('pg-label').textContent = d.label || 'Behandlung';
    $('pg-hint').textContent = d.patient ? 'Stillhalten … [X] Abbrechen' : '[X] Abbrechen';
    const fill = $('pg-fill');
    clearInterval(pgTimer);
    const tick = () => { fill.style.width = Math.min(100, ((Date.now() - start) * 100) / total) + '%'; };
    tick();
    pgTimer = setInterval(tick, 100);
    $('progress').classList.remove('rm-hidden');
  }
  function progressHide() {
    clearInterval(pgTimer);
    pgTimer = null;
    $('progress').classList.add('rm-hidden');
  }

  let qTimer = null;
  let qLeft = 0;
  function qShow(d) {
    qLeft = Math.max(0, Number(d.seconds) || 0);
    $('qh-reason').textContent = [d.clinic, d.reason].filter(Boolean).join(' – ');
    const tick = () => {
      $('qh-time').textContent = `${Math.floor(qLeft / 60)}:${String(qLeft % 60).padStart(2, '0')}`;
      if (qLeft > 0) qLeft -= 1;
    };
    clearInterval(qTimer);
    tick();
    qTimer = setInterval(tick, 1000);
    $('qhud').classList.remove('rm-hidden');
  }
  function qHide() {
    clearInterval(qTimer);
    qTimer = null;
    $('qhud').classList.add('rm-hidden');
  }

  // ---------------------------------------------------------------------------
  // Tastatur & Nachrichten
  // ---------------------------------------------------------------------------
  U.installKeys({
    isOpen: () => S.view !== null,
    close,
    onKey: (e, typing) => {
      if (S.view === 'desk' && !typing && /^[1-3]$/.test(e.key)) {
        const t = deskTabs()[Number(e.key) - 1];
        if (t) { e.preventDefault(); S.tab = t.id; renderDesk(); }
      } else if (S.view === 'menu' && /^[1-9]$/.test(e.key)) {
        const i = Number(e.key) - 1;
        if (i < U.arr(S.data.items).length) { e.preventDefault(); pick(i); }
      } else if (S.view === 'menu' && (e.key === 'ArrowDown' || e.key === 'ArrowUp')) {
        const list = Array.from(content.querySelectorAll('button'));
        const idx = list.indexOf(document.activeElement);
        const next = list[(idx + (e.key === 'ArrowDown' ? 1 : list.length - 1)) % list.length];
        if (next) { e.preventDefault(); next.focus(); }
      } else if (S.view === 'npc' && e.key === 'Enter' && !(document.activeElement && document.activeElement.tagName === 'BUTTON')) {
        const b = content.querySelector('[data-submit]');
        if (b) { e.preventDefault(); b.click(); }
      }
    },
  });

  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
    quarantine: (m) => qShow(m.data || {}),
    quarantineEnd: () => qHide(),
  });
})();
