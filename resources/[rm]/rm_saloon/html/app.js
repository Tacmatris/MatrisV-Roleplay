/*
  rm_saloon :: app.js
  Ansichten: 'bar' (Bestellen, Bedienen, Bestand, Tische, Kassenbuch), 'blackjack' (Siebzehn und Vier) und 'poker' (Five Card Draw).
  Karten, Preise und Bestand kommen vom Server; die Oberfläche zeigt nur an und schickt Aktionen zurück. Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_bar: 'Ihr steht nicht am Tresen.', not_at_table: 'Ihr steht nicht am Tisch.', invalid_table: 'Unbekannter Tisch.',
    ask_staff: 'Die Bedienung ist da – lasst Euch bedienen.', out_of_stock: 'Das ist ausgegangen.', not_enough_money: 'Ihr habt nicht genug Bargeld.',
    not_staff: 'Ihr bedient hier nicht (Dienst?).', target_busy: 'Der Gast ist gerade beschäftigt.', npc_saloon: 'Dieser Saloon wird von der Stadt betrieben.',
    price_out_of_range: 'Der Preis liegt außerhalb des erlaubten Rahmens.', stock_full: 'Das Lager ist voll.', not_enough_funds: 'Die Kasse reicht nicht.',
    missing_items: 'Ihr habt die Ware nicht dabei.', table_closed: 'Der Tisch ist geschlossen.', round_running: 'Eure Runde läuft noch.',
    table_full: 'Alle Plätze sind besetzt.', invalid_bet: 'Ungültiger Einsatz.', house_broke: 'Die Bank kann diesen Einsatz nicht decken.',
    no_round: 'Keine laufende Runde.', cannot_double: 'Verdoppeln geht nur mit den ersten zwei Karten.', already_seated: 'Ihr sitzt schon an einem Tisch.',
    invalid_buyin: 'Ungültiger Einstieg.', not_seated: 'Ihr sitzt nicht an diesem Tisch.', hand_running: 'Erst nach der laufenden Hand.',
    not_your_turn: 'Ihr seid nicht am Zug.', invalid_action: 'Diese Aktion ist gerade nicht möglich.', invalid_discard: 'Höchstens drei Karten tauschen.',
  });

  const S = { view: null, data: null, busy: false, tab: 'menu', qty: {}, prices: {}, serve: { target: '', item: '', qty: 1 }, bet: 0, buyIn: 0, rebuy: 0, pick: new Set(), timer: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));

  function hide() {
    S.view = null;
    S.data = null;
    clearInterval(S.timer);
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('sa:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) {
      if (S.view === 'bar') {
        if (r.data.view) S.data = r.data.view;
        if (r.data.result) U.toast(r.data.result.label, 'success');
      } else if (r.data.table) {
        S.data = r.data;
        syncClock(r.data);
        if (okMsg) U.toast(okMsg, 'success');
      } else if (okMsg) U.toast(okMsg, 'success');
      render();
    }
    return r;
  }

  // ---------------------------------------------------------------------------
  // Karten
  // ---------------------------------------------------------------------------
  const SUIT = { s: '♠', h: '♥', d: '♦', c: '♣' };
  function card(c, opts) {
    opts = opts || {};
    const cls = 'pc' + (opts.small ? ' small' : '') + (opts.pick ? ' pick' : '') + (opts.sel ? ' sel' : '');
    if (!c || c === '??') return h('div', { class: cls + ' back', 'aria-label': 'verdeckte Karte' });
    const r = c[0] === 'T' ? '10' : c[0];
    const s = SUIT[c[1]] || '?';
    const red = c[1] === 'h' || c[1] === 'd';
    const attrs = { class: cls + (red ? ' red' : ''), 'aria-label': `${r}${s}` };
    if (opts.onclick) { attrs.onclick = opts.onclick; attrs.role = 'button'; attrs.tabindex = '0'; attrs.onkeydown = (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); opts.onclick(); } }; }
    return h('div', attrs, h('span', { class: 'r', text: r }), h('span', { class: 'c', text: s }), h('span', { class: 's', text: s }));
  }
  const handEl = (cards, opts) => h('div', { class: 'hand' }, ...U.arr(cards).map((c, i) => card(c, Object.assign({}, opts, opts && opts.mk ? opts.mk(i) : {}))));

  // Serveruhr: Abweichung der Spieleruhr wird mit jedem Tischzustand neu abgeglichen
  let clockOffset = 0;
  const syncClock = (d) => { if (d && d.now) clockOffset = Number(d.now) - Date.now() / 1000; };
  function secondsLeft(deadline) { return Math.max(0, Math.round(Number(deadline || 0) - (Date.now() / 1000 + clockOffset))); }

  // ---------------------------------------------------------------------------
  // Bar
  // ---------------------------------------------------------------------------
  function barTabs() {
    const d = S.data;
    const list = [['menu', 'Karte']];
    if (d.isStaff) list.push(['serve', 'Bedienen']);
    if (d.isManager) list.push(['stock', 'Bestand & Preise'], ['tables', 'Spieltische'], ['ledger', 'Kassenbuch']);
    return list;
  }

  function renderMenu() {
    const d = S.data;
    const canBuy = d.npcOpen;
    const rows = U.arr(d.menu).map((m) => {
      const q = S.qty[m.item] || 1;
      const out = m.stock === 0;
      return h('tr', null,
        h('td', { text: m.label }),
        h('td', { class: 'td-right', text: U.money(canBuy ? m.npcPrice : m.price) }),
        h('td', { text: m.stock < 0 ? '' : (out ? 'aus' : String(m.stock)) }),
        h('td', null, canBuy ? U.num(q, (v) => { S.qty[m.item] = Math.max(1, Math.min(d.maxQty, Number(v) || 1)); }, { min: 1, max: d.maxQty, class: 'rm-input num qty' }) : null),
        h('td', null, canBuy ? btn('Bestellen', () => run(U.call('buy', m.item, S.qty[m.item] || 1)), 'ghost', out ? { disabled: true } : {}) : null));
    });
    const tip = { target: '', amount: 100 };
    fill(
      panel(h('h2', { text: 'Getränke & Speisen' }),
        canBuy ? h('p', { class: 'small', text: d.saloon.npc ? 'Der Wirt der Stadt schenkt aus.' : 'Keine Bedienung im Dienst – der Wirt schenkt mit Aufschlag aus.' })
          : h('div', { class: 'note', text: 'Die Bedienung nimmt Eure Bestellung auf. Preise laut Karte.' }),
        h('table', { class: 'tbl' }, h('thead', null, h('tr', null, h('th', { text: 'Ware' }), h('th', { text: 'Preis' }), h('th', { text: 'Bestand' }), h('th'), h('th'))), h('tbody', null, ...rows))),
      side(h('h2', { text: d.saloon.label }),
        kv([['Bargeld', U.money(d.cash)], ['Betrieb', d.saloon.npc ? 'Stadt (NPC)' : 'Wirt']]),
        h('h3', { text: 'Bedienung im Dienst' }),
        U.arr(d.staff).length ? h('ul', { class: 'list' }, ...U.arr(d.staff).map((st) => h('li', null, h('span', { text: st.name }),
          btn('Trinkgeld', async () => {
            const amt = U.moneyInp(tip.amount, (v) => { tip.amount = v || 0; }, { min: '0.01', max: (d.tipMax / 100).toFixed(2) });
            const ok = await U.modal('Trinkgeld für ' + st.name, U.field('Betrag in Dollar', amt), [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Geben', value: true, cls: 'rm-btn', primary: true }]);
            if (ok) run(U.call('tip', st.id, tip.amount));
          }, 'ghost')))) : h('p', { class: 'small', text: 'Niemand.' }),
        h('h3', { text: 'Spieltische' }),
        h('ul', { class: 'list' }, ...U.arr(d.tables).map((t) => h('li', null, h('span', { text: t.label }),
          h('span', { text: !t.open ? 'geschlossen' : t.kind === 'blackjack' ? `${U.money(t.minBet)}–${U.money(t.maxBet)}` : `Limit ${U.money(t.smallBet)}/${U.money(t.bigBet)}` }))))));
  }

  function renderServe() {
    const d = S.data;
    const sv = S.serve;
    const cust = U.arr(d.customers);
    if (!sv.item && U.arr(d.menu).length) sv.item = d.menu[0].item;
    const item = U.arr(d.menu).find((m) => m.item === sv.item);
    fill(
      panel(h('h2', { text: 'Gast bedienen' }),
        cust.length ? null : h('div', { class: 'note warn', text: 'Kein Gast am Tresen.' }),
        h('div', { class: 'form' },
          U.field('Gast', U.sel([{ value: '', label: '– wählen –' }, ...cust.map((c) => ({ value: c.id, label: c.name }))], sv.target, (v) => { sv.target = v; })),
          U.field('Ware', U.sel(U.arr(d.menu).map((m) => ({ value: m.item, label: `${m.label} (${U.money(m.price)}${m.stock >= 0 ? `, Bestand ${m.stock}` : ''})` })), sv.item, (v) => { sv.item = v; render(); })),
          U.field('Menge', U.num(sv.qty, (v) => { sv.qty = Math.max(1, Math.min(d.maxQty, Number(v) || 1)); }, { min: 1, max: d.maxQty })),
          h('div', { class: 'actions' }, btn(item ? `Anbieten (${U.money(item.price * sv.qty)})` : 'Anbieten', () => {
            if (!sv.target) return U.toast('Bitte einen Gast wählen.', 'error');
            run(U.callT(25000, 'serve', Number(sv.target), sv.item, sv.qty));
          })))),
      side(h('h2', { text: 'Hinweis' }), h('p', { class: 'small', text: 'Der Gast muss am Tresen stehen und zustimmen. Bezahlt wird bar; der Betrag geht abzüglich Umsatzsteuer in die Kasse.' })));
  }

  function renderStock() {
    const d = S.data;
    const rows = U.arr(d.menu).map((m) => {
      const q = S.qty['w_' + m.item] || 10;
      const price = S.prices[m.item] ?? m.price;
      const lo = Math.ceil(m.base * d.priceRange.min / 100);
      const hi = Math.floor(m.base * d.priceRange.max / 100);
      return h('tr', null,
        h('td', { text: m.label }),
        h('td', { text: String(m.stock) }),
        h('td', null, U.moneyInp(price, (v) => { S.prices[m.item] = v; }, { min: (lo / 100).toFixed(2), max: (hi / 100).toFixed(2) })),
        h('td', null, btn('Setzen', () => run(U.call('setPrice', m.item, S.prices[m.item] ?? m.price)), 'ghost')),
        h('td', null, U.num(q, (v) => { S.qty['w_' + m.item] = Math.max(1, Math.min(d.limits.wholesaleMax, Number(v) || 1)); }, { min: 1, max: d.limits.wholesaleMax, class: 'rm-input num qty' })),
        h('td', null, btn(`Einkaufen (${U.money(m.wholesale * q)})`, () => run(U.call('wholesale', m.item, S.qty['w_' + m.item] || 10)), 'ghost'),
          btn('Einlagern', () => run(U.call('deposit', m.item, S.qty['w_' + m.item] || 10)), 'ghost')));
    });
    fill(panel(h('h2', { text: 'Bestand & Preise' }),
      h('p', { class: 'small', text: `Preise zwischen ${d.priceRange.min} % und ${d.priceRange.max} % des Richtpreises. Lager höchstens ${d.limits.maxStock} je Ware. Kasse: ${U.money(d.funds)}.` }),
      h('table', { class: 'tbl' }, h('thead', null, h('tr', null, h('th', { text: 'Ware' }), h('th', { text: 'Bestand' }), h('th', { text: 'Preis' }), h('th'), h('th', { text: 'Menge' }), h('th'))),
        h('tbody', null, ...rows))));
  }

  function renderTables() {
    const d = S.data;
    const cards = U.arr(d.tables).map((t) => {
      const st = { minBet: t.minBet, maxBet: t.maxBet, rakeBp: t.rakeBp };
      return h('div', { class: 'card' },
        h('div', { class: 'name', text: t.label }), h('span', { class: 'stamp' + (t.open ? ' ok' : ' err'), text: t.open ? 'Offen' : 'Zu' }),
        h('div', { class: 'meta', text: t.kind === 'blackjack' ? `Siebzehn und Vier · ${t.players}/${t.seats} Plätze` : `Poker · ${t.players}/${t.seats} Plätze · Mindest-Stack ${U.money(t.minStack)}` }),
        t.kind === 'blackjack' ? h('div', { class: 'row-inline' },
          U.field('Mindesteinsatz', U.moneyInp(t.minBet, (v) => { st.minBet = v; })), U.field('Höchsteinsatz', U.moneyInp(t.maxBet, (v) => { st.maxBet = v; }, { max: (d.limits.bjMaxBetMax / 100).toFixed(2) })))
          : h('div', { class: 'row-inline' }, U.field('Rake in %', U.num(t.rakeBp / 100, (v) => { st.rakeBp = Math.round((Number(v) || 0) * 100); }, { min: 0, max: d.limits.maxRakeBp / 100, step: '0.5' }))),
        h('div', { class: 'actions' },
          btn('Speichern', () => run(U.call('setTable', t.id, t.kind === 'blackjack' ? { minBet: st.minBet, maxBet: st.maxBet } : { rakeBp: st.rakeBp })), 'ghost'),
          btn(t.open ? 'Schließen' : 'Öffnen', () => run(U.call('setTable', t.id, { open: !t.open })), t.open ? 'danger' : '')));
    });
    fill(panel(h('h2', { text: 'Spieltische' }), h('div', { class: 'cards' }, ...cards)));
  }

  function renderLedger() {
    const d = S.data;
    const KIND = { serve: 'Ausschank', npc_sale: 'Wirt', tip: 'Trinkgeld', wholesale: 'Einkauf', deposit: 'Einlagerung', blackjack: 'Blackjack', poker_rake: 'Poker-Rake', poker_buyin: 'Poker' };
    fill(panel(h('h2', { text: 'Kassenbuch' }), kv([['Kasse', U.money(d.funds)]]),
      h('table', { class: 'tbl' }, h('thead', null, h('tr', null, h('th', { text: 'Zeit' }), h('th', { text: 'Art' }), h('th', { text: 'Vermerk' }), h('th', { text: 'Betrag' }))),
        h('tbody', null, ...U.arr(d.ledger).map((l) => h('tr', null, h('td', { text: U.fmtDate(l.created_at) }), h('td', { text: KIND[l.kind] || l.kind }), h('td', { text: l.note }),
          h('td', { class: 'td-right ' + (l.amount < 0 ? 'neg' : 'pos'), text: l.amount ? U.money(l.amount) : '' })))))));
  }

  // ---------------------------------------------------------------------------
  // Blackjack
  // ---------------------------------------------------------------------------
  const RESULT = { blackjack: ['Blackjack!', 'win'], win: ['Gewonnen', 'win'], push: ['Unentschieden', 'push'], lose: ['Verloren', 'lose'], bust: ['Überkauft', 'lose'] };
  function renderBlackjack() {
    const d = S.data;
    const t = d.table;
    const m = d.mine;
    if (!S.bet) S.bet = t.minBet;
    const playing = m && m.status === 'playing';
    const kids = [];
    kids.push(h('h3', { text: 'Geber' }));
    kids.push(m ? handEl(m.dealer) : h('div', { class: 'hand' }, card('??'), card('??')));
    if (m) kids.push(h('div', { class: 'value', text: `Geber: ${m.dealerValue}` }));
    kids.push(h('h3', { text: 'Eure Hand' }));
    kids.push(m ? handEl(m.cards) : h('p', { class: 'small', text: 'Setzt einen Einsatz, um eine Runde zu beginnen.' }));
    if (m) kids.push(h('div', { class: 'row-inline' }, h('span', { class: 'value', text: `Wert: ${m.value}` }), h('span', { class: 'chips' }, h('span', { class: 'chip' }), U.money(m.stake)),
      m.doubled ? badge('verdoppelt', 'warn') : null, playing ? h('span', { class: 'timer', 'data-deadline': m.deadline, text: `${secondsLeft(m.deadline)} s` }) : null));
    if (m && m.status === 'done' && RESULT[m.result]) {
      kids.push(h('div', { class: 'outcome ' + RESULT[m.result][1], text: `${RESULT[m.result][0]}${m.back ? ' – Auszahlung ' + U.money(m.back) : ''}` }));
    }
    const actions = h('div', { class: 'btn-row' });
    if (playing) {
      actions.append(btn('Karte', () => run(U.call('bjHit', t.id))), btn('Stehen', () => run(U.call('bjStand', t.id)), 'ghost'),
        btn('Verdoppeln', () => run(U.call('bjDouble', t.id)), 'ghost', m.canDouble ? {} : { disabled: true }));
    } else {
      actions.append(U.field('Einsatz in Dollar', U.moneyInp(S.bet, (v) => { S.bet = v; }, { min: (t.minBet / 100).toFixed(2), max: (t.maxBet / 100).toFixed(2) })),
        btn('Austeilen', () => run(U.call('bjDeal', t.id, S.bet || t.minBet)), '', t.open ? {} : { disabled: true }));
    }
    kids.push(actions);
    fill(
      h('section', { class: 'felt' }, ...kids),
      side(h('h2', { text: t.label }),
        kv([['Einsatz', `${U.money(t.minBet)} – ${U.money(t.maxBet)}`], ['Blackjack zahlt', `${t.pays[0]}:${t.pays[1]}`], ['Geber', t.hitSoft17 ? 'zieht auf weiche 17' : 'steht auf 17'],
          ['Schlitten', `${t.shoeLeft}/${t.shoeTotal} Karten`], ['Plätze', `${t.taken}/${t.seats}`], ['Bargeld', U.money(d.cash)]]),
        h('h3', { text: 'Am Tisch' }),
        U.arr(d.others).length ? h('ul', { class: 'list' }, ...U.arr(d.others).map((o) => h('li', null, h('span', { text: o.name }), h('span', { text: `${o.value} · ${U.money(o.stake)}${o.result ? ' · ' + (RESULT[o.result] || [o.result])[0] : ''}` }))))
          : h('p', { class: 'small', text: 'Ihr spielt allein gegen das Haus.' }),
        h('div', { class: 'actions' }, btn('Aufstehen', async () => { const r = await run(U.call('bjLeave', t.id)); if (r.ok) close(); }, 'ghost', playing ? { disabled: true } : {}))));
  }

  // ---------------------------------------------------------------------------
  // Poker
  // ---------------------------------------------------------------------------
  const PHASE = { bet1: '1. Setzrunde', draw: 'Tauschen', bet2: '2. Setzrunde', showdown: 'Aufdecken' };
  function renderPoker() {
    const d = S.data;
    const t = d.table;
    const m = d.mine;
    const hd = d.hand;
    if (!S.buyIn) S.buyIn = t.buyInMin;
    const seats = U.arr(d.seats).map((s) => {
      if (s.empty) return h('div', { class: 'seat empty', text: `Platz ${s.n} frei` });
      const cls = 'seat' + (s.isTurn ? ' turn' : '') + (s.me ? ' me' : '') + (s.folded ? ' folded' : '');
      return h('div', { class: cls },
        h('div', { class: 'nm' }, h('span', { text: s.name }), s.button ? badge('Geber', null) : null),
        h('div', { class: 'st', text: `Stack ${U.money(s.stack)}${s.bet ? ' · Einsatz ' + U.money(s.bet) : ''}` }),
        h('div', { class: 'st', text: s.folded ? 'ausgestiegen' : s.inHand ? (s.drew !== undefined && s.drew !== null ? `tauschte ${s.drew}` : 'im Spiel') : s.sitOut ? 'setzt aus (Stack zu klein)' : s.leaving ? 'steht auf' : 'wartet' }),
        s.cards ? h('div', { class: 'hand' }, ...U.arr(s.cards).map((c) => card(c, { small: true }))) : null,
        s.handLabel && s.cards ? h('div', { class: 'small', text: s.handLabel }) : null);
    });
    const kids = [];
    kids.push(h('div', { class: 'pot', text: hd ? `${PHASE[hd.phase] || hd.phase} · Topf ${U.money(hd.pot)}` : (d.waiting || 'Nächste Hand gleich …') }));
    if (hd && hd.deadline && hd.phase !== 'showdown') kids.push(h('div', { class: 'small', style: 'text-align:center' }, h('span', { class: 'timer', 'data-deadline': hd.deadline, text: `${secondsLeft(hd.deadline)} s` }), ' für den Zug'));
    kids.push(h('div', { class: 'seats' }, ...seats));
    if (m && m.cards) {
      kids.push(h('h3', { text: `Eure Karten – ${m.handLabel || ''}` }));
      kids.push(handEl(m.cards, { pick: !!m.canDraw, mk: (i) => ({ sel: S.pick.has(i + 1), onclick: m.canDraw ? () => { if (S.pick.has(i + 1)) S.pick.delete(i + 1); else if (S.pick.size < t.maxDiscard) S.pick.add(i + 1); render(); } : null }) }));
    }
    const row = h('div', { class: 'btn-row' });
    if (m && m.actions) {
      const a = m.actions;
      if (a.fold) row.append(btn('Aussteigen', () => run(U.call('pkAct', t.id, 'fold')), 'danger'));
      if (a.check) row.append(btn('Schieben', () => run(U.call('pkAct', t.id, 'check')), 'ghost'));
      if (a.call) row.append(btn(`Mitgehen ${U.money(m.toCall)}`, () => run(U.call('pkAct', t.id, 'call'))));
      if (a.bet) row.append(btn(`Setzen ${U.money(m.unit)}`, () => run(U.call('pkAct', t.id, 'bet'))));
      if (a.raise) row.append(btn(`Erhöhen auf ${U.money((hd.level + 1) * hd.unit)}`, () => run(U.call('pkAct', t.id, 'raise'))));
    } else if (m && m.canDraw) {
      row.append(btn(S.pick.size ? `${S.pick.size} Karte(n) tauschen` : 'Behalten', async () => {
        const idx = [...S.pick];
        const r = await run(U.call('pkDraw', t.id, idx.length ? idx : false));
        if (r.ok) S.pick.clear();
        render();
      }));
      row.append(h('span', { class: 'small', text: `Karten anklicken, höchstens ${t.maxDiscard}.` }));
    }
    kids.push(row);
    if (d.last) kids.push(h('p', { class: 'small', text: `Letzte Hand: ${U.arr(d.last.winners).join(', ')} gewinnt ${U.money(d.last.pot - d.last.rake)} (${d.last.label})${d.last.rake ? ', Rake ' + U.money(d.last.rake) : ''}.` }));

    const sideKids = [h('h2', { text: t.label }),
      kv([['Ante', U.money(t.ante)], ['Limits', `${U.money(t.smallBet)} / ${U.money(t.bigBet)}`], ['Erhöhungen', `höchstens ${t.maxRaises}`], ['Mindest-Stack', U.money(t.minStack)],
        ['Einstieg', `${U.money(t.buyInMin)} – ${U.money(t.buyInMax)}`], ['Rake', `${t.rakeBp / 100} % (max. ${U.money(t.rakeCap)})`], ['Bargeld', U.money(d.cash)]]),
      t.dealer ? h('div', { class: 'note', text: 'An diesem Tisch gibt ein Croupier.' }) : null];
    if (!m) {
      sideKids.push(h('h3', { text: 'Platz nehmen' }), U.field('Einstieg in Dollar', U.moneyInp(S.buyIn, (v) => { S.buyIn = v; }, { min: (t.buyInMin / 100).toFixed(2), max: (t.buyInMax / 100).toFixed(2) })),
        h('div', { class: 'actions' }, btn('Hinsetzen', () => run(U.call('pkSit', t.id, S.buyIn || t.buyInMin)), '', t.open ? {} : { disabled: true })));
    } else {
      sideKids.push(h('h3', { text: 'Euer Platz' }), kv([['Stack', U.money(m.stack)]]));
      if (!m.inHand) sideKids.push(U.field('Nachkaufen in Dollar', U.moneyInp(S.rebuy, (v) => { S.rebuy = v; })), h('div', { class: 'actions' }, btn('Nachkaufen', () => run(U.call('pkRebuy', t.id, S.rebuy || 0)), 'ghost')));
      sideKids.push(h('div', { class: 'actions' }, btn(m.inHand ? 'Aussteigen & aufstehen' : 'Aufstehen & auszahlen', async () => {
        if (m.inHand && !(await U.confirm('Aufstehen', 'Ihr gebt die laufende Hand auf. Euer Stack wird nach der Hand ausgezahlt.', 'Aufstehen', true))) return;
        const r = await run(U.call('pkLeave', t.id));
        if (r.ok && r.data && r.data.left) { U.toast(`Ausgezahlt: ${U.money(r.data.amount)}`, 'success'); close(); }
      }, 'danger')));
    }
    fill(h('section', { class: 'felt' }, ...kids), side(...sideKids));
  }

  // ---------------------------------------------------------------------------
  // Rahmen
  // ---------------------------------------------------------------------------
  function tabs(list) {
    if (!list) { $('tabs').replaceChildren(); return; }
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  function render() {
    if (!S.view || !S.data) return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    if (S.view === 'bar') {
      $('sa-title').textContent = d.saloon.label;
      $('sa-sub').replaceChildren(badge(d.saloon.npc ? 'Städtischer Betrieb' : 'Wirtshaus', null), d.npcOpen ? badge('Wirt schenkt aus', 'ok') : badge('Bedienung', 'ok'));
      tabs(barTabs());
      if (S.tab === 'serve') renderServe();
      else if (S.tab === 'stock') renderStock();
      else if (S.tab === 'tables') renderTables();
      else if (S.tab === 'ledger') renderLedger();
      else renderMenu();
    } else if (S.view === 'blackjack') {
      $('sa-title').textContent = d.table.label;
      $('sa-sub').replaceChildren(...[badge(d.table.saloon, null), d.table.open ? null : badge('geschlossen', 'err')].filter(Boolean));
      tabs(null);
      renderBlackjack();
    } else if (S.view === 'poker') {
      $('sa-title').textContent = d.table.label;
      $('sa-sub').replaceChildren(...[badge(d.table.saloon, null), badge('Five Card Draw', null), d.table.open ? null : badge('geschlossen', 'err')].filter(Boolean));
      tabs(null);
      renderPoker();
    }
  }

  function tickTimers() {
    for (const el of content.querySelectorAll('[data-deadline]')) el.textContent = `${secondsLeft(el.getAttribute('data-deadline'))} s`;
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    syncClock(S.data);
    S.busy = false;
    S.tab = 'menu';
    S.qty = {};
    S.prices = {};
    S.pick = new Set();
    S.bet = 0;
    S.buyIn = 0;
    S.serve = { target: '', item: '', qty: 1 };
    app.classList.remove('rm-hidden');
    clearInterval(S.timer);
    S.timer = setInterval(tickTimers, 1000);
    render();
    setTimeout(() => content.focus(), 0);
  }

  function state(data) {
    if (!S.view || S.view === 'bar' || !data || !data.table) return;
    const wasDraw = S.data && S.data.mine && S.data.mine.canDraw;
    S.data = data;
    syncClock(data);
    if (!(data.mine && data.mine.canDraw) || !wasDraw) S.pick.clear();
    if (!U.modalOpen()) render();
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    state: (m) => state(m.data),
  });
})();
