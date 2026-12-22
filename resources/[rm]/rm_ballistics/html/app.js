/*
  rm_ballistics :: app.js
  Ansicht 'office': Meine Waffen (Eintragungen, Diebstahl melden), Eintragen (Beamter), Abfrage, Labor (Analyse, Vergleich, Testschuss).
  Alle Texte per textContent; Rechte, Abstaende, Gebuehren und Ergebnisse bestimmt allein der Server.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, $ } = U;

  U.addReasons({
    not_at_office: 'Nur am Waffenregister.', no_capability: 'Dazu bist du nicht befugt.', not_on_duty: 'Dafür musst du im Dienst sein.',
    invalid_target: 'Niemand ausgewählt.', target_too_far: 'Die Person ist zu weit entfernt.', no_weapon: 'Die Waffe ist nicht mehr da.',
    serial_removed: 'Die Seriennummer wurde weggefeilt – Eintragung unmöglich.', already_registered: 'Die Waffe ist bereits auf diese Person eingetragen.',
    weapon_blocked: 'Die Waffe ist beschlagnahmt oder vernichtet.', weapon_stolen: 'Achtung: Diese Waffe ist als gestohlen gemeldet!',
    declined: 'Die Person hat abgelehnt.', insufficient_funds: 'Nicht genug Geld für die Gebühr.', not_found: 'Nicht gefunden.',
    no_evidence: 'Beweisstück nicht gefunden.', evidence_invalid: 'Das Beweisstück ist unbrauchbar (nicht im Register der Spuren).',
    no_serial: 'Die Waffe hat keine Nummer und kein Riefenbild.', busy: 'Gerade beschäftigt.', moved: 'Abgebrochen: du hast dich bewegt.',
    cancelled: 'Abgebrochen.', dead: 'Abgebrochen.', left: 'Abgebrochen.', cooldown: 'Bitte kurz warten.', invalid_input: 'Ungültige Eingabe.',
    quota_exhausted: 'Tageskontingent ausgeschöpft.', jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.', not_ready: 'Das Register öffnet gleich.',
  });

  const S = { view: null, data: null, tab: 'mine', busy: false, running: false, result: null, people: null, target: null, targetData: null,
    lookup: null, sel: [] };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const KIND = { casing: 'Hülse', bullet: 'Projektil' };

  // ---------------------------------------------------------------------------
  // Oeffnen / Schliessen
  // ---------------------------------------------------------------------------
  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    if (S.running) U.call('cancel');
    hide();
    U.post('bal:close', {});
  }
  $('btn-close').addEventListener('click', close);

  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) {
      if (r.data.office) S.data = r.data;
      render();
    }
    return r;
  }
  /** Zeitgesteuerte Laborarbeit: Fenster bleibt offen, ESC bricht ab */
  async function labRun(timeout, name, ...args) {
    if (S.busy) return;
    S.busy = true;
    S.running = true;
    S.result = { kind: 'running', text: 'Arbeit läuft … (ESC bricht ab)' };
    render();
    const r = await U.callT(timeout, name, ...args);
    S.busy = false;
    S.running = false;
    if (!S.view) return;
    if (r && r.ok) {
      S.result = U.obj(r.data).result || null;
      if (r.data && r.data.data) S.data = r.data.data;
      S.sel = [];
    } else {
      S.result = null;
      U.toast(U.reason(r && r.data), 'error');
    }
    render();
  }

  // ---------------------------------------------------------------------------
  // Reiter
  // ---------------------------------------------------------------------------
  function tabs() {
    const d = S.data;
    const list = [['mine', 'Meine Waffen']];
    if (d.canRegister) list.push(['register', 'Eintragen']);
    if (d.canLookup) list.push(['lookup', 'Abfrage']);
    if (d.canLab) list.push(['lab', 'Labor']);
    if (!list.find(([k]) => k === S.tab)) S.tab = 'mine';
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; S.result = null; render(); },
    })));
  }

  function weaponCard(w, actions) {
    const stamp = w.filed ? ['Nummer entfernt', 'err'] : w.registered ? [w.statusLabel || 'eingetragen', w.status === 'registered' ? 'ok' : 'err'] : ['nicht eingetragen', ''];
    return h('div', { class: 'card' },
      h('div', { class: 'name', text: w.label }),
      h('span', { class: 'stamp ' + stamp[1], text: stamp[0] }),
      h('div', { class: 'meta' }, 'Nr. ', h('span', { class: 'serial', text: w.serial || '–' })),
      w.owner ? h('div', { class: 'meta', text: `Halter laut Register: ${w.owner}` }) : null,
      actions && actions.length ? h('div', { class: 'actions' }, actions) : null);
  }

  function renderMine() {
    const d = S.data;
    const reg = U.arr(d.registered);
    const weapons = U.arr(d.weapons);
    const main = panel(h('h2', { text: 'Waffen im Gepäck' }),
      weapons.length ? h('div', { class: 'cards' }, weapons.map((w) => weaponCard(w))) : h('div', { class: 'rm-empty', text: 'Du trägst keine Feuerwaffe bei dir.' }),
      h('h3', { text: 'Auf dich eingetragen' }),
      reg.length ? h('ul', { class: 'list' }, reg.map((r) => h('li', null,
        h('span', null, `${r.label || 'Waffe'} · `, h('span', { class: 'serial', text: r.serial }), ` · ${r.statusLabel || r.status}`),
        r.status === 'registered'
          ? btn('Gestohlen melden', async () => {
            if (!await U.confirm('Diebstahl melden', `${r.label} (Nr. ${r.serial}) als gestohlen melden? Treffer im Labor verweisen dann nicht mehr auf dich als Täter.`, 'Melden', true)) return;
            run(U.call('stolen', r.serial, false), 'Als gestohlen gemeldet.');
          }, 'ghost danger')
          : r.status === 'stolen' ? btn('Wiedergefunden', () => run(U.call('stolen', r.serial, true), 'Wieder eingetragen.'), 'ghost') : null)))
        : h('div', { class: 'rm-empty', text: 'Keine Eintragungen.' }));
    const info = side(h('h2', { text: 'Waffenregister' }),
      kv([['Dienststelle', d.office.label], ['Gebühr', money(d.fee)]]),
      h('div', { class: 'note', text: 'Eintragen kann nur ein Beamter mit dem Recht „Waffen registrieren“. Du stimmst am Schalter zu und zahlst die Gebühr; du erhältst eine Waffenbesitzkarte.' }),
      h('div', { class: 'note', text: 'Wer eine Waffe weitergibt, sollte sie umschreiben lassen. Spuren dieser Waffe führen sonst zum eingetragenen Halter.' }));
    fill(main, info);
  }

  async function loadPeople() {
    const r = await U.call('nearby');
    if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
    S.people = U.arr(r.data);
    render();
  }
  async function loadTarget(id) {
    const r = await U.call('targetWeapons', id);
    if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
    S.target = id;
    S.targetData = r.data;
    render();
  }

  function renderRegister() {
    const d = S.data;
    const people = S.people;
    const t = S.targetData;
    const kids = [h('h2', { text: 'Waffe eintragen' }),
      h('div', { class: 'row-inline' }, btn(people ? 'Personen neu suchen' : 'Personen in der Nähe suchen', loadPeople, 'ghost'))];
    if (people) {
      kids.push(h('div', { class: 'people' }, people.map((p) => btn(p.name, () => loadTarget(p.id), S.target === p.id ? 'on' : 'ghost'))));
    }
    if (t) {
      const weapons = U.arr(t.weapons);
      kids.push(h('h3', { text: `Waffen von ${t.name}` }),
        weapons.length ? h('div', { class: 'cards' }, weapons.map((w) => weaponCard(w, [
          btn(w.registered && w.status === 'registered' ? 'Umschreiben' : 'Eintragen', async () => {
            if (w.filed) return U.toast(U.reason('serial_removed'), 'error');
            if (!await U.confirm('Eintragen', `${w.label} (Nr. ${w.serial}) auf ${t.name} eintragen? Die Person muss zustimmen und ${money(d.fee)} zahlen.`, 'Anfragen')) return;
            const r = await run(U.callT(30000, 'register', t.target, w.slot), 'Eingetragen.');
            if (r.ok) loadTarget(t.target);
          }, '', w.filed ? { disabled: true, title: 'Nummer weggefeilt' } : {}),
        ]))) : h('div', { class: 'rm-empty', text: 'Keine Feuerwaffen.' }));
    }
    fill(panel(...kids), side(h('h2', { text: 'Hinweise' }),
      h('div', { class: 'note', text: 'Die Person muss neben dir stehen. Sie sieht eine Anfrage mit Waffe, Nummer und Gebühr.' }),
      h('div', { class: 'note warn', text: 'Weggefeilte Nummern lassen sich nicht eintragen. Das Labor kann das Riefenbild trotzdem per Testschuss bestimmen.' })));
  }

  function renderLookup() {
    let serial = '';
    const l = S.lookup;
    const kids = [h('h2', { text: 'Seriennummer abfragen' }),
      h('div', { class: 'row-inline' },
        U.inp('', (v) => { serial = v; }, { maxlength: 32, placeholder: 'z. B. 123456ABC654321', 'aria-label': 'Seriennummer' }),
        btn('Abfragen', async () => {
          const s = String(serial || '').trim();
          if (s.length < 4) return U.toast(U.reason('invalid_input'), 'error');
          const r = await U.call('lookup', s);
          if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
          S.lookup = r.data;
          render();
        }))];
    if (l) {
      if (!l.found) kids.push(h('div', { class: 'result warn', text: `Nr. ${l.serial}: keine Eintragung.` }));
      else {
        kids.push(kv([['Waffe', l.label], ['Nummer', h('span', { class: 'serial', text: l.serial })], ['Halter', l.owner], ['Status', l.statusLabel || l.status],
          ['Eingetragen', `${fmtDate(l.since)} (${l.city})`]]),
        h('h3', { text: 'Verlauf' }),
        h('ul', { class: 'list' }, U.arr(l.history).map((x) => h('li', null, h('span', { text: `${x.action}${x.note ? ' – ' + x.note : ''}` }), h('span', { class: 'small', text: fmtDate(x.created_at) })))));
      }
    }
    fill(panel(...kids));
  }

  function resultBox() {
    const r = S.result;
    if (!r) return null;
    const kids = [h('div', { text: r.text })];
    if (r.kind === 'testFire' && U.arr(r.matches).length) {
      kids.push(h('ul', { class: 'list' }, U.arr(r.matches).map((m) => h('li', null,
        h('span', { text: `${KIND[m.kind] || m.kind} #${m.id} · ${m.city}` }), h('span', { class: 'small', text: `${m.at}${m.secured ? ' · gesichert' : ' · noch am Tatort'}` })))));
    }
    const warn = r.kind === 'testFire' ? r.filed : r.kind === 'analyze' ? !!r.match : false;
    return h('div', { class: 'result' + (warn ? ' warn' : ''), 'aria-live': 'polite' }, kids);
  }

  function renderLab() {
    const d = S.data;
    const ev = U.arr(d.evidence);
    const weapons = U.arr(d.weapons);
    const sel = S.sel;
    const toggle = (slot) => {
      const i = sel.indexOf(slot);
      if (i >= 0) sel.splice(i, 1); else { if (sel.length >= 2) sel.shift(); sel.push(slot); }
      render();
    };
    const main = panel(h('h2', { text: 'Beweisstücke' }), resultBox(),
      ev.length ? h('div', { class: 'cards' }, ev.map((e) => h('div', { class: 'card' + (sel.includes(e.slot) ? ' sel' : '') },
        h('div', { class: 'name', text: `${KIND[e.kind] || e.kind} #${e.eid || '?'}` }),
        h('span', { class: 'stamp' + (e.analyzed ? ' ok' : ''), text: e.analyzed ? 'ausgewertet' : 'offen' }),
        h('div', { class: 'meta', text: `${e.found || ''}${e.city ? ' · ' + e.city : ''}${e.shots ? ' · ' + e.shots + ' Hülse(n)' : ''}` }),
        e.result ? h('div', { class: 'meta', text: e.result }) : null,
        h('div', { class: 'actions' },
          btn(`Auswerten (${d.seconds.analyze} s)`, () => labRun(60000, 'analyze', e.slot), '', S.busy ? { disabled: true } : {}),
          btn(sel.includes(e.slot) ? 'Abwählen' : 'Zum Vergleich', () => toggle(e.slot), 'ghost')))))
        : h('div', { class: 'rm-empty', text: 'Keine gesicherten Hülsen oder Projektile im Gepäck. Spuren am Tatort mit /spuren finden und sichern.' }),
      sel.length === 2 ? h('div', { class: 'actions' }, btn(`Ausgewählte vergleichen (${d.seconds.compare} s)`, () => labRun(60000, 'compare', sel[0], sel[1]))) : null);
    const fire = side(h('h2', { text: 'Testschuss' }),
      h('div', { class: 'note', text: 'Eine sichergestellte Waffe aus deinem Gepäck in den Wassertank abfeuern. Das Riefenbild wird mit allen Spuren verglichen – auch wenn die Nummer weggefeilt ist.' }),
      weapons.length ? h('ul', { class: 'list' }, weapons.map((w) => h('li', null,
        h('span', { text: `${w.label} · ${w.filed ? 'Nummer entfernt' : w.serial}` }),
        btn(`Testschuss (${d.seconds.testFire} s)`, () => labRun(60000, 'testFire', w.slot), 'ghost', S.busy ? { disabled: true } : {}))))
        : h('div', { class: 'rm-empty', text: 'Keine Feuerwaffe im Gepäck.' }));
    fill(main, fire);
  }

  // ---------------------------------------------------------------------------
  // Steuerung
  // ---------------------------------------------------------------------------
  function render() {
    if (S.view !== 'office' || !S.data) return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('bal-title').textContent = d.office.label || 'Waffenregister';
    $('bal-sub').replaceChildren(...[d.canRegister ? badge('Registrierung', 'ok') : null, d.canLab ? badge('Labor', 'ok') : null,
      badge(`${U.arr(d.weapons).length} Waffe(n) im Gepäck`)].filter(Boolean));
    tabs();
    if (S.tab === 'register') renderRegister();
    else if (S.tab === 'lookup') renderLookup();
    else if (S.tab === 'lab') renderLab();
    else renderMine();
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.running = false;
    S.result = null;
    S.people = null;
    S.target = null;
    S.targetData = null;
    S.lookup = null;
    S.sel = [];
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  let pgTimer = null;
  function progressShow(d) {
    const total = Math.max(1, Number(d.seconds) || 1) * 1000;
    const start = Date.now();
    $('pg-label').textContent = d.label || 'Arbeit';
    const bar = $('pg-fill');
    clearInterval(pgTimer);
    const tick = () => { bar.style.width = Math.min(100, ((Date.now() - start) * 100) / total) + '%'; };
    tick();
    pgTimer = setInterval(tick, 100);
    $('pg-hint').textContent = S.view ? 'ESC bricht ab' : '[X] Abbrechen';
    $('progress').classList.remove('rm-hidden');
  }
  function progressHide() {
    clearInterval(pgTimer);
    pgTimer = null;
    $('progress').classList.add('rm-hidden');
  }

  U.installKeys({ isOpen: () => S.view !== null, close });

  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
  });
})();
