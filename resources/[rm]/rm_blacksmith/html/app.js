/*
  rm_blacksmith :: app.js
  Ansicht 'forge' mit den Reitern Esse & Rezepte, Reparatur, Hufbeschlag, Bestellungen, Ankauf und Rechnung.
  Kunden ohne Schmiede-Rechte sehen nur Bestellungen. Der Server prüft jede Aktion erneut. Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    disabled: 'Abgeschaltet.', invalid_slot: 'Dieser Platz im Inventar ist leer.', jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.',
    not_at_forge: 'Du stehst an keiner Schmiede.', forge_cold: 'Die Esse ist nicht heiß genug – erst Kohle nachlegen.', forge_full: 'Die Esse ist voll angeheizt.',
    invalid_fuel: 'Das brennt hier nicht.', missing_fuel: 'Kein Brennstoff dabei.', unknown_recipe: 'Unbekanntes Rezept.', missing_materials: 'Dir fehlt Material.',
    cannot_carry: 'Du kannst nicht so viel tragen.', not_repairable: 'Das lässt sich nicht ausbessern.', item_changed: 'Der Gegenstand hat sich verändert.',
    repair_failed: 'Ausbessern fehlgeschlagen – Material zurück.', no_horse: 'Kein eingetragenes Pferd in der Nähe.', horse_too_far: 'Das Pferd steht zu weit weg.',
    horse_moved: 'Abgebrochen: das Pferd ist weggelaufen.', owner_offline: 'Der Besitzer ist nicht da.', owner_too_far: 'Der Besitzer muss dabei sein.',
    owner_insufficient_funds: 'Der Besitzer kann nicht zahlen.', declined: 'Abgelehnt.', invalid_price: 'Ungültiger Preis.', target_too_far: 'Die Person steht zu weit weg.',
    target_insufficient_funds: 'Die Person kann nicht zahlen.', order_limit: 'Zu viele offene Bestellungen.', not_offered: 'Wird nicht auf Bestellung gefertigt.',
    unknown_order: 'Unbekannte Bestellung.', order_not_open: 'Die Bestellung ist nicht mehr offen.', order_not_ready: 'Noch nicht abholbereit.',
    wrong_forge: 'Abholen nur in der Schmiede, bei der bestellt wurde.', missing_goods: 'Du hast die Ware nicht vollständig dabei.', order_broken: 'Bestellung fehlerhaft – bitte melden.',
    not_bought: 'Das kauft der Händler nicht.', daily_cap: 'Der Händler nimmt heute nichts mehr von dir.', payout_failed: 'Auszahlung fehlgeschlagen – Ware zurück.',
    skill_failed: 'Das ging daneben.', moved: 'Abgebrochen: du hast dich bewegt.', cancelled: 'Abgebrochen.', busy: 'Du arbeitest schon.', db_error: 'Datenbankfehler – nichts gebucht.',
  });

  const S = { view: null, data: null, busy: false, tab: 'forge', batch: {}, horse: null, prog: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const mins = (sec) => `${Math.ceil((Number(sec) || 0) / 60)} Min.`;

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
    if (S.prog) U.post('bs:cancel', {});
    hide();
    U.post('bs:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  // Fortschritt (Server misst die Zeit; hier nur Anzeige + Abbrechen)
  const progLabel = h('div', { class: 'pg-label' });
  const progFill = h('div', { class: 'pg-fill' });
  const progressEl = h('div', { class: 'progress-ov rm-parchment rm-hidden' }, progLabel, h('div', { class: 'pg-track' }, progFill),
    h('div', { class: 'row-inline', style: 'justify-content:center;margin-top:6px' }, btn('Abbrechen', () => U.post('bs:cancel', {}), 'ghost')));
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
      const v = r.data.view || (r.data.station ? r.data : null);
      if (v) S.data = v;
      const res = r.data.result;
      if (res) U.toast([res.label, res.quality ? `(${res.quality})` : null, res.amount ? U.money(res.amount) : null].filter(Boolean).join(' · '), 'success');
      else if (okMsg) U.toast(okMsg, 'success');
      render();
    }
    return r;
  }

  function tabs() {
    const d = S.data;
    const list = [];
    if (d.isSmith) list.push(['forge', 'Esse & Rezepte']);
    if (d.caps && d.caps.Repair) list.push(['repair', 'Reparatur']);
    if (d.shoeing) list.push(['shoe', 'Hufbeschlag']);
    if (d.ordersEnabled) list.push(['orders', 'Bestellungen']);
    if (d.buyback) list.push(['sell', 'Ankauf']);
    if (d.bills) list.push(['bill', 'Rechnung']);
    if (!list.length) list.push(['orders', 'Bestellungen']);
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  function heatBar() {
    const d = S.data;
    const pctHeat = d.heatMax ? Math.min(100, (d.heat / d.heatMax) * 100) : 0;
    return h('div', null,
      h('div', { class: 'heat' }, h('strong', { text: d.heat > 0 ? `Esse glüht – noch ${mins(d.heat)}` : 'Esse kalt' }),
        h('div', { class: 'heat-track' }, h('div', { class: 'heat-fill' + (d.heat > 0 ? '' : ' cold'), style: `width:${pctHeat}%` }))),
      h('div', { class: 'actions' }, U.arr(d.fuel).map((f) => btn(`${f.label} nachlegen (+${f.minutes} Min., ${f.have} dabei)`,
        () => run(U.call('stoke', f.item), 'Nachgelegt.'), 'ghost', f.have > 0 ? {} : { disabled: true }))));
  }

  // ---------------------------------------------------------------------------
  function renderForge() {
    const d = S.data;
    const rows = U.arr(d.recipes).map((r) => {
      const n = S.batch[r.key] || 1;
      const miss = (m) => m.have !== undefined && m.have !== null && m.have < m.count * n;
      return h('tr', { class: r.allowed ? '' : 'locked' },
        h('td', null, h('div', { text: r.label }), h('div', { class: 'small', text: `${r.count}× ${r.output} · ${r.seconds} s${r.quality ? ' · mit Qualität' : ''}` })),
        h('td', null, U.arr(r.inputs).map((m) => h('span', { class: 'mat' + (miss(m) ? ' miss' : ''), text: `${m.count * n}× ${m.label}${m.have !== undefined && m.have !== null ? ` (${m.have})` : ''}` }))),
        h('td', null, r.allowed ? h('div', { class: 'row-inline' },
          U.num(n, (v) => { S.batch[r.key] = Math.max(1, Math.min(d.maxBatch, Math.round(Number(v) || 1))); }, { min: '1', max: String(d.maxBatch), step: '1', style: 'width:56px' }),
          btn('Schmieden', () => {
            const b = S.batch[r.key] || 1;
            run(U.callT(r.seconds * b * 1000 + 45000, 'craft', r.key, b));
          })) : h('span', { class: 'small', text: 'nicht befugt' })));
    });
    fill(panel(h('h2', { text: d.station.label }), heatBar(),
      h('table', { class: 'recipes' }, h('thead', null, h('tr', null, h('th', { text: 'Rezept' }), h('th', { text: 'Material je Durchgang × Anzahl' }), h('th', { text: '' }))),
        h('tbody', null, rows))),
    side(h('h3', { text: 'Dein Handwerk' }),
      h('div', { class: 'level', text: `${d.level.name} (Stufe ${d.level.level})` }),
      h('div', { class: 'small', text: d.level.next ? `${d.level.xp} / ${d.level.next} Erfahrung bis zur nächsten Stufe` : `${d.level.xp} Erfahrung – höchste Stufe` }),
      h('div', { class: 'note', text: 'Qualität hängt von deiner Erfahrung, deinem Geschick beim Schmieden und etwas Glück ab: grob, ordentlich, fein oder Meisterstück. Bessere Stücke halten länger.' }),
      h('div', { class: 'small', text: 'Die Esse kühlt ab. Für lange Arbeiten vorher genug Kohle nachlegen.' })));
  }

  function renderRepair() {
    const d = S.data;
    const list = U.arr(d.repair);
    fill(panel(h('h2', { text: 'Ausbessern' }), heatBar(),
      list.length ? h('ul', { class: 'list' }, list.map((it) => h('li', null,
        h('span', null, h('div', { text: `${it.label}${it.quality ? ` (${it.quality})` : ''}` }),
          h('div', { class: 'small' }, h('span', { class: 'dur' }, h('i', { style: `width:${Math.min(100, (it.durability / it.max) * 100)}%` })),
            `${it.durability} / ${it.max} · ${it.material}× ${d.repairMaterial}`)),
        btn('Ausbessern', () => run(U.callT(it.material * 6000 + 45000, 'repair', it.slot), 'Ausgebessert.')))))
        : h('div', { class: 'rm-empty', text: 'Nichts Abgenutztes im Gepäck. Kunden geben dir das Stück zum Ausbessern in die Hand.' })),
    side(h('h3', { text: 'So geht es' }),
      h('div', { class: 'note', text: 'Ausgebessert wird, was du bei dir trägst – Werkzeuge und Klingen. Je stärker abgenutzt, desto mehr Eisen und Zeit.' }),
      h('div', { class: 'small', text: 'Die Arbeit stellst du anschließend unter „Rechnung“ in Rechnung.' })));
  }

  async function findHorse() {
    const r = await U.post('bs:horse', {});
    if (!r || !r.ok || !r.netId) { U.toast(U.reason('no_horse'), 'error'); return; }
    const info = await U.call('shoeInfo', r.netId);
    if (!info || !info.ok) { U.toast(U.reason(info && info.data), 'error'); return; }
    S.horse = Object.assign({ netId: r.netId, price: 1500 }, info.data);
    render();
  }

  function renderShoe() {
    const d = S.data;
    const hs = S.horse;
    const parts = [h('h2', { text: 'Hufbeschlag' }),
      h('div', { class: 'actions' }, btn(hs ? 'Anderes Pferd suchen' : 'Pferd in der Nähe suchen', findHorse, hs ? 'ghost' : null))];
    if (hs) {
      const sh = hs.shoes;
      parts.push(h('div', { class: 'kv' },
        h('span', { text: 'Pferd' }), h('span', { text: `${hs.horse.name} (${hs.horse.breed})` }),
        h('span', { text: 'Besitzer' }), h('span', { text: hs.horse.own ? 'du selbst' : (hs.owner || 'nicht anwesend') }),
        h('span', { text: 'Eisen' }), h('span', { text: sh ? `${sh.qualityLabel} · ${sh.wear} % · seit ${U.fmtDate(sh.shodAt)}` : 'unbeschlagen' }),
        h('span', { text: 'Material' }), h('span', { text: `${hs.have.shoes}/${hs.need.shoes} Hufeisen · ${hs.have.nails}/${hs.need.nails} Nägel` })));
      if (!hs.horse.own) {
        parts.push(U.field('Preis ($)', U.moneyInp(hs.price, (v) => { hs.price = v; }, { max: String(hs.maxPrice / 100) })));
      }
      parts.push(h('div', { class: 'actions' }, btn('Beschlagen', () => {
        if (!hs.horse.own && (hs.price === null || hs.price < 0)) return U.toast(U.reason('invalid_price'), 'error');
        run(U.callT(90000, 'shoe', hs.netId, hs.horse.own ? 0 : hs.price || 0)).then((res) => { if (res.ok) S.horse = null; render(); });
      }, null, (hs.have.shoes < hs.need.shoes || hs.have.nails < hs.need.nails) ? { disabled: true } : {})));
    }
    fill(panel(...parts), side(h('h3', { text: 'Gut zu wissen' }),
      h('div', { class: 'note', text: `Ein Beschlag braucht ${d.shoeing.shoes} Hufeisen und ${d.shoeing.nails} Nägel. Der Besitzer muss zustimmen und zahlt sofort an die Kasse der Schmiede.` }),
      h('div', { class: 'small', text: 'Abgelaufene Eisen lassen ein Pferd lahmen – dann hilft nur noch der Tierarzt.' })));
  }

  function renderOrders() {
    const d = S.data;
    const o = d.orders || { mine: [], queue: null };
    const parts = [h('h2', { text: 'Bestellungen' })];
    if (U.arr(o.mine).length) {
      parts.push(h('h3', { text: 'Deine Bestellungen' }), h('ul', { class: 'list' }, U.arr(o.mine).map((x) => h('li', null,
        h('span', null, h('div', { text: `${x.qty}× ${x.label} · ${U.money(x.price)}` }),
          h('div', { class: 'small', text: `${x.stationLabel} · ${x.statusLabel} · Frist ${U.fmtDate(x.deadline)}` })),
        h('span', { class: 'row-inline' },
          x.status === 'ready' && x.here ? btn('Abholen', () => run(U.call('collect', x.id))) : null,
          x.status === 'open' ? btn('Stornieren', async () => {
            if (!await U.confirm('Stornieren', 'Bestellung zurückziehen? Du bekommst den vollen Betrag zurück.', 'Stornieren', true)) return;
            run(U.call('cancelOrder', x.id), 'Storniert und erstattet.');
          }, 'ghost') : null)))));
    }
    if (o.queue) {
      parts.push(h('h3', { text: 'Auftragsbuch dieser Schmiede' }));
      parts.push(U.arr(o.queue).length ? h('ul', { class: 'list' }, U.arr(o.queue).map((x) => h('li', null,
        h('span', null, h('div', { text: `${x.qty}× ${x.label} für ${x.buyer}` }),
          h('div', { class: 'small', text: `${x.total}× ${x.output} · ${U.money(x.price)} · Frist ${U.fmtDate(x.deadline)}${x.note ? ` · „${x.note}“` : ''}` })),
        x.canMake ? btn(`Ausliefern (${x.have}/${x.total})`, () => run(U.call('fulfil', x.id)), null, x.have >= x.total ? {} : { disabled: true })
          : h('span', { class: 'small', text: 'nicht befugt' })))) : h('div', { class: 'rm-empty', text: 'Keine offenen Aufträge.' }));
    }
    const order = { key: null, qty: 1, note: '' };
    const offered = U.arr(d.recipes).filter((r) => r.price > 0);
    if (offered.length) order.key = offered[0].key;
    const total = h('div', { class: 'small' });
    const upd = () => {
      const r = offered.find((x) => x.key === order.key);
      total.textContent = r ? `Summe: ${U.money(r.price * order.qty)} (wird sofort in Treuhand genommen)` : '';
    };
    upd();
    const form = h('div', { class: 'form' },
      U.field('Ware', U.sel(offered.map((r) => ({ value: r.key, label: `${r.label} – ${U.money(r.price)}` })), order.key, (v) => { order.key = v; upd(); })),
      U.field('Anzahl', U.num(1, (v) => { order.qty = Math.max(1, Math.min(o.maxQty || 10, Math.round(Number(v) || 1))); upd(); }, { min: '1', max: String(o.maxQty || 10), step: '1' })),
      U.field('Notiz (optional)', U.inp('', (v) => { order.note = v; }, { maxlength: '120' })), total,
      btn('Bestellen', () => { if (order.key) run(U.call('order', order.key, order.qty, order.note), 'Bestellt.'); }));
    fill(panel(...parts), side(h('h3', { text: 'Neue Bestellung' }), offered.length ? form : h('div', { class: 'rm-empty', text: 'Derzeit nichts auf Bestellung.' }),
      h('div', { class: 'note', text: `Liefert die Schmiede nicht binnen ${o.deadlineDays || 5} Tagen, bekommst du dein Geld zurück.` }),
      d.caps && d.caps.Prices ? priceEditor() : null));
  }

  function priceEditor() {
    const d = S.data;
    let key = U.arr(d.recipes)[0] && U.arr(d.recipes)[0].key;
    let price = null;
    return h('div', null, h('h3', { text: 'Preisliste (Meister)' }), h('div', { class: 'form' },
      U.field('Rezept', U.sel(U.arr(d.recipes).map((r) => ({ value: r.key, label: `${r.label} – ${U.money(r.price)}` })), key, (v) => { key = v; })),
      U.field('Neuer Preis je Durchgang ($, 0 = nicht anbieten)', U.moneyInp(null, (v) => { price = v; })),
      btn('Speichern', () => { if (key && price !== null) run(U.call('setPrice', key, price), 'Preis gespeichert.'); }, 'ghost')));
  }

  function renderSell() {
    const b = S.data.buyback;
    fill(panel(h('h2', { text: 'Händler-Ankauf' }),
      h('div', { class: 'small', text: `Heute noch ${U.money(b.left)} von ${U.money(b.cap)} Tagesrahmen.` }),
      h('ul', { class: 'list' }, U.arr(b.list).map((x) => h('li', null,
        h('span', null, h('div', { text: x.label }), h('div', { class: 'small', text: `${U.money(x.base)} je Stück (ordentlich) · ${x.have} dabei${x.have ? ` · Wert ${U.money(x.value)}` : ''}` })),
        btn('Alles verkaufen', () => run(U.call('sell', x.item)), 'ghost', x.have > 0 && b.left > 0 ? {} : { disabled: true }))))),
    side(h('h3', { text: 'Wer kauft?' }),
      h('div', { class: 'note', text: 'Eisenbahn, Armee und Fuhrunternehmen nehmen Hufeisen, Nägel und Werkzeug ab – feste Preise, bessere Qualität zahlt mehr.' })));
  }

  async function renderBill() {
    const d = S.data;
    const bill = { target: null, amount: null, reason: 'Schmiedearbeit' };
    const peopleBox = h('div', { class: 'people' }, h('span', { class: 'small', text: 'Suche …' }));
    fill(panel(h('h2', { text: 'Rechnung stellen' }),
      h('div', { class: 'form' }, U.field('An', peopleBox),
        U.field('Betrag ($)', U.moneyInp(null, (v) => { bill.amount = v; }, { max: String(d.billMax / 100) })),
        U.field('Für', U.inp(bill.reason, (v) => { bill.reason = v; }, { maxlength: '80' })),
        btn('Rechnung stellen', () => {
          if (!bill.target) return U.toast('Wähle eine Person.', 'error');
          if (!bill.amount || bill.amount < 1) return U.toast(U.reason('invalid_amount'), 'error');
          run(U.callT(40000, 'bill', bill.target, bill.amount, bill.reason || 'Schmiedearbeit'));
        }))),
    side(h('h3', { text: 'Hinweis' }), h('div', { class: 'note', text: 'Die Person muss zustimmen. Das Geld geht an die Kasse der Schmiede, nicht an dich.' })));
    const r = await U.call('nearby');
    const list = r && r.ok ? U.arr(r.data) : [];
    const draw = () => peopleBox.replaceChildren(...(list.length ? list.map((p) => btn(p.name, () => { bill.target = p.id; draw(); }, bill.target === p.id ? 'on' : 'ghost'))
      : [h('span', { class: 'small', text: 'Niemand in der Nähe.' })]));
    draw();
  }

  function render() {
    if (S.view !== 'forge') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('bs-title').textContent = d.station ? d.station.label : 'Schmiede';
    $('bs-sub').replaceChildren(d.isSmith ? badge(`${d.level.name}`, 'ok') : badge('Kundschaft'), d.heat > 0 ? badge(`Esse ${mins(d.heat)}`, 'warn') : badge('Esse kalt'));
    tabs();
    if (S.tab === 'repair') renderRepair();
    else if (S.tab === 'shoe') renderShoe();
    else if (S.tab === 'orders') renderOrders();
    else if (S.tab === 'sell') renderSell();
    else if (S.tab === 'bill') renderBill();
    else renderForge();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.horse = null;
    S.batch = {};
    S.tab = S.data.isSmith ? 'forge' : 'orders';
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
    refresh: () => { if (S.tab !== 'bill' && S.tab !== 'orders') refresh(); },
    progress: (m) => showProgress(m.data || {}),
    progressEnd: () => endProgress(),
  });
})();
