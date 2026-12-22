/*
  rm_hunting_tanning :: app.js
  Ansicht 'hunt' mit den Reitern Jagdbuch, Fallen, Gerberei, Metzger, Handel und Wildhut.
  Jeder Reiter erscheint nur, wenn der Server ihn freigibt (Ort und Recht). Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.',
    too_far: 'Zu weit weg.', in_town: 'Fallen sind in Ortschaften verboten.', missing_trap: 'Du hast keine solche Falle dabei.', missing_bait: 'Der Köder fehlt.',
    invalid_bait: 'Das taugt nicht als Köder.', trap_limit: 'Du hast schon genug Fallen aufgestellt.', trap_too_close: 'Hier steht schon eine Falle.',
    unknown_trap: 'Diese Falle gibt es nicht (mehr).', trap_not_ready: 'In der Falle ist noch nichts.', cannot_carry: 'Du kannst nicht mehr tragen.',
    not_at_tannery: 'Du stehst an keiner Gerberei.', missing_pelts: 'Nicht genug Felle dabei.', missing_salt: 'Nicht genug Salz dabei.', tannery_full: 'Alle Gruben sind belegt.',
    unknown_batch: 'Unbekannte Grube.', already_collected: 'Schon abgeholt.', not_cured: 'Das Leder ist noch nicht fertig.', missing_goods: 'Davon hast du nichts dabei.',
    not_at_trader: 'Hier ist kein Händler.', not_bought: 'Das kauft hier niemand.', daily_cap: 'Für heute ist sein Geld aufgebraucht.',
    fence_only_poached: 'Der Hehler will nur, was andere nicht nehmen.', payout_failed: 'Auszahlung fehlgeschlagen – Ware zurück.', target_too_far: 'Die Person steht zu weit weg.',
    item_changed: 'Das Inventar hat sich geändert.', not_poached: 'Das ist sauber erlegt.', moved: 'Abgebrochen: du hast dich bewegt.', cancelled: 'Abgebrochen.',
    busy: 'Du arbeitest schon.', db_error: 'Datenbankfehler – nichts gebucht.',
  });

  const S = { view: null, data: null, busy: false, tab: 'journal', inspect: null, wardenTraps: null, prog: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const TIER = { poor: 'mangelhaft', good: 'gut', perfect: 'perfekt', legendary: 'legendär', hide: 'Rohhaut' };
  const LQ = { poor: 'grob', good: 'ordentlich', fine: 'fein', master: 'meisterlich' };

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
    if (S.prog) U.post('ht:cancel', {});
    hide();
    U.post('ht:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  const progLabel = h('div', { class: 'pg-label' });
  const progFill = h('div', { class: 'pg-fill' });
  const progressEl = h('div', { class: 'progress-ov rm-parchment rm-hidden' }, progLabel, h('div', { class: 'pg-track' }, progFill),
    h('div', { class: 'row-inline', style: 'justify-content:center;margin-top:6px' }, btn('Abbrechen', () => U.post('ht:cancel', {}), 'ghost')));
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

  async function refresh() {
    const r = await U.call('view');
    if (r && r.ok && S.view) { S.data = Object.assign(r.data, { tab: S.tab }); render(); }
  }

  async function run(promise, okMsg, reload) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && S.view) {
      const d = r.data && typeof r.data === 'object' ? r.data : {};
      if (d.view) S.data = d.view;
      const res = d.result || (d.items ? { label: `${d.label}: ${U.arr(d.items).join(', ')}` } : null);
      if (d.empty) U.toast('Die Falle war leer.', 'info');
      else if (res) U.toast([res.label, res.amount ? U.money(res.amount) : null].filter(Boolean).join(' · '), d.legal === false ? 'warn' : 'success');
      else if (okMsg) U.toast(okMsg, 'success');
      if (d.legal === false) U.toast('Achtung: gewildert – kein ehrlicher Händler nimmt das.', 'warn');
      if (reload || !d.view) await refresh();
      else render();
    }
    return r;
  }

  function tabs() {
    const d = S.data;
    const list = [['journal', 'Jagdbuch'], ['traps', 'Fallen']];
    if (d.tannery) list.push(['tannery', 'Gerberei']);
    if (d.butcher) list.push(['butcher', 'Metzger']);
    if (d.trade) list.push(['trade', d.trade.fence ? 'Hehler' : 'Handel']);
    if (d.warden) list.push(['warden', 'Wildhut']);
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  // ---------------------------------------------------------------------------
  function renderJournal() {
    const j = S.data.journal;
    const rows = U.arr(j.animals).map((a) => h('tr', { class: a.closed || a.protected ? 'closed' : (a.taken >= a.quota ? 'full' : '') },
      h('td', { text: a.label }), h('td', { text: a.protected ? 'geschützt' : (a.closed ? 'Schonzeit' : 'offen') }),
      h('td', { text: a.protected ? '–' : `${a.taken} / ${a.quota}` })));
    fill(panel(h('h2', { text: `Jagdbuch – ${j.seasonLabel}` }),
      h('div', { class: 'note', text: 'Ohne Jagdschein, in der Schonzeit, über der Tagesquote oder bei geschützten Arten gilt die Beute als gewildert.' }),
      h('table', { class: 'quota' }, h('thead', null, h('tr', null, h('th', { text: 'Art' }), h('th', { text: 'Stand' }), h('th', { text: 'Heute' }))), h('tbody', null, rows))),
    side(h('h3', { text: 'Dein Weidwerk' }),
      h('div', { class: 'level', text: `${j.level.name} (Stufe ${j.level.level})` }),
      h('div', { class: 'small', text: j.level.next ? `${j.level.xp} / ${j.level.next} Erfahrung` : `${j.level.xp} Erfahrung – höchste Stufe` }),
      h('div', { class: 'kv' },
        h('span', { text: 'Jagdschein' }), h('span', null, j.licensed ? badge('mitgeführt', 'ok') : badge('fehlt', 'err')),
        h('span', { text: 'Messer' }), h('span', null, j.knife ? badge('dabei', 'ok') : badge('fehlt', 'err'))),
      h('div', { class: 'small', text: 'Ein gutes Häutemesser vom Schmied und Erfahrung bringen bessere Felle.' })));
  }

  function renderTraps() {
    const j = S.data.journal;
    const place = { kind: U.arr(j.trapKinds)[0] && U.arr(j.trapKinds)[0].key, bait: '' };
    const list = U.arr(j.traps);
    const now = Date.now() / 1000;
    fill(panel(h('h2', { text: `Deine Fallen (${list.length}/${j.maxTraps})` }),
      list.length ? h('ul', { class: 'list' }, list.map((t) => {
        const near = t.dist !== null && t.dist !== undefined && t.dist <= 3;
        const state = t.ready ? 'etwas gefangen?' : (t.readyAt ? `frühestens in ${U.fmtMin(Math.max(60, t.readyAt - now))}` : 'fängt jetzt nichts');
        let rebait = '';
        return h('li', null,
          h('span', null, h('div', { text: `${t.label}${t.bait ? ` · Köder: ${t.bait}` : ''}` }),
            h('div', { class: 'small', text: `${t.dist ?? '?'} m entfernt · ${state}` })),
          near ? h('span', { class: 'row-inline' },
            t.ready ? U.sel([{ value: '', label: 'ohne neuen Köder' }].concat(U.arr(j.baits).filter((b) => b.have > 0).map((b) => ({ value: b.item, label: b.label }))), '', (v) => { rebait = v; }) : null,
            t.ready ? btn('Leeren', () => run(U.post('ht:trap', { id: t.id, action: 'check', bait: rebait || false }), null, true)) : null,
            btn('Abbauen', async () => {
              if (!await U.confirm('Falle abbauen', 'Die Falle wieder einpacken?', 'Abbauen')) return;
              run(U.post('ht:trap', { id: t.id, action: 'pickup' }), 'Falle eingepackt.', true);
            }, 'ghost')) : h('span', { class: 'small', text: 'hingehen' }));
      })) : h('div', { class: 'rm-empty', text: 'Keine Fallen aufgestellt.' })),
    side(h('h3', { text: 'Falle aufstellen' }), h('div', { class: 'form' },
      U.field('Falle', U.sel(U.arr(j.trapKinds).map((k) => ({ value: k.key, label: `${k.label} (${k.have} dabei, ~${k.hours} h)` })), place.kind, (v) => { place.kind = v; })),
      U.field('Köder', U.sel([{ value: '', label: 'ohne' }].concat(U.arr(j.baits).map((b) => ({ value: b.item, label: `${b.label} (${b.have})` }))), '', (v) => { place.bait = v; })),
      btn('Hier aufstellen', () => { if (place.kind) run(U.post('ht:place', { kind: place.kind, bait: place.bait || false }), 'Falle aufgestellt.', true); })),
    h('div', { class: 'note', text: 'Fallen sieht nur, wer sie aufgestellt hat. In Ortschaften sind sie verboten; im Winter und bei Unwetter fangen sie schlechter.' })));
  }

  function renderTannery() {
    const t = S.data.tannery;
    const now = Date.now() / 1000;
    const pick = { key: U.arr(t.pelts)[0] ? 0 : null, count: 1 };
    const info = h('div', { class: 'small' });
    const upd = () => {
      const g = U.arr(t.pelts)[pick.key];
      info.textContent = g ? `${pick.count}× ${g.label} + ${pick.count * t.saltPer}× ${t.saltLabel} → ${pick.count * g.leatherEach} Leder in ${t.minutes} Min.` : '';
    };
    upd();
    fill(panel(h('h2', { text: t.station.label }),
      h('div', { class: 'small', text: `Gruben belegt: ${t.queue} / ${t.maxQueue}` }),
      U.arr(t.batches).length ? h('ul', { class: 'list' }, U.arr(t.batches).map((b) => h('li', null,
        h('span', null, h('div', { class: b.poached ? 'poached' : '', text: `${b.count}× ${b.pelt}${b.poached ? ' (gewildert)' : ''}` }),
          h('div', { class: 'small', text: `${b.leather} Leder (${LQ[b.quality] || b.quality}) · ${b.ready ? 'fertig' : `noch ${U.fmtMin(Math.max(60, b.readyAt - now))}`}` })),
        b.ready ? btn('Abholen', () => run(U.call('tanCollect', b.id))) : badge('gerbt', 'warn')))) : h('div', { class: 'rm-empty', text: 'Keine eigenen Felle in den Gruben.' })),
    side(h('h3', { text: 'Felle einlegen' }), U.arr(t.pelts).length ? h('div', { class: 'form' },
      U.field('Fell', U.sel(U.arr(t.pelts).map((g, i) => ({ value: String(i), label: `${g.label} – ${TIER[g.tier] || g.tier}${g.poached ? ' (gewildert)' : ''} (${g.have})` })), '0',
        (v) => { pick.key = Number(v); upd(); })),
      U.field('Anzahl', U.num(1, (v) => { pick.count = Math.max(1, Math.min(t.maxBatch, Math.round(Number(v) || 1))); upd(); }, { min: '1', max: String(t.maxBatch), step: '1' })),
      h('div', { class: 'small', text: `${t.saltLabel} dabei: ${t.salt}` }), info,
      btn('Einlegen', () => {
        const g = U.arr(t.pelts)[pick.key];
        if (g) run(U.callT(90000, 'tanStart', g.item, pick.count, g.poached === true));
      })) : h('div', { class: 'rm-empty', text: 'Keine Felle oder Häute dabei.' }),
    h('div', { class: 'note', text: 'Gewildertes bleibt gewildert – auch als Leder.' })));
  }

  function renderButcher() {
    const b = S.data.butcher;
    fill(panel(h('h2', { text: 'Ausnehmen' }),
      U.arr(b.list).length ? h('ul', { class: 'list' }, U.arr(b.list).map((x) => h('li', null,
        h('span', null, h('div', { class: x.poached ? 'poached' : '', text: `${x.have}× ${x.label}${x.poached ? ' (gewildert)' : ''}` }),
          h('div', { class: 'small', text: `je Stück: ${x.yields}` })),
        btn(`Ausnehmen (bis ${b.max})`, () => run(U.callT(90000, 'butcher', x.item, x.poached === true)))))) : h('div', { class: 'rm-empty', text: 'Kein Kleinwild und keine Vögel dabei.' })),
    side(h('h3', { text: 'Metzger' }), h('div', { class: 'note', text: 'Kleinwild und Vögel kommen ganz an. Hier werden sie zu Fleisch, Fell und Federn.' })));
  }

  function renderTrade() {
    const t = S.data.trade;
    const acc = U.arr(t.list).filter((x) => x.accepted);
    const rej = U.arr(t.list).filter((x) => !x.accepted);
    fill(panel(h('h2', { text: t.trader.label }),
      h('div', { class: 'small', text: `Heute noch ${U.money(t.left)} von ${U.money(t.cap)}.` }),
      acc.length ? h('ul', { class: 'list' }, acc.map((x) => h('li', null,
        h('span', null, h('div', { text: x.label }), h('div', { class: 'small', text: `${U.money(x.unit)} je Stück · ${x.have} dabei` })),
        h('span', { class: 'row-inline' },
          btn('1 verkaufen', () => run(U.call('sell', x.item, false)), 'ghost', t.left > 0 ? {} : { disabled: true }),
          btn('Alle', () => run(U.call('sell', x.item, true)), null, t.left > 0 ? {} : { disabled: true }))))) : h('div', { class: 'rm-empty', text: 'Nichts dabei, was hier gekauft wird.' }),
      rej.length ? h('div', { class: 'small poached', text: t.fence ? `Nimmt er nicht (sauber): ${rej.map((x) => x.label).join(', ')}` : `Nimmt er nicht (gewildert): ${rej.map((x) => x.label).join(', ')}` }) : null),
    side(h('h3', { text: t.fence ? 'Unter der Hand' : 'Preise' }), h('div', { class: 'note', text: t.fence
      ? 'Der Hehler fragt nicht, woher die Ware kommt – und zahlt entsprechend weniger.'
      : 'Preise richten sich nach Qualität und Jahreszeit. Wer viel derselben Ware bringt, drückt den Preis.' })));
  }

  async function renderWarden() {
    const parts = [h('h2', { text: 'Wildhut' })];
    const peopleBox = h('div', { class: 'people' }, h('span', { class: 'small', text: 'Suche …' }));
    parts.push(U.field('Kontrolle', peopleBox));
    const ins = S.inspect;
    if (ins) {
      parts.push(h('h3', { text: `Jagdbeute von ${ins.target.name}` }),
        h('div', null, ins.licensed ? badge('Jagdschein mitgeführt', 'ok') : badge('kein Jagdschein', 'err')),
        U.arr(ins.goods).length ? h('ul', { class: 'list' }, U.arr(ins.goods).map((g) => h('li', null,
          h('span', { class: g.poached ? 'poached' : '', text: `${g.count}× ${g.label}${g.poached ? ' – gewildert' : ''}` }),
          g.poached ? btn('Einziehen', async () => {
            if (!await U.confirm('Einziehen', `${g.count}× ${g.label} einziehen und vermerken?`, 'Einziehen', true)) return;
            const r = await run(U.call('confiscate', ins.target.id, g.slot), null, false);
            if (r.ok) inspect(ins.target.id);
          }, 'danger') : null))) : h('div', { class: 'rm-empty', text: 'Keine Jagdbeute dabei.' }),
        h('div', { class: 'small', text: `Richtwert Bußgeld bei Wilderei: ${U.money(ins.fine)} (über das Strafregister).` }));
    }
    const wt = S.wardenTraps;
    const trapsBox = h('div', null, btn('Fremde Fallen in der Nähe suchen', async () => {
      const r = await U.post('ht:wardenTraps', {});
      if (r && r.ok) { S.wardenTraps = U.arr(r.data); render(); } else U.toast(U.reason(r && r.data), 'error');
    }, 'ghost'),
    wt ? (wt.length ? h('ul', { class: 'list' }, wt.map((t) => h('li', null,
      h('span', { text: `${t.label} · ${t.dist} m${t.inTown ? ' · in einer Ortschaft' : ''}` }),
      t.dist <= 4 ? btn('Einziehen', () => run(U.call('wardenRemoveTrap', t.id), null, true).then(() => { S.wardenTraps = null; render(); }), 'danger')
        : h('span', { class: 'small', text: 'auf der Karte markiert' })))) : h('div', { class: 'rm-empty', text: 'Keine fremden Fallen im Umkreis.' })) : null);
    fill(panel(...parts), side(h('h3', { text: 'Fallen' }), trapsBox));
    const r = await U.call('wardenNearby');
    const list = r && r.ok ? U.arr(r.data) : [];
    peopleBox.replaceChildren(...(list.length ? list.map((p) => btn(p.name, () => inspect(p.id), ins && ins.target.id === p.id ? 'on' : 'ghost'))
      : [h('span', { class: 'small', text: 'Niemand in der Nähe.' })]));
  }

  async function inspect(id) {
    const r = await U.act(U.call('inspect', id), null);
    if (r.ok) { S.inspect = r.data; render(); }
  }

  function render() {
    if (S.view !== 'hunt') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('ht-title').textContent = d.place ? d.place.label : 'Jagd & Fallenstellerei';
    $('ht-sub').replaceChildren(badge(d.journal.seasonLabel), d.journal.licensed ? badge('Jagdschein', 'ok') : badge('ohne Jagdschein', 'err'));
    tabs();
    if (S.tab === 'traps') renderTraps();
    else if (S.tab === 'tannery') renderTannery();
    else if (S.tab === 'butcher') renderButcher();
    else if (S.tab === 'trade') renderTrade();
    else if (S.tab === 'warden') renderWarden();
    else renderJournal();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.inspect = null;
    S.wardenTraps = null;
    S.tab = S.data.tab || (S.data.trade ? 'trade' : (S.data.tannery ? 'tannery' : 'journal'));
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => showProgress(m.data || {}),
    progressEnd: () => endProgress(),
  });
})();
