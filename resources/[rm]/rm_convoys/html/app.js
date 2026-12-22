/*
  rm_convoys :: app.js
  Ansicht 'convoy' mit den Reitern Treckbüro, Mein Treck, Hehler und Treckbuch.
  Lohn, Ladung und Fortschritt kommen vom Server; die Anzeige hier ist nur eine Vorschau. Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_desk: 'Ihr steht an keinem Treckbüro.', invalid_route: 'Diese Route beginnt nicht hier.', invalid_minutes: 'Ungültige Abfahrtszeit.',
    not_on_duty: 'Erst in den Dienst gehen.', already_in_convoy: 'Ihr seid schon in einem Treck.', already_leading: 'Ihr führt schon einen Treck.',
    db_error: 'Das Treckbuch ist gerade nicht erreichbar.', convoy_not_forming: 'Dieser Treck nimmt niemanden mehr auf.', invalid_role: 'Ungültige Rolle.',
    not_at_muster: 'Ihr müsst am Sammelplatz des Trecks sein.', convoy_full: 'Der Treck ist voll.', no_wagon: 'Ihr lenkt keinen Wagen.',
    not_driver: 'Ihr müsst auf dem Kutschbock sitzen.', not_own_wagon: 'Nur mit dem eigenen Wagen aus dem Stall.', wagon_in_convoy: 'Dieser Wagen fährt schon mit.',
    not_in_convoy: 'Ihr seid in keinem Treck.', not_leader: 'Nur der Treckführer kann das.', too_early: 'Die Abfahrtszeit ist noch nicht erreicht.',
    not_enough_wagons: 'Es sind zu wenige Wagen am Sammelplatz.', not_at_fence: 'Hier ist niemand.', no_stolen_goods: 'Ihr habt nichts, was ihn interessiert.',
    daily_cap: 'Für heute nimmt er nichts mehr.', item_changed: 'Das Inventar hat sich verändert.', payment_failed: 'Zahlung fehlgeschlagen – Ware zurück.',
    invalid_amount: 'Ungültige Menge.', jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.', cancelled: 'Abgebrochen.', moved: 'Abgebrochen: Ihr habt Euch bewegt.',
  });

  const DROP = { left: 'ausgestiegen', stray: 'zurückgefallen', broken: 'Achsbruch nicht behoben', wagon_lost: 'Wagen verloren', disconnected: 'Verbindung verloren',
    timeout: 'Zeit überschritten', not_at_muster: 'nicht am Sammelplatz', failed: 'gescheitert', disbanded: 'abgesagt', leader_left: 'Führer fort' };

  const S = { view: null, data: null, busy: false, tab: 'board', route: '', minutes: null, sell: 1, history: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));

  function hide() {
    S.view = null;
    S.data = null;
    S.prog = null;
    U.closeModal(null);
    progressEl.classList.add('rm-hidden');
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    if (S.prog) U.post('cv:cancel', {});
    hide();
    U.post('cv:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  const progLabel = h('div', { class: 'pg-label' });
  const progFill = h('div', { class: 'pg-fill' });
  const progressEl = h('div', { class: 'progress-ov rm-parchment rm-hidden' }, progLabel, h('div', { class: 'pg-track' }, progFill),
    h('div', { class: 'row-inline', style: 'justify-content:center;margin-top:6px' }, btn('Abbrechen', () => U.post('cv:cancel', {}), 'ghost')));
  frame.appendChild(progressEl);
  function showProgress(p) {
    S.prog = { ends: Date.now() + p.seconds * 1000, total: p.seconds * 1000 };
    progLabel.textContent = p.label;
    progressEl.classList.remove('rm-hidden');
    const tick = () => {
      if (!S.prog) return;
      const left = Math.max(0, S.prog.ends - Date.now());
      progFill.style.width = `${100 - (left / S.prog.total) * 100}%`;
      if (left > 0) requestAnimationFrame(tick);
    };
    tick();
  }
  function endProgress() { S.prog = null; progressEl.classList.add('rm-hidden'); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) {
      if (r.data.view) S.data = r.data.view;
      const res = r.data.result;
      if (res) U.toast([res.label, res.amount ? U.money(res.amount) : null].filter(Boolean).join(' · '), 'success');
      else if (okMsg) U.toast(okMsg, 'success');
      render();
    }
    return r;
  }

  function tabs() {
    const d = S.data;
    const list = [['board', 'Treckbüro']];
    if (d.mine) list.push(['trek', 'Mein Treck']);
    if (d.fence) list.push(['fence', d.fence.label]);
    list.push(['history', 'Treckbuch']);
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); if (k === 'history' && !S.history) loadHistory(); },
    })));
  }

  // ---------------------------------------------------------------------------
  // Treckbüro: planen und beitreten
  // ---------------------------------------------------------------------------
  function convoyCard(c, canJoin) {
    const d = S.data;
    const wagons = U.arr(c.members).filter((m) => m.role === 'wagon' && !m.dropped).length;
    const riders = U.arr(c.members).filter((m) => m.role === 'rider' && !m.dropped).length;
    return h('div', { class: 'trek-card' },
      h('h3', null, c.label, ' ', badge(c.statusLabel, c.status === 'moving' ? 'ok' : c.status === 'forming' ? 'warn' : null)),
      h('div', { class: 'small', text: `Führer: ${c.leader} · ${wagons} Wagen · ${riders} Begleiter · ${U.money(c.perCrate)} je Kiste · mind. ${c.minMinutes} Min.` }),
      c.status === 'forming' ? h('div', { class: 'small', text: `Abfahrt frühestens ${U.fmtDate(c.departAt)}` }) : null,
      canJoin && c.status === 'forming' ? h('div', { class: 'actions' },
        d.wagon ? btn(`Mit Wagen (${d.wagon.crates} Kisten)`, () => run(U.call('join', c.id, 'wagon')), '', d.wagon.busy ? { disabled: true } : {}) : null,
        btn('Als Begleitreiter', () => run(U.call('join', c.id, 'rider')), 'ghost')) : null);
  }

  function renderBoard() {
    const d = S.data;
    const o = d.office;
    const left = [h('h2', { text: o ? o.label : 'Trecks' })];
    if (o && o.atDesk && d.caps.lead) {
      const routes = U.arr(d.routes);
      if (!S.route && routes.length) S.route = routes[0].id;
      const r = routes.find((x) => x.id === S.route);
      left.push(h('h3', { text: 'Treck planen' }), routes.length ? h('div', { class: 'form' },
        U.field('Route', U.sel(routes.map((x) => ({ value: x.id, label: `${x.label} (mind. ${x.minMinutes} Min.)` })), S.route, (v) => { S.route = v; render(); })),
        r ? h('div', { class: 'small', text: `${r.waypoints} Wegpunkte bis ${r.to}, ${U.money(r.perCrate)} je Kiste aus der Kasse der Zielstadt.` }) : null,
        U.field(`Abfahrt in Minuten (${d.forming.min}–${d.forming.max})`, U.num(S.minutes ?? d.forming.default, (v) => { S.minutes = v; },
          { min: String(d.forming.min), max: String(d.forming.max), step: '1', style: 'width:80px' })),
        h('div', { class: 'actions' }, btn('Treck ausschreiben', () => run(U.call('plan', S.route, S.minutes ?? d.forming.default)), '', d.onDuty ? {} : { disabled: true })),
        d.onDuty ? null : h('div', { class: 'small', text: 'Nur im Dienst der Treck-Gesellschaft.' })) : h('p', { class: 'small', text: 'Von hier gehen keine Routen ab.' }));
    }
    const here = U.arr(d.convoys).filter((c) => !o || c.from === o.label);
    left.push(h('h3', { text: 'Trecks' }), here.length ? h('div', null, ...here.map((c) => convoyCard(c, o && o.atMuster && !d.mine))) :
      h('p', { class: 'small', text: 'Gerade ist kein Treck ausgeschrieben.' }));
    if (o && !o.atMuster) left.push(h('div', { class: 'note', text: 'Beitreten geht am Sammelplatz – mit dem eigenen Wagen auf dem Kutschbock oder zu Pferd als Begleitreiter.' }));
    fill(panel(...left), side(h('h2', { text: 'Euer Lohn heute' }), kv([['Verdient', U.money(d.earnedToday)], ['Obergrenze', U.money(d.dailyCap)]]),
      h('div', { class: 'note', text: 'Lohn gibt es erst am Ziel und nach der Mindestfahrzeit. Wer zurückfällt oder aussteigt, verliert seine Ladung.' }),
      d.wagon ? h('div', null, h('h3', { text: 'Euer Wagen' }), kv([['Wagen', d.wagon.label], ['Ladung', `${d.wagon.crates} Kisten`]])) : null));
  }

  // ---------------------------------------------------------------------------
  // Mein Treck
  // ---------------------------------------------------------------------------
  function trail(m, total) {
    const parts = [];
    for (let i = 1; i <= total; i++) {
      if (i > 1) parts.push(h('span', { class: 'seg' }));
      parts.push(h('span', { class: 'dot' + (m.arrived || m.wp > i ? ' done' : '') }));
    }
    return h('div', { class: 'trail', 'aria-label': `Wegpunkt ${Math.min(m.wp, total)} von ${total}` }, ...parts);
  }

  function renderTrek() {
    const d = S.data;
    const c = d.mine;
    const rows = U.arr(c.members).map((m) => h('tr', { class: m.dropped ? 'dropped' : '' },
      h('td', null, h('div', { text: m.name }), h('div', { class: 'small', text: m.role === 'wagon' ? (m.label || 'Wagen') : 'Begleitreiter' })),
      h('td', null, m.role === 'wagon' ? h('span', { class: 'crates', text: `${m.crates}/${m.cap}` }) : h('span', { class: 'small', text: `${c.totalTicks ? Math.round((m.ticks / c.totalTicks) * 100) : 0} % dabei` })),
      h('td', null, m.role === 'wagon' && c.status === 'moving' ? trail(m, c.waypoints) : null),
      h('td', null, m.dropped ? badge(DROP[m.dropped] || m.dropped, 'err') : m.arrived ? badge('am Ziel', 'ok') : m.broken ? badge('Achsbruch', 'err') : m.stray ? badge('fällt zurück', 'warn') : null)));
    const actions = [];
    if (d.isLeader && c.status === 'forming') {
      actions.push(btn(d.now >= c.departAt ? 'Aufbrechen' : `Aufbrechen ab ${U.fmtDate(c.departAt)}`, () => run(U.call('start')), '', d.now >= c.departAt ? {} : { disabled: true }),
        btn('Treck absagen', async () => { if (await U.confirm('Treck absagen', 'Alle Teilnehmer werden ausgetragen.', 'Absagen', true)) run(U.call('leave')); }, 'danger'));
    } else {
      actions.push(btn('Treck verlassen', async () => {
        if (await U.confirm('Treck verlassen', c.status === 'moving' ? 'Unterwegs verfällt die Ladung Eures Wagens und Ihr bekommt keinen Lohn.' : 'Ihr werdet ausgetragen.', 'Verlassen', true)) run(U.call('leave'));
      }, 'danger'));
    }
    fill(panel(h('h2', { text: c.label }),
      kv([['Stand', c.statusLabel], ['Führer', c.leader], ['Von – nach', `${c.from} – ${c.to}`], ['Unterwegs seit', c.startedAt ? U.fmtDate(c.startedAt) : '–'],
        ['Mindestfahrzeit', `${c.minMinutes} Min.`], ['Lohn', `${U.money(c.perCrate)} je Kiste`]]),
      h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['Teilnehmer', 'Ladung', 'Weg', ''].map((t) => h('th', { text: t })))), h('tbody', null, ...rows)),
      h('div', { class: 'actions' }, ...actions)),
    side(h('h2', { text: 'Tagebuch' }), U.arr(c.events).length ? h('div', null, ...U.arr(c.events).map((e) => h('div', { class: 'ev' },
      h('span', { class: 'when', text: U.fmtDate(e.at) }), h('span', { text: e.text })))) : h('p', { class: 'small', text: 'Noch nichts geschehen.' }),
    h('div', { class: 'note', text: 'Achsbruch: ein Mitglied mit Wagenrad hält [G] am Wagen. Furt: Begleitreiter an die Wagen. Hinterhalt: verteidigt die Fahrer.' })));
  }

  // ---------------------------------------------------------------------------
  // Hehler
  // ---------------------------------------------------------------------------
  function renderFence() {
    const f = S.data.fence;
    const max = Math.min(f.have, f.left);
    fill(panel(h('h2', { text: f.label }),
      h('p', { text: 'Ein Mann mit tiefem Hut mustert Euch. „Siedlerkisten? Ich frag nicht, woher.“' }),
      kv([['Dabei', `${f.have} Kiste(n)`], ['Preis', `${U.money(f.price)} je Kiste`], ['Heute noch', `${f.left} von ${f.daily}`]]),
      max > 0 ? h('div', { class: 'row-inline' }, U.num(Math.min(S.sell, max), (v) => { S.sell = Math.max(1, Math.min(max, Math.round(Number(v) || 1))); },
        { min: '1', max: String(max), step: '1', style: 'width:70px', 'aria-label': 'Anzahl' }),
        btn('Verkaufen', () => run(U.call('fenceSell', Math.min(S.sell, max))))) : h('p', { class: 'small', text: f.have ? 'Für heute nimmt er nichts mehr.' : 'Ihr habt nichts, was ihn interessiert.' })),
    side(h('div', { class: 'note warn', text: 'Gestohlene Ware trägt ihr Kennzeichen. Das Gesetz kann sie bei einer Durchsuchung beschlagnahmen.' })));
  }

  // ---------------------------------------------------------------------------
  // Treckbuch
  // ---------------------------------------------------------------------------
  async function loadHistory() {
    const r = await U.act(U.call('history'), null);
    if (r.ok && S.view) { S.history = r.data; render(); }
  }

  function renderHistory() {
    const list = U.arr(S.history);
    fill(panel(h('h2', { text: 'Treckbuch' }), h('div', { class: 'actions' }, btn('Neu laden', loadHistory, 'ghost')),
      list.length ? h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['Treck', 'Führer', 'Stand', 'Wagen', 'Kisten', 'Lohn', 'Ende'].map((t) => h('th', { text: t })))),
        h('tbody', null, ...list.map((r) => h('tr', null, h('td', { text: r.label }), h('td', { text: r.leader }),
          h('td', null, badge(r.statusLabel, r.status === 'finished' ? 'ok' : r.status === 'aborted' ? 'err' : 'warn')),
          h('td', { text: `${r.arrived}/${r.wagons}` }), h('td', { text: String(r.crates) }), h('td', { class: 'td-right', text: U.money(r.paid) }),
          h('td', { text: r.finished ? U.fmtDate(r.finished) : '–' }))))) : h('p', { class: 'small', text: S.history ? 'Noch keine Trecks.' : 'Lade …' })));
  }

  function render() {
    if (S.view !== 'convoy') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('cv-title').textContent = d.office ? d.office.label : 'Trecks';
    $('cv-sub').replaceChildren(...[
      d.caps && d.caps.lead ? badge(d.onDuty ? 'Treckführer im Dienst' : 'Treckführer (außer Dienst)', d.onDuty ? 'ok' : 'warn') : null,
      d.mine ? badge(`${d.mine.label}: ${d.mine.statusLabel}`, d.mine.status === 'moving' ? 'ok' : 'warn') : null,
    ].filter(Boolean));
    tabs();
    if (S.tab === 'trek') renderTrek();
    else if (S.tab === 'fence') renderFence();
    else if (S.tab === 'history') renderHistory();
    else renderBoard();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.history = null;
    S.sell = 1;
    S.tab = S.data.tab || (S.data.mine ? 'trek' : 'board');
    app.classList.remove('rm-hidden');
    render();
    if (S.tab === 'history') loadHistory();
    setTimeout(() => content.focus(), 0);
  }

  async function refresh() {
    if (!S.view || S.busy) return;
    const r = await U.call('view');
    if (r && r.ok && S.view) { S.data = r.data; render(); }
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    refresh: () => { if (S.tab === 'board' || S.tab === 'trek') refresh(); },
    progress: (m) => showProgress(m.data || {}),
    progressEnd: () => endProgress(),
  });
})();
