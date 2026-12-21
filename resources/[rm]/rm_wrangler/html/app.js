/*
  rm_wrangler :: app.js
  Ansicht 'corral': Pferde auf der Koppel (Zureiten, Haendler, Stall, Uebernehmen, Freilassen), gefuehrtes Pferd abliefern.
  Dazu der Fortschrittsbalken ohne Fokus. Alle Texte per textContent; Preise, Kappen und Rechte prueft der Server erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, fmtDate, $ } = U;

  U.addReasons({
    not_at_corral: 'Nur an einer Koppel.', not_member: 'Nur für die Wildpferde-Fänger.', no_capability: 'Dazu bist du nicht befugt.',
    not_on_duty: 'Dafür musst du im Dienst sein.', unknown_horse: 'Dieses Pferd steht nicht auf dieser Koppel.', not_broken: 'Erst zureiten.',
    wrong_status: 'Das Pferd ist nicht mehr verfügbar.', horse_tired: 'Das Pferd braucht noch Ruhe.', busy: 'Gerade beschäftigt.',
    daily_cap: 'Der Händler nimmt heute nichts mehr ab.', too_valuable: 'So ein Pferd kann sich der Händler nicht leisten – an den Stall verkaufen oder übernehmen.', no_value: 'Das Pferd ist nichts wert.', stables_no_funds: 'Der Stall hat gerade kein Geld dafür.',
    not_available: 'Nicht verfügbar.', create_failed: 'Das Pferd konnte nicht eingetragen werden.', stock_full: 'Der Stall-Bestand ist voll.',
    horse_limit: 'Du hast schon so viele Pferde, wie erlaubt.', insufficient_funds: 'Nicht genug Geld.', invalid_input: 'Ungültige Eingabe (Name: 2–24 Zeichen).',
    jobs_unavailable: 'Der Job-Creator ist nicht erreichbar.', not_leading: 'Du führst kein Pferd.', horse_gone: 'Das Pferd ist weg.',
    horse_too_far: 'Das Pferd muss mit in die Koppel.', corral_full: 'Die Koppel ist voll.', moved: 'Abgebrochen: du hast dich bewegt.',
    cancelled: 'Abgebrochen.', dead: 'Abgebrochen.', left: 'Abgebrochen.', rate_limited: 'Bitte kurz warten.', timeout: 'Keine Antwort.',
    not_ready: 'Die Koppel öffnet gleich.', lock_timeout: 'Gerade beschäftigt – bitte gleich noch einmal.', db_error: 'Datenbankfehler.',
    amount_exceeds_limit: 'Über deinem Rahmen.',
  });

  const GENDER = { stallion: 'Hengst', mare: 'Stute' };
  const STATS = [['health', 'Gesundheit'], ['stamina', 'Ausdauer'], ['speed', 'Tempo'], ['accel', 'Antritt']];

  const S = { view: null, data: null, busy: false };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const meter = (label, v, lowAt) => [
    h('span', { class: 'lbl', text: label }),
    h('div', { class: 'meter' + (lowAt !== undefined && v <= lowAt ? ' low' : '') }, h('div', { style: `width:${Math.max(0, Math.min(100, Number(v) || 0))}%` })),
    h('span', { class: 'val', text: String(Math.round(Number(v) || 0)) }),
  ];
  const statMeters = (stats) => h('div', { class: 'meters' }, STATS.map(([k, l]) => meter(l, U.obj(stats)[k])));
  const mmss = (s) => { s = Math.max(0, Math.floor(Number(s) || 0)); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`; };

  // ---------------------------------------------------------------------------
  // Oeffnen / Schliessen
  // ---------------------------------------------------------------------------
  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('wr:close', {});
  }
  $('btn-close').addEventListener('click', close);

  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) { S.data = r.data; render(); }
    return r;
  }
  /** Zureiten: Fenster schliessen (Fokus frei fuer Fortschritt und Geschicklichkeitstest) */
  async function hideRun(timeout, okFn, name, ...args) {
    if (S.busy) return { ok: false };
    hide();
    await U.post('wr:hide', {});
    const r = await U.callT(timeout, name, ...args);
    if (r && r.ok) { const t = okFn ? okFn(r.data) : null; if (t) U.toast(t[0], t[1] || 'success'); } else U.toast(U.reason(r && r.data), 'error');
    return r;
  }

  // ---------------------------------------------------------------------------
  // Koppel
  // ---------------------------------------------------------------------------
  function breakResult(d) {
    const r = U.obj(d && d.result);
    if (r.broken) return [`${r.label} ist zugeritten!`, 'success'];
    if (r.success) return [`Gut gelaufen: ${r.label} ist zu ${r.progress} % zugeritten.`, 'success'];
    return [`${r.label} hat dich abgeworfen (${r.progress} %).`, 'info'];
  }

  function horseCard(x) {
    const d = S.data;
    const p = U.obj(x.prices);
    const npcRoom = Math.min(Number(d.npcLeftJob) || 0, Number(d.npcLeftChar) || 0);
    const npcMax = Number(d.npcMax) || Infinity;
    const npcTitle = p.npc > npcMax ? 'Zu wertvoll für den Händler' : p.npc > npcRoom ? 'Tageslimit des Händlers' : '';
    const actions = [];
    if (x.status === 'corral') {
      const resting = Number(x.rest) > 0;
      actions.push(btn(resting ? `Ruhe ${mmss(x.rest)}` : `Zureiten (${d.breakSeconds || 25} s)`,
        () => hideRun(120000, breakResult, 'breakIn', x.id), '', d.canBreak && !resting ? {} : { disabled: true }));
    } else if (x.status === 'broken') {
      actions.push(btn(`Händler ${money(p.npc)}`, async () => {
        if (!await U.confirm('An den Pferdehändler', `${x.breedLabel} für ${money(p.npc)} verkaufen? Der Erlös geht in die Betriebskasse.`, 'Verkaufen')) return;
        run(U.call('sellNpc', x.id));
      }, '', d.canBreak && !npcTitle ? {} : { disabled: true, title: npcTitle }));
      if (d.stablesEnabled) {
        actions.push(btn(`Stall ${money(p.stables)}`, async () => {
          if (!await U.confirm('An den Stall-Betrieb', `${x.breedLabel} für ${money(p.stables)} an den Stall verkaufen? Der Erlös geht in die Betriebskasse.`, 'Verkaufen')) return;
          run(U.call('sellStables', x.id));
        }, '', d.canBreak ? {} : { disabled: true }));
      }
      actions.push(btn(`Übernehmen ${money(p.keep)}`, async () => {
        const name = await U.prompt('Pferd übernehmen', `Name (du zahlst ${money(p.keep)} in die Betriebskasse)`, '', { maxlength: 24 });
        if (name === null || name === undefined) return;
        const n = String(name).trim();
        if (n.length < 2) return U.toast(U.reason('invalid_input'), 'error');
        run(U.call('keep', x.id, n));
      }, 'ghost', d.canBreak && d.canOwnMore ? {} : { disabled: true, title: d.canOwnMore ? '' : 'Pferde-Limit erreicht' }));
    }
    actions.push(btn('Freilassen', async () => {
      if (!await U.confirm('Freilassen', `${x.breedLabel} (Nr. ${x.id}) wieder freilassen? Das lässt sich nicht rückgängig machen.`, 'Freilassen', true)) return;
      run(U.call('release', x.id));
    }, 'ghost danger', d.canBreak ? {} : { disabled: true }));

    return h('div', { class: 'card' },
      h('div', { class: 'name', text: `${x.breedLabel} · Nr. ${x.id}` }),
      h('span', { class: 'stamp' + (x.status === 'broken' ? ' ok' : ''), text: x.status === 'broken' ? 'zugeritten' : 'wild' }),
      h('div', { class: 'meta', text: `${GENDER[x.gender] || x.gender} · ${x.tierLabel} · gefangen von ${x.captorName || '–'} am ${fmtDate(x.capturedAt)}` }),
      h('div', { class: 'meters' }, meter('Zugeritten', x.progress)),
      statMeters(x.stats),
      h('div', { class: 'meta', text: `Wert ${money(x.value)} · ${x.sessions} Einheit(en)` }),
      h('div', { class: 'actions row-inline' }, actions));
  }

  function renderCorral() {
    const d = S.data;
    const c = U.obj(d.corral);
    const horses = U.arr(d.horses);
    frame.className = 'frame rm-leather';
    $('wr-title').textContent = c.label || 'Koppel';
    $('wr-sub').replaceChildren(...[badge(`${horses.length} / ${c.max} Pferde`), d.onDuty ? badge('im Dienst', 'ok') : badge('außer Dienst', 'warn'),
      badge('Bargeld ' + money(d.cash))]);
    $('tabs').replaceChildren();
    const res = d.result && d.result.text ? h('div', { class: 'result', text: d.result.text }) : null;
    const main = panel(h('h2', { text: 'Auf der Koppel' }), res,
      horses.length ? h('div', { class: 'cards' }, horses.map(horseCard)) : h('div', { class: 'rm-empty', text: 'Die Koppel ist leer. Fang ein Wildpferd und bring es her.' }));
    const lead = d.leading;
    const sideKids = [h('h2', { text: 'Betrieb' }),
      kv([['Händler (Betrieb)', money(d.npcLeftJob)], ['Händler (du)', money(d.npcLeftChar)], ['Zureiten', d.canBreak ? 'erlaubt' : 'erst ab Zureiter'],
        ['Einfangen', d.canCapture ? 'erlaubt' : 'nicht erlaubt']])];
    if (lead) {
      sideKids.push(h('h3', { text: 'Am Halfter' }),
        h('div', { class: 'note', text: `${lead.label} (Nr. ${lead.id}) – noch ${mmss(lead.left)} Minuten. Das Pferd muss mit in der Koppel stehen.` }),
        btn('Abliefern', async () => {
          if (S.busy) return;
          S.busy = true;
          const r = await U.call('deliver');
          if (!r || !r.ok) { S.busy = false; return U.toast(U.reason(r && r.data), 'error'); }
          U.toast('Abgeliefert.', 'success');
          const o = await U.call('open');
          S.busy = false;
          if (o && o.ok && S.view) { S.data = o.data; render(); }
        }));
    }
    sideKids.push(h('div', { class: 'note', text: 'Ablauf: Lasso werfen, Halfter anlegen (/halfter oder Zielauswahl), in der vorgegebenen Zeit zur Koppel führen, abliefern, in mehreren Einheiten zureiten. Erst zugerittene Pferde lassen sich verkaufen oder übernehmen.' }));
    fill(main, side(...sideKids));
  }

  // ---------------------------------------------------------------------------
  // Steuerung
  // ---------------------------------------------------------------------------
  function render() {
    if (S.view === 'corral') renderCorral();
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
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
