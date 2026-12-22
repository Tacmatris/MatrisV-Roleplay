/*
  rm_steamboats :: app.js
  Ansicht 'boats' mit den Reitern Fahrkarten, Anleger, Hafenkontor, Kapitän, Hafenamt und Fahrplan.
  Preise, Zoll und Obergrenzen berechnet der Server; die Anzeige hier ist nur eine Vorschau. Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_counter: 'Ihr steht an keinem Schalter.', not_at_dock: 'Ihr steht an keinem Anleger.', not_at_desk: 'Ihr steht an keinem Hafenkontor.',
    harbor_closed: 'Hier wird nicht gehandelt.', invalid_destination: 'Ungültiges Ziel.', invalid_class: 'Ungültige Klasse.', no_route: 'Keine Verbindung.',
    too_many_tickets: 'Ihr habt schon genug unbenutzte Karten.', document_failed: 'Karte konnte nicht ausgestellt werden.', invalid_slot: 'Dieser Platz im Inventar ist leer.',
    ticket_not_found: 'Karte nicht gefunden.', ticket_forged: 'Diese Karte ist gefälscht.', ticket_invalid: 'Die Karte ist nicht mehr gültig.',
    wrong_pier: 'Die Karte gilt ab einem anderen Anleger.', traveling: 'Ihr seid schon unterwegs.', no_ship: 'Gerade liegt kein Handelsschiff im Hafen.',
    not_offered: 'Das hat das Schiff nicht geladen.', not_wanted: 'Das kauft das Schiff nicht.', sold_out: 'Ausverkauft.', demand_met: 'Das Schiff hat genug davon.',
    limit_reached: 'Ihr habt Eure Menge für dieses Schiff erreicht.', daily_cap: 'Ihr habt heute schon genug ausgeführt.', missing_items: 'Ihr habt die Ware nicht dabei.',
    payment_failed: 'Auszahlung fehlgeschlagen – Ware zurückgegeben.', invalid_amount: 'Ungültige Menge.', duty_out_of_range: 'Zollsatz außerhalb der Grenzen.',
    no_change: 'Der Zollsatz ist schon so.', no_boat: 'Ihr führt keinen Dampfer.', not_aboard: 'Die Person ist nicht an Bord.', declined: 'Abgelehnt.',
    target_insufficient_funds: 'Die Person kann nicht zahlen.', target_too_far: 'Die Person ist zu weit weg.', invalid_target: 'Ungültige Person.',
    jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.',
  });

  const S = { view: null, data: null, busy: false, tab: 'lines', qty: {}, duty: null, book: null, model: '', insp: null, fareTo: '', fareClass: 'deck' };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const bar = (left, total) => h('div', { class: 'bar-mini' }, h('div', { style: `width:${total > 0 ? Math.round((left / total) * 100) : 0}%` }));

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('sb:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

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
    const p = d.pier || {};
    const c = d.caps || {};
    const list = [];
    if (p.atCounter) list.push(['tickets', 'Fahrkarten']);
    if (p.atDock) list.push(['board', 'Anleger']);
    if (p.atDesk) list.push(['harbor', 'Hafenkontor']);
    if (c.captain) list.push(['captain', 'Kapitän']);
    if (c.port && p.atDesk) list.push(['port', 'Hafenamt']);
    list.push(['lines', 'Fahrplan']);
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  function ticketCards(withBoard) {
    const d = S.data;
    const here = d.pier ? d.pier.id : null;
    const list = U.arr(d.tickets);
    if (!list.length) return h('p', { class: 'small', text: 'Ihr habt keine Dampferkarte.' });
    return h('div', { class: 'cards' }, ...list.map((t) => h('div', { class: 'ticket' },
      h('div', { class: 'route', text: `${t.fromLabel} → ${t.toLabel}` }),
      h('div', { class: 'small', text: `${t.classLabel} · ${t.minutes} Min. · gültig bis ${U.fmtDate(t.validUntil)}` }),
      h('div', null, badge(t.statusLabel, t.status === 'valid' ? 'ok' : 'err')),
      withBoard && t.status === 'valid' && t.from === here ? h('div', { class: 'actions' }, btn('An Bord gehen', async () => {
        const r = await run(U.callT(20000, 'board', t.slot));
        if (r.ok) hide();
      })) : null)));
  }

  function renderTickets() {
    const d = S.data;
    const rows = U.arr(d.fares).map((f) => h('tr', null,
      h('td', null, h('div', { text: f.label }), U.arr(f.via).length ? h('div', { class: 'small', text: `über ${f.via.join(', ')}` }) : null),
      h('td', { text: `${f.minutes} Min.` }),
      h('td', null, ...U.arr(f.prices).map((p) => btn(`${p.label} ${U.money(p.price)}`, () => run(U.call('buyTicket', f.id, p.key)), 'ghost')))));
    fill(panel(h('h2', { text: `Dampferkarten ab ${d.pier.label}` }),
      rows.length ? h('table', { class: 'tbl' }, h('thead', null, h('tr', null, h('th', { text: 'Ziel' }), h('th', { text: 'Fahrzeit' }), h('th', { text: 'Kaufen' }))),
        h('tbody', null, ...rows)) : h('p', { class: 'small', text: 'Von hier legt kein Dampfer ab.' })),
    side(h('h2', { text: 'Meine Karten' }), h('div', { class: 'note', text: 'Die Karte gilt einen Tag und ist übertragbar. An Bord geht es am Anleger des Abfahrtsorts.' }), ticketCards(false)));
  }

  function renderBoard() {
    const d = S.data;
    fill(panel(h('h2', { text: d.pier.label }), ticketCards(true)), portsSide());
  }

  // ---------------------------------------------------------------------------
  // Hafenkontor
  // ---------------------------------------------------------------------------
  function portsSide() {
    const ports = U.arr(S.data.ports);
    return side(h('h2', { text: 'Häfen' }), ports.length ? h('ul', { class: 'list' }, ...ports.map((p) => h('li', null,
      h('span', null, h('div', { text: p.label }), h('div', { class: 'small', text: p.ship ? `${p.ship} aus ${p.origin} · bis ${U.fmtDate(p.departsAt)}` : `nächstes Schiff ca. ${U.fmtDate(p.nextAt)}` })),
      badge(`Zoll ${p.duty} %`)))) : h('p', { class: 'small', text: 'Kein Hafenhandel.' }));
  }

  function qtyInput(key, max) {
    return U.num(S.qty[key] ?? 1, (v) => { S.qty[key] = Math.max(1, Math.min(max || 1, Math.round(Number(v) || 1))); }, { min: '1', max: String(Math.max(1, max)), step: '1', 'aria-label': 'Menge' });
  }

  function renderHarbor() {
    const d = S.data;
    const hb = d.harbor;
    if (!hb) return fill(panel(h('h2', { text: 'Hafenkontor' }), h('p', { class: 'small', text: 'Hier wird nicht gehandelt.' })), portsSide());
    if (!hb.ship) {
      return fill(panel(h('h2', { text: 'Hafenkontor' }), h('div', { class: 'note', text: `Kein Handelsschiff im Hafen. Das nächste wird gegen ${U.fmtDate(hb.nextAt)} erwartet.` }),
        kv([['Zollsatz', `${hb.duty} %`], ['Ausfuhr heute noch', U.money(hb.dailyLeft)]])), portsSide());
    }
    const imp = U.arr(hb.imports).map((g) => {
      const max = Math.min(g.left, g.mine);
      const withDuty = Math.round(g.price * (1 + hb.duty / 100));
      return h('tr', null, h('td', null, h('div', { text: g.label }), bar(g.left, g.total)),
        h('td', null, h('div', { text: U.money(g.price) }), h('div', { class: 'small', text: `mit Zoll ${U.money(withDuty)}` })),
        h('td', { text: `${g.left} / ${g.total}` }), h('td', { text: String(Math.max(0, g.mine)) }),
        h('td', null, max > 0 ? h('div', { class: 'row-inline' }, qtyInput('i:' + g.item, max), btn('Kaufen', () => run(U.call('buyImport', g.item, S.qty['i:' + g.item] ?? 1)), 'ghost')) : badge(g.left <= 0 ? 'ausverkauft' : 'Grenze', 'warn')));
    });
    const levyPct = hb.duty * hb.exportFactor;
    const exp = U.arr(hb.exports).map((g) => {
      const max = Math.min(g.left, g.mine, g.have);
      return h('tr', null, h('td', null, h('div', { text: g.label }), bar(g.left, g.total)),
        h('td', null, h('div', { text: U.money(g.price) }), h('div', { class: 'small', text: `nach Abgabe ${U.money(Math.round(g.price * (1 - levyPct / 100)))}` })),
        h('td', { text: `${g.left} / ${g.total}` }), h('td', { text: `${g.have} dabei · ${Math.max(0, g.mine)} frei` }),
        h('td', null, max > 0 ? h('div', { class: 'row-inline' }, qtyInput('e:' + g.item, max), btn('Verkaufen', () => run(U.call('sellExport', g.item, S.qty['e:' + g.item] ?? 1)), 'ghost')) :
          badge(g.have <= 0 ? 'nichts dabei' : g.left <= 0 ? 'gedeckt' : 'Grenze', 'warn')));
    });
    const head = (cols) => h('thead', null, h('tr', null, ...cols.map((c) => h('th', { text: c }))));
    fill(panel(h('div', { class: 'ship' }, h('span', { class: 'flag', text: '⚓' }),
      h('div', null, h('div', { class: 'name', text: hb.ship.label }), h('div', { class: 'small', text: `aus ${hb.ship.origin} · legt ab ${U.fmtDate(hb.ship.departsAt)} · Zoll ${hb.duty} %` }))),
      h('h3', { text: 'Einfuhr' }), imp.length ? h('table', { class: 'tbl' }, head(['Ware', 'Preis', 'Vorrat', 'Eure Menge', '']), h('tbody', null, ...imp)) : h('p', { class: 'small', text: 'Nichts an Bord.' }),
      h('h3', { text: 'Ausfuhr' }), exp.length ? h('table', { class: 'tbl' }, head(['Ware', 'Preis', 'Bedarf', 'Ihr', '']), h('tbody', null, ...exp)) : h('p', { class: 'small', text: 'Das Schiff kauft nichts.' }),
      h('div', { class: 'small', text: `Je Ware und Schiff höchstens ${hb.perChar} Stück. Ausfuhrerlös heute noch ${U.money(hb.dailyLeft)} von ${U.money(hb.dailyCap)}.` })),
    portsSide());
  }

  // ---------------------------------------------------------------------------
  // Hafenamt
  // ---------------------------------------------------------------------------
  function renderPort() {
    const d = S.data;
    const hb = d.harbor || {};
    const locked = hb.dutyChangeAt > d.now;
    const b = S.book;
    fill(panel(h('h2', { text: 'Zollsatz' }),
      h('div', { class: 'row-inline' }, U.num(S.duty ?? hb.duty, (v) => { S.duty = v; }, { min: String(hb.dutyMin), max: String(hb.dutyMax), step: '1', style: 'width:70px', 'aria-label': 'Zollsatz in Prozent' }),
        h('span', { text: '%' }), btn('Festlegen', () => run(U.call('setDuty', S.duty ?? hb.duty)), '', locked ? { disabled: true } : {})),
      h('div', { class: 'small', text: `Erlaubt ${hb.dutyMin}–${hb.dutyMax} %. ${locked ? `Nächste Änderung ab ${U.fmtDate(hb.dutyChangeAt)}.` : 'Eine Änderung sperrt den Satz für einige Stunden.'} Zoll und Ausfuhrabgabe gehen an die Stadtkasse.` }),
      h('h2', { text: 'Hafenbuch' }), h('div', { class: 'actions' }, btn(b ? 'Neu laden' : 'Hafenbuch öffnen', async () => {
        const r = await U.act(U.call('book'), null);
        if (r.ok) { S.book = r.data; render(); }
      }, 'ghost')),
      b ? h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['Zeit', 'Wer', 'Art', 'Ware', 'Menge', 'Betrag', 'Zoll'].map((c) => h('th', { text: c })))),
        h('tbody', null, ...U.arr(b.list).map((r) => h('tr', null, h('td', { text: U.fmtDate(r.at) }), h('td', { text: r.name }),
          h('td', null, badge(r.direction === 'import' ? 'Einfuhr' : 'Ausfuhr', r.direction === 'import' ? null : 'ok')), h('td', { text: r.label }),
          h('td', { text: String(r.qty) }), h('td', { class: 'td-right', text: U.money(r.amount) }), h('td', { class: 'td-right', text: U.money(r.duty) }))))) : null),
    b ? side(h('h2', { text: 'Letzte 7 Tage' }), kv([['Einfuhr', U.money(b.week.imports)], ['Ausfuhr', U.money(b.week.exports)], ['Zoll & Abgaben', U.money(b.week.duty)]])) : portsSide());
  }

  // ---------------------------------------------------------------------------
  // Kapitän
  // ---------------------------------------------------------------------------
  function renderCaptain() {
    const d = S.data;
    const left = [h('h2', { text: 'Kapitän' }), d.onDuty ? badge('im Dienst', 'ok') : badge('außer Dienst', 'warn')];
    const b = d.myBoat;
    if (b) {
      left.push(kv([['Boot', b.model], ['Ausgelaufen in', b.pierLabel], ['Nächster Anleger', b.nearLabel || '–'], ['Seit', U.fmtDate(b.since)]]),
        h('div', { class: 'actions' }, btn('Dampfer zurückgeben', async () => {
          if (await U.confirm('Dampfer zurückgeben', 'Das Boot wird abgebaut.', 'Zurückgeben', true)) run(U.call('returnBoat'));
        }, 'danger')));
    } else if (d.boatsEnabled) {
      const models = U.arr(d.boatModels);
      if (!S.model && models.length) S.model = models[0];
      left.push(h('h3', { text: 'Dampfer anfordern' }),
        d.onDuty && d.atMooring ? h('div', { class: 'row-inline' }, U.sel(models.map((m) => ({ value: m, label: m })), S.model, (v) => { S.model = v; }),
          btn('Anfordern', () => { U.post('sb:requestBoat', { model: S.model }); hide(); })) :
          h('p', { class: 'small', text: d.onDuty ? 'Nur am Liegeplatz eines Anlegers.' : 'Erst in den Dienst gehen.' }));
    }
    const right = [h('h2', { text: 'Fahrgäste' }), h('div', { class: 'actions' }, btn('Nächste Person', async () => {
      const n = await U.post('sb:nearest', {});
      if (!n || !n.ok) return U.toast('Niemand in der Nähe.', 'error');
      const r = await U.act(U.call('inspect', n.target), null);
      if (r.ok) { S.insp = r.data; render(); }
    }, 'ghost'))];
    if (S.insp) {
      const i = S.insp;
      const piers = U.arr(d.piers);
      if (!S.fareTo && piers.length) S.fareTo = piers[0].id;
      right.push(h('h3', { text: i.name }),
        U.arr(i.tickets).length ? h('ul', { class: 'list' }, ...U.arr(i.tickets).map((t) => h('li', null,
          h('span', null, h('div', { text: `${t.fromLabel} → ${t.toLabel}` }), h('div', { class: 'small', text: `${t.classLabel} · ${t.holder}` })),
          t.status === 'valid' ? btn('Lochen', async () => {
            const r = await run(U.call('punch', i.target, t.slot));
            if (r.ok && r.data && r.data.tickets) { S.insp = r.data; render(); }
          }, 'ghost') : badge(t.statusLabel, 'err')))) : h('p', { class: 'small', text: 'Keine Karte.' }),
        h('h3', { text: 'Fahrgeld kassieren' }),
        h('div', { class: 'row-inline' }, U.sel(piers.map((p) => ({ value: p.id, label: p.label })), S.fareTo, (v) => { S.fareTo = v; }),
          U.sel(U.arr(d.classes).map((c) => ({ value: c.key, label: c.label })), S.fareClass, (v) => { S.fareClass = v; }),
          btn('Verlangen', () => run(U.call('collectFare', i.target, S.fareTo, S.fareClass)), 'ghost')),
        h('div', { class: 'small', text: 'Der Preis richtet sich nach der Strecke vom nächsten Anleger. Der Fahrgast muss zustimmen.' }));
    }
    fill(panel(...left), side(...right));
  }

  // ---------------------------------------------------------------------------
  // Fahrplan
  // ---------------------------------------------------------------------------
  function renderLines() {
    const d = S.data;
    const cards = U.arr(d.lines).map((l) => {
      const stops = [];
      U.arr(l.stops).forEach((s, i) => {
        if (i > 0) stops.push(h('span', { class: 'track', text: `${s.minutes} Min.` }));
        stops.push(h('span', { class: 'stop', text: s.label }));
      });
      return h('div', { class: 'line-card' }, h('h3', { text: l.label }), h('div', { class: 'stops' }, ...stops));
    });
    fill(panel(h('h2', { text: 'Dampferlinien' }), ...cards), portsSide());
  }

  function render() {
    if (S.view !== 'boats') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('sb-title').textContent = d.pier ? d.pier.label : 'Dampferlinien';
    $('sb-sub').replaceChildren(...[
      d.caps && d.caps.captain ? badge(d.onDuty ? 'Kapitän im Dienst' : 'Kapitän (außer Dienst)', d.onDuty ? 'ok' : 'warn') : badge('Fahrgast'),
      d.harbor && d.harbor.ship ? badge(`${d.harbor.ship.label} im Hafen`, 'ok') : null,
      d.myBoat ? badge(`Dampfer: ${d.myBoat.model}`, 'ok') : null,
    ].filter(Boolean));
    tabs();
    if (S.tab === 'tickets') renderTickets();
    else if (S.tab === 'board') renderBoard();
    else if (S.tab === 'harbor') renderHarbor();
    else if (S.tab === 'port') renderPort();
    else if (S.tab === 'captain') renderCaptain();
    else renderLines();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.qty = {};
    S.duty = null;
    S.book = null;
    S.insp = null;
    S.tab = S.data.tab || 'lines';
    app.classList.remove('rm-hidden');
    render();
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
    refresh: () => { if (S.tab === 'harbor' || S.tab === 'lines' || S.tab === 'board') refresh(); },
  });
})();
