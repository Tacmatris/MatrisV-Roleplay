/*
  rm_government :: app.js
  Amtsstube: Amtsblatt, Steuern, Preisdeckel, Gewerbe, Steuerschulden, Haushalt. Zusaetzlich Amtsblatt-Ansicht (Befehl).
  Alle Daten per textContent; jede Aktion prueft der Server erneut (Rechte, Zustaendigkeit, Betraege).
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, $ } = U;

  U.addReasons({
    not_at_office: 'Nur in einer Amtsstube.', not_responsible: 'Diese Amtsstube ist dafür nicht zuständig.', invalid_input: 'Ungültige Eingabe.',
    invalid_rate: 'Ungültiger Steuersatz.', rate_out_of_range: 'Steuersatz außerhalb des erlaubten Rahmens.', no_change: 'Keine Änderung.',
    step_too_large: 'Zu große Änderung auf einmal.', cooldown: 'Gerade erst geändert – bitte später.', state_tax: 'Landessteuer: nur im Rathaus mit Staatskasse.',
    item_not_cappable: 'Für diese Ware gibt es keinen Preisdeckel.', invalid_price: 'Ungültiger Preis.', cap_too_low: 'Deckel liegt zu weit unter dem Richtpreis.',
    cap_too_high: 'Deckel liegt zu weit über dem Richtpreis.', no_cap: 'Kein Deckel gesetzt.', signoff_requested: 'Gegenzeichnung angefragt – warte auf Freigabe.',
    unknown_license: 'Unbekannte Gewerbeart.', invalid_name: 'Ungültiger Gewerbename (3–40 Zeichen, keine Sonderzeichen).', tax_debt_open: 'Erst überfällige Steuerschulden begleichen.',
    license_limit: 'Zu viele Gewerbescheine.', license_pending: 'Zu viele offene Anträge.', license_exists: 'Diesen Schein hast du hier schon (oder beantragt).',
    insufficient_funds: 'Nicht genug Geld (Konto oder bar).', license_not_found: 'Schein nicht gefunden.', license_not_pending: 'Antrag nicht (mehr) offen.',
    license_not_active: 'Schein nicht gültig.', renew_too_early: 'Verlängerung erst in der letzten Woche.', self_approval: 'Eigene Vorgänge darfst du nicht entscheiden.',
    reason_required: 'Bitte einen Grund angeben.', debt_not_found: 'Steuerschuld nicht (mehr) offen.', debt_changed: 'Die Schuld wurde gerade geändert – neu laden.',
    target_insufficient_funds: 'Die Person kann nicht bezahlen.', consent_denied: 'Die Person hat abgelehnt.', invalid_days: 'Ungültige Tage.',
    invalid_target: 'Keine Person gewählt.', self: 'Nicht bei dir selbst.', target_not_loaded: 'Die Person ist nicht bereit.', too_far: 'Die Person steht zu weit weg.',
    no_player_near: 'Niemand in deiner Nähe.', treasury_insufficient: 'Die Kasse reicht nicht.', unknown_job: 'Unbekannte Dienststelle.',
    account_not_found: 'Konto nicht gefunden.', banking_unavailable: 'Die Bank ist nicht erreichbar.', invalid_amount: 'Ungültiger Betrag.',
    text_required: 'Titel und Text angeben.', no_capability: 'Dazu bist du nicht befugt.', not_ready: 'Die Verwaltung öffnet gleich.',
  });

  const LIC = { pending: ['beantragt', 'warn'], active: ['gültig', 'ok'], expired: ['abgelaufen', 'warn'], revoked: ['entzogen', 'err'],
    rejected: ['abgelehnt', 'err'], cancelled: ['zurückgezogen', ''] };
  const DEBT = { open: ['offen', 'warn'], paid: ['bezahlt', 'ok'], waived: ['erlassen', 'ok'] };
  const GZ = { tax: 'Steuern', price_cap: 'Preise', license: 'Gewerbe', debt: 'Steuern', budget: 'Haushalt', notice: 'Bekanntmachung' };

  const S = { view: null, data: null, tab: 'gazette', lookup: null, queue: null, ledger: null, busy: {} };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const flags = () => U.obj(S.data && S.data.flags);
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const table = (heads, rows, empty) => rows.length === 0
    ? h('div', { class: 'rm-empty', text: empty || 'Keine Einträge.' })
    : h('table', { class: 'rm-table' }, h('thead', null, h('tr', null, heads.map((x) => h('th', { text: x })))), h('tbody', null, rows));
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const st = (map, key) => { const s = map[key] || [key, '']; return badge(s[0], s[1]); };
  const pct = (bp) => (Number(bp || 0) / 100).toLocaleString('de-DE', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' %';
  const signed = (c) => h('span', { class: Number(c) < 0 ? 'neg' : 'pos', text: (Number(c) < 0 ? '− ' : '+ ') + money(Math.abs(Number(c) || 0)) });
  const hours = (sec) => `${Math.ceil((Number(sec) || 0) / 3600)} Std.`;

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('gov:close', {});
  }
  $('btn-close').addEventListener('click', close);

  async function run(promise, okMsg) {
    const r = await U.act(promise, okMsg);
    if (r.ok && r.data && typeof r.data === 'object' && r.data.office) { S.data = r.data; render(); }
    return r;
  }
  /** Aktion ohne neue Uebersicht; Gegenzeichnung als Hinweis statt Fehler */
  async function act2(promise, okMsg, after) {
    const r = await promise;
    if (r && r.ok) { if (okMsg) U.toast(okMsg, 'success'); } else U.toast(U.reason(r && r.data), r && r.data === 'signoff_requested' ? 'success' : 'error');
    if (after) after();
    if (r && r.ok && r.data && r.data.office) { S.data = r.data; render(); }
    return r || { ok: false };
  }
  async function load(key, promiseFn, fallback) {
    if (S.busy[key]) return;
    S.busy[key] = true;
    const r = await promiseFn();
    S.busy[key] = false;
    S[key] = r.ok ? r.data : Object.assign({ failed: true, list: [], rows: [] }, fallback || {});
    if (!r.ok) U.toast(U.reason(r.data), 'error');
    if (S.view === 'office') render();
  }
  async function closest() {
    const r = await U.post('gov:closest', {});
    if (!r || !r.ok) { U.toast(U.reason(r && r.data), 'error'); return null; }
    return r.data;
  }

  // ---------------------------------------------------------------------------
  // Reiter
  // ---------------------------------------------------------------------------
  function tabs() {
    const f = flags();
    const list = [{ id: 'gazette', label: 'Amtsblatt' }, { id: 'taxes', label: 'Steuern' }, { id: 'caps', label: 'Preisdeckel' },
      { id: 'licenses', label: 'Gewerbe' }, { id: 'debts', label: 'Steuerschulden' }];
    if (S.data.budget) list.push({ id: 'budget', label: 'Haushalt' });
    if (f.issueLicense || f.revokeLicense) list.push({ id: 'registry', label: 'Gewerberegister' });
    return list;
  }
  function setTab(id) { S.tab = id; render(); }

  function render() {
    if (!S.data) return;
    if (S.view === 'gazette') return renderGazetteOnly();
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('gv-title').textContent = U.obj(d.office).label || 'Amtsstube';
    $('gv-sub').replaceChildren(...[
      ...U.arr(d.cities).map((c) => badge(c.label)),
      badge('Bargeld ' + money(d.cash)),
      U.obj(d.debts).total > 0 ? badge('Steuerschuld ' + money(d.debts.total), 'err') : null,
    ].filter(Boolean));
    const t = tabs();
    if (!t.some((x) => x.id === S.tab)) S.tab = t[0].id;
    $('tabs').replaceChildren(...t.map((x, i) => h('button', {
      class: 'rm-tab' + (x.id === S.tab ? ' active' : ''), role: 'tab', type: 'button', text: `${i + 1} ${x.label}`,
      'aria-selected': x.id === S.tab ? 'true' : 'false', onclick: () => setTab(x.id),
    })));
    $('hint').textContent = `1–${t.length} = Reiter · ESC / Rücktaste = Schließen`;
    const views = { gazette: viewGazette, taxes: viewTaxes, caps: viewCaps, licenses: viewLicenses, debts: viewDebts, budget: viewBudget, registry: viewRegistry };
    content.replaceChildren(...[].concat(views[S.tab]()).filter(Boolean));
  }

  // ---------------------------------------------------------------------------
  // Amtsblatt
  // ---------------------------------------------------------------------------
  function gazetteList(list) {
    const rows = U.arr(list).map((g) => h('div', { class: 'gz' },
      h('div', { class: 'head' }, h('span', { class: 'title', text: g.title }), h('span', { class: 'meta', text: `${g.cityLabel || g.city} · ${fmtDate(g.at)}` })),
      h('div', null, badge(GZ[g.kind] || g.kind), ' ', h('span', { class: 'small', text: g.author || '' })),
      h('div', { class: 'body', text: g.body || '' })));
    return rows.length ? rows : h('div', { class: 'rm-empty', text: 'Keine Bekanntmachungen.' });
  }
  function viewGazette() {
    const f = flags();
    const out = [panel(h('h2', { text: 'Amtsblatt' }), gazetteList(S.data.gazette))];
    if (f.mayor) {
      const title = U.inp('', () => {}, { maxlength: '64', placeholder: 'Überschrift' });
      const body = h('textarea', { class: 'rm-input', maxlength: '600', placeholder: 'Text der Bekanntmachung' });
      out.push(side(h('h2', { text: 'Bekanntmachung' }), h('div', { class: 'form' }, U.field('Titel', title), U.field('Text', body),
        h('div', { class: 'actions' }, btn('Veröffentlichen', () => run(U.call('gazettePost', title.value, body.value), 'Veröffentlicht.'))))));
    }
    return out;
  }
  function renderGazetteOnly() {
    frame.className = 'frame rm-leather medium';
    $('gv-title').textContent = 'Amtsblatt';
    $('gv-sub').replaceChildren(h('span', { text: 'Bekanntmachungen aller Städte' }));
    $('tabs').replaceChildren();
    $('hint').textContent = 'ESC / Rücktaste = Schließen';
    content.replaceChildren(panel(gazetteList(S.data.list)));
  }

  // ---------------------------------------------------------------------------
  // Steuern
  // ---------------------------------------------------------------------------
  function viewTaxes() {
    const f = flags();
    const rows = U.arr(S.data.taxes).map((t) => {
      let val = (t.bp / 100).toFixed(2);
      const edit = f.setTax ? h('div', { class: 'rate-edit' },
        U.num(val, (v) => { val = v; }, { step: '0.25', min: String(t.min / 100), max: String(t.max / 100), 'aria-label': 'Neuer Satz' }), h('span', { text: '%' }),
        btn('Ändern', async () => {
          const bp = Math.round(Number(val) * 100);
          if (!Number.isFinite(bp)) return U.toast(U.reason('invalid_rate'), 'error');
          if (!(await U.confirm('Steuersatz ändern', `${t.label} in ${t.cityLabel}: ${pct(t.bp)} → ${pct(bp)}? Die Änderung erscheint im Amtsblatt.`, 'Ändern'))) return;
          act2(U.call('setTax', t.city, t.kind, bp), 'Steuersatz geändert.');
        }, '', t.cooldown > 0 ? { disabled: true, title: 'Wieder möglich in ' + hours(t.cooldown) } : {})) : null;
      return h('tr', null, h('td', { text: t.cityLabel }), h('td', { text: t.label }), h('td', null, h('span', { class: 'rate', text: pct(t.bp) })),
        h('td', { class: 'small', text: `${pct(t.min)} – ${pct(t.max)}, Schritt ≤ ${pct(t.maxStep)}` }), h('td', null, edit));
    });
    return [panel(h('h2', { text: 'Steuersätze' }), table(['Gebiet', 'Steuer', 'Satz', 'Rahmen', ''], rows, 'Keine Steuern in dieser Amtsstube.'),
      h('div', { class: 'note', text: 'Änderungen gelten sofort und werden im Amtsblatt veröffentlicht. Große Schritte und häufige Änderungen sind gesperrt; je nach Amt ist eine Gegenzeichnung nötig.' }))];
  }

  // ---------------------------------------------------------------------------
  // Preisdeckel
  // ---------------------------------------------------------------------------
  function viewCaps() {
    const f = flags();
    const R = U.obj(S.data.capRules);
    const cities = U.arr(S.data.cities).filter((c) => c.key !== 'state');
    const rows = U.arr(S.data.caps).map((c) => h('tr', null,
      h('td', { text: c.label }), h('td', { text: money(c.ref) }),
      ...cities.map((city) => {
        const cur = U.arr(c.cities).find((x) => x.city === city.key) || {};
        let v = cur.price ? (cur.price / 100).toFixed(2) : '';
        return h('td', null, h('div', { class: 'cap-cell' },
          cur.price ? badge(money(cur.price), 'warn') : h('span', { class: 'small', text: 'frei' }),
          f.priceCap ? U.num(v, (x) => { v = x; }, { step: '0.01', min: '0', 'aria-label': `Deckel ${city.label}` }) : null,
          f.priceCap ? btn('Setzen', () => {
            const cents = Math.round(Number(v) * 100);
            if (!cents || cents <= 0) return U.toast(U.reason('invalid_price'), 'error');
            act2(U.call('setCap', city.key, c.item, cents), 'Preisdeckel gesetzt.');
          }, 'ghost', cur.cooldown > 0 ? { disabled: true, title: 'Wieder möglich in ' + hours(cur.cooldown) } : {}) : null,
          f.priceCap && cur.price ? btn('Aufheben', () => act2(U.call('setCap', city.key, c.item, false), 'Preisdeckel aufgehoben.'), 'ghost',
            cur.cooldown > 0 ? { disabled: true } : {}) : null));
      })));
    return [panel(h('h2', { text: 'Preisdeckel für Grundbedarf' }),
      table(['Ware', 'Richtpreis', ...cities.map((c) => c.label)], rows, 'Keine Waren konfiguriert.'),
      h('div', { class: 'small', text: `Ein Deckel darf höchstens ${R.below} % unter und ${R.above} % über dem Richtpreis liegen. Läden verkaufen nie teurer als der Deckel.` }))];
  }

  // ---------------------------------------------------------------------------
  // Gewerbe (eigene Scheine, Antrag)
  // ---------------------------------------------------------------------------
  function viewLicenses() {
    const L = U.obj(S.data.licenses);
    const types = U.arr(L.types);
    const cities = U.arr(S.data.cities).filter((c) => c.key !== 'state');
    let type = types.length ? types[0].key : null;
    let city = cities.length ? cities[0].key : null;
    const name = U.inp('', () => {}, { maxlength: '40', placeholder: 'z. B. Malloys Gemischtwaren' });
    const info = h('div', { class: 'small' });
    const upd = () => {
      const t = types.find((x) => x.key === type) || {};
      info.textContent = `Gebühr ${money(t.fee)} · Gewerbesteuer ${money(t.weekly)} je Woche · ${L.validDays} Tage gültig · ` +
        (t.npc && !L.clerkOnDuty ? 'wird am Schalter sofort erteilt' : 'ein Stadtschreiber entscheidet (Gebühr wird bei Ablehnung erstattet)');
    };
    upd();
    const rows = U.arr(L.mine).map((l) => h('tr', null,
      h('td', { text: l.name }), h('td', { text: l.typeLabel }), h('td', { text: l.cityLabel }), h('td', null, st(LIC, l.status)),
      h('td', { text: l.status === 'active' ? fmtDate(l.validUntil) : '–' }), h('td', { text: money(l.weekly) + '/Woche' }),
      h('td', null,
        l.status === 'pending' ? btn('Zurückziehen', () => run(U.call('licenseCancel', l.id), 'Antrag zurückgezogen, Gebühr erstattet.'), 'ghost') : null,
        l.status === 'active' ? btn('Verlängern', async () => {
          if (await U.confirm('Gewerbeschein verlängern', `Verlängern um ${L.validDays} Tage für ${money(Math.floor(l.fee / 2))}?`, 'Verlängern')) {
            run(U.call('licenseRenew', l.id), 'Verlängert.');
          }
        }, 'ghost') : null)));
    return [
      panel(h('h2', { text: 'Deine Gewerbescheine' }), table(['Name', 'Art', 'Ort', 'Status', 'Gültig bis', 'Steuer', ''], rows, 'Noch kein Gewerbe angemeldet.')),
      side(h('h2', { text: 'Gewerbe anmelden' }),
        types.length && cities.length ? h('div', { class: 'form' },
          U.field('Art', U.sel(types.map((t) => ({ value: t.key, label: `${t.label} (${money(t.fee)})` })), type, (v) => { type = v; upd(); })),
          U.field('Ort', U.sel(cities.map((c) => ({ value: c.key, label: c.label })), city, (v) => { city = v; })),
          U.field('Name des Betriebs', name), info,
          h('div', { class: 'actions' }, btn('Beantragen', async () => {
            const t = types.find((x) => x.key === type) || {};
            if (!(await U.confirm('Gewerbe anmelden', `"${name.value}" als ${t.label} anmelden? Gebühr ${money(t.fee)} (Konto, sonst bar).`, 'Beantragen'))) return;
            const r = await run(U.call('licenseApply', type, city, name.value));
            if (r.ok) U.toast(r.extra === 'granted' ? 'Gewerbeschein erteilt.' : 'Antrag eingereicht.', 'success');
          }))) : h('div', { class: 'rm-empty', text: 'Hier können keine Gewerbe angemeldet werden.' })),
    ];
  }

  // ---------------------------------------------------------------------------
  // Gewerberegister (Stadtschreiber / Buergermeister)
  // ---------------------------------------------------------------------------
  function viewRegistry() {
    if (!S.queue) load('queue', () => U.call('licenseQueue'));
    const Q = S.queue;
    const rows = Q ? U.arr(Q.list).map((l) => h('tr', null,
      h('td', { text: '#' + l.id }), h('td', { text: l.name }), h('td', null, l.holder || '?', ' ', l.online ? badge('da', 'ok') : null),
      h('td', { text: l.typeLabel }), h('td', { text: l.cityLabel }), h('td', null, st(LIC, l.status)),
      h('td', null,
        l.status === 'pending' && Q.canIssue ? [btn('Erteilen', () => decide(l, true)), btn('Ablehnen', () => decide(l, false), 'ghost')] : null,
        l.status === 'active' && Q.canRevoke ? btn('Entziehen', async () => {
          const why = await U.prompt(`"${l.name}" entziehen`, 'Grund (wird im Amtsblatt veröffentlicht)', '', { maxlength: '120' });
          if (why === null) return;
          act2(U.call('licenseRevoke', l.id, why), 'Gewerbeschein entzogen.', () => { S.queue = null; render(); });
        }, 'danger') : null))) : [];
    return [panel(h('div', { class: 'rm-row' }, h('h2', { text: 'Gewerberegister' }), btn('Aktualisieren', () => { S.queue = null; render(); }, 'ghost')),
      Q ? table(['Nr.', 'Betrieb', 'Inhaber', 'Art', 'Ort', 'Status', ''], rows, 'Keine Anträge oder Gewerbe.') : h('div', { class: 'rm-empty', text: 'Lade …' }))];
  }
  async function decide(l, approve) {
    const note = await U.prompt(approve ? `"${l.name}" erteilen` : `"${l.name}" ablehnen`, 'Vermerk', '', { maxlength: '120' });
    if (note === null) return;
    act2(U.call('licenseDecide', l.id, approve, note), approve ? 'Erteilt.' : 'Abgelehnt, Gebühr erstattet.', () => { S.queue = null; render(); });
  }

  // ---------------------------------------------------------------------------
  // Steuerschulden
  // ---------------------------------------------------------------------------
  function debtRows(list, actions) {
    return U.arr(list).map((d) => h('tr', null,
      h('td', { text: '#' + d.id }), h('td', { text: d.kindLabel }), h('td', { text: d.reason || '' }), h('td', { text: d.cityLabel }),
      h('td', { text: money(d.amount) + (d.lateFees ? ' + ' + money(d.lateFees) : '') }), h('td', { text: money(d.rest) }),
      h('td', null, d.overdue ? badge('überfällig', 'err') : st(DEBT, d.status), ' ', h('span', { class: 'small', text: fmtDate(d.dueAt) })),
      h('td', null, actions(d))));
  }
  function viewDebts() {
    const f = flags();
    const Dd = U.obj(S.data.debts);
    const mine = debtRows(Dd.list, (d) => d.status === 'open' ? btn('Bezahlen', async () => {
      if (await U.confirm('Steuerschuld begleichen', `${money(d.rest)} bezahlen? (Girokonto, sonst bar)`, 'Bezahlen')) run(U.call('debtPay', d.id), 'Bezahlt.');
    }) : null);
    const out = [panel(h('h2', { text: 'Deine Steuerschulden' }),
      table(['Nr.', 'Art', 'Grund', 'Kasse', 'Betrag', 'Offen', 'Fällig', ''], mine, 'Keine Steuerschulden.'),
      h('div', { class: 'small', text: `Überfällige Schulden werden vom Girokonto eingezogen. Ohne Deckung: ${(Dd.lateFeeBp || 0) / 100} % Säumniszuschlag je Frist, später Akteneintrag beim Sheriff.` }))];
    if (f.collectTax || f.taxDebt) {
      const L = S.lookup;
      const rows = L ? debtRows(L.list, (d) => [
        L.canCollect ? btn('Eintreiben', () => act2(U.callT(25000, 'debtCollect', L.target, d.id), 'Bezahlt.', () => refreshLookup())) : null,
        L.canManage ? btn('Stunden', async () => {
          const days = await U.prompt('Stundung', `Tage (1–${Dd.maxDefer || 14})`, '7');
          if (days === null) return;
          act2(U.call('debtManage', d.id, 'defer', Math.floor(Number(days) || 0), ''), 'Gestundet.', () => refreshLookup());
        }, 'ghost') : null,
        L.canManage ? btn('Erlassen', async () => {
          const why = await U.prompt('Erlass', 'Begründung (Amtsblatt)', '', { maxlength: '120' });
          if (why === null) return;
          act2(U.call('debtManage', d.id, 'waive', 0, why), 'Erlassen.', () => refreshLookup());
        }, 'danger') : null,
      ]) : [];
      out.push(side(h('h2', { text: 'Eintreibung' }),
        h('div', { class: 'actions' }, btn('Nächste Person prüfen', async () => {
          const id = await closest();
          if (!id) return;
          S.lookupTarget = id;
          refreshLookup();
        })),
        L ? h('h3', { text: L.name || 'Person' }) : null,
        L ? table(['Nr.', 'Art', 'Grund', 'Kasse', 'Betrag', 'Offen', 'Fällig', ''], rows, 'Keine offenen Schulden.') : h('div', { class: 'small', text: 'Stell dich neben die Person und prüfe ihre Schulden. Zahlen muss sie selbst zustimmen.' })));
    }
    return out;
  }
  async function refreshLookup() {
    if (!S.lookupTarget) return;
    const r = await U.call('debtLookup', S.lookupTarget);
    if (!r.ok) { U.toast(U.reason(r.data), 'error'); S.lookup = null; } else S.lookup = r.data;
    if (S.view === 'office') render();
  }

  // ---------------------------------------------------------------------------
  // Haushalt
  // ---------------------------------------------------------------------------
  function viewBudget() {
    const f = flags();
    const Bd = U.obj(S.data.budget);
    const cities = U.arr(Bd.cities);
    const sel = S.ledgerCity || (cities[0] && cities[0].city);
    if (sel && (!S.ledger || S.ledger.city !== sel) && !S.busy.ledger) load('ledger', () => U.call('ledger', sel), { city: sel });
    const Lg = S.ledger && S.ledger.city === sel ? S.ledger : null;
    const left = panel(h('h2', { text: 'Stadtkassen' }),
      table(['Kasse', 'Bestand', ''], cities.map((c) => h('tr', null, h('td', { text: c.label }), h('td', { text: money(c.balance) }),
        h('td', null, btn(c.city === sel ? 'gewählt' : 'Buchungen', () => { S.ledgerCity = c.city; S.ledger = null; render(); }, 'ghost', c.city === sel ? { disabled: true } : {})))), 'Keine Kassen.'),
      Lg ? [h('h3', { text: 'Letzte Buchungen' }), kv([['Einnahmen 7 Tage', money(Lg.income7)], ['Ausgaben 7 Tage', money(Lg.spend7)]]),
        table(['Zeit', 'Grund', 'Betrag', 'Bestand'], U.arr(Lg.rows).map((r) => h('tr', null, h('td', { text: fmtDate(r.at) }), h('td', { text: r.reason }),
          h('td', { class: 'td-right' }, signed(r.delta)), h('td', { class: 'td-right', text: money(r.balance) }))), 'Keine Buchungen.')] : h('div', { class: 'small', text: 'Lade …' }));
    if (!f.treasuryWithdraw && !f.subsidy) return left;
    let what = f.treasuryWithdraw ? 'allocation' : 'subsidy';
    let city = sel;
    let tkind = 'job';
    let job = U.arr(Bd.jobs)[0] ? Bd.jobs[0].key : '';
    let amount = null;
    const acct = U.inp('', () => {}, { maxlength: '14', placeholder: 'MV-12345678' });
    const reason = U.inp('', () => {}, { maxlength: '120', placeholder: 'Zweck' });
    const whatOpts = [f.treasuryWithdraw ? { value: 'allocation', label: 'Zuweisung an Dienststelle' } : null, f.subsidy ? { value: 'subsidy', label: 'Subvention' } : null].filter(Boolean);
    const targetBox = h('div');
    const drawTarget = () => {
      targetBox.replaceChildren(...[
        what === 'subsidy' ? U.field('Empfänger', U.sel([{ value: 'job', label: 'Betrieb / Dienststelle' }, { value: 'account', label: 'Bankkonto' }], tkind, (v) => { tkind = v; drawTarget(); })) : null,
        (what === 'allocation' || tkind === 'job') ? U.field('Dienststelle / Betrieb', U.sel(U.arr(Bd.jobs).map((j) => ({ value: j.key, label: j.label })), job, (v) => { job = v; })) : U.field('Kontonummer', acct),
      ].filter(Boolean));
    };
    drawTarget();
    const right = side(h('h2', { text: 'Auszahlung' }), h('div', { class: 'form' },
      U.field('Art', U.sel(whatOpts, what, (v) => { what = v; if (v === 'allocation') tkind = 'job'; drawTarget(); })),
      U.field('Aus Kasse', U.sel(cities.map((c) => ({ value: c.city, label: `${c.label} (${money(c.balance)})` })), city, (v) => { city = v; })),
      targetBox,
      U.field(`Betrag (ab ${money(Bd.min)})`, U.moneyInp(null, (v) => { amount = v; })),
      U.field('Zweck', reason),
      h('div', { class: 'actions' }, btn('Auszahlen', async () => {
        if (!amount || amount <= 0) return U.toast(U.reason('invalid_amount'), 'error');
        const isJob = what === 'allocation' || tkind === 'job';
        if (!(await U.confirm('Auszahlung', `${money(amount)} aus der Stadtkasse auszahlen? Die Buchung erscheint im Amtsblatt.`, 'Auszahlen'))) return;
        act2(U.call('budgetMove', what, city, isJob ? 'job' : 'account', isJob ? job : acct.value.trim(), amount, reason.value), 'Ausgezahlt.',
          () => { S.ledger = null; });
      }))),
      h('div', { class: 'note', text: 'Höhere Beträge brauchen je nach Amt eine Gegenzeichnung. Ausgaben sind öffentlich.' }));
    return [left, right];
  }

  // ---------------------------------------------------------------------------
  // Oeffnen, Tastatur, Nachrichten
  // ---------------------------------------------------------------------------
  function open(view, data) {
    if (view !== 'office' && view !== 'gazette') return;
    S.view = view;
    S.data = data || {};
    S.lookup = null;
    S.lookupTarget = null;
    S.queue = null;
    S.ledger = null;
    S.ledgerCity = null;
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({
    isOpen: () => S.view !== null,
    close,
    onKey: (e, typing) => {
      if (S.view !== 'office' || typing || !/^[1-9]$/.test(e.key)) return;
      const t = tabs()[Number(e.key) - 1];
      if (t) { e.preventDefault(); setTab(t.id); }
    },
  });

  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
  });
})();
