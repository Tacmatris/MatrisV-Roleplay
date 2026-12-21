/*
  rm_economy_jobs :: app.js
  Ansichten: Warenboerse (Verkauf, Auftraege beliefern, Grosseinkauf, Lieferverträge, Fracht), Betriebsbuero
  (Ueberblick, Auftraege ausschreiben), Station (Verarbeitung), Feld (Saeen/Ernten). Dazu der Fortschrittsbalken ohne Fokus.
  Alle Texte per textContent; jede Aktion prueft der Server erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, $ } = U;

  U.addReasons({
    not_at_exchange: 'Nur an einer Warenbörse.', not_at_office: 'Nur im Betriebsbüro.', not_member: 'Du gehörst nicht zu diesem Betrieb.',
    not_on_duty: 'Dafür musst du im Dienst sein.', not_tradeable: 'Diese Ware handelt die Börse nicht.', not_buyable: 'Diese Ware kann man nur verkaufen.',
    invalid_amount: 'Ungültige Menge.', invalid_input: 'Ungültige Eingabe.', missing_items: 'Du hast nicht genug davon.', daily_cap: 'Das Tageslimit ist erreicht.',
    payout_failed: 'Auszahlung fehlgeschlagen.', insufficient_stock: 'Die Börse hat nicht genug auf Lager.', stash_full: 'Das Betriebslager ist voll.',
    insufficient_job_funds: 'Die Betriebskasse reicht nicht.', no_capability: 'Dazu bist du nicht befugt.', amount_exceeds_limit: 'Über deinem Rahmen.',
    price_out_of_band: 'Der Stückpreis liegt außerhalb des erlaubten Bands.', invalid_price: 'Ungültiger Preis.', too_many_orders: 'Zu viele offene Aufträge.',
    db_error: 'Datenbankfehler.', unknown_order: 'Auftrag unbekannt.', order_closed: 'Der Auftrag ist geschlossen.', order_changed: 'Der Auftrag hat sich geändert – bitte neu laden.',
    own_business: 'Eigene Aufträge kannst du nicht beliefern.', unknown_contract: 'Vertrag unbekannt.', contract_full: 'Der Vertrag ist erfüllt.',
    contract_changed: 'Der Vertrag hat sich geändert.', freight_full: 'Das Frachtlager ist voll.', inventory_not_running: 'Das Inventar ist nicht erreichbar.',
    too_far: 'Zu weit entfernt.', field_busy: 'Auf dem Feld wächst schon etwas.', wrong_season: 'Nicht in dieser Jahreszeit.', tool_required: 'Dir fehlt das Werkzeug.',
    seeds_required: 'Nicht genug Saatgut.', not_ready_yet: 'Noch nicht reif.', cannot_carry: 'Kein Platz im Inventar.', busy: 'Gerade beschäftigt.',
    moved: 'Abgebrochen: du hast dich bewegt.', cancelled: 'Abgebrochen.', rate_limited: 'Bitte kurz warten.', not_ready: 'Die Betriebe öffnen gleich.',
    skill_failed: 'Das ist misslungen.', signoff_invalid: 'Freigabe fehlt.', jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.', timeout: 'Keine Antwort.',
  });

  const SEASON = { spring: 'Frühling', summer: 'Sommer', autumn: 'Herbst', winter: 'Winter' };
  const FIELD = { empty: ['brach', ''], growing: ['wächst', 'warn'], ready: ['erntereif', 'ok'], withered: ['verdorben', 'err'] };
  const ORDER = { open: ['offen', 'ok'], done: ['erledigt', ''], cancelled: ['zurückgezogen', 'warn'], expired: ['abgelaufen', 'err'] };

  const S = { view: null, data: null, tab: null, busy: false };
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
  const left = (ts) => { const s = Number(ts || 0) - Math.floor(Date.now() / 1000); return s > 0 ? U.fmtMin(s) : 'jetzt'; };
  const pct = (bp) => (Number(bp || 0) / 100).toLocaleString('de-DE', { maximumFractionDigits: 2 }) + ' %';
  const qtyInput = (v, on, max) => U.num(v, (x) => on(Math.max(1, Math.min(max || 9999, Math.round(Number(x) || 1)))),
    { min: 1, max: max || 9999, step: 1, class: 'rm-input num qty', 'aria-label': 'Menge' });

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
    hide();
    U.post('eco:close', {});
  }
  $('btn-close').addEventListener('click', close);

  function setFrame(cls) { frame.className = 'frame rm-leather' + (cls ? ' ' + cls : ''); }
  function setHead(title, subs) {
    $('ec-title').textContent = title;
    $('ec-sub').replaceChildren(...(subs || []).filter(Boolean));
  }
  let currentTabs = [];
  function setTabs(list) {
    currentTabs = list;
    if (list.length && !list.some((x) => x.id === S.tab)) S.tab = list[0].id;
    $('tabs').replaceChildren(...list.map((x, i) => h('button', {
      class: 'rm-tab' + (x.id === S.tab ? ' active' : ''), role: 'tab', type: 'button', text: `${i + 1} ${x.label}`,
      'aria-selected': x.id === S.tab ? 'true' : 'false', onclick: () => { S.tab = x.id; render(); },
    })));
    $('hint').textContent = list.length ? `1–${list.length} = Reiter · ESC / Rücktaste = Schließen` : 'ESC / Rücktaste = Schließen';
  }
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  /** Aufruf, der die Ansicht neu liefert (Boerse, Buero) */
  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) { S.data = r.data; render(); }
    return r;
  }
  /** Zeitgesteuerte Arbeit: Fenster ausblenden (Fokus frei), Fortschritt bleibt sichtbar */
  async function hideRun(name, okFn, ...args) {
    hide();
    await U.post('eco:hide', {});
    const r = await U.callT(120000, name, ...args);
    if (r && r.ok) { if (okFn) U.toast(okFn(r.data), 'success'); } else U.toast(U.reason(r && r.data), 'error');
    return r;
  }
  function resultBox(d) {
    const r = d && d.result;
    if (!r) return null;
    let t = '';
    if (r.sold !== undefined) t = `${r.sold} Stück verkauft${r.sold < r.asked ? ` (Limit: ${r.asked - r.sold} zurückbehalten)` : ''}: ${money(r.gross)} − Abgabe ${money(r.tax)} = ${money(r.net)}${r.job ? ' → Betriebskasse' : ''}`;
    else if (r.bought !== undefined) t = `${r.bought} Stück ins Betriebslager eingekauft: ${money(r.cost)} (inkl. Abgabe ${money(r.tax)})`;
    else if (r.delivered !== undefined && r.contract) t = `${r.delivered} Stück auf Vertrag Nr. ${r.contract} geliefert.`;
    else if (r.delivered !== undefined) t = `${r.delivered} Stück geliefert: ${money(r.net)} ausgezahlt (Abgabe ${money(r.tax)}).`;
    return t ? h('div', { class: 'result', text: t }) : null;
  }

  // ---------------------------------------------------------------------------
  // Warenboerse
  // ---------------------------------------------------------------------------
  function marketTabs() {
    const d = S.data;
    const list = [{ id: 'goods', label: 'Börse' }, { id: 'orders', label: 'Aufträge' }];
    if (U.arr(d.businesses).some((b) => b.wholesale)) list.push({ id: 'wholesale', label: 'Großeinkauf' });
    if (U.arr(d.contracts).length) list.push({ id: 'contracts', label: 'Verträge' });
    if (U.arr(d.freight).length) list.push({ id: 'freight', label: 'Fracht' });
    return list;
  }
  function renderMarket() {
    const d = S.data;
    const ex = U.obj(d.exchange);
    setFrame('');
    setHead(ex.label || 'Warenbörse', [badge(ex.cityLabel || ''), badge('Handelsabgabe ' + pct(d.taxBp)), badge('Bargeld ' + money(d.cash))]);
    setTabs(marketTabs());
    const views = { goods: viewGoods, orders: viewOrders, wholesale: viewWholesale, contracts: viewContracts, freight: viewFreight };
    fill(resultBox(d), views[S.tab]());
  }

  function viewGoods() {
    const d = S.data;
    const sellable = U.arr(d.businesses).filter((b) => b.onDuty);
    let target = '';
    const qty = {};
    const rows = U.arr(d.goods).map((g) => {
      qty[g.item] = Math.max(1, Math.min(g.have || 1, d.maxPerTrade));
      const trend = g.factor > 100 ? h('span', { class: 'trend-up', text: `▲ ${g.factor} %` }) : g.factor < 100 ? h('span', { class: 'trend-down', text: `▼ ${g.factor} %` }) : h('span', { class: 'factor', text: '100 %' });
      return h('tr', null,
        h('td', null, h('div', { text: g.label }), h('div', { class: 'factor', text: `Lager ${g.stock} / Ziel ${g.target}` })),
        h('td', { text: money(g.sell) }), h('td', null, trend),
        h('td', { text: `${g.have}×` }),
        h('td', { class: 'td-right' }, g.have > 0 ? h('div', { class: 'row-inline' },
          qtyInput(qty[g.item], (v) => { qty[g.item] = Math.min(v, g.have); }, Math.min(g.have, d.maxPerTrade)),
          btn('Verkaufen', () => run(U.call('sell', g.item, qty[g.item], target || false)))) : null));
    });
    return [
      panel(h('h2', { text: 'Kurse' }), table(['Ware', 'Ankauf/Stk.', 'Kurs', 'Bei dir', ''], rows),
        h('div', { class: 'note', text: 'Jedes verkaufte Stück erhöht den Lagerbestand – der Kurs sinkt während des Verkaufs. Über die Zeit kaufen Händler die Ware ab und der Kurs erholt sich.' })),
      side(h('h2', { text: 'Verkauf' }),
        kv([['Privat heute frei', money(d.room)], ['Tageslimit', money(d.cap)]]),
        sellable.length ? U.field('Erlös an', U.sel([{ value: '', label: 'mich (Bargeld)' }].concat(sellable.map((b) => ({ value: b.job, label: `${b.label} (frei ${money(b.room)})` }))), '', (v) => { target = v; })) : null,
        h('div', { class: 'small', text: `Abgabe ${pct(d.taxBp)} an die Stadtkasse. Höchstens ${d.maxPerTrade} Stück je Verkauf.` })),
    ];
  }

  function viewOrders() {
    const d = S.data;
    const qty = {};
    const rows = U.arr(d.orders).map((o) => {
      qty[o.id] = Math.max(1, Math.min(o.left, o.have || 1));
      const can = !o.own && o.have > 0;
      return h('tr', null,
        h('td', null, h('div', { text: o.label }), h('div', { class: 'factor', text: o.jobLabel })),
        h('td', { text: `${o.left} / ${o.quantity}` }), h('td', { text: money(o.unit) }), h('td', { text: dateOnly(o.expires) }),
        h('td', { text: `${o.have}×` }),
        h('td', { class: 'td-right' }, o.own ? badge('eigener Betrieb') : can ? h('div', { class: 'row-inline' },
          qtyInput(qty[o.id], (v) => { qty[o.id] = Math.min(v, o.left, o.have); }, Math.min(o.left, o.have)),
          btn('Liefern', () => run(U.call('orderDeliver', o.id, qty[o.id])))) : null));
    });
    return [panel(h('h2', { text: 'Ausgeschriebene Aufträge' }), table(['Ware', 'Offen', 'Stückpreis', 'Bis', 'Bei dir', ''], rows, 'Gerade keine Aufträge.'),
      h('div', { class: 'note', text: 'Der Lohn liegt treuhänderisch bereit und wird sofort ausgezahlt; die Ware geht ins Lager des Betriebs. Eigene Aufträge kann man nicht beliefern.' }))];
  }

  function viewWholesale() {
    const d = S.data;
    const biz = U.arr(d.businesses).filter((b) => b.wholesale);
    let job = biz[0].job;
    let item = (U.arr(d.goods).find((g) => g.buy) || {}).item || null;
    let qty = 10;
    const sum = h('div', { class: 'small' });
    const upd = () => {
      const g = U.arr(d.goods).find((x) => x.item === item);
      sum.textContent = g && g.buy ? `ca. ${money(g.buy * qty)} + Abgabe (Kurs steigt beim Einkauf)` : 'Diese Ware ist nicht käuflich.';
    };
    upd();
    return [
      panel(h('h2', { text: 'Großeinkauf für den Betrieb' }),
        h('div', { class: 'form' },
          U.field('Betrieb', U.sel(biz.map((b) => ({ value: b.job, label: b.funds !== null && b.funds !== undefined ? `${b.label} (Kasse ${money(b.funds)})` : b.label })), job, (v) => { job = v; })),
          U.field('Ware', U.sel(U.arr(d.goods).filter((g) => g.buy).map((g) => ({ value: g.item, label: `${g.label} – ${money(g.buy)}/Stk. (Lager ${g.stock})` })), item, (v) => { item = v; upd(); })),
          U.field('Menge', qtyInput(qty, (v) => { qty = v; upd(); }, d.maxPerTrade)),
          sum,
          h('div', { class: 'actions' }, btn('Aus der Betriebskasse kaufen', async () => {
            if (!item) return;
            const g = U.arr(d.goods).find((x) => x.item === item);
            if (await U.confirm('Großeinkauf', `${qty}× ${g ? g.label : item} für den Betrieb kaufen? Die Ware kommt ins Betriebslager.`, 'Kaufen')) {
              run(U.call('wholesale', job, item, qty));
            }
          }))),
        h('div', { class: 'note', text: `Einkauf ${d.spread} % über dem Börsenkurs. Ausgaben werden im Job-Creator protokolliert und durch dein Rahmenlimit begrenzt.` })),
    ];
  }

  function viewContracts() {
    const d = S.data;
    const qty = {};
    const rows = U.arr(d.contracts).map((c) => {
      const open = c.quantity - c.delivered;
      qty[c.id] = Math.max(1, Math.min(open, c.have || 1));
      return h('tr', null,
        h('td', null, h('div', { text: c.title }), h('div', { class: 'factor', text: `${c.jobLabel} → ${c.clientLabel}` })),
        h('td', { text: `${c.delivered} / ${c.quantity} ${c.label}` }), h('td', { text: money(c.reward) }), h('td', { text: dateOnly(c.due) }),
        h('td', { class: 'td-right' }, !c.onDuty ? badge('nicht im Dienst', 'warn') : c.have > 0 ? h('div', { class: 'row-inline' },
          qtyInput(qty[c.id], (v) => { qty[c.id] = Math.min(v, open, c.have); }, Math.min(open, c.have)),
          btn('Liefern', () => run(U.call('contractDeliver', c.id, qty[c.id])))) : h('span', { class: 'small', text: `keine ${c.label} dabei` })));
    });
    return [panel(h('h2', { text: 'Lieferverträge deiner Betriebe' }), table(['Vertrag', 'Stand', 'Belohnung', 'Fällig', ''], rows),
      h('div', { class: 'note', text: 'Gelieferte Ware landet im Frachtlager des Auftraggebers (an jeder Börse abholbar). Die Belohnung zahlt der Job-Creator bei Erfüllung an die Betriebskasse.' }))];
  }

  function viewFreight() {
    const d = S.data;
    const rows = U.arr(d.freight).map((f) => h('tr', null, h('td', { text: f.label }),
      h('td', { class: 'td-right' }, btn('Frachtlager öffnen', async () => {
        hide();
        await U.post('eco:hide', {});
        const r = await U.call('freightOpen', f.job);
        if (!r || !r.ok) U.toast(U.reason(r && r.data), 'error');
      }))));
    return [panel(h('h2', { text: 'Frachtlager' }), table(['Betrieb', ''], rows),
      h('div', { class: 'note', text: 'Hier liegen Waren, die andere Betriebe auf Lieferverträge an euch geliefert haben.' }))];
  }

  // ---------------------------------------------------------------------------
  // Betriebsbuero
  // ---------------------------------------------------------------------------
  function renderOffice() {
    const d = S.data;
    const b = U.obj(d.business);
    setFrame('');
    setHead(b.label || 'Betrieb', [badge(b.cityLabel || ''), d.onDuty ? badge('im Dienst', 'ok') : badge('nicht im Dienst', 'warn'),
      d.funds !== null && d.funds !== undefined ? badge('Kasse ' + money(d.funds)) : null]);
    const list = [{ id: 'overview', label: 'Betrieb' }, { id: 'orders', label: 'Aufträge' }];
    setTabs(list);
    fill(S.tab === 'orders' ? viewOfficeOrders() : viewOfficeOverview());
  }
  function viewOfficeOverview() {
    const d = S.data;
    const ct = U.arr(d.contracts).map((c) => h('tr', null, h('td', { text: c.title }), h('td', { text: `${c.delivered} / ${c.quantity} ${c.label}` }),
      h('td', { text: c.clientLabel }), h('td', { text: money(c.reward) }), h('td', { text: dateOnly(c.due) })));
    return [
      panel(h('h2', { text: 'Lieferverträge' }), table(['Vertrag', 'Stand', 'Auftraggeber', 'Belohnung', 'Fällig'], ct, 'Keine offenen Verträge.'),
        h('div', { class: 'note', text: 'Liefern an jeder Warenbörse (Reiter „Verträge“). Verträge schließt die Leitung im Job-Creator ab.' })),
      side(h('h2', { text: 'Überblick' }),
        kv([['Kasse', d.funds !== null && d.funds !== undefined ? money(d.funds) : 'keine Einsicht'], ['Börsenerlös heute frei', money(d.room)],
          ['Stationen', U.arr(d.stations).join(', ') || '–']]),
        h('div', { class: 'small', text: 'Das Betriebslager steht neben dem Büro (Mitglieder mit Lagerrecht).' })),
    ];
  }
  function viewOfficeOrders() {
    const d = S.data;
    const goods = U.arr(d.goods);
    const lim = U.obj(d.limits);
    let item = goods.length ? goods[0].item : null;
    let qty = 50;
    let unit = goods.length ? goods[0].base : null;
    let days = 3;
    const band = h('div', { class: 'small' });
    const priceBox = h('div');
    const sum = h('div', { class: 'small' });
    const draw = () => {
      const g = goods.find((x) => x.item === item) || {};
      band.textContent = `Erlaubt: ${money(g.min)} – ${money(g.max)} je Stück (Basis ${money(g.base)})`;
      priceBox.replaceChildren(U.field('Stückpreis', U.moneyInp(unit, (v) => { unit = v; upd(); })));
      upd();
    };
    const upd = () => { sum.textContent = `Treuhand aus der Kasse: ${money((unit || 0) * qty)}`; };
    draw();
    const rows = U.arr(d.orders).map((o) => h('tr', null,
      h('td', { text: `Nr. ${o.id} · ${o.label}` }), h('td', { text: `${o.delivered} / ${o.quantity}` }), h('td', { text: money(o.unit) }),
      h('td', { text: money(o.escrow) }), h('td', null, stb(ORDER, o.status)), h('td', { text: o.status === 'open' ? dateOnly(o.expires) : '–' }),
      h('td', { class: 'td-right' }, o.status === 'open' && d.canPost ? btn('Zurückziehen', async () => {
        if (await U.confirm('Auftrag zurückziehen', `Restliche Treuhand ${money(o.escrow)} geht zurück in die Kasse.`, 'Zurückziehen', true)) run(U.call('orderCancel', o.id), 'Zurückgezogen.');
      }, 'ghost') : null)));
    return [
      panel(h('h2', { text: 'Aufträge des Betriebs' }), table(['Auftrag', 'Geliefert', 'Stück', 'Treuhand', 'Status', 'Bis', ''], rows, 'Noch keine Aufträge.')),
      d.canPost ? side(h('h2', { text: 'Neuer Auftrag' }),
        h('div', { class: 'form' },
          U.field('Ware', U.sel(goods.map((g) => ({ value: g.item, label: g.label })), item, (v) => { item = v; const g = goods.find((x) => x.item === v); unit = g ? g.base : null; draw(); })),
          band,
          U.field(`Menge (höchstens ${lim.maxQty})`, qtyInput(qty, (v) => { qty = v; upd(); }, lim.maxQty)),
          priceBox,
          U.field(`Laufzeit in Tagen (${lim.minDays}–${lim.maxDays})`, U.num(days, (v) => { days = Math.max(lim.minDays, Math.min(lim.maxDays, Math.round(Number(v) || lim.minDays))); },
            { min: lim.minDays, max: lim.maxDays, step: 1, class: 'rm-input num qty' })),
          sum,
          h('div', { class: 'actions' }, btn('Ausschreiben', () => {
            if (!item || !unit) return U.toast(U.reason('invalid_price'), 'error');
            run(U.call('orderPost', item, qty, unit, days), 'Auftrag ausgeschrieben.');
          }))),
        h('div', { class: 'note', text: `Höchstens ${lim.maxOpen} offene Aufträge. Mitglieder des Betriebs können eigene Aufträge nicht beliefern.` }))
        : side(h('div', { class: 'rm-empty', text: 'Ausschreiben darf die Vorarbeiter-Ebene (eco.post_order).' })),
    ];
  }

  // ---------------------------------------------------------------------------
  // Station
  // ---------------------------------------------------------------------------
  function renderStation() {
    const d = S.data;
    setFrame('medium');
    setHead(d.label || 'Station', [badge(d.jobLabel || '')]);
    setTabs([]);
    const n = {};
    const rows = U.arr(d.recipes).map((r) => {
      n[r.key] = Math.max(1, r.max || 1);
      return h('tr', null,
        h('td', null, h('div', { text: r.label }), h('div', { class: 'factor', text: `ergibt ${r.output.count}× ${r.output.label} · ${r.seconds} s` })),
        h('td', { class: 'small', text: U.arr(r.inputs).map((i) => `${i.need}× ${i.label} (${i.have})`).join(', ') }),
        h('td', { class: 'td-right' }, r.max > 0 ? h('div', { class: 'row-inline' },
          qtyInput(n[r.key], (v) => { n[r.key] = Math.min(v, r.max); }, r.max),
          btn('Verarbeiten', () => hideRun('process', (x) => `${x.result.count}× ${x.result.label} hergestellt.`, d.id, r.key, n[r.key])))
          : badge('Zutaten fehlen', 'warn')));
    });
    fill(panel(h('h2', { text: 'Verarbeitung' }), table(['Rezept', 'Zutaten (dabei)', ''], rows),
      h('div', { class: 'note', text: `Zutaten werden zu Beginn entnommen und bei Abbruch zurückgegeben. Höchstens ${d.maxSeconds} Sekunden je Durchgang.` })));
  }

  // ---------------------------------------------------------------------------
  // Feld
  // ---------------------------------------------------------------------------
  function renderField() {
    const d = S.data;
    setFrame('small');
    setHead(d.label || 'Feld', [badge(SEASON[d.season] || d.season || '')]);
    setTabs([]);
    const crops = U.arr(d.crops);
    let pick = (crops.find((c) => c.inSeason && c.have >= c.seeds) || {}).key || null;
    const kids = [h('div', { class: 'field-state' }, stb(FIELD, d.state), d.cropLabel ? ' ' + d.cropLabel : '')];
    if (d.state === 'growing') kids.push(kv([['Reif in', left(d.readyAt)], ['Reif ab', fmtDate(d.readyAt)]]));
    if (d.state === 'empty' || d.state === 'withered') {
      if (d.state === 'withered') kids.push(h('div', { class: 'actions' }, btn('Feld räumen', () => run(U.call('fieldHarvest', d.id), 'Feld geräumt.'), 'ghost')));
      else {
        kids.push(h('div', { class: 'form' },
          U.field('Saat', U.sel(crops.map((c) => ({ value: c.key, label: `${c.label} – ${c.inSeason ? c.growHours + ' Std.' : 'nicht jetzt'} – ${c.seeds}× ${c.seedLabel} (${c.have})` })), pick, (v) => { pick = v; })),
          h('div', { class: 'actions' }, btn('Säen', () => pick && hideRun('fieldSow', () => 'Gesät.', d.id, pick), null, d.sowTool ? null : { disabled: true, title: d.sowToolLabel + ' nötig' })),
          d.sowTool ? null : h('div', { class: 'small', text: `Du brauchst: ${d.sowToolLabel}` })));
      }
    }
    if (d.state === 'ready') {
      kids.push(h('div', { class: 'actions' }, btn('Ernten', () => hideRun('fieldHarvest', (x) => `${x.result.count}× ${x.result.label} geerntet.`, d.id), null,
        d.harvestTool ? null : { disabled: true })), d.harvestTool ? null : h('div', { class: 'small', text: `Du brauchst: ${d.harvestToolLabel}` }));
    }
    kids.push(h('div', { class: 'note', text: 'Erntereife Felder verderben nach einem Tag. Saatgut gibt es an der Warenbörse (Großeinkauf) oder von anderen Bauern.' }));
    fill(panel(...kids));
  }

  // ---------------------------------------------------------------------------
  // Verteiler
  // ---------------------------------------------------------------------------
  function render() {
    if (!S.data) return;
    const views = { market: renderMarket, office: renderOffice, station: renderStation, field: renderField };
    const fn = views[S.view];
    if (fn) fn();
  }
  const VIEWS = ['market', 'office', 'station', 'field'];
  function open(view, data) {
    if (!VIEWS.includes(view)) return;
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.tab = view === 'office' ? 'overview' : view === 'market' ? 'goods' : null;
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  // ---------------------------------------------------------------------------
  // Fortschritt ohne Fokus
  // ---------------------------------------------------------------------------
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
    $('progress').classList.remove('rm-hidden');
  }
  function progressHide() {
    clearInterval(pgTimer);
    pgTimer = null;
    $('progress').classList.add('rm-hidden');
  }

  // ---------------------------------------------------------------------------
  // Tastatur & Nachrichten
  // ---------------------------------------------------------------------------
  U.installKeys({
    isOpen: () => S.view !== null,
    close,
    onKey: (e, typing) => {
      if (typing || !currentTabs.length || !/^[1-9]$/.test(e.key)) return;
      const t = currentTabs[Number(e.key) - 1];
      if (t) { e.preventDefault(); S.tab = t.id; render(); }
    },
  });

  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
  });
})();
