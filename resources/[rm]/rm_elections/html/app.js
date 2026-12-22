/*
  rm_elections :: app.js
  Ansichten: 'station' (Wahllokal: Wahl, Kandidatur, Ergebnis, Ausschuss), 'board' (Anschlagtafel), 'overview' (/wahlen).
  Alle Werte kommen vom Server; Texte per textContent. Die Stimmabgabe zeigt nach dem Abgeben nicht an, wofür gestimmt wurde.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    invalid_station: 'Unbekanntes Wahllokal.', not_at_station: 'Ihr seid nicht im Wahllokal.', invalid_board: 'Unbekannte Anschlagtafel.',
    not_at_board: 'Ihr steht nicht an der Anschlagtafel.', no_capability: 'Dazu fehlt Euch das Recht (oder Ihr seid nicht im Dienst).',
    election_running: 'Es läuft bereits eine Wahl.', invalid_input: 'Ungültige Eingabe.', cannot_cancel: 'Absagen geht nur während der Aufstellung.',
    not_nomination: 'Die Aufstellung ist vorbei.', platform_required: 'Bitte ein Wahlprogramm angeben.', jailed: 'Nicht aus der Haft.',
    board_member: 'Mitglieder des Wahlausschusses dürfen nicht kandidieren.', too_new: 'Ihr seid noch nicht lange genug in der Stadt.',
    no_id: 'Ihr braucht gültige Ausweispapiere.', already_candidate: 'Ihr kandidiert bereits.', too_many_candidates: 'Die Liste ist voll.',
    not_enough_money: 'Nicht genug Geld.', db_error: 'Fehler beim Speichern.', invalid_candidate: 'Unbekannter Kandidat.', self_support: 'Nicht für Euch selbst.',
    already_supported: 'Ihr habt in dieser Wahl schon unterschrieben.', cannot_withdraw: 'Ein Rückzug ist jetzt nicht mehr möglich.', not_candidate: 'Ihr kandidiert nicht.',
    not_campaign: 'Gerade ist kein Wahlkampf.', donation_too_small: 'Die Spende ist zu klein.', donor_cap: 'Höchstbetrag je Spender erreicht.',
    fund_cap: 'Die Wahlkampfkasse ist voll.', fund_empty: 'Die Wahlkampfkasse reicht nicht.', already_posted: 'Hier hängt schon Euer Plakat.',
    not_voting: 'Die Wahllokale sind geschlossen.', no_supervisor: 'Kein Wahlhelfer im Wahllokal.', no_license: 'Spielerkennung fehlt.',
    already_voted: 'Ihr habt bereits gewählt.', not_counting: 'Es gibt nichts auszuzählen.', signoff_requested: 'Gegenzeichnung angefragt – ein Wahlhelfer muss bestätigen.',
    nothing_to_appoint: 'Kein offener Amtsantritt.', appoint_failed: 'Der Amtsantritt ist erneut fehlgeschlagen (Job-Regeln prüfen).',
    nothing_to_collect: 'Für Euch liegt keine Urkunde bereit.', inventory_full: 'Ihr könnt die Urkunde nicht tragen.',
  });

  const S = { open: false, view: null, data: null, tab: null, busy: false, offset: 0, form: null, amount: {} };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const dis = (cond) => (cond && !S.busy ? {} : { disabled: true });
  const nowS = () => Math.floor(Date.now() / 1000) + S.offset;
  const left = (ts) => {
    const s = Math.max(0, Number(ts) - nowS());
    if (s <= 0) return 'vorbei';
    const d = Math.floor(s / 86400), hh = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60);
    return d > 0 ? `${d} T ${hh} Std` : (hh > 0 ? `${hh} Std ${m} Min` : `${m} Min`);
  };
  const OUTCOME = { winner: 'Gewählt', lot: 'Gewählt (Losentscheid)', uncontested: 'Ohne Gegenkandidat', tie: 'Gleichstand – Stichwahl', no_quorum: 'Ungültig (zu wenige Stimmen)',
    no_candidates: 'Keine Kandidaten', cancelled: 'Abgesagt', none: 'Kein Ergebnis' };
  const CSTATUS = { nominated: 'Aufgestellt', qualified: 'Zugelassen', withdrawn: 'Zurückgezogen', disqualified: 'Nicht zugelassen' };
  const WHY = { jailed: 'in Haft', too_new: 'zu kurz in der Stadt', no_id: 'keine gültigen Papiere', already_voted: 'bereits gewählt', board_member: 'Wahlausschuss',
    no_capability: 'Recht „Kandidieren“ fehlt', already_candidate: 'kandidiert bereits', too_many_candidates: 'Liste voll' };

  function hide() { S.open = false; S.view = null; S.data = null; U.closeModal(null); app.classList.add('rm-hidden'); }
  function close() { if (!S.open) return; hide(); U.post('el:close', {}); }
  $('btn-close').addEventListener('click', close);

  async function run(promise) {
    if (S.busy) return { ok: false };
    S.busy = true;
    render();
    const r = await promise;
    S.busy = false;
    if (r && r.ok && r.data && S.open) {
      if (r.data.view) { S.data = r.data.view; S.offset = (Number(S.data.now) || 0) - Math.floor(Date.now() / 1000); }
      if (r.data.result && r.data.result.label) U.toast(r.data.result.label, 'success');
    } else if (r && !r.ok) U.toast(U.reason(r.data), r.data === 'signoff_requested' ? 'info' : 'error');
    if (S.open) render();
    return r || { ok: false };
  }

  function timeline(e) {
    const steps = [['nomination', 'Aufstellung', e.nominationEnds], ['campaign', 'Wahlkampf', e.campaignEnds], ['voting', 'Abstimmung', e.votingEnds], ['counting', 'Auszählung', null]];
    const order = steps.map((s) => s[0]);
    const cur = order.indexOf(e.status);
    return h('ol', { class: 'timeline' }, ...steps.filter(([k]) => !(e.kind === 'runoff' && (k === 'nomination' || k === 'campaign'))).map(([k, l, ts], i) =>
      h('li', { class: (order.indexOf(k) < cur ? 'past' : '') + (k === e.status ? ' now' : '') },
        h('span', { class: 'step', text: l }), ts ? h('span', { class: 'small', text: k === e.status ? `noch ${left(ts)}` : U.fmtDate(ts) }) : null)));
  }

  // ---------------------------------------------------------------------------
  // Wahllokal: Wahl
  // ---------------------------------------------------------------------------
  async function voteDialog(c) {
    const ok = await U.confirm('Stimme abgeben', `Eure Stimme für ${c.name}? Sie ist geheim und kann nicht geändert werden.`, 'In die Urne');
    if (ok) run(U.call('eVote', S.data.station, c.id));
  }
  async function donateDialog(c) {
    const lim = S.data.limits;
    let amount = lim.minDonation;
    const ok = await U.modal(`Spende an ${c.name}`, h('div', null,
      U.field('Betrag ($)', U.moneyInp(amount, (v) => { amount = v; })),
      h('p', { class: 'small', text: `Spenden sind öffentlich. Höchstens ${U.money(lim.maxDonation)} je Spender und Wahl; Kasse höchstens ${U.money(lim.maxFund)}. Restmittel gehen nach der Wahl an die Stadtkasse.` })),
    [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Spenden', value: true, cls: 'rm-btn', primary: true }]);
    if (ok && amount) run(U.call('eDonate', S.data.station, c.id, amount));
  }

  function candCard(c, e, d) {
    const me = d.me;
    const actions = [];
    if (e.status === 'nomination' && c.status === 'nominated' && !(e.myCandidacy && e.myCandidacy.id === c.id)) {
      actions.push(btn(e.supported === c.id ? 'Unterschrieben' : 'Unterstützen', () => run(U.call('eSupport', d.station, c.id)), 'ghost', dis(!e.supported && me.canVote)));
    }
    if (e.status === 'campaign' && c.status === 'qualified') actions.push(btn('Spenden', () => donateDialog(c), 'ghost', dis(true)));
    if (e.status === 'voting' && c.status === 'qualified') actions.push(btn('Wählen', () => voteDialog(c), '', dis(!e.voted && me.canVote)));
    return h('div', { class: 'card' + (c.status === 'withdrawn' || c.status === 'disqualified' ? ' off' : '') },
      h('div', { class: 'stamp' + (c.status === 'qualified' ? ' ok' : (c.status === 'nominated' ? '' : ' err')), text: CSTATUS[c.status] || c.status }),
      h('div', { class: 'name', text: c.name }), c.slogan ? h('div', { class: 'slogan', text: `„${c.slogan}“` }) : null,
      c.platform ? h('p', { class: 'platform', text: c.platform }) : null,
      e.status === 'nomination' ? h('div', { class: 'meta', text: `Unterstützer: ${c.supporters} / ${d.limits.supporters}` }) : null,
      e.status !== 'nomination' ? h('div', { class: 'meta', text: `Wahlkampfkasse: ${U.money(c.fund)} (ausgegeben ${U.money(c.fundSpent)}) · Plakate: ${c.posters}` }) : null,
      U.arr(c.donations).length ? h('details', null, h('summary', { text: 'Spenden (öffentlich)' }),
        h('ul', { class: 'list' }, ...U.arr(c.donations).map((x) => h('li', null, h('span', { text: x.name }), h('span', { text: U.money(x.amount) }))))) : null,
      c.votes !== undefined && c.votes !== null ? h('div', { class: 'votes', text: `${c.votes} Stimmen` }) : null,
      actions.length ? h('div', { class: 'actions' }, ...actions) : null);
  }

  function renderVote() {
    const d = S.data;
    const e = d.election;
    if (!e) {
      return fill(panel(h('h2', { text: d.title }), h('p', { text: 'Zurzeit läuft keine Wahl.' }),
        d.holder ? kv([['Amtsinhaber', d.holder.name], ['Amtszeit bis', U.fmtDate(d.holder.termEnds)]]) : h('p', { class: 'small', text: 'Das Amt ist derzeit unbesetzt.' })),
      side(h('h2', { text: 'Hinweis' }), h('p', { class: 'small', text: 'Wahlen werden vom Wahlausschuss oder automatisch vor Ende der Amtszeit ausgeschrieben und im Amtsblatt bekanntgemacht.' })));
    }
    const cands = U.arr(e.candidates);
    const status = [];
    if (e.status === 'voting') status.push(e.voted ? h('div', { class: 'note', text: 'Ihr habt bereits gewählt. Danke!' })
      : (!d.me.canVote ? h('div', { class: 'note warn', text: `Nicht wahlberechtigt: ${WHY[d.me.voteWhy] || d.me.voteWhy}.` }) : h('div', { class: 'note', text: 'Wählt eine Person. Die Wahl ist geheim.' })));
    if (e.status === 'nomination') status.push(h('div', { class: 'note', text: `Jeder Bürger darf genau eine Kandidatur unterstützen${e.supported ? ' – Ihr habt bereits unterschrieben.' : '.'}` }));
    if (e.status === 'counting') status.push(h('div', { class: 'note', text: 'Die Wahllokale sind geschlossen. Der Wahlausschuss zählt aus.' }));
    if (d.me.certificate) status.push(h('div', { class: 'note' }, h('span', { text: 'Für Euch liegt die Ernennungsurkunde bereit. ' }), btn('Abholen', () => run(U.call('eCertificate', d.station)), '', dis(true))));
    fill(panel(h('h2', { text: e.kind === 'runoff' ? 'Stichwahl' : 'Kandidaten' }), ...status,
      cands.length ? h('div', { class: 'cards' }, ...cands.map((c) => candCard(c, e, d))) : h('p', { class: 'small', text: 'Noch keine Kandidaturen.' })),
    side(h('h2', { text: e.statusLabel }), timeline(e),
      kv([['Amt', d.title], ['Amtsinhaber', d.holder ? d.holder.name : 'unbesetzt'], ['Euer Bargeld', U.money(d.me.cash)]]),
      e.donated ? h('p', { class: 'small', text: `Eure Spenden in dieser Wahl: ${U.money(e.donated)}` }) : null));
  }

  // ---------------------------------------------------------------------------
  // Kandidatur
  // ---------------------------------------------------------------------------
  function renderRun() {
    const d = S.data;
    const e = d.election;
    const lim = d.limits;
    const mine = e && e.myCandidacy;
    if (!S.form) S.form = { slogan: '', platform: '' };
    const f = S.form;
    if (mine) {
      const c = U.arr(e.candidates).find((x) => x.id === mine.id) || {};
      return fill(panel(h('h2', { text: 'Eure Kandidatur' }), kv([['Status', CSTATUS[mine.status] || mine.status], ['Unterstützer', `${c.supporters || 0} / ${lim.supporters}`],
        ['Wahlkampfkasse', `${U.money((c.fund || 0) - (c.fundSpent || 0))} verfügbar`], ['Plakate', String(c.posters || 0)]]),
      h('p', { class: 'small', text: `Plakate schlagt Ihr an den Anschlagtafeln an (${U.money(lim.posterCost)} je Plakat aus der Wahlkampfkasse). Die Kaution gibt es ab ${lim.refundPct} % der Stimmen zurück.` }),
      (e.status === 'nomination' || e.status === 'campaign') && (mine.status === 'nominated' || mine.status === 'qualified') ? h('div', { class: 'actions' }, btn('Kandidatur zurückziehen', async () => {
        const txt = e.status === 'nomination' ? 'Die Kaution wird erstattet.' : 'Kaution und Wahlkampfkasse verfallen an die Stadt.';
        if (await U.confirm('Zurückziehen', txt, 'Zurückziehen', true)) run(U.call('eWithdraw', d.station));
      }, 'danger', dis(true))) : null));
    }
    const can = e && e.status === 'nomination' && d.me.canRun;
    fill(panel(h('h2', { text: 'Kandidieren' }),
      !e || e.status !== 'nomination' ? h('div', { class: 'note', text: 'Kandidaturen sind nur während der Aufstellung möglich.' }) : null,
      e && e.status === 'nomination' && !d.me.canRun ? h('div', { class: 'note warn', text: `Kandidatur nicht möglich: ${WHY[d.me.runWhy] || d.me.runWhy}.` }) : null,
      h('div', { class: 'form' },
        U.field(`Wahlspruch (bis ${lim.sloganMax} Zeichen)`, U.inp(f.slogan, (v) => { f.slogan = v; }, { maxlength: lim.sloganMax })),
        U.field(`Wahlprogramm (bis ${lim.platformMax} Zeichen)`, h('textarea', { class: 'rm-input', maxlength: lim.platformMax, value: f.platform, oninput: (ev) => { f.platform = ev.target.value; } }))),
      h('div', { class: 'actions' }, btn(`Kandidatur einreichen (Kaution ${U.money(lim.deposit)})`, async () => {
        if (await U.confirm('Kandidatur', `Kaution ${U.money(lim.deposit)} hinterlegen und ${lim.supporters} Unterstützer sammeln?`, 'Einreichen')) {
          const r = await run(U.call('eNominate', d.station, { slogan: f.slogan, platform: f.platform }));
          if (r.ok) S.form = null;
        }
      }, '', dis(can && (f.platform || '').trim().length > 0)))),
    side(h('h2', { text: 'Bedingungen' }), h('ul', { class: 'list rules' },
      h('li', { text: `Kaution ${U.money(lim.deposit)}, zurück ab ${lim.refundPct} % der Stimmen.` }),
      h('li', { text: `${lim.supporters} Unterstützer bis Ende der Aufstellung.` }),
      h('li', { text: 'Gültige Papiere, nicht in Haft, nicht im Wahlausschuss.' }),
      h('li', { text: `Spenden öffentlich, je Spender höchstens ${U.money(lim.maxDonation)}.` }))));
  }

  // ---------------------------------------------------------------------------
  // Ergebnis, Ausschuss
  // ---------------------------------------------------------------------------
  function resultBlock(e) {
    if (!e) return h('p', { class: 'small', text: 'Noch keine abgeschlossene Wahl.' });
    const list = U.arr(e.candidates).filter((c) => c.status === 'qualified').sort((a, b) => (b.votes || 0) - (a.votes || 0));
    const max = Math.max(1, ...list.map((c) => c.votes || 0));
    return h('div', null, kv([['Wahl', `Nr. ${e.id}${e.kind === 'runoff' ? ' (Stichwahl)' : ''}`], ['Ergebnis', OUTCOME[e.outcome] || e.outcome || e.statusLabel],
      ['Gewählt', e.winner || '–'], ['Stimmen gesamt', String(e.total)], ['Ausgezählt', U.fmtDate(e.countedAt)]]),
    e.note ? h('div', { class: 'note warn', text: e.note }) : null,
    list.length ? h('div', { class: 'bars' }, ...list.map((c) => h('div', { class: 'bar-row' }, h('span', { class: 'who', text: c.name }),
      h('span', { class: 'track' }, h('span', { class: 'fill', style: `width:${Math.round(((c.votes || 0) / max) * 100)}%` })), h('span', { class: 'n', text: String(c.votes || 0) })))) : null);
  }

  function renderResult() { fill(panel(h('h2', { text: 'Letztes Wahlergebnis' }), resultBlock(S.data.last))); }

  function renderBoard() {
    const d = S.data;
    const e = d.election;
    const can = d.can;
    fill(panel(h('h2', { text: 'Wahlausschuss' }),
      !e ? h('div', { class: 'actions' }, btn('Wahl ausschreiben', async () => {
        if (await U.confirm('Wahl ausschreiben', `Neue Wahl für „${d.title}“ ausschreiben? Sie wird im Amtsblatt bekanntgemacht.`, 'Ausschreiben')) run(U.call('eAnnounce', d.station));
      }, '', dis(can.supervise))) : null,
      e && e.status === 'nomination' ? h('div', { class: 'actions' }, btn('Wahl absagen', async () => {
        const why = await U.prompt('Wahl absagen', 'Begründung (wird bekanntgemacht)', '');
        if (why) run(U.call('eCancel', d.station, why));
      }, 'ghost danger', dis(can.count))) : null,
      e && e.status === 'counting' ? h('div', null, h('p', { text: 'Die Urne ist geschlossen. Die Auszählung braucht die Gegenzeichnung eines zweiten Ausschussmitglieds im Dienst.' }),
        h('div', { class: 'actions' }, btn('Auszählen', () => run(U.call('eCount', d.station)), '', dis(can.count)))) : null,
      can.appointRetry ? h('div', { class: 'actions' }, btn('Amtsantritt erneut versuchen', () => run(U.call('eAppoint', d.station)), 'ghost', dis(true))) : null,
      h('p', { class: 'small', text: 'Der Ausschuss sieht nie, wer wen gewählt hat: Wählerverzeichnis und Stimmzettel sind getrennt gespeichert.' })));
  }

  // ---------------------------------------------------------------------------
  // Anschlagtafel, Übersicht
  // ---------------------------------------------------------------------------
  function renderPosters() {
    const d = S.data;
    const posters = U.arr(d.posters);
    fill(panel(h('h2', { text: d.title }), d.statusLabel ? h('p', { class: 'small', text: `${d.statusLabel}${d.votingEnds ? ' · Abstimmung bis ' + U.fmtDate(d.votingEnds) : ''}` }) : null,
      posters.length ? h('div', { class: 'posters' }, ...posters.map((p) => h('div', { class: 'poster' + (p.withdrawn ? ' off' : '') },
        h('div', { class: 'p-head', text: 'Wählt' }), h('div', { class: 'p-name', text: p.name }), p.slogan ? h('div', { class: 'p-slogan', text: p.slogan }) : null,
        p.platform ? h('div', { class: 'p-text', text: p.platform }) : null, p.withdrawn ? h('div', { class: 'p-cross', text: 'zurückgezogen' }) : null)))
        : h('p', { class: 'small', text: 'An dieser Tafel hängt kein Wahlplakat.' })),
    d.mine ? side(h('h2', { text: 'Euer Plakat' }), kv([['Wahlkampfkasse', U.money(d.mine.available)], ['Kosten', U.money(d.posterCost)]]),
      d.mine.placed ? h('p', { class: 'small', text: 'Euer Plakat hängt hier bereits.' }) : h('div', { class: 'actions' },
        btn('Plakat anschlagen', () => run(U.call('ePoster', d.board)), '', dis(d.mine.canPlace && d.mine.available >= d.posterCost)))) : null);
  }

  function renderOverview() {
    const list = U.arr(S.data.offices);
    fill(panel(h('h2', { text: 'Ämter und Wahlen' }), list.length ? h('div', { class: 'cards' }, ...list.map((o) => {
      const e = o.election;
      return h('div', { class: 'card' }, e ? h('div', { class: 'stamp ok', text: e.statusLabel }) : null,
        h('div', { class: 'name', text: o.title }),
        kv([['Amtsinhaber', o.holder ? o.holder.name : 'unbesetzt'], ['Amtszeit bis', o.holder ? U.fmtDate(o.holder.termEnds) : '–'],
          ['Wahllokal', U.arr(o.stations).join(', ')]]),
        e ? h('div', { class: 'meta', text: `Kandidaten: ${U.arr(e.candidates).filter((c) => c.status === 'nominated' || c.status === 'qualified').map((c) => c.name).join(', ') || 'noch keine'}` }) : null,
        e ? timeline(e) : null,
        !e && o.last ? h('div', { class: 'meta', text: `Letzte Wahl: ${OUTCOME[o.last.outcome] || o.last.statusLabel}${o.last.winner ? ' – ' + o.last.winner : ''}` }) : null);
    })) : h('p', { class: 'small', text: 'Keine Ämter eingerichtet.' })));
  }

  // ---------------------------------------------------------------------------
  function render() {
    if (!S.open || !S.data) return;
    const d = S.data;
    let tabs = [];
    if (S.view === 'station') {
      tabs = [['vote', 'Wahl'], ['run', 'Kandidatur'], ['result', 'Ergebnis']];
      if (d.can && (d.can.supervise || d.can.count || d.can.board)) tabs.push(['board', 'Ausschuss']);
    }
    if (tabs.length && !tabs.find(([k]) => k === S.tab)) S.tab = tabs[0][0];
    $('tabs').replaceChildren(...tabs.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
    $('el-title').textContent = S.view === 'overview' ? 'Wahlen' : (S.view === 'board' ? d.label : d.stationLabel);
    const sub = [];
    if (S.view === 'station' && d.election) sub.push(badge(d.election.statusLabel, 'ok'));
    if (S.view === 'station' && d.can && d.can.board) sub.push(badge('Wahlausschuss'));
    $('el-sub').replaceChildren(...sub);
    if (S.view === 'overview') return renderOverview();
    if (S.view === 'board') return renderPosters();
    ({ vote: renderVote, run: renderRun, result: renderResult, board: renderBoard }[S.tab])();
  }

  function open(view, data) {
    U.closeModal(null);
    S.open = true;
    S.view = view;
    S.data = data || {};
    S.tab = null;
    S.busy = false;
    S.form = null;
    S.offset = (Number(S.data.now) || Math.floor(Date.now() / 1000)) - Math.floor(Date.now() / 1000);
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.open, close });
  U.onMessage({ open: (m) => open(m.view, m.data), close: () => hide() });
})();
