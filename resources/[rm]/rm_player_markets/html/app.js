/*
  rm_player_markets :: app.js
  Ansichten: 'setup' (Stand aufstellen), 'stall' (Kunde, Betreiber, Kontrolle), 'office' (Marktmeister: Rückgaben, Marktordnung).
  Alle Werte kommen vom Server, Texte per textContent. Käufe senden den angezeigten Preis mit (Schutz vor Preiswechsel).
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    invalid_stall: 'Dieser Stand ist nicht mehr da.', not_at_stall: 'Ihr steht nicht am Stand.', not_owner: 'Das ist nicht Euer Stand.',
    nothing_selected: 'Nichts ausgewählt.', invalid_slot: 'Ein Gegenstand hat sich verändert.', item_not_allowed: 'Das darf hier nicht verkauft werden.',
    invalid_price: 'Ungültiger Preis.', stall_full: 'Der Stand ist voll.', too_heavy: 'Das ist zu schwer für den Stand.', item_changed: 'Das Inventar hat sich verändert.',
    invalid_count: 'Ungültige Anzahl.', inventory_full: 'Ihr könnt das nicht tragen.', invalid_input: 'Ungültige Eingabe.', till_empty: 'Die Kasse ist leer.',
    payment_failed: 'Zahlung fehlgeschlagen.', invalid_duration: 'Ungültige Dauer.', max_duration: 'Die Höchstdauer ist erreicht.', not_enough_money: 'Nicht genug Bargeld.',
    invalid_name: 'Ungültiger Name.', rename_cooldown: 'Der Name wurde eben erst geändert.', own_stall: 'Am eigenen Stand kauft Ihr nicht.', stall_closed: 'Der Stand hat geschlossen.',
    sold_out: 'Ausverkauft.', price_changed: 'Der Preis hat sich geändert – bitte neu ansehen.', till_full: 'Die Kasse ist voll – der Betreiber muss sie leeren.',
    removal_not_allowed: 'Der Stand ist ordnungsgemäß – kein Grund zur Räumung.', no_capability: 'Dazu fehlt Euch das Recht (oder Ihr seid nicht im Dienst).',
    invalid_office: 'Unbekanntes Marktamt.', not_at_office: 'Ihr steht nicht beim Marktmeister.', nothing_to_collect: 'Hier liegt nichts für Euch.',
    quota_exhausted: 'Tageskontingent erschöpft.', signoff_required: 'Dafür ist eine Gegenzeichnung nötig.', db_error: 'Fehler beim Speichern.',
  });

  const S = { open: false, view: null, data: null, tab: null, busy: false, offset: 0, picks: {}, form: null, qty: {} };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const nowS = () => Math.floor(Date.now() / 1000) + S.offset;
  const left = (ts) => {
    const s = Math.max(0, Number(ts) - nowS());
    if (s <= 0) return 'abgelaufen';
    const hh = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60);
    return hh > 0 ? `${hh} Std ${m} Min` : `${m} Min`;
  };
  const dis = (cond) => (cond && !S.busy ? {} : { disabled: true });
  const LAW_WHY = { no_license: 'Kein gültiger Marktschein', forbidden_zone: 'Steht in einer Sperrzone', expired: 'Standzeit abgelaufen' };

  function hide() { S.open = false; S.view = null; S.data = null; U.closeModal(null); app.classList.add('rm-hidden'); }
  function close() { if (!S.open) return; hide(); U.post('pm:close', {}); }
  $('btn-close').addEventListener('click', close);

  async function run(promise) {
    if (S.busy) return { ok: false };
    S.busy = true;
    render();
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && S.open) {
      if (r.data.result && r.data.result.label) U.toast(r.data.result.label, 'success');
      if (r.data.closed) { close(); return r; }
      if (r.data.view) { S.data = r.data.view; S.offset = (Number(S.data.now) || 0) - Math.floor(Date.now() / 1000); }
    }
    if (S.open) render();
    return r;
  }

  // ---------------------------------------------------------------------------
  // Aufstellen
  // ---------------------------------------------------------------------------
  function renderSetup() {
    const d = S.data;
    if (!S.form) S.form = { name: '', hours: d.defaultHours, mode: (U.arr(d.modes)[0] || {}).value || 'self' };
    const f = S.form;
    const rent = (d.rentPerHour || 0) * (f.hours || 0);
    const wage = f.mode === 'npc' ? (d.wagePerHour || 0) * (f.hours || 0) : 0;
    const blockers = [];
    if (d.forbidden) blockers.push(`Hier ist das Aufstellen verboten: ${d.forbidden}.`);
    if (!d.zone && !d.outsideAllowed) blockers.push('Stände sind nur auf den Marktplätzen erlaubt.');
    if (d.zoneFull) blockers.push('Der Marktplatz ist voll.');
    if (d.needsLicense && !d.licenseOk) blockers.push('Außerhalb der Marktplätze braucht Ihr einen eigenen, gültigen Handels- & Marktschein bei Euch.');
    if (d.limitReached) blockers.push('Ihr habt bereits einen offenen Stand.');
    if (d.cooldown > 0) blockers.push(`Ihr könnt erst in ${Math.ceil(d.cooldown / 60)} Min wieder aufbauen.`);
    const mode = U.arr(d.modes).find((m) => m.value === f.mode);
    fill(panel(h('h2', { text: 'Marktstand aufstellen' }),
      kv([['Ort', d.zone || 'Freies Gelände'], ['Stadt / Kasse', d.city], ['Marktschein', d.needsLicense ? (d.licenseOk ? 'vorhanden' : 'fehlt') : 'nicht nötig (Marktplatz)']]),
      ...blockers.map((b) => h('div', { class: 'note warn', text: b })),
      h('div', { class: 'form' },
        U.field(`Name des Standes (${d.nameMin}–${d.nameMax} Zeichen)`, U.inp(f.name, (v) => { f.name = v; render(); }, { maxlength: d.nameMax })),
        U.field('Dauer', U.sel(U.arr(d.hours).map((x) => ({ value: x, label: `${x} Stunden` })), f.hours, (v) => { f.hours = Number(v); render(); })),
        U.field('Verkauf', U.sel(U.arr(d.modes).map((m) => ({ value: m.value, label: m.label })), f.mode, (v) => { f.mode = v; render(); }))),
      mode ? h('p', { class: 'small', text: mode.note }) : null,
      kv([[d.zone ? 'Standgeld' : 'Pacht', U.money(rent)], ['Lohn Verkäufer', U.money(wage)], ['Zusammen (Bargeld)', h('strong', { text: U.money(rent + wage) })], ['Euer Bargeld', U.money(d.cash)]]),
      h('p', { class: 'small', text: 'Nach „Platz wählen“ seht Ihr eine Vorschau vor Euch. Pfeiltasten drehen, Enter stellt auf, Rücktaste bricht ab. Der Server prüft Platz, Abstand und Sperrzonen.' }),
      h('div', { class: 'actions' }, btn('Platz wählen', () => {
        U.post('pm:place', { slot: d.slot, input: { name: f.name, hours: f.hours, mode: f.mode } });
        hide();
      }, '', dis(blockers.length === 0 && (f.name || '').trim().length >= d.nameMin && d.cash >= rent + wage)))));
  }

  // ---------------------------------------------------------------------------
  // Stand: Kunde
  // ---------------------------------------------------------------------------
  function buyTable(d) {
    const rows = U.arr(d.stock);
    if (!rows.length) return h('p', { class: 'small', text: 'Der Stand ist leer.' });
    return h('table', { class: 'tbl' },
      h('thead', null, h('tr', null, h('th', { text: 'Ware' }), h('th', { text: 'Preis' }), h('th', { text: 'Vorrat' }), h('th', { text: '' }))),
      h('tbody', null, ...rows.map((r) => h('tr', null,
        h('td', null, h('span', { text: r.label }), r.special ? badge('Einzelstück') : null),
        h('td', { class: 'td-right', text: U.money(r.price) }), h('td', { class: 'td-right', text: String(r.count) }),
        h('td', null, d.isOwner ? null : h('div', { class: 'row-inline' },
          r.count > 1 ? U.num(S.qty[r.id] || 1, (v) => { S.qty[r.id] = Math.max(1, Math.min(r.count, Number(v) || 1)); }, { min: 1, max: r.count, style: 'width:60px' }) : null,
          btn('Kaufen', () => run(U.call('sBuy', d.id, r.id, S.qty[r.id] || 1, r.price)), '', dis(d.cash >= r.price))))))));
  }

  function renderCustomer() {
    const d = S.data;
    fill(panel(h('h2', { text: 'Angebot' }), buyTable(d)),
      side(h('h2', { text: d.name }), kv([['Betreiber', d.owner], ['Verkauf', d.modeLabel], ['Ort', d.zone || 'Freies Gelände'], ['Geöffnet noch', left(d.endsAt)], ['Euer Bargeld', U.money(d.cash)]]),
        h('p', { class: 'small', text: 'Bezahlt wird bar. Die Marktabgabe der Stadt ist im Preis enthalten.' })));
  }

  // ---------------------------------------------------------------------------
  // Stand: Betreiber
  // ---------------------------------------------------------------------------
  async function priceDialog(r) {
    let p = r.price;
    const ok = await U.modal(`Preis: ${r.label}`, U.field('Preis je Stück ($)', U.moneyInp(p, (v) => { p = v; })), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Übernehmen', value: true, cls: 'rm-btn', primary: true }]);
    if (ok && p) run(U.call('sPrice', S.data.id, r.id, p));
  }
  async function takeDialog(r) {
    let n = r.count;
    const ok = await U.modal(`Zurücknehmen: ${r.label}`, U.field('Anzahl', U.num(n, (v) => { n = v; }, { min: 1, max: r.count })), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Zurücknehmen', value: true, cls: 'rm-btn', primary: true }]);
    if (ok && n > 0) run(U.call('sUnstock', S.data.id, r.id, Math.min(r.count, n)));
  }

  function renderOwnerStock() {
    const d = S.data;
    const rows = U.arr(d.stock);
    fill(panel(h('h2', { text: 'Ausgelegte Ware' }), rows.length ? h('table', { class: 'tbl' },
      h('thead', null, h('tr', null, h('th', { text: 'Ware' }), h('th', { text: 'Preis' }), h('th', { text: 'Menge' }), h('th', { text: '' }))),
      h('tbody', null, ...rows.map((r) => h('tr', null, h('td', { text: r.label }), h('td', { class: 'td-right', text: U.money(r.price) }), h('td', { class: 'td-right', text: String(r.count) }),
        h('td', null, h('div', { class: 'row-inline' }, btn('Preis', () => priceDialog(r), 'ghost', dis(true)), btn('Zurück', () => takeDialog(r), 'ghost', dis(true))))))))
      : h('p', { class: 'small', text: 'Noch nichts ausgelegt. Unter „Auslegen“ legt Ihr Ware aus Eurem Inventar in den Stand.' })),
    side(h('h2', { text: d.name }), kv([['Belegt', `${rows.length} / ${d.limits.maxSlots} Fächer`], ['Verkauf', d.modeLabel], ['Geöffnet noch', left(d.endsAt)]])));
  }

  function renderOwnerAdd() {
    const d = S.data;
    const inv = U.arr(d.inventory);
    const lim = d.limits;
    const chosen = Object.keys(S.picks);
    fill(panel(h('h2', { text: 'Aus dem Inventar auslegen' }), inv.length ? h('table', { class: 'tbl' }, h('tbody', null, ...inv.map((it) => {
      const p = S.picks[it.slot];
      return h('tr', { class: it.allowed ? '' : 'off' },
        h('td', null, U.chk('', !!p, (v) => { if (v) S.picks[it.slot] = { count: it.count, price: 100 }; else delete S.picks[it.slot]; render(); }, it.allowed ? {} : { disabled: true })),
        h('td', { text: it.label }), h('td', { class: 'td-right', text: `${it.count}×` }),
        h('td', null, p ? h('div', { class: 'row-inline' },
          it.count > 1 ? U.num(p.count, (v) => { p.count = Math.max(1, Math.min(it.count, Number(v) || 1)); }, { min: 1, max: it.count, style: 'width:64px', title: 'Anzahl' }) : null,
          U.moneyInp(p.price, (v) => { p.price = v; }, { style: 'width:90px', title: 'Preis je Stück ($)' })) : (it.allowed ? null : h('span', { class: 'small', text: 'nicht erlaubt' }))));
    }))) : h('p', { class: 'small', text: 'Ihr tragt nichts bei Euch.' })),
    side(h('h2', { text: 'Auslegen' }), kv([['Ausgewählt', String(chosen.length)], ['Preis-Spanne', `${U.money(lim.priceMin)} – ${U.money(lim.priceMax)}`]]),
      h('p', { class: 'small', text: 'Gleiche Ware zum gleichen Preis wird zusammengelegt. Leihgaben, Waffen, Geld und Urkunden dürfen nicht verkauft werden.' }),
      h('div', { class: 'actions' }, btn('Auslegen', async () => {
        const picks = Object.entries(S.picks).map(([slot, p]) => ({ slot: Number(slot), count: Number(p.count), price: Number(p.price) }));
        const r = await run(U.call('sStock', d.id, picks));
        if (r.ok) { S.picks = {}; render(); }
      }, '', dis(chosen.length > 0)))));
  }

  function renderOwnerTill() {
    const d = S.data;
    const lim = d.limits;
    if (!S.form) S.form = { hours: U.arr(lim.hours)[0], name: d.name };
    const f = S.form;
    const extCost = (lim.rentPerHour + lim.wagePerHour) * (f.hours || 0);
    const canRename = nowS() >= lim.renameAt;
    fill(panel(h('h2', { text: 'Kasse' }),
      d.mode === 'self' ? h('div', null, kv([['In der Kasse', U.money(d.till)], ['Fassungsvermögen', U.money(d.tillMax)], ['Umsatz gesamt', U.money(d.salesTotal)]]),
        h('div', { class: 'actions' }, btn('Kasse leeren', () => run(U.call('sTill', d.id)), '', dis(d.till > 0))))
        : h('div', null, kv([['Umsatz gesamt', U.money(d.salesTotal)]]), h('p', { class: 'small', text: 'Der Verkäufer zahlt die Einnahmen (abzüglich Marktabgabe) direkt auf Euer Konto.' })),
      h('h3', { text: 'Letzte Verkäufe' }),
      U.arr(d.sales).length ? h('ul', { class: 'list' }, ...U.arr(d.sales).map((s) => h('li', null, h('span', { text: `${s.count}× ${s.label}` }),
        h('span', { class: 'small', text: `${U.money(s.gross)} (Abgabe ${U.money(s.tax)}) · ${U.fmtDate(s.at)}` })))) : h('p', { class: 'small', text: 'Noch keine Verkäufe.' })),
    side(h('h2', { text: 'Stand' }), kv([['Geöffnet noch', left(d.endsAt)], ['Höchstdauer', `${lim.maxTotalHours} Std`]]),
      h('div', { class: 'form' },
        U.field('Verlängern um', U.sel(U.arr(lim.hours).map((x) => ({ value: x, label: `${x} Stunden` })), f.hours, (v) => { f.hours = Number(v); render(); })),
        h('div', { class: 'actions' }, btn(`Verlängern (${U.money(extCost)})`, () => run(U.call('sExtend', d.id, f.hours)), '', dis(d.cash >= extCost))),
        U.field('Name', U.inp(f.name, (v) => { f.name = v; }, { maxlength: lim.nameMax })),
        h('div', { class: 'actions' }, btn('Umbenennen', () => run(U.call('sRename', d.id, f.name)), 'ghost', dis(canRename)))),
      !canRename ? h('p', { class: 'small', text: 'Umbenennen ist nur alle 30 Minuten möglich.' }) : null,
      h('div', { class: 'actions' }, btn('Stand abbauen', async () => {
        if (await U.confirm('Stand abbauen', 'Ware, Kasse und Zubehör nehmt Ihr mit; was Ihr nicht tragen könnt, liegt beim Marktmeister. Bezahltes Standgeld wird nicht erstattet.', 'Abbauen', true)) run(U.call('sClose', d.id));
      }, 'danger', dis(true)))));
  }

  // ---------------------------------------------------------------------------
  // Stand: Kontrolle
  // ---------------------------------------------------------------------------
  function renderLaw() {
    const d = S.data;
    const g = d.law;
    fill(panel(h('h2', { text: 'Marktkontrolle' }),
      kv([['Stand', d.name], ['Betreiber', d.owner], ['Ort', d.zone || 'Freies Gelände'], ['Schein nötig', g.needsLicense ? 'ja' : 'nein (Marktplatz)'],
        ['Marktschein', g.needsLicense ? (g.licenseValid ? badge('gültig', 'ok') : badge('fehlt / ungültig', 'err')) : '–'],
        ['Sperrzone', g.forbidden || 'nein'], ['Aufgestellt', U.fmtDate(g.placedAt)], ['Geöffnet noch', left(d.endsAt)], ['Ware', `${U.arr(d.stock).length} Posten`]]),
      g.removable ? h('div', { class: 'note warn', text: `Räumung zulässig: ${LAW_WHY[g.removeWhy] || g.removeWhy}.` })
        : h('div', { class: 'note', text: 'Der Stand ist ordnungsgemäß. Eine Räumung ist nicht zulässig.' }),
      g.canRemove ? h('div', { class: 'actions' }, btn('Stand räumen', async () => {
        const why = await U.prompt('Stand räumen', 'Begründung (wird protokolliert)', LAW_WHY[g.removeWhy] || '');
        if (why) run(U.call('lRemove', d.id, why));
      }, 'danger', dis(g.removable))) : h('p', { class: 'small', text: 'Räumen dürfen Sheriff oder Bürgermeister (Recht „Marktstand abbauen lassen“).' })));
  }

  // ---------------------------------------------------------------------------
  // Marktmeister
  // ---------------------------------------------------------------------------
  function renderOffice() {
    const d = S.data;
    const claims = U.arr(d.claims);
    const REASON = { closed: 'abgebaut', expired: 'abgelaufen', removed: 'geräumt' };
    if (S.tab === 'rules') {
      const r = d.rules;
      return fill(panel(h('h2', { text: 'Marktplätze' }), h('table', { class: 'tbl' },
        h('thead', null, h('tr', null, h('th', { text: 'Platz' }), h('th', { text: 'Standgeld / Std' }), h('th', { text: 'Belegt' }))),
        h('tbody', null, ...U.arr(d.zones).map((z) => h('tr', null, h('td', { text: z.label }), h('td', { class: 'td-right', text: U.money(z.rentPerHour) }),
          h('td', { class: 'td-right', text: `${z.stalls} / ${z.maxStalls}` })))))),
      side(h('h2', { text: 'Marktordnung' }), h('ul', { class: 'list rules' },
        h('li', { text: 'Auf Marktplätzen darf jeder gegen Standgeld aufstellen.' }),
        h('li', { text: r.outsideAllowed ? `Außerhalb nur mit eigenem Handels- & Marktschein${r.business ? ' und Gewerbeschein' : ''}; Pacht ${U.money(r.outsideRent)} je Stunde.` : 'Außerhalb der Marktplätze ist das Aufstellen verboten.' }),
        h('li', { text: 'Verboten: Bahngleise und Bahnhöfe, Bankeingänge, Wachen und Gefängnisse.' }),
        h('li', { text: `Höchstens ${r.perCid} Stand je Person, Aufbau alle ${r.cooldownMin} Minuten, längstens ${r.maxHours} Stunden.` }),
        h('li', { text: `Verkäufer: ${U.money(r.wagePerHour)} je Stunde.` }),
        h('li', { text: `Rückgaben liegen ${r.claimDays} Tage bereit, danach verfallen sie.` }))));
    }
    fill(panel(h('h2', { text: 'Rückgaben' }), claims.length ? h('div', { class: 'cards' }, ...claims.map((c) => h('div', { class: 'card' },
      h('div', { class: 'stamp' + (c.reason === 'removed' ? ' err' : ''), text: REASON[c.reason] || c.reason }),
      h('div', { class: 'name', text: c.stall }), h('div', { class: 'meta', text: `bis ${U.fmtDate(c.untilAt)}` }),
      h('div', { class: 'small', text: [c.items, c.cash > 0 ? U.money(c.cash) : null].filter(Boolean).join(' · ') || 'leer' }),
      h('div', { class: 'actions' }, btn('Abholen', () => run(U.call('oCollect', d.office, c.id)), '', dis(true)))))) : h('p', { class: 'small', text: 'Für Euch liegt nichts bereit.' })),
    side(h('h2', { text: 'Eure Stände' }), U.arr(d.mine).length ? h('ul', { class: 'list' }, ...U.arr(d.mine).map((s) => h('li', null, h('span', { text: s.name }),
      h('span', { class: 'small', text: `${s.zone || 'Freies Gelände'} · noch ${left(s.endsAt)}` })))) : h('p', { class: 'small', text: 'Kein offener Stand.' })));
  }

  // ---------------------------------------------------------------------------
  function render() {
    if (!S.open || !S.data) return;
    const d = S.data;
    let tabs = [];
    if (S.view === 'stall') {
      tabs = d.isOwner ? [['stock', 'Ware'], ['add', 'Auslegen'], ['till', 'Kasse & Stand']] : [['buy', 'Angebot']];
      if (d.law) tabs.push(['law', 'Kontrolle']);
    } else if (S.view === 'office') tabs = [['claims', 'Rückgaben'], ['rules', 'Marktordnung']];
    if (tabs.length && !tabs.find(([k]) => k === S.tab)) S.tab = tabs[0][0];
    $('tabs').replaceChildren(...tabs.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; S.form = null; render(); },
    })));
    $('pm-title').textContent = S.view === 'setup' ? 'Marktstand' : (S.view === 'office' ? d.label : d.name);
    const sub = [];
    if (S.view === 'stall') { sub.push(badge(d.modeLabel)); if (d.isOwner) sub.push(badge('Euer Stand', 'ok')); if (d.law) sub.push(badge('Obrigkeit')); }
    $('pm-sub').replaceChildren(...sub);
    if (S.view === 'setup') return renderSetup();
    if (S.view === 'office') return renderOffice();
    ({ buy: renderCustomer, stock: renderOwnerStock, add: renderOwnerAdd, till: renderOwnerTill, law: renderLaw }[S.tab])();
  }

  function open(view, data) {
    U.closeModal(null);
    S.open = true;
    S.view = view;
    S.data = data || {};
    S.tab = null;
    S.busy = false;
    S.picks = {};
    S.qty = {};
    S.form = null;
    S.offset = (Number(S.data.now) || Math.floor(Date.now() / 1000)) - Math.floor(Date.now() / 1000);
    $('frame').classList.toggle('small', view === 'setup');
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.open, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    stalls: (m) => {
      if (!S.open || S.view !== 'stall' || !S.data) return;
      const ids = U.arr(m.data && m.data.ids).map(Number);
      if (!ids.includes(Number(S.data.id))) { U.toast('Der Stand wurde geschlossen.', 'error'); close(); }
    },
  });
})();
