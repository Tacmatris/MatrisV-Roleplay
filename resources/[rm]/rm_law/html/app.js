/*
  rm_law :: app.js
  Dienstbuch (Fahndungen, Haftbefehle, Kopfgelder, Bussgelder, Haft, Personenakten, Ausruestung),
  Dokumentenpruefung, Dialoge (Bussgeld, Haft), eigene Bussgelder, Auswahlmenue, Haft-Anzeige.
  Alle Daten per textContent; jede Aktion prueft der Server erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, fmtMin, $ } = U;

  U.addReasons({
    not_ready: 'Das Sheriff-System startet noch.', self: 'Nicht bei dir selbst.', target_not_loaded: 'Die Person ist nicht bereit.',
    consent_denied: 'Zustimmung verweigert.', consent_pending: 'Die Person wird gerade schon gefragt.',
    inspection_required: 'Zuerst die Papiere prüfen.', document_not_found: 'Dokument nicht mehr vorhanden.',
    unknown_person: 'Person unbekannt.', query_too_short: 'Mindestens 2 Zeichen.', too_many_open_fines: 'Zu viele offene Bußgelder.',
    fine_closed: 'Bußgeld ist bereits erledigt.', not_at_desk: 'Bezahlen nur am Schalter einer Dienststelle.',
    wrong_job: 'Gehört zu einer anderen Dienststelle.', not_jailed: 'Nicht in Haft.', invalid_args: 'Angaben unvollständig.',
    invalid_minutes: 'Ungültige Haftdauer.', target_not_restrained: 'Die Person muss gefesselt sein.', not_at_station: 'Nur in der Dienststelle.',
    already_jailed: 'Die Person sitzt bereits.', insufficient_job_funds: 'Die Dienstkasse reicht nicht.', no_job: 'Kein Dienstverhältnis.',
    jobs_unavailable: 'Job-System nicht verfügbar.', not_enough_money: 'Nicht genug Bargeld.',
  });

  const STATUS = {
    valid: ['GÜLTIG', 'ok'], expired: ['ABGELAUFEN', 'warn'], forged: ['GEFÄLSCHT', ''], no_seal: ['UNBEGLAUBIGT', 'warn'],
    revoked: ['WIDERRUFEN', ''], redeemed: ['EINGELÖST', 'warn'], unavailable: ['UNGEPRÜFT', 'warn'],
  };
  const FINE_STATUS = { open: ['offen', 'warn'], overdue: ['überfällig', 'err'], paid: ['bezahlt', 'ok'], cancelled: ['erlassen', ''] };
  const WTYPE = { arrest: 'Haftbefehl', search: 'Durchsuchungsbeschluss' };
  const KIND = {
    note: 'Notiz', search: 'Durchsuchung', fine: 'Bußgeld', fine_paid: 'Bußgeld bezahlt', fine_cancelled: 'Bußgeld erlassen',
    fine_overdue: 'Bußgeld überfällig', wanted: 'Fahndung', wanted_cleared: 'Fahndung aufgehoben', warrant: 'Haftbefehl',
    warrant_revoked: 'Haftbefehl aufgehoben', bounty: 'Kopfgeld', bounty_cancelled: 'Kopfgeld zurückgezogen', bounty_claimed: 'Abgeliefert',
    jail: 'Haft', release: 'Entlassung', escape: 'Fluchtversuch', combat_log: 'In Fesseln ausgeloggt', forgery: 'Fälschung', confiscation: 'Einziehung', immunity: 'Immunität',
  };

  const S = { view: null, data: null, tab: 'wanted', file: null, results: [], query: '', menuIdx: 0 };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');

  const setStatus = (msg) => { $('status-line').textContent = msg || ''; };
  const caps = () => (S.data && S.data.caps) || {};
  const table = (heads, rows, empty) => rows.length === 0
    ? h('div', { class: 'rm-empty', text: empty || 'Keine Einträge.' })
    : h('table', { class: 'rm-table' }, h('thead', null, h('tr', null, heads.map((x) => h('th', { text: x })))), h('tbody', null, rows));
  const lvl = (n) => h('span', { class: 'lvl', text: '★'.repeat(Math.max(0, Math.min(5, Number(n) || 0))) });
  const stBadge = (map, s) => { const m = map[s] || [s, '']; return badge(m[0], m[1]); };

  // ---------------------------------------------------------------------------
  // Grundgeruest
  // ---------------------------------------------------------------------------
  function shell(title, sub, size, hint) {
    frame.className = 'frame rm-leather' + (size ? ' ' + size : '');
    $('law-title').textContent = title;
    const s = $('law-sub');
    s.replaceChildren(...(sub || []).filter(Boolean));
    $('tabs').replaceChildren();
    $('hint').textContent = hint || 'ESC / Rücktaste = Schließen';
    setStatus('');
    content.replaceChildren();
    app.classList.remove('rm-hidden');
  }

  function hide() {
    S.view = null;
    S.data = null;
    S.file = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() { if (!S.view) return; hide(); U.releaseFocus(); }
  $('btn-close').addEventListener('click', close);

  // ---------------------------------------------------------------------------
  // Dienstbuch
  // ---------------------------------------------------------------------------
  const TABS = [
    { id: 'wanted', label: 'Fahndungen', hunter: true },
    { id: 'bounties', label: 'Kopfgelder', hunter: true },
    { id: 'warrants', label: 'Haftbefehle' },
    { id: 'fines', label: 'Bußgelder' },
    { id: 'jail', label: 'Haft' },
    { id: 'people', label: 'Personen' },
    { id: 'equipment', label: 'Ausrüstung', cap: 'armory' },
  ];
  const visibleTabs = () => TABS.filter((t) => (S.data.officer || t.hunter) && (!t.cap || caps()[t.cap]));

  async function reloadDashboard() {
    const r = await U.call('dashboard');
    if (!r.ok) { U.toast(U.reason(r.data), 'error'); return; }
    S.data = r.data;
    renderRecords();
  }

  function renderRecords() {
    const tabs = visibleTabs();
    if (!tabs.some((t) => t.id === S.tab)) S.tab = tabs[0].id;
    const nav = $('tabs');
    nav.replaceChildren(...tabs.map((t, i) => h('button', {
      class: 'rm-tab' + (t.id === S.tab ? ' active' : ''), role: 'tab', type: 'button', text: `${i + 1} ${t.label}`,
      'aria-selected': t.id === S.tab ? 'true' : 'false', onclick: () => { S.tab = t.id; renderRecords(); },
    })));
    const panel = h('div', { class: 'panel rm-parchment rm-scroll' });
    const fn = { wanted: tabWanted, bounties: tabBounties, warrants: tabWarrants, fines: tabFines, jail: tabJail, people: tabPeople, equipment: tabEquipment }[S.tab];
    content.replaceChildren(S.tab === 'people' ? tabPeople() : (panel.append(...[].concat(fn())), panel));
  }

  async function doAct(promise, okMsg, after) {
    const r = await U.act(promise, okMsg);
    if (r.ok && after) await after(r);
    return r;
  }

  function tabWanted() {
    const rows = U.arr(S.data.wanted).map((w) => h('tr', null,
      h('td', null, personLink(w.cid, w.name)), h('td', null, lvl(w.level)), h('td', { text: w.reason }), h('td', { text: fmtDate(w.created) }),
      h('td', null, caps().wanted ? btn('Aufheben', async () => {
        if (await U.confirm('Fahndung aufheben', `Fahndung gegen ${w.name} aufheben?`, 'Aufheben')) {
          doAct(U.call('wantedClear', w.id), 'Fahndung aufgehoben.', reloadDashboard);
        }
      }, 'ghost') : null)));
    return [h('h2', { text: 'Aktive Fahndungen' }), table(['Name', 'Stufe', 'Grund', 'Seit', ''], rows, 'Niemand wird gesucht.'),
      h('p', { class: 'small', text: 'Neue Fahndungen, Haftbefehle und Kopfgelder legst du in der Personenakte an.' })];
  }

  function tabBounties() {
    const rows = U.arr(S.data.bounties).map((b) => h('tr', null,
      h('td', null, S.data.officer ? personLink(b.cid, b.name) : b.name), h('td', { class: 'rm-money', text: money(b.amount) }),
      h('td', { text: b.reason }), h('td', { text: fmtDate(b.created) }),
      h('td', null, caps().bounty ? btn('Zurückziehen', async () => {
        if (await U.confirm('Kopfgeld zurückziehen', `Kopfgeld auf ${b.name} (${money(b.amount)}) zurückziehen? Der Betrag geht an die Dienstkasse zurück.`, 'Zurückziehen')) {
          doAct(U.call('bountyCancel', b.id), 'Kopfgeld zurückgezogen.', reloadDashboard);
        }
      }, 'ghost') : null)));
    return [h('h2', { text: 'Ausgesetzte Kopfgelder' }), table(['Gesucht', 'Belohnung', 'Grund', 'Seit', ''], rows, 'Keine Kopfgelder ausgesetzt.'),
      h('p', { class: 'small', text: 'Ablieferung nur lebend und gefesselt am Gefangenen-Eingang einer Dienststelle.' })];
  }

  function tabWarrants() {
    const rows = U.arr(S.data.warrants).map((w) => h('tr', null,
      h('td', null, personLink(w.cid, w.name)), h('td', { text: WTYPE[w.wtype] || w.wtype }), h('td', { text: w.reason }),
      h('td', { text: fmtDate(w.expires) }), h('td', { class: 'small', text: w.serial || '–' }),
      h('td', null, caps().warrant ? btn('Aufheben', async () => {
        if (await U.confirm('Haftbefehl aufheben', `${WTYPE[w.wtype]} gegen ${w.name} aufheben?`, 'Aufheben', true)) {
          doAct(U.call('warrantRevoke', w.id), 'Aufgehoben.', reloadDashboard);
        }
      }, 'ghost') : null)));
    return [h('h2', { text: 'Gültige Haftbefehle & Beschlüsse' }), table(['Name', 'Art', 'Grund', 'Gültig bis', 'Nr.', ''], rows, 'Keine gültigen Haftbefehle.')];
  }

  function tabFines() {
    const rows = U.arr(S.data.fines).map((f) => h('tr', null,
      h('td', null, personLink(f.cid, f.name)), h('td', { class: 'rm-money', text: money(f.amount) }), h('td', { text: f.reason }),
      h('td', null, stBadge(FINE_STATUS, f.status)), h('td', { text: fmtDate(f.due_at) }), h('td', { text: f.officer_name }),
      h('td', null, caps().fine ? btn('Erlassen', async () => {
        if (await U.confirm('Bußgeld erlassen', `Bußgeld #${f.id} über ${money(f.amount)} erlassen?`, 'Erlassen', true)) {
          doAct(U.call('fineCancel', f.id), 'Bußgeld erlassen.', reloadDashboard);
        }
      }, 'ghost') : null)));
    return [h('h2', { text: 'Offene Bußgelder' }), table(['Name', 'Betrag', 'Grund', 'Status', 'Fällig', 'Beamter', ''], rows, 'Keine offenen Bußgelder.')];
  }

  function tabJail() {
    const rows = U.arr(S.data.jail).map((j) => h('tr', null,
      h('td', null, personLink(j.cid, j.name)), h('td', { text: j.stationLabel }), h('td', { text: fmtMin(j.remaining_sec) }),
      h('td', { text: j.reason }), h('td', null, j.online ? badge('anwesend', 'ok') : badge('abwesend')),
      h('td', null, caps().jail ? btn('Entlassen', async () => {
        if (await U.confirm('Vorzeitig entlassen', `${j.name} jetzt entlassen?`, 'Entlassen', true)) {
          doAct(U.call('jailRelease', j.cid), 'Entlassen.', reloadDashboard);
        }
      }, 'ghost') : null)));
    return [h('h2', { text: 'Insassen' }), table(['Name', 'Dienststelle', 'Restzeit', 'Grund', '', ''], rows, 'Die Zellen sind leer.'),
      h('p', { class: 'small', text: 'Die Restzeit läuft nur, solange der Häftling anwesend ist.' })];
  }

  function tabEquipment() {
    const rows = U.arr(S.data.equipment).map((e) => h('tr', null,
      h('td', { text: e.label }), h('td', { class: 'small', text: e.serial }), h('td', { text: fmtDate(e.issued) }),
      h('td', null, btn('Verloren melden', async () => {
        if (await U.confirm('Verlust melden', `${e.label} (${e.serial}) als verloren melden? Der Vorgang wird der Leitung gemeldet.`, 'Melden', true)) {
          doAct(U.call('equipmentLost', e.id), 'Verlust gemeldet.', reloadDashboard);
        }
      }, 'ghost'))));
    return [h('h2', { text: 'Meine Dienstausrüstung' }), table(['Gegenstand', 'Seriennummer', 'Ausgegeben', ''], rows, 'Keine Dienstausrüstung ausgegeben.'),
      h('p', { class: 'small', text: 'Ausgabe und Rückgabe an der Waffenkammer einer Dienststelle.' })];
  }

  // ---- Personen -------------------------------------------------------------
  function personLink(cid, name) {
    if (!S.data || !S.data.officer) return document.createTextNode(name || cid);
    return h('a', { href: '#', text: name || cid, onclick: (e) => { e.preventDefault(); S.tab = 'people'; openFile(cid); } });
  }

  async function search() {
    const r = await U.call('personSearch', S.query);
    if (!r.ok) { U.toast(U.reason(r.data), 'error'); return; }
    S.results = U.arr(r.data);
    renderRecords();
  }

  async function openFile(cid) {
    const r = await U.call('personFile', cid);
    if (!r.ok) { U.toast(U.reason(r.data), 'error'); return; }
    S.file = r.data;
    renderRecords();
  }

  function tabPeople() {
    const q = U.inp(S.query, (v) => { S.query = v; }, { placeholder: 'Name oder Kennung …', id: 'q', maxlength: '48' });
    q.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); search(); } });
    const results = h('div', { class: 'results rm-scroll' }, S.results.length === 0
      ? h('div', { class: 'rm-empty', text: 'Suche nach einem Namen.' })
      : S.results.map((p) => h('div', {
        class: 'person' + (S.file && S.file.person.cid === p.cid ? ' sel' : ''), tabindex: '0',
        onclick: () => openFile(p.cid), onkeydown: (e) => { if (e.key === 'Enter') openFile(p.cid); },
      }, h('div', { text: p.name }), h('div', { class: 'rm-row small' },
        p.online ? badge('anwesend', 'ok') : null, p.wanted > 0 ? badge('gesucht ' + p.wanted, 'err') : null,
        p.warrant ? badge('Haftbefehl', 'err') : null, h('span', { text: 'zuletzt ' + fmtDate(p.seen) })))));
    return h('div', { class: 'people' },
      h('div', { class: 'list rm-parchment', style: 'padding:10px' }, h('div', { class: 'toolbar' }, q, btn('Suchen', search)), results),
      h('div', { class: 'file panel rm-parchment rm-scroll' }, S.file ? renderFile() : h('div', { class: 'rm-empty', text: 'Keine Akte geöffnet.' })));
  }

  function renderFile() {
    const f = S.file;
    const p = f.person;
    const c = f.caps || {};
    const refresh = () => openFile(p.cid);
    const kids = [
      h('div', { class: 'filehead' }, h('h2', { text: p.name }), h('span', { class: 'small', text: p.cid }),
        p.online ? badge('anwesend', 'ok') : badge('abwesend'), p.wanted > 0 ? badge('Fahndung Stufe ' + p.wanted, 'err') : null,
        f.jail ? badge('in Haft (' + fmtMin(f.jail.remaining_sec) + ')', 'warn') : null),
      h('div', { class: 'actions' },
        btn('Notiz', () => noteDialog(p, refresh), 'ghost'),
        c.wanted ? btn('Fahndung', () => wantedDialog(p, refresh)) : null,
        c.warrant ? btn('Haftbefehl / Beschluss', () => warrantDialog(p, refresh)) : null,
        c.bounty ? btn('Kopfgeld', () => bountyDialog(p, refresh)) : null),
    ];
    kids.push(h('h3', { text: 'Fahndungen' }), table(['Stufe', 'Grund', 'Seit'], U.arr(f.wanted).map((w) => h('tr', null,
      h('td', null, lvl(w.level)), h('td', { text: w.reason }), h('td', { text: fmtDate(w.created) }))), 'Keine.'));
    kids.push(h('h3', { text: 'Haftbefehle' }), table(['Art', 'Grund', 'Status', 'Gültig bis'], U.arr(f.warrants).map((w) => h('tr', null,
      h('td', { text: WTYPE[w.wtype] || w.wtype }), h('td', { text: w.reason }), h('td', { text: w.status }), h('td', { text: fmtDate(w.expires) }))), 'Keine.'));
    kids.push(h('h3', { text: 'Bußgelder' }), table(['Betrag', 'Grund', 'Status', 'Beamter', 'Datum'], U.arr(f.fines).map((x) => h('tr', null,
      h('td', { class: 'rm-money', text: money(x.amount) }), h('td', { text: x.reason }), h('td', null, stBadge(FINE_STATUS, x.status)),
      h('td', { text: x.officer_name }), h('td', { text: fmtDate(x.created) }))), 'Keine.'));
    kids.push(h('h3', { text: 'Kopfgelder' }), table(['Betrag', 'Grund', 'Status', 'Datum'], U.arr(f.bounties).map((b) => h('tr', null,
      h('td', { class: 'rm-money', text: money(b.amount) }), h('td', { text: b.reason }), h('td', { text: b.status }), h('td', { text: fmtDate(b.created) }))), 'Keine.'));
    kids.push(h('h3', { text: 'Urkunden-Register' }), table(['Art', 'Nr.', 'Status', 'Ausgestellt', 'Gültig bis'], U.arr(f.documents).map((d) => h('tr', null,
      h('td', { text: d.doc_type }), h('td', { class: 'small', text: d.serial }), h('td', { text: d.statusLabel || d.status }),
      h('td', { text: fmtDate(d.issued_at) }), h('td', { text: d.valid_until ? fmtDate(d.valid_until) : 'unbefristet' }))), 'Keine registrierten Urkunden.'));
    kids.push(h('h3', { text: 'Akteneinträge' }), table(['Datum', 'Art', 'Eintrag', 'Beamter'], U.arr(f.records).map((r) => h('tr', null,
      h('td', { text: fmtDate(r.created) }), h('td', { text: KIND[r.kind] || r.kind }), h('td', { text: r.summary }), h('td', { text: r.officer_name }))), 'Keine Einträge.'));
    return kids;
  }

  // ---- Dialoge (Akte) --------------------------------------------------------
  function formDialog(title, fields, okLabel) {
    const body = h('div', { class: 'form', style: 'padding:0' }, fields.map((f) => U.field(f.label, f.el)));
    return U.modal(title, body, [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: okLabel || 'Eintragen', value: true, cls: 'rm-btn', primary: true },
    ]);
  }

  async function noteDialog(p, after) {
    const t = U.inp('', () => {}, { maxlength: '255' });
    if (await formDialog('Notiz zu ' + p.name, [{ label: 'Eintrag', el: t }])) {
      doAct(U.call('addNote', p.cid, t.value), 'Notiz eingetragen.', after);
    }
  }

  async function wantedDialog(p, after) {
    let level = 1;
    const max = S.data.maxWanted || 5;
    const opts = Array.from({ length: max }, (_, i) => ({ value: i + 1, label: `Stufe ${i + 1}` }));
    const s = U.sel(opts, 1, (v) => { level = Number(v); });
    const t = U.inp('', () => {}, { maxlength: '200' });
    if (await formDialog('Fahndung: ' + p.name, [{ label: 'Stufe', el: s }, { label: 'Grund', el: t }], 'Ausschreiben')) {
      doAct(U.call('wantedSet', { cid: p.cid, level, reason: t.value }), 'Fahndung ausgeschrieben.', async () => { await after(); });
    }
  }

  async function warrantDialog(p, after) {
    let wtype = 'arrest';
    const s = U.sel([{ value: 'arrest', label: 'Haftbefehl' }, { value: 'search', label: 'Durchsuchungsbeschluss' }], 'arrest', (v) => { wtype = v; });
    const t = U.inp('', () => {}, { maxlength: '200' });
    if (await formDialog('Beschluss: ' + p.name, [{ label: 'Art', el: s }, { label: 'Begründung', el: t }], 'Beantragen')) {
      const r = await U.call('warrantRequest', { cid: p.cid, wtype, reason: t.value });
      if (r.ok) { U.toast('Ausgestellt – das Dokument liegt in deinen Taschen.', 'success'); after(); }
      else U.toast(U.reason(r.data), r.data === 'signoff_requested' ? 'success' : 'error');
    }
  }

  async function bountyDialog(p, after) {
    let amount = S.data.minBounty || 1000;
    const m = U.moneyInp(amount, (v) => { amount = v; });
    const t = U.inp('', () => {}, { maxlength: '200' });
    if (await formDialog('Kopfgeld: ' + p.name, [{ label: 'Belohnung ($, aus der Dienstkasse)', el: m }, { label: 'Grund', el: t }], 'Aussetzen')) {
      doAct(U.call('bountyPost', { cid: p.cid, amount, reason: t.value }), 'Kopfgeld ausgesetzt – Steckbrief erhalten.', after);
    }
  }

  // ---------------------------------------------------------------------------
  // Dokumentenpruefung
  // ---------------------------------------------------------------------------
  function renderDocuments() {
    const d = S.data;
    const docs = U.arr(d.docs);
    const grid = h('div', { class: 'docs rm-scroll' }, docs.length === 0 ? h('div', { class: 'rm-empty', text: 'Keine Papiere dabei.' }) : docs.map((doc) => {
      const st = STATUS[doc.status] || [doc.statusLabel || doc.status, 'warn'];
      const kv = h('div', { class: 'kv' });
      const add = (k, v) => { if (v !== undefined && v !== null && v !== '') kv.append(h('span', { text: k }), h('span', { text: String(v) })); };
      add('Inhaber', doc.holder ? doc.holder + (doc.holderMatches ? ' ✓' : ' (fremd!)') : null);
      add('Aussteller', doc.issuer);
      add('Ausgestellt', doc.issuedAt ? fmtDate(doc.issuedAt) : null);
      add('Gültig bis', doc.validUntil ? fmtDate(doc.validUntil) : (doc.serial ? 'unbefristet' : null));
      add('Nummer', doc.serial);
      for (const [k, v] of Object.entries(U.obj(doc.data))) add(k, v);
      return h('div', { class: 'doc rm-parchment' },
        h('div', { class: 'stampbox' }, h('span', { class: 'rm-stamp ' + st[1], text: st[0] })),
        h('div', { class: 'dname', text: doc.label }), kv,
        d.canConfiscate ? h('div', { class: 'foot' }, btn('Einziehen', async () => {
          if (await U.confirm('Dokument einziehen', `"${doc.label}" einziehen? Gültige Urkunden werden dabei widerrufen.`, 'Einziehen', true)) {
            const r = await U.act(U.call('confiscateDocument', d.target, doc.slot, doc.item), 'Eingezogen.');
            if (r.ok) { d.docs = r.data; renderDocuments(); }
          }
        }, 'danger')) : null);
    }));
    content.replaceChildren(grid);
  }

  // ---------------------------------------------------------------------------
  // Dialog-Ansichten: Bussgeld, Haft, eigene Bussgelder, Menue
  // ---------------------------------------------------------------------------
  function renderFine() {
    let amount = null;
    const m = U.moneyInp('', (v) => { amount = v; }, { id: 'f-amount' });
    const t = U.inp('', () => {}, { maxlength: '200', placeholder: 'z. B. Ruhestörung im Saloon' });
    const submit = async () => {
      if (!amount || amount < 100) { U.toast('Betrag ab $1,00.', 'error'); return; }
      const r = await U.act(U.callT(30000, 'fineIssue', { target: S.data.target, amount, reason: t.value }), 'Bußgeld ausgestellt.');
      if (r.ok) close();
    };
    content.replaceChildren(h('div', { class: 'form rm-parchment', style: 'flex:1' },
      U.field('Betrag ($)', m), U.field('Grund', t),
      h('div', { class: 'row-end' }, btn('Abbrechen', close, 'ghost'), btn('Ausstellen', submit, '', { 'data-submit': '1' }))));
    setTimeout(() => m.focus(), 0);
  }

  function renderSentence() {
    let minutes = 10;
    const n = U.num(minutes, (v) => { minutes = v; }, { min: '1', max: String(S.data.max || 240), id: 's-min' });
    const t = U.inp('', () => {}, { maxlength: '200', placeholder: 'Urteil / Grund' });
    const submit = async () => {
      if (!minutes || minutes < 1) { U.toast('Ungültige Dauer.', 'error'); return; }
      const r = await U.act(U.callT(30000, 'jail', S.data.target, Math.floor(minutes), t.value), 'Eingesperrt.');
      if (r.ok) close();
    };
    content.replaceChildren(h('div', { class: 'form rm-parchment', style: 'flex:1' },
      U.field(`Haftdauer (Minuten, max. ${S.data.max})`, n), U.field('Grund', t),
      h('p', { class: 'small', text: 'Die Person muss gefesselt sein, du musst dich in der Dienststelle befinden.' }),
      h('div', { class: 'row-end' }, btn('Abbrechen', close, 'ghost'), btn('Einsperren', submit, 'danger', { 'data-submit': '1' }))));
    setTimeout(() => n.focus(), 0);
  }

  async function reloadMyFines() {
    const r = await U.call('myFines');
    if (r.ok) { S.data = r.data; renderMyFines(); }
  }

  function renderMyFines() {
    const d = S.data;
    const open = U.arr(d.fines).filter((f) => f.status === 'open' || f.status === 'overdue');
    const total = open.reduce((a, f) => a + Number(f.amount || 0), 0);
    const rows = U.arr(d.fines).map((f) => h('tr', null,
      h('td', { text: '#' + f.id }), h('td', { class: 'rm-money', text: money(f.amount) }), h('td', { text: f.reason }),
      h('td', null, stBadge(FINE_STATUS, f.status)), h('td', { text: fmtDate(f.due_at) }),
      h('td', null, (f.status === 'open' || f.status === 'overdue')
        ? btn('Bezahlen', () => doAct(U.call('finePay', f.id), 'Bezahlt – Quittung erhalten.', reloadMyFines), '', d.atDesk ? {} : { disabled: true, title: 'Nur am Schalter' })
        : null)));
    content.replaceChildren(h('div', { class: 'panel rm-parchment rm-scroll' },
      h('h2', { text: open.length ? `Offen: ${money(total)}` : 'Keine offenen Bußgelder' }),
      h('p', { class: 'small', text: d.atDesk ? `Schalter: ${d.station}` : 'Bezahlen ist nur am Schalter einer Dienststelle möglich.' }),
      table(['Nr.', 'Betrag', 'Grund', 'Status', 'Fällig', ''], rows, 'Keine Bußgelder in den letzten 30 Tagen.')));
  }

  function renderMenu() {
    const items = U.arr(S.data.items);
    content.replaceChildren(h('div', { class: 'menu rm-parchment', style: 'flex:1' }, items.map((label, i) => h('button', {
      class: 'rm-btn', type: 'button', 'data-idx': String(i), onclick: () => pick(i),
    }, h('span', { class: 'key', text: String(i + 1) }), label))));
    const first = content.querySelector('button');
    if (first) setTimeout(() => first.focus(), 0);
  }
  function pick(i) {
    hide();
    U.post('law:menu', { index: i + 1 });
  }

  // ---------------------------------------------------------------------------
  // Oeffnen
  // ---------------------------------------------------------------------------
  function open(view, data) {
    S.view = view;
    S.data = data || {};
    if (view === 'records') {
      S.file = null;
      shell('Dienstbuch', [badge(S.data.me || ''), S.data.officer ? badge('Gesetzeshüter', 'ok') : badge('Kopfgeldjäger', 'warn')], null,
        'ESC / Rücktaste = Schließen · 1-7 = Reiter · Enter = Suchen');
      renderRecords();
    } else if (view === 'documents') {
      shell('Papiere: ' + (S.data.name || ''), [badge(U.arr(S.data.docs).length + ' Dokument(e)')], 'medium');
      renderDocuments();
    } else if (view === 'fine') {
      shell('Bußgeld', [badge(S.data.name || '')], 'compact', 'ESC = Abbrechen · Enter = Ausstellen');
      renderFine();
    } else if (view === 'sentence') {
      shell('Einsperren', [badge(S.data.name || '')], 'compact', 'ESC = Abbrechen · Enter = Einsperren');
      renderSentence();
    } else if (view === 'myfines') {
      shell('Meine Bußgelder', [], 'medium');
      renderMyFines();
    } else if (view === 'menu') {
      shell(S.data.title || 'Auswahl', [], 'compact', 'ESC = Schließen · 1-9 = Auswahl');
      renderMenu();
    } else {
      S.view = null;
    }
  }

  // ---------------------------------------------------------------------------
  // Haft-Anzeige
  // ---------------------------------------------------------------------------
  let jailTimer = null;
  let jailLeft = 0;
  function jailShow(d) {
    jailLeft = Math.max(0, Number(d.seconds) || 0);
    $('jh-reason').textContent = [d.station, d.reason].filter(Boolean).join(' – ');
    const tick = () => {
      const m = Math.floor(jailLeft / 60);
      const s = jailLeft % 60;
      $('jh-time').textContent = `${m}:${String(s).padStart(2, '0')}`;
      if (jailLeft > 0) jailLeft -= 1;
    };
    clearInterval(jailTimer);
    tick();
    jailTimer = setInterval(tick, 1000);
    $('jailhud').classList.remove('rm-hidden');
  }
  function jailHide() {
    clearInterval(jailTimer);
    jailTimer = null;
    $('jailhud').classList.add('rm-hidden');
  }

  // ---------------------------------------------------------------------------
  // Tastatur & Nachrichten
  // ---------------------------------------------------------------------------
  U.installKeys({
    isOpen: () => S.view !== null,
    close,
    onKey: (e, typing) => {
      if (S.view === 'records' && !typing && /^[1-7]$/.test(e.key)) {
        const t = visibleTabs()[Number(e.key) - 1];
        if (t) { e.preventDefault(); S.tab = t.id; renderRecords(); }
      } else if (S.view === 'menu' && /^[1-9]$/.test(e.key)) {
        const i = Number(e.key) - 1;
        if (i < U.arr(S.data.items).length) { e.preventDefault(); pick(i); }
      } else if (S.view === 'menu' && (e.key === 'ArrowDown' || e.key === 'ArrowUp')) {
        const list = Array.from(content.querySelectorAll('button'));
        const idx = list.indexOf(document.activeElement);
        const next = list[(idx + (e.key === 'ArrowDown' ? 1 : list.length - 1)) % list.length];
        if (next) { e.preventDefault(); next.focus(); }
      } else if ((S.view === 'fine' || S.view === 'sentence') && e.key === 'Enter' && typing) {
        const b = content.querySelector('[data-submit]');
        if (b) { e.preventDefault(); b.click(); }
      }
    },
  });

  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    jail: (m) => jailShow(m.data || {}),
    jailEnd: () => jailHide(),
  });
})();
