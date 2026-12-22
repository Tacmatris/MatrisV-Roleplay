/*
  rm_fair_circus :: app.js
  Ansicht 'fair': Tor (Tagespass), Schießbude, Hau den Lukas, Wahrsagerin, Preisbude, Tombola, Manege, Direktion.
  Die Spiele zeigen, was der Server-Seed vorgibt (fairlogic.js); abgegeben werden nur Zeitstempel und Klickpunkte.
  Der Server rechnet nach – die Anzeige hier ist nur eine Vorschau. Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const FL = window.FairLogic;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_gate: 'Tagespässe gibt es an der Kasse am Tor.', already_have_pass: 'Ihr habt für heute schon einen Pass.', not_enough_money: 'Ihr habt nicht genug Bargeld.',
    no_pass: 'Ohne Tagespass geht es hier nicht weiter.', not_at_booth: 'Ihr steht nicht an der Bude.', invalid_game: 'Unbekanntes Spiel.',
    game_running: 'Euer Spiel läuft noch.', no_game: 'Kein laufendes Spiel.', already_moved: 'Der Jahrmarkt ist weitergezogen.',
    invalid_shots: 'Ungültige Schüsse.', too_many_shots: 'Mehr Schüsse als Kugeln.', shot_out_of_time: 'Schuss außerhalb der Spielzeit.',
    shots_too_fast: 'So schnell lädt niemand nach.', too_late: 'Zu spät abgegeben.', too_early: 'Abgabe passt nicht zur Spielzeit.',
    not_enough_points: 'Nicht genug Punkte.', not_at_tombola: 'Lose gibt es an der Tombola-Bude.', lot_limit: 'Mehr Lose gibt es für Euch nicht.',
    sold_out: 'Alle Lose sind verkauft.', document_failed: 'Das Los konnte nicht ausgestellt werden.', not_at_ring: 'Ihr steht nicht an der Manege.',
    ring_busy: 'In der Manege tritt schon jemand auf.', invalid_duration: 'Ungültige Dauer.', not_your_show: 'Das ist nicht Euer Auftritt.',
    no_show: 'Gerade tritt niemand auf.', invalid_site: 'Ungültiger Ort.', too_early_move: 'Noch zu früh zum Weiterziehen.', no_job: 'Der Jahrmarkt hat keinen Betreiber.',
  });

  const S = { open: false, data: null, busy: false, tab: 'gate', qty: 1, minutes: 10, tip: 100, site: '', fortune: null, game: null, last: null, raf: 0, offset: 0 };
  const app = $('app');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));
  const fill = (...kids) => content.replaceChildren(...[].concat(...kids).filter(Boolean));
  const serverNow = () => Date.now() / 1000 + S.offset;
  const when = (ts) => new Date(Number(ts) * 1000).toLocaleString('de-DE', { weekday: 'short', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
  const untilText = (ts) => { const m = Math.max(0, Math.round((Number(ts) - serverNow()) / 60)); return m >= 60 ? `${Math.floor(m / 60)} Std. ${m % 60} Min.` : `${m} Min.`; };

  function stopGame() {
    if (S.raf) cancelAnimationFrame(S.raf);
    S.raf = 0;
    S.game = null;
  }
  function hide() {
    stopGame();
    S.open = false;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.open) return;
    hide();
    U.post('fc:close', {});
  }
  $('btn-close').addEventListener('click', close);

  function setData(d) {
    S.data = d;
    if (d && d.now) S.offset = Number(d.now) - Date.now() / 1000;
  }

  async function run(promise) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && S.open) {
      if (r.data.view) setData(r.data.view);
      if (r.data.result) {
        U.toast(r.data.result.label, 'success');
        if (r.data.result.fortune) S.fortune = r.data.result.fortune;
        if (r.data.result.game) S.last = r.data.result;
      }
      render();
    }
    return r;
  }

  const passNote = () => S.data.pass ? null : h('div', { class: 'note warn', text: 'Ohne Tagespass keine Spiele, keine Lose und keine Wahrsagerin. Den Pass gibt es am Tor.' });
  const boothNote = (name, label) => S.data.at[name] ? null : h('div', { class: 'note warn', text: `Stellt Euch an ${label}.` });

  // ---------------------------------------------------------------------------
  // Tor
  // ---------------------------------------------------------------------------
  function renderGate() {
    const d = S.data;
    fill(
      panel(h('h2', { text: 'Willkommen auf dem Jahrmarkt!' }),
        h('p', { text: `Schießbude, Hau den Lukas, die Wahrsagerin Madame Orlova, Preisbude, Tombola und Vorstellungen in der Manege. Zu Gast: ${d.stay.label}.` }),
        d.pass ? h('div', { class: 'result', text: d.isMember ? 'Als Mitglied des Jahrmarkts habt Ihr freien Eintritt.' : 'Euer Tagespass gilt bis Mitternacht.' })
          : h('div', { class: 'actions' }, btn(`Tagespass kaufen (${U.money(d.fees.pass)})`, () => run(U.call('fPass')), '', d.at.gate ? {} : { disabled: true })),
        boothNote('gate', 'die Kasse am Tor')),
      side(h('h2', { text: 'Aufenthalt' }), kv([['Ort', d.stay.label], ['Seit', when(d.stay.startedAt)], ['Zieht weiter', `in ${untilText(d.stay.endsAt)}`],
        ['Bargeld', U.money(d.cash)], ['Punkte', String(d.points.points)]])));
  }

  // ---------------------------------------------------------------------------
  // Schießbude
  // ---------------------------------------------------------------------------
  function drawGallery(cv, g) {
    const ctx = cv.getContext('2d');
    const p = g.params;
    ctx.clearRect(0, 0, p.Width, p.Height);
    ctx.strokeStyle = 'rgba(226,192,122,.35)';
    ctx.lineWidth = 3;
    for (const y of p.Lanes) { ctx.beginPath(); ctx.moveTo(0, y + p.Radius + 6); ctx.lineTo(p.Width, y + p.Radius + 6); ctx.stroke(); }
    const t = g.running ? performance.now() - g.t0 : g.endT;
    g.targets.forEach((tg, i) => {
      const pos = FL.targetPos(tg, t, p);
      if (!pos) return;
      const r = p.Radius;
      ctx.save();
      ctx.translate(pos.x, pos.y);
      if (g.hit.has(i)) { ctx.globalAlpha = 0.35; ctx.rotate(Math.PI / 2.4); }
      ctx.fillStyle = '#f4e9cf'; ctx.beginPath(); ctx.arc(0, 0, r, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = '#8b2a1f'; ctx.beginPath(); ctx.arc(0, 0, r * 0.68, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = '#f4e9cf'; ctx.beginPath(); ctx.arc(0, 0, r * 0.36, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = '#2b1d12'; ctx.font = 'bold 18px Georgia'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillText(String(tg.value), 0, 1);
      ctx.restore();
    });
    ctx.fillStyle = 'rgba(20,12,6,.85)';
    for (const s of g.shots) { ctx.beginPath(); ctx.arc(s[1], s[2], 4, 0, Math.PI * 2); ctx.fill(); }
  }

  function localHit(g, t, x, y) {
    const p = g.params;
    for (let i = 0; i < g.targets.length; i++) {
      if (g.hit.has(i)) continue;
      const pos = FL.targetPos(g.targets[i], t, p);
      if (pos && (x - pos.x) ** 2 + (y - pos.y) ** 2 <= p.Radius * p.Radius) { g.hit.add(i); g.points += g.targets[i].value; return; }
    }
  }

  async function finishGallery() {
    const g = S.game;
    if (!g || !g.running) return;
    g.running = false;
    g.endT = Math.min(performance.now() - g.t0, g.params.DurationMs);
    await run(U.call('fGameEnd', 'gallery', g.shots));
    if (S.game === g) S.game = null;
    render();
  }

  async function startGallery() {
    const r = await run(U.call('fGameStart', 'gallery'));
    if (!r.ok || !r.data || r.data.game !== 'gallery') return;
    const p = r.data.params;
    S.game = { kind: 'gallery', seed: r.data.seed, params: p, targets: FL.galleryTargets(r.data.seed, p), shots: [], hit: new Set(), points: 0, t0: performance.now(), running: true, endT: 0 };
    render();
  }

  function renderGallery() {
    const d = S.data;
    const g = S.game && S.game.kind === 'gallery' ? S.game : null;
    const kids = [h('h2', { text: 'Schießbude' }), passNote(), boothNote('gallery', 'die Schießbude')];
    if (g) {
      const p = g.params;
      const cv = h('canvas', { class: 'gallery', width: p.Width, height: p.Height, 'aria-label': 'Schießstand' });
      const info = h('div', { class: 'hudline' });
      const updateInfo = () => info.replaceChildren(
        h('span', { class: 'big', text: `${Math.max(0, Math.ceil((p.DurationMs - (performance.now() - g.t0)) / 1000))} s` }),
        h('span', { text: `Kugeln ${p.MaxShots - g.shots.length}/${p.MaxShots}` }), h('span', { text: `Treffer ${g.hit.size} · ${g.points} Punkte (Vorschau)` }));
      cv.addEventListener('mousedown', (e) => {
        if (!g.running) return;
        const rc = cv.getBoundingClientRect();
        const t = Math.round(performance.now() - g.t0);
        const last = g.shots.length ? g.shots[g.shots.length - 1][0] : -Infinity;
        if (t > p.DurationMs || g.shots.length >= p.MaxShots || t - last < p.MinShotGapMs) return;
        const x = (e.clientX - rc.left) * p.Width / rc.width;
        const y = (e.clientY - rc.top) * p.Height / rc.height;
        g.shots.push([t, Math.round(x * 100) / 100, Math.round(y * 100) / 100]);
        localHit(g, t, x, y);
        if (g.shots.length >= p.MaxShots) finishGallery();
      });
      const loop = () => {
        if (S.game !== g) return;
        drawGallery(cv, g);
        updateInfo();
        if (g.running && performance.now() - g.t0 >= p.DurationMs) { finishGallery(); return; }
        if (g.running) S.raf = requestAnimationFrame(loop);
      };
      kids.push(h('div', { class: 'game' }, info, cv, h('div', { class: 'actions' }, btn('Fertig', () => finishGallery(), 'ghost'))));
      setTimeout(() => { S.raf = requestAnimationFrame(loop); }, 0);
    } else {
      kids.push(h('p', { text: `Zwanzig Sekunden, zwölf Kugeln. Oben flitzen die kleinen Hasen (3 Punkte), unten die Enten (1 Punkt). Ein Spiel kostet ${U.money(d.fees.gallery)}.` }),
        S.last && S.last.game === 'gallery' ? h('div', { class: 'result', text: S.last.label + (S.last.capped ? ` Gutgeschrieben: ${S.last.credited} (Tagesgrenze).` : '') }) : null,
        h('div', { class: 'actions' }, btn('Gewehr laden', () => startGallery(), '', d.pass && d.at.gallery ? {} : { disabled: true })));
    }
    fill(panel(...kids), side(h('h2', { text: 'Eure Punkte' }), kv([['Punkte', String(d.points.points)], ['Heute verdient', `${d.points.earnedToday}/${d.cap}`], ['Bargeld', U.money(d.cash)]]),
      h('p', { class: 'small', text: 'Jeder Schuss wird vom Budenbesitzer nachgezählt. Wer schummelt, geht leer aus.' })));
  }

  // ---------------------------------------------------------------------------
  // Hau den Lukas
  // ---------------------------------------------------------------------------
  async function hitLukas() {
    const g = S.game;
    if (!g || g.kind !== 'strength' || !g.running) return;
    g.running = false;
    const t = Math.min(Math.round(performance.now() - g.t0), g.params.WindowMs);
    g.endT = t;
    await run(U.call('fGameEnd', 'strength', t));
    if (S.game === g) S.game = null;
    render();
  }

  async function startLukas() {
    const r = await run(U.call('fGameStart', 'strength'));
    if (!r.ok || !r.data || r.data.game !== 'strength') return;
    S.game = { kind: 'strength', params: r.data.params, pend: FL.strengthParams(r.data.seed, r.data.params), t0: performance.now(), running: true, endT: 0 };
    render();
  }

  function renderStrength() {
    const d = S.data;
    const g = S.game && S.game.kind === 'strength' ? S.game : null;
    const puck = h('div', { class: 'puck', style: 'bottom:0%' });
    const ticks = [100, 85, 65, 40].map((v) => h('div', { class: 'tick', style: `bottom:${v}%`, text: String(v) }));
    const tower = h('div', { class: 'tower' }, h('div', { class: 'bell', text: '🔔' }), puck, ...ticks);
    const kids = [h('h2', { text: 'Hau den Lukas' }), passNote(), boothNote('strength', 'den Lukas')];
    const left = h('div', { class: 'big', text: '' });
    if (g) {
      const loop = () => {
        if (S.game !== g) return;
        const t = g.running ? performance.now() - g.t0 : g.endT;
        puck.style.bottom = `${FL.strengthValue(g.pend, t)}%`;
        left.textContent = `${Math.max(0, Math.ceil((g.params.WindowMs - t) / 1000))} s`;
        if (g.running && t >= g.params.WindowMs) { hitLukas(); return; }
        if (g.running) S.raf = requestAnimationFrame(loop);
      };
      setTimeout(() => { S.raf = requestAnimationFrame(loop); }, 0);
    }
    kids.push(h('div', { class: 'lukas' }, tower, h('div', null,
      h('p', { text: `Der Hammer pendelt. Schlagt im richtigen Moment zu – ganz oben läutet die Glocke. Ein Schlag kostet ${U.money(d.fees.strength)}.` }),
      g ? h('div', null, left, h('div', { class: 'actions' }, btn('Zuschlagen! (Leertaste)', () => hitLukas()))) :
        h('div', { class: 'actions' }, btn('Hammer nehmen', () => startLukas(), '', d.pass && d.at.strength ? {} : { disabled: true })),
      S.last && S.last.game === 'strength' && !g ? h('div', { class: 'result', text: `${S.last.label} (${S.last.credited} Punkte)` }) : null)));
    fill(panel(...kids), side(h('h2', { text: 'Wertung' }), h('ul', { class: 'list' },
      h('li', null, h('span', { text: 'ab 97 – Glocke' }), h('span', { text: '30 Punkte' })), h('li', null, h('span', { text: 'ab 85' }), h('span', { text: '15 Punkte' })),
      h('li', null, h('span', { text: 'ab 65' }), h('span', { text: '8 Punkte' })), h('li', null, h('span', { text: 'ab 40' }), h('span', { text: '3 Punkte' }))),
      kv([['Punkte', String(d.points.points)], ['Heute', `${d.points.earnedToday}/${d.cap}`]])));
  }

  // ---------------------------------------------------------------------------
  // Wahrsagerin, Preisbude, Tombola
  // ---------------------------------------------------------------------------
  function renderFortune() {
    const d = S.data;
    fill(panel(h('h2', { text: 'Madame Orlova' }), passNote(), boothNote('fortune', 'das Zelt der Wahrsagerin'), h('div', { class: 'ball', 'aria-hidden': 'true' }),
      S.fortune ? h('div', { class: 'fortune', text: `„${S.fortune}“` }) : h('p', { class: 'small', style: 'text-align:center', text: 'Kreuzt ihre Hand mit Silber ...' }),
      h('div', { class: 'actions', style: 'justify-content:center' }, btn(`Die Zukunft deuten (${U.money(d.fees.fortune)})`, () => run(U.call('fFortune')), '', d.pass && d.at.fortune ? {} : { disabled: true }))),
      side(h('h2', { text: 'Hinweis' }), h('p', { class: 'small', text: 'Nur zur Unterhaltung. Madame Orlova übernimmt keine Gewähr für Dienstage am Wasser.' })));
  }

  function renderPrizes() {
    const d = S.data;
    fill(panel(h('h2', { text: 'Preisbude' }), boothNote('prizes', 'die Preisbude'),
      ...U.arr(d.prizes).map((p) => h('div', { class: 'prize' }, h('span', { class: 'nm', text: p.label }), h('span', { text: `${p.cost} Punkte` }),
        btn('Eintauschen', () => run(U.call('fPrize', p.item)), 'ghost', d.at.prizes && d.points.points >= p.cost ? {} : { disabled: true })))),
      side(h('h2', { text: 'Eure Punkte' }), kv([['Punkte', String(d.points.points)], ['Heute verdient', `${d.points.earnedToday}/${d.cap}`]]),
        h('p', { class: 'small', text: 'Andenken ohne Händlerwert – zum Sammeln und Herzeigen.' })));
  }

  function renderTombola() {
    const d = S.data;
    const t = d.tombola;
    const prize = Math.floor(t.pot * (10000 - t.shareBp) / 10000);
    fill(
      panel(h('h2', { text: 'Große Tombola' }), passNote(), boothNote('tombola', 'die Tombola-Bude'),
        kv([['Im Topf', U.money(t.pot)], ['Gewinn derzeit', U.money(prize)], ['Lose verkauft', `${t.sold}/${t.max}`], ['Ziehung', `beim Weiterzug (in ${untilText(d.stay.endsAt)})`]]),
        h('h3', { text: 'Eure Lose' }), t.mine.length ? h('div', { class: 'lots' }, ...t.mine.map((n) => h('span', { text: `Nr. ${n}` }))) : h('p', { class: 'small', text: 'Noch keine.' }),
        h('div', { class: 'actions' }, U.num(S.qty, (v) => { S.qty = Math.max(1, Math.min(t.maxPerPurchase, Number(v) || 1)); }, { min: 1, max: t.maxPerPurchase, class: 'rm-input num qty' }),
          btn(`Lose kaufen (${U.money(t.price * S.qty)})`, () => run(U.call('fLots', S.qty)), '', d.pass && d.at.tombola && t.mine.length < t.maxPerCid ? {} : { disabled: true }))),
      side(h('h2', { text: 'Letzte Ziehungen' }),
        U.arr(d.draws).length ? h('ul', { class: 'list' }, ...U.arr(d.draws).map((r) => h('li', null, h('span', { text: `${r.site}: ${r.number ? 'Nr. ' + r.number + ' (' + r.name + ')' : 'keine Lose'}` }),
          h('span', { text: r.number ? U.money(r.prize) : '' })))) : h('p', { class: 'small', text: 'Noch keine.' }),
        h('p', { class: 'small', text: `${t.shareBp / 100} % des Topfs gehen an den Jahrmarkt. Der Gewinn geht an den Käufer des gezogenen Loses.` })));
  }

  // ---------------------------------------------------------------------------
  // Manege und Direktion
  // ---------------------------------------------------------------------------
  function renderRing() {
    const d = S.data;
    const P = d.perform;
    const sh = d.show;
    const kids = [h('h2', { text: 'Manege' }), boothNote('ring', 'die Manege')];
    if (sh) {
      kids.push(h('div', { class: 'note', text: `Es tritt auf: ${sh.name} · noch ${untilText(sh.endsAt)}` }));
      if (sh.mine) kids.push(h('div', { class: 'actions' }, btn('Auftritt beenden', () => run(U.call('fPerformStop')), 'danger')));
      else kids.push(h('div', { class: 'actions' }, U.moneyInp(S.tip, (v) => { S.tip = v || 0; }, { min: '0.01', max: (P.tipMax / 100).toFixed(2) }),
        btn('In den Hut werfen', () => run(U.call('fTip', S.tip)), '', d.at.ring ? {} : { disabled: true })));
    } else {
      kids.push(h('p', { class: 'small', text: 'Gerade tritt niemand auf.' }));
    }
    if (d.isPerformer && !sh) {
      kids.push(h('h3', { text: 'Eigener Auftritt' }), U.field(`Dauer in Minuten (${P.min}–${P.max})`, U.num(S.minutes, (v) => { S.minutes = v; }, { min: P.min, max: P.max })),
        h('div', { class: 'actions' }, btn('Manege frei!', () => run(U.call('fPerformStart', S.minutes)), '', d.at.ring ? {} : { disabled: true })));
    }
    fill(panel(...kids), side(h('h2', { text: 'Prämie' }),
      h('p', { class: 'small', text: `Artisten bekommen ${U.money(P.perGuest)} je fremdem Zuschauer (höchstens ${U.money(P.premiumMax)}), ab ${P.minAudience} Gästen, die mindestens die Hälfte der Zeit zusehen.` })));
  }

  function renderManage() {
    const d = S.data;
    const canMove = serverNow() >= d.stay.canMoveAt;
    if (!S.site && U.arr(d.sites).length) S.site = d.sites[0].id;
    fill(panel(h('h2', { text: 'Direktion' }),
      kv([['Aufenthalt', d.stay.label], ['Seit', when(d.stay.startedAt)], ['Planmäßig weiter', when(d.stay.endsAt)], ['Frühestens weiter', when(d.stay.canMoveAt)], ['Kasse', U.money(d.funds)]]),
      h('h3', { text: 'Weiterziehen' }),
      h('div', { class: 'actions' }, U.sel(U.arr(d.sites).map((s) => ({ value: s.id, label: s.label })), S.site, (v) => { S.site = v; }),
        btn('Abbau anordnen', async () => {
          if (await U.confirm('Weiterziehen', 'Die Tombola wird jetzt gezogen, laufende Spiele enden. Der Jahrmarkt baut am gewählten Ort neu auf.', 'Abbauen', true)) run(U.call('fMove', S.site));
        }, 'danger', canMove ? {} : { disabled: true, title: 'Noch zu früh' }))),
      side(h('h2', { text: 'Hinweis' }), h('p', { class: 'small', text: 'Einnahmen aus Pässen, Spielen und dem Tombola-Anteil gehen abzüglich Vergnügungssteuer in die Kasse des Jahrmarkts.' })));
  }

  // ---------------------------------------------------------------------------
  // Rahmen
  // ---------------------------------------------------------------------------
  function tabList() {
    const t = [['gate', 'Tor'], ['gallery', 'Schießbude'], ['strength', 'Hau den Lukas'], ['fortune', 'Wahrsagerin'], ['prizes', 'Preisbude'], ['tombola', 'Tombola'], ['ring', 'Manege']];
    if (S.data.isManager) t.push(['manage', 'Direktion']);
    return t;
  }

  function render() {
    if (!S.open || !S.data) return;
    const d = S.data;
    const list = tabList();
    if (!list.find(([k]) => k === S.tab)) S.tab = 'gate';
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { if (S.game && S.game.running) return U.toast('Erst das laufende Spiel beenden.', 'error'); stopGame(); S.tab = k; render(); },
    })));
    $('fc-title').textContent = 'Wanderjahrmarkt & Zirkus';
    $('fc-sub').replaceChildren(...[badge(d.stay.label, null), d.pass ? badge('Tagespass', 'ok') : badge('ohne Pass', 'warn'), d.show ? badge('Manege: ' + d.show.name, 'ok') : null].filter(Boolean));
    if (S.raf) cancelAnimationFrame(S.raf);
    S.raf = 0;
    ({ gate: renderGate, gallery: renderGallery, strength: renderStrength, fortune: renderFortune, prizes: renderPrizes, tombola: renderTombola, ring: renderRing, manage: renderManage }[S.tab])();
  }

  function open(data) {
    U.closeModal(null);
    stopGame();
    S.open = true;
    setData(data || {});
    S.busy = false;
    S.tab = (data && data.focus) || 'gate';
    S.fortune = null;
    S.last = null;
    S.qty = 1;
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({
    isOpen: () => S.open,
    close,
    onKey: (e, typing) => {
      if (typing) return;
      if (e.code === 'Space' && S.game && S.game.kind === 'strength' && S.game.running) { e.preventDefault(); hitLukas(); }
    },
  });
  U.onMessage({
    open: (m) => open(m.data),
    close: () => hide(),
  });
})();
