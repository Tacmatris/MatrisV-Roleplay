/*
  rm_events_rush :: app.js
  Ansichten 'rush' (Vorkommen, Vorrat, Claim abstecken/aufgeben, Tagesgrenze) und 'assay' (Probieramt mit Sättigungspreisen).
  Alle Werte kommen vom Server; Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    rush_over: 'Das Vorkommen ist vorbei.', not_in_rush: 'Ihr seid nicht im Gebiet.', no_license: 'Ohne Schürfschein geht es nicht.',
    no_stakes: 'Euch fehlen Claim-Pflöcke.', already_claimed: 'Ihr habt hier schon einen Claim.', outside_rush: 'Der Claim läge außerhalb des Gebiets.',
    too_close_to_claim: 'Zu nah an einem anderen Claim.', not_enough_money: 'Ihr habt nicht genug Bargeld.', no_claim: 'Ihr habt hier keinen Claim.',
    busy: 'Ihr seid beschäftigt.', moved: 'Abgebrochen: bewegt.', cancelled: 'Abgebrochen.',
    invalid_office: 'Unbekanntes Probieramt.', not_at_office: 'Ihr steht nicht am Schalter.', not_bought_here: 'Das kauft das Probieramt nicht.',
    invalid_count: 'Ungültige Menge.', not_enough_items: 'So viel habt Ihr nicht dabei.', daily_limit: 'Die Tagesgrenze ist erreicht.', payment_failed: 'Auszahlung fehlgeschlagen.',
  });

  const S = { open: false, view: null, data: null, busy: false, qty: {}, offset: 0 };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const METHOD = { pan: 'Waschen an den Flussstellen', sieve: 'Sieben an den Fundstellen', mine: 'Abbau an den Adern' };
  const STAKE_WHY = { outside_rush: 'Hier läge der Claim außerhalb des Gebiets.', too_close_to_claim: 'Hier ist es zu nah an einem anderen Claim.' };

  function hide() { S.open = false; S.view = null; S.data = null; U.closeModal(null); app.classList.add('rm-hidden'); }
  function close() { if (!S.open) return; hide(); U.post('ru:close', {}); }
  $('btn-close').addEventListener('click', close);

  function setData(d) { S.data = d; if (d && d.now) S.offset = Number(d.now) - Date.now() / 1000; }
  const serverNow = () => Date.now() / 1000 + S.offset;
  function leftText(ts) {
    const s = Math.max(0, Math.floor(Number(ts) - serverNow()));
    const hh = Math.floor(s / 3600);
    const mm = Math.floor((s % 3600) / 60);
    return hh > 0 ? `noch ${hh} Std. ${mm} Min.` : `noch ${mm} Min.`;
  }

  async function run(promise, timeout) {
    if (S.busy) return { ok: false };
    S.busy = true;
    render();
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && S.open) {
      if (r.data.view) setData(r.data.view);
      if (r.data.result) U.toast(r.data.result.label, 'success');
    }
    if (S.open) render();
    return r;
  }

  function renderRush() {
    const d = S.data;
    const stock = h('div', { class: 'stock', title: `Vorrat etwa ${d.stage * 10} %` }, ...Array.from({ length: 10 }, (_, i) => h('i', { class: i < d.stage ? 'on' : '' })));
    const claim = d.mine
      ? h('div', { class: 'claimcard' }, h('div', { class: 'ttl', text: 'Euer Claim' }),
        h('p', { class: 'small', text: `Im eigenen Claim arbeitet nur Ihr, mit ${d.bonusBp / 100} % mehr Fundchance. Wer es dort versucht, wird abgewiesen und Ihr bekommt Bescheid.` }),
        h('div', { class: 'actions' }, btn('Claim aufgeben', async () => {
          if (await U.confirm('Claim aufgeben', 'Pflöcke und Gebühr werden nicht erstattet.', 'Aufgeben', true)) run(U.call('rAbandon', d.id));
        }, 'ghost')))
      : h('div', { class: 'claimcard' }, h('div', { class: 'ttl', text: 'Claim abstecken' }),
        h('p', { class: 'small', text: `Kreis von ${d.claimRadius} m um Euren Standort. Kosten: 1 Satz Claim-Pflöcke und ${U.money(d.fee)} an die Stadtkasse. Ein Claim je Vorkommen.` }),
        !d.licensed ? h('div', { class: 'note warn', text: 'Ihr führt keinen gültigen Schürfschein mit.' }) : null,
        d.stakes < 1 ? h('div', { class: 'note warn', text: 'Ihr habt keine Claim-Pflöcke dabei.' }) : null,
        d.stakeWhy ? h('div', { class: 'note warn', text: STAKE_WHY[d.stakeWhy] || d.stakeWhy }) : null,
        h('div', { class: 'actions' }, btn(S.busy ? 'Pflöcke werden gesetzt …' : 'Hier abstecken', () => run(U.callT(20000, 'rStake', d.id)), '',
          d.licensed && d.stakes > 0 && d.canStake && !S.busy ? {} : { disabled: true })));
    fill(panel(h('h2', { text: `${d.label} – ${d.siteLabel}` }), stock,
      kv([['Vorrat', `etwa ${d.stage * 10} %`], ['Dauer', leftText(d.endsAt)], ['Arbeit', METHOD[d.method] || d.method], ['Claims im Gebiet', String(d.claims)],
        ['Hier', d.here ? d.here.owner : 'freies Gelände']]),
      h('h3', { text: 'Mögliche Funde' }), h('p', { class: 'small', text: U.arr(d.yields).map((y) => y.label).join(' · ') }),
      claim),
    side(h('h2', { text: 'Eure Lage' }), kv([['Schürfschein', d.licensed ? 'mitgeführt' : 'fehlt'], ['Werkzeug', d.tool ? 'dabei' : 'fehlt'], ['Claim-Pflöcke', String(d.stakes)],
      ['Heute geschürft', `${d.dailyUsed} / ${d.dailyCap} Einheiten`]]),
      h('p', { class: 'small', text: 'Das Vorkommen ist für alle begrenzt. Jede Stelle braucht nach einem Durchgang eine Pause; Adern laden mit der Zeit nach. Verkauft wird beim Probieramt.' })));
  }

  function renderAssay() {
    const d = S.data;
    const rows = U.arr(d.prices).map((p) => {
      const q = S.qty[p.item] ?? Math.min(p.have, d.maxPerSale);
      return h('tr', null,
        h('td', { text: p.label }), h('td', { class: 'td-right', text: U.money(p.unit) }), h('td', { class: 'small', text: p.unit < p.base ? `Grundpreis ${U.money(p.base)}` : '' }),
        h('td', null, h('span', { class: 'sat', title: `Sättigung ${p.saturation} %` }, h('b', { style: `width:${p.saturation}%` }))),
        h('td', { class: 'td-right', text: String(p.have) }),
        h('td', null, p.have > 0 ? U.num(q, (v) => { S.qty[p.item] = v; }, { min: 1, max: Math.min(p.have, d.maxPerSale) }) : null),
        h('td', null, p.have > 0 ? btn('Verkaufen', () => run(U.call('aSell', d.office, p.item, Number(S.qty[p.item] ?? q) || 1)), '', S.busy ? { disabled: true } : {}) : null));
    });
    fill(panel(h('h2', { text: 'Ankaufspreise' }),
      h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['Ware', 'Stück', '', 'Sättigung', 'Dabei', 'Menge', ''].map((x) => h('th', { text: x })))), h('tbody', null, ...rows))),
    side(h('h2', { text: 'Waage & Schalter' }), h('div', { class: 'scale', text: '⚖' }),
      kv([['Heute verkauft', `${U.money(d.sold)} / ${U.money(d.cap)}`], ['Höchstens je Verkauf', `${d.maxPerSale} Stück`]]),
      h('p', { class: 'small', text: `Je mehr von einer Ware verkauft wird, desto weniger zahlt das Amt (nie unter ${d.floorBp / 100} % des Grundpreises). Die Sättigung halbiert sich alle ${d.halfLife} Stunden.` }),
      h('p', { class: 'small', text: 'Vom Erlös geht die Handelsabgabe an die Stadt.' })));
  }

  function render() {
    if (!S.open || !S.data) return;
    $('tabs').replaceChildren();
    if (S.view === 'rush') {
      $('ru-title').textContent = S.data.label;
      $('ru-sub').replaceChildren(badge(`Vorrat ${S.data.stage * 10} %`, S.data.stage > 3 ? 'ok' : 'warn'), document.createTextNode(' ' + leftText(S.data.endsAt)));
      renderRush();
    } else {
      $('ru-title').textContent = S.data.label;
      $('ru-sub').replaceChildren(badge('Ankauf', 'ok'));
      renderAssay();
    }
  }

  function open(view, data) {
    U.closeModal(null);
    S.open = true;
    S.view = view;
    S.busy = false;
    S.qty = {};
    setData(data || {});
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.open, close });
  U.onMessage({ open: (m) => open(m.view, m.data), close: () => hide() });
})();
