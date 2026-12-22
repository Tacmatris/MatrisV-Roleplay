/*
  rm_laundering :: app.js
  Ansicht 'launder': Firma (Handelsregister: gruenden, uebertragen, aufloesen), Waschen (Kontor), Pruefung (Handelsregister, Steuerbehoerde).
  Alle Texte per textContent; der Server prueft alles erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, $ } = U;

  U.addReasons({
    not_at_registry: 'Nur am Handelsregister.', not_at_office: 'Nur im Kontor.', invalid_name: 'Name: 3–40 Zeichen (Buchstaben, Ziffern, & . , \' -).',
    invalid_front: 'Unbekannte Tarnung.', has_company: 'Du bist bereits Inhaber einer Firma.', refound_blocked: 'Nach dem Einfrieren deiner Firma vorerst keine neue Eintragung.',
    name_taken: 'Dieser Firmenname ist vergeben.', insufficient_funds: 'Nicht genug Geld.', no_company: 'Du hast keine aktive Firma.', invalid_target: 'Niemand in Reichweite.',
    target_too_far: 'Die Person ist zu weit entfernt.', target_has_company: 'Die Person hat schon eine Firma.', declined: 'Abgelehnt.', self: 'Das geht nicht.',
    pending_batches: 'Erst alle offenen Umsätze abwarten.', invalid_amount: 'Ungültiger Betrag.', company_unavailable: 'Die Firma ist nicht verfügbar.',
    not_your_company: 'Diese Firma gehört nicht zu euch.', not_enough_dirty: 'So viel Schwarzgeld hast du nicht dabei.', company_daily_cap: 'Die Firma kann heute nicht mehr Umsatz machen, ohne aufzufallen.',
    char_daily_cap: 'Für heute hast du genug gewaschen.', amount_exceeds_limit: 'Betrag über deinem Rahmen (Rang).', no_capability: 'Dazu bist du nicht befugt.',
    quota_exhausted: 'Dein Kontingent ist erschöpft.', other_city: 'Diese Firma ist in einer anderen Stadt eingetragen.', audit_cooldown: 'Diese Firma wurde erst kürzlich geprüft.',
    invalid_input: 'Ungültige Eingabe.',
  });

  const S = { view: null, data: null, busy: false, tab: 'company', form: null, wash: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const when = (ts) => ts > 0 ? new Date(ts * 1000).toLocaleString('de-DE', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }) : '–';
  const STATUS = { active: 'aktiv', frozen: 'eingefroren', dissolved: 'aufgelöst' };

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('lnd:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) {
      S.data = r.data.data && typeof r.data.data === 'object' ? r.data.data : r.data;
      render();
    }
    return r;
  }

  function tabs() {
    const d = S.data;
    const list = [['company', 'Meine Firma']];
    if (d.wash && d.wash.allowed) list.push(['wash', 'Waschen']);
    if (d.audit) list.push(['audit', 'Betriebsprüfung']);
    if (!list.find(([k]) => k === S.tab)) S.tab = 'company';
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  // ---------------------------------------------------------------------------
  // Firma
  // ---------------------------------------------------------------------------
  function renderCompany() {
    const d = S.data;
    const c = d.company;
    const atReg = d.place === 'registry';
    if (!c) {
      const f = S.form || (S.form = { name: '', front: (U.arr(d.fronts)[0] || {}).value || '' });
      return fill(panel(h('h2', { text: 'Keine Firma eingetragen' }),
        atReg ? h('div', { class: 'form' },
          U.field(`Firmenname (${d.cfg.nameMin}–${d.cfg.nameMax} Zeichen)`, U.inp(f.name, (v) => { f.name = v; }, { maxlength: d.cfg.nameMax })),
          U.field('Geschäftszweig', U.sel(U.arr(d.fronts), f.front, (v) => { f.front = v; })),
          btn(`Eintragen (${money(d.cfg.fee)})`, async () => {
            if ((f.name || '').trim().length < d.cfg.nameMin) return U.toast(U.reason('invalid_name'), 'error');
            if (await U.confirm('Firma eintragen', `„${f.name.trim()}“ wird für ${money(d.cfg.fee)} im ${d.placeLabel} eingetragen. Du erhältst die Gründungsurkunde.`, 'Eintragen')) {
              const r = await run(U.call('found', { name: f.name.trim(), front: f.front }), 'Firma eingetragen.');
              if (r.ok) S.form = null;
            }
          }))
          : h('div', { class: 'note', text: 'Eintragungen nimmt das Handelsregister entgegen.' })),
      side(h('div', { class: 'note', text: 'Eine eingetragene Firma macht Umsatz – woher er stammt, prüft die Steuerbehörde nur, wenn sie misstrauisch wird.' })));
    }
    const pending = U.arr(c.pending);
    const pendSum = pending.reduce((a, b) => a + (Number(b.payout) || 0), 0);
    const main = panel(h('div', { class: 'case-head' }, h('h2', { text: c.name }), badge(STATUS[c.status] || c.status, c.status === 'active' ? 'ok' : 'err')),
      kv([['Zweig', c.front], ['Stadt', c.city], ['Inhaber', c.owner], ['Eingetragen', when(c.created)], ['Umsatz gesamt', money(c.washed)], ['Aufmerksamkeit', c.heat]]),
      h('h3', { text: `Offene Umsätze (${money(pendSum)})` }),
      pending.length ? h('ul', { class: 'list' }, pending.map((b) => h('li', null, h('span', { text: `fällig ${when(b.matures_at)}` }), h('span', { text: money(b.payout) }))))
        : h('div', { class: 'small', text: 'Keine offenen Umsätze.' }));
    const acts = [];
    if (atReg) {
      acts.push(btn('Inhaber übertragen', async () => {
        const near = await U.post('lnd:closest', {});
        if (!near || !near.ok) return U.toast(U.reason('invalid_target'), 'error');
        if (await U.confirm('Inhaber übertragen', 'Die Person vor dir wird Inhaber; Umsätze gehen dann an sie. Sie muss zustimmen.', 'Übertragen')) {
          run(U.callT(30000, 'transfer', near.data), 'Firma übertragen.');
        }
      }, 'ghost'));
      acts.push(btn('Firma auflösen', async () => {
        if (await U.confirm('Firma auflösen', 'Die Firma wird gelöscht. Offene Umsätze müssen vorher ausgezahlt sein.', 'Auflösen', true)) run(U.call('dissolve'), 'Firma aufgelöst.');
      }, 'danger'));
    }
    fill(main, side(h('h3', { text: 'Verwaltung' }), atReg ? h('div', { class: 'rm-row' }, ...acts) : h('div', { class: 'small', text: 'Übertragen und Auflösen am Handelsregister.' }),
      h('div', { class: 'note', text: 'Umsätze werden nach der Reifezeit dem Inhaber gutgeschrieben (Bank, sonst bar).' })));
  }

  // ---------------------------------------------------------------------------
  // Waschen
  // ---------------------------------------------------------------------------
  function renderWash() {
    const d = S.data;
    const w = d.wash;
    const list = U.arr(w.companies);
    const max = Math.max(0, Math.min(w.have, w.capDollars, Math.floor(w.charLeft / 100)));
    const st = S.wash || (S.wash = { company: (list[0] || {}).id || null, dollars: Math.min(max, Math.max(d.cfg.minDollars, max)) });
    const vGross = h('span');
    const vFee = h('span');
    const vNet = h('span');
    const updateLedger = () => {
      const n = Math.max(0, Math.round(Number(st.dollars) || 0));
      const fee = Math.floor(n * d.cfg.washFee / 100);
      vGross.textContent = `$${n}`;
      vFee.textContent = `−$${fee}`;
      vNet.textContent = `$${n - fee}`;
    };
    updateLedger();
    const ledger = h('div', { class: 'ledger' },
      h('div', { class: 'line' }, h('span', { text: 'Schwarzgeld' }), vGross),
      h('div', { class: 'line' }, h('span', { text: `Gebühr (${d.cfg.washFee} %)` }), vFee),
      h('div', { class: 'line' }, h('span', { text: 'Umsatzsteuer der Stadt' }), h('span', { text: 'wird abgezogen' })),
      h('div', { class: 'line total' }, h('span', { text: 'Gutschrift (vor Steuer)' }), vNet));
    fill(panel(h('h2', { text: d.placeLabel || 'Kontor' }),
      list.length ? h('div', { class: 'form' },
        U.field('Firma', U.sel(list.map((c) => ({ value: c.id, label: `${c.name} (${c.front}, ${c.city})` })), st.company, (v) => { st.company = Number(v); })),
        U.field(`Betrag in Dollar (${d.cfg.minDollars}–${max})`, U.num(st.dollars, (v) => { st.dollars = v; updateLedger(); }, { min: String(d.cfg.minDollars), max: String(max), step: '1' })),
        ledger,
        btn('Bücher frisieren', async () => {
          const n = Math.round(Number(st.dollars) || 0);
          if (!st.company || n < d.cfg.minDollars || n > max) return U.toast(U.reason('invalid_amount'), 'error');
          const r = await run(U.callT(60000, 'wash', st.company, n));
          if (r.ok) U.toast(`Gebucht: ${money(r.data.payout)} nach Steuer, fällig ${when(r.data.matures)}.`, 'success');
          S.wash = null;
        }, '', max >= d.cfg.minDollars ? {} : { disabled: true, title: 'Zu wenig Schwarzgeld oder Tagesgrenze erreicht' }))
        : h('div', { class: 'rm-empty', text: 'Keine Firma, über die ihr waschen könnt.' })),
    side(kv([['Dabei', `$${w.have}`], ['Rahmen je Gang', `$${w.capDollars}`], ['Heute noch', money(w.charLeft)]]),
      h('div', { class: 'note warn', text: 'Jeder Gang macht die Firma auffälliger. Wird sie bei einer Prüfung erwischt, sind offene Umsätze weg und der Inhaber zahlt ein Bußgeld.' }),
      h('div', { class: 'small', text: `Reifezeit ${Math.round(d.cfg.mature[0] / 60)}–${Math.round(d.cfg.mature[1] / 60)} Stunden.` })));
  }

  // ---------------------------------------------------------------------------
  // Betriebspruefung
  // ---------------------------------------------------------------------------
  function renderAudit() {
    const d = S.data;
    const list = U.arr(d.audit.companies);
    const cd = d.audit.cooldownHours * 3600;
    fill(panel(h('h2', { text: `Firmen in ${d.city}` }), list.length ? h('div', { class: 'cards' }, list.map((c) => {
      const blocked = c.auditedAt + cd > d.now;
      return h('div', { class: 'card' }, h('div', { class: 'name', text: c.name }), blocked ? h('span', { class: 'stamp', text: 'geprüft' }) : null,
        h('div', { class: 'meta', text: `${c.front} · Inhaber ${c.owner}` }), h('div', { class: 'meta', text: `eingetragen ${when(c.created)}` }),
        h('div', { class: 'rm-row actions' }, btn('Bücher prüfen', async () => {
          const r = await run(U.callT(60000, 'audit', c.id));
          if (r.ok) U.toast(r.data.found ? `Treffer bei „${r.data.name}“: ${money(r.data.seized)} beschlagnahmt, Bußgeld ${money(r.data.fine)}.` : `„${r.data.name}“: Bücher in Ordnung.`, r.data.found ? 'success' : 'info');
        }, 'ghost', blocked ? { disabled: true, title: 'Erst später wieder' } : {})));
    })) : h('div', { class: 'rm-empty', text: 'Keine aktiven Firmen.' })),
    side(h('div', { class: 'note', text: 'Eine Prüfung dauert und kostet Kontingent. Die Trefferquote steigt mit den Auffälligkeiten der Firma – die Steuerbehörde sieht nur das Ergebnis.' })));
  }

  function render() {
    if (S.view !== 'launder') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('ld-title').textContent = d.placeLabel || 'Firma';
    $('ld-sub').replaceChildren(badge(d.place === 'registry' ? 'Handelsregister' : 'Kontor'));
    tabs();
    if (S.tab === 'wash') renderWash();
    else if (S.tab === 'audit') renderAudit();
    else renderCompany();
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.form = null;
    S.wash = null;
    S.tab = data && data.place === 'office' && data.wash && data.wash.allowed ? 'wash' : (data && data.audit ? 'audit' : 'company');
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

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

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
  });
})();
