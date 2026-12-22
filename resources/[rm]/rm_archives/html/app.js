/*
  rm_archives :: app.js
  Ansichten: 'archive' (Register, Lesesaal, Hinterlegung, Prüfung, Druck, Abschrift, Laden), 'journal' (Tagebuch), 'book' (Memoiren).
  Alle Texte per textContent; der Server prüft Slots, Rechte und Nähe.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    invalid_archive: 'Unbekanntes Archiv.', not_at_archive: 'Ihr steht nicht am Archivschalter.', no_capability: 'Dazu fehlt Euch das Recht (oder Ihr seid nicht im Dienst).',
    no_journal: 'Kein Tagebuch in diesem Platz.', not_author: 'Nur der Verfasser darf schreiben.', journal_sealed: 'Das Tagebuch ist versiegelt.',
    invalid_page: 'Ungültige Seite.', skip_page: 'Bitte die nächste freie Seite beschreiben.', empty_page: 'Leere Seiten können nur am Ende entfernt werden.',
    invalid_title: 'Ungültiger Titel.', invalid_copies: 'Ungültige Auflage.', too_few_pages: 'Zu wenige Seiten für einen Druck.', print_cooldown: 'Ihr habt vor Kurzem gedruckt.',
    inventory_full: 'Ihr könnt das nicht tragen.', not_enough_money: 'Nicht genug Geld.', db_error: 'Fehler beim Speichern.', no_book: 'Kein Buch in diesem Platz.',
    unknown_book: 'Unbekanntes Buch.', unknown_record: 'Unbekannter Eintrag.', signoff_requested: 'Gegenzeichnung angefragt – ein Richter muss die Einsicht freigeben.',
    invalid_category: 'Ungültige Kategorie.', invalid_input: 'Bitte Titel und Text angeben.', not_depositable: 'Nur gesiegelte Dokumente, Tagebücher und Bücher.',
    deposit_limit: 'Ihr habt bereits die Höchstzahl hinterlegt.', item_changed: 'Der Gegenstand hat sich verändert.', nothing_to_collect: 'Nichts abzuholen.',
    other_archive: 'Das liegt in einem anderen Archiv.', invalid_slot: 'Ungültiger Platz.', target_not_present: 'Die Person steht nicht bei Euch.',
    record_sealed: 'Versiegelt – erst Einsicht freigeben lassen.', document_not_valid: 'Nur gültige, echte Dokumente können abgeschrieben werden.',
    declined: 'Abgelehnt.', customer_no_money: 'Die Person kann die Gebühr nicht bezahlen.', no_shop: 'Hier gibt es keinen Laden.',
  });

  const S = { open: false, view: null, data: null, tab: null, busy: false, rec: null, lib: null, reading: null, check: null, nearby: [], form: {}, page: 1, edit: null };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const dis = (cond) => (cond && !S.busy ? {} : { disabled: true });
  const fmtDay = (ts) => ts ? new Date(Number(ts) * 1000).toLocaleDateString('de-DE') : '–';

  function hide() { S.open = false; S.view = null; S.data = null; U.closeModal(null); app.classList.add('rm-hidden'); }
  function close() { if (!S.open) return; hide(); U.post('ar:close', {}); }
  $('btn-close').addEventListener('click', close);

  async function run(promise) {
    if (S.busy) return { ok: false };
    S.busy = true;
    render();
    const r = await promise;
    S.busy = false;
    if (r && r.ok && r.data && S.open) {
      if (r.data.view) S.data = r.data.view;
      if (r.data.check) S.check = r.data.check;
      if (r.data.result && r.data.result.label) U.toast(r.data.result.label, 'success');
    } else if (r && !r.ok) U.toast(U.reason(r.data), r.data === 'signoff_requested' ? 'info' : 'error');
    if (S.open) render();
    return r || { ok: false };
  }

  // ---------------------------------------------------------------------------
  // Leser (Tagebuch, Buch, Akte)
  // ---------------------------------------------------------------------------
  function reader(pages, title, author, onBack) {
    const n = pages.length;
    if (S.page > Math.max(1, n)) S.page = Math.max(1, n);
    const text = n ? pages[S.page - 1] : '';
    return h('div', { class: 'reader' },
      h('div', { class: 'book' }, h('div', { class: 'b-title', text: title }), author ? h('div', { class: 'b-author', text: author }) : null,
        h('div', { class: 'b-page', text: n ? text : 'Leere Seiten.' }), h('div', { class: 'b-num', text: n ? `– ${S.page} –` : '' })),
      h('div', { class: 'actions' },
        btn('‹ Zurück', () => { S.page = Math.max(1, S.page - 1); render(); }, 'ghost', dis(S.page > 1)),
        h('span', { class: 'small', text: `Seite ${n ? S.page : 0} von ${n}` }),
        btn('Weiter ›', () => { S.page = Math.min(n, S.page + 1); render(); }, 'ghost', dis(S.page < n)),
        onBack ? btn('Schließen', onBack, 'ghost') : null));
  }

  function renderJournal() {
    const j = S.data;
    const pages = U.arr(j.pages).map((p) => p.text);
    const lim = j.limits;
    const canWrite = j.isOwner && !j.sealed;
    if (S.edit) {
      const e = S.edit;
      return fill(panel(h('h2', { text: `Seite ${e.page}` }),
        h('textarea', { class: 'rm-input page-edit', maxlength: lim.pageMax, value: e.text, oninput: (ev) => { e.text = ev.target.value; } }),
        h('p', { class: 'small', text: `Bis ${lim.pageMax} Zeichen. Leere letzte Seite = Seite entfernen.` }),
        h('div', { class: 'actions' },
          btn('Speichern', async () => { const r = await run(U.call('jWrite', j.slot, e.page, e.text)); if (r.ok) { S.page = e.page; S.edit = null; render(); } }, '', dis(true)),
          btn('Abbrechen', () => { S.edit = null; render(); }, 'ghost'))));
    }
    fill(panel(reader(pages, j.title, `von ${j.owner}`)),
      side(h('h2', { text: 'Tagebuch' }), kv([['Verfasser', j.owner], ['Seiten', `${pages.length} / ${lim.maxPages}`], ['Zustand', j.sealed ? 'versiegelt' : 'offen']]),
        canWrite ? h('div', { class: 'actions col' },
          btn('Diese Seite bearbeiten', () => { S.edit = { page: S.page, text: pages[S.page - 1] || '' }; render(); }, 'ghost', dis(pages.length > 0)),
          btn('Neue Seite schreiben', () => { S.edit = { page: pages.length + 1, text: '' }; render(); }, '', dis(pages.length < lim.maxPages)),
          btn('Titel ändern', async () => { const t = await U.prompt('Titel', `Bis ${lim.titleMax} Zeichen`, j.title); if (t) run(U.call('jTitle', j.slot, t)); }, 'ghost', dis(true)),
          btn('Versiegeln', async () => { if (await U.confirm('Versiegeln', 'Danach kann niemand mehr darin schreiben – auch Ihr nicht.', 'Versiegeln', true)) run(U.call('jSeal', j.slot)); }, 'ghost danger', dis(true))) :
          h('p', { class: 'small', text: j.isOwner ? 'Versiegelt – nur noch zum Lesen.' : 'Ihr lest das Tagebuch einer anderen Person.' }),
        h('p', { class: 'small', text: 'Im Archiv lassen sich Tagebücher als Memoiren drucken.' })));
  }

  function renderBook() {
    const b = S.data;
    fill(panel(reader(U.arr(b.pages), b.title, `von ${b.author} · ${fmtDay(b.createdAt)}`)));
  }

  // ---------------------------------------------------------------------------
  // Register
  // ---------------------------------------------------------------------------
  async function loadRecords(page) {
    const q = S.form.q || (S.form.q = { category: '', text: '' });
    const r = await U.call('rList', S.data.archive, { category: q.category || false, text: q.text || false, page: page || 1 });
    if (r && r.ok) S.rec = r.data; else U.toast(U.reason(r && r.data), 'error');
    render();
  }
  async function openRecord(id) {
    const r = await run(U.call('rRead', S.data.archive, id));
    if (r.ok && r.data && r.data.body !== undefined) { S.reading = { kind: 'record', ...r.data }; S.page = 1; render(); }
  }

  function renderRecords() {
    const d = S.data;
    if (S.reading && S.reading.kind === 'record') {
      const x = S.reading;
      return fill(panel(h('div', { class: 'record' }, h('div', { class: 'r-head' }, badge(x.categoryLabel, x.category === 'sealed' ? 'warn' : ''), h('span', { class: 'small', text: ` Nr. ${x.id} · ${x.city} · ${U.fmtDate(x.createdAt)}` })),
        h('h2', { text: x.title }), h('p', { class: 'r-body', text: x.body }), h('div', { class: 'small', text: `Verfasst von ${x.author || '–'}${x.source && x.source !== 'player' ? ` (${x.source})` : ''}` })),
      h('div', { class: 'actions' }, btn('Zur Liste', () => { S.reading = null; render(); }, 'ghost'))));
    }
    if (!S.rec) { loadRecords(1); return fill(panel(h('p', { text: 'Register werden geladen …' }))); }
    const q = S.form.q;
    const cats = [{ value: '', label: 'Alle Kategorien' }, ...U.arr(d.categories).map((c) => ({ value: c.key, label: c.label }))];
    const list = U.arr(S.rec.records);
    const left = panel(h('h2', { text: 'Register' }),
      h('div', { class: 'form search' }, U.sel(cats, q.category, (v) => { q.category = v; }), U.inp(q.text, (v) => { q.text = v; }, { placeholder: 'Suchbegriff', maxlength: 40 }),
        btn('Suchen', () => loadRecords(1), '', dis(true))),
      list.length ? h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['Nr.', 'Kategorie', 'Titel', 'Ort', 'Datum', ''].map((x) => h('th', { text: x })))),
        h('tbody', null, ...list.map((r) => h('tr', null, h('td', { text: String(r.id) }), h('td', null, badge(r.categoryLabel, r.sealed ? 'warn' : '')), h('td', { text: r.title }),
          h('td', { text: r.city }), h('td', { text: fmtDay(r.createdAt) }),
          h('td', null, btn(r.sealed && !r.granted ? 'Einsicht beantragen' : 'Lesen', () => openRecord(r.id), 'small' + (r.sealed && !r.granted ? ' ghost' : ''), dis(!r.sealed || r.granted || d.can.sealed))))))) :
        h('p', { class: 'small', text: 'Keine Einträge gefunden.' }),
      h('div', { class: 'actions' }, btn('‹', () => loadRecords(S.rec.page - 1), 'ghost small', dis(S.rec.page > 1)), h('span', { class: 'small', text: `Seite ${S.rec.page}` }),
        btn('›', () => loadRecords(S.rec.page + 1), 'ghost small', dis(S.rec.more))));
    if (!d.can.write) return fill(left);
    const w = S.form.w || (S.form.w = { category: 'chronicle', title: '', body: '' });
    fill(left, side(h('h2', { text: 'Eintrag anlegen' }),
      U.field('Kategorie', U.sel(U.arr(d.categories).map((c) => ({ value: c.key, label: c.label })), w.category, (v) => { w.category = v; })),
      U.field(`Titel (bis ${d.limits.titleMax})`, U.inp(w.title, (v) => { w.title = v; }, { maxlength: d.limits.titleMax })),
      U.field(`Text (bis ${d.limits.bodyMax})`, h('textarea', { class: 'rm-input', maxlength: d.limits.bodyMax, value: w.body, oninput: (e) => { w.body = e.target.value; } })),
      h('div', { class: 'actions' }, btn('Eintragen', async () => {
        if (await U.confirm('Eintragen', 'Amtliche Einträge können nicht mehr geändert werden.', 'Eintragen')) { const r = await run(U.call('rWrite', d.archive, w)); if (r.ok) { S.form.w = null; S.rec = null; } }
      }, '', dis(w.title.trim() && w.body.trim())))));
  }

  // ---------------------------------------------------------------------------
  // Lesesaal
  // ---------------------------------------------------------------------------
  async function loadLibrary(page) {
    const r = await U.call('lList', S.data.archive, page || 1);
    if (r && r.ok) S.lib = r.data; else U.toast(U.reason(r && r.data), 'error');
    render();
  }
  function renderLibrary() {
    const d = S.data;
    if (S.reading && S.reading.kind === 'book') {
      const b = S.reading;
      return fill(panel(reader(U.arr(b.pages), b.title, `von ${b.author}`, () => { S.reading = null; render(); })));
    }
    if (!S.lib) { loadLibrary(1); return fill(panel(h('p', { text: 'Bestand wird geladen …' }))); }
    const list = U.arr(S.lib.books);
    fill(panel(h('h2', { text: 'Lesesaal' }), list.length ? h('div', { class: 'shelf' }, ...list.map((b) => h('button', {
      class: 'spine', type: 'button', title: `${b.title} – ${b.author}`, onclick: async () => {
        const r = await run(U.call('lRead', d.archive, b.id));
        if (r.ok && r.data && r.data.pages) { S.reading = { kind: 'book', ...r.data }; S.page = 1; render(); }
      },
    }, h('span', { class: 's-title', text: b.title }), h('span', { class: 's-author', text: b.author })))) : h('p', { class: 'small', text: 'Noch keine Memoiren im Bestand.' }),
    h('div', { class: 'actions' }, btn('‹', () => loadLibrary(S.lib.page - 1), 'ghost small', dis(S.lib.page > 1)), h('span', { class: 'small', text: `Regal ${S.lib.page}` }),
      btn('›', () => loadLibrary(S.lib.page + 1), 'ghost small', dis(S.lib.more)))));
  }

  // ---------------------------------------------------------------------------
  // Hinterlegung, Prüfung, Druck, Abschrift, Laden
  // ---------------------------------------------------------------------------
  function renderDeposit() {
    const d = S.data;
    const deps = U.arr(d.deposits);
    const inv = U.arr(d.inventory).filter((x) => x.depositable);
    fill(panel(h('h2', { text: `Hinterlegt (${deps.length} / ${d.limits.maxDeposits})` }), deps.length ? h('ul', { class: 'list' }, ...deps.map((x) => h('li', null,
      h('span', { text: `${x.label}${x.serial ? ' · ' + x.serial : ''}` }), x.here ? btn('Abholen', () => run(U.call('dTake', d.archive, x.id)), 'ghost small', dis(true)) : h('span', { class: 'small', text: x.archive })))) :
      h('p', { class: 'small', text: 'Ihr habt nichts hinterlegt.' }),
    h('p', { class: 'small', text: 'Hinterlegte Dokumente gehen im Erbfall an den Depot-Erben Eures Testaments.' })),
    side(h('h2', { text: 'Hinterlegen' }), h('p', { class: 'small', text: `Gebühr ${U.money(d.limits.depositFee)} je Stück.` }),
      inv.length ? h('ul', { class: 'list' }, ...inv.map((x) => h('li', null, h('span', { text: x.label }),
        btn('Hinterlegen', async () => { if (await U.confirm('Hinterlegen', `${x.label} im ${d.label} hinterlegen?`, 'Hinterlegen')) run(U.call('dStore', d.archive, x.slot)); }, 'small', dis(deps.length < d.limits.maxDeposits))))) :
        h('p', { class: 'small', text: 'Nichts Passendes im Inventar.' })));
  }

  function renderVerify() {
    const d = S.data;
    const docs = U.arr(d.inventory).filter((x) => x.document);
    const c = S.check;
    fill(panel(h('h2', { text: 'Echtheitsprüfung' }), h('p', { class: 'small', text: 'Siegel und Register werden geprüft. Fälschungen werden vermerkt.' }),
      docs.length ? h('ul', { class: 'list' }, ...docs.map((x) => h('li', null, h('span', { text: `${x.label}${x.serial ? ' · ' + x.serial : ''}` }),
        btn('Prüfen', () => run(U.call('vCheck', d.archive, x.slot)), 'small', dis(true))))) : h('p', { class: 'small', text: 'Ihr habt keine Dokumente dabei.' })),
    c ? side(h('h2', { text: 'Ergebnis' }), h('div', { class: 'stamp big ' + (c.status === 'valid' ? 'ok' : (c.status === 'forged' ? 'err' : '')), text: c.label }),
      kv([['Dokument', c.item], ['Seriennummer', c.serial], ['Art', c.type], ['Inhaber', c.holder], ['Aussteller', c.issuer ? `${c.issuer} (${c.issuerJob || '–'})` : '–'],
        ['Ausgestellt', fmtDay(c.issuedAt)], ['Gültig bis', c.validUntil ? fmtDay(c.validUntil) : 'unbegrenzt'], ['Im Register', c.registered ? (c.registerStatus || 'ja') : 'nein']])) : null);
  }

  function renderPrint() {
    const d = S.data;
    const journals = U.arr(d.inventory).filter((x) => x.journal);
    const f = S.form.p || (S.form.p = { copies: 1 });
    fill(panel(h('h2', { text: 'Memoiren drucken' }), h('p', { class: 'small', text: `Ein eigenes Tagebuch (mindestens ${d.limits.minPages} Seiten) wird als Buch gesetzt. ${U.money(d.limits.pricePerCopy)} je Exemplar, höchstens ${d.limits.maxCopies}. Ein Exemplar kommt in den Lesesaal.` }),
      U.field('Auflage', U.num(f.copies, (v) => { f.copies = Math.max(1, Math.min(d.limits.maxCopies, Number(v) || 1)); render(); }, { min: 1, max: d.limits.maxCopies, step: 1 })),
      h('div', { class: 'note', text: `Kosten: ${U.money(f.copies * d.limits.pricePerCopy)}` }),
      journals.length ? h('ul', { class: 'list' }, ...journals.map((x) => h('li', null, h('span', { text: x.label }),
        btn('Drucken', async () => { if (await U.confirm('Drucken', `${f.copies} Exemplar(e) von „${x.label}“ drucken?`, 'Drucken')) run(U.call('bPrint', d.archive, x.slot, f.copies)); }, 'small', dis(true))))) :
        h('p', { class: 'small', text: 'Kein Tagebuch im Inventar.' })),
    side(h('h2', { text: 'Eure Bücher' }), U.arr(d.books).length ? h('ul', { class: 'list' }, ...d.books.map((b) => h('li', null, h('span', { text: b.title }), h('span', { class: 'small', text: `${b.copies} Ex. · ${fmtDay(b.createdAt)}` })))) :
      h('p', { class: 'small', text: 'Noch nichts gedruckt.' })));
  }

  function renderCopy() {
    const d = S.data;
    const f = S.form.c || (S.form.c = { target: null, kind: 'record', ref: '' });
    fill(panel(h('h2', { text: 'Beglaubigte Abschrift' }), h('p', { class: 'small', text: `Gebühr ${U.money(d.limits.copyFee)}, zahlt der Empfänger. Nur echte, gültige Dokumente oder offene Register.` }),
      h('div', { class: 'actions' }, btn(S.nearby.length ? `Anwesende neu laden (${S.nearby.length})` : 'Anwesende laden', async () => {
        const r = await U.call('aNearby', d.archive); S.nearby = r && r.ok ? U.arr(r.data) : []; render();
      }, 'ghost small')),
      U.field('Empfänger', U.sel([{ value: '', label: 'Ich selbst' }, ...S.nearby.map((p) => ({ value: p.id, label: `${p.name} (ID ${p.id})` }))], f.target ?? '', (v) => { f.target = v === '' ? null : Number(v); })),
      U.field('Vorlage', U.sel([{ value: 'record', label: 'Registereintrag (Nr.)' }, { value: 'document', label: 'Dokument des Empfängers (Inventarplatz)' }], f.kind, (v) => { f.kind = v; render(); })),
      U.field(f.kind === 'record' ? 'Register-Nr.' : 'Inventarplatz des Empfängers', U.num(f.ref, (v) => { f.ref = v; }, { min: 1, step: 1 })),
      h('div', { class: 'actions' }, btn('Abschrift ausstellen', () => run(U.callT(40000, 'cCopy', d.archive, f.target, f.kind, f.ref)), '', dis(f.ref)))));
  }

  function renderShop() {
    const d = S.data;
    fill(panel(h('h2', { text: 'Schreibwaren' }), h('ul', { class: 'list' }, ...U.arr(d.shop).map((s) => h('li', null, h('span', { text: `${s.label} – ${U.money(s.price)}` }),
      btn('Kaufen', () => run(U.call('sBuy', d.archive, s.item, 1)), 'small', dis(d.cash >= s.price))))), kv([['Euer Bargeld', U.money(d.cash)]])));
  }

  // ---------------------------------------------------------------------------
  function render() {
    if (!S.open || !S.data) return;
    const d = S.data;
    let tabs = [];
    if (S.view === 'archive') {
      tabs = [['records', 'Register'], ['library', 'Lesesaal'], ['deposit', 'Hinterlegung'], ['verify', 'Prüfung'], ['print', 'Druck']];
      if (d.can && d.can.certify) tabs.push(['copy', 'Abschrift']);
      if (U.arr(d.shop).length) tabs.push(['shop', 'Laden']);
    }
    if (tabs.length && !tabs.find(([k]) => k === S.tab)) S.tab = tabs[0][0];
    $('tabs').replaceChildren(...tabs.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; S.reading = null; S.page = 1; render(); },
    })));
    $('ar-title').textContent = S.view === 'archive' ? d.label : d.title;
    const sub = [];
    if (S.view === 'journal' && d.sealed) sub.push(badge('Versiegelt', 'warn'));
    if (S.view === 'archive' && d.can && d.can.write) sub.push(badge('Archivdienst', 'ok'));
    $('ar-sub').replaceChildren(...sub);
    if (S.view === 'journal') return renderJournal();
    if (S.view === 'book') return renderBook();
    ({ records: renderRecords, library: renderLibrary, deposit: renderDeposit, verify: renderVerify, print: renderPrint, copy: renderCopy, shop: renderShop }[S.tab])();
  }

  function open(view, data) {
    U.closeModal(null);
    Object.assign(S, { open: true, view, data: data || {}, tab: null, busy: false, rec: null, lib: null, reading: null, check: null, nearby: [], form: {}, page: 1, edit: null });
    if (view === 'journal' && U.arr(S.data.pages).length) S.page = S.data.pages.length;
    $('frame').classList.toggle('medium', view !== 'archive');
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.open, close });
  U.onMessage({ open: (m) => open(m.view, m.data), close: () => hide() });
})();
