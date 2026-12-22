/*
  rm_justice_crime :: app.js
  Ansicht 'court': Meine Verfahren, Akten (Gericht), Anklage, Gnadengesuche. Dazu Fortschritt und Zuendschnur ohne Fokus.
  Alle Texte per textContent; die Oberflaeche zeigt nur an, was der Server erlaubt, und der Server prueft alles erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, $ } = U;

  U.addReasons({
    not_at_court: 'Nur im Gericht (Kanzlei oder Richtertisch).', not_at_bench: 'Das Urteil wird am Richtertisch gesprochen.',
    invalid_charges: 'Bitte 1–8 gültige Anklagepunkte wählen.', summary_short: 'Bitte die Begründung ausführlicher schreiben.',
    unknown_person: 'Diese Person ist nicht aktenkundig.', too_many_cases: 'Gegen diese Person laufen bereits zu viele Verfahren.',
    self_case: 'In eigener Sache darfst du nicht handeln.', role_conflict: 'Du hast in diesem Verfahren schon eine andere Rolle.',
    invalid_hearing: 'Termin außerhalb des erlaubten Zeitraums.', case_closed: 'Das Verfahren ist abgeschlossen.', not_scheduled: 'Erst einen Termin ansetzen.',
    too_early: 'Der Termin ist noch nicht erreicht.', defendant_absent: 'Der Angeklagte ist nicht im Saal (Urteil in Abwesenheit erst nach der Wartefrist).',
    invalid_verdict: 'Bitte jeden Anklagepunkt entscheiden.', out_of_range: 'Strafe außerhalb des Strafrahmens.', jail_too_long: 'Die Gesamthaft ist zu lang.',
    invalid_amount: 'Ungültiger Betrag.', bail_locked: 'Die Kaution ist bereits hinterlegt.', no_bail: 'Keine offene Kaution.', declined: 'Abgelehnt.',
    signoff_requested: 'Gegenzeichnung angefordert – das Bürgermeisteramt muss zustimmen.', cooldown: 'Erst später wieder möglich.',
    not_found: 'Nicht gefunden.', invalid_input: 'Ungültige Eingabe.', no_capability: 'Dazu bist du nicht befugt.', quota_exhausted: 'Dein Kontingent ist erschöpft.',
    amount_exceeds_limit: 'Betrag über deinem Rahmen (Rang).', minutes_exceeds_limit: 'Haft über deinem Rahmen als Richter.',
  });

  const S = { view: null, data: null, busy: false, tab: 'mine', sel: null, verdict: {}, file: null, search: [] };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const fmtAt = (ts) => ts > 0 ? new Date(ts * 1000).toLocaleString('de-DE', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }) : '–';
  const range = (r, f) => (r[0] === r[1] ? f(r[0]) : `${f(r[0])}–${f(r[1])}`);
  const mins = (m) => `${m} Min.`;

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('jc:close', {});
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

  // ---------------------------------------------------------------------------
  // Reiter
  // ---------------------------------------------------------------------------
  function tabs() {
    const d = S.data;
    const r = d.roles || {};
    const list = [['mine', 'Meine Verfahren']];
    if (d.court && (r.prosecute || r.defend || r.clerk || r.judge || r.bail || r.pardon)) list.push(['cases', 'Akten']);
    if (d.court && r.prosecute) list.push(['file', 'Anklage erheben']);
    if (d.court && r.pardon) list.push(['pardons', 'Gnadengesuche']);
    if (!list.find(([k]) => k === S.tab)) S.tab = 'mine';
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  function chargeList(c) {
    return h('ul', { class: 'charges' }, U.arr(c.charges).map((x) => h('li', null, h('div', { text: x.label }),
      h('div', { class: 'range', text: `Bußgeld ${range(x.fine, money)} · Haft ${range(x.jail, mins)}` }))));
  }

  function caseCard(c, onClick) {
    const stamp = { filed: ['Anklage', ''], scheduled: ['Termin', 'ok'], closed: [c.fine > 0 || c.jail > 0 ? 'Verurteilt' : 'Freispruch', c.fine > 0 || c.jail > 0 ? 'err' : 'ok'], dismissed: ['Eingestellt', 'ok'] }[c.status] || ['', ''];
    return h('div', { class: 'card' + (S.sel === c.id ? ' sel' : ''), tabindex: '0', onclick: onClick, onkeydown: (e) => { if (e.key === 'Enter') onClick(); } },
      h('div', { class: 'name', text: c.ref }), h('span', { class: 'stamp ' + stamp[1], text: stamp[0] }),
      h('div', { class: 'meta', text: `${c.defendant} · ${U.arr(c.charges).length} Punkt(e)` }),
      h('div', { class: 'meta', text: c.status === 'scheduled' ? `Termin ${fmtAt(c.hearingAt)} · ${c.courtLabel}` : c.statusLabel }),
      c.bail && c.bail.status !== 'none' ? h('div', { class: 'meta', text: `Kaution ${money(c.bail.amount)} (${c.bail.label})` }) : null);
  }

  function verdictView(v) {
    if (!v) return null;
    if (v.dismissed) return h('div', { class: 'note', text: `Eingestellt: ${v.reason || ''}` });
    return h('div', null, h('h3', { text: v.absentia ? 'Urteil (in Abwesenheit)' : 'Urteil' }),
      h('ul', { class: 'list' }, U.arr(v.lines).map((l) => h('li', null, h('span', { text: l.label }),
        h('span', { text: l.guilty ? `schuldig · ${money(l.fine)} · ${mins(l.jail)}` : 'freigesprochen' })))),
      h('div', { class: 'verdict-sum', text: `Gesamt: ${money(v.fine)} · ${mins(v.jail)}` }), h('div', { class: 'small', text: `Richter: ${v.judge || '?'}` }));
  }

  // ---------------------------------------------------------------------------
  // Meine Verfahren
  // ---------------------------------------------------------------------------
  function renderMine() {
    const d = S.data;
    const mine = U.arr(d.mine);
    const sel = mine.find((c) => c.id === S.sel) || mine[0] || null;
    const left = panel(h('h2', { text: 'Meine Verfahren' }),
      mine.length ? h('div', { class: 'cards' }, mine.map((c) => caseCard(c, () => { S.sel = c.id; render(); }))) : h('div', { class: 'rm-empty', text: 'Gegen dich ist nichts anhängig.' }));
    const right = [];
    if (sel) {
      right.push(h('div', { class: 'case-head' }, h('span', { class: 'ref', text: sel.ref }), badge(sel.statusLabel || sel.status)),
        kv([['Gericht', sel.courtLabel], ['Ankläger', sel.prosecutor], ['Verteidigung', sel.defender || '–'],
          sel.status === 'scheduled' ? ['Termin', fmtAt(sel.hearingAt)] : null, ['Kaution', sel.bail.status === 'none' ? '–' : `${money(sel.bail.amount)} (${sel.bail.label})`]]),
        chargeList(sel), sel.summary ? h('div', { class: 'note', text: sel.summary }) : null, verdictView(sel.verdict));
      if (sel.bail.status === 'set') {
        right.push(d.court ? btn(`Kaution zahlen (${money(sel.bail.amount)})`, async () => {
          if (await U.confirm('Kaution zahlen', `${money(sel.bail.amount)} werden hinterlegt und bei Erscheinen zurückgezahlt.`, 'Zahlen')) run(U.call('payBail', sel.id), 'Kaution hinterlegt.');
        }) : h('div', { class: 'small', text: 'Kaution zahlbar in der Gerichtskanzlei.' }));
      }
      if (sel.status === 'scheduled') right.push(h('div', { class: 'note warn', text: 'Erscheine pünktlich im Gerichtssaal. Wer fehlt, wird in Abwesenheit verurteilt; eine hinterlegte Kaution verfällt.' }));
    } else right.push(h('div', { class: 'small', text: 'Kein Verfahren ausgewählt.' }));
    // Gnadengesuch
    right.push(h('h3', { text: 'Gnadengesuch' }));
    if (d.myPardon && d.myPardon.status === 'requested') right.push(h('div', { class: 'note', text: 'Dein Gesuch liegt dem Oberrichter vor.' }));
    else if (d.court) {
      right.push(btn('Gesuch einreichen', async () => {
        const t = await U.prompt('Gnadengesuch', 'Begründung (mind. 10 Zeichen)', '', { maxlength: 300 });
        if (t) run(U.call('pardonRequest', t), 'Gesuch eingereicht.');
      }, 'ghost'));
      if (d.myPardon) right.push(h('div', { class: 'small', text: `Letztes Gesuch: ${d.myPardon.status === 'granted' ? 'bewilligt' : 'abgelehnt'}` }));
    } else right.push(h('div', { class: 'small', text: 'Gesuche nimmt die Gerichtskanzlei entgegen.' }));
    fill(left, side(...right));
  }

  // ---------------------------------------------------------------------------
  // Akten (Gericht)
  // ---------------------------------------------------------------------------
  function verdictForm(c) {
    const st = S.verdict[c.id] || (S.verdict[c.id] = {});
    const rows = U.arr(c.charges).map((x) => {
      const it = st[x.code] || (st[x.code] = { guilty: false, fine: x.fine[0], jail: x.jail[0] });
      const sum = () => { const tot = Object.values(st).reduce((a, i) => (i.guilty ? [a[0] + (i.fine || 0), a[1] + (i.jail || 0)] : a), [0, 0]); $('vsum').textContent = `Gesamt: ${money(tot[0])} · ${mins(tot[1])}`; };
      return h('div', { class: 'verdict-row' },
        h('div', null, h('div', { text: x.label }), h('div', { class: 'small', text: `${range(x.fine, money)} · ${range(x.jail, mins)}` })),
        U.moneyInp(it.fine, (v) => { it.fine = v ?? 0; sum(); }, { min: String(x.fine[0] / 100), max: String(x.fine[1] / 100), 'aria-label': `Bußgeld ${x.label}` }),
        U.num(it.jail, (v) => { it.jail = v ?? 0; sum(); }, { min: String(x.jail[0]), max: String(x.jail[1]), step: '1', 'aria-label': `Haft ${x.label}` }),
        U.chk('schuldig', it.guilty, (v) => { it.guilty = v; sum(); }));
    });
    const tot = Object.values(st).reduce((a, i) => (i.guilty ? [a[0] + (i.fine || 0), a[1] + (i.jail || 0)] : a), [0, 0]);
    return [h('h3', { text: 'Urteil sprechen' }), h('div', { class: 'verdict-row small' }, h('span', { text: 'Anklagepunkt' }), h('span', { text: 'Bußgeld ($)' }), h('span', { text: 'Haft (Min.)' }), h('span', { text: '' })),
      ...rows, h('div', { id: 'vsum', class: 'verdict-sum', text: `Gesamt: ${money(tot[0])} · ${mins(tot[1])}` }),
      c.present ? null : h('div', { class: 'note warn', text: 'Der Angeklagte ist nicht im Saal – Urteil nur nach Ablauf der Wartefrist (in Abwesenheit, Kaution verfällt).' }),
      btn('Urteil verkünden', async () => {
        const items = {};
        for (const x of U.arr(c.charges)) { const i = st[x.code]; items[x.code] = { guilty: !!i.guilty, fine: i.guilty ? Math.round(i.fine || 0) : 0, jail: i.guilty ? Math.round(i.jail || 0) : 0 }; }
        if (await U.confirm('Urteil verkünden', 'Das Urteil ist endgültig und wird sofort vollstreckt (Bußgeld, Haft).', 'Verkünden', true)) {
          const r = await run(U.call('verdict', c.id, items), 'Urteil verkündet.');
          if (r.ok) delete S.verdict[c.id];
        }
      }, 'danger')];
  }

  function renderCases() {
    const d = S.data;
    const r = d.roles || {};
    const cases = U.arr(d.cases);
    const sel = cases.find((c) => c.id === S.sel) || null;
    const left = panel(h('h2', { text: `Akten · ${d.court.label}` }),
      cases.length ? h('div', { class: 'cards' }, cases.map((c) => caseCard(c, () => { S.sel = c.id; render(); }))) : h('div', { class: 'rm-empty', text: 'Keine offenen Verfahren.' }));
    if (!sel) return fill(left, side(h('div', { class: 'small', text: 'Akte auswählen.' })));
    const open = sel.status === 'filed' || sel.status === 'scheduled';
    const right = [h('div', { class: 'case-head' }, h('span', { class: 'ref', text: sel.ref }), badge(sel.statusLabel)),
      kv([['Angeklagt', sel.defendant], ['Ankläger', sel.prosecutor], ['Verteidigung', sel.defender || '–'], ['Richter', sel.judge || '–'],
        ['Termin', fmtAt(sel.hearingAt)], ['Im Saal', sel.present ? 'ja' : 'nein'], ['Kaution', sel.bail.status === 'none' ? '–' : `${money(sel.bail.amount)} (${sel.bail.label})`]]),
      chargeList(sel), sel.summary ? h('div', { class: 'note', text: sel.summary }) : null, verdictView(sel.verdict)];
    if (open && !sel.isDefendant) {
      const acts = [];
      if (r.clerk || r.judge) acts.push(btn(sel.status === 'scheduled' ? 'Termin verlegen' : 'Termin ansetzen', async () => {
        const v = await U.prompt('Termin', `In wie vielen Minuten? (${d.cfg.minHearing}–${d.cfg.maxHearingDays * 1440})`, String(Math.max(30, d.cfg.minHearing)), { type: 'number', min: String(d.cfg.minHearing) });
        if (v) run(U.call('schedule', sel.id, Math.round(Number(v))), 'Termin angesetzt.');
      }, 'ghost'));
      if (r.defend && !sel.defender && !sel.isProsecutor) acts.push(btn('Verteidigung übernehmen', () => run(U.call('defend', sel.id), 'Mandat übernommen.'), 'ghost'));
      if (r.bail && sel.bail.status !== 'held') acts.push(btn('Kaution festsetzen', async () => {
        const v = await U.prompt('Kaution', `Betrag in Dollar (${money(d.cfg.bailMin)}–${money(d.cfg.bailMax)})`, '', { type: 'number', min: String(d.cfg.bailMin / 100), step: '0.01' });
        if (v) run(U.call('setBail', sel.id, Math.round(Number(v) * 100)), 'Kaution festgesetzt.');
      }, 'ghost'));
      if (r.judge || (r.prosecute && sel.isProsecutor)) acts.push(btn('Einstellen', async () => {
        const t = await U.prompt('Verfahren einstellen', 'Begründung', '', { maxlength: 200 });
        if (t) run(U.call('dismiss', sel.id, t), 'Verfahren eingestellt.');
      }, 'ghost'));
      right.push(h('div', { class: 'rm-row' }, ...acts));
      if (r.judge && sel.status === 'scheduled' && !sel.isProsecutor && !sel.isDefender) right.push(...verdictForm(sel));
    }
    fill(left, side(...right));
  }

  // ---------------------------------------------------------------------------
  // Anklage
  // ---------------------------------------------------------------------------
  function renderFile() {
    const d = S.data;
    const f = S.file || (S.file = { cid: null, name: '', charges: [], summary: '', q: '' });
    const searchBox = U.inp(f.q, (v) => { f.q = v; }, { maxlength: 40, placeholder: 'Name (mind. 3 Zeichen)', 'aria-label': 'Person suchen' });
    const doSearch = async () => {
      const r = await U.act(U.call('search', f.q));
      if (r.ok) { S.search = U.arr(r.data); render(); }
    };
    searchBox.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); doSearch(); } });
    const people = S.search.length ? h('ul', { class: 'list' }, S.search.map((p) => h('li', null, h('span', { text: p.name }),
      btn(f.cid === p.cid ? 'gewählt' : 'wählen', () => { f.cid = p.cid; f.name = p.name; render(); }, f.cid === p.cid ? '' : 'ghost')))) : null;
    const picks = h('div', { class: 'pick' }, U.arr(d.penal).map((p) => U.chk(p.label, f.charges.includes(p.code), (v) => {
      f.charges = v ? [...f.charges, p.code].slice(0, d.cfg.maxCharges) : f.charges.filter((c) => c !== p.code);
    })));
    const summary = h('textarea', { class: 'rm-input', maxlength: '500', placeholder: 'Sachverhalt, Zeugen, Beweise …', oninput: (e) => { f.summary = e.target.value; } });
    summary.value = f.summary;
    fill(panel(h('h2', { text: 'Anklage erheben' }), h('h3', { text: '1. Angeklagte Person' }), h('div', { class: 'rm-row' }, searchBox, btn('Suchen', doSearch, 'ghost')), people,
      h('h3', { text: `2. Anklagepunkte (höchstens ${d.cfg.maxCharges})` }), picks, h('h3', { text: '3. Sachverhalt' }), summary),
    side(h('h2', { text: 'Zusammenfassung' }), kv([['Angeklagt', f.name || '–'], ['Punkte', String(f.charges.length)]]),
      h('div', { class: 'note', text: 'Die Anklage wird in die Akte der Person eingetragen. Termin, Kaution und Urteil folgen durch Kanzlei und Richter.' }),
      btn('Anklage erheben', async () => {
        if (!f.cid) return U.toast('Bitte zuerst eine Person wählen.', 'error');
        if (!f.charges.length) return U.toast(U.reason('invalid_charges'), 'error');
        if ((f.summary || '').trim().length < 10) return U.toast(U.reason('summary_short'), 'error');
        const r = await run(U.call('file', { cid: f.cid, charges: f.charges, summary: f.summary.trim() }), 'Anklage erhoben.');
        if (r.ok) { S.file = null; S.search = []; S.tab = 'cases'; render(); }
      })));
  }

  // ---------------------------------------------------------------------------
  // Gnadengesuche
  // ---------------------------------------------------------------------------
  function renderPardons() {
    const list = U.arr(S.data.pardons);
    fill(panel(h('h2', { text: 'Gnadengesuche' }), list.length ? h('div', { class: 'cards' }, list.map((p) => h('div', { class: 'card' },
      h('div', { class: 'name', text: p.name }), h('div', { class: 'meta', text: `eingereicht ${fmtAt(p.created_at)}${p.case_id ? ' · zuletzt verurteilt' : ''}` }),
      h('div', { class: 'note', text: p.reason }),
      h('div', { class: 'rm-row actions' },
        btn('Bewilligen', async () => {
          if (await U.confirm('Begnadigen', `${p.name} wird aus der Haft entlassen, Fahndungen werden aufgehoben. Ggf. ist eine Gegenzeichnung nötig.`, 'Bewilligen')) run(U.call('pardonDecide', p.id, true), 'Begnadigt.');
        }),
        btn('Ablehnen', () => run(U.call('pardonDecide', p.id, false), 'Abgelehnt.'), 'ghost')))))
      : h('div', { class: 'rm-empty', text: 'Keine Gesuche.' })),
    side(h('div', { class: 'note', text: 'Begnadigungen brauchen die Gegenzeichnung des Bürgermeisteramts (Job-Creator). Bußgelder bleiben bestehen.' })));
  }

  function render() {
    if (S.view !== 'court') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('jc-title').textContent = d.court ? d.court.label : 'Gerichtsakten';
    const r = d.roles || {};
    const roleBadges = [r.judge ? 'Richter' : null, r.prosecute ? 'Staatsanwalt' : null, r.defend ? 'Anwalt' : null, r.clerk ? 'Kanzlei' : null].filter(Boolean);
    $('jc-sub').replaceChildren(...(roleBadges.length ? roleBadges.map((t) => badge(t, 'ok')) : [badge(d.court ? 'Besucher' : 'unterwegs')]));
    tabs();
    if (S.tab === 'cases') renderCases();
    else if (S.tab === 'file') renderFile();
    else if (S.tab === 'pardons') renderPardons();
    else renderMine();
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.sel = null;
    S.tab = 'mine';
    S.file = null;
    S.search = [];
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  // ---------------------------------------------------------------------------
  // Ohne Fokus
  // ---------------------------------------------------------------------------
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
  let fuseTimer = null;
  function fuseShow(d) {
    const el = $('fuse');
    const end = Date.now() + Math.max(1, Number(d.seconds) || 1) * 1000;
    clearInterval(fuseTimer);
    const tick = () => {
      const left = Math.ceil((end - Date.now()) / 1000);
      if (left <= 0) { clearInterval(fuseTimer); el.classList.add('rm-hidden'); return; }
      el.textContent = `Zündschnur: ${left} s`;
    };
    el.classList.remove('rm-hidden');
    tick();
    fuseTimer = setInterval(tick, 250);
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
    fuse: (m) => fuseShow(m.data || {}),
  });
})();
