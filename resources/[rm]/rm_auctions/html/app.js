/*
  rm_auctions :: app.js
  Ansichten: 'house' (Katalog, Einliefern, Meine Lose, Saal), 'catalogue' (nur lesen, /auktionen), 'merchant' (fahrender Händler).
  Alle Werte kommen vom Server; Texte per textContent. Restzeiten laufen lokal weiter (Versatz zur Serverzeit).
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    invalid_house: 'Unbekanntes Auktionshaus.', not_at_counter: 'Ihr steht nicht an der Theke.', not_in_hall: 'Ihr seid nicht im Saal.',
    invalid_input: 'Ungültige Eingabe.', invalid_kind: 'Ungültige Auktionsart.', live_disabled: 'Saal-Auktionen sind abgeschaltet.',
    invalid_price: 'Ungültiger Startpreis.', invalid_reserve: 'Ungültiger Mindestpreis.', reserve_below_start: 'Der Mindestpreis liegt unter dem Startpreis.',
    invalid_duration: 'Ungültige Laufzeit.', too_many_lots: 'Ihr habt schon zu viele Lose im Haus.', nothing_selected: 'Nichts ausgewählt.',
    invalid_slot: 'Ein Gegenstand hat sich verändert.', item_not_allowed: 'Das darf nicht versteigert werden.', not_enough_money: 'Nicht genug Geld.',
    too_many_items: 'Zu viele Stapel für ein Los.', too_heavy: 'Das Los ist zu schwer.', item_changed: 'Das Inventar hat sich verändert.',
    invalid_count: 'Ungültige Anzahl.', invalid_lot: 'Unbekanntes oder beendetes Los.', cannot_cancel: 'Nur ohne Gebote zurückziehbar.',
    lot_closed: 'Die Auktion ist beendet.', own_lot: 'Auf eigene Lose kann nicht geboten werden.', staff_cannot_bid: 'Das Haus bietet nicht mit.',
    already_leading: 'Ihr führt bereits.', bid_too_low: 'Das Gebot ist zu niedrig.', outbid_race: 'Jemand war schneller – bitte erneut bieten.',
    invalid_bid: 'Ungültiges Gebot.', nothing_to_collect: 'Hier liegt nichts für Euch.', wrong_house: 'Das Los liegt in einem anderen Haus.',
    inventory_full: 'Ihr könnt das nicht tragen.', lot_on_stage: 'Gerade im Saal aufgerufen.', session_running: 'Der Saal ist schon eröffnet.',
    already_hosting: 'Ihr leitet bereits einen Saal.', no_session: 'Kein Saal eröffnet.', not_host: 'Nur der Auktionator.', no_lot: 'Kein Los aufgerufen.',
    no_bids: 'Noch kein Gebot.', already_called: 'Schon zweimal aufgerufen.', too_soon: 'Noch etwas warten.', not_called: 'Erst zweimal aufrufen.',
    settle_failed: 'Abrechnung fehlgeschlagen.', invalid_merchant: 'Kein Händler hier.', not_at_merchant: 'Ihr steht nicht beim Händler.',
    not_in_stock: 'Nicht im Angebot.', sold_out: 'Ausverkauft.', not_buying: 'Kauft der Händler nicht.', item_missing: 'Das habt Ihr nicht dabei.',
    daily_cap: 'Für heute kauft der Händler Euch nichts mehr ab.', merchant_broke: 'Der Händler hat kein Geld mehr.', payment_failed: 'Zahlung fehlgeschlagen.',
    quota_exhausted: 'Tageskontingent für Zuschläge erschöpft.', no_capability: 'Dazu fehlt Euch das Recht (oder Ihr seid nicht im Dienst).',
  });

  const S = { open: false, view: null, data: null, tab: 'catalog', busy: false, offset: 0, picks: {}, form: null };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const nowS = () => Math.floor(Date.now() / 1000) + S.offset;
  const left = (ts) => {
    const s = Math.max(0, Number(ts) - nowS());
    if (s <= 0) return 'beendet';
    const d = Math.floor(s / 86400), hh = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
    return d > 0 ? `${d} T ${hh} Std` : (hh > 0 ? `${hh} Std ${m} Min` : `${m}:${String(sec).padStart(2, '0')} Min`);
  };
  const clock = (ts) => h('span', { class: 'clock', 'data-ends': String(ts), text: left(ts) });

  setInterval(() => {
    if (!S.open) return;
    document.querySelectorAll('.clock[data-ends]').forEach((el) => { el.textContent = left(el.getAttribute('data-ends')); });
  }, 1000);

  function hide() { S.open = false; S.view = null; S.data = null; U.closeModal(null); app.classList.add('rm-hidden'); }
  function close() { if (!S.open) return; hide(); U.post('au:close', {}); }
  $('btn-close').addEventListener('click', close);

  async function run(promise) {
    if (S.busy) return { ok: false };
    S.busy = true;
    render();
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && S.open) {
      if (r.data.view) { S.data = Object.assign(r.data.view, { tab: S.tab }); S.offset = (Number(S.data.now) || 0) - Math.floor(Date.now() / 1000); }
      if (r.data.result && r.data.result.label) U.toast(r.data.result.label, 'success');
    }
    if (S.open) render();
    return r;
  }
  const dis = (cond) => (cond && !S.busy ? {} : { disabled: true });

  function itemsLine(items) { return U.arr(items).map((i) => `${i.count}× ${i.label}`).join(', '); }

  // ---------------------------------------------------------------------------
  // Katalog
  // ---------------------------------------------------------------------------
  async function bidDialog(lot, live) {
    let amount = lot.minNext;
    const body = h('div', null, h('p', { text: lot.summary }),
      kv([['Höchstgebot', lot.high > 0 ? U.money(lot.high) : 'noch keins'], ['Mindestens', U.money(lot.minNext)]]),
      U.field('Euer Gebot ($)', U.moneyInp(amount, (v) => { amount = v; })),
      h('p', { class: 'small', text: 'Das Geld wird sofort einbehalten (Konto, sonst Bargeld) und zurückgebucht, sobald Euch jemand überbietet.' }));
    const r = await U.modal('Gebot abgeben', body, [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Bieten', value: true, cls: 'rm-btn', primary: true }]);
    if (!r || !amount) return;
    if (live) run(U.call('lBid', S.data.house, amount));
    else run(U.call('aBid', S.data.house, lot.id, amount));
  }

  async function withdrawDialog(lot) {
    const reason = await U.prompt('Los zurückziehen', 'Begründung (wird protokolliert)', '');
    if (reason) run(U.call('aWithdraw', S.data.house, lot.id, reason));
  }

  function lotCard(lot, opts) {
    opts = opts || {};
    const stamp = lot.leading ? h('div', { class: 'stamp ok', text: 'Ihr führt' }) : (lot.mine ? h('div', { class: 'stamp', text: 'Eigenes Los' }) : null);
    return h('div', { class: 'card' }, stamp,
      h('div', { class: 'name', text: `#${lot.id} · ${lot.summary}` }),
      h('div', { class: 'meta', text: `${lot.houseLabel} · ${lot.seller}${lot.note ? ' · ' + lot.note : ''}` }),
      h('div', { class: 'small', text: itemsLine(lot.items) }),
      kv([['Höchstgebot', lot.high > 0 ? `${U.money(lot.high)} (${lot.bids} Gebot${lot.bids === 1 ? '' : 'e'})` : `Ausruf ${U.money(lot.start)}`],
        ['Restzeit', lot.kind === 'timed' && lot.status === 'open' ? clock(lot.endsAt) : (lot.statusLabel || '–')],
        ['Mindestpreis', lot.hasReserve ? (lot.reserveMet ? 'erreicht' : 'noch nicht erreicht') : 'keiner']]),
      lot.extensions > 0 ? h('div', { class: 'small', text: `Verlängert (${lot.extensions}×) wegen später Gebote.` }) : null,
      opts.actions ? h('div', { class: 'actions' }, ...opts.actions.filter(Boolean)) : null);
  }

  function renderCatalog(readOnly) {
    const d = S.data;
    const lots = U.arr(d.lots);
    const can = d.can || {};
    fill(panel(h('h2', { text: 'Laufende Auktionen' }),
      lots.length ? h('div', { class: 'cards' }, ...lots.map((l) => lotCard(l, { actions: readOnly ? null : [
        btn(`Bieten (ab ${U.money(l.minNext)})`, () => bidDialog(l, false), '', dis(!l.mine && !l.leading && l.status === 'open')),
        can.hammer ? btn('Zurückziehen', () => withdrawDialog(l), 'ghost danger', dis(true)) : null] })))
        : h('p', { class: 'small', text: 'Zurzeit läuft keine schriftliche Auktion.' }),
      readOnly ? h('p', { class: 'small', text: 'Gebote nimmt jede Auktionshaus-Theke entgegen.' }) : null));
  }

  // ---------------------------------------------------------------------------
  // Einliefern
  // ---------------------------------------------------------------------------
  function feeOf(start, lim) { return Math.min(lim.feeMax, Math.max(lim.feeMin, Math.floor((Number(start) || 0) * lim.feeBp / 10000))); }

  function renderConsign() {
    const d = S.data;
    const lim = d.limits || {};
    if (!S.form) S.form = { kind: 'timed', start: lim.startMin || 100, reserve: 0, hours: lim.defaultHours || 24, note: '' };
    const f = S.form;
    const inv = U.arr(d.inventory);
    const chosen = Object.keys(S.picks).length;
    const rows = inv.map((it) => {
      const on = S.picks[it.slot] !== undefined;
      return h('tr', { class: it.allowed ? '' : 'off' },
        h('td', null, U.chk('', on, (v) => {
          if (v) { if (Object.keys(S.picks).length >= (lim.maxStacks || 5)) { U.toast('Höchstens ' + lim.maxStacks + ' Stapel je Los.', 'error'); render(); return; } S.picks[it.slot] = it.count; }
          else delete S.picks[it.slot];
          render();
        }, it.allowed ? {} : { disabled: true })),
        h('td', { text: it.label }), h('td', { class: 'td-right', text: `${it.count}×` }),
        h('td', null, on && it.count > 1 ? U.num(S.picks[it.slot], (v) => { S.picks[it.slot] = Math.max(1, Math.min(it.count, Number(v) || 1)); }, { min: 1, max: it.count, style: 'width:70px' })
          : (it.allowed ? null : h('span', { class: 'small', text: 'nicht erlaubt' }))));
    });
    const kinds = [{ value: 'timed', label: 'Schriftlich (mit Laufzeit)' }];
    if (lim.live) kinds.push({ value: 'live', label: 'Saal-Auktion (Auktionator)' });
    fill(panel(h('h2', { text: 'Euer Inventar' }),
      inv.length ? h('table', { class: 'tbl' }, h('tbody', null, ...rows)) : h('p', { class: 'small', text: 'Ihr tragt nichts bei Euch.' })),
    side(h('h2', { text: 'Einliefern' }),
      h('div', { class: 'form' },
        U.field('Art', U.sel(kinds, f.kind, (v) => { f.kind = v; render(); })),
        U.field('Ausruf / Startpreis ($)', U.moneyInp(f.start, (v) => { f.start = v; })),
        U.field('Mindestpreis ($, 0 = keiner)', U.moneyInp(f.reserve, (v) => { f.reserve = v || 0; })),
        f.kind === 'timed' ? U.field('Laufzeit', U.sel(U.arr(lim.hours).map((x) => ({ value: x, label: `${x} Stunden` })), f.hours, (v) => { f.hours = Number(v); })) : null,
        U.field('Beschreibung (optional)', U.inp(f.note, (v) => { f.note = v; }, { maxlength: 150 }))),
      kv([['Ausgewählt', `${chosen} Stapel`], ['Einliefergebühr', U.money(feeOf(f.start, lim))], ['Provision bei Verkauf', `${(lim.commissionBp || 0) / 100} %`]]),
      h('p', { class: 'small', text: 'Die Gebühr wird nicht erstattet. Unverkaufte Lose holt Ihr hier wieder ab. Nicht abgeholte Ware verfällt nach ' + (lim.pickupDays || 21) + ' Tagen.' }),
      h('div', { class: 'actions' }, btn('Einliefern', async () => {
        const picks = Object.entries(S.picks).map(([slot, count]) => ({ slot: Number(slot), count: Number(count) }));
        if (!await U.confirm('Einliefern', `${picks.length} Stapel für ${U.money(f.start)} einliefern? Gebühr ${U.money(feeOf(f.start, lim))}.`, 'Einliefern')) return;
        const r = await run(U.call('aConsign', d.house, picks, { kind: f.kind, start: f.start, reserve: f.reserve, hours: f.hours, note: f.note }));
        if (r.ok) { S.picks = {}; render(); }
      }, '', dis(chosen > 0 && f.start > 0)))));
  }

  // ---------------------------------------------------------------------------
  // Meine Lose, Gebote, Abholung
  // ---------------------------------------------------------------------------
  function renderMine(readOnly) {
    const d = S.data;
    const pickups = U.arr(d.pickups), mine = U.arr(d.mine), bids = U.arr(d.bids);
    fill(panel(h('h2', { text: 'Zur Abholung' }),
      pickups.length ? h('table', { class: 'tbl' }, h('tbody', null, ...pickups.map((l) => h('tr', null,
        h('td', { text: `#${l.id}` }), h('td', { text: l.summary }), h('td', { class: 'small', text: `${l.houseLabel} · bis ${U.fmtDate(l.pickupUntil)}` }),
        h('td', null, readOnly ? badge(l.statusLabel) : btn('Abholen', () => run(U.call('aPickup', d.house, l.id)), '', dis(l.house === d.house)))))))
        : h('p', { class: 'small', text: 'Nichts abzuholen.' }),
      h('h2', { text: 'Eure Gebote' }),
      bids.length ? h('table', { class: 'tbl' }, h('tbody', null, ...bids.map((b) => h('tr', null, h('td', { text: `#${b.lot}` }), h('td', { text: b.summary }),
        h('td', { class: 'td-right', text: U.money(b.amount) }), h('td', null, b.kind === 'timed' ? clock(b.endsAt) : badge('Saal')), h('td', { class: 'small', text: b.funds === 'bank' ? 'Konto' : 'Bargeld' })))))
        : h('p', { class: 'small', text: 'Ihr führt bei keinem Los.' })),
    readOnly ? null : side(h('h2', { text: 'Eure Einlieferungen' }),
      mine.length ? h('ul', { class: 'list' }, ...mine.map((l) => h('li', null,
        h('span', { text: `#${l.id} ${l.summary}` }),
        h('span', null, badge(l.statusLabel, l.status === 'sold' ? 'ok' : null),
          (l.status === 'open' || l.status === 'queued') && l.bids === 0 ? btn('Zurückziehen', async () => {
            if (await U.confirm('Zurückziehen', `Los #${l.id} zurückziehen? Die Gebühr bleibt beim Haus.`, 'Zurückziehen', true)) run(U.call('aCancel', d.house, l.id));
          }, 'ghost', dis(true)) : null))))
        : h('p', { class: 'small', text: 'Keine Einlieferungen.' })));
  }

  // ---------------------------------------------------------------------------
  // Saal
  // ---------------------------------------------------------------------------
  function renderLive() {
    const d = S.data;
    const live = d.live;
    const can = d.can || {};
    if (!live) {
      return fill(panel(h('h2', { text: 'Saal-Auktion' }), h('p', { text: 'Der Saal ist geschlossen.' }),
        can.host ? h('div', { class: 'actions' }, btn('Saal eröffnen', () => run(U.call('lOpen', d.house)), '', dis(true)))
          : h('p', { class: 'small', text: 'Sobald ein Auktionator den Saal eröffnet, könnt Ihr hier mitbieten.' }),
        queuePanel(false)));
    }
    const lot = live.lot;
    const host = d.isHost;
    const stage = lot ? h('div', { class: 'stage' },
      h('div', { class: 'name', text: `Los #${lot.id}: ${lot.summary}` }),
      h('div', { class: 'small', text: itemsLine(lot.items) + (lot.note ? ' · ' + lot.note : '') }),
      h('div', { class: 'bigbid', text: lot.high > 0 ? U.money(lot.high) : `Ausruf ${U.money(lot.start)}` }),
      h('div', { class: 'calls' }, ...[1, 2].map((n) => h('span', { class: 'call' + (lot.calls >= n ? ' on' : ''), text: n === 1 ? 'Zum Ersten' : 'Zum Zweiten' }))),
      kv([['Gebote', String(lot.bids)], ['Mindestens', U.money(lot.minNext)], ['Mindestpreis', lot.hasReserve ? (lot.reserveMet ? 'erreicht' : 'noch nicht') : 'keiner']]),
      d.staff ? h('p', { class: 'small', text: 'Mitarbeitende des Hauses bieten nicht mit.' }) : h('div', { class: 'actions' },
        btn(`Bieten: ${U.money(lot.minNext)}`, () => run(U.call('lBid', d.house, lot.minNext)), '', dis(true)),
        btn('Eigenes Gebot …', () => bidDialog({ summary: lot.summary, high: lot.high, minNext: lot.minNext }, true), 'ghost', dis(true))))
      : h('p', { class: 'small', text: 'Der Auktionator bereitet das nächste Los vor.' });
    fill(panel(h('h2', { text: `Saal – Auktionator: ${live.host}` }), stage),
      host ? side(h('h2', { text: 'Leitung' }),
        lot ? h('div', { class: 'actions' },
          btn(lot.calls === 0 ? 'Zum Ersten' : 'Zum Zweiten', () => run(U.call('lCall', d.house)), '', dis(lot.bids > 0 && lot.calls < 2)),
          btn(lot.bids > 0 ? 'Zuschlag' : 'Ohne Gebot zurück', () => run(U.call('lHammer', d.house)), '', dis(lot.bids === 0 || lot.calls >= 2)),
          btn('Zurückstellen', () => run(U.call('lPass', d.house)), 'ghost', dis(true))) : null,
        queuePanel(!lot),
        h('div', { class: 'actions' }, btn('Saal schließen', async () => {
          if (await U.confirm('Saal schließen', 'Ein laufendes Los geht zurück, alle Gebote darauf werden erstattet.', 'Schließen', true)) run(U.call('lClose', d.house));
        }, 'ghost danger', dis(true)))) : side(h('h2', { text: 'Warteschlange' }), queuePanel(false)));
  }

  function queuePanel(canPresent) {
    const q = U.arr(S.data.queue);
    if (!q.length) return h('p', { class: 'small', text: 'Keine Saal-Lose in der Warteschlange.' });
    return h('ul', { class: 'list' }, ...q.map((l) => h('li', null, h('span', { text: `#${l.id} ${l.summary} – ${U.money(l.start)}` }),
      canPresent ? btn('Aufrufen', () => run(U.call('lPresent', S.data.house, l.id)), '', dis(!l.mine)) : null)));
  }

  // ---------------------------------------------------------------------------
  // Händler
  // ---------------------------------------------------------------------------
  function renderMerchant() {
    const d = S.data;
    const qty = S.qty || (S.qty = {});
    fill(panel(h('h2', { text: 'Angebot' }),
      h('table', { class: 'tbl' }, h('thead', null, h('tr', null, h('th', { text: 'Ware' }), h('th', { text: 'Preis' }), h('th', { text: 'Vorrat' }), h('th', { text: '' }))),
        h('tbody', null, ...U.arr(d.stock).map((s) => h('tr', null, h('td', { text: s.label }), h('td', { class: 'td-right', text: U.money(s.price) }),
          h('td', { class: 'td-right', text: s.left > 0 ? String(s.left) : 'ausverkauft' }),
          h('td', null, h('div', { class: 'row-inline' }, U.num(qty['b' + s.item] || 1, (v) => { qty['b' + s.item] = Math.max(1, Math.min(s.left, Number(v) || 1)); }, { min: 1, max: Math.max(1, s.left), style: 'width:60px' }),
            btn('Kaufen', () => run(U.call('mBuy', d.merchant, s.item, qty['b' + s.item] || 1)), '', dis(s.left > 0)))))))),
      h('p', { class: 'small', text: `Weiter geht es ${U.fmtDate(d.endsAt)} (in ${left(d.endsAt)}).` })),
    side(h('h2', { text: 'Ankauf' }), kv([['Heute noch', U.money(d.dailyLeft)], ['Kasse des Händlers', U.money(d.stayLeft)]]),
      U.arr(d.buys).length ? h('table', { class: 'tbl' }, h('tbody', null, ...U.arr(d.buys).map((b) => h('tr', null,
        h('td', { text: `${b.label} (${b.have})` }), h('td', { class: 'td-right', text: U.money(b.price) }),
        h('td', null, btn('Verkaufen', () => run(U.call('mSell', d.merchant, b.item, Math.max(1, b.have))), 'ghost', dis(b.have > 0 && d.dailyLeft >= b.price))))))) : null));
  }

  // ---------------------------------------------------------------------------
  function render() {
    if (!S.open || !S.data) return;
    const d = S.data;
    let tabs = [];
    if (S.view === 'house') tabs = [['catalog', 'Katalog'], ['consign', 'Einliefern'], ['mine', 'Meine Lose'], ['live', 'Saal']];
    else if (S.view === 'catalogue') tabs = [['catalog', 'Katalog'], ['mine', 'Gebote & Abholung']];
    if (tabs.length && !tabs.find(([k]) => k === S.tab)) S.tab = tabs[0][0];
    $('tabs').replaceChildren(...tabs.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
    $('au-title').textContent = S.view === 'merchant' ? d.label : (S.view === 'catalogue' ? 'Auktionskatalog' : d.label);
    const sub = [];
    if (S.view === 'house') {
      if (d.staff) sub.push(badge('Auktionshaus', 'ok'));
      if (d.live) sub.push(badge(d.live.lot ? 'Saal: Los läuft' : 'Saal geöffnet', 'ok'));
    } else if (S.view === 'merchant') sub.push(badge(d.place));
    $('au-sub').replaceChildren(...sub);
    if (S.view === 'merchant') return renderMerchant();
    if (S.view === 'catalogue') return S.tab === 'mine' ? renderMine(true) : renderCatalog(true);
    ({ catalog: () => renderCatalog(false), consign: renderConsign, mine: () => renderMine(false), live: renderLive }[S.tab])();
  }

  function open(view, data) {
    U.closeModal(null);
    S.open = true;
    S.view = view;
    S.data = data || {};
    S.tab = (data && data.tab) || (view === 'house' ? 'catalog' : 'catalog');
    S.busy = false;
    S.picks = {};
    S.qty = {};
    S.form = null;
    S.offset = (Number(S.data.now) || Math.floor(Date.now() / 1000)) - Math.floor(Date.now() / 1000);
    $('frame').classList.toggle('medium', view === 'merchant');
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.open, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    live: (m) => {
      const x = m.data || {};
      if (!S.open || S.view !== 'house' || !S.data || x.house !== S.data.house) return;
      S.data.live = x.live || null;
      if (!S.busy) render();
    },
  });
})();
