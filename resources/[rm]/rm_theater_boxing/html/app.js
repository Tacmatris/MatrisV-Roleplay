/*
  rm_theater_boxing :: app.js
  Ansichten: 'theater' (Spielplan, Karten, Saal, Intendanz) und 'boxing' (Kampfkarte, Wetten, Rangliste, Ringrichter, Promoter).
  Dazu die Kampfanzeige ohne Fokus ('hud'). Alle Werte kommen vom Server; Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    invalid_venue: 'Unbekannte Spielstätte.', no_job: 'Die Spielstätte hat keinen Betreiber.', invalid_show: 'Unbekannte Vorstellung.',
    show_closed: 'Für diese Vorstellung geht das nicht mehr.', not_at_office: 'Dafür müsst Ihr an der Kasse bzw. im Büro stehen.',
    not_at_entrance: 'Ihr steht nicht am Einlass.', sold_out: 'Ausverkauft.', not_enough_money: 'Ihr habt nicht genug Bargeld.',
    document_failed: 'Die Karte konnte nicht ausgestellt werden.', ticket_not_found: 'Karte nicht gefunden.', ticket_forged: 'Diese Karte ist gefälscht.',
    ticket_invalid: 'Die Karte ist nicht gültig.', wrong_venue: 'Die Karte gilt nicht hier.', doors_closed: 'Der Einlass hat noch nicht begonnen.',
    already_entered: 'Ihr seid schon eingelassen.', no_show: 'Gerade läuft keine Vorstellung.', not_performer: 'Die Person steht nicht auf der Bühne.',
    rating_closed: 'Bewerten ist nicht mehr möglich.', own_show: 'Eigene Vorstellungen könnt Ihr nicht bewerten.', cannot_rate: 'Nur eingelassene Gäste bewerten, einmal.',
    invalid_title: 'Bitte einen Titel angeben.', invalid_time: 'Ungültiger Beginn.', invalid_duration: 'Ungültige Dauer.', invalid_price: 'Ungültiger Preis.',
    invalid_capacity: 'Ungültige Platzzahl.', too_many_shows: 'Zu viele geplante Vorstellungen.', not_member: 'Die Person gehört nicht zum Haus.',
    already_listed: 'Steht schon auf der Besetzungsliste.', ensemble_full: 'Die Besetzung ist voll.', not_doors: 'Der Vorhang hebt sich erst ab dem Einlass.',
    stage_busy: 'Auf der Bühne läuft schon eine Vorstellung.', not_running: 'Die Vorstellung läuft nicht.', not_ended: 'Erst nach dem Ende.',
    already_paid: 'Die Gage wurde schon gezahlt.', no_ensemble: 'Keine Besetzung eingetragen.', audience_too_small: 'Zu wenig zahlendes Publikum für eine Gage.',
    not_enough_funds: 'Die Kasse reicht nicht.', same_boxer: 'Zwei verschiedene Boxer wählen.', too_many_bouts: 'Zu viele offene Kämpfe.',
    boxer_busy: 'Ein Boxer ist schon angesetzt.', invalid_bout: 'Unbekannter Kampf.', not_open: 'Der Kampf ist nicht mehr offen.',
    not_at_counter: 'Ihr steht nicht am Wettschalter.', bets_closed: 'Wettschluss.', invalid_pick: 'Ungültiger Tipp.', boxer_cannot_bet: 'Boxer wetten nicht auf eigene Kämpfe.',
    staff_cannot_bet: 'Clubmitglieder dürfen nicht wetten.', bet_limit: 'Wettlimit erreicht.', invalid_bet: 'Ungültige Wette.', not_at_ring: 'Ihr steht nicht am Ring.',
    own_fight: 'Nicht im eigenen Kampf.', ring_busy: 'Im Ring wird schon geboxt.', boxer_missing: 'Ein Boxer ist nicht da.', boxers_not_in_ring: 'Beide Boxer müssen im Ring stehen.',
    not_fighting: 'Der Kampf läuft nicht.', not_your_fight: 'Diesen Kampf leitet ein anderer Ringrichter.', invalid_round: 'Ungültige Runde.',
    round_running: 'Die Runde läuft noch.', invalid_score: '10-Punkte-System: einer bekommt 10, der andere 7 bis 10.', already_scored: 'Runde schon gewertet.',
    invalid_method: 'Ungültige Entscheidung.', invalid_winner: 'Bitte den Sieger wählen.',
  });

  const S = { view: null, data: null, busy: false, tab: '', qty: {}, plan: {}, bet: {}, create: {}, score: {}, timer: null, offset: 0 };
  const app = $('app');
  const content = $('content');
  const hud = $('hud');
  let hudData = null;

  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const serverNow = () => Date.now() / 1000 + S.offset;
  const left = (ts) => Math.max(0, Math.round(Number(ts || 0) - serverNow()));
  const mmss = (s) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  const when = (ts) => new Date(Number(ts) * 1000).toLocaleString('de-DE', { weekday: 'short', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });

  function hide() {
    S.view = null;
    S.data = null;
    clearInterval(S.timer);
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('tb:close', {});
  }
  $('btn-close').addEventListener('click', close);

  async function run(promise) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && S.view) {
      if (r.data.view) setData(r.data.view);
      if (r.data.result) U.toast(r.data.result.label, 'success');
      render();
    }
    return r;
  }

  function setData(d) {
    S.data = d;
    if (d && d.now) S.offset = Number(d.now) - Date.now() / 1000;
  }

  // ---------------------------------------------------------------------------
  // Theater
  // ---------------------------------------------------------------------------
  const PHASE = { planned: ['Vorverkauf', 'ok'], doors: ['Einlass', 'ok'], running: ['Vorstellung läuft', 'ok'], ended: ['Beendet', ''], cancelled: ['Abgesagt', 'err'] };

  function stars(n) { return '★'.repeat(Math.round(n || 0)) + '☆'.repeat(5 - Math.round(n || 0)); }

  function poster(sh, extra) {
    const ph = PHASE[sh.phase] || [sh.phase, ''];
    return h('div', { class: 'poster' },
      h('span', { class: 'stamp' + (ph[1] === 'ok' ? ' ok' : ''), text: ph[0] }),
      h('div', { class: 'kicker', text: S.data.venue.label }),
      h('div', { class: 'ttl', text: sh.title }),
      h('div', { class: 'when', text: `${when(sh.startsAt)} · ${Math.round(sh.duration / 60)} Min. · ${U.money(sh.price)}` }),
      sh.text ? h('div', { class: 'txt', text: sh.text }) : null,
      U.arr(sh.ensemble).length ? h('div', { class: 'cast', text: 'Es spielen: ' + U.arr(sh.ensemble).map((e) => e.name).join(', ') }) : null,
      h('div', { class: 'cast', text: `${sh.sold} von ${sh.capacity} Plätzen verkauft` }),
      extra || null);
  }

  function renderProgram() {
    const d = S.data;
    const list = U.arr(d.shows).filter((s) => s.phase !== 'cancelled' && s.phase !== 'ended');
    fill(
      panel(h('h2', { text: 'Spielplan' }),
        list.length ? list.map((sh) => {
          const q = S.qty[sh.id] || 1;
          const free = sh.capacity - sh.sold;
          return poster(sh, h('div', { class: 'actions' },
            U.num(q, (v) => { S.qty[sh.id] = Math.max(1, Math.min(d.limits.maxTickets, Number(v) || 1)); }, { min: 1, max: d.limits.maxTickets, class: 'rm-input num qty' }),
            btn(free <= 0 ? 'Ausverkauft' : `Karten kaufen (${U.money(sh.price * q)})`, () => run(U.call('thBuy', d.venue.id, sh.id, S.qty[sh.id] || 1)), '',
              d.at.office && free > 0 ? {} : { disabled: true })));
        }) : h('p', { class: 'small', text: 'Derzeit ist nichts angesetzt.' })),
      side(h('h2', { text: d.venue.label }), kv([['Bargeld', U.money(d.cash)], ['Plätze im Saal', String(d.venue.seats)]]),
        d.at.office ? h('div', { class: 'note', text: 'Ihr steht an der Theaterkasse.' }) : h('div', { class: 'note warn', text: 'Karten gibt es an der Theaterkasse.' }),
        d.current ? h('div', { class: 'note', text: `${(PHASE[d.current.phase] || [''])[0]}: ${d.current.title}` }) : null));
  }

  function renderTickets() {
    const d = S.data;
    const t = U.arr(d.tickets);
    fill(
      panel(h('h2', { text: 'Meine Eintrittskarten' }),
        t.length ? t.map((k) => h('div', { class: 'ticket' },
          h('div', null, h('div', { text: k.title }), h('div', { class: 'small', text: `${when(k.startsAt)} · ${k.statusLabel}` })),
          h('span', { class: 'seat', text: `Platz ${k.seat}` }),
          btn('Einlass', () => run(U.call('thEnter', d.venue.id, k.slot)), '', d.at.entrance && k.status === 'valid' ? {} : { disabled: true })))
          : h('p', { class: 'small', text: 'Ihr habt keine Karten dabei.' })),
      side(h('h2', { text: 'Einlass' }), h('p', { class: 'small', text: 'Am Einlass wird die Karte gelocht und einbehalten. Einlass ab 20 Minuten vor Beginn.' }),
        d.at.entrance ? h('div', { class: 'note', text: 'Ihr steht am Einlass.' }) : h('div', { class: 'note warn', text: 'Geht zum Einlass, um eine Karte einzulösen.' })));
  }

  function renderHall() {
    const d = S.data;
    const rateable = U.arr(d.shows).filter((s) => s.canRate || s.myRating);
    const tipBtn = (p) => btn('Trinkgeld', async () => {
      let amount = 100;
      const ok = await U.modal('Trinkgeld für ' + p.name, U.field('Betrag in Dollar', U.moneyInp(amount, (v) => { amount = v || 0; }, { min: '0.01', max: (d.limits.tipMax / 100).toFixed(2) })),
        [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'Geben', value: true, cls: 'rm-btn', primary: true }]);
      if (ok) run(U.call('thTip', d.venue.id, p.id, amount));
    }, 'ghost');
    fill(
      panel(h('h2', { text: 'Im Saal' }),
        d.current && d.current.phase === 'running' ? h('div', { class: 'note', text: `Auf der Bühne: ${d.current.title}` }) : h('p', { class: 'small', text: 'Gerade läuft keine Vorstellung.' }),
        h('h3', { text: 'Darsteller auf der Bühne' }),
        U.arr(d.performers).length ? h('ul', { class: 'list' }, ...U.arr(d.performers).map((p) => h('li', null, h('span', { text: p.name }), tipBtn(p))))
          : h('p', { class: 'small', text: 'Niemand in Reichweite.' })),
      side(h('h2', { text: 'Bewertung' }),
        rateable.length ? rateable.map((sh) => h('div', { class: 'ticket' }, h('span', { text: sh.title }),
          sh.myRating ? h('span', { class: 'stars on', text: stars(sh.myRating) })
            : h('span', { class: 'stars' }, ...[1, 2, 3, 4, 5].map((n) => btn('★'.repeat(n), () => run(U.call('thRate', d.venue.id, sh.id, n)), 'ghost', { title: `${n} Sterne` })))))
          : h('p', { class: 'small', text: 'Nur eingelassene Gäste bewerten, einmal je Vorstellung, bis drei Stunden nach Beginn.' })));
  }

  function renderManage() {
    const d = S.data;
    const L = d.limits;
    const P = S.plan;
    if (P.minutes === undefined) Object.assign(P, { title: '', text: '', minutes: 60, duration: 45, price: 200, capacity: d.venue.seats });
    const shows = U.arr(d.shows).filter((s) => s.phase !== 'cancelled');
    const staffOpts = [{ value: '', label: '– Mitglied im Dienst –' }, ...U.arr(d.staff).map((m) => ({ value: m.id, label: m.name }))];
    fill(
      panel(h('h2', { text: 'Vorstellungen' }),
        shows.length ? shows.map((sh) => {
          let add = '';
          let gage = 0;
          const a = sh.audience || {};
          return poster(sh, h('div', null,
            h('div', { class: 'cast', text: `Publikum ${a.count || 0} (davon Gäste ${a.guests || 0})${a.avg ? ' · Bewertung ' + a.avg + ' ★' : ''} · Einnahmen ${U.money(sh.revenue)}` }),
            h('div', { class: 'people' }, ...U.arr(sh.ensemble).map((e) => btn(`${e.name} ✕`, () => run(U.call('thEnsemble', d.venue.id, sh.id, e.cid, false)), 'ghost', { title: 'Aus der Besetzung nehmen' }))),
            sh.phase !== 'ended' ? h('div', { class: 'actions' }, U.sel(staffOpts, '', (v) => { add = v; }),
              btn('Zur Besetzung', () => { if (add) run(U.call('thEnsemble', d.venue.id, sh.id, Number(add), true)); }, 'ghost')) : null,
            h('div', { class: 'actions' },
              sh.phase === 'doors' ? btn('Vorhang auf', () => run(U.call('thStart', d.venue.id, sh.id))) : null,
              sh.phase === 'running' ? btn('Vorhang zu', () => run(U.call('thFinish', d.venue.id, sh.id))) : null,
              sh.status === 'planned' ? btn('Absagen', async () => {
                if (await U.confirm('Vorstellung absagen', 'Alle verkauften Karten werden aus der Kasse erstattet und gesperrt.', 'Absagen', true)) run(U.call('thCancel', d.venue.id, sh.id));
              }, 'danger') : null),
            sh.phase === 'ended' && !sh.gagePaid && U.arr(sh.ensemble).length ? h('div', { class: 'actions' },
              U.field('Gage je Darsteller', U.moneyInp(gage, (v) => { gage = v || 0; }, { max: (L.gageMax / 100).toFixed(2) })),
              btn('Gage auszahlen', () => run(U.call('thGage', d.venue.id, sh.id, gage)), '', (a.guests || 0) >= L.minAudience ? {} : { disabled: true, title: `Mindestens ${L.minAudience} zahlende Gäste` }))
              : (sh.gagePaid ? h('div', { class: 'small', text: 'Gage gezahlt.' }) : null)));
        }) : h('p', { class: 'small', text: 'Keine Vorstellungen.' })),
      side(h('h2', { text: 'Neue Vorstellung' }), kv([['Kasse', U.money(d.funds)]]),
        h('div', { class: 'form' },
          U.field('Titel', U.inp(P.title, (v) => { P.title = v; }, { maxlength: 64 })),
          U.field('Ankündigung', U.inp(P.text, (v) => { P.text = v; }, { maxlength: 300 })),
          U.field(`Beginn in Minuten (${L.minutesMin}–${L.minutesMax})`, U.num(P.minutes, (v) => { P.minutes = v; }, { min: L.minutesMin, max: L.minutesMax })),
          U.field(`Dauer in Minuten (${L.durationMin}–${L.durationMax})`, U.num(P.duration, (v) => { P.duration = v; }, { min: L.durationMin, max: L.durationMax })),
          U.field('Eintritt in Dollar', U.moneyInp(P.price, (v) => { P.price = v; }, { min: (L.priceMin / 100).toFixed(2), max: (L.priceMax / 100).toFixed(2) })),
          U.field(`Plätze (höchstens ${d.venue.seats})`, U.num(P.capacity, (v) => { P.capacity = v; }, { min: 1, max: d.venue.seats })),
          h('div', { class: 'actions' }, btn('Einplanen', async () => {
            const r = await run(U.call('thPlan', d.venue.id, { title: P.title, text: P.text, minutes: P.minutes, duration: P.duration, price: P.price, capacity: P.capacity }));
            if (r.ok) S.plan = {};
          })))));
  }

  // ---------------------------------------------------------------------------
  // Boxen
  // ---------------------------------------------------------------------------
  const BSTATUS = { open: ['Angesetzt', 'ok'], fighting: ['Im Ring', 'ok'], done: ['Entschieden', ''], cancelled: ['Abgesagt', 'err'] };

  function odds(bt, pick) {
    const p = bt.pot || {};
    const stake = Number(p[pick] || 0);
    if (!stake) return '–';
    const net = Number(p.total || 0) * (10000 - S.data.limits.cutBp) / 10000;
    return '1 : ' + (net / stake).toFixed(2);
  }

  function fightcard(bt) {
    const st = BSTATUS[bt.status] || [bt.status, ''];
    const result = bt.status === 'done' ? (bt.winner === 'draw' ? 'Unentschieden' : `Sieger: ${bt.winner === 'a' ? bt.a : bt.b} (${bt.methodLabel})`) : null;
    return h('div', { class: 'card' },
      h('span', { class: 'stamp' + (st[1] === 'ok' ? ' ok' : st[1] === 'err' ? ' err' : ''), text: st[0] }),
      h('div', { class: 'fightcard' }, h('div', { class: 'boxer', text: bt.a }), h('div', { class: 'vs', text: 'GEGEN' }), h('div', { class: 'boxer', text: bt.b })),
      h('div', { class: 'meta', text: `${bt.rounds} Runden · Börse ${U.money(bt.purseWin)} / ${U.money(bt.purseLose)}${bt.referee ? ' · Ringrichter ' + bt.referee : ''}` }),
      bt.status === 'fighting' ? h('div', { class: 'meta' }, `Runde ${bt.round}/${bt.rounds} · ${bt.phase === 'round' ? 'läuft' : 'Pause'} · `,
        h('span', { class: 'timer', 'data-ends': bt.endsAt, text: mmss(left(bt.endsAt)) })) : null,
      U.arr(bt.scores).length ? h('div', { class: 'scores' }, ...U.arr(bt.scores).map((s) => h('span', { text: `R${s.round}: ${s.a}-${s.b}` }))) : null,
      result ? h('div', { class: 'outcome', text: result }) : null,
      bt.mine ? badge('Euer Kampf', 'warn') : null);
  }

  function renderCard() {
    const d = S.data;
    const list = U.arr(d.bouts);
    fill(panel(h('h2', { text: 'Kampfkarte' }), list.length ? h('div', { class: 'cards' }, ...list.map(fightcard)) : h('p', { class: 'small', text: 'Keine Kämpfe angesetzt.' })),
      side(h('h2', { text: d.venue.label }), kv([['Bargeld', U.money(d.cash)], ['Rundenlänge', `${d.limits.roundSeconds} s`], ['Pause', `${d.limits.breakSeconds} s`]]),
        h('p', { class: 'small', text: 'Nur Fäuste. Wer die Seile verlässt oder eine Waffe zieht, wird disqualifiziert. Wertung im 10-Punkte-System durch den Ringrichter.' })));
  }

  function renderBets() {
    const d = S.data;
    const open = U.arr(d.bouts).filter((b) => b.status === 'open');
    fill(
      panel(h('h2', { text: 'Wetten' }),
        d.at.bets ? null : h('div', { class: 'note warn', text: 'Wetten nimmt nur der Wettschalter an.' }),
        open.length ? open.map((bt) => {
          const f = S.bet[bt.id] || (S.bet[bt.id] = { pick: 'a', amount: d.limits.betMin });
          return h('div', { class: 'card' },
            h('div', { class: 'fightcard' }, h('div', { class: 'boxer', text: bt.a }), h('div', { class: 'vs', text: 'GEGEN' }), h('div', { class: 'boxer', text: bt.b })),
            h('div', { class: 'odds', text: `Topf ${U.money(bt.pot.total)} · ${bt.a} ${odds(bt, 'a')} · ${bt.b} ${odds(bt, 'b')} · Unentschieden ${odds(bt, 'draw')}` }),
            U.arr(bt.myBets).length ? h('div', { class: 'small', text: 'Eure Wetten: ' + U.arr(bt.myBets).map((w) => `${U.money(w.amount)} auf ${w.pick === 'a' ? bt.a : w.pick === 'b' ? bt.b : 'Unentschieden'}`).join(', ') }) : null,
            bt.canBet ? h('div', { class: 'actions' },
              U.sel([{ value: 'a', label: bt.a }, { value: 'b', label: bt.b }, { value: 'draw', label: 'Unentschieden' }], f.pick, (v) => { f.pick = v; }),
              U.moneyInp(f.amount, (v) => { f.amount = v; }, { min: (d.limits.betMin / 100).toFixed(2), max: (d.limits.betMax / 100).toFixed(2) }),
              btn('Wette abgeben', () => run(U.call('bxBet', d.venue.id, bt.id, f.pick, f.amount)), '', d.at.bets ? {} : { disabled: true }))
              : h('div', { class: 'small', text: bt.mine ? 'Auf eigene Kämpfe wird nicht gewettet.' : 'Clubmitglieder wetten nicht.' }));
        }) : h('p', { class: 'small', text: 'Keine offenen Wetten.' })),
      side(h('h2', { text: 'Totalisator' }),
        h('p', { class: 'small', text: `Alle Einsätze kommen in einen Topf. Der Club behält ${d.limits.cutBp / 100} %, der Rest geht anteilig an die richtigen Tipps. Hat niemand richtig getippt, gibt es alles zurück. Wettschluss ist mit dem ersten Gong.` }),
        kv([['Einsatz', `${U.money(d.limits.betMin)} – ${U.money(d.limits.betMax)}`], ['Je Kampf höchstens', U.money(d.limits.betMaxPerCid)], ['Bargeld', U.money(d.cash)]])));
  }

  function renderLadder() {
    const d = S.data;
    const me = d.me || {};
    fill(
      panel(h('h2', { text: 'Rangliste' }),
        h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['#', 'Boxer', 'S', 'N', 'U', 'K.o.', 'Wertung'].map((t) => h('th', { text: t })))),
          h('tbody', null, ...U.arr(d.ladder).map((r) => h('tr', null, h('td', { text: String(r.rank) }), h('td', { text: r.name }), h('td', { text: String(r.wins) }),
            h('td', { text: String(r.losses) }), h('td', { text: String(r.draws) }), h('td', { text: String(r.kos) }), h('td', { class: 'td-right', text: String(r.rating) })))))),
      side(h('h2', { text: 'Eure Bilanz' }), kv([['Siege', String(me.wins || 0)], ['Niederlagen', String(me.losses || 0)], ['Unentschieden', String(me.draws || 0)],
        ['Durch K.o.', String(me.kos || 0)], ['Wertung', String(me.rating || 1000)]])));
  }

  function renderReferee() {
    const d = S.data;
    const open = U.arr(d.bouts).filter((b) => b.status === 'open' && !b.mine);
    const mine = U.arr(d.bouts).filter((b) => b.status === 'fighting' && b.isRef);
    const scoreSel = (val, on) => U.sel([10, 9, 8, 7].map((n) => ({ value: n, label: String(n) })), val, (v) => on(Number(v)));
    fill(
      panel(h('h2', { text: 'Kampf leiten' }),
        d.at.ring ? null : h('div', { class: 'note warn', text: 'Stellt Euch an den Ring.' }),
        mine.length ? mine.map((bt) => {
          const scored = new Set(U.arr(bt.scores).map((s) => s.round));
          const pending = [];
          const upto = bt.phase === 'round' ? bt.round - 1 : bt.round;
          for (let r = 1; r <= upto; r++) if (!scored.has(r)) pending.push(r);
          let winner = 'a';
          return h('div', { class: 'card' }, fightcard(bt),
            pending.map((r) => {
              const f = S.score[`${bt.id}:${r}`] || (S.score[`${bt.id}:${r}`] = { a: 10, b: 9 });
              return h('div', { class: 'actions' }, h('span', { text: `Runde ${r}:` }), h('span', { text: bt.a }), scoreSel(f.a, (v) => { f.a = v; }),
                h('span', { text: bt.b }), scoreSel(f.b, (v) => { f.b = v; }), btn('Werten', () => run(U.call('bxScore', d.venue.id, bt.id, r, f.a, f.b)), 'ghost'));
            }),
            h('div', { class: 'actions' }, U.sel([{ value: 'a', label: `Sieger: ${bt.a}` }, { value: 'b', label: `Sieger: ${bt.b}` }], winner, (v) => { winner = v; }),
              btn('K.o.', () => run(U.call('bxCall', d.venue.id, bt.id, 'ko', winner))), btn('Techn. K.o.', () => run(U.call('bxCall', d.venue.id, bt.id, 'tko', winner)), 'ghost'),
              btn('Disqualifikation (Gegner gewinnt)', () => run(U.call('bxCall', d.venue.id, bt.id, 'dq', winner)), 'ghost'),
              btn('Ohne Wertung', async () => { if (await U.confirm('Ohne Wertung', 'Alle Wetten werden erstattet, die Börsen gehen zurück in die Kasse.', 'Beenden', true)) run(U.call('bxCall', d.venue.id, bt.id, 'nc', false)); }, 'danger')));
        }) : null,
        h('h3', { text: 'Angesetzte Kämpfe' }),
        open.length ? open.map((bt) => h('div', { class: 'card' }, fightcard(bt), h('div', { class: 'actions' },
          btn('Ring frei (Wettschluss)', () => run(U.call('bxStart', d.venue.id, bt.id)), '', d.at.ring ? {} : { disabled: true }))))
          : h('p', { class: 'small', text: 'Keine.' })),
      side(h('h2', { text: 'Regeln' }), h('p', { class: 'small', text: 'Nach jeder Runde wertet Ihr im 10-Punkte-System. Ungewertete Runden zählen 10-10. Nach der letzten Runde entscheiden die Punkte.' })));
  }

  function renderPromoter() {
    const d = S.data;
    const L = d.limits;
    const f = S.create;
    if (f.rounds === undefined) Object.assign(f, { a: '', b: '', rounds: 3, win: 1000, lose: 300 });
    const people = [{ value: '', label: '– wählen –' }, ...U.arr(d.nearby).map((p) => ({ value: p.id, label: p.name }))];
    const open = U.arr(d.bouts).filter((b) => b.status === 'open');
    fill(
      panel(h('h2', { text: 'Kampf ansetzen' }),
        d.at.office ? null : h('div', { class: 'note warn', text: 'Ansetzungen nur im Promoter-Büro.' }),
        h('div', { class: 'form' },
          U.field('Boxer (rote Ecke)', U.sel(people, f.a, (v) => { f.a = v; })),
          U.field('Boxer (blaue Ecke)', U.sel(people, f.b, (v) => { f.b = v; })),
          U.field(`Runden (${L.roundsMin}–${L.roundsMax})`, U.num(f.rounds, (v) => { f.rounds = v; }, { min: L.roundsMin, max: L.roundsMax })),
          U.field('Börse Sieger', U.moneyInp(f.win, (v) => { f.win = v; }, { max: (L.purseMax / 100).toFixed(2) })),
          U.field('Börse Verlierer', U.moneyInp(f.lose, (v) => { f.lose = v; }, { max: (L.purseMax / 100).toFixed(2) })),
          h('div', { class: 'actions' }, btn('Ansetzen (beide stimmen zu)', async () => {
            if (!f.a || !f.b) return U.toast('Bitte zwei Boxer wählen.', 'error');
            U.toast('Warte auf die Zustimmung beider Boxer …');
            const r = await run(U.callT(50000, 'bxCreate', d.venue.id, Number(f.a), Number(f.b), f.rounds, f.win || 0, f.lose || 0));
            if (r.ok) S.create = {};
          }, '', d.at.office ? {} : { disabled: true })))),
      side(h('h2', { text: 'Offene Ansetzungen' }), kv([['Kasse', U.money(d.funds)]]),
        open.length ? h('ul', { class: 'list' }, ...open.map((bt) => h('li', null, h('span', { text: `${bt.a} – ${bt.b}` }),
          btn('Zurücknehmen', async () => { if (await U.confirm('Ansetzung zurücknehmen', 'Wetten werden erstattet, die Börsen gehen zurück in die Kasse.', 'Zurücknehmen', true)) run(U.call('bxCancel', d.venue.id, bt.id)); }, 'danger'))))
          : h('p', { class: 'small', text: 'Keine.' })));
  }

  // ---------------------------------------------------------------------------
  // Rahmen
  // ---------------------------------------------------------------------------
  function tabList() {
    const d = S.data;
    if (S.view === 'theater') {
      const t = [['program', 'Spielplan'], ['tickets', 'Meine Karten'], ['hall', 'Im Saal']];
      if (d.isManager) t.push(['manage', 'Intendanz']);
      return t;
    }
    const t = [['card', 'Kampfkarte'], ['bets', 'Wetten'], ['ladder', 'Rangliste']];
    if (d.isReferee) t.push(['referee', 'Ringrichter']);
    if (d.isPromoter) t.push(['promoter', 'Promoter']);
    return t;
  }

  function render() {
    if (!S.view || !S.data) return;
    const d = S.data;
    const list = tabList();
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
    $('tb-title').textContent = d.venue.label;
    $('tb-sub').replaceChildren(...[badge(S.view === 'theater' ? 'Theater & Varieté' : 'Boxclub', null), d.venue.hasJob ? null : badge('ohne Betreiber', 'err')].filter(Boolean));
    const fn = { program: renderProgram, tickets: renderTickets, hall: renderHall, manage: renderManage, card: renderCard, bets: renderBets, ladder: renderLadder,
      referee: renderReferee, promoter: renderPromoter }[S.tab];
    fn();
  }

  function tick() {
    for (const el of content.querySelectorAll('[data-ends]')) el.textContent = mmss(left(el.getAttribute('data-ends')));
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    setData(data || {});
    S.busy = false;
    S.tab = '';
    S.qty = {};
    S.plan = {};
    S.bet = {};
    S.create = {};
    S.score = {};
    app.classList.remove('rm-hidden');
    clearInterval(S.timer);
    S.timer = setInterval(tick, 1000);
    render();
    setTimeout(() => content.focus(), 0);
  }

  function state(data) {
    if (!S.view || !data) return;
    setData(data);
    if (!U.modalOpen()) render();
  }

  // Kampfanzeige
  let hudTimer = null;
  function renderHud() {
    if (!hudData) { hud.classList.add('rm-hidden'); return; }
    const d = hudData;
    const secs = left(d.endsAt);
    hud.replaceChildren(h('div', { class: 'h-names', text: `${d.a} – ${d.b}` }),
      h('div', { class: 'h-round', text: `${d.venue} · Runde ${d.round}/${d.rounds} · ${d.phase === 'round' ? 'Kampf' : 'Pause'}` }),
      h('div', { class: 'h-time', text: mmss(secs) }));
    hud.classList.remove('rm-hidden');
  }
  function setHud(d) {
    hudData = d && typeof d === 'object' ? d : null;
    if (hudData && hudData.now) S.offset = Number(hudData.now) - Date.now() / 1000;
    clearInterval(hudTimer);
    if (hudData) hudTimer = setInterval(renderHud, 1000);
    renderHud();
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    state: (m) => state(m.data),
    hud: (m) => setHud(m.data),
  });
})();
