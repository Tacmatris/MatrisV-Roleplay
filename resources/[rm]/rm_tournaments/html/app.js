/*
  rm_tournaments :: app.js
  Ansicht 'tournament': Aushänge (Anmeldung, Wetten, Live-Stand, Ergebnisse), Ranglisten und Verbandsbüro (ausschreiben,
  starten, absagen, bestätigen, disqualifizieren). Alle Werte kommen vom Server; Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_board: 'Ihr steht nicht am Verbandsbrett.', invalid_tournament: 'Unbekanntes Turnier.', own_tournament: 'Nicht beim eigenen Turnier.',
    has_bets: 'Wer gewettet hat, tritt nicht an.', registration_closed: 'Die Anmeldung ist geschlossen.', already_registered: 'Ihr seid schon angemeldet.',
    tournament_full: 'Alle Startplätze sind vergeben.', not_enough_money: 'Ihr habt nicht genug Bargeld.', not_registered: 'Ihr seid nicht angemeldet.',
    has_bets_on_you: 'Auf Euch wurde schon gewettet – Abmelden geht nicht mehr.', entrant_cannot_bet: 'Teilnehmer wetten nicht.', staff_cannot_bet: 'Verbandsmitglieder wetten nicht.',
    invalid_pick: 'Ungültiger Tipp.', bets_closed: 'Wettschluss.', bet_limit: 'Wettlimit erreicht.', invalid_title: 'Bitte einen Titel angeben.',
    invalid_discipline: 'Ungültige Disziplin.', invalid_course: 'Ungültige Strecke.', invalid_time: 'Ungültiger Beginn.', invalid_fee: 'Ungültiges Startgeld.',
    invalid_entrants: 'Ungültige Teilnehmerzahl.', invalid_split: 'Ungültige Preisaufteilung.', invalid_sponsor: 'Ungültiger Sponsorbetrag.',
    too_many_tournaments: 'Zu viele offene Turniere.', not_enough_funds: 'Die Verbandskasse reicht nicht.', not_open: 'Das Turnier ist nicht mehr offen.',
    not_at_course: 'Ihr müsst an der Strecke bzw. am Stand sein.', too_early: 'Noch zu früh für den Start.', course_busy: 'Auf der Strecke läuft schon ein Turnier.',
    too_few_entrants: 'Zu wenige Teilnehmer.', too_few_present: 'Zu wenige Teilnehmer am Start – abgesagt und erstattet.', not_in_review: 'Es liegt nichts zur Bestätigung vor.',
    invalid_entry: 'Unbekannter Teilnehmer.', not_running: 'Das Turnier läuft nicht.', no_run: 'Kein laufender Durchgang.', not_your_turn: 'Ihr seid nicht dran.',
  });

  const S = { open: false, data: null, busy: false, tab: 'list', bet: {}, form: {}, offset: 0 };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const when = (ts) => new Date(Number(ts) * 1000).toLocaleString('de-DE', { weekday: 'short', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
  const fmtTime = (ms) => `${Math.floor(ms / 60000)}:${((ms % 60000) / 1000).toFixed(2).padStart(5, '0')}`;
  const DISC = { race: 'Rennen', shooting: 'Zielschießen' };
  const STATUS = { open: ['Anmeldung offen', 'ok'], running: ['Läuft', 'ok'], review: ['Wertung wird geprüft', ''], done: ['Entschieden', ''], cancelled: ['Abgesagt', 'err'] };

  function hide() { S.open = false; S.data = null; U.closeModal(null); app.classList.add('rm-hidden'); }
  function close() { if (!S.open) return; hide(); U.post('tn:close', {}); }
  $('btn-close').addEventListener('click', close);

  function setData(d) { S.data = d; if (d && d.now) S.offset = Number(d.now) - Date.now() / 1000; }

  async function run(promise) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && S.open) {
      if (r.data.view) setData(r.data.view);
      if (r.data.result) U.toast(r.data.result.label, 'success');
      render();
    }
    return r;
  }

  function odds(t, pick) {
    const b = t.bets || {};
    const stake = Number((b.picks || {})[pick] || 0);
    if (!stake) return '–';
    return '1 : ' + ((Number(b.total || 0) * (10000 - S.data.limits.betCutBp) / 10000) / stake).toFixed(2);
  }

  function live(t) {
    const l = t.live;
    if (!l) return null;
    const rows = U.arr(l.standings).map((s, i) => h('tr', null, h('td', { text: String(i + 1) }), h('td', { text: s.name }),
      l.kind === 'race'
        ? h('td', { text: s.time ? fmtTime(s.time) : s.state === 'dq' ? 'disqualifiziert' : s.state === 'dnf' ? 'ohne Wertung' : `Kontrollpunkt ${s.cp}/${s.of}` })
        : h('td', { text: s.state === 'dq' ? 'disqualifiziert' : `${s.points} Punkte · ${s.hits} Treffer${s.rejected ? ' · ' + s.rejected + ' abgelehnt' : ''}` })));
    return h('div', null, h('h3', { text: l.kind === 'race' ? (l.started ? 'Live-Stand' : 'Gleich geht es los') : `Am Stand: ${l.current || '–'}` }),
      h('table', { class: 'tbl' }, h('tbody', null, ...rows)));
  }

  function results(t) {
    const list = U.arr(t.entries).filter((e) => e.rank > 0).sort((a, b) => a.rank - b.rank);
    const out = U.arr(t.entries).filter((e) => !(e.rank > 0));
    const MED = ['🥇', '🥈', '🥉'];
    return h('table', { class: 'tbl' }, h('tbody', null,
      ...list.map((e) => h('tr', null, h('td', { class: 'medal', text: MED[e.rank - 1] || String(e.rank) }), h('td', { text: e.name }), h('td', { text: e.detail || '' }),
        h('td', { class: 'td-right', text: e.payout ? U.money(e.payout) : '' }))),
      ...out.map((e) => h('tr', null, h('td', { text: '–' }), h('td', { text: e.name }), h('td', { text: e.detail || 'ohne Wertung' }), h('td')))));
  }

  function notice(t) {
    const d = S.data;
    const st = STATUS[t.status] || [t.status, ''];
    const kids = [
      h('span', { class: 'stamp' + (st[1] ? ' ' + st[1] : ''), text: st[0] }),
      h('div', { class: 'ttl', text: t.title }),
      h('div', { class: 'meta', text: `${DISC[t.discipline]} · ${t.courseLabel} · Beginn ${when(t.startsAt)}` }),
      h('div', { class: 'meta', text: `Startgeld ${U.money(t.fee)} · ${U.arr(t.entries).length}/${t.maxEntrants} Starter (mind. ${t.minEntrants}) · ${t.splitLabel}${t.sponsor ? ' · Sponsor ' + U.money(t.sponsor) : ''} · Topf ${U.money(t.pot)}` }),
    ];
    if (t.status === 'open' || t.status === 'running') {
      kids.push(h('div', { class: 'entrants' }, ...U.arr(t.entries).map((e) => h('span', { class: e.me ? 'me' : '', text: e.name }))));
    }
    if (t.status === 'open') {
      const acts = h('div', { class: 'actions' });
      if (t.mine) acts.append(btn('Abmelden', () => run(U.call('tLeave', t.id)), 'ghost', d.atBoard ? {} : { disabled: true }));
      else if (!d.isMember) acts.append(btn(`Anmelden (${U.money(t.fee)})`, () => run(U.call('tJoin', t.id)), '', d.atBoard ? {} : { disabled: true }));
      kids.push(acts);
      if (t.canBet && U.arr(t.entries).length) {
        const f = S.bet[t.id] || (S.bet[t.id] = { pick: String(t.entries[0].id), amount: d.limits.betMin });
        kids.push(h('div', { class: 'actions' },
          U.sel(U.arr(t.entries).map((e) => ({ value: e.id, label: `${e.name} (${odds(t, 'e' + e.id)})` })), f.pick, (v) => { f.pick = v; }),
          U.moneyInp(f.amount, (v) => { f.amount = v; }, { min: (d.limits.betMin / 100).toFixed(2), max: (d.limits.betMax / 100).toFixed(2) }),
          btn('Auf Sieg wetten', () => run(U.call('tBet', t.id, Number(f.pick), f.amount)), 'ghost', d.atBoard ? {} : { disabled: true })));
      }
      if (U.arr(t.myBets).length) kids.push(h('div', { class: 'small', text: 'Eure Wetten: ' + U.arr(t.myBets).map((w) => `${U.money(w.amount)} auf ${w.label}`).join(', ') }));
    }
    if (t.status === 'running') kids.push(live(t));
    if (t.status === 'done') kids.push(results(t));
    return h('div', { class: 'notice' }, ...kids.filter(Boolean));
  }

  function renderList() {
    const d = S.data;
    const list = U.arr(d.tournaments);
    fill(panel(h('h2', { text: 'Aushänge' }), d.atBoard ? null : h('div', { class: 'note warn', text: 'Anmelden und Wetten nur am Verbandsbrett.' }),
      list.length ? list.map(notice) : h('p', { class: 'small', text: 'Derzeit ist nichts ausgeschrieben.' })),
    side(h('h2', { text: 'Regeln' }), kv([['Bargeld', U.money(d.cash)], ['Verbandsanteil', `${d.limits.cutBp / 100} %`], ['Wettanteil', `${d.limits.betCutBp / 100} %`]]),
      h('p', { class: 'small', text: 'Rennen misst der Verband selbst: Kontrollpunkte in Reihenfolge, Frühstart oder unmögliche Geschwindigkeit bedeuten Disqualifikation. Beim Schießen zählt jeder Treffer nach Abstand zur Mitte; der Kampfrichter bestätigt das Ergebnis.' }),
      h('p', { class: 'small', text: 'Wird ein Turnier abgesagt, gibt es Startgeld und Wetten vollständig zurück.' })));
  }

  function renderLadder() {
    const d = S.data;
    const table = (rows, disc) => h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['#', 'Name', 'Wertung', 'Starts', 'Siege', disc === 'race' ? 'Bestzeit' : 'Bestwert'].map((x) => h('th', { text: x })))),
      h('tbody', null, ...U.arr(rows).map((r) => h('tr', null, h('td', { text: String(r.rank) }), h('td', { text: r.name }), h('td', { text: String(r.rating) }),
        h('td', { text: String(r.events) }), h('td', { text: String(r.wins) }), h('td', { text: r.best == null ? '–' : disc === 'race' ? fmtTime(r.best) : `${r.best} Punkte` })))));
    fill(panel(h('h2', { text: 'Rangliste Rennen' }), table(d.ladders.race, 'race')), panel(h('h2', { text: 'Rangliste Zielschießen' }), table(d.ladders.shooting, 'shooting')));
  }

  function renderReferee() {
    const d = S.data;
    const L = d.limits;
    const F = S.form;
    if (F.discipline === undefined) Object.assign(F, { title: '', discipline: 'race', course: (d.courses.race[0] || {}).id, minutes: 30, fee: 500, maxEntrants: 8, minEntrants: 2, split: 'podium', sponsor: 0 });
    const courses = U.arr(d.courses[F.discipline]);
    if (!courses.find((c) => c.id === F.course)) F.course = (courses[0] || {}).id;
    const mine = U.arr(d.tournaments).filter((t) => t.status === 'open' || t.status === 'running' || t.status === 'review');
    fill(
      panel(h('h2', { text: 'Laufende Turniere' }),
        mine.length ? mine.map((t) => h('div', { class: 'notice' }, h('div', { class: 'ttl', text: t.title }),
          h('div', { class: 'meta', text: `${DISC[t.discipline]} · ${t.courseLabel} · ${(STATUS[t.status] || [t.status])[0]} · Beginn ${when(t.startsAt)}` }),
          t.status === 'running' ? live(t) : null,
          t.status === 'review' ? h('div', null, h('div', { class: 'note', text: 'Ergebnis prüfen und bestätigen (sonst automatisch nach Ablauf der Prüfzeit).' }), results(t)) : null,
          h('div', { class: 'actions' },
            t.status === 'open' ? btn('Starten (an der Strecke)', () => run(U.call('tStart', t.id))) : null,
            t.status === 'open' ? btn('Absagen', async () => { if (await U.confirm('Turnier absagen', 'Startgelder und Wetten werden erstattet.', 'Absagen', true)) run(U.call('tCancel', t.id)); }, 'danger') : null,
            t.status === 'review' ? btn('Ergebnis bestätigen', () => run(U.call('tConfirm', t.id))) : null),
          (t.status === 'running' || t.status === 'review') ? h('div', { class: 'actions' }, ...U.arr(t.entries).map((e) => btn(`${e.name} disqualifizieren`, async () => {
            if (await U.confirm('Disqualifizieren', `${e.name} wird aus der Wertung genommen.`, 'Disqualifizieren', true)) run(U.call('tDisqualify', t.id, e.id));
          }, 'ghost'))) : null)) : h('p', { class: 'small', text: 'Keine.' })),
      side(h('h2', { text: 'Ausschreiben' }), kv([['Verbandskasse', U.money(d.funds)]]),
        h('div', { class: 'form' },
          U.field('Titel', U.inp(F.title, (v) => { F.title = v; }, { maxlength: 48 })),
          U.field('Disziplin', U.sel([{ value: 'race', label: 'Rennen' }, { value: 'shooting', label: 'Zielschießen' }], F.discipline, (v) => { F.discipline = v; render(); })),
          U.field('Strecke / Stand', U.sel(courses.map((c) => ({ value: c.id, label: c.label })), F.course, (v) => { F.course = v; })),
          U.field(`Beginn in Minuten (${L.minutesMin}–${L.minutesMax})`, U.num(F.minutes, (v) => { F.minutes = v; }, { min: L.minutesMin, max: L.minutesMax })),
          U.field('Startgeld', U.moneyInp(F.fee, (v) => { F.fee = v || 0; }, { max: (L.feeMax / 100).toFixed(2) })),
          U.field(`Starter höchstens (${L.entrantsMin}–${L.entrantsMax})`, U.num(F.maxEntrants, (v) => { F.maxEntrants = v; }, { min: L.entrantsMin, max: L.entrantsMax })),
          U.field('Starter mindestens', U.num(F.minEntrants, (v) => { F.minEntrants = v; }, { min: L.entrantsMin, max: L.entrantsMax })),
          U.field('Preisaufteilung', U.sel(U.arr(d.splits).map((s) => ({ value: s.id, label: s.label })), F.split, (v) => { F.split = v; })),
          U.field('Sponsor aus der Verbandskasse', U.moneyInp(F.sponsor, (v) => { F.sponsor = v || 0; }, { max: (L.sponsorMax / 100).toFixed(2) })),
          h('div', { class: 'actions' }, btn('Ausschreiben', async () => {
            const r = await run(U.call('tCreate', { title: F.title, discipline: F.discipline, course: F.course, minutes: F.minutes, fee: F.fee, maxEntrants: F.maxEntrants,
              minEntrants: F.minEntrants, split: F.split, sponsor: F.sponsor }));
            if (r.ok) S.form = {};
          }, '', d.atBoard ? {} : { disabled: true })))));
  }

  function render() {
    if (!S.open || !S.data) return;
    const d = S.data;
    const list = [['list', 'Aushänge'], ['ladder', 'Ranglisten']];
    if (d.isReferee) list.push(['referee', 'Verbandsbüro']);
    if (!list.find(([k]) => k === S.tab)) S.tab = 'list';
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
    $('tn-title').textContent = 'Schützen- & Reiterverband';
    $('tn-sub').replaceChildren(badge(d.atBoard ? 'am Verbandsbrett' : 'Zuschauer', d.atBoard ? 'ok' : null));
    ({ list: renderList, ladder: renderLadder, referee: renderReferee }[S.tab])();
  }

  function open(data) {
    U.closeModal(null);
    S.open = true;
    setData(data || {});
    S.busy = false;
    S.tab = 'list';
    S.bet = {};
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.open, close });
  U.onMessage({ open: (m) => open(m.data), close: () => hide() });
})();
