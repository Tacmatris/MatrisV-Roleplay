/*
  rm_seasons :: app.js
  Ansicht 'almanac' mit den Reitern Kalender, Markt und Stadtbedarf. Liefern nur am Depot; der Server prüft alles erneut.
  Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    unknown_demand: 'Dieser Bedarf ist nicht mehr ausgeschrieben.', not_at_depot: 'Liefern kannst du nur am Lager dieser Stadt.',
    demand_full: 'Die Stadt hat davon genug.', missing_items: 'Du hast diese Ware nicht dabei.', daily_cap: 'Für heute nimmt die Stadt von dir nichts mehr an.',
    treasury_empty: 'Die Stadtkasse kann gerade nicht zahlen.', payout_failed: 'Auszahlung fehlgeschlagen – nichts wurde gebucht.',
    invalid_amount: 'Ungültige Menge.', demand_disabled: 'Der Stadtbedarf ist abgeschaltet.',
  });

  const WEATHER = {
    SUNNY: 'Sonnig', HIGHPRESSURE: 'Hochdruck, trocken', CLOUDS: 'Bewölkt', OVERCAST: 'Bedeckt', OVERCASTDARK: 'Düster', MISTY: 'Diesig', FOG: 'Nebel',
    DRIZZLE: 'Nieselregen', RAIN: 'Regen', SHOWER: 'Schauer', THUNDER: 'Gewitter', THUNDERSTORM: 'Unwetter', HURRICANE: 'Orkan',
    SNOWLIGHT: 'Leichter Schnee', SNOW: 'Schnee', SLEET: 'Schneeregen', HAIL: 'Hagel', BLIZZARD: 'Schneesturm', GROUNDBLIZZARD: 'Schneetreiben',
    WHITEOUT: 'Whiteout', SANDSTORM: 'Sandsturm',
  };
  const ARROW = { up: '▲', down: '▼', flat: '■' };

  const S = { view: null, data: null, busy: false, tab: 'calendar', qty: {} };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const pct = (f) => `${f >= 1 ? '+' : '−'}${Math.abs(Math.round((Number(f) - 1) * 100))} %`;

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('se:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) { S.data = r.data; render(); }
    return r;
  }

  function tabs() {
    const d = S.data;
    const list = [['calendar', 'Kalender'], ['market', 'Markt & Ernte']];
    if (d.demandEnabled) list.push(['demand', d.depot ? 'Liefern' : 'Stadtbedarf']);
    if (!list.find(([k]) => k === S.tab)) S.tab = 'calendar';
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  const trendRow = (t) => h('li', null, h('span', { text: t.label }),
    h('span', { class: `factor trend-${t.trend}`, text: `${ARROW[t.trend] || ''} ${pct(t.factor)}` }));

  function eventList(list) {
    if (!list.length) return h('div', { class: 'rm-empty', text: 'Keine besonderen Ereignisse. Ruhige Zeiten.' });
    return list.map((e) => h('div', { class: 'event' }, h('div', { class: 'name', text: e.label }),
      h('div', { class: 'small', text: `${e.regionLabel} · bis ${U.fmtDate(e.endsAt)}` }), e.text ? h('div', { text: e.text }) : null));
  }

  function renderCalendar() {
    const d = S.data;
    const c = d.calendar || {};
    fill(panel(
      h('div', { class: 'almanac-head' }, h('div', { class: 'almanac-date', text: c.label || '' }),
        h('div', { class: 'small', text: `${c.seasonLabel} · Tag ${c.seasonDay} von ${c.seasonDays} · danach ${c.nextLabel}` })),
      h('div', { class: 'season-meter' }, h('div', { style: `width:${Math.max(0, Math.min(100, Number(c.progress) || 0))}%` })),
      d.seasonText ? h('div', { class: 'note', text: d.seasonText }) : null,
      h('h3', { text: 'Wetter im Land' }),
      U.arr(d.weather).length ? h('table', { class: 'weather' }, h('tbody', null, U.arr(d.weather).map((w) => h('tr', { class: w.here ? 'here' : '' },
        h('td', { text: w.label + (w.here ? ' (hier)' : '') }), h('td', { text: WEATHER[w.type] || w.type }),
        h('td', { class: 'td-right', text: `${Number(w.temp).toFixed(0)} °C` })))))
        : h('div', { class: 'rm-empty', text: 'Keine Wetterberichte.' })),
    side(h('h2', { text: 'Ereignisse' }), eventList(U.arr(d.events))));
  }

  function renderMarket() {
    const d = S.data;
    fill(panel(h('h2', { text: 'Preise im Vergleich zum Jahresmittel' }),
      h('div', { class: 'small', text: d.regionLabel ? `Gilt für ${d.regionLabel}. Händler und Börse rechnen mit diesen Faktoren.` : 'Landesweite Werte.' }),
      h('ul', { class: 'list' }, U.arr(d.trends).map(trendRow))),
    side(h('h2', { text: 'Ertrag draußen' }),
      h('div', { class: 'small', text: 'Wie ergiebig Jagd, Fallen, Felder und Wälder gerade sind.' }),
      h('ul', { class: 'list' }, U.arr(d.yields).map(trendRow))));
  }

  function renderDemand() {
    const d = S.data;
    const list = U.arr(d.demand).filter((r) => !d.depot || r.city === d.depot.city);
    const parts = [];
    if (d.result) parts.push(h('div', { class: 'result', text: `${d.result.qty}× ${d.result.label} geliefert: ${U.money(d.result.amount)}.` }));
    parts.push(h('h2', { text: d.depot ? d.depot.label : 'Was die Städte diese Saison brauchen' }));
    if (!list.length) parts.push(h('div', { class: 'rm-empty', text: 'Diese Saison ist nichts ausgeschrieben.' }));
    else {
      parts.push(h('table', { class: 'demand' },
        h('thead', null, h('tr', null, d.depot ? null : h('th', { text: 'Stadt' }), h('th', { text: 'Ware' }), h('th', { text: 'Offen' }),
          h('th', { text: 'Je Stück' }), d.depot ? h('th', { text: 'Liefern' }) : null)),
        h('tbody', null, list.map((r) => h('tr', { class: r.left <= 0 ? 'done' : '' },
          d.depot ? null : h('td', { text: r.cityLabel }), h('td', { text: r.label }),
          h('td', { text: `${r.left} / ${r.qty}` }), h('td', { class: 'td-right', text: U.money(r.unit) }),
          d.depot ? h('td', null, r.left > 0 ? h('div', { class: 'row-inline' },
            U.num(S.qty[r.id] || Math.min(10, r.left), (v) => { S.qty[r.id] = v; }, { min: '1', max: String(Math.min(r.left, d.maxPerDelivery)), step: '1' }),
            btn('Liefern', () => {
              const n = Math.round(Number(S.qty[r.id] || Math.min(10, r.left)) || 0);
              if (n < 1) return U.toast(U.reason('invalid_amount'), 'error');
              run(U.call('deliver', r.id, n), null);
            })) : h('span', { class: 'small', text: 'erfüllt' })) : null)))));
    }
    fill(panel(...parts), side(h('h3', { text: 'So funktioniert es' }),
      h('div', { class: 'note', text: 'Die Stadt kauft Vorräte aus ihrer Kasse. Geliefert wird am Lager der jeweiligen Stadt.' }),
      h('div', { class: 'small', text: `Heute kannst du noch für ${U.money(d.dailyLeft)} liefern (je Lieferung höchstens ${d.maxPerDelivery} Stück).` }),
      h('div', { class: 'small', text: 'Die Stadt zahlt nie mehr, als die Ware an der Warenbörse kostet.' })));
  }

  function render() {
    if (S.view !== 'almanac') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('se-title').textContent = 'Almanach';
    $('se-sub').replaceChildren(...[badge((d.calendar || {}).seasonLabel || ''), d.regionLabel ? badge(d.regionLabel) : null, d.depot ? badge(d.depot.cityLabel, 'ok') : null].filter(Boolean));
    tabs();
    if (S.tab === 'market') renderMarket();
    else if (S.tab === 'demand') renderDemand();
    else renderCalendar();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.qty = {};
    S.tab = S.data.depot ? 'demand' : 'calendar';
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  async function refresh() {
    if (!S.view || S.busy) return;
    const r = await U.call('almanac');
    if (r && r.ok && S.view) { S.data = r.data; render(); }
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    refresh: () => refresh(),
  });
})();
