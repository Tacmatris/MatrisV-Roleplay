/*
  rm_housing :: app.js
  Ansicht 'housing' mit den Reitern Haustür (am Eingang), Meine Immobilien und Grundbuchamt (am Amt).
  Wo der Spieler steht, Rollen und Befugnisse liefert der Server; jede Aktion prüft er erneut. Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_office: 'Nur am Grundbuchamt.', wrong_office: 'Das erledigt das Grundbuchamt der Stadt, in der die Immobilie liegt.',
    not_at_house: 'Nur direkt am Haus.', not_at_house_or_office: 'Nur am Haus oder am Grundbuchamt.', not_at_door: 'Du stehst an keiner Haustür.',
    unknown_property: 'Unbekannte Immobilie.', not_available: 'Diese Immobilie ist nicht mehr frei.', owned_limit: 'Du besitzt bereits so viele Immobilien wie erlaubt.',
    lease_limit: 'Du hast bereits so viele Pachten wie erlaubt.', buyer_owned_limit: 'Der Käufer besitzt bereits genug Immobilien.',
    tenant_lease_limit: 'Der Mieter hat bereits genug Pachten.', broker_only: 'Nur über einen Makler.', invalid_periods: 'Ungültige Anzahl Wochen.',
    prepay_limit: 'So weit im Voraus kann nicht gezahlt werden.', not_tenant: 'Du bist hier nicht Mieter.', tenancy_ending: 'Das Mietverhältnis ist gekündigt.',
    storage_not_empty: 'Das Lager muss zuerst geleert werden.', owner_only: 'Nur der Eigentümer (ohne Untermieter).', has_tenant: 'Das Haus ist vermietet.',
    not_resident: 'Du wohnst hier nicht.', key_limit: 'Es sind schon alle Schlüssel ausgegeben – Schloss tauschen setzt sie zurück.',
    cannot_carry: 'Du kannst nichts mehr tragen.', missing_materials: 'Dir fehlt Baumaterial.', already_built: 'Schon gebaut.',
    upgrade_not_possible_here: 'Hier nicht möglich.', requires_storage2: 'Zuerst die Vorratskammer bauen.', city_cannot_pay: 'Die Stadtkasse kann gerade nicht zahlen.',
    invalid_price: 'Ungültiger Preis.', invalid_target: 'Ungültige Person.', target_too_far: 'Die Person steht zu weit weg.', target_not_loaded: 'Die Person ist nicht bereit.',
    declined: 'Abgelehnt.', state_changed: 'Inzwischen hat sich etwas geändert – bitte neu öffnen.', not_landlord: 'Nur der Vermieter.', already_ending: 'Bereits gekündigt.',
    unknown_claim: 'Unbekanntes Räumungsgut.', claim_not_empty: 'Da liegt noch etwas.', inventory_unavailable: 'Das Inventar ist gerade nicht erreichbar.',
    no_tenant: 'Hier wohnt kein Mieter.', rent_paid: 'Die Miete ist bezahlt.', not_owned: 'Die Immobilie gehört niemandem.',
    no_overdue_tax: 'Keine ausreichende überfällige Steuerschuld.', signoff_requested: 'Gegenzeichnung angefragt – ein Vorgesetzter muss zustimmen.',
    no_key: 'Du hast keinen passenden Schlüssel.', cooldown: 'Bitte kurz warten.', need_lockpick: 'Dazu brauchst du einen Dietrich.',
    lockpick_failed: 'Das Schloss gibt nicht nach.', door_open: 'Die Tür ist nicht verschlossen.', have_key: 'Du hast doch einen Schlüssel.',
    nobody_lives_here: 'Hier wohnt niemand.', occupant_offline: 'Hier ist gerade niemand zu Hause.', target_cooldown: 'Hier wurde eben erst eingebrochen.',
    not_enough_law: 'Zu wenige Gesetzeshüter im Dienst.', not_enough_rivals: 'Zu wenige Gesetzeshüter im Dienst.',
    too_many_participants: 'Zu viele Beteiligte.', no_warrant: 'Kein Durchsuchungsbeschluss gegen die Bewohner.', moved: 'Abgebrochen: du hast dich bewegt.',
    busy: 'Du bist gerade beschäftigt.', db_error: 'Datenbankfehler – nichts wurde gebucht.',
  });

  const STATUS = { free: 'Frei', owned: 'Privatbesitz', leased: 'Verpachtet' };
  const RENT = { paid: ['bezahlt', 'ok'], arrears: ['Rückstand', 'warn'], evict: ['Räumung fällig', 'err'] };

  const S = { view: null, data: null, busy: false, tab: 'mine', weeks: {}, people: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', { text: v })]));
  const kg = (g) => `${Math.round((Number(g) || 0) / 1000)} kg`;

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('ho:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg, changed) {
    if (S.busy) return { ok: false };
    S.busy = true;
    $('status-line').textContent = 'Bitte warten …';
    const r = await U.act(promise, okMsg);
    S.busy = false;
    $('status-line').textContent = '';
    if (r.ok && r.data && typeof r.data === 'object' && !Array.isArray(r.data) && r.data.mine && S.view) { S.data = r.data; render(); }
    if (r.ok && changed) U.post('ho:changed', {});
    return r;
  }

  // Personen in der Nähe wählen (Käufer, Mieter, Kunde)
  async function pickPerson(title) {
    const r = await U.call('nearby');
    if (!r || !r.ok) { U.toast(U.reason(r && r.data), 'error'); return null; }
    const list = U.arr(r.data);
    if (!list.length) { U.toast('Niemand steht in der Nähe.', 'error'); return null; }
    let chosen = list[0].id;
    const s = U.sel(list.map((p) => ({ value: p.id, label: p.name })), chosen, (v) => { chosen = Number(v); });
    const ok = await U.modal(title, U.field('Person', s), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Weiter', value: true, cls: 'rm-btn', primary: true }]);
    return ok ? chosen : null;
  }

  async function askWeeks(title, room, unit) {
    let n = Math.max(1, Math.min(room || 1, 1));
    const total = h('div', { class: 'small', text: '' });
    const upd = () => { total.textContent = `Summe: ${U.money(unit * n)}`; };
    const i = U.num(n, (v) => { n = Math.round(Number(v) || 0); upd(); }, { min: '1', max: String(Math.max(1, room || 1)), step: '1' });
    upd();
    const ok = await U.modal(title, h('div', null, U.field('Wochen', i), total), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Zahlen', value: true, cls: 'rm-btn', primary: true }]);
    if (!ok) return null;
    if (n < 1 || n > Math.max(1, room || 1)) { U.toast(U.reason('invalid_periods'), 'error'); return null; }
    return n;
  }

  function tabs() {
    const d = S.data;
    const list = [];
    if (d.at && d.at.property) list.push(['door', 'Haustür']);
    list.push(['mine', 'Meine Immobilien']);
    if (d.office) list.push(['office', 'Grundbuchamt']);
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  // ---------------------------------------------------------------------------
  // Haustür
  // ---------------------------------------------------------------------------
  function renderDoor() {
    const a = S.data.at;
    const acts = [];
    if (a.access) acts.push(btn(a.locked ? 'Aufschließen' : 'Abschließen', () => run(U.call('door'), a.locked ? 'Aufgeschlossen.' : 'Abgeschlossen.').then((r) => {
      if (r.ok && S.data) { S.data.at.locked = r.data.locked; render(); }
    })));
    acts.push(btn('Klopfen', () => run(U.call('knock'), 'Du klopfst an.'), 'ghost'));
    if (!a.access && a.burglary && a.inhabited && a.locked) {
      acts.push(btn('Schloss knacken', async () => {
        if (!await U.confirm('Einbruch', 'Mit einem Dietrich das Schloss knacken? Das ist ein Verbrechen – Nachbarn könnten das Gesetz rufen.', 'Knacken', true)) return;
        close();
        U.call('burgle').then((r) => { if (!r || !r.ok) U.toast(U.reason(r && r.data), 'error'); });
      }, 'danger'));
    }
    if (a.law && !a.access) {
      acts.push(btn('Durchsuchen (Gesetz)', async () => {
        if (!await U.confirm('Hausdurchsuchung', 'Mit Durchsuchungsbeschluss gegen die Bewohner (oder gegengezeichnet ohne) die Tür öffnen?', 'Öffnen', true)) return;
        run(U.call('lawSearch'), 'Die Tür ist offen.');
      }, 'danger'));
    }
    const mine = U.arr(S.data.mine).find((p) => p.id === a.property);
    fill(panel(
      h('div', { class: 'door-head' }, h('h2', { text: a.propertyLabel || 'Haus' }),
        h('span', { class: 'door-lock ' + (a.locked ? 'locked' : 'open'), text: a.locked ? 'verschlossen' : 'offen' })),
      a.access ? h('div', { class: 'small', text: mine ? `Du wohnst hier (${mine.roleLabel}).` : 'Du hast einen passenden Schlüssel.' })
        : h('div', { class: 'small', text: a.inhabited ? 'Hier wohnt jemand.' : 'Steht leer – zu kaufen oder zu pachten am Grundbuchamt.' }),
      h('div', { class: 'actions' }, acts),
      mine ? h('div', { class: 'actions' }, btn('Zur Verwaltung', () => { S.tab = 'mine'; render(); }, 'ghost')) : null),
    side(h('h3', { text: 'Hinweise' }),
      h('div', { class: 'note', text: 'Bewohner und Inhaber eines gültigen Schlüssels können auf- und abschließen. Ein neues Schloss macht alle alten Schlüssel wertlos.' }),
      h('div', { class: 'small', text: 'Das Lager öffnest du an der Truhe im Haus.' })));
  }

  // ---------------------------------------------------------------------------
  // Meine Immobilien
  // ---------------------------------------------------------------------------
  function upgradeList(p, canBuild) {
    return U.arr(p.upgrades).map((u) => h('div', { class: 'upg' + (u.built ? ' built' : '') },
      h('div', null, h('div', { text: `${u.label}${u.slots ? ` (${u.slots} Plätze, ${kg(u.weight)})` : ''}` }),
        h('div', { class: 'mats', text: `${U.money(u.price)} · ${U.arr(u.materials).map((m) => `${m.count}× ${m.label}`).join(', ')}` })),
      u.built ? badge('gebaut', 'ok') : (canBuild && u.possible ? btn('Bauen', async () => {
        if (!await U.confirm(u.label, `Für ${U.money(u.price)} und das Material bauen lassen?`, 'Bauen')) return;
        run(U.call('upgrade', p.id, u.key), `${u.label} gebaut.`);
      }) : h('span', { class: 'small', text: u.possible ? 'nur am Haus' : U.reason(u.why) }))));
  }

  function propCard(p) {
    const d = S.data;
    const at = d.at || {};
    const atHouse = at.property === p.id;
    const atOffice = d.office && d.office.city === p.city;
    const resident = p.role === 'owner' || p.role === 'tenant' || p.role === 'lessee';
    const t = p.tenancy;
    const rows = [['Art', `${p.kind} · ${p.cityLabel}`], ['Lager', `${p.slots} Plätze · ${kg(p.weight)}`]];
    if (p.role === 'owner' || p.role === 'landlord') {
      rows.push(['Kaufpreis', U.money(p.purchasePrice)]);
      if (p.tax && p.tax.enabled && p.tax.weekly !== null && p.tax.weekly !== undefined) rows.push(['Grundsteuer', `${U.money(p.tax.weekly)} je Woche · nächster Bescheid ${U.fmtDate(p.tax.nextAt)}`]);
    }
    if (t) {
      const lbl = (RENT[t.state] || [t.state])[0];
      rows.push(['Miete', `${U.money(t.rent)} je Woche`], ['Bezahlt bis', `${U.fmtDate(t.paidUntil)} (${lbl})`]);
      if (t.tenant) rows.push(['Mieter', t.tenant]);
      if (t.landlord) rows.push(['Vermieter', t.landlord]);
      if (t.endsAt) rows.push(['Endet', U.fmtDate(t.endsAt)]);
    }
    if (resident) rows.push(['Schlüssel', `${p.keys} von ${p.maxKeys} ausgegeben`]);
    const acts = [];
    if ((p.role === 'tenant' || p.role === 'lessee') && t && !t.endsAt) {
      acts.push(btn('Miete zahlen', async () => {
        const n = await askWeeks(`Miete: ${p.label}`, Math.max(1, t.room), t.rent);
        if (n) run(U.call('payRent', p.id, n), 'Miete bezahlt.');
      }, null, t.room < 1 && t.state === 'paid' ? { disabled: true, title: 'Schon für die Höchstdauer bezahlt' } : {}));
    }
    if (resident && (atHouse || atOffice)) {
      acts.push(btn(`Schlüssel (${U.money(at.keyFee)})`, () => run(U.call('issueKey', p.id), 'Schlüssel nachgemacht.'), 'ghost'));
    }
    if (resident && atHouse) {
      acts.push(btn(`Schloss tauschen (${U.money(at.lockFee)})`, async () => {
        if (!await U.confirm('Schloss tauschen', 'Alle bisher ausgegebenen Schlüssel werden ungültig.', 'Tauschen', true)) return;
        run(U.call('changeLocks', p.id), 'Neues Schloss eingebaut.');
      }, 'ghost'));
    }
    if (p.role === 'tenant' || p.role === 'lessee') {
      acts.push(btn('Ausziehen', async () => {
        if (!await U.confirm('Auszug', `Das Mietverhältnis für „${p.label}“ beenden? Das Lager muss leer sein; bezahlte Miete wird nicht erstattet.`, 'Ausziehen', true)) return;
        run(U.call('moveOut', p.id), 'Ausgezogen.', true);
      }, 'danger'));
    }
    if (p.role === 'owner' && (atHouse || atOffice)) {
      acts.push(btn('Untervermieten', async () => {
        const target = await pickPerson('Untervermieten an');
        if (!target) return;
        let rent = 2000;
        let weeks = 1;
        const ok = await U.modal('Mietvertrag', h('div', null,
          U.field('Miete je Woche ($)', U.moneyInp(rent, (v) => { rent = v; })),
          U.field('Wochen im Voraus', U.num(weeks, (v) => { weeks = Math.round(Number(v) || 0); }, { min: '1', max: String(d.maxPrepay), step: '1' })),
          h('div', { class: 'small', text: 'Der Mieter muss zustimmen und zahlt sofort. Das Lager muss leer sein.' })), [
          { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Anbieten', value: true, cls: 'rm-btn', primary: true }]);
        if (!ok) return;
        run(U.callT(40000, 'sublet', p.id, target, rent || 0, weeks || 0), 'Vermietet.', true);
      }, 'ghost'));
    }
    if (p.role === 'landlord' && t && !t.endsAt) {
      acts.push(btn('Kündigen', async () => {
        if (!await U.confirm('Kündigung', 'Das Mietverhältnis endet mit Ablauf der bezahlten Zeit (mindestens ein Tag).', 'Kündigen', true)) return;
        run(U.call('endSublet', p.id), 'Gekündigt.');
      }, 'danger'));
    }
    if ((p.role === 'owner' || p.role === 'landlord') && atOffice) {
      acts.push(btn('Verkaufen', async () => {
        const target = await pickPerson('Verkaufen an');
        if (!target) return;
        let price = p.purchasePrice;
        const ok = await U.modal('Kaufvertrag', h('div', null, U.field('Preis ($)', U.moneyInp(price, (v) => { price = v; })),
          h('div', { class: 'small', text: `Übertragungsabgabe ${(d.office.transferBp / 100).toFixed(1)} % an die Stadtkasse. Der Käufer muss zustimmen.` })), [
          { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Anbieten', value: true, cls: 'rm-btn', primary: true }]);
        if (!ok) return;
        run(U.callT(40000, 'sellPlayer', p.id, target, price || 0), 'Verkauft.', true);
      }, 'ghost'));
    }
    if (p.role === 'owner' && atOffice) {
      acts.push(btn(`An die Stadt (${U.money(p.sellBack)})`, async () => {
        if (!await U.confirm('Rückgabe', `„${p.label}“ für ${U.money(p.sellBack)} an die Stadt zurückgeben? Das Lager muss leer sein.`, 'Zurückgeben', true)) return;
        run(U.call('sellCity', p.id), 'Zurückgegeben.', true);
      }, 'danger'));
    }
    const stampCls = t ? ({ paid: 'ok', arrears: '', evict: 'err' })[t.state] : 'ok';
    return h('div', { class: 'card' + (atHouse ? ' sel' : '') },
      h('div', { class: 'name', text: p.label }), h('span', { class: 'stamp ' + (stampCls || ''), text: p.roleLabel || '' }),
      kv(rows),
      (p.role === 'owner' || p.role === 'landlord') && U.arr(p.upgrades).length ? h('div', null, h('h3', { text: 'Ausbau' }), upgradeList(p, p.role === 'owner' && atHouse)) : null,
      acts.length ? h('div', { class: 'actions' }, acts) : null);
  }

  function renderMine() {
    const d = S.data;
    const list = U.arr(d.mine);
    const claims = U.arr(d.claims);
    const atOffice = d.office;
    fill(panel(h('h2', { text: 'Meine Immobilien' }),
      list.length ? h('div', { class: 'cards' }, list.map(propCard))
        : h('div', { class: 'rm-empty', text: 'Du besitzt oder pachtest nichts. Am Grundbuchamt gibt es freie Häuser, Hütten und Zimmer.' })),
    side(h('h3', { text: 'Räumungsgut' }),
      claims.length ? h('ul', { class: 'list' }, claims.map((c) => h('li', null,
        h('span', null, h('div', { text: c.property }), h('div', { class: 'small', text: `${c.cityLabel} · bis ${U.fmtDate(c.expiresAt)}` })),
        atOffice && atOffice.city === c.city ? h('span', { class: 'row-inline' },
          btn('Abholen', () => { close(); U.call('claimOpen', c.id).then((r) => { if (!r || !r.ok) U.toast(U.reason(r && r.data), 'error'); }); }),
          btn('Erledigt', () => run(U.call('claimDone', c.id), 'Abgeschlossen.'), 'ghost'))
          : h('span', { class: 'small', text: 'am Amt der Stadt' }))))
        : h('div', { class: 'rm-empty', text: 'Nichts abzuholen.' }),
      h('h3', { text: 'Gut zu wissen' }),
      h('div', { class: 'note', text: `Miete wird je ${d.periodDays} Tage fällig und kann bis zu ${d.maxPrepay} Wochen im Voraus bezahlt werden. Nach der Schonfrist wird geräumt – dein Hab liegt dann am Grundbuchamt.` })));
  }

  // ---------------------------------------------------------------------------
  // Grundbuchamt
  // ---------------------------------------------------------------------------
  async function brokerDeal(e) {
    const target = await pickPerson(`Vermitteln: ${e.label}`);
    if (!target) return;
    let kind = 'buy';
    let weeks = 1;
    const ok = await U.modal('Vermittlung', h('div', null,
      U.field('Art', U.sel([{ value: 'buy', label: `Kauf (${U.money(e.price)})` }, { value: 'lease', label: `Pacht (${U.money(e.rent)} je Woche)` }], kind, (v) => { kind = v; })),
      U.field('Wochen (nur Pacht)', U.num(weeks, (v) => { weeks = Math.round(Number(v) || 0); }, { min: '1', max: String(S.data.maxPrepay), step: '1' })),
      h('div', { class: 'small', text: `Provision ${S.data.office.commission} % aus dem Preis an die Kasse des Amts. Der Kunde muss zustimmen.` })), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Anbieten', value: true, cls: 'rm-btn', primary: true }]);
    if (!ok) return;
    run(U.callT(40000, 'brokerDeal', e.id, kind, target, weeks || 1), 'Vermittelt.');
  }

  function officeRow(e) {
    const o = S.data.office;
    const caps = o.caps || {};
    const acts = [];
    if (e.status === 'free') {
      if (o.selfService) {
        acts.push(btn('Kaufen', async () => {
          if (!await U.confirm('Kauf', `„${e.label}“ für ${U.money(e.price)} kaufen?`, 'Kaufen')) return;
          run(U.call('buy', e.id), 'Gekauft.', true);
        }));
        acts.push(btn('Pachten', async () => {
          const n = await askWeeks(`Pacht: ${e.label}`, S.data.maxPrepay, e.rent);
          if (n) run(U.call('lease', e.id, n), 'Gepachtet.', true);
        }, 'ghost'));
      }
      if (caps.broker) acts.push(btn('Vermitteln', () => brokerDeal(e), 'ghost'));
    }
    if (caps.evict && e.tenant && e.rentState && e.rentState !== 'paid') {
      acts.push(btn('Räumen', async () => {
        if (!await U.confirm('Räumung', `Den Mieter von „${e.label}“ wegen Mietrückstand räumen? Sein Hab kommt ins Räumungsgut.`, 'Räumen', true)) return;
        run(U.call('official', 'evict', e.id), 'Geräumt.');
      }, 'danger'));
    }
    if (caps.foreclose && e.status === 'owned' && (e.overdueTax || 0) >= o.forecloseOverdue) {
      acts.push(btn('Zwangsversteigern', async () => {
        if (!await U.confirm('Zwangsversteigerung', `„${e.label}“ wegen überfälliger Steuerschuld (${U.money(e.overdueTax)}) einziehen?`, 'Einziehen', true)) return;
        run(U.call('official', 'foreclose', e.id), 'Eingezogen.');
      }, 'danger'));
    }
    const official = caps.registry || caps.evict || caps.foreclose;
    const rs = e.rentState ? RENT[e.rentState] : null;
    return h('tr', { class: e.mine ? 'mine' : '' },
      h('td', null, h('div', { text: e.label }), h('div', { class: 'small', text: `${e.kind} · Lagerstufe ${e.tier}${e.upgrades ? ` · ${e.upgrades} Ausbauten` : ''}` })),
      h('td', null, badge(STATUS[e.status] || e.status, e.status === 'free' ? 'ok' : '')),
      h('td', { class: 'td-right', text: U.money(e.price) }), h('td', { class: 'td-right', text: U.money(e.rent) }),
      official ? h('td', null, h('div', { text: e.owner || '–' }), e.tenant ? h('div', { class: 'small', text: `Mieter: ${e.tenant}` }) : null) : null,
      official ? h('td', null, rs ? badge(rs[0], rs[1]) : null, e.overdueTax ? h('div', { class: 'small neg', text: `Steuer überfällig: ${U.money(e.overdueTax)}` }) : null) : null,
      h('td', null, h('div', { class: 'actions' }, acts)));
  }

  function renderOffice() {
    const o = S.data.office;
    const caps = o.caps || {};
    const official = caps.registry || caps.evict || caps.foreclose;
    fill(panel(h('h2', { text: o.label }),
      h('table', { class: 'estate' },
        h('thead', null, h('tr', null, h('th', { text: 'Immobilie' }), h('th', { text: 'Stand' }), h('th', { text: 'Kauf' }), h('th', { text: 'Pacht/Woche' }),
          official ? h('th', { text: 'Grundbuch' }) : null, official ? h('th', { text: 'Lage' }) : null, h('th', { text: '' }))),
        h('tbody', null, U.arr(o.list).map(officeRow)))),
    side(h('h3', { text: 'Bedingungen' }),
      kv([['Höchstens', `${o.limits.Owned} Eigentum · ${o.limits.Leased} Pacht`], ['Rückgabe', `${o.sellBackPercent} % des Kaufpreises`],
        ['Übertragung', `${(o.transferBp / 100).toFixed(1)} % Abgabe`], caps.broker ? ['Provision', `${o.commission} %`] : null]),
      h('div', { class: 'note', text: 'Eigentümer zahlen wöchentlich Grundsteuer. Wer sie lange schuldig bleibt, riskiert die Zwangsversteigerung.' }),
      o.selfService ? null : h('div', { class: 'note warn', text: 'Kauf und Pacht nur über einen Makler des Amts.' })));
  }

  function render() {
    if (S.view !== 'housing') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('ho-title').textContent = d.office ? 'Grundbuchamt' : (d.at && d.at.propertyLabel ? d.at.propertyLabel : 'Haus & Hof');
    $('ho-sub').replaceChildren(...[d.office ? badge(d.office.cityLabel, 'ok') : null, badge(`${U.arr(d.mine).length} Immobilien`),
      U.arr(d.claims).length ? badge(`${U.arr(d.claims).length} Räumungsgut`, 'warn') : null].filter(Boolean));
    tabs();
    if (S.tab === 'door') renderDoor();
    else if (S.tab === 'office') renderOffice();
    else renderMine();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.tab = S.data.at && S.data.at.property ? 'door' : (S.data.office ? 'office' : 'mine');
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
  });
})();
