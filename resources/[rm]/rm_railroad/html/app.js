/*
  rm_railroad :: app.js
  Ansicht 'rail' mit den Reitern Fahrkarten, Bahnsteig, Fracht, Dienst, Stellwerk und Fahrplan.
  Welche Reiter es gibt, hängt vom Standort (Schalter, Bahnsteig, Frachtschalter) und den Rechten ab.
  Preise und Gebühren berechnet der Server; die Anzeige hier ist nur eine Vorschau. Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_counter: 'Du stehst an keinem Fahrkartenschalter.', not_at_platform: 'Du stehst an keinem Bahnsteig.', not_at_freight: 'Du stehst an keinem Frachtschalter.',
    invalid_destination: 'Ungültiges Ziel.', invalid_class: 'Ungültige Klasse.', no_route: 'Keine Verbindung.', line_closed: 'Die Strecke ist gesperrt.',
    too_many_tickets: 'Du hast schon genug unbenutzte Fahrkarten.', document_failed: 'Dokument konnte nicht ausgestellt werden.',
    invalid_slot: 'Dieser Platz im Inventar ist leer.', ticket_not_found: 'Fahrkarte nicht gefunden.', ticket_forged: 'Diese Fahrkarte ist gefälscht.',
    ticket_invalid: 'Die Fahrkarte ist nicht mehr gültig.', wrong_station: 'Falscher Bahnhof.', traveling: 'Du bist schon unterwegs.',
    invalid_destination_coords: 'Ziel fehlt.', invalid_minutes: 'Ungültige Dauer.', reason_required: 'Bitte einen Grund angeben.', unknown_line: 'Unbekannte Linie.',
    not_closed: 'Die Strecke ist nicht gesperrt.', invalid_text: 'Text zu kurz.', disabled: 'Abgeschaltet.', not_at_depot: 'Zug nur am Depot-Bahnsteig der Linie anfordern.',
    already_driving: 'Du hast schon einen Zug.', line_busy: 'Auf der Linie fährt schon ein Zug.', too_many_trains: 'Es fahren schon genug Züge.',
    no_train: 'Du hast keinen Zug.', train_not_here: 'Dein Zug steht nicht an diesem Bahnsteig.', train_moving: 'Der Zug fährt noch.',
    too_far_from_train: 'Du bist zu weit vom Zug entfernt.', nothing_selected: 'Nichts ausgewählt.', nothing_loaded: 'Nichts verladen.',
    nothing_for_here: 'Keine Fracht für diesen Bahnhof an Bord.', waybill_not_found: 'Frachtbrief nicht gefunden.', waybill_forged: 'Dieser Frachtbrief ist gefälscht.',
    waybill_invalid: 'Der Frachtbrief ist ungültig.', not_arrived: 'Die Sendung ist noch nicht da.', consignment_broken: 'Sendung fehlerhaft – bitte melden.',
    invalid_mode: 'Ungültige Versandart.', too_many_consignments: 'Zu viele offene Sendungen.', too_many_items: 'Zu viele verschiedene Gegenstände.',
    too_heavy: 'Zu schwer für eine Sendung.', item_not_allowed: 'Das darf nicht verschickt werden.', item_changed: 'Das Inventar hat sich verändert.',
    inventory_unavailable: 'Inventar nicht verfügbar.', target_insufficient_funds: 'Die Person kann nicht zahlen.', jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.',
    not_enough_rivals: 'Zu wenige Gesetzeshüter im Dienst.', too_many_participants: 'Zu viele Beteiligte.',
  });

  const S = { view: null, data: null, busy: false, tab: 'lines', dest: '', mode: 'train', pick: {}, insp: null, fine: null, close: {}, ann: '', load: {}, line: '' };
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
    if (S.prog) U.post('rr:cancel', {});
    hide();
    U.post('rr:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  // Fortschritt (Server misst die Zeit)
  const progLabel = h('div', { class: 'pg-label' });
  const progFill = h('div', { class: 'pg-fill' });
  const progressEl = h('div', { class: 'progress-ov rm-parchment rm-hidden' }, progLabel, h('div', { class: 'pg-track' }, progFill),
    h('div', { class: 'row-inline', style: 'justify-content:center;margin-top:6px' }, btn('Abbrechen', () => U.post('rr:cancel', {}), 'ghost')));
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
    const here = d.station || {};
    const list = [];
    if (here.atCounter) list.push(['tickets', 'Fahrkarten']);
    if (here.atPlatform) list.push(['board', 'Bahnsteig']);
    if (here.atFreight) list.push(['freight', 'Fracht']);
    if (d.caps && (d.caps.conduct || d.caps.freight)) list.push(['crew', 'Dienst']);
    if (d.caps && d.caps.dispatch) list.push(['dispatch', 'Stellwerk']);
    list.push(['lines', 'Fahrplan']);
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  // ---------------------------------------------------------------------------
  // Fahrkarten
  // ---------------------------------------------------------------------------
  function renderTickets() {
    const d = S.data;
    const rows = U.arr(d.fares).map((f) => h('tr', { class: f.closed ? 'closed' : '' },
      h('td', null, h('div', { text: f.label }), f.via.length ? h('div', { class: 'small', text: `über ${f.via.join(', ')}` }) : null),
      h('td', { text: `${f.minutes} Min.` }),
      h('td', null, f.changes > 0 ? badge(`${f.changes}× umsteigen`, 'warn') : badge('direkt'), f.closed ? badge('gesperrt', 'err') : null),
      h('td', null, U.arr(f.prices).map((p) => btn(`${p.label} ${U.money(p.price)}`, () => run(U.call('buyTicket', f.id, p.key)), 'ghost',
        f.closed ? { disabled: true } : {})))));
    fill(panel(h('h2', { text: `Fahrkarten ab ${d.station.label}` }),
      rows.length ? h('table', { class: 'fares' }, h('thead', null, h('tr', null, h('th', { text: 'Ziel' }), h('th', { text: 'Fahrzeit' }), h('th', { text: '' }), h('th', { text: 'Kaufen' }))),
        h('tbody', null, ...rows)) : h('p', { class: 'small', text: 'Von hier fährt kein Zug.' })),
    side(h('h2', { text: 'Gut zu wissen' }),
      h('div', { class: 'note', text: 'Die Fahrkarte gilt einen Tag lang und ist übertragbar. Eingestiegen wird am Bahnsteig des Abfahrtsbahnhofs.' }),
      ticketList(false)));
  }

  function ticketList(withBoard) {
    const d = S.data;
    const here = d.station ? d.station.id : null;
    const list = U.arr(d.tickets);
    if (!list.length) return h('p', { class: 'small', text: 'Du hast keine Fahrkarte.' });
    return h('div', { class: 'cards' }, ...list.map((t) => {
      const can = withBoard && t.status === 'valid' && t.from === here;
      return h('div', { class: 'ticket' },
        h('div', { class: 'route', text: `${t.fromLabel} → ${t.toLabel}` }),
        h('div', { class: 'small', text: `${t.classLabel} · ${t.minutes} Min. · gültig bis ${U.fmtDate(t.validUntil)}` }),
        h('div', null, badge(t.statusLabel, t.status === 'valid' ? 'ok' : 'err')),
        can ? h('div', { class: 'actions' }, btn('Einsteigen', async () => {
          const r = await run(U.callT(20000, 'board', t.slot));
          if (r.ok) hide();
        })) : null);
    }));
  }

  function renderBoard() {
    const d = S.data;
    fill(panel(h('h2', { text: `Bahnsteig ${d.station.label}` }), ticketList(true)),
      side(h('h2', { text: 'Abfahrten' }), ...U.arr(d.lines).filter((l) => U.arr(l.stops).some((s) => s.id === d.station.id)).map((l) =>
        h('div', { class: 'ann' }, h('strong', { text: l.label }), ' ', l.closed ? badge('gesperrt', 'err') : badge('in Betrieb', 'ok'),
          U.arr(l.trains).length ? h('div', { class: 'small', text: `Spielerzug: ${l.trains.map((t) => `${t.driver}${t.station ? ` (zuletzt ${t.station})` : ''}`).join(', ')}` }) : null))));
  }

  // ---------------------------------------------------------------------------
  // Fracht
  // ---------------------------------------------------------------------------
  function estimate() {
    const fr = S.data.freight || {};
    const dest = U.arr(fr.destinations).find((x) => x.id === S.dest);
    if (!dest) return null;
    let weight = 0;
    for (const it of U.arr(fr.inventory)) {
      const n = S.pick[it.slot] || 0;
      if (n > 0) weight += Math.round((it.weight / Math.max(1, it.count)) * n);
    }
    const f = fr.fee || {};
    let fee = (f.base || 0) + Math.ceil(weight / 1000) * (f.perKg || 0) + dest.minutes * (f.perMinute || 0);
    if (S.mode === 'express') fee = Math.round(fee * (f.express || 1));
    return { fee, weight };
  }

  function renderFreight() {
    const d = S.data;
    const fr = d.freight || {};
    const inv = U.arr(fr.inventory);
    const est = estimate();
    const picks = () => inv.filter((it) => (S.pick[it.slot] || 0) > 0).map((it) => ({ slot: it.slot, count: S.pick[it.slot] }));
    const dests = [{ value: '', label: '– Ziel wählen –' }].concat(U.arr(fr.destinations).map((x) => ({ value: x.id, label: `${x.label} (${x.minutes} Min.)` })));
    const book = h('div', { class: 'form' },
      U.field('Zielbahnhof', U.sel(dests, S.dest, (v) => { S.dest = v; render(); })),
      U.field('Versandart', U.sel([{ value: 'train', label: `Bahnfracht (wartet bis ${fr.waitHours} Std. auf einen Zug, dann Linienzug)` },
        { value: 'express', label: 'Express (sofort mit dem Linienzug, teurer)' }], S.mode, (v) => { S.mode = v; render(); })),
      h('h3', { text: `Ware (höchstens ${fr.maxStacks} Posten, ${(fr.maxWeight / 1000).toFixed(0)} kg)` }),
      inv.length ? h('div', { class: 'pick' }, ...inv.flatMap((it) => {
        const on = (S.pick[it.slot] || 0) > 0;
        return [
          h('input', { type: 'checkbox', checked: on, 'aria-label': it.label, onchange: (e) => { S.pick[it.slot] = e.target.checked ? it.count : 0; render(); } }),
          h('span', { text: `${it.label} (${it.count})` }),
          U.num(S.pick[it.slot] || '', (v) => { S.pick[it.slot] = Math.max(0, Math.min(it.count, Math.round(Number(v) || 0))); }, { min: '0', max: String(it.count), step: '1', 'aria-label': `Menge ${it.label}` }),
        ];
      })) : h('p', { class: 'small', text: 'Nichts zum Verschicken dabei.' }),
      est ? h('div', { class: 'est', text: `Voraussichtlich ${U.money(est.fee)} für ${(est.weight / 1000).toFixed(1)} kg` }) : null,
      h('div', { class: 'actions' }, btn('Aufgeben', () => {
        const p = picks();
        if (!S.dest) return U.toast('Bitte ein Ziel wählen.', 'error');
        if (!p.length) return U.toast('Bitte Ware auswählen.', 'error');
        run(U.call('book', S.dest, p, S.mode)).then((r) => { if (r.ok) S.pick = {}; });
      })));
    const wb = U.arr(fr.waybills);
    const mine = U.arr(fr.mine);
    fill(panel(h('h2', { text: `Frachtschalter ${d.station.label}` }), book),
      side(h('h2', { text: 'Frachtbriefe' }),
        wb.length ? h('ul', { class: 'list' }, ...wb.map((w) => h('li', null,
          h('span', null, h('div', { text: `Nr. ${w.id} → ${w.toLabel}` }), h('div', { class: 'small', text: `${w.summary || ''} · ${w.state}` })),
          w.ready ? btn('Abholen', () => run(U.call('collect', w.slot))) : badge(w.status === 'valid' ? 'unterwegs' : w.statusLabel, w.status === 'valid' ? null : 'err')))) :
          h('p', { class: 'small', text: 'Kein Frachtbrief dabei.' }),
        h('h3', { text: 'Meine Sendungen' }),
        mine.length ? h('ul', { class: 'list' }, ...mine.map((m) => h('li', null,
          h('span', null, h('div', { text: `Nr. ${m.id}: ${m.fromLabel} → ${m.toLabel}` }), h('div', { class: 'small', text: `${m.summary} · ${U.money(m.fee)}` })),
          badge(m.statusLabel, m.status === 'arrived' ? 'ok' : m.status === 'robbed' ? 'err' : null)))) :
          h('p', { class: 'small', text: 'Keine Sendungen.' })));
  }

  // ---------------------------------------------------------------------------
  // Dienst: Zug, Fracht verladen, Fahrkartenkontrolle
  // ---------------------------------------------------------------------------
  function renderCrew() {
    const d = S.data;
    const parts = [];
    if (d.caps.conduct && d.trainsEnabled) {
      const t = d.myTrain;
      if (t) {
        parts.push(h('h3', { text: 'Mein Zug' }), kv([['Linie', t.lineLabel], ['Letzter Halt', t.stationLabel || '–'], ['Fracht an Bord', String(t.loaded)],
          ['Zustand', t.moving ? 'fährt' : 'steht']]),
          h('div', { class: 'actions' }, btn('Zug zurückgeben', async () => {
            if (await U.confirm('Zug zurückgeben', 'Der Zug wird abgebaut. Fracht an Bord geht an ihren Ursprungsbahnhof zurück.', 'Zurückgeben', true)) run(U.call('returnTrain'));
          }, 'danger')));
      } else {
        const lines = U.arr(d.lines).filter((l) => !l.closed);
        if (!S.line && lines.length) S.line = lines[0].id;
        parts.push(h('h3', { text: 'Zug anfordern' }),
          d.onDuty ? h('div', { class: 'row-inline' },
            U.sel(lines.map((l) => ({ value: l.id, label: `${l.label} (Depot ${l.depotLabel})` })), S.line, (v) => { S.line = v; }),
            btn('Anfordern', () => { U.post('rr:requestTrain', { line: S.line }); hide(); })) :
            h('p', { class: 'small', text: 'Erst in den Dienst gehen.' }),
          h('div', { class: 'small', text: 'Nur am Depot-Bahnsteig der Linie. Im Führerstand: [R] schneller, [B] langsamer, [X] halten, [U] Fahrtrichtung.' }));
      }
    }
    const fr = d.freight && d.freight.crew;
    if (d.caps.freight && fr) {
      if (!fr.train) parts.push(h('h3', { text: 'Fracht' }), h('p', { class: 'small', text: 'Ohne eigenen Zug keine Verladung.' }));
      else if (!fr.train.here) parts.push(h('h3', { text: 'Fracht' }), h('p', { class: 'small', text: 'Dein Zug steht nicht an diesem Bahnsteig oder fährt noch.' }));
      else {
        const ready = U.arr(fr.ready);
        parts.push(h('h3', { text: `Zum Verladen bereit (${ready.length})` }),
          ready.length ? h('div', { class: 'pick' }, ...ready.flatMap((r) => [
            h('input', { type: 'checkbox', checked: !!S.load[r.id], 'aria-label': `Sendung ${r.id}`, onchange: (e) => { S.load[r.id] = e.target.checked; } }),
            h('span', { text: `Nr. ${r.id} → ${r.toLabel}: ${r.summary}` }), h('span', { class: 'small', text: `${(r.weight / 1000).toFixed(1)} kg` }),
          ])) : h('p', { class: 'small', text: 'Nichts für diese Linie.' }),
          ready.length ? h('div', { class: 'actions' }, btn('Verladen', () => {
            const ids = Object.keys(S.load).filter((k) => S.load[k]).map(Number);
            if (!ids.length) return U.toast('Nichts ausgewählt.', 'error');
            run(U.call('load', ids)).then((r) => { if (r.ok) S.load = {}; });
          })) : null,
          h('h3', { text: `An Bord (${U.arr(fr.aboard).length})` }),
          h('ul', { class: 'list' }, ...U.arr(fr.aboard).map((r) => h('li', null, h('span', { text: `Nr. ${r.id} → ${r.toLabel}` }), h('span', { class: 'small', text: r.summary })))),
          h('div', { class: 'actions' }, btn('Fracht für diesen Bahnhof entladen', () => run(U.call('unload')))));
      }
    }
    const control = [];
    if (d.caps.conduct) {
      control.push(h('h2', { text: 'Fahrkartenkontrolle' }), h('div', { class: 'actions' }, btn('Nächste Person prüfen', async () => {
        const n = await U.post('rr:nearest', {});
        if (!n || !n.ok) return U.toast('Niemand in der Nähe.', 'error');
        const r = await U.act(U.call('inspect', n.target), null);
        if (r.ok) { S.insp = r.data; render(); }
      })));
      if (S.insp) {
        const i = S.insp;
        control.push(h('h3', { text: i.name }),
          U.arr(i.tickets).length ? h('ul', { class: 'list' }, ...U.arr(i.tickets).map((t) => h('li', null,
            h('span', null, h('div', { text: `${t.fromLabel} → ${t.toLabel}` }), h('div', { class: 'small', text: `${t.classLabel} · ${t.holder}` })),
            t.status === 'valid' ? btn('Lochen', async () => {
              const r = await U.act(U.call('punch', i.target, t.slot), 'Gelocht.');
              if (r.ok) { S.insp = r.data; render(); }
            }, 'ghost') : badge(t.statusLabel, 'err')))) : h('p', { class: 'small', text: 'Keine Fahrkarte.' }),
          h('div', { class: 'row-inline' }, U.moneyInp(S.fine ?? d.fineDefault, (v) => { S.fine = v; }, { max: String(d.fineMax / 100), style: 'width:90px' }),
            btn('Nachlösen verlangen', () => run(U.call('fine', i.target, S.fine ?? d.fineDefault)), 'ghost')),
          h('div', { class: 'small', text: `Höchstens ${U.money(d.fineMax)}. Der Fahrgast muss zustimmen.` }));
      }
    }
    fill(panel(h('h2', { text: 'Bahndienst' }), d.onDuty ? badge('im Dienst', 'ok') : badge('außer Dienst', 'warn'), ...parts), control.length ? side(...control) : null);
  }

  // ---------------------------------------------------------------------------
  // Stellwerk
  // ---------------------------------------------------------------------------
  function renderDispatch() {
    const d = S.data;
    const rows = U.arr(d.lines).map((l) => {
      const c = S.close[l.id] || (S.close[l.id] = { minutes: 30, reason: '' });
      return h('div', { class: 'line-card' + (l.closed ? ' closed' : '') }, h('h3', { text: l.label }),
        l.closed ? h('div', null, h('div', { class: 'small', text: `Gesperrt bis ${U.fmtDate(l.closedUntil)}: ${l.closedReason}` }),
          h('div', { class: 'actions' }, btn('Freigeben', () => run(U.call('openLine', l.id))))) :
          h('div', { class: 'row-inline' }, U.num(c.minutes, (v) => { c.minutes = v; }, { min: '5', max: String(d.closureMax), step: '5', style: 'width:70px', 'aria-label': 'Minuten' }),
            h('span', { class: 'small', text: 'Min.' }), U.inp(c.reason, (v) => { c.reason = v; }, { maxlength: '120', placeholder: 'Grund', style: 'flex:1 1 200px' }),
            btn('Sperren', () => run(U.call('closeLine', l.id, c.minutes, c.reason)), 'danger')));
    });
    fill(panel(h('h2', { text: 'Strecken' }), ...rows),
      side(h('h2', { text: 'Ansage' }), h('textarea', { class: 'rm-input', rows: '3', maxlength: '160', style: 'width:100%;box-sizing:border-box', value: S.ann,
        oninput: (e) => { S.ann = e.target.value; } }),
      h('div', { class: 'actions' }, btn('Durchsagen', () => run(U.call('announce', S.ann)).then((r) => { if (r.ok) { S.ann = ''; render(); } }))),
      h('div', { class: 'small', text: 'Die Ansage hören alle an den Bahnhöfen und in den Zügen.' })));
  }

  // ---------------------------------------------------------------------------
  // Fahrplan
  // ---------------------------------------------------------------------------
  function renderLines() {
    const d = S.data;
    const cards = U.arr(d.lines).map((l) => {
      const trainAt = new Set(U.arr(l.trains).map((t) => t.station));
      const stops = [];
      U.arr(l.stops).forEach((s, i) => {
        if (i > 0) stops.push(h('span', { class: 'track', text: `${s.minutes} Min.` }));
        stops.push(h('span', { class: 'stop' + (trainAt.has(s.label) ? ' train' : ''), text: s.label }));
      });
      return h('div', { class: 'line-card' + (l.closed ? ' closed' : '') },
        h('h3', null, l.label, ' ', l.closed ? badge('gesperrt', 'err') : badge('in Betrieb', 'ok')),
        h('div', { class: 'stops' }, ...stops),
        l.closed ? h('div', { class: 'note warn', text: `Bis ${U.fmtDate(l.closedUntil)}: ${l.closedReason}` }) : null,
        U.arr(l.trains).length ? h('div', { class: 'small', text: `Spielerzug: ${l.trains.map((t) => `${t.driver}${t.station ? ` – zuletzt in ${t.station}` : ''}`).join(', ')}` }) :
          h('div', { class: 'small', text: 'Linienzug nach Fahrplan.' }));
    });
    const ann = U.arr(d.announcements);
    fill(panel(h('h2', { text: 'Streckennetz' }), ...cards),
      side(h('h2', { text: 'Ansagen' }), ann.length ? h('div', null, ...ann.map((a) => h('div', { class: 'ann' },
        h('span', { class: 'when', text: U.fmtDate(a.at) }), h('span', { text: a.text })))) : h('p', { class: 'small', text: 'Keine Ansagen.' })));
  }

  function render() {
    if (S.view !== 'rail') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('rr-title').textContent = d.station ? d.station.label : 'Eisenbahn';
    $('rr-sub').replaceChildren(...[
      d.caps && (d.caps.conduct || d.caps.freight || d.caps.dispatch) ? badge(d.onDuty ? 'Bahndienst' : 'Bahn (außer Dienst)', d.onDuty ? 'ok' : 'warn') : badge('Fahrgast'),
      U.arr(d.lines).some((l) => l.closed) ? badge('Streckensperrung', 'err') : null,
      d.myTrain ? badge(`Zug: ${d.myTrain.lineLabel}`, 'ok') : null,
    ].filter(Boolean));
    tabs();
    if (S.tab === 'tickets') renderTickets();
    else if (S.tab === 'board') renderBoard();
    else if (S.tab === 'freight') renderFreight();
    else if (S.tab === 'crew') renderCrew();
    else if (S.tab === 'dispatch') renderDispatch();
    else renderLines();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.pick = {};
    S.load = {};
    S.insp = null;
    S.fine = null;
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
    refresh: () => { if (S.tab === 'lines' || S.tab === 'board' || S.tab === 'dispatch') refresh(); },
    progress: (m) => showProgress(m.data || {}),
    progressEnd: () => endProgress(),
  });
})();
