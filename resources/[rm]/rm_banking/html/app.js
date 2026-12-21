/*
  rm_banking :: app.js
  Bankschalter: Konten, Ueberweisung, Kontoauszug, Gemeinschaftskonten, Schecks, Kredite, Schliessfach, Personal.
  Alle Daten per textContent; jede Aktion prueft der Server erneut (Betraege, Rechte, Abstand).
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, $ } = U;

  U.addReasons({
    not_at_bank: 'Nur am Schalter einer Bank.', invalid_amount: 'Ungültiger Betrag.', account_not_found: 'Konto nicht gefunden.',
    not_member: 'Du bist nicht Mitglied dieses Kontos.', no_withdraw_right: 'Kein Auszahlungsrecht für dieses Konto.',
    insufficient_cash: 'Nicht genug Bargeld dabei.', insufficient_funds: 'Das Konto ist nicht gedeckt.', account_frozen: 'Das Konto ist gesperrt.',
    daily_limit: 'Tageslimit erreicht.', payout_failed: 'Auszahlung fehlgeschlagen – zurückgebucht.', target_account_not_found: 'Empfängerkonto unbekannt.',
    same_account: 'Gleiches Konto.', invalid_input: 'Ungültige Eingabe.', invalid_label: 'Bezeichnung zu kurz (mind. 3 Zeichen).',
    too_many_accounts: 'Zu viele eigene Gemeinschaftskonten.', too_many_memberships: 'Zu viele Kontomitgliedschaften.', not_shared: 'Kein Gemeinschaftskonto.',
    not_owner: 'Nur der Inhaber darf das.', invalid_target: 'Keine Person gewählt.', self: 'Nicht mit dir selbst.', target_not_loaded: 'Die Person ist nicht bereit.',
    too_far: 'Die Person steht zu weit weg.', already_member: 'Schon Mitglied.', too_many_members: 'Das Konto hat schon zu viele Mitglieder.',
    target_too_many_memberships: 'Die Person hat zu viele Mitgliedschaften.', consent_denied: 'Die Person hat abgelehnt.',
    owner_cannot_leave: 'Der Inhaber kann nicht austreten – Konto auflösen.', balance_not_zero: 'Erst das Guthaben abheben (Saldo muss 0 sein).',
    cannot_carry: 'Du kannst nichts mehr tragen.', too_many_cheques: 'Zu viele offene Schecks.', document_failed: 'Dokument konnte nicht ausgestellt werden.',
    cheque_not_found: 'Scheck nicht gefunden.', cheque_forged: 'Dieser Scheck ist gefälscht!', cheque_invalid: 'Scheck ungültig oder schon eingelöst.',
    cheque_expired: 'Der Scheck ist abgelaufen.', not_payee: 'Der Scheck lautet auf eine andere Person.', unknown_product: 'Unbekanntes Kreditprodukt.',
    amount_out_of_range: 'Betrag außerhalb des Rahmens.', weeks_out_of_range: 'Laufzeit außerhalb des Rahmens.', purpose_required: 'Bitte einen Zweck angeben.',
    playtime_too_low: 'Du bist noch zu neu in der Stadt für einen Kredit.', has_default: 'Du hast einen geplatzten Kredit.', loan_limit: 'Du hast schon einen laufenden Kredit.',
    loan_pending: 'Ein Antrag ist schon in Bearbeitung.', reserve_insufficient: 'Die Bank kann gerade keine Kredite vergeben.',
    loan_not_pending: 'Antrag nicht (mehr) offen.', loan_not_found: 'Kredit nicht gefunden.', self_approval: 'Eigene Anträge darfst du nicht entscheiden.',
    no_capability: 'Dazu bist du nicht befugt.', signoff_requested: 'Gegenzeichnung angefragt – warte auf Freigabe.', invalid_weeks: 'Ungültige Wochenzahl.',
    prepay_limit: 'So weit im Voraus geht nicht.', no_box: 'Du hast hier kein Schließfach.', box_locked: 'Schließfach gesperrt – Miete offen.',
    not_at_boxes: 'Geh näher an die Schließfächer.', box_not_empty: 'Das Schließfach ist nicht leer.', inventory_unavailable: 'Inventar gerade nicht erreichbar.',
    not_at_vault: 'Nur direkt an der Tresortür.', already_frozen: 'Schon gesperrt.', not_frozen: 'Nicht gesperrt.', reason_required: 'Bitte einen Grund angeben.',
    disabled: 'Nicht verfügbar.', no_player_near: 'Niemand in deiner Nähe.', jobs_unavailable: 'Job-System nicht verfügbar.', lock_timeout: 'Bitte erneut versuchen.',
    not_ready: 'Die Bank öffnet gleich.',
  });

  const KIND = {
    cash_in: 'Einzahlung', cash_out: 'Auszahlung', transfer_in: 'Eingang', transfer_out: 'Überweisung', fee: 'Gebühr',
    cheque: 'Scheck (Treuhand)', cheque_in: 'Scheck eingelöst', cheque_cancel: 'Scheck zurück', cheque_expired: 'Scheck verfallen',
    refund: 'Rückbuchung', salary: 'Lohn', interest: 'Sparzinsen', loan_payout: 'Kreditauszahlung', loan_payment: 'Kreditrate',
    loan_reversal: 'Kreditstorno', box_rent: 'Schließfachmiete', deposit_ext: 'Gutschrift', charge_ext: 'Belastung',
  };
  const LOAN_STATUS = {
    pending: ['beantragt', 'warn'], active: ['läuft', 'ok'], repaid: ['getilgt', 'ok'], default: ['geplatzt', 'err'],
    rejected: ['abgelehnt', 'err'], cancelled: ['zurückgezogen', ''],
  };
  const RESERVE = { transfer_fee: 'Überweisungsgebühr', cheque_fee: 'Scheckgebühr', loan_payout: 'Kreditauszahlung', loan_payment: 'Kreditrate',
    loan_reversal: 'Kreditstorno', box_rent: 'Schließfachmiete', interest: 'Sparzinsen', interest_refund: 'Zinsen zurück', refund: 'Rückbuchung',
    loan_collect: 'Rateneinzug' };
  const reserveReason = (r) => { const k = String(r || '').split(/[:@]/)[0]; return RESERVE[k] || k; };
  const BOX_STATE = { active: ['bezahlt', 'ok'], grace: ['Nachfrist', 'warn'], locked: ['gesperrt', 'err'] };
  const CHEQUE_STATUS = { valid: ['gültig', 'ok'], expired: ['abgelaufen', 'warn'], redeemed: ['eingelöst', ''], revoked: ['widerrufen', 'err'],
    forged: ['gefälscht', 'err'], no_seal: ['ohne Siegel', 'err'] };

  const S = { view: null, data: null, tab: 'accounts', acc: null, stmt: null, quote: null, loan: { product: null, amount: null, weeks: null, purpose: '' } };
  const app = $('app');
  const content = $('content');
  const setStatus = (msg) => { $('status-line').textContent = msg || ''; };
  const flags = () => U.obj(S.data && S.data.flags);
  const limits = () => U.obj(S.data && S.data.limits);
  const accounts = () => U.arr(S.data && S.data.accounts);
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const table = (heads, rows, empty) => rows.length === 0
    ? h('div', { class: 'rm-empty', text: empty || 'Keine Einträge.' })
    : h('table', { class: 'rm-table' }, h('thead', null, h('tr', null, heads.map((x) => h('th', { text: x })))), h('tbody', null, rows));
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const statusBadge = (map, key) => { const s = map[key] || [key, '']; return badge(s[0], s[1]); };
  const signed = (c) => h('span', { class: Number(c) < 0 ? 'neg' : 'pos', text: (Number(c) < 0 ? '− ' : '+ ') + money(Math.abs(Number(c) || 0)) });

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('bank:close', {});
  }
  $('btn-close').addEventListener('click', close);

  /** Antwort mit neuer Uebersicht uebernehmen */
  async function run(promise, okMsg) {
    const r = await U.act(promise, okMsg);
    if (r.ok && r.data && typeof r.data === 'object' && r.data.accounts) { S.data = r.data; render(); }
    return r;
  }
  async function closest() {
    const r = await U.post('bank:closest', {});
    if (!r || !r.ok) { U.toast(U.reason(r && r.data), 'error'); return null; }
    return r.data;
  }
  function accountOptions(needWithdraw) {
    return accounts().filter((a) => !needWithdraw || a.canWithdraw).map((a) => ({ value: a.number, label: `${a.label} · ${a.number} · ${money(a.balance)}` }));
  }
  function selected() {
    const list = accounts();
    return list.find((a) => a.number === S.acc) || list[0] || null;
  }

  // ---------------------------------------------------------------------------
  // Reiter
  // ---------------------------------------------------------------------------
  function tabs() {
    const f = flags();
    const list = [
      { id: 'accounts', label: 'Konten' }, { id: 'transfer', label: 'Überweisen' }, { id: 'statement', label: 'Auszug' },
      { id: 'shared', label: 'Gemeinschaft' }, { id: 'cheques', label: 'Schecks' }, { id: 'loans', label: 'Kredite' },
    ];
    if (U.obj(S.data.boxes).enabled) list.push({ id: 'box', label: 'Schließfach' });
    if (f.teller || f.loanApprove || f.manage || f.freeze || f.vault) list.push({ id: 'staff', label: 'Personal' });
    return list;
  }
  function setTab(id) {
    S.tab = id;
    if (id === 'statement') S.stmt = null;
    render();
  }

  function render() {
    if (!S.data) return;
    const d = S.data;
    $('bk-title').textContent = U.obj(d.bank).label || 'Bank';
    $('bk-sub').replaceChildren(...[
      badge('Bargeld ' + money(d.cash)),
      d.tellerPresent ? badge('Kassierer anwesend', 'ok') : badge('Selbstbedienung'),
      U.obj(d.me).name ? h('span', { text: d.me.name }) : null,
    ].filter(Boolean));
    const t = tabs();
    if (!t.some((x) => x.id === S.tab)) S.tab = t[0].id;
    $('tabs').replaceChildren(...t.map((x, i) => h('button', {
      class: 'rm-tab' + (x.id === S.tab ? ' active' : ''), role: 'tab', type: 'button', text: `${i + 1} ${x.label}`,
      'aria-selected': x.id === S.tab ? 'true' : 'false', onclick: () => setTab(x.id),
    })));
    const views = { accounts: viewAccounts, transfer: viewTransfer, statement: viewStatement, shared: viewShared, cheques: viewCheques,
      loans: viewLoans, box: viewBox, staff: viewStaff };
    content.replaceChildren(...[].concat(views[S.tab]()).filter(Boolean));
    setStatus('');
  }

  // ---------------------------------------------------------------------------
  // Konten
  // ---------------------------------------------------------------------------
  function viewAccounts() {
    const list = accounts();
    const a = selected();
    if (a) S.acc = a.number;
    const L = limits();
    const rows = list.map((x) => h('div', {
      class: 'acc' + (a && x.number === a.number ? ' sel' : ''), tabindex: '0', role: 'button',
      onclick: () => { S.acc = x.number; render(); }, onkeydown: (e) => { if (e.key === 'Enter') { S.acc = x.number; render(); } },
    },
    h('div', null, h('span', { class: 'name', text: x.label }), ' ',
      x.kind === 'shared' ? badge(x.role === 'owner' ? 'Gemeinschaft · Inhaber' : 'Gemeinschaft') : badge('Girokonto'),
      x.frozen ? badge('gesperrt', 'err') : null),
    h('div', { class: 'num', text: x.number }),
    h('div', { class: 'bal', text: money(x.balance) })));

    const left = panel(h('h2', { text: 'Deine Konten' }), rows.length ? rows : h('div', { class: 'rm-empty', text: 'Noch kein Konto – es wird gerade eröffnet.' }));
    if (!a) return left;

    let dep = null;
    let wd = null;
    const restToday = Math.max(0, (Number(L.withdrawDaily) || 0) - (Number(L.withdrawUsed) || 0));
    const right = side(
      h('h2', { text: a.label }),
      h('div', { class: 'ledger', text: money(a.balance) }),
      kv([['Kontonummer', a.number], ['Art', a.kind === 'shared' ? 'Gemeinschaftskonto' : 'Girokonto'],
        ['Deine Rolle', a.role === 'owner' ? 'Inhaber' : (a.canWithdraw ? 'Mitglied (Auszahlung)' : 'Mitglied (nur Einzahlen)')]]),
      a.frozen ? h('div', { class: 'note warn', text: 'Gesperrt: ' + (a.frozenReason || 'ohne Angabe') + '. Einzahlungen gehen, Auszahlungen nicht.' }) : null,
      h('h3', { text: 'Einzahlen' }),
      h('div', { class: 'form' },
        U.field(`Betrag (max. ${money(L.maxDeposit)})`, U.moneyInp(null, (v) => { dep = v; }, { 'aria-label': 'Einzahlungsbetrag' })),
        h('div', { class: 'actions' }, btn('Einzahlen', () => {
          if (!dep || dep <= 0) return U.toast(U.reason('invalid_amount'), 'error');
          run(U.call('deposit', a.number, dep), `${money(dep)} eingezahlt.`);
        }))),
      h('h3', { text: 'Abheben' }),
      h('div', { class: 'form' },
        U.field(`Betrag (heute noch ${money(restToday)})`, U.moneyInp(null, (v) => { wd = v; }, { 'aria-label': 'Auszahlungsbetrag' })),
        h('div', { class: 'actions' }, btn('Abheben', () => {
          if (!wd || wd <= 0) return U.toast(U.reason('invalid_amount'), 'error');
          run(U.call('withdraw', a.number, wd), `${money(wd)} ausgezahlt.`);
        }, '', (!a.canWithdraw || a.frozen) ? { disabled: true } : {}))),
      h('div', { class: 'small', text: S.data.tellerPresent ? 'Ein Kassierer ist da: höheres Tageslimit.' : 'Mit Kassierer im Dienst gilt ein höheres Tageslimit.' }),
      a.kind === 'personal' ? h('h3', { text: 'Lohn' }) : null,
      a.kind === 'personal' ? U.chk('Lohn direkt aufs Girokonto', a.salaryToBank, (v) => run(U.call('setSalary', v), v ? 'Lohn geht aufs Konto.' : 'Lohn wird bar ausgezahlt.')) : null,
    );
    return [left, right];
  }

  // ---------------------------------------------------------------------------
  // Ueberweisung
  // ---------------------------------------------------------------------------
  function fee(amount) {
    const L = limits();
    if (!amount || amount <= 0) return 0;
    return Math.min(Number(L.transferFeeMax) || 0, Math.max(Number(L.transferFeeMin) || 0, Math.floor((amount * (Number(L.transferFeeBp) || 0)) / 10000)));
  }
  function viewTransfer() {
    const L = limits();
    const opts = accountOptions(true);
    if (!opts.length) return panel(h('div', { class: 'rm-empty', text: 'Kein Konto mit Auszahlungsrecht.' }));
    let from = (opts.find((o) => o.value === S.acc) || opts[0]).value;
    let amount = null;
    const to = U.inp('', () => {}, { maxlength: '14', placeholder: 'MV-12345678', 'aria-label': 'Empfängerkonto' });
    const memo = U.inp('', () => {}, { maxlength: '64', placeholder: 'Verwendungszweck (optional)' });
    const preview = h('div', { class: 'small', text: '' });
    const upd = () => { preview.textContent = amount ? `Gebühr ${money(fee(amount))} · belastet gesamt ${money(amount + fee(amount))}` : ''; };
    const send = async () => {
      if (!amount || amount <= 0) return U.toast(U.reason('invalid_amount'), 'error');
      const target = to.value.trim();
      if (!target) return U.toast('Bitte Empfängerkonto angeben.', 'error');
      if (amount >= 100000) {
        const ok = await U.confirm('Überweisung bestätigen', `${money(amount)} an ${target} überweisen? Gebühr ${money(fee(amount))}.`, 'Überweisen');
        if (!ok) return;
      }
      run(U.call('transfer', from, target, amount, memo.value), 'Überweisung ausgeführt.');
    };
    return [
      panel(h('h2', { text: 'Überweisung' }),
        h('div', { class: 'form' },
          U.field('Von Konto', U.sel(opts, from, (v) => { from = v; })),
          U.field('An Konto', to),
          U.field(`Betrag (max. ${money(L.transferMax)})`, U.moneyInp(null, (v) => { amount = v; upd(); })),
          U.field('Verwendungszweck', memo), preview,
          h('div', { class: 'actions' }, btn('Überweisen', send)))),
      side(h('h2', { text: 'Bedingungen' }),
        kv([['Gebühr', `${(Number(L.transferFeeBp) || 0) / 100} % (${money(L.transferFeeMin)} – ${money(L.transferFeeMax)})`],
          ['Heute noch', `${L.transfersLeft ?? 0} Überweisungen`], ['Höchstbetrag', money(L.transferMax)]]),
        h('div', { class: 'note', text: 'Überweisungen werden sofort gebucht. Gesperrte Konten können nichts versenden, aber empfangen.' })),
    ];
  }

  // ---------------------------------------------------------------------------
  // Kontoauszug
  // ---------------------------------------------------------------------------
  async function loadStatement(number, more) {
    if (S.stmtLoading) return;
    const before = more && S.stmt && S.stmt.rows.length ? S.stmt.rows[S.stmt.rows.length - 1].id : 0;
    S.stmtLoading = true;
    const r = await U.call('statement', number, before);
    S.stmtLoading = false;
    if (!r.ok) { S.stmt = { number, rows: [], failed: true }; if (S.tab === 'statement') render(); return U.toast(U.reason(r.data), 'error'); }
    const rows = U.arr(r.data.rows);
    S.stmt = more && S.stmt ? Object.assign(r.data, { rows: S.stmt.rows.concat(rows) }) : Object.assign(r.data, { rows });
    if (S.tab === 'statement') render();
  }
  function viewStatement() {
    const opts = accountOptions(false);
    if (!opts.length) return panel(h('div', { class: 'rm-empty', text: 'Kein Konto.' }));
    const number = (S.stmt && S.stmt.number) || (opts.find((o) => o.value === S.acc) || opts[0]).value;
    if (!S.stmt || S.stmt.number !== number) { loadStatement(number, false); }
    const st = S.stmt && S.stmt.number === number ? S.stmt : null;
    const rows = st ? st.rows.map((r) => h('tr', null,
      h('td', { text: fmtDate(r.at) }), h('td', { text: KIND[r.kind] || r.kind }), h('td', { text: r.memo || '' }),
      h('td', { text: r.counter || '' }), h('td', { class: 'td-right' }, signed(r.delta)), h('td', { class: 'td-right', text: money(r.balance) }))) : [];
    return panel(
      h('div', { class: 'rm-row' }, h('h2', { text: 'Kontoauszug' }),
        U.sel(opts, number, (v) => { S.acc = v; S.stmt = null; loadStatement(v, false); })),
      st ? null : h('div', { class: 'rm-empty', text: 'Lade …' }),
      st ? table(['Datum', 'Art', 'Zweck', 'Gegenkonto', 'Betrag', 'Saldo'], rows, 'Noch keine Buchungen.') : null,
      st && st.more ? h('div', { class: 'actions' }, btn('Ältere Buchungen', () => loadStatement(number, true), 'ghost')) : null,
    );
  }

  // ---------------------------------------------------------------------------
  // Gemeinschaftskonten
  // ---------------------------------------------------------------------------
  function sharedCard(a) {
    const isOwner = a.role === 'owner';
    let cw = false;
    const members = U.arr(a.members).map((m) => h('tr', null,
      h('td', { text: m.name || m.cid }), h('td', { text: m.role === 'owner' ? 'Inhaber' : 'Mitglied' }),
      h('td', { text: m.canWithdraw ? 'ja' : 'nein' }), h('td', null, m.online ? badge('anwesend', 'ok') : badge('abwesend')),
      h('td', null, m.role !== 'owner' ? btn('Entfernen', async () => {
        if (await U.confirm('Mitglied entfernen', `${m.name || m.cid} aus "${a.label}" entfernen?`, 'Entfernen', true)) {
          run(U.call('sharedRemove', a.number, m.cid), 'Mitglied entfernt.');
        }
      }, 'ghost') : null)));
    return h('div', null,
      h('h3', { text: `${a.label} · ${a.number} · ${money(a.balance)}` }),
      isOwner ? table(['Name', 'Rolle', 'Auszahlen', '', ''], members, 'Noch keine Mitglieder.') : h('div', { class: 'small', text: a.canWithdraw ? 'Du darfst ein- und auszahlen.' : 'Du darfst einzahlen und den Auszug sehen.' }),
      h('div', { class: 'actions' },
        isOwner ? U.chk('mit Auszahlungsrecht', false, (v) => { cw = v; }) : null,
        isOwner ? btn('Nächste Person hinzufügen', async () => {
          const id = await closest();
          if (id) { setStatus('Die Person wird gefragt …'); run(U.callT(25000, 'sharedAdd', a.number, id, cw), 'Mitglied hinzugefügt.'); }
        }) : null,
        isOwner ? btn('Konto auflösen', async () => {
          if (await U.confirm('Konto auflösen', `"${a.label}" auflösen? Der Saldo muss 0 sein.`, 'Auflösen', true)) {
            run(U.call('sharedClose', a.number), 'Konto aufgelöst.');
          }
        }, 'danger') : btn('Austreten', async () => {
          if (await U.confirm('Austreten', `Aus "${a.label}" austreten?`, 'Austreten', true)) run(U.call('sharedRemove', a.number, S.data.me.cid), 'Ausgetreten.');
        }, 'ghost')));
  }
  function viewShared() {
    const shared = accounts().filter((a) => a.kind === 'shared');
    const owned = shared.filter((a) => a.role === 'owner').length;
    const label = U.inp('', () => {}, { maxlength: '32', placeholder: 'z. B. Ranch Kasse' });
    return [
      panel(h('h2', { text: 'Gemeinschaftskonten' }), shared.length ? shared.map(sharedCard) : h('div', { class: 'rm-empty', text: 'Du bist an keinem Gemeinschaftskonto beteiligt.' })),
      side(h('h2', { text: 'Neues Konto' }),
        h('div', { class: 'form' }, U.field('Bezeichnung', label),
          h('div', { class: 'actions' }, btn('Eröffnen', () => run(U.call('sharedCreate', label.value), 'Gemeinschaftskonto eröffnet.'), '',
            owned >= (Number(limits().maxShared) || 0) ? { disabled: true, title: 'Höchstzahl erreicht' } : {}))),
        h('div', { class: 'note', text: 'Mitglieder werden persönlich am Schalter hinzugefügt und müssen zustimmen. Nur der Inhaber verwaltet Mitglieder.' })),
    ];
  }

  // ---------------------------------------------------------------------------
  // Schecks
  // ---------------------------------------------------------------------------
  function viewCheques() {
    const L = limits();
    const opts = accountOptions(true);
    let from = opts.length ? (opts.find((o) => o.value === S.acc) || opts[0]).value : null;
    let amount = null;
    let toPerson = false;
    const rows = U.arr(S.data.cheques).map((c) => h('tr', null,
      h('td', { text: money(c.amount) }), h('td', { text: c.issuer || '?' }), h('td', { text: c.payee || 'Überbringer' }),
      h('td', { text: c.from || '' }), h('td', { text: fmtDate(c.validUntil) }), h('td', null, statusBadge(CHEQUE_STATUS, c.status)),
      h('td', null, (c.status === 'valid' || (c.status === 'expired' && c.mine))
        ? btn(c.mine ? 'Zurücknehmen' : 'Einlösen', () => run(U.call('chequeRedeem', c.slot), c.mine ? 'Scheck zurückgenommen.' : 'Scheck eingelöst.'), c.mine ? 'ghost' : '')
        : null)));
    return [
      panel(h('h2', { text: 'Schecks in deiner Tasche' }),
        table(['Betrag', 'Aussteller', 'Zahlbar an', 'Konto', 'Gültig bis', 'Status', ''], rows, 'Keine Schecks dabei.'),
        h('div', { class: 'small', text: 'Eingelöste Schecks gehen aufs Girokonto. Eine Kopie lässt sich nicht zweimal einlösen.' })),
      side(h('h2', { text: 'Scheck ausstellen' }),
        opts.length ? h('div', { class: 'form' },
          U.field('Von Konto', U.sel(opts, from, (v) => { from = v; })),
          U.field(`Betrag (${money(L.chequeMin)} – ${money(L.chequeMax)})`, U.moneyInp(null, (v) => { amount = v; })),
          U.field('Zahlbar an', U.sel([{ value: 'bearer', label: 'Überbringer (jeder kann einlösen)' }, { value: 'person', label: 'nächste Person (namentlich)' }],
            'bearer', (v) => { toPerson = v === 'person'; })),
          h('div', { class: 'small', text: `Der Betrag wird sofort vom Konto in Treuhand genommen. Gebühr ${money(L.chequeFee)}.` }),
          h('div', { class: 'actions' }, btn('Ausstellen', async () => {
            if (!amount || amount <= 0) return U.toast(U.reason('invalid_amount'), 'error');
            let payee = false;
            if (toPerson) { payee = await closest(); if (!payee) return; }
            run(U.call('chequeWrite', from, amount, payee), 'Scheck ausgestellt.');
          }))) : h('div', { class: 'rm-empty', text: 'Kein Konto mit Auszahlungsrecht.' })),
    ];
  }

  // ---------------------------------------------------------------------------
  // Kredite
  // ---------------------------------------------------------------------------
  let quoteTimer = null;
  function requestQuote(out) {
    clearTimeout(quoteTimer);
    const st = S.loan;
    if (!st.product || !st.amount || !st.weeks) { out.replaceChildren(); return; }
    quoteTimer = setTimeout(async () => {
      const r = await U.call('loanQuote', st.product, st.amount, st.weeks);
      if (!r.ok) { out.replaceChildren(h('div', { class: 'note warn', text: U.reason(r.data) })); S.quote = null; return; }
      S.quote = r.data;
      out.replaceChildren(kv([['Auszahlung', money(r.data.principal)], ['Zinsen', money(r.data.interest)], ['Gesamt zurück', money(r.data.total)],
        ['Wochenrate', `${money(r.data.installment)} × ${r.data.weeks}`]]));
    }, 250);
  }
  function viewLoans() {
    const Lo = U.obj(S.data.loans);
    const products = U.arr(Lo.products);
    const st = S.loan;
    if (!st.product && products.length) st.product = products[0].key;
    const p = products.find((x) => x.key === st.product) || products[0];
    const score = Number(Lo.score) || 0;
    const quoteOut = h('div');
    setTimeout(() => requestQuote(quoteOut), 0);
    const list = U.arr(Lo.list).map((l) => h('tr', null,
      h('td', { text: '#' + l.id }), h('td', { text: l.label }), h('td', { text: money(l.principal) }),
      h('td', { text: `${money(l.paid)} / ${money(l.total)}` }), h('td', { text: l.status === 'active' || l.status === 'default' ? money(l.due) : '–' }),
      h('td', { text: l.status === 'active' ? fmtDate(l.nextDue) : '–' }),
      h('td', null, statusBadge(LOAN_STATUS, l.status), l.missed > 0 ? badge(`${l.missed} verpasst`, 'err') : null),
      h('td', null,
        l.status === 'pending' ? btn('Zurückziehen', () => run(U.call('loanCancel', l.id), 'Antrag zurückgezogen.'), 'ghost') : null,
        (l.status === 'active' || l.status === 'default') ? btn('Tilgen', async () => {
          const v = await U.prompt('Kredit tilgen', `Betrag in $ (fällig ${money(l.due)}, Rest ${money(l.total - l.paid)})`, ((l.due || 0) / 100).toFixed(2));
          if (v === null) return;
          const cents = Math.round(Number(String(v).replace(',', '.')) * 100);
          if (!cents || cents <= 0) return U.toast(U.reason('invalid_amount'), 'error');
          run(U.call('loanRepay', l.id, cents), 'Zahlung gebucht.');
        }) : null)));
    const productSel = U.sel(products.map((x) => ({ value: x.key, label: `${x.label} (${money(x.min)} – ${money(x.max)})` })), st.product, (v) => {
      st.product = v; st.amount = null; st.weeks = null; render();
    });
    const apply = async () => {
      if (!S.quote) return U.toast('Bitte Betrag und Laufzeit prüfen.', 'error');
      const ok = await U.confirm('Kredit beantragen', `${money(S.quote.principal)} über ${S.quote.weeks} Wochen, Rate ${money(S.quote.installment)}, gesamt ${money(S.quote.total)}. Die Raten werden automatisch vom Girokonto abgebucht.`, 'Beantragen');
      if (!ok) return;
      const r = await run(U.call('loanApply', st.product, st.amount, st.weeks, st.purpose));
      if (r.ok) U.toast(r.extra === 'approved' ? 'Kredit genehmigt und ausgezahlt.' : 'Antrag eingereicht – ein Kreditberater entscheidet.', 'success');
    };
    return [
      panel(h('h2', { text: 'Deine Kredite' }),
        table(['Nr.', 'Art', 'Betrag', 'Gezahlt', 'Fällig', 'Nächste Rate', 'Status', ''], list, 'Keine Kredite.'),
        h('h3', { text: 'Bonität' }),
        h('div', { class: 'rm-row' }, h('span', { class: 'score', text: String(score) }), h('span', { class: 'small', text: '/ 100' })),
        h('div', { class: 'meter' }, h('div', { style: `width:${Math.max(0, Math.min(100, score))}%` })),
        h('div', { class: 'small', text: `Raten alle ${Lo.installmentDays || 7} Tage vom Girokonto. Verspätung: ${(Number(Lo.lateFeeBp) || 0) / 100} % Gebühr; nach ${Lo.defaultAfter || 3} verpassten Raten platzt der Kredit (Akte beim Sheriff).` })),
      side(h('h2', { text: 'Kredit beantragen' }),
        p ? h('div', { class: 'form' },
          U.field('Produkt', productSel),
          h('div', { class: 'small', text: `${(Number(p.rateBp) || 0) / 100} % Zins je Woche · ${p.minWeeks}–${p.maxWeeks} Wochen · ab Bonität ${p.minScore}` +
            (p.npc && !Lo.bankerOnDuty ? ' · Schalter entscheidet sofort' : ' · Kreditberater entscheidet') }),
          U.field('Betrag', U.moneyInp(st.amount, (v) => { st.amount = v; requestQuote(quoteOut); }, { min: String((p.min || 0) / 100), max: String((p.max || 0) / 100) })),
          U.field('Laufzeit (Wochen)', U.num(st.weeks, (v) => { st.weeks = v; requestQuote(quoteOut); }, { min: String(p.minWeeks), max: String(p.maxWeeks), step: '1' })),
          U.field('Zweck', U.inp(st.purpose, (v) => { st.purpose = v; }, { maxlength: '120', placeholder: 'z. B. Saatgut und Werkzeug' })),
          quoteOut,
          h('div', { class: 'actions' }, btn('Beantragen', apply))) : h('div', { class: 'rm-empty', text: 'Keine Kreditprodukte.' })),
    ];
  }

  // ---------------------------------------------------------------------------
  // Schliessfach
  // ---------------------------------------------------------------------------
  function viewBox() {
    const B = U.obj(S.data.boxes);
    const here = B.here && typeof B.here === 'object' && B.here.id ? B.here : null;
    let weeks = 1;
    const weekOpts = Array.from({ length: Number(B.maxWeeks) || 1 }, (_, i) => ({ value: i + 1, label: `${i + 1} Woche${i ? 'n' : ''} · ${money((i + 1) * (Number(B.rent) || 0))}` }));
    const others = U.arr(B.list).filter((x) => !here || x.id !== here.id).map((x) => h('tr', null,
      h('td', { text: x.bankLabel }), h('td', { text: fmtDate(x.paidUntil) }), h('td', null, statusBadge(BOX_STATE, x.state))));
    return [
      panel(h('h2', { text: 'Schließfach in dieser Filiale' }),
        here ? [
          kv([['Status', statusBadge(BOX_STATE, here.state)], ['Bezahlt bis', fmtDate(here.paidUntil)], ['Miete', money(B.rent) + ' je Woche']]),
          here.state === 'grace' ? h('div', { class: 'note warn', text: `Die Miete ist abgelaufen. Nach ${B.graceDays} Tagen Nachfrist wird das Fach gesperrt.` }) : null,
          here.state === 'locked' ? h('div', { class: 'note warn', text: 'Gesperrt, bis die Miete bezahlt ist. Der Inhalt bleibt erhalten.' }) : null,
          h('div', { class: 'actions' },
            btn('Öffnen', () => { hide(); U.post('bank:stash', { kind: 'box' }); }, '', here.state === 'locked' ? { disabled: true } : {}),
            btn('Kündigen', async () => {
              if (await U.confirm('Schließfach kündigen', 'Das Fach muss leer sein. Bereits gezahlte Miete verfällt.', 'Kündigen', true)) run(U.call('boxClose'), 'Schließfach gekündigt.');
            }, 'ghost')),
        ] : h('div', { class: 'rm-empty', text: 'Du hast hier noch kein Schließfach.' }),
        h('h3', { text: here ? 'Miete vorauszahlen' : 'Schließfach mieten' }),
        h('div', { class: 'form' }, U.field('Zeitraum (vom Girokonto)', U.sel(weekOpts, 1, (v) => { weeks = Number(v); })),
          h('div', { class: 'actions' }, btn(here ? 'Bezahlen' : 'Mieten', () => run(U.call('boxRent', weeks), here ? 'Miete bezahlt.' : 'Schließfach gemietet.'))))),
      side(h('h2', { text: 'Weitere Fächer' }), table(['Filiale', 'Bezahlt bis', 'Status'], others, 'Keine weiteren Fächer.'),
        h('div', { class: 'note', text: 'Nur du kannst dein Fach öffnen – am Schalter oder direkt an den Schließfächern.' })),
    ];
  }

  // ---------------------------------------------------------------------------
  // Personal
  // ---------------------------------------------------------------------------
  const staff = { queue: null, lookup: null, reserve: null, busy: {} };
  async function load(key, cb) {
    if (staff.busy[key]) return;
    staff.busy[key] = true;
    const r = await U.call(cb);
    staff.busy[key] = false;
    if (!r.ok) { staff[key] = { failed: true, list: [], rows: [] }; U.toast(U.reason(r.data), 'error'); } else staff[key] = r.data;
    if (S.view && S.tab === 'staff') render();
  }
  const loadQueue = () => load('queue', 'loanQueue');
  const loadReserve = () => load('reserve', 'reserve');
  async function decide(l, approve) {
    const note = await U.prompt(approve ? `Kredit #${l.id} genehmigen` : `Kredit #${l.id} ablehnen`, 'Vermerk', '', { maxlength: '120' });
    if (note === null) return;
    const r = await U.call('loanDecide', l.id, approve, note);
    if (r.ok) U.toast(approve ? 'Genehmigt und ausgezahlt.' : 'Abgelehnt.', 'success');
    else U.toast(U.reason(r.data), r.data === 'signoff_requested' ? 'success' : 'error');
    loadQueue();
  }
  function viewStaff() {
    const f = flags();
    const parts = [];
    if (f.loanApprove || f.manage) {
      if (!staff.queue) loadQueue();
      const rows = staff.queue ? U.arr(staff.queue.list).map((l) => h('tr', null,
        h('td', { text: '#' + l.id }), h('td', null, l.applicant || '?', ' ', l.online ? badge('da', 'ok') : null),
        h('td', { text: l.label }), h('td', { text: money(l.principal) + ' / ' + l.weeks + ' W.' }),
        h('td', { text: `${l.score} (${l.repaid}× getilgt, ${l.defaults}× geplatzt)` }),
        h('td', null, statusBadge(LOAN_STATUS, l.status), l.missed > 0 ? badge(`${l.missed} verpasst`, 'err') : null),
        h('td', { text: l.purpose || '' }),
        h('td', null, l.status === 'pending' && f.loanApprove ? [btn('Genehmigen', () => decide(l, true)), btn('Ablehnen', () => decide(l, false), 'ghost')] : null))) : [];
      parts.push(panel(h('div', { class: 'rm-row' }, h('h2', { text: 'Kreditbuch' }), btn('Aktualisieren', loadQueue, 'ghost')),
        staff.queue ? table(['Nr.', 'Antragsteller', 'Art', 'Betrag', 'Bonität', 'Status', 'Zweck', ''], rows, 'Keine offenen Anträge oder Rückstände.') : h('div', { class: 'rm-empty', text: 'Lade …' }),
        f.manage && staff.queue && staff.queue.reserve !== undefined ? h('div', { class: 'small', text: 'Bankreserve: ' + money(staff.queue.reserve) }) : null));
    }
    const sideKids = [];
    if (f.teller || f.manage || f.freeze) {
      const num = U.inp(staff.lookup ? staff.lookup.number : '', () => {}, { maxlength: '14', placeholder: 'MV-12345678' });
      const doLookup = async () => {
        const r = await U.call('lookup', num.value.trim());
        if (!r.ok) return U.toast(U.reason(r.data), 'error');
        staff.lookup = r.data;
        render();
      };
      const L = staff.lookup;
      sideKids.push(h('h2', { text: 'Kontosuche' }),
        h('div', { class: 'rm-row' }, num, btn('Suchen', doLookup)),
        L ? kv([['Konto', L.number], ['Bezeichnung', L.label], ['Art', L.kind === 'shared' ? 'Gemeinschaft' : 'Giro'], ['Mitglieder', String(L.members)],
          L.balance !== undefined && L.balance !== null ? ['Saldo', money(L.balance)] : null,
          ['Status', L.frozen ? badge('gesperrt: ' + (L.frozenReason || '-'), 'err') : badge('frei', 'ok')]]) : null,
        L && f.freeze ? h('div', { class: 'actions' }, btn(L.frozen ? 'Freigeben' : 'Sperren', async () => {
          const why = await U.prompt(L.frozen ? 'Konto freigeben' : 'Konto sperren', 'Grund (Aktenzeichen, Anordnung …)', '', { maxlength: '120' });
          if (why === null) return;
          const r = await U.call('freeze', L.number, !L.frozen, why);
          if (r.ok) { U.toast(L.frozen ? 'Konto freigegeben.' : 'Konto gesperrt.', 'success'); staff.lookup = null; doLookup(); }
          else U.toast(U.reason(r.data), r.data === 'signoff_requested' ? 'success' : 'error');
        }, L.frozen ? '' : 'danger')) : null);
    }
    if (f.vault) {
      sideKids.push(h('h3', { text: 'Tresor' }), h('div', { class: 'note', text: 'Der Tresor öffnet nur direkt an der Tresortür (Taste G bzw. Ziel-Auge). Je nach Rang ist eine Gegenzeichnung nötig.' }));
    }
    if (f.manage) {
      if (!staff.reserve) loadReserve();
      const R = staff.reserve;
      sideKids.push(h('h3', { text: 'Bankreserve' }),
        R ? kv([['Reserve', money(R.balance)], ['Einlagen', `${money(R.deposits)} (${R.accounts} Konten)`], ['Offene Kredite', `${money(R.loansOpen)} (${R.loans})`]]) : h('div', { class: 'small', text: 'Lade …' }),
        R ? table(['Zeit', 'Grund', 'Betrag'], U.arr(R.rows).slice(0, 12).map((x) => h('tr', null, h('td', { text: fmtDate(x.at) }), h('td', { text: reserveReason(x.reason) }),
          h('td', { class: 'td-right' }, signed(x.delta)))), 'Keine Bewegungen.') : null,
        h('div', { class: 'actions' }, btn('Aktualisieren', loadReserve, 'ghost')));
    }
    if (sideKids.length) parts.push(parts.length ? side(...sideKids) : panel(...sideKids));
    return parts.length ? parts : panel(h('div', { class: 'rm-empty', text: 'Keine Personalfunktionen.' }));
  }

  // ---------------------------------------------------------------------------
  // Oeffnen, Tastatur, Nachrichten
  // ---------------------------------------------------------------------------
  function open(view, data) {
    if (view !== 'bank') return;
    S.view = view;
    S.data = data || {};
    S.stmt = null;
    S.quote = null;
    staff.queue = null;
    staff.reserve = null;
    staff.lookup = null;
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({
    isOpen: () => S.view !== null,
    close,
    onKey: (e, typing) => {
      if (typing || !/^[1-8]$/.test(e.key)) return;
      const t = tabs()[Number(e.key) - 1];
      if (t) { e.preventDefault(); setTab(t.id); }
    },
  });

  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
  });
})();
