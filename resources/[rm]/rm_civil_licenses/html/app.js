/*
  rm_civil_licenses :: app.js
  Ansichten: Meldeamt (Scheine, Verleih, Auftraege, Amt), eigene Papiere, Amtshandlungen, Pacht (Bienenstock/Beet),
  Sammlerhaendler, Waescherei, Stadtfuehrungen, Trinkgeld, Spende. Dazu Anzeigen ohne Fokus (Fortschritt, Tour, Auftrag).
  Alle Texte per textContent; jede Aktion prueft der Server erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, $ } = U;

  U.addReasons({
    not_at_desk: 'Nur am Meldeamt.', not_at_desk_license: 'Diesen Schein stellt nur eine befugte Person aus.', unknown_license: 'Unbekannter Schein.',
    no_license: 'Kein gültiger Schein.', license_expired: 'Der Schein ist abgelaufen.', license_revoked: 'Der Schein wurde widerrufen.',
    license_invalid: 'Der mitgeführte Schein ist ungültig (ersetzt, widerrufen oder nicht deiner).', license_not_carried: 'Du trägst den Schein nicht bei dir.',
    missing_requirement: 'Zuerst wird ein anderer Schein benötigt.', playtime_required: 'Dafür brauchst du mehr Erfahrung in der Stadt.',
    records_unavailable: 'Das Führungszeugnis ist gerade nicht abrufbar.', active_warrant: 'Gegen dich liegt ein Haftbefehl vor.',
    open_fines: 'Erst offene Bußgelder begleichen.', criminal_record: 'Dein Führungszeugnis ist nicht sauber genug.', already_valid: 'Der Schein ist noch lange gültig.',
    issue_failed: 'Ausstellung fehlgeschlagen.', no_quiz: 'Keine Prüfung offen.', quiz_cooldown: 'Prüfung nicht bestanden – bitte später erneut.',
    quiz_already_passed: 'Prüfung schon bestanden – jetzt beantragen.', quiz_timeout: 'Die Zeit für die Prüfung ist abgelaufen.', quiz_required: 'Erst die Prüfung ablegen.',
    license_present: 'Du hast den Schein noch bei dir.', invalid_input: 'Ungültige Eingabe.', insufficient_funds: 'Nicht genug Geld (Konto oder bar).',
    no_cart_here: 'Hier gibt es keine Handkarren.', invalid_hours: 'Ungültige Mietdauer.', rental_limit: 'Du hast schon genug geliehen.',
    already_rented: 'Das hast du bereits geliehen.', not_active: 'Diese Miete ist nicht (mehr) offen.', cart_not_here: 'Der Karren muss am Meldeamt stehen.',
    rental_item_missing: 'Du hast das Leihgut nicht dabei.', remove_failed: 'Konnte nicht entnommen werden.', cannot_carry: 'Kein Platz im Inventar.',
    plot_taken: 'Bereits verpachtet.', plot_limit: 'Du pachtest schon genug Flächen.', lease_max: 'Höchstens vier Wochen im Voraus.', not_yours: 'Nicht deine Pacht.',
    cooldown: 'Bitte etwas warten.', nothing_to_harvest: 'Noch nichts zu ernten.', bed_busy: 'Im Beet wächst schon etwas.', wrong_season: 'Nicht in dieser Jahreszeit.',
    seedling_required: 'Du brauchst einen Steckling (1 Stück der Pflanze).', no_need: 'Nicht nötig.', watering_can_required: 'Du brauchst eine Gießkanne.',
    not_ready_yet: 'Noch nicht reif.', missing_ingredients: 'Es fehlen Zutaten.', invalid_price: 'Ungültiger Preis.', invalid_color: 'Ungültige Farbe.',
    customer_cannot_pay: 'Die Kundschaft kann nicht zahlen.', not_collectible: 'Das kauft der Händler nicht.', item_missing: 'Nicht im Inventar.',
    daily_cap: 'Für heute ist das Limit erreicht.', hourly_cap: 'Für diese Stunde ist das Limit erreicht.', set_incomplete: 'Die Sammlung ist unvollständig.',
    auctions_unavailable: 'Das Auktionshaus ist nicht erreichbar.', auction_failed: 'Übergabe an das Auktionshaus fehlgeschlagen.',
    already_on_tour: 'Du bist schon auf einer Führung.', not_at_start: 'Nur am Startpunkt der Führung.', guide_license_required: 'Du brauchst einen gültigen Guide-Schein.',
    night_only: 'Geistertouren nur nachts.', no_tourists: 'Niemand möchte mitkommen.', no_tour: 'Keine Führung aktiv.', no_tip_window: 'Das Trinkgeld ist nicht mehr möglich.',
    invalid_amount: 'Ungültiger Betrag.', guide_offline: 'Der Guide ist nicht mehr da.', task_active: 'Du hast schon einen Auftrag.', no_task: 'Kein Auftrag.',
    no_errands: 'Gerade keine Botengänge.', treasury_empty: 'Die Stadtkasse ist leer.', payout_failed: 'Auszahlung fehlgeschlagen.',
    not_busking: 'Hier spielt niemand mehr.', self: 'Nicht bei dir selbst.', too_far: 'Zu weit entfernt.', invalid_target: 'Keine Person gewählt.',
    target_not_loaded: 'Die Person ist nicht bereit.', no_player_near: 'Niemand in deiner Nähe.', declined: 'Abgelehnt.', no_capability: 'Dazu bist du nicht befugt.',
    busy: 'Gerade beschäftigt.', moved: 'Abgebrochen: du hast dich bewegt.', cancelled: 'Abgebrochen.', rate_limited: 'Bitte kurz warten.', not_ready: 'Die Ämter öffnen gleich.',
    timeout: 'Keine Antwort.',
  });

  const STATE = { valid: ['gültig', 'ok'], expired: ['abgelaufen', 'warn'], revoked: ['widerrufen', 'err'], none: ['keiner', ''] };
  const DOC = { valid: ['echt & gültig', 'ok'], expired: ['abgelaufen', 'warn'], forged: ['GEFÄLSCHT', 'err'], revoked: ['widerrufen', 'err'],
    replaced: ['ersetzt', 'err'], unregistered: ['nicht im Register', 'err'], no_seal: ['ohne Siegel', 'err'], redeemed: ['eingelöst', 'warn'] };
  const SEASON = { spring: 'Frühling', summer: 'Sommer', autumn: 'Herbst', winter: 'Winter' };
  const WEATHER = { sunny: 'sonnig', highpressure: 'klar', clouds: 'bewölkt', overcast: 'bedeckt', misty: 'diesig', fog: 'Nebel', drizzle: 'Niesel',
    rain: 'Regen', shower: 'Schauer', thunder: 'Gewitter', thunderstorm: 'Unwetter', hurricane: 'Sturm', sandstorm: 'Sandsturm', hail: 'Hagel',
    sleet: 'Graupel', snowlight: 'leichter Schnee', snow: 'Schnee', blizzard: 'Schneesturm', groundblizzard: 'Schneetreiben', whiteout: 'Whiteout' };
  const PLANT = { empty: ['leer', ''], growing: ['wächst', 'warn'], ready: ['reif', 'ok'], withered: ['verwelkt', 'err'] };

  const S = { view: null, data: null, tab: 'licenses', quiz: null, office: null, inspect: null, busy: false };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const table = (heads, rows, empty) => rows.length === 0
    ? h('div', { class: 'rm-empty', text: empty || 'Keine Einträge.' })
    : h('table', { class: 'rm-table' }, h('thead', null, h('tr', null, heads.map((x) => h('th', { text: x })))), h('tbody', null, rows));
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const stb = (map, key) => { const s = map[key] || [String(key || '–'), '']; return badge(s[0], s[1]); };
  const dateOnly = (ts) => ts ? new Date(Number(ts) * 1000).toLocaleDateString('de-DE') : '–';
  const clock = (ts) => ts ? new Date(Number(ts) * 1000).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) : '–';
  const left = (ts) => { const s = Number(ts || 0) - Math.floor(Date.now() / 1000); return s > 0 ? U.fmtMin(s) : 'jetzt'; };

  // ---------------------------------------------------------------------------
  // Oeffnen / Schliessen
  // ---------------------------------------------------------------------------
  function hide() {
    S.view = null;
    S.data = null;
    S.quiz = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('civ:close', {});
  }
  $('btn-close').addEventListener('click', close);

  function setFrame(cls) { frame.className = 'frame rm-leather' + (cls ? ' ' + cls : ''); }
  function setHead(title, subs) {
    $('cv-title').textContent = title;
    $('cv-sub').replaceChildren(...(subs || []).filter(Boolean));
  }
  function setTabs(list) {
    $('tabs').replaceChildren(...list.map((x, i) => h('button', {
      class: 'rm-tab' + (x.id === S.tab ? ' active' : ''), role: 'tab', type: 'button', text: `${i + 1} ${x.label}`,
      'aria-selected': x.id === S.tab ? 'true' : 'false', onclick: () => { S.tab = x.id; render(); },
    })));
    $('hint').textContent = list.length ? `1–${list.length} = Reiter · ESC / Rücktaste = Schließen` : 'ESC / Rücktaste = Schließen';
  }
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  /** Aufruf mit Uebersicht-Aktualisierung (Meldeamt) */
  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && r.data.desk && S.view === 'desk') { S.data = r.data; render(); }
    return r;
  }
  /** Zeitgesteuerte Taetigkeit: Fenster ausblenden (Fokus frei), Fortschritt bleibt sichtbar */
  async function hideRun(name, okMsg, ...args) {
    hide();
    await U.post('civ:hide', {});
    const r = await U.callT(120000, name, ...args);
    if (r && r.ok) { if (okMsg) U.toast(okMsg, 'success'); } else U.toast(U.reason(r && r.data), 'error');
    return r;
  }
  async function closest() {
    const r = await U.post('civ:closest', {});
    if (!r || !r.ok) { U.toast(U.reason(r && r.data), 'error'); return null; }
    return r.data;
  }

  // ---------------------------------------------------------------------------
  // Meldeamt
  // ---------------------------------------------------------------------------
  function deskTabs() {
    const o = U.obj(S.data.office);
    const list = [{ id: 'licenses', label: 'Scheine' }, { id: 'rentals', label: 'Verleih' }, { id: 'tasks', label: 'Aufträge' }];
    if (o.clerk || o.weapon || o.inspect) list.push({ id: 'office', label: 'Amt' });
    return list;
  }

  function renderDesk() {
    const d = S.data;
    setFrame('');
    setHead(U.obj(d.desk).label || 'Meldeamt', [badge(U.obj(d.desk).cityLabel || ''), badge('Bargeld ' + money(d.cash)), badge(SEASON[d.season] || d.season || '')]);
    if (S.quiz) { setTabs([]); return fill(viewQuiz()); }
    const t = deskTabs();
    if (!t.some((x) => x.id === S.tab)) S.tab = t[0].id;
    setTabs(t);
    const views = { licenses: viewLicenses, rentals: viewRentals, tasks: viewTasks, office: viewOffice };
    fill(views[S.tab]());
  }

  function licenseCard(l, atDesk) {
    const valid = l.state === 'valid';
    const kids = [
      h('div', { class: 'stamp' + (valid ? ' ok' : ''), text: (STATE[l.state] || [l.state])[0] }),
      h('div', { class: 'name', text: l.label }),
      h('div', { class: 'meta', text: valid ? `Gültig bis ${dateOnly(l.validUntil)}${l.issuer ? ' · ' + l.issuer : ''}` : `Gebühr ${money(l.fee)} · ${l.validDays} Tage` }),
    ];
    const req = U.arr(l.requires);
    if (req.length) kids.push(h('div', { class: 'req' }, 'Benötigt: ', req.map((r, i) => [i ? ', ' : '', h('span', { class: r.ok ? '' : 'miss', text: r.label })])));
    if (l.minPlaytime) kids.push(h('div', { class: 'req', text: `Mindestens ${Math.round(l.minPlaytime / 60)} Std. in der Stadt` }));
    if (l.record) kids.push(h('div', { class: 'req', text: 'Prüfung des Führungszeugnisses' }));
    if (valid && l.carried === false) kids.push(h('div', { class: 'req miss', text: 'Nicht bei dir – Ersatz möglich.' }));
    if (!atDesk) return h('div', { class: 'card' + (valid ? ' valid' : '') }, kids);
    const acts = [];
    if (l.issuerOnly) {
      acts.push(h('span', { class: 'small', text: 'Nur durch befugte Beamte (z. B. Sheriff).' }));
    } else if (valid && !l.renewable) {
      if (l.carried === false) acts.push(btn(`Ersatz (${money(Math.max(100, Math.round(l.fee * 0.25)))})`, () => run(U.call('licenseReplace', l.key), 'Ersatz ausgestellt.'), 'ghost'));
    } else if (valid && l.renewable) {
      acts.push(btn(`Verlängern (${money(l.renewFee)})`, () => run(U.call('licenseBuy', l.key), 'Verlängert.')));
    } else if (l.quiz && !l.quizPassed) {
      acts.push(btn(l.quizCooldown > 0 ? `Prüfung in ${U.fmtMin(l.quizCooldown)}` : `Prüfung: ${l.quiz}`, () => startQuiz(l.key), null,
        l.quizCooldown > 0 ? { disabled: true } : null));
    } else {
      acts.push(btn(`Beantragen (${money(l.fee)})`, () => run(U.call('licenseBuy', l.key), 'Ausgestellt.')));
    }
    kids.push(h('div', { class: 'actions' }, acts));
    return h('div', { class: 'card' + (valid ? ' valid' : '') }, kids);
  }

  function viewLicenses() {
    const list = U.arr(S.data.licenses);
    return [panel(h('h2', { text: 'Scheine & Ausweise' }),
      h('div', { class: 'note', text: 'Scheine gelten nur für dich. Kontrollen prüfen Siegel, Inhaber und Register – geliehene, ersetzte oder gefälschte Scheine fallen auf.' }),
      h('div', { class: 'cards' }, list.map((l) => licenseCard(l, true))))];
  }

  // Pruefung --------------------------------------------------------------------
  let quizTimer = null;
  async function startQuiz(key) {
    const r = await U.call('quizStart', key);
    if (!r || !r.ok) {
      const ex = U.obj(r && r.extra);
      const msg = r && r.data === 'missing_requirement' && ex.label ? `Zuerst benötigt: ${ex.label}.` : U.reason(r && r.data);
      return U.toast(msg, 'error');
    }
    S.quiz = Object.assign({}, r.data, { answers: [], started: Date.now() });
    clearInterval(quizTimer);
    quizTimer = setInterval(() => {
      if (!S.quiz) { clearInterval(quizTimer); return; }
      const el = document.getElementById('quiz-time');
      const rest = Math.max(0, Math.round(S.quiz.seconds - (Date.now() - S.quiz.started) / 1000));
      if (el) el.textContent = U.fmtMin(rest);
      if (rest <= 0) { clearInterval(quizTimer); submitQuiz(); }
    }, 1000);
    render();
  }
  async function submitQuiz() {
    const q = S.quiz;
    if (!q) return;
    clearInterval(quizTimer);
    const answers = U.arr(q.questions).map((_, i) => q.answers[i] || 0);
    S.quiz = null;
    const r = await U.call('quizSubmit', answers);
    if (!r || !r.ok) { U.toast(U.reason(r && r.data), 'error'); return render(); }
    const res = r.data;
    if (!res.passed) {
      U.toast(`Nicht bestanden (${res.correct}/${res.total}). Neuer Versuch in ${res.cooldown} Min.`, 'error');
      const o = await U.call('open');
      if (o && o.ok && S.view === 'desk') S.data = o.data;
      return render();
    }
    U.toast(`Bestanden (${res.correct}/${res.total})!`, 'success');
    const lic = U.arr(S.data.licenses).find((l) => l.key === q.key);
    if (lic && await U.confirm(lic.label, `Prüfung bestanden. ${lic.label} jetzt für ${money(lic.fee)} ausstellen lassen?`, 'Beantragen')) {
      await run(U.call('licenseBuy', q.key), 'Ausgestellt.');
    } else {
      const o = await U.call('open');
      if (o && o.ok && S.view === 'desk') S.data = o.data;
    }
    render();
  }
  function viewQuiz() {
    const q = S.quiz;
    const qs = U.arr(q.questions).map((item, i) => h('div', { class: 'q' },
      h('div', { class: 'qt', text: `${i + 1}. ${item.q}` }),
      h('div', { class: 'opts' }, U.arr(item.a).map((a, j) => h('button', {
        class: 'rm-btn ghost opt' + (q.answers[i] === j + 1 ? ' sel' : ''), type: 'button', text: a,
        'aria-pressed': q.answers[i] === j + 1 ? 'true' : 'false',
        onclick: () => { q.answers[i] = j + 1; render(); },
      })))));
    const done = U.arr(q.questions).every((_, i) => q.answers[i]);
    return panel(h('h2', { text: q.label }),
      kv([['Bestehen ab', `${q.pass} von ${U.arr(q.questions).length} richtig`], ['Zeit', h('span', { id: 'quiz-time', class: 'timer', text: U.fmtMin(q.seconds) })]]),
      h('div', { class: 'quiz' }, qs),
      h('div', { class: 'actions' },
        btn('Abgeben', submitQuiz, null, done ? null : { disabled: true }),
        btn('Abbrechen', () => { clearInterval(quizTimer); S.quiz = null; render(); }, 'ghost')));
  }

  // Verleih ---------------------------------------------------------------------
  function viewRentals() {
    const R = U.obj(S.data.rentals);
    const hours = {};
    const items = U.arr(R.items).map((it) => {
      hours[it.kind] = hours[it.kind] || 1;
      const sum = h('span', { class: 'small' });
      const upd = () => { sum.textContent = `Miete ${money(it.hourly * hours[it.kind])} + Kaution ${money(it.deposit)}`; };
      upd();
      return h('tr', null,
        h('td', null, h('div', { text: it.label }), h('div', { class: 'small', text: `${money(it.hourly)}/Std. · Verspätung ${money(it.lateFee)}/Std.` })),
        h('td', null, U.num(1, (v) => { hours[it.kind] = Math.max(1, Math.min(it.maxHours, Math.round(Number(v) || 1))); upd(); },
          { min: 1, max: it.maxHours, step: 1, style: 'width:64px', 'aria-label': 'Stunden' })),
        h('td', null, sum),
        h('td', { class: 'td-right' }, btn('Mieten', () => run(U.call('rent', it.kind, hours[it.kind]), it.vehicle ? 'Karren wird bereitgestellt …' : 'Gemietet.'))));
    });
    const mine = U.arr(R.mine).map((r) => h('tr', null,
      h('td', { text: `${r.label} (Nr. ${r.id})` }),
      h('td', null, r.status === 'active' ? `bis ${clock(r.due)}` : badge(r.status, 'warn')),
      h('td', null, r.lateFee > 0 ? h('span', { class: 'neg', text: `Verspätung ${money(r.lateFee)}` }) : `Kaution ${money(r.deposit)}`),
      h('td', { class: 'td-right' }, r.status === 'active' ? btn('Zurückgeben', () => run(U.call('rentalReturn', r.id), 'Zurückgegeben.')) : null)));
    return [
      panel(h('h2', { text: 'Geräteverleih' }), table(['Gerät', 'Stunden', 'Kosten', ''], items, 'Hier wird nichts verliehen.'),
        h('div', { class: 'note', text: `Leihgut ist nicht übertragbar. Nach ${R.grace} Min. Kulanz kostet jede angefangene Stunde Verspätung extra; nach ${R.forfeitHours} Std. verfällt die Kaution und das Gerät wird eingezogen.` })),
      side(h('h2', { text: 'Deine Mieten' }), table(['Gerät', 'Frist', 'Stand', ''], mine, 'Keine offenen Mieten.'),
        h('div', { class: 'small', text: `Höchstens ${R.max} Geräte gleichzeitig. Rückgabe an jedem Meldeamt (Karren: am Stellplatz).` })),
    ];
  }

  // Auftraege -------------------------------------------------------------------
  function viewTasks() {
    const T = U.obj(S.data.tasks);
    const cur = T.current;
    const labor = U.arr(T.labor).map((t) => h('tr', null,
      h('td', null, h('div', { text: t.label }), t.stamps ? h('div', { class: 'small', text: 'Mit etwas Glück findet sich eine Briefmarke.' }) : null),
      h('td', { text: `${t.steps} Schritte` }), h('td', { text: money(t.pay) }),
      h('td', { class: 'td-right' }, btn('Annehmen', () => run(U.call('laborTake', t.key), 'Auftrag angenommen – folge der Markierung.'), null, cur ? { disabled: true } : null))));
    return [
      panel(h('h2', { text: 'Tagelöhner' }), table(['Auftrag', 'Umfang', 'Lohn', ''], labor, 'Hier gibt es keine Aufträge.'),
        h('h3', { text: 'Botengang' }),
        h('p', { class: 'small', text: 'Ein versiegelter Umschlag muss persönlich und rechtzeitig zugestellt werden. Zu spät gibt es nur den halben Lohn.' }),
        h('div', { class: 'actions' }, btn('Botengang übernehmen', () => run(U.call('errandTake'), 'Umschlag erhalten – folge der Markierung.'), null, cur ? { disabled: true } : null)),
        h('div', { class: 'note', text: 'Der Lohn kommt aus der Stadtkasse und wird bei Annahme zurückgelegt.' })),
      side(h('h2', { text: 'Stand' }),
        kv([['Stadtkasse', money(T.treasury)], ['Tagelohn frei', money(T.laborRoom)], ['Botenlohn frei', money(T.errandRoom)],
          ['Aufträge/Std.', String(T.laborLeft)], ['Botengänge/Std.', String(T.errandLeft)]]),
        cur ? h('div', null, h('h3', { text: 'Aktueller Auftrag' }), h('p', { text: cur.label }),
          cur.kind === 'labor' ? h('p', { class: 'small', text: `Schritt ${cur.step} von ${cur.total}` }) : h('p', { class: 'small', text: `Frist: ${clock(cur.expires)}` }),
          btn('Abbrechen', async () => { const r = await U.act(U.call('taskCancel'), 'Abgebrochen.'); if (r.ok) { const o = await U.call('open'); if (o.ok) { S.data = o.data; render(); } } }, 'ghost'))
          : h('div', { class: 'rm-empty', text: 'Kein laufender Auftrag.' })),
    ];
  }

  // Amt (Meldebeamte, Sheriffs, Kontrolle) ----------------------------------------
  function viewOffice() {
    const o = U.obj(S.data.office);
    const issuable = U.arr(S.data.licenses).filter((l) => (l.issuerOnly ? o.weapon : o.clerk));
    return officePanels(o, issuable);
  }
  function officePanels(o, issuable) {
    let pick = issuable.length ? issuable[0].key : null;
    const out = [];
    if (issuable.length) {
      out.push(panel(h('h2', { text: 'Schein ausstellen' }),
        h('p', { class: 'small', text: 'Die nächste Person in Reichweite muss zustimmen und zahlt die Gebühr. Voraussetzungen und Führungszeugnis prüft das Amt.' }),
        h('div', { class: 'form' },
          U.field('Schein', U.sel(issuable.map((l) => ({ value: l.key, label: `${l.label} (${money(l.fee)})` })), pick, (v) => { pick = v; })),
          h('div', { class: 'actions' }, btn('An nächste Person ausstellen', async () => {
            const sid = await closest();
            if (!sid || !pick) return;
            const r = await U.callT(60000, 'issueTo', sid, pick);
            if (r && r.ok) U.toast(`${r.data.label} für ${r.data.name} ausgestellt.`, 'success');
            else {
              const ex = U.obj(r && r.extra);
              U.toast(r && r.data === 'missing_requirement' && ex.label ? `Es fehlt: ${ex.label}.` : U.reason(r && r.data), 'error');
            }
          })))));
    }
    if (o.inspect) {
      const res = S.inspect;
      const rows = res ? U.arr(res.docs).map((d) => h('tr', null,
        h('td', null, h('div', { text: d.label }), h('div', { class: 'small', text: d.serial || '' })),
        h('td', null, stb(DOC, d.status)),
        h('td', null, d.holderMatches ? badge('Inhaber passt', 'ok') : badge(`fremd: ${d.holder || '?'}`, 'err')),
        h('td', { class: 'small', text: `${d.issuer || '–'} · bis ${dateOnly(d.validUntil)} · ${d.registry || ''}` }))) : [];
      out.push(side(h('h2', { text: 'Kontrolle' }),
        h('div', { class: 'actions' }, btn('Nächste Person kontrollieren', async () => {
          const sid = await closest();
          if (!sid) return;
          const r = await U.callT(60000, 'inspect', sid);
          if (!r || !r.ok) return U.toast(U.reason(r && r.data), 'error');
          S.inspect = r.data;
          render();
        })),
        res ? h('div', null, h('h3', { text: res.name }), table(['Schein', 'Siegel', 'Inhaber', 'Details'], rows, 'Keine Scheine vorgezeigt.'),
          h('div', { class: 'small', text: 'Einziehen über das Dienstbuch (rm_law).' })) : h('div', { class: 'rm-empty', text: 'Noch keine Kontrolle.' })));
    }
    return out.length ? out : [panel(h('div', { class: 'rm-empty', text: 'Keine Amtshandlungen verfügbar.' }))];
  }

  // ---------------------------------------------------------------------------
  // Eigene Papiere & Amt (Befehle)
  // ---------------------------------------------------------------------------
  function renderPapers() {
    setFrame('medium');
    setHead('Meine Papiere', [badge(S.data.name || '')]);
    setTabs([]);
    fill(panel(h('div', { class: 'cards' }, U.arr(S.data.licenses).map((l) => licenseCard(l, false)))));
  }
  function renderOfficeTools() {
    setFrame('medium');
    setHead('Amtshandlungen', [badge(S.data.name || '')]);
    setTabs([]);
    fill(officePanels(U.obj(S.data.office), U.arr(S.data.issuable)));
  }

  // ---------------------------------------------------------------------------
  // Pacht: Bienenstock & Kraeuterbeet
  // ---------------------------------------------------------------------------
  async function plotAct(name, ...args) {
    const r = await U.act(U.call(name, ...args));
    if (r.ok && r.data && r.data.id && S.view === 'plot') { S.data = r.data; render(); }
  }
  function renderPlot() {
    const p = S.data;
    setFrame('medium');
    setHead(p.label, [badge(p.kind === 'hive' ? 'Bienenstock' : 'Kräuterbeet'), badge(SEASON[p.season] || p.season || ''),
      p.leased ? badge(p.mine ? 'deine Pacht' : `verpachtet: ${p.holder || ''}`, p.mine ? 'ok' : 'warn') : badge('frei')]);
    setTabs([]);
    const leaseBox = [h('h3', { text: 'Pacht' }), kv([['Pacht', `${money(p.rent)} / Woche`], p.leased ? ['Bis', fmtDate(p.leasedUntil)] : null]),
      (!p.leased || p.mine) ? h('div', { class: 'actions' },
        btn(p.mine ? 'Eine Woche verlängern' : 'Pachten', () => plotAct('plotLease', p.id)),
        p.mine ? btn('Pacht aufgeben', async () => { if (await U.confirm('Pacht aufgeben', 'Bestand und Pflanzen gehen verloren.', 'Aufgeben', true)) plotAct('plotRelease', p.id); }, 'ghost danger') : null)
        : h('div', { class: 'small', text: 'Diese Fläche ist verpachtet.' })];
    let main;
    if (p.kind === 'hive') {
      const pct = Math.round((Number(p.stock) / Math.max(1, Number(p.maxStock))) * 100);
      main = [h('h2', { text: 'Bienenvolk' }),
        kv([['Zustand', `${p.health} %`], ['Honig', `${p.stock} / ${p.maxStock}`], ['Ertrag', `${p.rate} je Std.`], ['Wetter', `${WEATHER[String(p.weather || '').toLowerCase()] || p.weather || '–'}, ${p.temp ?? '–'} °C`]]),
        h('div', { class: 'meter' }, h('div', { style: `width:${pct}%` })),
        p.mine ? h('div', { class: 'actions' },
          btn(p.tendIn > 0 ? `Pflegen (in ${U.fmtMin(p.tendIn)})` : 'Pflegen', () => hideRun('hiveTend', 'Gepflegt.', p.id), null, p.tendIn > 0 ? { disabled: true } : null),
          btn('Honig ernten', () => hideRun('hiveHarvest', null, p.id), null, Number(p.stock) >= 1 ? null : { disabled: true })) : null,
        h('div', { class: 'note', text: 'Wärme, trockenes Wetter und Sommer füllen die Waben. Ungepflegte Völker werden schwach.' })];
    } else {
      let pick = (U.arr(p.plants).find((x) => x.inSeason && x.have > 0) || {}).key || null;
      main = [h('h2', { text: 'Beet' }),
        kv([['Zustand', stb(PLANT, p.state)], p.plantLabel ? ['Pflanze', p.plantLabel] : null, p.state === 'growing' ? ['Reif in', left(p.readyAt)] : null,
          p.state === 'growing' ? ['Gegossen', p.watered ? 'ja' : 'nein'] : null]),
        p.mine && (p.state === 'empty' || p.state === 'withered') ? h('div', { class: 'form' },
          U.field('Steckling (1 Stück der Pflanze)', U.sel(U.arr(p.plants).map((x) => ({ value: x.key, label: `${x.label} – ${x.inSeason ? x.growHours + ' Std.' : 'nicht jetzt'} – ${x.have} dabei` })), pick, (v) => { pick = v; })),
          h('div', { class: 'actions' },
            p.state === 'withered' ? btn('Beet räumen', () => plotAct('bedHarvest', p.id), 'ghost') : null,
            btn('Pflanzen', () => pick && hideRun('bedPlant', 'Gepflanzt.', p.id, pick)))) : null,
        p.mine && p.state === 'growing' && !p.watered ? h('div', { class: 'actions' },
          btn('Gießen', () => hideRun('bedWater', 'Gegossen.', p.id), null, p.hasCan ? null : { disabled: true, title: 'Gießkanne nötig' })) : null,
        p.mine && p.state === 'ready' ? h('div', { class: 'actions' }, btn('Ernten', () => hideRun('bedHarvest', null, p.id))) : null];
    }
    const recipes = U.arr(p.recipes).map((r) => h('tr', null,
      h('td', null, h('div', { text: r.label }), h('div', { class: 'small', text: `ergibt ${r.count}× ${r.output}` })),
      h('td', { class: 'small', text: U.arr(r.inputs).map((i) => `${i.need}× ${i.label} (${i.have})`).join(', ') }),
      h('td', { class: 'td-right' }, btn('Herstellen', () => hideRun('craft', 'Hergestellt.', p.id, r.key), null, r.can ? null : { disabled: true }))));
    fill(panel(...main), side(...leaseBox, p.mine ? h('div', null, h('h3', { text: 'Verarbeitung' }), table(['Rezept', 'Zutaten', ''], recipes)) : null));
  }

  // ---------------------------------------------------------------------------
  // Sammlerhaendler
  // ---------------------------------------------------------------------------
  async function dealerAct(promise, okMsg) {
    const r = await U.act(promise, okMsg);
    if (r.ok && r.data && r.data.dealer && S.view === 'dealer') { S.data = r.data; render(); }
  }
  function renderDealer() {
    const d = S.data;
    setFrame('');
    setHead(U.obj(d.dealer).label || 'Händler', [badge(`Heute noch ${money(d.room)} von ${money(d.cap)}`)]);
    setTabs([]);
    const rows = U.arr(d.items).map((it) => h('tr', null,
      h('td', { text: it.label }), h('td', { text: `${it.count}×` }), h('td', { text: money(it.price) }),
      h('td', { class: 'td-right' },
        btn('1 verkaufen', () => dealerAct(U.call('dealerSell', d.dealer.id, it.item, 1))),
        it.count > 1 ? btn('Alle', () => dealerAct(U.call('dealerSell', d.dealer.id, it.item, it.count)), 'ghost') : null,
        d.auction ? btn('Auktion', async () => {
          const v = await U.prompt('An das Auktionshaus', `Startpreis in $ (${money(d.auctionMin)} – ${money(d.auctionMax)})`, '', { type: 'number', min: '1', step: '0.01' });
          if (v === null) return;
          dealerAct(U.call('consign', d.dealer.id, it.item, Math.round(Number(v) * 100)));
        }, 'ghost') : null)));
    const sets = U.arr(d.sets).map((s) => h('div', { class: 'set' },
      h('div', null, h('strong', { text: s.label }), ' ', badge(`Wert ${money(s.value)} (Bonus ${money(s.bonus)})`, s.complete ? 'ok' : '')),
      h('div', { class: 'parts' }, U.arr(s.parts).map((p) => h('span', { class: p.have ? 'have' : '', text: p.label }))),
      s.complete ? btn('Sammlung verkaufen', () => dealerAct(U.call('dealerSellSet', d.dealer.id, s.key), 'Sammlung verkauft.')) : null));
    fill(panel(h('h2', { text: 'Ankauf' }), table(['Stück', 'Anzahl', 'Preis', ''], rows, 'Du hast nichts, was der Händler sucht.')),
      side(h('h2', { text: 'Sammlungen' }), sets));
  }

  // ---------------------------------------------------------------------------
  // Waescherei
  // ---------------------------------------------------------------------------
  function renderLaundry() {
    const d = S.data;
    setFrame('small');
    setHead(U.obj(d.spot).label || 'Wäscherei', []);
    setTabs([]);
    const services = U.arr(d.services);
    let svc = services.length ? services[0].key : null;
    let price = services.length ? services[0].min : null;
    let color = U.arr(d.colors)[0] || null;
    const priceBox = h('div');
    const colorBox = h('div');
    const draw = () => {
      const s = services.find((x) => x.key === svc) || {};
      priceBox.replaceChildren(U.field(`Preis (${money(s.min)} – ${money(s.max)})`, U.moneyInp(price, (v) => { price = v; })));
      colorBox.replaceChildren(...(svc === 'dye' ? [U.field('Farbe', U.sel(U.arr(d.colors).map((c) => ({ value: c, label: c })), color, (v) => { color = v; }))] : []));
    };
    draw();
    fill(panel(h('div', { class: 'form' },
      U.field('Dienst', U.sel(services.map((s) => ({ value: s.key, label: s.label })), svc, (v) => { svc = v; const s = services.find((x) => x.key === v); price = s ? s.min : null; draw(); })),
      priceBox, colorBox,
      h('div', { class: 'actions' }, btn('Der nächsten Person anbieten', async () => {
        const sid = await closest();
        if (!sid || !svc || !price) return;
        hideRun('laundryOffer', null, d.spot.id, sid, svc, price, svc === 'dye' ? color : false);
      })),
      h('div', { class: 'note', text: 'Die Kundschaft stimmt zu und zahlt vorab. Bricht die Arbeit ab, bekommt sie ihr Geld zurück.' }))));
  }

  // ---------------------------------------------------------------------------
  // Stadtfuehrungen, Trinkgeld, Spende
  // ---------------------------------------------------------------------------
  function renderTours() {
    const d = S.data;
    setFrame('medium');
    setHead('Stadtführungen', [d.licensed ? badge('Guide-Schein gültig', 'ok') : badge('kein gültiger Guide-Schein', 'err')]);
    setTabs([]);
    const rows = U.arr(d.tours).map((t) => h('tr', null,
      h('td', null, h('div', { text: t.label }), h('div', { class: 'small', text: `${t.cityLabel} · ${t.stops} Stationen${t.night ? ' · nur nachts' : ''}` })),
      h('td', null, t.here ? badge('Startpunkt hier', 'ok') : badge('anderer Startpunkt')),
      h('td', { class: 'td-right' }, btn('Führung starten', () => hideRun('tourStart', 'Führung beginnt.', t.key), null,
        (!t.here || !d.licensed || !t.nightOk || d.active) ? { disabled: true } : null))));
    fill(panel(h('h2', { text: 'Touren' }), table(['Tour', 'Ort', ''], rows),
      d.active ? h('div', { class: 'actions' }, btn('Laufende Führung beenden', () => hideRun('tourStop', 'Führung beendet.'), 'ghost danger')) : null,
      h('div', { class: 'note', text: `Gäste in der Nähe werden gefragt. Erzählpunkte zählen nur mit der Gruppe. Geistertouren ${d.nightFrom}–${d.nightTo} Uhr. Die Stadt zahlt einen Bonus je Gast, Trinkgeld geben die Gäste selbst.` })));
  }
  function amountView(title, sub, max, onSend) {
    setFrame('small');
    setHead(title, sub ? [badge(sub)] : []);
    setTabs([]);
    let amount = null;
    fill(panel(h('div', { class: 'form' },
      U.field(`Betrag (höchstens ${money(max)})`, U.moneyInp(null, (v) => { amount = v; })),
      h('div', { class: 'actions' },
        btn('Geben', async () => {
          if (!amount || amount < 1 || amount > max) return U.toast(U.reason('invalid_amount'), 'error');
          const r = await U.act(onSend(amount), 'Danke!');
          if (r.ok) close();
        }),
        btn('Nichts geben', close, 'ghost')))));
  }
  function renderTip() { const d = S.data; amountView('Trinkgeld', `${d.guide} · ${d.label}`, Number(d.max) || 0, (a) => U.call('tourTip', a)); }
  function renderDonate() { const d = S.data; amountView('In den Hut', d.name, Number(d.max) || 0, (a) => U.call('donate', d.busker, a)); }

  // ---------------------------------------------------------------------------
  // Verteiler
  // ---------------------------------------------------------------------------
  function render() {
    if (!S.data) return;
    const views = { desk: renderDesk, papers: renderPapers, office: renderOfficeTools, plot: renderPlot, dealer: renderDealer,
      laundry: renderLaundry, tours: renderTours, tip: renderTip, donate: renderDonate };
    const fn = views[S.view];
    if (fn) fn();
  }

  const VIEWS = ['desk', 'papers', 'office', 'plot', 'dealer', 'laundry', 'tours', 'tip', 'donate'];
  function open(view, data) {
    if (!VIEWS.includes(view)) return;
    S.view = view;
    S.data = data || {};
    S.quiz = null;
    S.inspect = null;
    S.busy = false;
    if (view === 'desk') S.tab = 'licenses';
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  // ---------------------------------------------------------------------------
  // Anzeigen ohne Fokus
  // ---------------------------------------------------------------------------
  let pgTimer = null;
  function progressShow(d) {
    const total = Math.max(1, Number(d.seconds) || 1) * 1000;
    const start = Date.now();
    $('pg-label').textContent = d.label || 'Tätigkeit';
    $('pg-hint').textContent = d.passive ? 'Bitte stillhalten …' : (d.open ? '[X] Beenden' : '[X] Abbrechen');
    const bar = $('pg-fill');
    clearInterval(pgTimer);
    const tick = () => { bar.style.width = Math.min(100, ((Date.now() - start) * 100) / total) + '%'; };
    tick();
    pgTimer = setInterval(tick, 100);
    $('progress').classList.remove('rm-hidden');
  }
  function progressHide() {
    clearInterval(pgTimer);
    pgTimer = null;
    $('progress').classList.add('rm-hidden');
  }
  let tcTimer = null;
  function tourText(d) {
    if (!d) return;
    $('tc-step').textContent = `${d.label || 'Führung'} · Station ${d.step} von ${d.total}`;
    $('tc-title').textContent = d.title || '';
    $('tc-text').textContent = d.text || '';
    $('tourcard').classList.remove('rm-hidden');
    clearTimeout(tcTimer);
    tcTimer = setTimeout(() => $('tourcard').classList.add('rm-hidden'), 25000);
  }
  let trackerTask = null;
  let trackerTour = null;
  function drawTracker() {
    const el = $('tracker');
    if (trackerTask) {
      $('tr-title').textContent = trackerTask.label || 'Auftrag';
      $('tr-line').textContent = trackerTask.kind === 'labor'
        ? `Schritt ${trackerTask.step} von ${trackerTask.total}: ${(U.arr(trackerTask.steps)[trackerTask.step - 1] || {}).label || ''} · ${money(trackerTask.pay)}`
        : `Frist ${clock(trackerTask.expires)} · ${money(trackerTask.pay)}`;
    } else if (trackerTour) {
      $('tr-title').textContent = trackerTour.label || 'Führung';
      $('tr-line').textContent = `Station ${trackerTour.step} von ${trackerTour.total}${trackerTour.next ? ': ' + trackerTour.next : ''}`;
    } else {
      el.classList.add('rm-hidden');
      return;
    }
    el.classList.remove('rm-hidden');
  }

  // ---------------------------------------------------------------------------
  // Tastatur & Nachrichten
  // ---------------------------------------------------------------------------
  U.installKeys({
    isOpen: () => S.view !== null,
    close,
    onKey: (e, typing) => {
      if (S.view !== 'desk' || typing || S.quiz || !/^[1-9]$/.test(e.key)) return;
      const t = deskTabs()[Number(e.key) - 1];
      if (t) { e.preventDefault(); S.tab = t.id; render(); }
    },
  });

  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
    tourText: (m) => tourText(m.data),
    tourInfo: (m) => { trackerTour = m.data || null; drawTracker(); },
    task: (m) => { trackerTask = m.data || null; drawTracker(); },
  });
})();
