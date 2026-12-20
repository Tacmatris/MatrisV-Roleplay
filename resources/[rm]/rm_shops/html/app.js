/*
  rm_shops :: app.js
  Laden-Oberflaeche: Waren + Rechnung, Ankauf, Verwaltung (Personal), Kassenbuch.
  Alle Daten per textContent; jede Aktion wird serverseitig erneut geprueft.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge } = U;

  U.addReasons({
    unknown_shop: 'Diesen Laden gibt es nicht.', not_ready: 'Der Laden ist noch nicht bereit.', shop_closed: 'Der Laden ist geschlossen.',
    no_staff: 'Gerade ist kein Personal da.', invalid_cart: 'Ungültiger Warenkorb.', cart_too_large: 'Zu viele Positionen.',
    empty_cart: 'Der Warenkorb ist leer.', item_unavailable: 'Diese Ware ist nicht im Angebot.', out_of_stock: 'Nicht genug auf Lager.',
    amount_too_high: 'Betrag zu hoch.', price_changed: 'Die Preise haben sich geändert – bitte prüfen.',
    prescription_required: 'Für diese Arznei brauchst du ein gültiges Rezept.', prescription_invalid: 'Das Rezept ist nicht (mehr) gültig.',
    delivery_failed: 'Ausgabe fehlgeschlagen – Geld zurückerstattet.', no_buyback: 'Dieser Laden kauft nichts an.',
    not_buying: 'Diese Ware wird nicht angekauft.', stock_full: 'Das Lager ist voll.', daily_limit: 'Tageslimit erreicht.',
    shop_no_funds: 'Die Ladenkasse reicht nicht.', payout_failed: 'Auszahlung fehlgeschlagen.', unlimited_stock: 'Unbegrenzter Bestand.',
    no_wholesale: 'Kein Großhandel für diese Ware.', price_out_of_bounds: 'Preis außerhalb der erlaubten Spanne.', invalid_input: 'Ungültige Eingabe.',
  });

  const CATS = { food: 'Lebensmittel', drink: 'Getränke', tools: 'Ausrüstung', horse: 'Pferdebedarf', medicine: 'Arznei', herbs: 'Kräuter', misc: 'Sonstiges' };
  const MODES = { staff: ['Personal anwesend', 'ok'], self: ['Selbstbedienung', 'warn'], npc: ['Händler', ''] };

  const S = { open: false, data: null, tab: 'buy', cart: new Map(), filter: '', receipt: false, ledger: null, busy: false, sellQty: {} };
  const $ = U.$;

  // ---------------------------------------------------------------------------
  // Hilfen
  // ---------------------------------------------------------------------------
  const items = () => U.arr(S.data && S.data.items);
  const itemByName = (n) => items().find((i) => i.name === n);
  const caps = () => (S.data && S.data.staff && S.data.staff.caps) || {};
  const hasCap = (c) => Object.prototype.hasOwnProperty.call(caps(), c);

  function setStatus(msg, type) {
    const el = $('status-line');
    el.textContent = msg || '';
    el.className = type || '';
    clearTimeout(setStatus.t);
    if (msg) setStatus.t = setTimeout(() => { el.textContent = ''; el.className = ''; }, 7000);
  }
  function fail(r) {
    let msg = U.reason(r && r.data);
    if (r && r.data === 'price_out_of_bounds' && r.extra) msg += ` (${money(r.extra.min)} – ${money(r.extra.max)})`;
    if (r && (r.data === 'stock_full' || r.data === 'daily_limit') && typeof r.extra === 'number') msg += ` (noch ${r.data === 'daily_limit' ? money(r.extra) : r.extra})`;
    if (r && r.data && typeof r.extra === 'string') { const it = itemByName(r.extra); if (it) msg += ` – ${it.label}`; }
    setStatus(msg, 'error');
  }

  function cartLines() {
    const out = [];
    for (const [name, count] of S.cart) {
      const it = itemByName(name);
      if (it && count > 0) out.push({ it, count, sum: it.price * count });
    }
    return out;
  }
  const cartTotal = () => cartLines().reduce((a, l) => a + l.sum, 0);

  function addToCart(it, n) {
    if (!it.enabled) return;
    const cur = S.cart.get(it.name) || 0;
    const max = Math.min(it.stock === undefined || it.stock === null ? Infinity : it.stock, S.data.limits.maxCount);
    const next = Math.max(0, Math.min(cur + n, max));
    if (next === 0) S.cart.delete(it.name); else S.cart.set(it.name, next);
    if (!S.cart.has(it.name) && cur === 0 && n > 0) setStatus('Nicht vorrätig.', 'error');
    if (S.cart.size > S.data.limits.maxLines) { S.cart.delete(it.name); setStatus(U.reason('cart_too_large'), 'error'); }
    render();
  }

  function itemImage(name, label) {
    const img = h('img', { src: `https://cfx-nui-ox_inventory/web/images/${encodeURIComponent(name)}.png`, alt: '' });
    const glyph = h('span', { class: 'glyph rm-hidden', text: (label || '?').charAt(0) });
    img.addEventListener('error', () => { img.remove(); glyph.classList.remove('rm-hidden'); });
    return h('div', { class: 'img' }, img, glyph);
  }

  // ---------------------------------------------------------------------------
  // Kopf + Reiter
  // ---------------------------------------------------------------------------
  function visibleTabs() {
    const t = [{ id: 'buy', label: 'Waren' }];
    if (S.data.buyback && items().some((i) => i.buy > 0 && i.enabled)) t.push({ id: 'sell', label: 'Ankauf' });
    if (S.data.staff) t.push({ id: 'staff', label: 'Verwaltung' });
    if (hasCap('shop.manage')) t.push({ id: 'ledger', label: 'Kassenbuch' });
    return t;
  }

  function renderHeader() {
    $('shop-title').textContent = S.data.label;
    const sub = $('shop-sub');
    const m = MODES[S.data.mode];
    sub.replaceChildren(...[
      S.data.mode ? badge(m[0], m[1]) : badge(U.reason(S.data.closedReason), 'err'),
      S.data.mode === 'self' && S.data.markup ? badge(`+${S.data.markup}% Aufschlag`, 'warn') : null,
      badge(`Steuer ${Number(S.data.taxPercent).toLocaleString('de-DE')}%`),
      S.data.currency === 'gold' ? badge('Zahlung in Gold', 'warn') : null,
      S.data.staff && S.data.staff.funds !== undefined && S.data.staff.funds !== null ? badge(`Ladenkasse ${money(S.data.staff.funds)}`, 'ok') : null,
    ].filter(Boolean)); // null wuerde replaceChildren als Text "null" einfuegen
    const tabs = visibleTabs();
    if (!tabs.find((t) => t.id === S.tab)) S.tab = 'buy';
    $('tabs').replaceChildren(...tabs.map((t, i) => h('button', {
      class: 'rm-tab' + (S.tab === t.id ? ' active' : ''), role: 'tab', type: 'button', 'aria-selected': S.tab === t.id ? 'true' : 'false',
      text: `${i + 1} ${t.label}`, onclick: () => switchTab(t.id),
    })));
  }

  function switchTab(id) {
    S.tab = id;
    if (id === 'ledger') loadLedger();
    render();
  }

  // ---------------------------------------------------------------------------
  // Waren + Rechnung
  // ---------------------------------------------------------------------------
  function renderBuy() {
    const search = U.inp(S.filter, (v) => { S.filter = v; renderGrid(); }, { id: 'search', placeholder: 'Ware suchen …', 'aria-label': 'Ware suchen' });
    const grid = h('div', { class: 'grid rm-scroll', id: 'grid' });
    const catalog = h('section', { class: 'catalog' }, h('div', { class: 'toolbar' }, search), grid);
    const bill = h('section', { class: 'bill rm-parchment', id: 'bill' });
    $('content').replaceChildren(catalog, bill);
    renderGrid();
    renderBill();
  }

  function renderGrid() {
    const grid = $('grid');
    if (!grid) return;
    const f = S.filter.trim().toLowerCase();
    const list = items().filter((i) => i.enabled && (!f || i.label.toLowerCase().includes(f)));
    const kids = [];
    let cat = null;
    for (const it of list) {
      if (it.category !== cat) { cat = it.category; kids.push(h('div', { class: 'cat-head', text: CATS[cat] || cat })); }
      const soldout = it.stock !== undefined && it.stock !== null && it.stock <= 0;
      const inCart = S.cart.get(it.name) || 0;
      kids.push(h('div', {
        class: 'card rm-parchment' + (soldout ? ' soldout' : ''), tabindex: '0', role: 'button',
        'aria-label': `${it.label}, ${money(it.price)}${soldout ? ', ausverkauft' : ''}`,
        onclick: (e) => { if (!soldout) addToCart(it, e.shiftKey ? 5 : 1); },
        onkeydown: (e) => { if ((e.key === 'Enter' || e.key === ' ') && !soldout) { e.preventDefault(); addToCart(it, e.shiftKey ? 5 : 1); } },
        oncontextmenu: (e) => { e.preventDefault(); addToCart(it, -1); },
      },
      inCart ? h('span', { class: 'incart' }, badge(`${inCart}×`, 'ok')) : null,
      it.prescription ? h('span', { class: 'rx', title: 'Rezeptpflichtig' }, badge('Rezept', 'err')) : null,
      itemImage(it.name, it.label),
      h('div', { class: 'name', text: it.label }),
      h('div', { class: 'meta' },
        h('span', { class: 'price rm-money', text: money(it.price) }),
        h('span', { class: 'small', text: it.stock === undefined || it.stock === null ? '' : (soldout ? 'ausverkauft' : `${it.stock} vorrätig`) }))));
    }
    if (!kids.length) kids.push(h('div', { class: 'rm-empty', text: 'Keine Waren gefunden.' }));
    grid.replaceChildren(...kids);
  }

  function renderBill() {
    const bill = $('bill');
    if (!bill) return;
    const lines = cartLines();
    const total = cartTotal();
    const tax = Math.floor(lines.reduce((a, l) => a + Math.floor(l.sum * Math.round(S.data.taxPercent * 100) / 10000), 0));
    const rows = lines.map((l) => h('div', { class: 'line' },
      h('div', {}, h('div', { text: l.it.label }), h('div', { class: 'small', text: `je ${money(l.it.price)}` })),
      h('div', { class: 'qty' },
        btn('−', () => addToCart(l.it, -1), 'ghost', { 'aria-label': `${l.it.label} weniger` }),
        h('input', { class: 'rm-input num', type: 'number', min: '0', value: l.count, 'aria-label': 'Menge',
          // erst bei Bestaetigung (Enter/Fokuswechsel) uebernehmen, damit das Neuzeichnen den Fokus nicht stiehlt
          onchange: (e) => { const v = Math.trunc(Number(e.target.value)); if (Number.isNaN(v)) return; S.cart.delete(l.it.name); addToCart(l.it, Math.max(0, v)); } }),
        btn('+', () => addToCart(l.it, 1), 'ghost', { 'aria-label': `${l.it.label} mehr` })),
      h('div', { class: 'sum rm-money', text: money(l.sum) })));
    const canBuy = !!S.data.mode && lines.length > 0 && !S.busy;
    bill.replaceChildren(
      h('h2', { text: 'Rechnung' }),
      h('div', { class: 'lines rm-scroll' }, rows.length ? rows : h('div', { class: 'rm-empty', text: 'Klicke Waren an, um sie auf die Rechnung zu setzen. Rechtsklick entfernt, Umschalt = 5 Stück.' })),
      h('div', { class: 'totals' },
        h('div', {}, h('span', { text: 'darin Steuer (ca.)' }), h('span', { class: 'rm-money', text: money(tax) })),
        h('div', { class: 'grand' }, h('span', { text: 'Summe' }), h('span', { class: 'rm-money', text: money(total) }))),
      h('div', { class: 'actions' },
        U.chk('Quittung', S.receipt, (v) => { S.receipt = v; }, total < S.data.receiptMin ? { disabled: true, title: `ab ${money(S.data.receiptMin)}` } : {}),
        btn('Leeren', () => { S.cart.clear(); render(); }, 'ghost', lines.length ? {} : { disabled: true }),
        btn(S.busy ? 'Bitte warten …' : 'Bezahlen', checkout, '', canBuy ? { id: 'pay' } : { id: 'pay', disabled: true })),
    );
  }

  async function checkout() {
    if (S.busy || !S.data.mode) return;
    const lines = cartLines();
    if (!lines.length) return;
    const total = cartTotal();
    const rx = lines.filter((l) => l.it.prescription);
    if (rx.length && !(await U.confirm('Rezeptpflichtige Arznei', `Für ${rx.map((l) => l.it.label).join(', ')} wird je ein gültiges Rezept aus deiner Tasche eingezogen.`, 'Einverstanden'))) return;
    S.busy = true;
    renderBill();
    const r = await U.call('buy', S.data.id, lines.map((l) => ({ item: l.it.name, count: l.count })), total, S.receipt && total >= S.data.receiptMin);
    S.busy = false;
    if (r.ok) {
      S.cart.clear();
      S.data = Object.assign(r.data.catalog, { asStaff: S.data.asStaff });
      setStatus(`Bezahlt: ${money(r.data.total)}${r.data.receipt ? ` – Quittung ${r.data.receipt}` : ''}`, 'success');
    } else if (r.data === 'price_changed' && r.extra) {
      S.data = Object.assign(r.extra, { asStaff: S.data.asStaff });
      fail(r);
    } else fail(r);
    render();
  }

  // ---------------------------------------------------------------------------
  // Ankauf
  // ---------------------------------------------------------------------------
  function renderSell() {
    const list = items().filter((i) => i.buy > 0 && i.enabled);
    const rows = list.map((it) => {
      const q = S.sellQty[it.name] || 1;
      return h('tr', {},
        h('td', { text: it.label }),
        h('td', { class: 'rm-money', text: money(it.buy) }),
        h('td', { text: it.stock === undefined || it.stock === null ? '–' : `${it.stock} / ${it.max}` }),
        h('td', {}, h('div', { class: 'cellrow' },
          U.num(q, (v) => { S.sellQty[it.name] = Math.max(1, Math.trunc(v || 1)); }, { min: '1', class: 'rm-input num', 'aria-label': 'Menge' }),
          btn('Verkaufen', () => sell(it), '', S.busy ? { disabled: true } : {}))));
    });
    $('content').replaceChildren(h('section', { class: 'panel rm-parchment rm-scroll' },
      h('p', { class: 'rm-muted', text: 'Der Laden kauft diese Waren an. Es gilt ein Tageslimit je Kunde.' }),
      h('table', { class: 'rm-table' }, h('thead', {}, h('tr', {}, h('th', { text: 'Ware' }), h('th', { text: 'Ankauf je Stück' }), h('th', { text: 'Lager' }), h('th', { text: 'Verkaufen' }))),
        h('tbody', {}, rows))));
  }

  async function sell(it) {
    if (S.busy) return;
    const count = S.sellQty[it.name] || 1;
    S.busy = true;
    const r = await U.call('sell', S.data.id, it.name, count);
    S.busy = false;
    if (r.ok) {
      S.data = Object.assign(r.data.catalog, { asStaff: S.data.asStaff });
      setStatus(`${count}× ${it.label} verkauft: ${money(r.data.total)}`, 'success');
    } else fail(r);
    render();
  }

  // ---------------------------------------------------------------------------
  // Verwaltung (Personal)
  // ---------------------------------------------------------------------------
  const staffInput = {};
  async function staffCall(name, okMsg, ...args) {
    if (S.busy) return;
    S.busy = true;
    const r = await U.call(name, S.data.id, ...args);
    S.busy = false;
    if (r.ok) {
      S.data = Object.assign(r.data, { asStaff: S.data.asStaff });
      if (okMsg) setStatus(okMsg, 'success');
    } else fail(r);
    render();
  }

  function renderStaff() {
    const manage = hasCap('shop.manage'), restock = hasCap('shop.restock'), price = hasCap('shop.set_price');
    const head = h('div', { class: 'staffhead' },
      h('span', { class: 'grow rm-muted', text: (manage || restock || price)
        ? 'Änderungen werden sofort wirksam und im Kassenbuch vermerkt. Rechte kommen aus deinem Rang.'
        : 'Du bist Mitglied, hast aber gerade keine Laden-Rechte (Dienst beginnen?).' }),
      manage ? btn(S.data.open ? 'Laden schließen' : 'Laden öffnen', () => staffCall('setOpen', S.data.open ? 'Laden geschlossen.' : 'Laden geöffnet.', !S.data.open), S.data.open ? 'danger' : '') : null);
    const rows = items().map((it) => {
      const inpKey = (k) => `${it.name}:${k}`;
      const get = (k, d) => (staffInput[inpKey(k)] !== undefined ? staffInput[inpKey(k)] : d);
      const set = (k) => (v) => { staffInput[inpKey(k)] = v; };
      return h('tr', {},
        h('td', {}, h('div', { text: it.label }), it.prescription ? badge('Rezept', 'err') : null),
        h('td', { text: it.stock === undefined || it.stock === null ? '∞' : `${it.stock} / ${it.max}` }),
        h('td', {}, h('div', { class: 'cellrow' },
          U.moneyInp(get('price', it.listPrice), set('price'), price ? { 'aria-label': 'Preis' } : { disabled: true }),
          btn('Setzen', () => staffCall('setPrice', `Preis für ${it.label} gesetzt.`, it.name, get('price', it.listPrice)), 'ghost', price ? {} : { disabled: true })),
          h('div', { class: 'small', text: `Grundpreis ${money(it.base)} · erlaubt ${money(it.minPrice)}–${money(it.maxPrice)}` })),
        h('td', {}, S.data.buyback ? h('div', { class: 'cellrow' },
          U.moneyInp(get('buy', it.buy), set('buy'), manage ? { 'aria-label': 'Ankaufpreis' } : { disabled: true }),
          btn('Setzen', () => staffCall('setBuyPrice', `Ankaufpreis für ${it.label} gesetzt.`, it.name, get('buy', it.buy)), 'ghost', manage ? {} : { disabled: true })) : '–',
        S.data.buyback ? h('div', { class: 'small', text: `max. ${money(it.maxBuy)}` }) : null),
        h('td', {}, U.chk('', it.enabled, (v) => staffCall('setEnabled', null, it.name, v), manage ? { 'aria-label': 'Im Angebot' } : { disabled: true })),
        h('td', {}, it.stock === undefined || it.stock === null ? '–' : h('div', { class: 'cellrow' },
          U.num(get('restock', 1), set('restock'), { min: '1', class: 'rm-input num', 'aria-label': 'Menge' }),
          btn('Aus Tasche', () => staffCall('restock', `${it.label} eingeräumt.`, it.name, Math.trunc(get('restock', 1) || 1)), 'ghost', restock ? {} : { disabled: true }),
          it.wholesale ? btn(`Großhandel (${money(it.wholesale)})`, () => staffCall('wholesale', `${it.label} beim Großhandel bestellt.`, it.name, Math.trunc(get('restock', 1) || 1)), 'ghost', manage ? {} : { disabled: true }) : null)));
    });
    $('content').replaceChildren(h('section', { class: 'panel rm-parchment rm-scroll' }, head,
      h('table', { class: 'rm-table' },
        h('thead', {}, h('tr', {}, ...['Ware', 'Lager', 'Verkaufspreis', 'Ankauf', 'Aktiv', 'Auffüllen'].map((t) => h('th', { text: t })))),
        h('tbody', {}, rows))));
  }

  // ---------------------------------------------------------------------------
  // Kassenbuch
  // ---------------------------------------------------------------------------
  const KIND = { sale: 'Verkauf', buyback: 'Ankauf', restock: 'Eingeräumt', wholesale: 'Großhandel', price: 'Preis', buyprice: 'Ankaufpreis', open: 'Geöffnet', close: 'Geschlossen' };
  async function loadLedger() {
    S.ledger = null;
    const r = await U.call('ledger', S.data.id);
    if (r.ok) { S.ledger = r.data; if (S.data.staff) S.data.staff.funds = r.data.funds; } else { S.ledger = { rows: [] }; fail(r); }
    if (S.tab === 'ledger') render();
  }
  function renderLedger() {
    if (!S.ledger) { $('content').replaceChildren(h('div', { class: 'rm-empty', text: 'Lade Kassenbuch …' })); return; }
    const rows = U.arr(S.ledger.rows).map((r) => h('tr', {},
      h('td', { text: U.fmtDate(r.ts) }), h('td', { text: KIND[r.kind] || r.kind }), h('td', { text: r.label || '' }),
      h('td', { text: r.qty ? String(r.qty) : '' }), h('td', { class: 'rm-money', text: r.total ? money(r.total) : (r.unit_price ? money(r.unit_price) : '') }),
      h('td', { class: 'rm-money', text: r.tax ? money(r.tax) : '' })));
    $('content').replaceChildren(h('section', { class: 'panel rm-parchment rm-scroll' },
      h('div', { class: 'staffhead' }, h('span', { class: 'grow', text: `Ladenkasse: ${money(S.ledger.funds)}` }), btn('Aktualisieren', loadLedger, 'ghost')),
      h('table', { class: 'rm-table' },
        h('thead', {}, h('tr', {}, ...['Zeit', 'Vorgang', 'Ware', 'Menge', 'Betrag', 'Steuer'].map((t) => h('th', { text: t })))),
        h('tbody', {}, rows.length ? rows : h('tr', {}, h('td', { colspan: '6', class: 'rm-empty', text: 'Noch keine Einträge.' }))))));
  }

  // ---------------------------------------------------------------------------
  // Rahmen
  // ---------------------------------------------------------------------------
  function render() {
    if (!S.open || !S.data) return;
    renderHeader();
    if (S.tab === 'sell') renderSell();
    else if (S.tab === 'staff') renderStaff();
    else if (S.tab === 'ledger') renderLedger();
    else renderBuy();
  }

  function openApp(data) {
    S.open = true;
    S.data = data;
    S.cart.clear();
    S.filter = '';
    S.ledger = null;
    S.tab = data.asStaff && data.staff ? 'staff' : 'buy';
    $('app').classList.remove('rm-hidden');
    render();
    setTimeout(() => { const s = $('search'); if (s) s.focus(); else $('content').focus(); }, 0);
  }
  function hideApp() {
    S.open = false;
    U.closeModal(null);
    $('app').classList.add('rm-hidden');
  }
  function closeApp() {
    hideApp();
    U.post('shop:close', {});
  }

  U.installKeys({
    isOpen: () => S.open,
    close: closeApp,
    onKey: (e, typing) => {
      if ((e.ctrlKey || e.metaKey) && e.key === 'Enter' && S.tab === 'buy') { e.preventDefault(); checkout(); return; }
      if (typing) return;
      if (e.key === '/') { const s = $('search'); if (s) { e.preventDefault(); s.focus(); } return; }
      if (!e.ctrlKey && !e.altKey && /^[1-4]$/.test(e.key)) {
        const t = visibleTabs()[Number(e.key) - 1];
        if (t) { e.preventDefault(); switchTab(t.id); }
      }
    },
  });
  $('btn-close').addEventListener('click', closeApp);

  U.onMessage({
    open: (m) => { if (m.view === 'shop') openApp(m.data); },
    close: () => hideApp(),
  });
})();
